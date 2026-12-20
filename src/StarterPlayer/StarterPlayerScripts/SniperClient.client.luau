--[[
	SniperClient.client.luau
	LocalScript que debe vivir en StarterPlayer > StarterPlayerScripts.

	Todo lo visual del rifle:
	  - HUD con balas, estado de recarga y mira activa.
	  - Zoom de camara y overlay de mira (4x / 8x / 12x).
	  - Peticiones al servidor: disparar, recargar, cambiar de mira.

	El cliente NO decide impactos ni dano: solo pide y dibuja.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local ContentProvider = game:GetService("ContentProvider")
local StarterGui = game:GetService("StarterGui")

-- El rifle es el unico objeto y se equipa solo. Con la barra de objetos
-- activa, la tecla 1 lo guardaria (sacando al francotirador de la mira) en
-- vez de cambiar de mira.
StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Style = require(ReplicatedStorage:WaitForChild("Style"))
local weapon = Config.Weapon
local combat = Config.Combat
local mapConfig = Config.Map
local TouchControls = require(script.Parent:WaitForChild("TouchControls"))
-- Puesto fijo: mientras el rifle este equipado la mira no se puede cerrar.
local sniperLock = weapon.SniperLock or {}
local scopeLocked = sniperLock.Enabled ~= false and sniperLock.ForceScope == true


----------------------------------------------------------------------
-- Controles (se conectan ANTES de cualquier espera)
----------------------------------------------------------------------
-- Los handlers se rellenan mas abajo. La conexion existe desde el primer
-- frame: ningun remote ni modulo que tarde puede dejar al jugador sin
-- apuntar ni disparar.
local inputHandlers = {}
local padKeys = Config.Gamepad.Keys

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end

	local key = input.KeyCode
	if key == padKeys.Fire then
		if inputHandlers.fire then
			inputHandlers.fire()
		end
	elseif key == padKeys.Reload then
		if inputHandlers.reload then
			inputHandlers.reload()
		end
	elseif key == padKeys.Scope then
		-- Con la mira fija no hay nada que abrir: cambia de aumento.
		local action = if scopeLocked then inputHandlers.scope else inputHandlers.aim
		if action then
			action()
		end
	elseif key == padKeys.ScopeNext or key == padKeys.ScopePrevious then
		if inputHandlers.scopeStep then
			inputHandlers.scopeStep(if key == padKeys.ScopeNext then 1 else -1)
		end
	elseif input.UserInputType == Enum.UserInputType.MouseButton2
		or input.KeyCode == Enum.KeyCode.Q
	then
		if inputHandlers.aim then
			inputHandlers.aim()
		end
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		if inputHandlers.fire then
			inputHandlers.fire()
		end
	elseif input.KeyCode == Enum.KeyCode.R then
		if inputHandlers.reload then
			inputHandlers.reload()
		end
	elseif input.KeyCode == Enum.KeyCode.T then
		if inputHandlers.scope then
			inputHandlers.scope()
		end
	elseif input.KeyCode == Enum.KeyCode.One then
		if inputHandlers.scopeTo then
			inputHandlers.scopeTo(1)
		end
	elseif input.KeyCode == Enum.KeyCode.Two then
		if inputHandlers.scopeTo then
			inputHandlers.scopeTo(2)
		end
	elseif input.KeyCode == Enum.KeyCode.Three then
		if inputHandlers.scopeTo then
			inputHandlers.scopeTo(3)
		end
	end
end)

-- Rueda del raton: recorre las miras en ambos sentidos (ademas de T y 1/2/3).
UserInputService.InputChanged:Connect(function(input, processed)
	if processed then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		local delta = input.Position.Z
		if delta ~= 0 and inputHandlers.scopeStep then
			local step = if delta > 0 then -1 else 1
			inputHandlers.scopeStep(step)
		end
	end
end)

-- Efectos locales de destruccion: van aparte para que un fallo de ese
-- modulo cosmetico no tumbe el disparo.
task.spawn(function()
	local ok, err = pcall(function()
		require(script.Parent:WaitForChild("CoverDestructionClient", 10))
	end)
	if not ok then
		warn("[SniperClient] CoverDestructionClient no cargo: " .. tostring(err))
	end
end)

local remotes = ReplicatedStorage:WaitForChild("SniperRemotes", 10)
local remotesAvailable = remotes ~= nil
if not remotes then
	warn("[SniperClient] No aparecio SniperRemotes: el servidor no creo los remotes.")
	remotes = ReplicatedStorage
end

local function waitRemote(name)
	if not remotesAvailable then
		warn("[SniperClient] Falta el remote " .. name .. " (sin SniperRemotes).")
		return nil
	end
	local remote = remotes:WaitForChild(name, 5)
	if not remote then
		warn("[SniperClient] Falta el remote " .. name .. ".")
	end
	return remote
end

local FireEvent = waitRemote("Fire")
local ReloadEvent = waitRemote("Reload")
local ScopeEvent = waitRemote("SetScope")
local StateEvent = waitRemote("WeaponState")
local HitEvent = waitRemote("HitConfirm")
local RequestStateEvent = waitRemote("RequestState")
-- Respuesta del servidor a cada disparo (aceptado o motivo del rechazo).
local ShotResult = waitRemote("ShotResult")
-- Punto de mira del laser replicado. Solo se envia mientras el rifle esta
-- equipado; el servidor valida y mueve el haz que ven todos.
local LaserAimEvent = waitRemote("LaserAim")

-- OJO: "SniperAssigned" se resuelve mas abajo SIN bloquear.

local RETICLE_COLOR = weapon.Colors.Reticle


----------------------------------------------------------------------
-- Estado local
----------------------------------------------------------------------
local equipped = false
local aiming = false
local currentTool = nil
local currentScope = weapon.DefaultScope
local reloadEndsAt = 0
local defaultFov = 70

local state = {
	ammo = combat.MagazineSize,
	magazine = combat.MagazineSize,
	reloading = false,
	reloadTime = combat.ReloadTime,
	scope = weapon.DefaultScope,
}

local function currentScopeData()
	return weapon.Scopes[currentScope] or weapon.Scopes[1]
end


----------------------------------------------------------------------
-- Interfaz
----------------------------------------------------------------------
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "SniperHUD"
screenGui.ResetOnSpawn = false
-- Toda la pantalla, tambien bajo la muesca: si no, las barras de la mira
-- dejan ver el mapa por los lados en los moviles.
screenGui.ScreenInsets = Enum.ScreenInsets.None
screenGui.DisplayOrder = 10
screenGui.Parent = playerGui

local function newFrame(parent, name, size, position, color, transparency)
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = size
	frame.Position = position
	frame.BackgroundColor3 = color or Color3.fromRGB(12, 14, 18)
	frame.BackgroundTransparency = transparency or 0
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end

local function newLabel(parent, name, text, size, position, textSize, color, font, align)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Size = size
	label.Position = position
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextSize = textSize
	label.TextColor3 = color or Color3.fromRGB(240, 240, 240)
	label.FontFace = font or Style.TITLE
	label.TextXAlignment = align or Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.TextStrokeTransparency = 0.55
	label.Parent = parent
	return label
end

-- Textos aparte de la mira: en el televisor crecen sin deformarla.
local textGui = Instance.new("ScreenGui")
textGui.Name = "SniperTextos"
textGui.ResetOnSpawn = false
textGui.ScreenInsets = Enum.ScreenInsets.None
textGui.DisplayOrder = 11
textGui.Parent = playerGui
TouchControls.fitTv(textGui)

-- HUD de municion (abajo a la derecha)
local hud = newFrame(
	textGui,
	"HUD",
	UDim2.fromOffset(220, 96),
	UDim2.new(1 - TouchControls.tvMargin(), -244, 1 - TouchControls.tvMargin(), -124),
	Style.INK,
	0.3
)
hud.Visible = false

local hudCorner = Instance.new("UICorner")
hudCorner.CornerRadius = UDim.new(0, 10)
hudCorner.Parent = hud

local hudStroke = Instance.new("UIStroke")
hudStroke.Color = Style.GREEN
hudStroke.Thickness = 1
hudStroke.Transparency = 0.55
hudStroke.Parent = hud

newLabel(
	hud,
	"Nombre",
	"FRANCOTIRADOR",
	UDim2.new(0.9, 0, 0.2, 0),
	UDim2.new(0.05, 0, 0.06, 0),
	12,
	Style.GREEN
)

local ammoLabel = newLabel(
	hud,
	"Balas",
	"8 / 8",
	UDim2.new(0.62, 0, 0.48, 0),
	UDim2.new(0.05, 0, 0.25, 0),
	32,
	Color3.fromRGB(255, 255, 255),
	Style.TITLE
)

local statusLabel = newLabel(
	hud,
	"Estado",
	"LISTO",
	UDim2.new(0.9, 0, 0.18, 0),
	UDim2.new(0.05, 0, 0.64, 0),
	12,
	Color3.fromRGB(120, 230, 150)
)

-- Barra de progreso de recarga: acompana a la animacion del rifle y al
-- contador. Se llena de izquierda a derecha durante Combat.ReloadTime.
local reloadBarBack = newFrame(
	hud,
	"RecargaFondo",
	UDim2.new(0.9, 0, 0, 5),
	UDim2.new(0.05, 0, 0.9, 0),
	Color3.fromRGB(46, 48, 54),
	0.25
)
reloadBarBack.Visible = false

local reloadBarBackCorner = Instance.new("UICorner")
reloadBarBackCorner.CornerRadius = UDim.new(1, 0)
reloadBarBackCorner.Parent = reloadBarBack

local reloadBarFill = newFrame(
	reloadBarBack,
	"RecargaFill",
	UDim2.new(0, 0, 1, 0),
	UDim2.new(0, 0, 0, 0),
	Color3.fromRGB(255, 190, 80),
	0
)

local reloadBarFillCorner = Instance.new("UICorner")
reloadBarFillCorner.CornerRadius = UDim.new(1, 0)
reloadBarFillCorner.Parent = reloadBarFill

local scopeLabel = newLabel(
	textGui,
	"MiraActiva",
	"Mira 8x   -   alcance 520",
	UDim2.fromOffset(360, 24),
	UDim2.new(0.5, -180, 0, 34),
	15,
	Color3.fromRGB(240, 240, 240),
	Style.TITLE,
	Enum.TextXAlignment.Center
)
scopeLabel.Visible = false
scopeLabel.ZIndex = 10

-- Aviso breve al cambiar de mira: confirma cual quedo activa y su alcance.
local scopeToast = newLabel(
	textGui,
	"AvisoMira",
	"",
	UDim2.fromOffset(360, 22),
	UDim2.new(0.5, -180, 0, 62),
	15,
	Color3.fromRGB(150, 230, 255),
	Style.TITLE,
	Enum.TextXAlignment.Center
)
scopeToast.Visible = false
scopeToast.ZIndex = 14
scopeToast.TextStrokeTransparency = 0.35

local scopeToastToken = 0
local function showScopeToast(text)
	scopeToastToken += 1
	local token = scopeToastToken
	scopeToast.Text = text
	scopeToast.Visible = true
	task.delay(1.3, function()
		if token == scopeToastToken then
			scopeToast.Visible = false
		end
	end)
end

-- Aviso del nuevo francotirador (D-10)
local roleLabel = newLabel(
	textGui,
	"AnuncioRol",
	"",
	UDim2.fromOffset(640, 28),
	UDim2.new(0.5, -320, 0, 62), -- debajo del nombre de la mira
	22,
	Style.GREEN,
	Style.TITLE,
	Enum.TextXAlignment.Center
)
roleLabel.Visible = false
roleLabel.ZIndex = 15
roleLabel.TextStrokeTransparency = 0.25

-- Recordatorio de controles mientras el rifle esta equipado.
local controlsText = scopeLocked
	and "CLIC IZQ: disparar   |   MIRA FIJA   |   T / 1-2-3 / rueda: cambiar mira   |   R: recargar"
	or "CLIC IZQ: disparar   |   CLIC DER/Q: mira   |   T / 1-2-3 / rueda: cambiar mira   |   R: recargar"
local controlsLabel = newLabel(
	textGui,
	"Controles",
	controlsText,
	UDim2.fromOffset(760, 20),
	UDim2.new(0.5, -380, 1, -28),
	13,
	Color3.fromRGB(225, 225, 225),
	Style.BODY,
	Enum.TextXAlignment.Center
)
controlsLabel.Visible = false
controlsLabel.ZIndex = 13 -- sobre las barras negras de la mira

local function refreshControlsText()
	if TouchControls.isGamepad() then
		local name = TouchControls.keyName
		controlsLabel.Text = string.format(
			"%s: disparar   |   %s / %s: cambiar mira   |   %s: recargar",
			name(padKeys.Fire), name(padKeys.ScopePrevious), name(padKeys.ScopeNext),
			name(padKeys.Reload)
		)
	else
		controlsLabel.Text = controlsText
	end
end
TouchControls.onChanged(refreshControlsText)
refreshControlsText()

-- Aviso corto de por que no sale el disparo (sin balas, recargando...).
local shotToast = newLabel(
	textGui,
	"AvisoDisparo",
	"",
	UDim2.fromOffset(460, 22),
	UDim2.new(0.5, -230, 0.5, 60),
	14,
	Color3.fromRGB(255, 130, 115),
	Style.TITLE,
	Enum.TextXAlignment.Center
)
shotToast.Visible = false
shotToast.ZIndex = 20

local shotToastToken = 0
local function showShotToast(text)
	shotToastToken += 1
	local token = shotToastToken
	shotToast.Text = text
	shotToast.Visible = true
	task.delay(1.4, function()
		if token == shotToastToken then
			shotToast.Visible = false
		end
	end)
end
local scopeAmmoLabel = newLabel(
	screenGui,
	"BalasMira",
	"8 / 8",
	UDim2.fromOffset(200, 22),
	UDim2.new(0.5, -100, 0.5, 0),
	15,
	RETICLE_COLOR,
	Style.TITLE,
	Enum.TextXAlignment.Center
)
scopeAmmoLabel.Visible = false
scopeAmmoLabel.ZIndex = 12

-- Punto de mira normal (sin apuntar)
local crosshair = newFrame(
	screenGui,
	"PuntoMira",
	UDim2.fromOffset(28, 28),
	UDim2.new(0.5, -14, 0.5, -14),
	Color3.fromRGB(0, 0, 0),
	1
)
crosshair.Visible = false

local function crosshairPiece(size, position)
	local piece = Instance.new("Frame")
	piece.Size = size
	piece.Position = position
	piece.BackgroundColor3 = RETICLE_COLOR
	piece.BackgroundTransparency = 0.25
	piece.BorderSizePixel = 0
	piece.Parent = crosshair
	return piece
end

crosshairPiece(UDim2.fromOffset(2, 8), UDim2.new(0.5, -1, 0, 0))
crosshairPiece(UDim2.fromOffset(2, 8), UDim2.new(0.5, -1, 1, -8))
crosshairPiece(UDim2.fromOffset(8, 2), UDim2.new(0, 0, 0.5, -1))
crosshairPiece(UDim2.fromOffset(8, 2), UDim2.new(1, -8, 0.5, -1))

local crosshairDot = crosshairPiece(UDim2.fromOffset(3, 3), UDim2.new(0.5, -1.5, 0.5, -1.5))
crosshairDot.BackgroundTransparency = 0

-- Marca de impacto (X roja al acertar)
local hitMarker = newFrame(
	screenGui,
	"MarcaImpacto",
	UDim2.fromOffset(36, 36),
	UDim2.new(0.5, -18, 0.5, -18),
	Color3.fromRGB(0, 0, 0),
	1
)
hitMarker.Visible = false
hitMarker.ZIndex = 20

local hitCorners = {
	{ Vector2.new(-8, -8), 45 },
	{ Vector2.new(8, -8), -45 },
	{ Vector2.new(-8, 8), -45 },
	{ Vector2.new(8, 8), 45 },
}
for _, data in ipairs(hitCorners) do
	local tick = Instance.new("Frame")
	tick.AnchorPoint = Vector2.new(0.5, 0.5)
	tick.Size = UDim2.fromOffset(2, 11)
	tick.Position = UDim2.new(0.5, data[1].X, 0.5, data[1].Y)
	tick.Rotation = data[2]
	tick.BackgroundColor3 = Color3.fromRGB(255, 85, 75)
	tick.BorderSizePixel = 0
	tick.Parent = hitMarker
end

-- Overlay de mira (barras negras + reticula)
local scopeOverlay = newFrame(
	screenGui,
	"OverlayMira",
	UDim2.fromScale(1, 1),
	UDim2.fromScale(0, 0),
	Color3.new(0, 0, 0),
	1
)
scopeOverlay.Visible = false

local function blackBar(name)
	return newFrame(scopeOverlay, name, UDim2.fromOffset(0, 0), UDim2.fromOffset(0, 0), Color3.new(0, 0, 0), 0)
end

local topBar = blackBar("BarraArriba")
local bottomBar = blackBar("BarraAbajo")
local leftBar = blackBar("BarraIzquierda")
local rightBar = blackBar("BarraDerecha")

local ring = newFrame(scopeOverlay, "Anillo", UDim2.fromOffset(0, 0), UDim2.fromOffset(0, 0), Color3.new(0, 0, 0), 1)
local ringCorner = Instance.new("UICorner")
ringCorner.CornerRadius = UDim.new(1, 0)
ringCorner.Parent = ring

local ringStroke = Instance.new("UIStroke")
ringStroke.Color = Color3.fromRGB(35, 35, 35)
ringStroke.Thickness = 2
ringStroke.Transparency = 0.2
ringStroke.Parent = ring

local reticle = newFrame(scopeOverlay, "Reticula", UDim2.fromOffset(0, 0), UDim2.fromOffset(0, 0), Color3.new(0, 0, 0), 1)


----------------------------------------------------------------------
-- Reticulas
----------------------------------------------------------------------
local function clearReticle()
	for _, child in ipairs(reticle:GetChildren()) do
		child:Destroy()
	end
end

local function reticleLine(size, position)
	local line = Instance.new("Frame")
	line.Size = size
	line.Position = position
	line.BackgroundColor3 = RETICLE_COLOR
	line.BackgroundTransparency = 0.12
	line.BorderSizePixel = 0
	line.Parent = reticle
	return line
end

local function reticleDot(position, size)
	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Size = UDim2.fromOffset(size, size)
	dot.Position = UDim2.fromScale(position.X, position.Y)
	dot.BackgroundColor3 = RETICLE_COLOR
	dot.BackgroundTransparency = 0.12
	dot.BorderSizePixel = 0

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = dot

	dot.Parent = reticle
	return dot
end

local function buildReticle()
	clearReticle()

	local kind = currentScopeData().Reticle

	if kind == "Duplex" then
		-- Cruz gruesa con hueco central (mira de caza)
		reticleLine(UDim2.new(0, 2, 0.44, 0), UDim2.new(0.5, -1, 0, 0))
		reticleLine(UDim2.new(0, 2, 0.44, 0), UDim2.new(0.5, -1, 0.56, 0))
		reticleLine(UDim2.new(0.44, 0, 0, 2), UDim2.new(0, 0, 0.5, -1))
		reticleLine(UDim2.new(0.44, 0, 0, 2), UDim2.new(0.56, 0, 0.5, -1))
		reticleDot(Vector2.new(0.5, 0.5), 2)
	elseif kind == "MilDot" then
		-- Cruz fina con puntos de referencia
		reticleLine(UDim2.new(0, 1, 1, 0), UDim2.new(0.5, -0.5, 0, 0))
		reticleLine(UDim2.new(1, 0, 0, 1), UDim2.new(0, 0, 0.5, -0.5))
		for step = 1, 3 do
			local offset = 0.06 * step
			reticleDot(Vector2.new(0.5, 0.5 - offset), 3)
			reticleDot(Vector2.new(0.5, 0.5 + offset), 3)
			reticleDot(Vector2.new(0.5 - offset, 0.5), 3)
			reticleDot(Vector2.new(0.5 + offset, 0.5), 3)
		end
	else
		-- Cruz fina clasica
		reticleLine(UDim2.new(0, 1, 1, 0), UDim2.new(0.5, -0.5, 0, 0))
		reticleLine(UDim2.new(1, 0, 0, 1), UDim2.new(0, 0, 0.5, -0.5))
		reticleDot(Vector2.new(0.5, 0.5), 2)
	end
end


----------------------------------------------------------------------
-- Layout del overlay (ventana cuadrada centrada)
----------------------------------------------------------------------
local function layoutScope()
	-- El ScreenGui ocupa toda la pantalla. ViewportSize no sirve: en los
	-- moviles con muesca es mas estrecho y la mira quedaba descentrada.
	local viewport = screenGui.AbsoluteSize
	local side = math.min(viewport.X, viewport.Y) * 0.92
	local x = (viewport.X - side) / 2
	local y = (viewport.Y - side) / 2

	topBar.Size = UDim2.fromOffset(viewport.X, y)
	topBar.Position = UDim2.fromOffset(0, 0)
	bottomBar.Size = UDim2.fromOffset(viewport.X, y)
	bottomBar.Position = UDim2.fromOffset(0, viewport.Y - y)
	leftBar.Size = UDim2.fromOffset(x, side)
	leftBar.Position = UDim2.fromOffset(0, y)
	rightBar.Size = UDim2.fromOffset(x, side)
	rightBar.Position = UDim2.fromOffset(viewport.X - x, y)

	ring.Size = UDim2.fromOffset(side, side)
	ring.Position = UDim2.fromOffset(x, y)

	reticle.Size = UDim2.fromOffset(side, side)
	reticle.Position = UDim2.fromOffset(x, y)

	-- Balas justo dentro del borde inferior de la ventana de la mira.
	scopeAmmoLabel.Position = UDim2.new(0.5, -100, 0.5, side / 2 - 40)

	buildReticle()
end


----------------------------------------------------------------------
-- HUD
----------------------------------------------------------------------
local function updateScopeAmmo()
	local ammo = math.max(0, state.ammo or 0)
	local magazine = state.magazine or combat.MagazineSize

	if state.reloading then
		scopeAmmoLabel.Text = "" -- el tiempo lo ensena ReloadClient
	else
		scopeAmmoLabel.Text = string.format("%d / %d", ammo, magazine)
		scopeAmmoLabel.TextColor3 = ammo == 0 and Color3.fromRGB(255, 90, 90) or RETICLE_COLOR
	end
end

local function updateHUD()
	local ammo = math.max(0, state.ammo or 0)
	local magazine = state.magazine or combat.MagazineSize

	ammoLabel.Text = string.format("%d / %d", ammo, magazine)
	if ammo == 0 then
		ammoLabel.TextColor3 = Color3.fromRGB(255, 90, 90)
	else
		ammoLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	end

	if state.reloading then
		statusLabel.Text = "RECARGANDO"
		statusLabel.TextColor3 = Color3.fromRGB(255, 190, 80)
		reloadBarBack.Visible = true
	else
		statusLabel.Text = "LISTO"
		statusLabel.TextColor3 = Color3.fromRGB(120, 230, 150)
		reloadBarBack.Visible = false
		reloadBarFill.Size = UDim2.new(0, 0, 1, 0)
	end

	local scope = currentScopeData()
	scopeLabel.Text = string.format("%s   -   alcance %d", scope.Name, scope.Range)

	updateScopeAmmo()
end


----------------------------------------------------------------------
-- Apuntar / zoom
----------------------------------------------------------------------
local function hideToolParts(hidden)
	if not currentTool then
		return
	end
	for _, item in ipairs(currentTool:GetDescendants()) do
		if item:IsA("BasePart") then
			item.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end

-- En puesto fijo el modelo del rifle (y por tanto su animacion de recarga)
-- no se oculta al mirar por el visor.
local function shouldHideRifleInScope()
	return not (scopeLocked and sniperLock.KeepRifleVisible ~= false)
end

----------------------------------------------------------------------
-- Orientacion de la camara hacia la pista
----------------------------------------------------------------------
-- Por defecto solo se aplica UNA VEZ al equipar: el jugador arranca mirando
-- al campo y despues puede mover el raton con libertad. Si LockAimToTrack
-- esta a true, se enlaza con BindToRenderStep en prioridad posterior a la
-- camara de Roblox para sobrescribir el raton en cada frame. No se usa
-- CameraType = Scriptable porque quitaria brazos y arma en primera persona.
local LOCK_CAMERA_STEP = "SniperLockCamera"
local lockCameraBound = false
-- Orientacion que se ve y orientacion pedida por el jugador, en radianes
-- (ver steadyAim). nil = todavia sin punto de partida.
local shownAim = nil
local wantedAim = nil

local function getTrackAimCFrame()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end

	local head = character:FindFirstChild("Head")
	local origin = head and head:IsA("BasePart") and head.Position
		or (root.Position + Vector3.new(0, sniperLock.HeadFallbackHeight or 3.5, 0))

	local trackLength = mapConfig and mapConfig.TrackLength or 500
	local target = Vector3.new(
		sniperLock.AimX or 0,
		sniperLock.AimY or 0,
		trackLength * (sniperLock.AimZFraction or 0.5)
	)
	local direction = target - origin
	if direction.Magnitude < 0.1 then
		return nil
	end
	return CFrame.lookAt(origin, target)
end

local function applyInitialAim()
	if not (scopeLocked and sniperLock.InitialAimToTrack ~= false) then
		return
	end
	local camera = workspace.CurrentCamera
	local cframe = camera and getTrackAimCFrame()
	if cframe then
		camera.CFrame = cframe
		shownAim = nil
		wantedAim = nil
	end
end

-- Apuntar con palanca: frena un poco sobre un corredor a la vista. La linea
-- de vision evita que el freno delate a quien esta a cubierto.
local slowdownParams = RaycastParams.new()
slowdownParams.FilterType = Enum.RaycastFilterType.Exclude
local function isNearTarget()
	local camera = workspace.CurrentCamera
	local character = player.Character
	-- No la de la camara: Roblox ya la ha girado de mas en este fotograma.
	local look = CFrame.fromOrientation(shownAim.X, shownAim.Y, 0).LookVector
	local origin = camera.CFrame.Position
	local area = math.rad(camera.FieldOfView) * Config.Gamepad.AimSlowdownArea
	for _, other in ipairs(Players:GetPlayers()) do
		local target = other ~= player and other.Character
		local root = target and target:FindFirstChild("HumanoidRootPart")
		if root then
			local offset = root.Position - origin
			if offset.Magnitude <= currentScopeData().Range and look:Angle(offset) < area then
				slowdownParams.FilterDescendantsInstances = {
					character, target, workspace:FindFirstChild("MurosTorreLocal"),
				}
				if not workspace:Raycast(origin, offset, slowdownParams) then
					return true
				end
			end
		end
	end
	return false
end

-- Parte del giro de Roblox que se deja pasar.
local function aimAmount()
	if TouchControls.isTouch() then
		if not aiming then
			return 1
		end
		return currentScopeData().Zoom / defaultFov * Config.Mobile.AimSensitivity
	end
	if not aiming then
		return weapon.Aim.MouseSensitivity
	end
	-- Misma distancia en pantalla con cualquier aumento: se compara lo que
	-- abarca la mira con lo que abarca la vista normal.
	local zoom = math.tan(math.rad(currentScopeData().Zoom) / 2)
		/ math.tan(math.rad(defaultFov) / 2)
	if TouchControls.isGamepad() then
		local pad = Config.Gamepad
		return zoom * pad.AimSensitivity * (if isNearTarget() then pad.AimSlowdown else 1)
	end
	return zoom * weapon.Aim.ScopeSensitivity
end

-- Roblox gira siempre lo mismo por cada paso del raton (o del dedo),
-- aunque haya zoom: con la mira 12x un solo paso movia la imagen unos 50
-- pixeles y se veia a saltos. Se corrige aqui, justo despues de su camara:
-- solo pasa la parte del giro que corresponde al zoom y, con raton, se
-- reparte en unos pocos frames para que no se noten los pasos. Su camara
-- parte de este resultado en el siguiente frame, asi que no se acumula
-- ningun desvio.
local function steadyAim(dt)
	local camera = workspace.CurrentCamera
	if not (camera and equipped) then
		shownAim = nil
		wantedAim = nil
		return
	end

	local pitch, yaw = camera.CFrame.Rotation:ToOrientation()
	if not shownAim then
		shownAim = Vector2.new(pitch, yaw)
		wantedAim = shownAim
		return
	end

	local amount = math.max(0, aimAmount())
	local turn = (yaw - shownAim.Y + math.pi) % (2 * math.pi) - math.pi
	local limit = math.rad(weapon.Aim.MaxPitch)
	wantedAim = Vector2.new(
		math.clamp(wantedAim.X + (pitch - shownAim.X) * amount, -limit, limit),
		wantedAim.Y + turn * amount
	)

	local smoothing = if TouchControls.isTouch() then 0 else weapon.Aim.Smoothing
	local blend = if smoothing > 0 then 1 - math.exp(-dt / smoothing) else 1
	shownAim = shownAim:Lerp(wantedAim, blend)

	camera.CFrame = CFrame.new(camera.CFrame.Position)
		* CFrame.fromOrientation(shownAim.X, shownAim.Y, 0)
end

RunService:BindToRenderStep(
	"SniperSteadyAim", Enum.RenderPriority.Camera.Value + 1, steadyAim
)

local function applyLockedCamera()
	if not (scopeLocked and sniperLock.LockAimToTrack == true and equipped and aiming) then
		return
	end
	local camera = workspace.CurrentCamera
	local cframe = camera and getTrackAimCFrame()
	if cframe then
		camera.CFrame = cframe
	end
end

local function bindLockedCamera()
	if not (scopeLocked and sniperLock.LockAimToTrack == true) or lockCameraBound then
		return
	end
	local basePriority = Enum.RenderPriority.Camera.Value
	RunService:BindToRenderStep(
		LOCK_CAMERA_STEP,
		basePriority + (sniperLock.CameraPriorityOffset or 100),
		applyLockedCamera
	)
	lockCameraBound = true
	applyLockedCamera()
end

local function unbindLockedCamera()
	if not lockCameraBound then
		return
	end
	RunService:UnbindFromRenderStep(LOCK_CAMERA_STEP)
	lockCameraBound = false
end

local function setAim(on, force)
	-- En modo puesto fijo ninguna peticion normal puede cerrar la mira.
	-- force=true se reserva para desequipar, morir o cambiar de personaje.
	if scopeLocked and force ~= true and equipped then
		on = true
	end
	on = (on == true) and equipped
	if aiming == on then
		return
	end
	aiming = on

	if on then
		workspace.CurrentCamera.FieldOfView = currentScopeData().Zoom
		player.CameraMode = Enum.CameraMode.LockFirstPerson
		scopeOverlay.Visible = true
		scopeAmmoLabel.Visible = true
		updateScopeAmmo()
		crosshair.Visible = false
		hud.Visible = false
		controlsLabel.Visible = false
		hideToolParts(shouldHideRifleInScope())
		bindLockedCamera()
	else
		unbindLockedCamera()
		workspace.CurrentCamera.FieldOfView = defaultFov
		player.CameraMode = Enum.CameraMode.Classic
		scopeOverlay.Visible = false
		scopeAmmoLabel.Visible = false
		crosshair.Visible = equipped
		hud.Visible = equipped and not TouchControls.isTouch()
		controlsLabel.Visible = equipped and not TouchControls.isTouch()
		hideToolParts(false)
	end
end


----------------------------------------------------------------------
-- Cambio de mira
----------------------------------------------------------------------
local function applyScope(index)
	if typeof(index) ~= "number" or index % 1 ~= 0 then
		return
	end
	if index < 1 or index > #weapon.Scopes then
		return
	end

	currentScope = index
	if aiming then
		workspace.CurrentCamera.FieldOfView = currentScopeData().Zoom
	end
	buildReticle()
	updateHUD()
	local data = currentScopeData()
	showScopeToast(string.format("%s   -   alcance %d", data.Name, data.Range))
	if ScopeEvent then
		ScopeEvent:FireServer(index)
	end
end

local function cycleScope()
	applyScope(currentScope % #weapon.Scopes + 1)
end


----------------------------------------------------------------------
-- Disparo
----------------------------------------------------------------------
local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Exclude
aimParams.IgnoreWater = true

-- Punto que hay en el centro de la pantalla. El servidor dispara desde la
-- cabeza, no desde la camara: si se le mandara solo una direccion, el
-- impacto quedaria algo desviado de la cruz. Con el punto exacto, las dos
-- lineas se juntan en el objetivo.
local function getAimPoint()
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local origin = camera.CFrame.Position
	local look = camera.CFrame.LookVector
	-- Los muros invisibles de la torre frenan al jugador, asi que Roblox
	-- tambien los devuelve aqui aunque tengan CanQuery = false.
	aimParams.FilterDescendantsInstances = {
		player.Character, workspace:FindFirstChild("MurosTorreLocal"),
	}
	local result = workspace:Raycast(origin, look * currentScopeData().Range, aimParams)
	-- Algo pegado a la cara no sirve de referencia: torceria el disparo.
	if result and result.Distance > weapon.Aim.MinTargetDistance then
		return result.Position
	end
	return origin + look * 4000
end


----------------------------------------------------------------------
-- Laser de apuntado (solo pide; el servidor calcula el impacto)
----------------------------------------------------------------------
-- Al soltar el rifle, al recargar o al desapuntar (si OnlyWhenScoped),
-- se manda un unico aviso de "apagado".
--
-- El haz del servidor llega con el retraso de la red y se veia a tirones
-- dentro de la mira. El francotirador lo oculta y dibuja el suyo, pegado
-- al centro de la pantalla; los demas siguen viendo el del servidor.
local laser = weapon.Laser
if laser and laser.Enabled ~= false and LaserAimEvent then
	local active = false
	local interval = laser.UpdateRate or 0
	local lastSend = 0

	local function laserPart(name, shape, color, transparency)
		local part = Instance.new("Part")
		part.Name = name
		part.Shape = shape
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.Neon
		part.Color = color
		part.Transparency = transparency
		return part
	end
	local beam = laserPart("HazLocal", Enum.PartType.Block, laser.Color, laser.Transparency)
	local dot = laserPart("PuntoLocal", Enum.PartType.Ball, laser.DotColor, laser.DotTransparency)

	local function drawLocal(target)
		local handle = currentTool and currentTool:FindFirstChild("Handle")
		local visible = target ~= nil and handle ~= nil
		beam.Parent = if visible then workspace else nil
		dot.Parent = if visible and laser.DotEnabled ~= false then workspace else nil

		local shared = workspace:FindFirstChild("SniperLaser")
		if shared then
			for _, part in ipairs(shared:GetChildren()) do
				part.LocalTransparencyModifier = if equipped then 1 else 0
			end
		end
		if not visible then
			return
		end

		local camera = workspace.CurrentCamera
		local muzzle = handle.Position + handle.CFrame.LookVector * weapon.MuzzleOffset
		local reach = currentScopeData().Range
		local offset = target - camera.CFrame.Position
		if offset.Magnitude > reach then
			target = camera.CFrame.Position + offset.Unit * reach
		end
		local distance = (target - muzzle).Magnitude
		beam.Size = Vector3.new(laser.Thickness, laser.Thickness, math.max(0.1, distance))
		beam.CFrame = CFrame.lookAt(muzzle:Lerp(target, 0.5), target)
		-- Dentro de la mira el punto crece con el zoom y tapaba el objetivo:
		-- se mantiene del mismo tamano en pantalla.
		local seen = 2 * (target - camera.CFrame.Position).Magnitude
			* math.tan(math.rad(camera.FieldOfView) / 2) * laser.DotScreenSize
		dot.Size = Vector3.one * math.min(laser.DotSize, seen)
		dot.CFrame = CFrame.new(target)
	end

	-- Despues de steadyAim: se usa la camara definitiva del frame.
	RunService:BindToRenderStep("SniperLaser", Enum.RenderPriority.Camera.Value + 3, function()
		local shouldShow = equipped
			and not state.reloading
			and (laser.OnlyWhenScoped ~= true or aiming)
		drawLocal(if shouldShow then getAimPoint() else nil)

		if not shouldShow then
			if active then
				LaserAimEvent:FireServer(Vector3.zero, false)
				active = false
			end
			return
		end

		local minInterval = interval
		if TouchControls.isTouch() then
			minInterval = math.max(interval, Config.Mobile.LaserInterval)
		end
		if minInterval > 0 then
			local now = os.clock()
			if active and now - lastSend < minInterval then
				return
			end
			lastSend = now
		end

		local target = getAimPoint()
		if target then
			LaserAimEvent:FireServer(target, true)
			active = true
		end
	end)
end

local lastFireRequest = 0
local function requestFire()
	if not equipped then
		return
	end

	-- Tool.Activated y el clic directo pueden llegar en el mismo frame.
	-- Este margen evita enviar dos disparos por un solo clic.
	local now = os.clock()
	if now - lastFireRequest < 0.1 then
		return
	end
	lastFireRequest = now

	local target = getAimPoint()
	if not target then
		return
	end
	if not FireEvent then
		return
	end
	FireEvent:FireServer(target)

	if aiming then
		local zoom = currentScopeData().Zoom
		workspace.CurrentCamera.FieldOfView = zoom * (1 + weapon.Aim.ShotKick)
		task.delay(0.07, function()
			if aiming then
				workspace.CurrentCamera.FieldOfView = currentScopeData().Zoom
			end
		end)
	end
end


----------------------------------------------------------------------
-- Cableado de los controles (la conexion ya existe arriba)
----------------------------------------------------------------------
inputHandlers.aim = function()
	if not equipped or state.reloading then
		return
	end
	if scopeLocked and sniperLock.BlockUnscopeInput ~= false and aiming then
		showShotToast("MIRA FIJA - NO PUEDES SALIR")
		return
	end
	setAim(not aiming)
end

inputHandlers.fire = requestFire

inputHandlers.reload = function()
	if equipped and ReloadEvent then
		ReloadEvent:FireServer()
	end
end

inputHandlers.scope = function()
	if equipped then
		cycleScope()
	end
end

-- Atajos directos 1/2/3 y rueda del raton.
inputHandlers.scopeTo = function(index)
	if equipped then
		applyScope(index)
	end
end

inputHandlers.scopeStep = function(direction)
	if not equipped then
		return
	end
	local count = #weapon.Scopes
	local nextIndex = ((currentScope - 1 + direction) % count) + 1
	applyScope(nextIndex)
end

-- Botones tactiles, en la esquina del boton de saltar: Roblox lo esconde
-- porque el francotirador no puede saltar.
local touchButtons = {
	TouchControls.addButton("Disparar", "DISPARAR", 88, 20, 16, Color3.fromRGB(190, 50, 40), requestFire),
	TouchControls.addButton("Recargar", "RECARGAR", 66, 118, 16, Color3.fromRGB(150, 105, 30), inputHandlers.reload),
	TouchControls.addButton("Mira", "MIRA", 66, 31, 114, Color3.fromRGB(40, 110, 170), inputHandlers.scope),
}

local function setTouchButtons(visible)
	for _, button in ipairs(touchButtons) do
		button.Visible = visible
	end
end

-- Al tomar el puesto se recuerdan las teclas unos segundos.
local controlsToken = 0
local function showControls()
	controlsToken += 1
	local token = controlsToken
	controlsLabel.Visible = not TouchControls.isTouch()
	task.delay(weapon.ControlsHintTime, function()
		if token == controlsToken and aiming then
			controlsLabel.Visible = false
		end
	end)
end


----------------------------------------------------------------------
-- Muros de la torre (solo para el francotirador)
----------------------------------------------------------------------
-- Viven en este cliente: los corredores no chocan con ellos y los rayos del
-- servidor no los ven. La cara interior coincide con el limite que aplica
-- WeaponService, asi el personaje se detiene antes de que lo recoloquen.
local towerWalls = nil

local function removeTowerWalls()
	if towerWalls then
		towerWalls:Destroy()
		towerWalls = nil
	end
end

local function buildTowerWalls()
	removeTowerWalls()
	local tower = mapConfig and mapConfig.Sniper
	if not (scopeLocked and sniperLock.ConfineToTower == true and tower) then
		return
	end

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end

	local topY = tower.PlatformHeight
	local centerZ = mapConfig.TrackLength + tower.RampLength + tower.PlatformSize / 2
	local half = tower.PlatformSize / 2 - (sniperLock.TowerPadding or 0)

	-- Al tomar el puesto se puede estar justo en el borde: se entra un poco
	-- para no quedar dentro de un muro.
	local inner = half - 2
	local position = root.Position
	local y = position.Y
	if y < topY then
		y = topY + 3
	end
	local inside = Vector3.new(
		math.clamp(position.X, -inner, inner),
		y,
		math.clamp(position.Z, centerZ - inner, centerZ + inner)
	)
	if inside ~= position then
		root.CFrame = root.CFrame + (inside - position)
	end

	local height = sniperLock.WallHeight or 24
	local thickness = sniperLock.WallThickness or 2
	local length = (half + thickness) * 2
	local distance = half + thickness / 2

	towerWalls = Instance.new("Folder")
	towerWalls.Name = "MurosTorreLocal"

	local function wall(size, offsetX, offsetZ)
		local part = Instance.new("Part")
		part.Name = "MuroTorre"
		part.Size = size
		part.CFrame = CFrame.new(offsetX, topY + height / 2, centerZ + offsetZ)
		part.Anchored = true
		part.CanCollide = true
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.Parent = towerWalls
	end

	wall(Vector3.new(thickness, height, length), -distance, 0)
	wall(Vector3.new(thickness, height, length), distance, 0)
	wall(Vector3.new(length, height, thickness), 0, -distance)
	wall(Vector3.new(length, height, thickness), 0, distance)
	towerWalls.Parent = workspace
end


----------------------------------------------------------------------
-- Equipar / desequipar
----------------------------------------------------------------------
local function onEquipped(tool)
	currentTool = tool
	equipped = true
	hideToolParts(false)

	-- Puesto fijo: entrar en la mira de inmediato. El movimiento se
	-- aplica segun config: puede quedar fijo o limitado a la torre.
	if scopeLocked then
		buildTowerWalls()
		setAim(true)
		bindLockedCamera()
		applyInitialAim()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.WalkSpeed = sniperLock.WalkSpeed or 0
			humanoid.JumpPower = sniperLock.JumpPower or 0
			humanoid.JumpHeight = 0
			humanoid.AutoRotate = sniperLock.AutoRotate == true
			-- Solo forzar Idle cuando el puesto es realmente inmovil.
			if sniperLock.DisableRunningState == true then
				if humanoid:GetState() ~= Enum.HumanoidStateType.Dead then
					humanoid:ChangeState(Enum.HumanoidStateType.Idle)
				end
			end
		end
	end

	-- En movil las balas ya se ven dentro de la mira.
	hud.Visible = not TouchControls.isTouch()
	scopeLabel.Visible = true
	setTouchButtons(true)
	showControls()
	crosshair.Visible = not aiming
	if RequestStateEvent then
		RequestStateEvent:FireServer()
	end
	updateHUD()
	print("[SniperClient] Rifle equipado: apuntar y disparar activos.")
end

local function onUnequipped(tool)
	removeTowerWalls()
	if aiming then
		setAim(false, true)
	end
	if currentTool == tool then
		currentTool = nil
	end
	equipped = false
	setTouchButtons(false)
	hud.Visible = false
	scopeLabel.Visible = false
	controlsLabel.Visible = false
	crosshair.Visible = false
end

local boundTools = {}
local watchedContainers = {}
local autoEquipAttempted = {}

local function isSniperTool(tool)
	return tool:IsA("Tool")
		and (tool.Name == weapon.ToolName
			or tool:GetAttribute("WeaponType") == "Sniper")
end

local function watchTool(tool)
	if not tool:IsA("Tool") then
		return
	end
	if boundTools[tool] then
		return
	end
	if not isSniperTool(tool) then
		return
	end

	boundTools[tool] = true

	-- Precarga el audio del rifle para que el primer disparo no llegue
	-- tarde por estar cargando el asset.
	task.spawn(function()
		local sounds = {}
		for _, item in ipairs(tool:GetDescendants()) do
			if item:IsA("Sound") and item.SoundId ~= "" then
				table.insert(sounds, item)
			end
		end
		if #sounds > 0 then
			pcall(function()
				ContentProvider:PreloadAsync(sounds)
			end)
		end
	end)

	tool.Equipped:Connect(function()
		onEquipped(tool)
	end)
	tool.Unequipped:Connect(function()
		onUnequipped(tool)
	end)
	tool.Activated:Connect(function()
		-- Con el dedo, tocar la pantalla es apuntar: dispara el boton.
		if not TouchControls.isTouch() then
			requestFire()
		end
	end)

	print("[SniperClient] Rifle detectado en el jugador.")

	if tool.Parent == player.Character then
		onEquipped(tool)
	end
end

local function watchContainer(container)
	if not container then
		return
	end
	if watchedContainers[container] then
		return
	end
	watchedContainers[container] = true

	container.ChildAdded:Connect(function(child)
		if child:IsA("Tool") then
			watchTool(child)
		end
	end)
	for _, child in ipairs(container:GetChildren()) do
		watchTool(child)
	end
end

-- Repaso periodico: si el servidor dejo el rifle en la mochila o el
-- equipado se aplico a medias, esto lo detecta y lo corrige solo.
local function scanTools()
	local character = player.Character
	if character then
		for _, child in ipairs(character:GetChildren()) do
			if child:IsA("Tool") then
				watchTool(child)
			end
		end
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		for _, child in ipairs(backpack:GetChildren()) do
			if child:IsA("Tool") then
				watchTool(child)
			end
		end
	end
end

local function tryAutoEquip()
	if equipped then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end

	local tool = nil
	if character then
		for _, child in ipairs(character:GetChildren()) do
			if isSniperTool(child) then
				tool = child
				break
			end
		end
	end
	if not tool then
		local backpack = player:FindFirstChildOfClass("Backpack")
		if backpack then
			for _, child in ipairs(backpack:GetChildren()) do
				if isSniperTool(child) then
					tool = child
					break
				end
			end
		end
	end
	if not tool then
		return
	end

	if tool.Parent == character then
		onEquipped(tool)
		return
	end
	if autoEquipAttempted[tool] then
		return
	end
	autoEquipAttempted[tool] = true

	local ok, err = pcall(function()
		humanoid:EquipTool(tool)
	end)
	if not ok then
		warn("[SniperClient] No se pudo equipar el rifle: " .. tostring(err))
	end
end

-- Roblox conserva el zoom y la direccion de la camara entre vidas: quien
-- venia de la torre aparecia en primera persona y de espaldas a la pista.
local defaultMinZoom = player.CameraMinZoomDistance
local function faceTrackOnSpawn(character)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	-- Un instante para que la camara ya siga al personaje nuevo.
	task.wait(0.1)
	local camera = workspace.CurrentCamera
	if not root or not camera or equipped or player.Character ~= character then
		return
	end

	local distance = (Config.Runner and Config.Runner.CameraDistance) or 12
	-- Subir el zoom minimo aleja la camara; despues se devuelve el limite
	-- para que el jugador pueda acercarla si quiere.
	player.CameraMinZoomDistance = distance
	local eye = root.Position + Vector3.new(0, distance * 0.4, -distance)
	camera.CFrame = CFrame.lookAt(eye, root.Position + Vector3.new(0, 1.5, 0))
	task.wait(0.2)
	player.CameraMinZoomDistance = defaultMinZoom
end

local function onCharacter(character)
	removeTowerWalls()
	setAim(false, true)
	equipped = false
	currentTool = nil
	aiming = false
	setTouchButtons(false)
	hud.Visible = false
	scopeLabel.Visible = false
	controlsLabel.Visible = false
	crosshair.Visible = false
	workspace.CurrentCamera.FieldOfView = defaultFov
	player.CameraMode = Enum.CameraMode.Classic

	watchContainer(character)
	task.spawn(faceTrackOnSpawn, character)

	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid then
		humanoid.Died:Connect(function()
			setAim(false, true)
		end)
	end
end


----------------------------------------------------------------------
-- Conexiones
----------------------------------------------------------------------
local function bindCamera()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	if not aiming then
		defaultFov = cam.FieldOfView
	end
end

screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutScope)
layoutScope()
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCamera)
bindCamera()

