--[[
	CoverGrabClient.client.luau
	LocalScript (StarterPlayerScripts).

	Permite agarrar y arrastrar coberturas destructibles manteniendo E
	cerca de una caja, un muro bajo o un barril.

	  - En movil (boton AGARRAR) y con mando: una pulsacion la coge y otra la
	    suelta, y va por delante del personaje mientras camina.
	  - Solo pide al servidor: agarrar, mover y soltar.
	  - Mueve el raton y la cobertura sigue el punto del suelo.
	  - Muestra un aviso y un recuadro azul sobre la cobertura.
	  - Si el servidor rechaza el agarre o suelta la cobertura, el
	    cliente se limpia solo.

	Nada de lo que ocurre aqui mueve la cobertura de verdad: el
	servidor valida cada paso. Todos los numeros viven en Config.Grab.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Style = require(ReplicatedStorage:WaitForChild("Style"))
local grab = Config.Grab
local TouchControls = require(script.Parent:WaitForChild("TouchControls"))

if not grab.Enabled then
	return
end

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local mouse = player:GetMouse()

local remotes = ReplicatedStorage:WaitForChild("SniperRemotes", 10)
if not remotes then
	warn("[CoverGrabClient] No aparecio SniperRemotes.")
	return
end


local function waitRemote(name)
	local remote = remotes:WaitForChild(name, 10)
	if not remote then
		warn("[CoverGrabClient] Falta el remote " .. tostring(name) .. ".")
	end
	return remote
end


local GrabStart = waitRemote(grab.StartRemote or "CoverGrabStart")
local GrabMove = waitRemote(grab.MoveRemote or "CoverGrabMove")
local GrabStop = waitRemote(grab.StopRemote or "CoverGrabStop")
local GrabState = waitRemote(grab.StateRemote or "CoverGrabState")
if not (GrabStart and GrabMove and GrabStop and GrabState) then
	return
end


----------------------------------------------------------------------
-- Interfaz
----------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "CoverGrabHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 9
gui.Parent = playerGui
TouchControls.fitTv(gui)

local hint = Instance.new("TextLabel")
hint.Name = "Aviso"
hint.AnchorPoint = Vector2.new(0.5, 0.5)
hint.Size = UDim2.fromOffset(grab.HintWidth, grab.HintHeight)
hint.Position = UDim2.new(0.5, 0, 1, grab.HintOffsetY)
hint.BackgroundColor3 = Style.INK
hint.BackgroundTransparency = 0.1
hint.BorderSizePixel = 0
hint.Text = grab.HintText
hint.TextSize = grab.HintTextSize
hint.TextColor3 = grab.HintTextColor
hint.FontFace = Style.TITLE
hint.TextStrokeColor3 = Color3.new(0, 0, 0)
hint.TextStrokeTransparency = 0.5
hint.Visible = false
hint.Parent = gui

local hintCorner = Instance.new("UICorner")
hintCorner.CornerRadius = UDim.new(0.5, 0)
hintCorner.Parent = hint


----------------------------------------------------------------------
-- Estado local
----------------------------------------------------------------------
local dragging = nil -- { model = Model, y = number }
local pending = nil -- modelo pedido, esperando confirmacion
local keyDown = false
local lastSent = 0
local lastTarget = nil
local lastHint = 0
local grabButton = nil -- boton tactil


----------------------------------------------------------------------
-- Utilidades
----------------------------------------------------------------------
local function getPlayerRoot()
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end


local function isGrabbable(model)
	if not model or not model:IsA("Model") or not model.Parent then
		return false
	end
	local isCover = model:GetAttribute("DestructibleCover") == true
		or typeof(model:GetAttribute("CoverType")) == "string"
	if not isCover then
		return false
	end
	if model:GetAttribute("Collapsing") == true then
		return false
	end
	local grabbedBy = model:GetAttribute("GrabbedBy")
	if grabbedBy and grabbedBy ~= player.UserId then
		return false
	end
	return true
end


local function getCoversFolder()
	local mapRoot = Workspace:FindFirstChild("FrancotiradorMapa")
	return mapRoot and mapRoot:FindFirstChild("Coberturas")
end


-- Centro real de la cobertura a partir de sus celdas (ver
-- CoverGrabService): no depende de Model:GetPivot(), que puede quedar
-- desfasado despues de arrastrar la cobertura.
local function getCoverCenter(model)
	local sum = Vector3.zero
	local count = 0
	for _, child in ipairs(model:GetChildren()) do
		if child:IsA("BasePart") and child:GetAttribute("CoverCell") then
			sum += child.Position
			count += 1
		end
	end
	if count == 0 then
		return model:GetPivot().Position
	end
	return sum / count
end


-- Punto del plano horizontal (a la altura planeY) bajo el raton.
local function rayPointOnPlane(planeY)
	local ray = mouse.UnitRay
	if math.abs(ray.Direction.Y) <= 0.0001 then
		return nil
	end
	local t = (planeY - ray.Origin.Y) / ray.Direction.Y
	if t <= 0 then
		return nil
	end
	return ray.Origin + ray.Direction * t
end


local function findNearestCover()
	local folder = getCoversFolder()
	local root = getPlayerRoot()
	if not folder or not root then
		return nil
	end

	local best = nil
	local bestDistance = grab.PickRadius
	local playerFlat = Vector3.new(root.Position.X, 0, root.Position.Z)
	local look = root.CFrame.LookVector
	local lookFlat = Vector3.new(look.X, 0, look.Z)
	if lookFlat.Magnitude > 0.01 then
		lookFlat = lookFlat.Unit
	end

	for _, model in ipairs(folder:GetChildren()) do
		if isGrabbable(model) then
			local center = getCoverCenter(model)
			local delta = Vector3.new(center.X - playerFlat.X, 0, center.Z - playerFlat.Z)
			local distance = delta.Magnitude
			if distance <= bestDistance then
				local facing = 1
				if distance > 0.01 and lookFlat.Magnitude > 0.01 then
					facing = delta.Unit:Dot(lookFlat)
				end
				if facing > -0.4 then
					best = model
					bestDistance = distance
				end
			end
		end
	end

	return best
end


-- Para quien juega sin raton: la cobertura va por delante del personaje.
-- Gira en arco a su alrededor y se para en el borde de la pista; si lo
-- atravesara, la fisica lo lanzaria por los aires.
local function pointInFront(root, model, planeY)
	local mobile = Config.Mobile
	local offset = getCoverCenter(model) - root.Position
	local look = root.CFrame.LookVector
	local current = math.atan2(offset.X, offset.Z)
	local turn = (math.atan2(look.X, look.Z) - current + math.pi) % (2 * math.pi) - math.pi
	local maxTurn = math.rad(mobile.GrabTurnStep)
	local angle = current + math.clamp(turn, -maxTurn, maxTurn)

	local halfWidth = Config.Map.TrackWidth / 2 - grab.TrackMargin
	local point = Vector3.new(
		math.clamp(root.Position.X + math.sin(angle) * mobile.GrabDistance, -halfWidth, halfWidth),
		planeY,
		math.clamp(root.Position.Z + math.cos(angle) * mobile.GrabDistance, grab.MinZ, grab.MaxZ)
	)
	local gap = Vector3.new(point.X - root.Position.X, 0, point.Z - root.Position.Z).Magnitude
	if gap < mobile.GrabDistance - 1 then
		return nil
	end
	return point
end


local function refreshHint()
	if TouchControls.isTouch() then
		hint.Visible = dragging ~= nil
		hint.Text = grab.TouchDragText
		hint.TextColor3 = grab.HintColor
		grabButton.Text = dragging and "SOLTAR" or "AGARRAR"
		grabButton.Visible = dragging ~= nil or pending ~= nil or findNearestCover() ~= nil
		return
	end

	-- Un boton tactil de antes no debe quedarse al pasar a teclado o mando.
	grabButton.Visible = false

	if TouchControls.isGamepad() then
		local key = TouchControls.keyName(Config.Gamepad.Keys.Grab)
		hint.Visible = dragging ~= nil or pending ~= nil or findNearestCover() ~= nil
		hint.Text = if dragging
			then grab.TouchDragText .. "   ·   " .. key .. ": soltar"
			else key .. "  -  Arrastrar cobertura"
		hint.TextColor3 = if dragging then grab.HintColor else grab.HintTextColor
		return
	end

	if dragging then
		hint.Text = grab.DragText
		hint.TextColor3 = grab.HintColor
		hint.Visible = true
		return
	end

	if pending then
		hint.Text = grab.HintText
		hint.TextColor3 = grab.HintColor
		hint.Visible = true
		return
	end

	local model = findNearestCover()
	if model then
		hint.Text = grab.HintText
		hint.TextColor3 = grab.HintTextColor
		hint.Visible = true
	else
		hint.Visible = false
	end
end


local function releaseLocal(sendStop)
	if dragging then
		if sendStop then
			GrabStop:FireServer(dragging.model)
		end
		dragging = nil
		lastTarget = nil
	end
	pending = nil
	keyDown = false
	hint.Visible = false
end


----------------------------------------------------------------------
-- Entrada
----------------------------------------------------------------------
local function requestGrab()
	keyDown = true
	if dragging or pending then
		return
	end

	local model = findNearestCover()
	if not model then
		return
	end

	pending = model
	GrabStart:FireServer(model)
end


-- Dedo y mando: una pulsacion coge y otra suelta.
local function toggleGrab()
	if dragging then
		releaseLocal(true)
	else
		requestGrab()
	end
end


UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == grab.Key then
		requestGrab()
	elseif input.KeyCode == Config.Gamepad.Keys.Grab then
		toggleGrab()
	end
end)


-- A la izquierda del boton de saltar de Roblox.
grabButton = TouchControls.addButton(
	"Agarrar", "AGARRAR", 74, 115, 20, Color3.fromRGB(40, 110, 170), toggleGrab
)


UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode ~= grab.Key then
		return
	end

	keyDown = false
	if dragging then
		releaseLocal(true)
	elseif pending then
		pending = nil
		hint.Visible = false
	end
end)


