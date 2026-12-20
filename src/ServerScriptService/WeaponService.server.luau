--[[
	WeaponService.server.luau
	Script (servidor) que debe vivir en ServerScriptService.

	Responsabilidades:
	  - Crear el rifle (Tool) a partir de Config.
	  - Colocar el rifle fisico de exhibicion arriba de la rampa.
	  - Dar el rifle unico al francotirador que asigne RoleService (D-10).
	  - Disparar SIEMPRE desde el servidor: valida cargador, cadencia,
	    recarga, alcance de la mira y hace el raycast.
	  - Replicar el estado (balas / recarga / mira) al cliente.

	El cliente solo pide ("quiero disparar a este punto") y dibuja el zoom.
	Ningun dano se calcula en el cliente.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local CoverDestruction = require(script.Parent:WaitForChild("CoverDestructionService"))
local SpawnProtection = require(script.Parent:WaitForChild("SpawnProtection"))
local ScoreService = require(script.Parent:WaitForChild("ScoreService"))

local combat = Config.Combat
local weapon = Config.Weapon
local destruction = Config.Destruction
local capture = Config.Capture
local laserConfig = weapon.Laser or {}
local lockConfig = weapon.SniperLock or {}

local REMOTES_NAME = "SniperRemotes"
local POST_DISPLAY_NAME = "RifleDelPuesto"


----------------------------------------------------------------------
-- Remotes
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

local FireEvent = getRemote("Fire")
local ReloadEvent = getRemote("Reload")
local ScopeEvent = getRemote("SetScope")
local StateEvent = getRemote("WeaponState")
local HitEvent = getRemote("HitConfirm")
local RequestStateEvent = getRemote("RequestState")
-- Respuesta del servidor a cada disparo. Permite distinguir "el clic no
-- llego" de "el servidor rechazo el disparo" sin adivinar.
local ShotResult = getRemote("ShotResult")
-- Punto de mira del laser. El cliente envia el punto al que mira y si el
-- laser debe estar activo; el servidor calcula el impacto real.
local LaserAimEvent = getRemote("LaserAim")

-- RoleService se carga DESPUES de crear los remotes. Si el modulo faltara
-- o fallara, el rifle y sus controles siguen funcionando (modo prueba con
-- GiveOnSpawn); D-10 solo se desactiva y se avisa en Output.
local RoleService = nil
local roleModule = script.Parent:FindFirstChild("RoleService")
if roleModule and roleModule:IsA("ModuleScript") then
	local ok, result = pcall(require, roleModule)
	if ok then
		RoleService = result
	else
		warn("[WeaponService] RoleService no cargo: " .. tostring(result))
	end
else
	warn("[WeaponService] Falta RoleService: el puesto no se asignara.")
end


----------------------------------------------------------------------
-- Estado por jugador
----------------------------------------------------------------------
local states = {}
local reloadCounter = 0

-- Jugadores fijados en el puesto de francotirador. Guarda una sola vez los
-- valores originales para devolverlos cuando dejen de serlo.
local lockedPlayers = {}

-- Bajar WalkSpeed no basta: si el Humanoid ya estaba en estado Running,
-- Roblox sigue reproduciendo la animacion de carrera. Se desactivan estos
-- estados mientras dure el bloqueo y se restauran al liberarlo.
local BLOCKED_HUMANOID_STATES = {
	Enum.HumanoidStateType.Running,
	Enum.HumanoidStateType.RunningNoPhysics,
	Enum.HumanoidStateType.Climbing,
	Enum.HumanoidStateType.Swimming,
}

local function newState()
	return {
		ammo = combat.MagazineSize,
		reloading = false,
		reloadToken = 0,
		scope = weapon.DefaultScope,
		lastShot = 0,
	}
end

local function getScope(state)
	return weapon.Scopes[state.scope] or weapon.Scopes[1]
end

local function sendState(player, state)
	StateEvent:FireClient(player, {
		ammo = state.ammo,
		magazine = combat.MagazineSize,
		reloading = state.reloading,
		reloadTime = combat.ReloadTime,
		scope = state.scope,
	})
end


----------------------------------------------------------------------
-- Puesto fijo: inmovilizar al francotirador
----------------------------------------------------------------------
-- El servidor es el unico que puede fijar el personaje. Se guardan los
-- valores originales la primera vez y se reafirman periodicamente para
-- que ningun cambio local deje al jugador moverse.
local function applySniperLock(player)
	if not lockConfig.Enabled then
		return
	end
	local character = player and player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root then
		return
	end

	if not lockedPlayers[player] then
		local savedStates = {}
		for index, state in ipairs(BLOCKED_HUMANOID_STATES) do
			savedStates[index] = humanoid:GetStateEnabled(state)
		end
		lockedPlayers[player] = {
			walkSpeed = humanoid.WalkSpeed,
			jumpPower = humanoid.JumpPower,
			jumpHeight = humanoid.JumpHeight,
			autoRotate = humanoid.AutoRotate,
			anchored = root.Anchored,
			statesEnabled = savedStates,
		}
	end

	humanoid.WalkSpeed = lockConfig.WalkSpeed or 0
	humanoid.JumpPower = lockConfig.JumpPower or 0
	humanoid.JumpHeight = 0
	humanoid.AutoRotate = lockConfig.AutoRotate == true

	if lockConfig.DisableRunningState == true then
		for _, state in ipairs(BLOCKED_HUMANOID_STATES) do
			humanoid:SetStateEnabled(state, false)
		end
		if humanoid:GetState() ~= Enum.HumanoidStateType.Dead then
			humanoid:ChangeState(Enum.HumanoidStateType.Idle)
		end
	end

	if lockConfig.AnchorRoot == true then
		root.Anchored = true
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end

	-- Limitar al espacio de la torre/plataforma: puede moverse ahi, pero no
	-- salir a la pista. Si se pasa del borde o cae, se coloca de vuelta.
	if lockConfig.ConfineToTower == true then
		local mapConfig = Config.Map
		local sniper = mapConfig and mapConfig.Sniper
		local trackLength = mapConfig and mapConfig.TrackLength or 500
		if sniper then
			local frontZ = trackLength
			local centerZ = frontZ + sniper.RampLength + (sniper.PlatformSize / 2)
			local half = (sniper.PlatformSize / 2) - (lockConfig.TowerPadding or 0)
			local minX = -half
			local maxX = half
			local minZ = centerZ - half
			local maxZ = centerZ + half
			local minY = (sniper.PlatformHeight or 0) - (lockConfig.TowerMinYDrop or 10)

			local pos = root.Position
			local clampedX = math.clamp(pos.X, minX, maxX)
			local clampedZ = math.clamp(pos.Z, minZ, maxZ)
			local clampedY = pos.Y
			local fell = pos.Y < minY
			if fell then
				clampedY = (sniper.PlatformHeight or pos.Y) + 3
			end

			if clampedX ~= pos.X or clampedZ ~= pos.Z or fell then
				local newPos = Vector3.new(clampedX, clampedY, clampedZ)
				root.CFrame = CFrame.new(newPos) * (root.CFrame - root.Position)
				root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
			end
		end
	end

	-- El cuerpo tambien queda encarado a la pista: util cuando el puesto es
	-- fijo. Con movimiento en torre se deja libre (FaceTrack = false).
	if lockConfig.FaceTrack == true then
		local mapConfig = Config.Map
		local trackLength = mapConfig and mapConfig.TrackLength or 500
		local target = Vector3.new(
			lockConfig.AimX or 0,
			root.Position.Y,
			trackLength * (lockConfig.AimZFraction or 0.5)
		)
		local look = target - root.Position
		if look.Magnitude > 0.1 then
			root.CFrame = CFrame.lookAt(root.Position, target)
		end
	end
end


local function releaseSniperLock(player)
	local saved = lockedPlayers[player]
	if not saved then
		return
	end
	lockedPlayers[player] = nil

	local character = player and player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid then
		humanoid.WalkSpeed = saved.walkSpeed
		humanoid.JumpPower = saved.jumpPower
		humanoid.JumpHeight = saved.jumpHeight
		humanoid.AutoRotate = saved.autoRotate
		if saved.statesEnabled then
			for index, state in ipairs(BLOCKED_HUMANOID_STATES) do
				local enabled = saved.statesEnabled[index]
				if enabled ~= nil then
					humanoid:SetStateEnabled(state, enabled)
				end
			end
		end
	end
	if root then
		root.Anchored = saved.anchored
	end
end


-- Al reaparecer nace un personaje nuevo con valores normales: solo se
-- descarta la referencia al anterior y luego se vuelve a fijar.
local function forgetSniperLock(player)
	lockedPlayers[player] = nil
end


task.spawn(function()
	while true do
		for player in pairs(lockedPlayers) do
			if player.Parent then
				applySniperLock(player)
			end
		end
		task.wait(lockConfig.ReapplyInterval or 0.5)
	end
end)


----------------------------------------------------------------------
-- Laser de apuntado replicado (visible para todos)
----------------------------------------------------------------------
-- Una sola pieza de haz y un punto de impacto en Workspace. Como las
-- crea el servidor, todos los clientes las ven sin remotes extra. El
-- cliente solo pide "estoy mirando aqui"; el servidor hace el raycast.
local laserFolder = Workspace:FindFirstChild("SniperLaser")
if laserFolder then
	laserFolder:Destroy()
end
laserFolder = Instance.new("Folder")
laserFolder.Name = "SniperLaser"
laserFolder.Parent = Workspace

local laserBeam = Instance.new("Part")
laserBeam.Name = "Haz"
laserBeam.Anchored = true
laserBeam.CanCollide = false
laserBeam.CanQuery = false
laserBeam.CanTouch = false
laserBeam.Material = Enum.Material.Neon
laserBeam.Color = laserConfig.Color or Color3.fromRGB(255, 64, 64)
laserBeam.Transparency = 1
laserBeam.Size = Vector3.new(
	laserConfig.Thickness or 0.08,
	laserConfig.Thickness or 0.08,
	1
)
laserBeam.Parent = laserFolder

local laserDot = Instance.new("Part")
laserDot.Name = "Punto"
laserDot.Shape = Enum.PartType.Ball
laserDot.Anchored = true
laserDot.CanCollide = false
laserDot.CanQuery = false
laserDot.CanTouch = false
laserDot.Material = Enum.Material.Neon
laserDot.Color = laserConfig.DotColor or Color3.fromRGB(255, 90, 90)
laserDot.Transparency = 1
laserDot.Size = Vector3.new(
	laserConfig.DotSize or 0.45,
	laserConfig.DotSize or 0.45,
	laserConfig.DotSize or 0.45
)
laserDot.Parent = laserFolder

local laserOwner = nil
local laserLastUpdate = 0
local laserLastPacket = 0

local function hideLaser()
	laserOwner = nil
	if laserBeam then
		laserBeam.Transparency = 1
	end
	if laserDot then
		laserDot.Transparency = 1
	end
end

-- Si el cliente deja de enviar (muerte, cambio de arma o desconexion), el
-- laser no se queda pegado en la ultima posicion.
RunService.Heartbeat:Connect(function()
	if laserOwner and os.clock() - laserLastUpdate > (laserConfig.Timeout or 0.35) then
		hideLaser()
	end
end)


----------------------------------------------------------------------
-- Rifle (Tool)
----------------------------------------------------------------------
local function buildToolTemplate()
	local previous = ServerStorage:FindFirstChild(weapon.ToolName)
	if previous then
		previous:Destroy()
	end

	local tool = Instance.new("Tool")
	tool.Name = weapon.ToolName
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	tool.ToolTip = string.format(
		"Rifle de francotirador: %d balas, recarga %.0f s",
		combat.MagazineSize,
		combat.ReloadTime
	)
	tool:SetAttribute("WeaponType", "Sniper")
	tool.Grip = CFrame.new(weapon.GripOffset) * CFrame.fromOrientation(
		math.rad(weapon.GripRotation.X),
		math.rad(weapon.GripRotation.Y),
		math.rad(weapon.GripRotation.Z)
	)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.45, 0.55, 1.6)
	handle.Material = Enum.Material.Metal
	handle.Color = weapon.Colors.Body
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.CastShadow = false
	handle.Massless = true
	handle.TopSurface = Enum.SurfaceType.Smooth
	handle.BottomSurface = Enum.SurfaceType.Smooth
	handle.Parent = tool

	-- Sonido del disparo dentro del Handle: viaja con el rifle y suena en
	-- 3D desde el arma. El servidor ordena Play() al disparar.
	local shotSettings = weapon.Sound
	if shotSettings and shotSettings.Enabled then
		local shotSound = Instance.new("Sound")
		shotSound.Name = "Disparo"
		shotSound.SoundId = shotSettings.ShotId
		shotSound.Volume = shotSettings.Volume
		shotSound.PlaybackSpeed = shotSettings.PlaybackSpeed
		shotSound.RollOffMode = shotSettings.RollOffMode
		shotSound.RollOffMinDistance = shotSettings.RollOffMinDistance
		shotSound.RollOffMaxDistance = shotSettings.RollOffMaxDistance
		shotSound.Parent = handle
	end

	-- Piezas cosmeticas. El canon apunta hacia -Z (adelante).
	local function piece(name, size, offset, color, material)
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = handle.CFrame * CFrame.new(offset)
		part.Material = material or Enum.Material.Metal
		part.Color = color
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Massless = true
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = tool

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = part
		weld.Parent = part
		return part
	end

	piece("Cuerpo", Vector3.new(0.4, 0.5, 3.2), Vector3.new(0, 0.05, -0.9), weapon.Colors.Body)
	piece("Canon", Vector3.new(0.18, 0.18, 2.4), Vector3.new(0, 0.15, -3.2), weapon.Colors.Metal)
	piece("Culata", Vector3.new(0.35, 0.62, 1.2), Vector3.new(0, -0.05, 1.1), weapon.Colors.Body)
	piece("Mira", Vector3.new(0.42, 0.42, 1.5), Vector3.new(0, 0.55, -0.5), weapon.Colors.Metal)
	piece("Lente", Vector3.new(0.3, 0.3, 0.1), Vector3.new(0, 0.55, -1.28), weapon.Colors.Accent, Enum.Material.Neon)
	piece("Cargador", Vector3.new(0.3, 0.65, 0.5), Vector3.new(0, -0.45, -0.2), weapon.Colors.Metal)

	tool.Parent = ServerStorage
	return tool
end

local toolTemplate = buildToolTemplate()


----------------------------------------------------------------------
-- Efectos
----------------------------------------------------------------------
local function spawnBeam(from, to, width, color, transparency, lifetime)
	local distance = (to - from).Magnitude
	if distance < 1 or width <= 0 then
		return
	end

	local beam = Instance.new("Part")
	beam.Name = "Trazadora"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.CastShadow = false
	beam.Material = Enum.Material.Neon
	beam.Color = color
	beam.Transparency = transparency
	beam.Size = Vector3.new(width, width, distance)
	beam.CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -distance / 2)
	beam.Parent = Workspace
	Debris:AddItem(beam, lifetime)