if StateEvent then
	StateEvent.OnClientEvent:Connect(function(newState)
		if typeof(newState) ~= "table" then
			return
		end

		local wasReloading = state.reloading
		state.ammo = tonumber(newState.ammo) or 0
		state.magazine = tonumber(newState.magazine) or combat.MagazineSize
		state.reloadTime = tonumber(newState.reloadTime) or combat.ReloadTime
		state.reloading = newState.reloading == true

		-- Solo se reinicia el contador al ENTRAR en recarga; si el servidor
		-- reenvia estado mientras sigue recargando, no se reinicia el reloj.
		if state.reloading and not wasReloading then
			reloadEndsAt = os.clock() + state.reloadTime
		end

		if typeof(newState.scope) == "number" then
			currentScope = newState.scope
			if aiming then
				workspace.CurrentCamera.FieldOfView = currentScopeData().Zoom
			end
			buildReticle()
		end

		updateHUD()
	end)
end

if HitEvent then
	HitEvent.OnClientEvent:Connect(function(hit)
		if hit ~= true then
			return
		end
		hitMarker.Visible = true
		task.delay(0.12, function()
			hitMarker.Visible = false
		end)
	end)
end

-- Motivo por el que el servidor rechazo el disparo. Antes se perdia en
-- silencio y parecia que el arma no funcionaba.
if ShotResult then
	ShotResult.OnClientEvent:Connect(function(data)
		if typeof(data) ~= "table" or data.ok == true then
			return
		end

		local reason = tostring(data.reason or "desconocido")
		print("[SniperClient] Disparo rechazado: " .. reason)

		if reason == "sin-rifle" then
			showShotToast("EL RIFLE NO ESTA EQUIPADO")
		elseif reason == "recargando" then
			showShotToast("RECARGANDO...")
		elseif reason == "sin-balas" then
			showShotToast(
				if TouchControls.isTouch() then "SIN BALAS - TOCA RECARGAR"
				elseif TouchControls.isGamepad()
					then "SIN BALAS - PULSA " .. string.upper(TouchControls.keyName(padKeys.Reload))
				else "SIN BALAS - PULSA R"
			)
		elseif reason == "cadencia" then
			showShotToast("ESPERA UN MOMENTO")
		elseif reason == "sin-personaje" or reason == "sin-humanoid" then
			showShotToast("PERSONAJE NO DISPONIBLE")
		end
	end)