GrabState.OnClientEvent:Connect(function(payload)
	if typeof(payload) ~= "table" then
		return
	end

	local model = payload.model
	if typeof(model) ~= "Instance" then
		return
	end

	if payload.started then
		if pending ~= model or not keyDown then
			-- Se solto la tecla (o el servidor confirmo otro modelo)
			-- antes de recibir el permiso: se cancela en el servidor.
			GrabStop:FireServer(model)
			if pending == model then
				pending = nil
			end
			return
		end

		pending = nil
		dragging = {
			model = model,
			y = tonumber(payload.y) or getCoverCenter(model).Y,
			offset = Vector3.zero,
		}
		-- Desfase inicial cursor-centro: al empezar a mover, la
		-- cobertura conserva la posicion relativa bajo el raton y no
		-- da un salto hacia el cursor.
		local center = getCoverCenter(model)
		local startPoint = rayPointOnPlane(dragging.y + grab.Lift)
		if startPoint then
			local offset = Vector3.new(
				center.X - startPoint.X,
				0,
				center.Z - startPoint.Z
			)
			-- Evita desfases enormes si el raton apuntaba muy lejos al
			-- empezar (rayo casi horizontal).
			if offset.Magnitude > grab.PickRadius then
				offset = offset.Unit * grab.PickRadius
			end
			dragging.offset = offset
		end
		lastTarget = nil
		lastSent = 0
		refreshHint()
	else
		if pending == model then
			pending = nil
		end
		if dragging and dragging.model == model then
			dragging = nil
			lastTarget = nil
			hint.Visible = false
		end
	end
end)