end

-- Trazadora en dos capas: un nucleo fino muy brillante y un halo mas
-- ancho y semitransparente. Se nota el recorrido de la bala sin llenar
-- el mapa de piezas.
local function spawnTracer(from, to)
	local tracer = weapon.Tracer
	spawnBeam(from, to, tracer.Width, tracer.Color, 0, tracer.Lifetime)

	local glowWidth = tracer.GlowWidth or 0
	if glowWidth > tracer.Width then
		spawnBeam(
			from,
			to,
			glowWidth,
			tracer.GlowColor or tracer.Color,
			tracer.GlowTransparency or 0.5,
			tracer.Lifetime
		)
	end
end

local function spawnFlash(position, color, size, lifetime)
	local flash = Instance.new("Part")
	flash.Name = "Impacto"
	flash.Shape = Enum.PartType.Ball
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.CanTouch = false
	flash.CastShadow = false
	flash.Material = Enum.Material.Neon
	flash.Color = color
	flash.Size = Vector3.new(size, size, size)
	flash.CFrame = CFrame.new(position)
	flash.Parent = Workspace
	Debris:AddItem(flash, lifetime)

	-- El destello crece y se apaga durante su vida: se lee como impacto
	-- y no como una bola neon fija.
	local expand = (weapon.Tracer and weapon.Tracer.FlashExpand) or 1
	if expand > 1 and lifetime > 0.03 then
		local target = Vector3.new(size * expand, size * expand, size * expand)
		local tween = TweenService:Create(
			flash,
			TweenInfo.new(lifetime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = target, Transparency = 1 }
		)
		tween:Play()
	end