end

local roleAnnounceToken = 0
local function showRoleText(text)
	if typeof(text) ~= "string" then
		return
	end
	roleAnnounceToken += 1
	local token = roleAnnounceToken

	roleLabel.Text = text
	roleLabel.Visible = true
	local duration = (Config.Role and Config.Role.AnnounceDuration) or 4
	task.delay(duration, function()
		if token == roleAnnounceToken then
			roleLabel.Visible = false
		end
	end)
end

local function onRoleAssigned(data)
	if typeof(data) ~= "table" or typeof(data.name) ~= "string" then
		return
	end
	if data.userId == player.UserId then
		showRoleText("ERES EL FRANCOTIRADOR!")
	else
		showRoleText(string.format("FRANCOTIRADOR: %s", data.name))
	end
end

-- Estos remotes son opcionales para los controles: si aun no existen, se
-- enganchan cuando aparezcan, pero el script NO se detiene esperandolos.
local roleHandlers = {
	SniperAssigned = onRoleAssigned,
	RoleNotice = showRoleText,
}
local function bindRoleEvent(remote)
	local handler = roleHandlers[remote.Name]
	if not handler or not remote:IsA("RemoteEvent") then
		return
	end
	roleHandlers[remote.Name] = nil -- se engancha una sola vez
	remote.OnClientEvent:Connect(handler)
