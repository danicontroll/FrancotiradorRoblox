--[[
	RoleService.luau
	ModuleScript (servidor) que debe vivir en ServerScriptService.

	Implementa D-10: cuando el puesto esta vacio, el PRIMER jugador que
	entra en la zona de captura se convierte en el francotirador y recibe
	el unico rifle. Funciona tambien con un solo jugador.

	Reglas de esta version:
	  - El puesto se toma al tocar la zona de captura (toda la plataforma).
	  - Mientras haya francotirador, nadie mas puede reclamar el puesto.
	  - Si el francotirador sale del servidor, el puesto queda libre.
	  - Si el francotirador reaparece, recupera su rifle automaticamente.

	El cliente NO puede pedir el puesto: solo recibe el aviso para mostrar
	el nombre del nuevo francotirador. El relevo (D-02) y las rondas
	llegaran en la siguiente etapa.

]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local capture = Config.Capture
local role = Config.Role

local REMOTES_NAME = "SniperRemotes"

local RoleService = {}

local sniper = nil
local api = nil
local started = false
local zoneConnections = {}
local sniperCharacterConnection = nil
local sniperTouchConnections = {}
local assignPost


----------------------------------------------------------------------
-- Aviso a todos los clientes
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


----------------------------------------------------------------------
-- Estado del puesto
----------------------------------------------------------------------
local function clearSniperConnection()
	if sniperCharacterConnection then
		sniperCharacterConnection:Disconnect()
		sniperCharacterConnection = nil
	end
	for _, conn in ipairs(sniperTouchConnections) do
		conn:Disconnect()
	end
	table.clear(sniperTouchConnections)
end

local function releasePost()
	clearSniperConnection()

	local previous = sniper
	sniper = nil

	if api then
		if previous then
			api.removeSniperRifle(previous)
		end
		api.setPostVisible(true)
	end
end

----------------------------------------------------------------------
-- Deteccion del jugador que toca la zona
----------------------------------------------------------------------
local function getPlayerFromHit(hit)
	if not hit then
		return nil
	end

	local character = hit:FindFirstAncestorOfClass(""Model"")
	if not character then
		return nil
	end

	local humanoid = character:FindFirstChildOfClass(""Humanoid"")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end

	return Players:GetPlayerFromCharacter(character)
end
-- Entrega el puesto a un jugador concreto. La usan el reclamo normal y la API forceSniper (pruebas/futuro sistema de rondas).
local function bindSniperReliefTouches(player)
	for _, conn in ipairs(sniperTouchConnections) do
		conn:Disconnect()
	end
	table.clear(sniperTouchConnections)

	local function hookCharacter(character)
		for _, conn in ipairs(sniperTouchConnections) do
			conn:Disconnect()
		end
		table.clear(sniperTouchConnections)
		if not character then
			return
		end

		local function onHit(hit)
			if not capture.ClaimOnTouch or capture.AllowReliefTouch == false then
				return
			end
			if not api or not started or sniper ~= player then
				return
			end
			local other = getPlayerFromHit(hit)
			if other and other ~= player then
				assignPost(other)
			end
		end

		for _, desc in ipairs(character:GetDescendants()) do
			if desc:IsA("BasePart") then
				table.insert(sniperTouchConnections, desc.Touched:Connect(onHit))
			end
		end
		table.insert(sniperTouchConnections, character.DescendantAdded:Connect(function(desc)
			if desc:IsA("BasePart") then
				table.insert(sniperTouchConnections, desc.Touched:Connect(onHit))
			end
		end))
	end

	hookCharacter(player.Character)
end

assignPost = function(player)
	if not api or not started then
		return false
	end
	if not player or not player.Parent then
		return false
	end

	local previous = sniper
	if previous and previous ~= player then
		api.removeSniperRifle(previous)
	end

	-- Se marca antes de entregar el rifle para que un segundo Touched o
	-- la comprobacion por posicion no intenten reclamar el puesto a la vez.
	sniper = player
	if not api.giveSniperRifle(player) then
		sniper = previous
		if previous and previous ~= player then
			api.giveSniperRifle(previous)
		end
		warn("[RoleService] No se pudo entregar el rifle a " .. player.Name)
		return false
	end
	api.setPostVisible(false)

	-- Reequipado de seguridad: si el primer equipado no se aplico, se
	-- repite poco despues. El jugador no tiene que buscar el rifle.
	task.delay(0.5, function()
		if sniper == player and api then
			api.giveSniperRifle(player)
		end
	end)

	RoleEvent:FireAllClients({
		userId = player.UserId,
		name = player.Name,
	})
	print(string.format("[RoleService] Puesto tomado por %s.", player.Name))

	-- Si el francotirador muere y reaparece, vuelve a recibir el rifle.
	clearSniperConnection()
	sniperCharacterConnection = player.CharacterAdded:Connect(function(character)
		if sniper ~= player then
			return
		end
		task.wait(role.RespawnRifleDelay)
		if sniper == player and player.Character == character then
			api.giveSniperRifle(player)
			bindSniperReliefTouches(player)
		end
	end)
	bindSniperReliefTouches(player)

	return true
end

local function claimPost(player)
	if sniper or not api or not started then
		return false
	end
	return assignPost(player)
end


----------------------------------------------------------------------
-- Respaldo por posicion (no depende de tags ni de Touched)
----------------------------------------------------------------------
local function findZoneByName()
	local map = Workspace:FindFirstChild("FrancotiradorMapa")
	local post = map and map:FindFirstChild("PuestoFrancotirador")
	local zone = post and post:FindFirstChild("ZonaCaptura")
	if not (zone and zone:IsA("BasePart")) then
		return nil
	end

	if not CollectionService:HasTag(zone, "CaptureZone") then
		CollectionService:AddTag(zone, "CaptureZone")
	end
	return zone
end

local function playerInsideZone(zone, player)
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return false
	end

	-- La zona cubre la plataforma (y se amplia por config). Se acepta al
	-- jugador que esta de pie sobre la plataforma o dentro del volumen.
	local offset = zone.CFrame:PointToObjectSpace(root.Position)
	local half = zone.Size * 0.5
	local radius = math.max(half.X, capture.ClaimRadius or 0)
	local height = half.Y + (capture.ClaimVerticalTolerance or 4)
	return math.abs(offset.X) <= radius
		and math.abs(offset.Z) <= radius
		and math.abs(offset.Y) <= height
end

local function tryClaimFromOverlap()
	if not capture.ClaimOnTouch or not api or not started then
		return
	end

	local zone = findZoneByName()
	if not zone then
		return
	end

	for _, player in ipairs(Players:GetPlayers()) do
		if playerInsideZone(zone, player) then
			if not sniper then
				if claimPost(player) then
					return
				end
			elseif capture.AllowReliefTouch ~= false and player ~= sniper then
				if assignPost(player) then
					return
				end
			end
		end
	end
end


----------------------------------------------------------------------
-- Deteccion del jugador que toca la zona
----------------------------------------------------------------------
local function getPlayerFromHit(hit)
	if not hit then
		return nil
	end

	local character = hit:FindFirstAncestorOfClass("Model")
	if not character then
		return nil
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end

	return Players:GetPlayerFromCharacter(character)
end

local function bindZone(zone)
	if not zone or not zone:IsA("BasePart") or zoneConnections[zone] then
		return
	end

	zoneConnections[zone] = zone.Touched:Connect(function(hit)
		if not capture.ClaimOnTouch or not api or not started then
			return
		end
		local player = getPlayerFromHit(hit)
		if not player then
			return
		end

		if not sniper then
			claimPost(player)
			return
		end

		-- Relevo: otro jugador toca al francotirador en la torre y toma su lugar.
		if sniper ~= player and (capture.AllowReliefTouch ~= false) then
			assignPost(player)
		end
	end)
end

local function bindTaggedZones()
	for _, zone in ipairs(CollectionService:GetTagged("CaptureZone")) do
		bindZone(zone)
	end
end

-- Respaldo extra: tocar la plataforma/base de la torre tambien cuenta.
local function bindPlatformFallback()
	local map = Workspace:FindFirstChild("FrancotiradorMapa")
	local post = map and map:FindFirstChild("PuestoFrancotirador")
	if not post then
		return
	end
	for _, name in ipairs({ "Plataforma", "Peldano_1", "Peldano_2", "Peldano_3", "Peldano_4", "Peldano_5", "Peldano_6" }) do
		local part = post:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			bindZone(part)
		end
	end
end


----------------------------------------------------------------------
-- API publica
----------------------------------------------------------------------
function RoleService.getSniper()
	return sniper
end


-- Fuerza el puesto a un jugador concreto, aunque ya haya francotirador.
-- Pensado para pruebas y el futuro sistema de rondas: el relevo
-- le quita el rifle al anterior y se lo entrega al nuevo.
function RoleService.forceSniper(player)
	return assignPost(player)
end

function RoleService.start(weaponApi)
	if started then
		return
	end
	started = true
	api = weaponApi

	bindTaggedZones()
	bindZone(findZoneByName())
	bindPlatformFallback()

	-- El mapa puede construirse despues que este modulo: la zona puede
	-- aparecer ya etiquetada en cualquier momento.
	CollectionService:GetInstanceAddedSignal("CaptureZone"):Connect(bindZone)

	-- Respaldo: aunque Touched o el tag fallen, si hay un jugador dentro
	-- de la zona el puesto se reclama igualmente.
	task.spawn(function()
		local waited = 0
		local warned = false
		local interval = capture.ClaimCheckInterval or 0.25

		while started do
			local zone = findZoneByName()
			bindZone(zone)
			bindPlatformFallback()
			tryClaimFromOverlap()

			if not zone and not warned and waited >= 10 then
				warned = true
				warn("[RoleService] No encontre ZonaCaptura: D-10 no puede reclamar el puesto.")
			end

			waited += interval
			task.wait(interval)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		if player == sniper then
			releasePost()
		end
	end)

	if capture.ClaimOnTouch == false then
		print("[RoleService] Activo: reclamo automatico desactivado; el puesto solo se asigna por API.")
	else
		print("[RoleService] Activo: el primer jugador que llegue al puesto lo toma.")
	end
end

return RoleService