end

-- Reproduce el sonido del disparo desde el Handle del rifle. Recibe el Tool
-- (no el Handle suelto) para que siempre se encuentre el arma equipada. Si
-- el rifle viene de una version anterior sin sonido, se crea aqui.
local function playShotSound(tool)
	local settings = weapon.Sound
	if not settings or not settings.Enabled or not tool then
		return
	end

	local handle = tool:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") then
		return
	end

	local sound = handle:FindFirstChild("Disparo")
	if not sound then
		sound = Instance.new("Sound")
		sound.Name = "Disparo"
		sound.SoundId = settings.ShotId
		sound.Volume = settings.Volume
		sound.PlaybackSpeed = settings.PlaybackSpeed
		sound.RollOffMode = settings.RollOffMode
		sound.RollOffMinDistance = settings.RollOffMinDistance
		sound.RollOffMaxDistance = settings.RollOffMaxDistance
		sound.Parent = handle
	end

	sound:Stop()
	sound:Play()
end


----------------------------------------------------------------------
-- Destruccion de coberturas (delegada)
----------------------------------------------------------------------
-- WeaponService decide QUE se golpeo y valida el disparo. El modulo
-- CoverDestructionService aplica el dano localizado y la estructura.


----------------------------------------------------------------------
-- Utilidades del personaje
----------------------------------------------------------------------
local function isSniperTool(instance)
	return instance:IsA("Tool")
		and (instance.Name == weapon.ToolName
			or instance:GetAttribute("WeaponType") == "Sniper")