end

remotes.ChildAdded:Connect(bindRoleEvent)
for _, child in ipairs(remotes:GetChildren()) do
	bindRoleEvent(child)
end

RunService.RenderStepped:Connect(function()
	if not equipped then
		return
	end
	if state.reloading then
		local now = os.clock()
		local remaining = math.max(0, reloadEndsAt - now)
		local total = math.max(0.01, state.reloadTime or combat.ReloadTime)
		local progress = math.clamp(1 - remaining / total, 0, 1)
		local dots = string.rep(".", math.floor(now * 3) % 4)
		statusLabel.Text = string.format("RECARGANDO%s  %.1f s", dots, remaining)
		reloadBarBack.Visible = true
		reloadBarFill.Size = UDim2.new(progress, 0, 1, 0)
		if aiming then
			updateScopeAmmo()
		end
	else
		reloadBarBack.Visible = false
	end
end)

player.CharacterAdded:Connect(onCharacter)
if player.Character then
	onCharacter(player.Character)
end

-- El Backpack puede recrearse; se vigila siempre el que exista.
local function watchBackpack()
	watchContainer(player:FindFirstChildOfClass("Backpack"))
end

player.ChildAdded:Connect(function(child)
	if child:IsA("Backpack") then
		watchContainer(child)
	end
end)
watchBackpack()

-- Red de seguridad: cada medio segundo se revisan personaje y mochila.
-- Corrige cualquier ChildAdded que se haya perdido y equipa el rifle si
-- el servidor lo dejo en la mochila.
task.spawn(function()
	while true do
		scanTools()
		watchBackpack()
		tryAutoEquip()
		task.wait(0.5)
	end
end)

updateHUD()

-- Si este mensaje aparece en Output, los controles quedaron conectados.
print(string.format("[SniperClient] Controles listos (v%s).", tostring(Config.Version)))