----------------------------------------------------------------------
-- Movimiento (solo pide el destino)
----------------------------------------------------------------------
RunService.RenderStepped:Connect(function()
	local now = os.clock()

	if now - lastHint >= grab.HintInterval then
		lastHint = now
		refreshHint()
	end

	if not dragging then
		return
	end
	if now - lastSent < grab.MoveInterval then
		return
	end

	local root = getPlayerRoot()
	if not root then
		return
	end

	-- Punto del suelo bajo el raton, a la altura de la cobertura.
	local planeY = dragging.y + grab.Lift
	local point
	if TouchControls.isTouch() or TouchControls.isGamepad() then
		point = pointInFront(root, dragging.model, planeY)
	else
		point = rayPointOnPlane(planeY)
		point = point and point + dragging.offset
	end
	if not point then
		return
	end

	local playerFlat = Vector3.new(root.Position.X, point.Y, root.Position.Z)
	local delta = point - playerFlat
	if delta.Magnitude > grab.MaxDragDistance then
		point = playerFlat + delta.Unit * grab.MaxDragDistance
	end

	if lastTarget and (point - lastTarget).Magnitude < grab.SendThreshold then
		return
	end

	lastTarget = point
	lastSent = now
	GrabMove:FireServer(dragging.model, point)
end)


----------------------------------------------------------------------
-- Limpieza por muerte, cambio de personaje o perdida de foco
----------------------------------------------------------------------
local function bindCharacter(character)
	local humanoid = character:WaitForChild("Humanoid")
	humanoid.Died:Connect(function()
		releaseLocal(true)
	end)
end

player.CharacterAdded:Connect(bindCharacter)
if player.Character then
	bindCharacter(player.Character)
end

player.CharacterRemoving:Connect(function()
	releaseLocal(false)
end)

UserInputService.WindowFocusReleased:Connect(function()
	releaseLocal(true)
end)


print(string.format("[CoverGrabClient] Arrastre de coberturas listo (v%s).", Config.Version))