end

local function getEquippedTool(character)
	if not character then
		return nil
	end
	for _, child in ipairs(character:GetChildren()) do
		-- Se acepta por nombre O por atributo. Antes solo se miraba el
		-- atributo: si no llegaba, el cliente disparaba y el servidor
		-- rechazaba todos los disparos en silencio.
		if isSniperTool(child) then
			return child
		end
	end
	return nil
end


-- Punto visual de salida del canon. Se usa para la trazadora y el laser.
local function getMuzzle(tool, character)
	local handle = tool and tool:FindFirstChild("Handle")
	if handle then
		return handle.Position + handle.CFrame.LookVector * (weapon.MuzzleOffset or 4.2)
	end
	local head = character and character:FindFirstChild("Head")
	if head then
		return head.Position
	end
	return character and character:GetPivot().Position or Vector3.zero
end


-- Actualiza el laser con el punto al que mira el cliente. El servidor
-- decide donde termina el haz: nunca atraviesa paredes ni coberturas.
local function updateLaser(player, targetPoint, active)
	if not laserConfig.Enabled then
		if laserOwner == player then
			hideLaser()
		end
		return
	end

	if active ~= true then
		if laserOwner == player then
			hideLaser()
		end
		return
	end

	if typeof(targetPoint) ~= "Vector3" then
		return
	end

	local state = states[player]
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not state or not character or not humanoid or humanoid.Health <= 0 then
		if laserOwner == player then
			hideLaser()
		end
		return
	end

	if state.reloading then
		if laserOwner == player then
			hideLaser()
		end
		return
	end

	local tool = getEquippedTool(character)
	if not tool then
		if laserOwner == player then
			hideLaser()
		end
		return
	end

	-- Con UpdateRate = 0 el cliente envia cada frame: se acepta el paquete
	-- en cuanto llega, pero se mantiene un techo para que un cliente no
	-- pueda spamear raycasts. Con UpdateRate > 0 se respeta ese ritmo.
	local now = os.clock()
	local minInterval = (laserConfig.UpdateRate or 0) * 0.5
	if minInterval <= 0 then
		minInterval = 1 / math.max(1, laserConfig.MaxPacketsPerSecond or 120)
	end
	if laserOwner == player and now - laserLastPacket < minInterval then
		return
	end
	laserLastPacket = now

	local head = character:FindFirstChild("Head")
	local origin = head and head.Position
		or (character:GetPivot().Position + Vector3.new(0, 1.5, 0))
	local delta = targetPoint - origin
	if delta.Magnitude < 0.5 then
		return
	end

	local direction = delta.Unit
	local scope = getScope(state)
	local maxRange = scope.Range

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character, laserFolder }
	params.IgnoreWater = true
	params.RespectCanCollide = false

	local result = Workspace:Raycast(origin, direction * maxRange, params)
	local hitPosition = origin + direction * maxRange
	if result then
		hitPosition = result.Position
	end

	local muzzle = getMuzzle(tool, character)
	local beamDelta = hitPosition - muzzle
	local distance = beamDelta.Magnitude
	if distance < 0.1 then
		return
	end

	local thickness = laserConfig.Thickness or 0.08
	laserBeam.Size = Vector3.new(thickness, thickness, distance)
	laserBeam.CFrame = CFrame.lookAt(muzzle + beamDelta * 0.5, hitPosition)
	laserBeam.Color = laserConfig.Color or laserBeam.Color
	laserBeam.Transparency = laserConfig.Transparency or 0.35

	if laserConfig.DotEnabled ~= false then
		local dotSize = laserConfig.DotSize or 0.45
		laserDot.Size = Vector3.new(dotSize, dotSize, dotSize)
		laserDot.CFrame = CFrame.new(hitPosition)
		laserDot.Color = laserConfig.DotColor or laserBeam.Color
		laserDot.Transparency = laserConfig.DotTransparency or 0.15
	else
		laserDot.Transparency = 1
	end

	laserOwner = player
	laserLastUpdate = now
