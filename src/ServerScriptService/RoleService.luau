--[[
	RoleService.luau
	ModuleScript (servidor) que debe vivir en ServerScriptService.

	Decide quien es el francotirador (D-10 y D-02):
	  - Puesto vacio: lo toma el primero que pisa la plataforma.
	  - Puesto ocupado: solo cambia de manos si otro jugador TOCA al
	    francotirador (distancia <= Config.Role.TouchDistance) dentro de la
	    plataforma. Llegar arriba no basta.
	  - Tras un relevo, el anterior reaparece en la salida sin rifle, el
	    nuevo recibe el cargador lleno y la pista se repara.
	  - El nuevo francotirador no puede ser relevado durante unos segundos
	    (ReliefGrace, mas cuanta mas gente haya).
	  - Si el francotirador muere, sale del servidor o no dispara en
	    AfkTimeout segundos habiendo rivales, el puesto queda libre.

	Todo se comprueba por posicion en un unico bucle del servidor. No se usa
	Touched: es poco fiable con personajes y daria dos caminos que mantener.
	El cliente NO puede pedir el puesto: solo recibe avisos.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local MapBuilder = require(script.Parent:WaitForChild("MapBuilder"))
local CoverDestruction = require(script.Parent:WaitForChild("CoverDestructionService"))
local ScoreService = require(script.Parent:WaitForChild("ScoreService"))
local MatchStats = require(script.Parent:WaitForChild("MatchStats"))

local capture = Config.Capture
local role = Config.Role

local REMOTES_NAME = "SniperRemotes"

local RoleService = {}

local api = nil
local started = false

local sniper = nil
local graceUntil = 0
local lastActivity = 0
local afkWarned = false
local lastRepair = -math.huge

-- Personaje que debe volver a la salida. Mientras siga en pie (el nuevo
-- tarda un instante en cargar) no puede reclamar el puesto: sin esto, el
-- relevado lo recuperaria en la siguiente comprobacion.
local exiled = {}


----------------------------------------------------------------------
-- Avisos a los clientes
----------------------------------------------------------------------
local remotes = ReplicatedStorage:FindFirstChild(REMOTES_NAME)
if not remotes then
	remotes = Instance.new("Folder")
	remotes.Name = REMOTES_NAME
	remotes.Parent = ReplicatedStorage
end

local function getRemote(name)
	local remote = remotes:FindFirstChild(name)
	if not remote then
		remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = remotes
	end
	return remote
end

local RoleEvent = getRemote("SniperAssigned")
local NoticeEvent = getRemote("RoleNotice")


----------------------------------------------------------------------
-- Utilidades
----------------------------------------------------------------------
local function getAliveRoot(player)
	local character = player and player.Character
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

local function findZone()
	local map = Workspace:FindFirstChild("FrancotiradorMapa")
	local post = map and map:FindFirstChild("PuestoFrancotirador")
	local zone = post and post:FindFirstChild("ZonaCaptura")
	if zone and zone:IsA("BasePart") then
		return zone
	end
	return nil
end

local function isInsideZone(zone, root)
	local offset = zone.CFrame:PointToObjectSpace(root.Position)
	local half = zone.Size * 0.5
	local margin = capture.ZoneMargin or 0
	return math.abs(offset.X) <= half.X + margin
		and math.abs(offset.Z) <= half.Z + margin
		and math.abs(offset.Y) <= half.Y + (capture.ClaimVerticalTolerance or 4)
end

-- Root del jugador si puede tomar el puesto en este momento.
local function getCandidateRoot(player, zone)
	if exiled[player] and exiled[player] == player.Character then
		return nil
	end
	local root = getAliveRoot(player)
	if root and isInsideZone(zone, root) then
		return root
	end
	return nil
end

local function hasRivals()
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= sniper and getAliveRoot(player) then
			return true
		end
	end
	return false
end


----------------------------------------------------------------------
-- Cambios de puesto
----------------------------------------------------------------------
local function sendToStart(player)
	local character = player.Character
	exiled[player] = character

	task.spawn(function()
		-- Un personaje nuevo aparece en la salida con la camara, la mira y
		-- la velocidad normales: no hay que deshacer el estado a mano.
		local ok, err = pcall(function()
			player:LoadCharacterAsync()
		end)
		if not ok and player.Parent then
			warn("[RoleService] No se pudo recargar a " .. player.Name .. ": " .. tostring(err))
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid.Health = 0
			end
		end
	end)
end

-- reason es el motivo que aparece en el informe de MatchStats.
local function releasePost(reason)
	local previous = sniper
	sniper = nil
	ScoreService.setSniper(nil)
	MatchStats.postChanged(nil, reason)
	if previous then
		api.removeSniperRifle(previous)
	end
	api.setPostVisible(true)
end

local function getGrace()
	local crowd = math.max(0, #Players:GetPlayers() - role.GraceFreePlayers)
	return role.ReliefGrace + crowd * role.GracePerPlayer
end

-- Si la ultima fue hace poco no se repite: lo hara el siguiente relevo, y
-- lo roto vuelve igualmente por la cola de restauracion.
local function repairMap()
	local now = os.clock()
	if now - lastRepair < role.RepairInterval then
		return
	end
	lastRepair = now

	CoverDestruction.ClearDebris()
	MapBuilder.resetCovers()

	local resetMines = script.Parent:FindFirstChild("MineReset")
	if resetMines and resetMines:IsA("BindableFunction") then
		resetMines:Invoke()
	end
end

local function assignPost(player)
	if not api or not started or not player or not player.Parent then
		return false
	end
	if player == sniper then
		return true
	end

	-- Primero se entrega el rifle nuevo: si falla, el puesto no cambia.
	if not api.giveSniperRifle(player) then
		warn("[RoleService] No se pudo entregar el rifle a " .. player.Name)
		return false
	end
	api.resetWeapon(player)

	local previous = sniper
	local now = os.clock()
	sniper = player
	graceUntil = now + getGrace()
	lastActivity = now
	afkWarned = false
	ScoreService.setSniper(player)
	MatchStats.postChanged(player, "relevo")
	ScoreService.addPostTaken(player, previous ~= nil)
	api.setPostVisible(false)

	RoleEvent:FireAllClients({
		userId = player.UserId,
		name = player.Name,
	})
	print(string.format("[RoleService] Puesto tomado por %s.", player.Name))

	-- Reequipado de seguridad: si el primer equipado no se aplico, se
	-- repite poco despues. El jugador no tiene que buscar el rifle.
	task.delay(0.5, function()
		if sniper == player then
			api.giveSniperRifle(player)
		end
	end)

	if previous then
		api.removeSniperRifle(previous)
		NoticeEvent:FireClient(previous, "TE TOCARON: VUELVES A LA SALIDA")
		sendToStart(previous)
		repairMap()
	end
	return true
end


----------------------------------------------------------------------
-- Comprobacion periodica
----------------------------------------------------------------------
-- Devuelve true si el puesto quedo libre por inactividad. Sin rivales el
-- contador no avanza: nadie espera el puesto.
local function checkInactivity(now)
	local timeout = role.AfkTimeout or 0
	if timeout <= 0 then
		return false
	end
	if not hasRivals() then
		lastActivity = now
		afkWarned = false
		return false
	end

	local idle = now - lastActivity
	if idle >= timeout then
		local previous = sniper
		releasePost("inactividad")
		NoticeEvent:FireAllClients("PUESTO LIBRE: EL PRIMERO QUE LLEGUE LO TOMA")
		NoticeEvent:FireClient(previous, "PUESTO PERDIDO POR INACTIVIDAD")
		sendToStart(previous)
		return true
	end

	local warning = role.AfkWarning or 0
	if not afkWarned and idle >= timeout - warning then
		afkWarned = true
		NoticeEvent:FireClient(
			sniper,
			string.format("DISPARA O PERDERAS EL PUESTO EN %d s", warning)
		)
	end
	return false
end

local function checkRelief(now, zone, sniperRoot)
	if capture.AllowReliefTouch == false or now < graceUntil then
		return
	end

	local closest = nil
	local closestDistance = role.TouchDistance or 6
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= sniper then
			local root = getCandidateRoot(player, zone)
			if root then
				local distance = (root.Position - sniperRoot.Position).Magnitude
				if distance <= closestDistance then
					closest = player
					closestDistance = distance
				end
			end
		end
	end

	if closest then
		assignPost(closest)
	end
end

local function checkEmptyPost(zone)
	if not capture.ClaimOnTouch then
		return
	end
	for _, player in ipairs(Players:GetPlayers()) do
		if getCandidateRoot(player, zone) and assignPost(player) then
			return
		end
	end
end

local function step()
	local zone = findZone()
	if not zone then
		return
	end

	local now = os.clock()
	if not sniper then
		checkEmptyPost(zone)
		return
	end

	local sniperRoot = getAliveRoot(sniper)
	if not sniperRoot then
		-- Murio o reinicio su personaje: pierde el puesto y Roblox lo hace
		-- reaparecer en la salida.
		releasePost("muerte")
		NoticeEvent:FireAllClients("PUESTO LIBRE: EL PRIMERO QUE LLEGUE LO TOMA")
		return
	end

	if not checkInactivity(now) then
		checkRelief(now, zone, sniperRoot)
	end
end


----------------------------------------------------------------------
-- API publica
----------------------------------------------------------------------
function RoleService.getSniper()
	return sniper
end

-- WeaponService lo llama en cada disparo aceptado.
function RoleService.notifyShot(player)
	if player == sniper then
		lastActivity = os.clock()
		afkWarned = false
	end
end

function RoleService.start(weaponApi)
	if started then
		return
	end
	started = true
	api = weaponApi

	Players.PlayerRemoving:Connect(function(player)
		exiled[player] = nil
		if player == sniper then
			releasePost("se fue")
			NoticeEvent:FireAllClients("PUESTO LIBRE: EL PRIMERO QUE LLEGUE LO TOMA")
		end
	end)

	task.spawn(function()
		local lastError = nil
		while started do
			-- Un fallo puntual no debe detener el bucle: sin el, nadie mas
			-- podria tomar el puesto. Cada error distinto se avisa una vez.
			local ok, err = pcall(step)
			if not ok and err ~= lastError then
				lastError = err
				warn("[RoleService] Error al revisar el puesto: " .. tostring(err))
			end
			task.wait(capture.ClaimCheckInterval or 0.1)
		end
	end)

	print("[RoleService] Activo: puesto por llegada y relevo por contacto.")
end

return RoleService
