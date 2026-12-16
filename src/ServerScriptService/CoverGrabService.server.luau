--[[
	CoverGrabService.server.luau
	Script (servidor) que debe vivir en ServerScriptService.

	Permite agarrar y arrastrar las coberturas destructibles (cajas,
	muros bajos y barriles) sin perder nada de su destruccion.

	En vez de clonar la cobertura o convertirla en un cuerpo fisico, el
	servidor traslada las MISMAS celdas, que siguen ancladas. Asi:

	  - conservan su salud por celda, su etapa visual, sus huecos y sus
	    atributos (no se crea ninguna cobertura nueva);
	  - conservan sus colisiones reales: siguen siendo CanCollide y
	    siguen cortando los disparos;
	  - la destruccion por disparos sigue funcionando igual durante el
	    arrastre, y no hay riesgo de que la cobertura se caiga, se
	    despegue o salga disparada por la fisica.

	El cliente solo pide agarrar/mover/soltar. El servidor valida cada
	paso: distancia al jugador, limites de la pista, velocidad maxima,
	un solo agarre por jugador y solapes con otras coberturas. Todos
	los numeros viven en Config.Grab.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local grab = Config.Grab
local mapConfig = Config.Map

if not grab.Enabled then
	print("[CoverGrabService] Desactivado por Config.Grab.Enabled.")
	return
end

local REMOTES_NAME = "SniperRemotes"
local MAP_NAME = "FrancotiradorMapa"
local COVERS_FOLDER = "Coberturas"

-- Carpetas que no cuentan como obstaculo al mover una cobertura: el
-- suelo, las barandillas, las marcas, la salida, el puesto, los
-- escombros y las minas. Cualquier otra parte solida bloquea el paso.
local IGNORED_NAMES = {
	Pista = true,
	Barandillas = true,
	Marcas = true,
	Salida = true,
	PuestoFrancotirador = true,
	EscombrosServidor = true,
	EscombrosCliente = true,
	Minas = true,
}

local sessions = {} -- [model] = session
local playerSessions = {} -- [player] = session


----------------------------------------------------------------------
-- Remotes
----------------------------------------------------------------------
local function getRemotes()
	local remotes = ReplicatedStorage:FindFirstChild(REMOTES_NAME)
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = REMOTES_NAME
		remotes.Parent = ReplicatedStorage
	end
	return remotes
end


local function getRemote(name)
	local remotes = getRemotes()
	local remote = remotes:FindFirstChild(name)
	if not remote then
		remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = remotes
	end
	return remote
end


local GrabStart = getRemote(grab.StartRemote or "CoverGrabStart")
local GrabMove = getRemote(grab.MoveRemote or "CoverGrabMove")
local GrabStop = getRemote(grab.StopRemote or "CoverGrabStop")
local GrabState = getRemote(grab.StateRemote or "CoverGrabState")


----------------------------------------------------------------------
-- Utilidades
----------------------------------------------------------------------
local function getPlayerRoot(player)
	if not player or not player.Parent then
		return nil
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	return root
end


local function getCoversFolder()
	local mapRoot = Workspace:FindFirstChild(MAP_NAME)
	return mapRoot and mapRoot:FindFirstChild(COVERS_FOLDER)
end


local function isGrabbable(model)
	if model == nil or not model:IsA("Model") or model.Parent == nil then
		return false
	end
	-- DestructibleCover se escribe al construir el mapa. Como el .rbxlx
	-- no conserva atributos, CoverType (reparado por tagExisting) sirve
	-- como respaldo en el primer Play.
	local isCover = model:GetAttribute("DestructibleCover") == true
		or typeof(model:GetAttribute("CoverType")) == "string"
	if not isCover then
		return false
	end
	if model:GetAttribute("Collapsing") == true then
		return false
	end
	local folder = getCoversFolder()
	return folder ~= nil and model:IsDescendantOf(folder)
end


local function collectCells(model)
	local cells = {}
	for _, child in ipairs(model:GetChildren()) do
		if child:IsA("BasePart") and child:GetAttribute("CoverCell") then
			table.insert(cells, child)
		end
	end
	return cells
end


-- Centro real de la cobertura a partir de sus celdas. No se usa
-- Model:GetPivot() porque el pivote de un modelo sin PrimaryPart puede
-- quedar desfasado despues de mover las celdas; el promedio de las
-- celdas siempre sigue la posicion real.
local function getCoverCenter(model, cells)
	local sum = Vector3.zero
	local count = 0
	for _, cell in ipairs(cells) do
		sum += cell.Position
		count += 1
	end
	if count == 0 then
		return model:GetPivot().Position
	end
	return sum / count
end


local function isIgnoredPart(part)
	local node = part
	while node and node ~= Workspace do
		-- Se compara el nombre sin importar la clase: la pista, el
		-- puesto y demas pueden ser Folder o Model segun la version.
		if IGNORED_NAMES[node.Name] then
			return true
		end
		node = node.Parent
	end
	return false
end


----------------------------------------------------------------------
-- Solapes
----------------------------------------------------------------------
-- Se comprueba una caja del tamano de la cobertura en la posicion
-- pedida. Se excluyen la propia cobertura y los personajes (empujar a
-- un jugador es parte del juego), y se ignoran las carpetas decorativas.
local function isBlocked(session, position)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true

	local exclude = { session.model }
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	params.FilterDescendantsInstances = exclude

	local pad = grab.OverlapPadding
	local size = session.extents + Vector3.new(pad * 2, 0, pad * 2)
	local parts = Workspace:GetPartBoundsInBox(CFrame.new(position), size, params)
	for _, part in ipairs(parts) do
		if not isIgnoredPart(part) then
			return true
		end
	end
	return false
end


local function clampToTrack(position, session)
	local halfWidth = mapConfig.TrackWidth / 2 - grab.TrackMargin
	return Vector3.new(
		math.clamp(position.X, -halfWidth, halfWidth),
		session.y,
		math.clamp(position.Z, grab.MinZ, grab.MaxZ)
	)
end


-- Traslada las celdas ancladas el mismo delta. Solo se mueve en X/Z y
-- se conserva la rotacion original de cada celda (los barriles van
-- girados y no deben enderezarse). Las celdas ya destruidas no existen
-- y simplemente se saltan.
local function moveCells(session, newPosition)
	local delta = newPosition - session.position
	if delta.Magnitude < 0.0001 then
		return
	end
	for _, cell in ipairs(session.cells) do
		if cell.Parent and cell:GetAttribute("CoverCell") then
			cell.CFrame = cell.CFrame + delta
		end
	end
	session.position = newPosition
end


-- Aplica un destino validado: distancia al jugador, velocidad, limites
-- de la pista y solapes. Si el destino completo choca, intenta deslizar
-- solo en X y luego solo en Z.
local function tryApply(session, requested, dt)
	local target = clampToTrack(requested, session)

	local root = getPlayerRoot(session.player)
	if root then
		local playerFlat = Vector3.new(root.Position.X, target.Y, root.Position.Z)
		local delta = target - playerFlat
		local distance = delta.Magnitude
		if distance > grab.MaxDragDistance then
			target = playerFlat + delta.Unit * grab.MaxDragDistance
		end
	end

	-- Un paso como maximo por actualizacion: evita teletransportes si el
	-- raton salta o el cliente miente.
	local step = Vector3.new(target.X - session.position.X, 0, target.Z - session.position.Z)
	local maxStep = math.min(grab.MaxMoveStep, grab.DragSpeed * dt)
	if step.Magnitude > maxStep then
		step = step.Unit * maxStep
		target = session.position + Vector3.new(step.X, 0, step.Z)
	end

	-- La distancia al jugador o el paso pueden haber sacado el destino
	-- de la pista: se vuelve a limitar antes de comprobar solapes.
	target = clampToTrack(target, session)

	local candidates = {
		target,
		Vector3.new(target.X, target.Y, session.position.Z),
		Vector3.new(session.position.X, target.Y, target.Z),
	}
	for _, candidate in ipairs(candidates) do
		local moveDelta = candidate - session.position
		if moveDelta.Magnitude > 0.0001 and not isBlocked(session, candidate) then
			moveCells(session, candidate)
			return true
		end
	end
	return false
end


----------------------------------------------------------------------
-- Agarrar
----------------------------------------------------------------------
local function startSession(player, model)
	local root = getPlayerRoot(player)
	if not root then
		return false, "sin personaje"
	end

	local cells = collectCells(model)
	if #cells == 0 then
		return false, "sin celdas"
	end

	local center = getCoverCenter(model, cells)
	local playerFlat = Vector3.new(root.Position.X, 0, root.Position.Z)
	local coverFlat = Vector3.new(center.X, 0, center.Z)
	if (coverFlat - playerFlat).Magnitude > grab.MaxDistance then
		return false, "lejos"
	end

	local session = {
		model = model,
		player = player,
		cells = cells,
		extents = model:GetExtentsSize(),
		y = center.Y,
		position = center,
		active = true,
		startedAt = os.clock(),
		lastMove = os.clock(),
	}

	sessions[model] = session
	playerSessions[player] = session
	model:SetAttribute("GrabbedBy", player.UserId)
	return true, session
end


----------------------------------------------------------------------
-- Soltar
----------------------------------------------------------------------
local function endSession(session, reason)
	if not session or not session.active then
		return
	end
	session.active = false

	if sessions[session.model] == session then
		sessions[session.model] = nil
	end
	if playerSessions[session.player] == session then
		playerSessions[session.player] = nil
	end

	local model = session.model
	if model and model.Parent then
		pcall(function()
			model:SetAttribute("GrabbedBy", nil)
		end)
	end

	if session.player and session.player.Parent then
		GrabState:FireClient(session.player, {
			model = model,
			started = false,
			reason = reason or "soltada",
		})
	end
end


----------------------------------------------------------------------
-- Eventos
----------------------------------------------------------------------
GrabStart.OnServerEvent:Connect(function(player, requested)
	if typeof(requested) ~= "Instance" or not requested:IsA("Model") then
		return
	end
	if not isGrabbable(requested) then
		GrabState:FireClient(player, {
			model = requested,
			started = false,
			reason = "no se puede",
		})
		return
	end
	if sessions[requested] then
		GrabState:FireClient(player, {
			model = requested,
			started = false,
			reason = "ocupada",
		})
		return
	end
	if playerSessions[player] then
		endSession(playerSessions[player], "nueva")
	end

	local ok, result = startSession(player, requested)
	if not ok then
		GrabState:FireClient(player, {
			model = requested,
			started = false,
			reason = result,
		})
		return
	end

	local session = result
	GrabState:FireClient(player, {
		model = requested,
		started = true,
		y = session.y,
	})
end)


GrabMove.OnServerEvent:Connect(function(player, requested, target)
	if typeof(requested) ~= "Instance" or typeof(target) ~= "Vector3" then
		return
	end
	local session = sessions[requested]
	if not session or not session.active or session.player ~= player then
		return
	end
	if not session.model or not session.model.Parent
		or session.model:GetAttribute("Collapsing") == true then
		endSession(session, "fin")
		return
	end

	local now = os.clock()
	local minInterval = 1 / math.max(1, grab.ServerMoveRate)
	if now - session.lastMove < minInterval then
		return
	end
	local dt = math.clamp(now - session.lastMove, 0.01, 0.2)
	session.lastMove = now
	tryApply(session, target, dt)
end)


GrabStop.OnServerEvent:Connect(function(player, requested)
	if typeof(requested) ~= "Instance" then
		return
	end
	local session = sessions[requested]
	if session and session.player == player then
		endSession(session, "soltada")
	end
end)


Players.PlayerRemoving:Connect(function(player)
	local session = playerSessions[player]
	if session then
		endSession(session, "salida")
	end
end)


----------------------------------------------------------------------
-- Revision de seguridad
----------------------------------------------------------------------
-- Si el jugador muere, se aleja, el modelo empieza a colapsar o pasa
-- demasiado tiempo, la cobertura se suelta sola.
task.spawn(function()
	while true do
		task.wait(math.max(0.05, grab.CheckInterval))
		local now = os.clock()
		for _, session in pairs(sessions) do
			if session.active then
				local keep = true
				if not session.model or not session.model.Parent then
					keep = false
				elseif session.model:GetAttribute("Collapsing") == true then
					keep = false
				elseif now - session.startedAt > grab.MaxHoldTime then
					keep = false
				else
					local root = getPlayerRoot(session.player)
					if not root then
						keep = false
					else
						local playerFlat = Vector3.new(root.Position.X, session.y, root.Position.Z)
						if (session.position - playerFlat).Magnitude > grab.MaxDragDistance + 2 then
							keep = false
						end
					end
				end
				if not keep then
					endSession(session, "fin")
				end
			end
		end
	end
end)


print("[CoverGrabService] Agarre de coberturas activo (mantener E).")