end


local findRifle

local function giveTool(player, equip)
	local character = player.Character
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not character or not backpack then
		return false
	end
	if findRifle and findRifle(player) then
		return true
	end
	if not toolTemplate then
		return false
	end

	local tool = toolTemplate:Clone()
	tool.Parent = backpack

	if equip then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid:EquipTool(tool)
			-- Si el personaje estaba en un estado que impide equipar, se
			-- reintenta una vez en vez de dejar el rifle muerto en la mochila.
			task.delay(0.3, function()
				if tool.Parent ~= backpack then
					return
				end
				local currentCharacter = player.Character
				local currentHumanoid = currentCharacter
					and currentCharacter:FindFirstChildOfClass("Humanoid")
				if currentHumanoid then
					currentHumanoid:EquipTool(tool)
				end
			end)
		end
	end
	return true
end


----------------------------------------------------------------------
-- Rifle unico del puesto (D-10)
----------------------------------------------------------------------
function findRifle(player)
	local character = player and player.Character
	if character then
		for _, child in ipairs(character:GetChildren()) do
			if isSniperTool(child) then
				return child
			end
		end
	end

	local backpack = player and player:FindFirstChildOfClass("Backpack")
	if backpack then
		for _, child in ipairs(backpack:GetChildren()) do
			if isSniperTool(child) then
				return child
			end
		end
	end

	return nil
end

local function playerHasRifle(player)
	return findRifle(player) ~= nil
end

local function removeSniperRifle(player)
	releaseSniperLock(player)
	if laserOwner == player then
		hideLaser()
	end
	local tool = findRifle(player)
	if tool then
		tool:Destroy()
	end
end

-- Si el rifle ya existe en la mochila (por ejemplo con GiveOnSpawn o tras
-- reaparecer), se asegura de que quede equipado. Sin esto el jugador tenia
-- el arma pero los controles de apuntar/disparar no respondian.
local function equipRifle(player)
	local tool = findRifle(player)
	local character = player and player.Character
	if not tool or not character then
		return false
	end
	if tool.Parent == character then
		return true
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return false
	end
	humanoid:EquipTool(tool)
	return true
end

local function giveSniperRifle(player)
	local ok
	if playerHasRifle(player) then
		ok = equipRifle(player)
	else
		ok = giveTool(player, true)
	end

	-- Si no se pudo entregar/equipar (personaje aun cargando), no se deja
	-- al jugador bloqueado sin rifle. RoleService/CharacterAdded reintenta.
	if not ok then
		releaseSniperLock(player)
		return false
	end

	applySniperLock(player)
	return true
end

-- Cargador lleno y sin recarga pendiente para quien toma el puesto.
local function resetWeapon(player)
	states[player] = newState()
	sendState(player, states[player])
end


----------------------------------------------------------------------
-- Recarga
----------------------------------------------------------------------
local function startReload(player)
	local state = states[player]
	if not state or state.reloading then
		return
	end
	if laserOwner == player then
		hideLaser()
	end
	if state.ammo >= combat.MagazineSize then
		return
	end
	if not getEquippedTool(player.Character) then
		if not findRifle(player) then
			return
		end
		equipRifle(player)
	end

	reloadCounter += 1
	local token = reloadCounter
	state.reloading = true
	state.reloadToken = token
	sendState(player, state)

	-- Etiqueta para que los demas clientes dibujen la recarga.
	local tool = getEquippedTool(player.Character)
	if tool then
		CollectionService:AddTag(tool, weapon.ReloadTag)
	end

	task.delay(combat.ReloadTime, function()
		if tool then
			CollectionService:RemoveTag(tool, weapon.ReloadTag)
		end
		local current = states[player]
		if not current or current.reloadToken ~= token or not current.reloading then
			return
		end
		current.reloading = false
		current.ammo = combat.MagazineSize
		sendState(player, current)
	end)
end


----------------------------------------------------------------------
-- Disparo (autoritativo)
----------------------------------------------------------------------
local function rejectShot(player, reason)
	ShotResult:FireClient(player, { ok = false, reason = reason })
end

-- Disparar una mina la detona. MineService expone una BindableFunction
-- solo para el servidor, asi que el cliente no puede activar minas. El
-- tirador viaja como autor: los puntos de la explosion son suyos.
local function tryShootMine(part, shooter)
	if not part then
		return false
	end
	local model = part:FindFirstAncestorOfClass("Model")
	if not model or model:GetAttribute("Mine") ~= true then
		return false
	end
	local hit = script.Parent:FindFirstChild("MineHit")
	if not hit or not hit:IsA("BindableFunction") then
		return false
	end
	return hit:Invoke(model, shooter) == true
end


local function onFire(player, targetPoint)
	local state = states[player]
	if not state then
		rejectShot(player, "sin-estado")
		return
	end
	if typeof(targetPoint) ~= "Vector3" then
		rejectShot(player, "objetivo-invalido")
		return
	end

	local character = player.Character
	if not character then
		rejectShot(player, "sin-personaje")
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		rejectShot(player, "sin-humanoid")
		return
	end

	local tool = getEquippedTool(character)
	if not tool then
		-- El cliente cree que lo tiene equipado pero el servidor no lo ve:
		-- se intenta equipar desde la mochila antes de rechazar.
		if findRifle(player) then
			equipRifle(player)
			tool = getEquippedTool(character)
		end
	end
	if not tool then
		rejectShot(player, "sin-rifle")
		return
	end

	if state.reloading then
		rejectShot(player, "recargando")
		return
	end

	local now = os.clock()
	if now - state.lastShot < combat.FireRate then
		rejectShot(player, "cadencia")
		return
	end

	if state.ammo <= 0 then
		rejectShot(player, "sin-balas")
		startReload(player)
		return
	end

	state.lastShot = now
	state.ammo -= 1
	ShotResult:FireClient(player, { ok = true, ammo = state.ammo })
	if RoleService then
		RoleService.notifyShot(player)
	end

	local head = character:FindFirstChild("Head")
	local origin = head and head.Position or (character:GetPivot().Position + Vector3.new(0, 1.5, 0))

	local delta = targetPoint - origin
	if delta.Magnitude < 0.5 then
		delta = character:GetPivot().LookVector * 10
	end
	local direction = delta.Unit

	local scope = getScope(state)
	local maxRange = scope.Range

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.IgnoreWater = true
	-- Sin RespectCanCollide: los brazos y piernas del corredor tienen
	-- CanCollide=false pero CanQuery=true, y tambien deben contar como
	-- impacto. Todo lo cosmetico (marcas, zona, balizas, rifle, trazadoras)
	-- ya se crea con CanQuery=false.
	params.RespectCanCollide = false

	local result = Workspace:Raycast(origin, direction * maxRange, params)
	local hitPosition = origin + direction * maxRange
	local hitHumanoid = nil

	if result then
		hitPosition = result.Position
		local model = result.Instance:FindFirstAncestorOfClass("Model")
		if model then
			hitHumanoid = model:FindFirstChildOfClass("Humanoid")
		end
	end

	-- Punto de salida del canon (para que la trazadora no salga de la cara).
	-- El canon se modela hacia -Z local, y LookVector ya apunta hacia -Z.
	local muzzle = getMuzzle(tool, character)

	spawnTracer(muzzle, hitPosition)
	spawnFlash(muzzle, weapon.MuzzleFlash.Color, weapon.MuzzleFlash.Size, weapon.MuzzleFlash.Lifetime)
	playShotSound(tool)

	if hitHumanoid and SpawnProtection.isProtected(hitHumanoid.Parent) then
		-- Recien aparecido (D-05): el escudo detiene la bala.
		HitEvent:FireClient(player, false)
		spawnFlash(hitPosition, Color3.fromRGB(110, 180, 255), 1.6, 0.18)
	elseif hitHumanoid and hitHumanoid.Health > 0 and hitHumanoid ~= humanoid then
		if combat.OneShotKill then
			hitHumanoid.Health = 0
		else
			hitHumanoid:TakeDamage(weapon.Damage)
		end
		if hitHumanoid.Health <= 0 then
			local victim = Players:GetPlayerFromCharacter(hitHumanoid.Parent)
			ScoreService.addElimination(player, victim, false)
		end
		HitEvent:FireClient(player, true)
		spawnFlash(hitPosition, Color3.fromRGB(255, 90, 70), 1.4, 0.15)
	elseif result then
		if tryShootMine(result.Instance, player) then
			-- La mina ya esta armada: destello rojo y el servidor la
			-- hara detonar en la siguiente comprobacion de mecha.
			HitEvent:FireClient(player, true)
			spawnFlash(hitPosition, Color3.fromRGB(255, 90, 60), 1.5, 0.16)
		else
			local changed = false
			if destruction.Enabled then
				changed = CoverDestruction.ApplyHit(
					result.Instance,
					result.Position,
					result.Normal,
					direction,
					weapon.CoverDamage
				)
			end

			if changed then
				local tracer = weapon.Tracer
				spawnFlash(
					hitPosition,
					tracer.ImpactColor or tracer.Color,
					tracer.ImpactSize or 1,
					tracer.ImpactLifetime or 0.12
				)
			else
				spawnFlash(hitPosition, Color3.fromRGB(200, 200, 200), 0.6, 0.08)
			end

			HitEvent:FireClient(player, false)
		end
	end

	sendState(player, state)

	if state.ammo <= 0 and weapon.AutoReload then
		startReload(player)
	end
end


----------------------------------------------------------------------
-- Rifle de exhibicion en la plataforma
----------------------------------------------------------------------
-- Ya no se recoge: es solo la imagen del puesto. RoleService asigna el
-- rifle real (Tool) al primero que llega y oculta esta exhibicion.
local postDisplay = nil
local postBaseTransparency = {}

local function setPostVisible(visible)
	for part, base in pairs(postBaseTransparency) do
		if part.Parent then
			part.Transparency = if visible then base else 1
		end
	end
end

local function createPostDisplay(platform)
	if postDisplay then
		return
	end

	local model = Instance.new("Model")
	model.Name = POST_DISPLAY_NAME

	local function part(name, size, offset, color, material, transparency)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = platform.CFrame * CFrame.new(offset)
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = material or Enum.Material.Metal
		p.Color = color
		p.Transparency = transparency or 0
		p.Parent = model
		postBaseTransparency[p] = transparency or 0
		return p
	end

	local topOffset = platform.Size.Y / 2

	-- Base luminosa sobre la que descansa el rifle
	part(
		"BaseRifle",
		Vector3.new(6, 0.25, 4),
		Vector3.new(0, topOffset + 0.12, -8),
		Color3.fromRGB(255, 210, 80),
		Enum.Material.Neon,
		0.25
	)

	-- Rifle exhibido, apuntando hacia la pista (-Z local)
	part("CuerpoRifle", Vector3.new(0.4, 0.5, 5.2), Vector3.new(0, topOffset + 1.1, -8), weapon.Colors.Body)
	part("CanonRifle", Vector3.new(0.16, 0.16, 1.7), Vector3.new(0, topOffset + 1.2, -11.35), weapon.Colors.Metal)
	part("MiraRifle", Vector3.new(0.46, 0.46, 1.4), Vector3.new(0, topOffset + 1.55, -8.6), weapon.Colors.Metal)
	part("CulataRifle", Vector3.new(0.36, 0.62, 1.1), Vector3.new(0, topOffset + 1.05, -5.9), weapon.Colors.Body)
	part("Bipode", Vector3.new(0.1, 1.2, 0.1), Vector3.new(-0.8, topOffset + 0.55, -10.6), weapon.Colors.Metal)
	part("Bipode", Vector3.new(0.1, 1.2, 0.1), Vector3.new(0.8, topOffset + 0.55, -10.6), weapon.Colors.Metal)

	model.Parent = platform
	postDisplay = model
	setPostVisible(not RoleService or RoleService.getSniper() == nil)
end

local function findPlatform()
	local tagged = CollectionService:GetTagged("SniperPlatform")
	for _, part in ipairs(tagged) do
		if part:IsA("BasePart") then
			return part
		end
	end

	-- Fallback: el mapa del place puede venir sin tags (los tags de
	-- CollectionService no se guardan en el .rbxlx generado). Se buscan por nombre.
	local map = Workspace:FindFirstChild("FrancotiradorMapa")
	if map then
		local post = map:FindFirstChild("PuestoFrancotirador")
		local platform = post and post:FindFirstChild("Plataforma")
		if platform and platform:IsA("BasePart") then
			CollectionService:AddTag(platform, "SniperPlatform")
			return platform
		end
	end

	return nil
end

local function setupPost()
	local function tryConnect(platform)
		if not platform or postDisplay then
			return
		end
		createPostDisplay(platform)
	end

	for _, platform in ipairs(CollectionService:GetTagged("SniperPlatform")) do
		tryConnect(platform)
	end

	CollectionService:GetInstanceAddedSignal("SniperPlatform"):Connect(tryConnect)

	-- El mapa puede construirse despues que este script: se reintenta un rato.
	task.spawn(function()
		for _ = 1, 40 do
			tryConnect(findPlatform())
			task.wait(0.5)
		end
	end)
end


----------------------------------------------------------------------
-- Conexiones
----------------------------------------------------------------------
FireEvent.OnServerEvent:Connect(onFire)

LaserAimEvent.OnServerEvent:Connect(function(player, targetPoint, active)
	updateLaser(player, targetPoint, active)
end)

ReloadEvent.OnServerEvent:Connect(function(player)
	startReload(player)
end)

ScopeEvent.OnServerEvent:Connect(function(player, index)
	local state = states[player]
	if not state then
		return
	end
	if typeof(index) ~= "number" or index % 1 ~= 0 then
		return
	end
	if index < 1 or index > #weapon.Scopes then
		return
	end
	state.scope = index
	sendState(player, state)
end)

RequestStateEvent.OnServerEvent:Connect(function(player)
	local state = states[player]
	if state then
		sendState(player, state)
	end
end)

local function onCharacterAdded(player, character)
	-- El personaje anterior ya no existe: se descarta su bloqueo guardado.
	forgetSniperLock(player)
	if laserOwner == player then
		hideLaser()
	end
	states[player] = newState()
	sendState(player, states[player])

	-- Reaparecer nunca devuelve el puesto: el francotirador que muere lo
	-- pierde (RoleService). Solo se entrega aqui el rifle de prueba.
	if weapon.Testing.GiveOnSpawn then
		task.wait(0.35)
		if player.Character == character then
			giveSniperRifle(player)
		end
		-- Segundo intento: si el personaje aun se estaba cargando, el
		-- primer equipado puede no aplicarse.
		task.delay(0.8, function()
			if player.Character == character then
				giveSniperRifle(player)
			end
		end)
	end
end

local function onPlayerAdded(player)
	states[player] = newState()

	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)

	if player.Character then
		onCharacterAdded(player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)
end

Players.PlayerRemoving:Connect(function(player)
	releaseSniperLock(player)
	if laserOwner == player then
		hideLaser()
	end
	states[player] = nil
end)

setupPost()
if RoleService then
	RoleService.start({
		giveSniperRifle = giveSniperRifle,
		removeSniperRifle = removeSniperRifle,
		resetWeapon = resetWeapon,
		setPostVisible = setPostVisible,
	})
end

local startupMessage = string.format(
	"[WeaponService] Rifle unico listo: %d balas, recarga %.0f s, %d miras (%d-%d studs).",
	combat.MagazineSize,
	combat.ReloadTime,
	#weapon.Scopes,
	weapon.Scopes[1].Range,
	weapon.Scopes[#weapon.Scopes].Range
)
if capture and capture.ClaimOnTouch == false then
	startupMessage ..= " Reclamo automatico desactivado (Capture.ClaimOnTouch = false)."
else
	startupMessage ..= " El primer jugador que llegue al puesto lo recibe."
end
print(startupMessage)
