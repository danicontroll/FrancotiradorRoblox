--[[
	SoundClient.client.luau
	LocalScript que debe vivir en StarterPlayerScripts.

	Todo lo que se oye, salvo el disparo (WeaponService) y la explosion
	(ExplosionClient): pasos segun el material, golpes y roturas, rifle,
	minas cercanas, avisos, ambiente y musica segun la tension.

	Los numeros y los IDs estan en Config.Audio. Solo escucha eventos que ya
	existen: no decide nada del juego.
]]

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Style = require(ReplicatedStorage:WaitForChild("Style"))
local TouchControls = require(script.Parent:WaitForChild("TouchControls"))
local audio = Config.Audio
if not audio.Enabled then
	return
end

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("SniperRemotes")
local rng = Random.new()


----------------------------------------------------------------------
-- Utilidades
----------------------------------------------------------------------
local function newGroup(name, volume)
	local group = Instance.new("SoundGroup")
	group.Name = name
	group.Volume = volume
	group.Parent = SoundService
	return group
end

local effects = newGroup("Efectos", audio.EffectsVolume)
local music = newGroup("Musica", audio.Music.Volume)

local function url(id)
	return "rbxassetid://" .. id
end

local function newSound(parent, id, volume, group)
	local sound = Instance.new("Sound")
	sound.SoundId = url(id)
	sound.Volume = volume
	sound.SoundGroup = group or effects
	sound.Parent = parent
	return sound
end

local function pick(list)
	return list[rng:NextInteger(1, #list)]
end

-- Sonido sin posicion (avisos y arma propia).
local function play(cue)
	local sound = newSound(SoundService, pick(cue.Ids), cue.Volume)
	sound.PlaybackSpeed = (cue.Speed or 1) * rng:NextNumber(0.96, 1.04)
	sound:Play()
	Debris:AddItem(sound, 12)
end

-- Sonido en un punto del mapa. Con todo explotando a la vez llegan cientos
-- de golpes: pasado el tope, los demas no suenan.
local active = 0
local function playAt(cue, position)
	local camera = workspace.CurrentCamera
	if active >= audio.MaxWorldSounds
		or (camera.CFrame.Position - position).Magnitude > cue.Distance
	then
		return
	end
	active += 1
	local point = Instance.new("Attachment")
	point.Position = position
	point.Parent = workspace.Terrain
	local sound = newSound(point, pick(cue.Ids), cue.Volume)
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 12
	sound.RollOffMaxDistance = cue.Distance
	sound.PlaybackSpeed = rng:NextNumber(0.9, 1.1)
	sound:Play()
	task.delay(cue.Time or 2, function()
		active -= 1
		point:Destroy()
	end)
end

local function getRoot(who)
	local character = who.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function isSniper()
	return remotes:GetAttribute("FrancotiradorId") == player.UserId
end

local function onEvent(name, callback)
	task.spawn(function()
		local remote = remotes:WaitForChild(name, 30)
		if remote then
			remote.OnClientEvent:Connect(callback)
		end
	end)
end


----------------------------------------------------------------------
-- Pasos: uno cada cierta distancia, segun el material que se pisa
----------------------------------------------------------------------
local steps = audio.Steps
local walkers = {}

local function watchCharacter(who, character)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not root or not humanoid then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	walkers[who] = {
		root = root, humanoid = humanoid, params = params,
		last = root.Position, walked = 0, sounds = {},
	}
	-- El paso de serie de Roblox suena igual en todas partes.
	local default = root:WaitForChild("Running", 10)
	if default and default:IsA("Sound") then
		default.Volume = 0
	end
	humanoid.Died:Once(function()
		playAt(audio.Cues.Death, root.Position)
	end)
end

local function watchPlayer(who)
	who.CharacterAdded:Connect(function(character)
		watchCharacter(who, character)
	end)
	if who.Character then
		task.spawn(watchCharacter, who, who.Character)
	end
end

Players.PlayerAdded:Connect(watchPlayer)
Players.PlayerRemoving:Connect(function(who)
	walkers[who] = nil
end)
for _, who in ipairs(Players:GetPlayers()) do
	watchPlayer(who)
end

local function step(walker)
	local hit = workspace:Raycast(walker.root.Position, Vector3.new(0, -4.6, 0), walker.params)
	if not hit then
		return -- en el aire
	end
	local surface = steps.Materials[hit.Material] or "Stone"
	local id = pick(steps[surface])
	local sound = walker.sounds[id]
	if not sound then
		sound = newSound(walker.root, id, steps.Volume[surface])
		sound.RollOffMinDistance = 8
		sound.RollOffMaxDistance = steps.Distance
		walker.sounds[id] = sound
	end
	sound.PlaybackSpeed = rng:NextNumber(0.92, 1.1)
	sound:Play()
end

RunService.Heartbeat:Connect(function()
	local eye = workspace.CurrentCamera.CFrame.Position
	for _, walker in pairs(walkers) do
		local position = walker.root.Position
		local moved = (position - walker.last) * Vector3.new(1, 0, 1)
		walker.last = position
		if moved.Magnitude < 6 and walker.humanoid.Health > 0 then -- mas es un teletransporte
			walker.walked += moved.Magnitude
			if walker.walked >= steps.Stride then
				walker.walked = 0
				if (position - eye).Magnitude < steps.Distance then
					step(walker)
				end
			end
		end
	end
end)


----------------------------------------------------------------------
-- Tension: la suben el laser, los golpes y las explosiones cercanas
----------------------------------------------------------------------
local tension = audio.Tension
local dangerUntil = 0

local function scare(position, distance)
	local root = getRoot(player)
	if root and (root.Position - position).Magnitude < distance then
		dangerUntil = os.clock() + tension.Hold
		return true
	end
	return false
end


----------------------------------------------------------------------
-- Coberturas y minas
----------------------------------------------------------------------
local lastImpact = 0
onEvent(Config.Destruction.RemoteName, function(payload)
	if typeof(payload) ~= "table" or typeof(payload.position) ~= "Vector3" then
		return
	end
	local surface = audio.Covers[payload.coverType] or "Stone"
	local broke = (payload.destroyed or 0) > 0 or payload.collapsed
	local now = os.clock()
	if broke or now - lastImpact > 0.05 then
		lastImpact = now
		playAt((broke and audio.Break or audio.Hit)[surface], payload.position)
	end
	if not isSniper() and scare(payload.position, tension.ImpactDistance) then
		play(audio.Cues.Ricochet)
	end
end)

onEvent(Config.Mine.ExplodedRemote, function(position)
	if typeof(position) == "Vector3" then
		scare(position, tension.BlastDistance)
	end
end)

-- Pitido de la mina mas cercana: mas rapido cuanto mas cerca.
task.spawn(function()
	local map = workspace:WaitForChild("FrancotiradorMapa")
	local mines = map:WaitForChild("Minas")
	while true do
		local wait = 0.4
		local root = getRoot(player)
		if root and not isSniper() then
			local best, bestPosition = audio.MineBeep.Distance, nil
			for _, mine in ipairs(mines:GetChildren()) do
				local position = mine:GetPivot().Position
				local distance = (position - root.Position).Magnitude
				if distance < best then
					best, bestPosition = distance, position
				end
			end
			if bestPosition then
				playAt(audio.MineBeep, bestPosition)
				wait = 0.18 + 0.9 * best / audio.MineBeep.Distance
			end
		end
		task.wait(wait)
	end
end)


----------------------------------------------------------------------
-- Arrastre de coberturas
----------------------------------------------------------------------
local dragSound, dragConnection = nil, nil

local function stopDrag()
	if dragSound then
		dragConnection:Disconnect()
		dragSound:Destroy()
		dragSound = nil
	end
end

onEvent(Config.Grab.StateRemote, function(payload)
	stopDrag()
	if typeof(payload) ~= "table" or not payload.started or not payload.model then
		return
	end
	local model = payload.model
	local drag = audio.Drag
	local surface = audio.Covers[model:GetAttribute("CoverType")] or "Stone"
	local last, speed = model:GetPivot().Position, 0
	dragSound = newSound(SoundService, drag[surface] or drag.Stone, 0)
	dragSound.Looped = true
	dragSound:Play()
	dragConnection = RunService.Heartbeat:Connect(function(dt)
		if not model.Parent then
			stopDrag()
			return
		end
		local position = model:GetPivot().Position
		speed += ((position - last).Magnitude / dt - speed) * math.min(1, dt * 8)
		last = position
		dragSound.Volume = math.clamp(speed / 12, 0, 1) * drag.Volume
	end)
end)


----------------------------------------------------------------------
-- Rifle y avisos
----------------------------------------------------------------------
local cues = audio.Cues
local reloading, scope = false, nil

onEvent("WeaponState", function(state)
	if typeof(state) ~= "table" then
		return
	end
	if state.reloading and not reloading then
		local total = tonumber(state.reloadTime) or Config.Combat.ReloadTime
		local times = Config.Weapon.ReloadView.Times
		for _, part in ipairs({
			{ times.MagOut, cues.MagOut }, { times.MagIn, cues.MagIn }, { times.BoltUp, cues.Bolt },
		}) do
			task.delay(total * part[1], function()
				if reloading then
					play(part[2])
				end
			end)
		end
	end
	reloading = state.reloading == true
	if scope and state.scope ~= scope then
		play(cues.Scope)
	end
	scope = state.scope
end)

onEvent("ShotResult", function(data)
	if typeof(data) == "table" and data.reason == "sin-balas" then
		play(cues.Empty)
	end
end)
onEvent("HitConfirm", function(hit)
	if hit == true then
		play(cues.HitMarker)
	end
end)
onEvent("ScoreNotice", function()
	play(cues.Points)
end)
onEvent("SniperAssigned", function()
	play(cues.NewSniper)
end)
onEvent("RoleNotice", function()
	play(cues.Notice)
end)

local function watchButton(instance)
	if instance:IsA("GuiButton") then
		instance.Activated:Connect(function()
			play(cues.Click)
		end)
	end
end
playerGui.DescendantAdded:Connect(watchButton)
for _, instance in ipairs(playerGui:GetDescendants()) do
	watchButton(instance)
end


----------------------------------------------------------------------
-- Ambiente
----------------------------------------------------------------------
for _, layer in ipairs(audio.Ambience) do
	local sound = newSound(SoundService, layer.Id, layer.Volume)
	sound.Looped = true
	sound:Play()
end

local function onTorch(torch)
	local sound = newSound(torch, audio.Torch.Id, audio.Torch.Volume)
	sound.Looped = true
	sound.RollOffMinDistance = 6
	sound.RollOffMaxDistance = audio.Torch.Distance
	sound.TimePosition = rng:NextNumber(0, 20) -- que no suenen a la vez
	sound:Play()
end
CollectionService:GetInstanceAddedSignal("Antorcha"):Connect(onTorch)
for _, torch in ipairs(CollectionService:GetTagged("Antorcha")) do
	onTorch(torch)
end


----------------------------------------------------------------------
-- Musica: tres capas en bucle; suena la del nivel de tension actual
----------------------------------------------------------------------
local layers = {}
for level, layer in ipairs(audio.Music.Layers) do
	local sound = newSound(SoundService, layer.Id, 0, music)
	sound.Name = "Musica" .. level
	sound.Looped = true
	sound:Play()
	layers[level] = { sound = sound, volume = layer.Volume }
end
local heartbeat = newSound(SoundService, audio.Music.Heartbeat.Id, 0, music)
heartbeat.Name = "Latido"
heartbeat.Looped = true
heartbeat:Play()

-- El punto del laser esta cerca del jugador.
local function isAimedAt(root)
	local folder = workspace:FindFirstChild("SniperLaser")
	local dot = folder and folder:FindFirstChild("Punto")
	return dot ~= nil and dot.Transparency < 1
		and (dot.Position - root.Position).Magnitude < tension.LaserDistance
end

-- 1 = calma, 2 = tension, 3 = peligro. Segundo valor: te estan apuntando.
local function getLevel()
	local root = getRoot(player)
	local sniperId = remotes:GetAttribute("FrancotiradorId")
	if not root then
		return 1, false
	end
	local towerZ = Config.Map.TrackLength
	if sniperId == player.UserId then
		for _, other in ipairs(Players:GetPlayers()) do
			local otherRoot = other ~= player and getRoot(other)
			if otherRoot and otherRoot.Position.Z > towerZ - tension.TowerDistance then
				return 3, false
			end
		end
		return 2, false
	end
	local aimed = isAimedAt(root)
	if aimed then
		dangerUntil = os.clock() + tension.Hold
	end
	if os.clock() < dangerUntil then
		return 3, aimed
	end
	local nearTower = root.Position.Z > towerZ - tension.TowerDistance
	if sniperId then
		return if nearTower then 3 elseif root.Position.Z > tension.StartZ then 2 else 1, false
	end
	return if nearTower then 2 else 1, false
end

local level, aimed = 1, false
local nextCheck = 0
RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	if now >= nextCheck then
		nextCheck = now + 0.2
		level, aimed = getLevel()
		SoundService:SetAttribute("Tension", level)
	end
	for index, layer in ipairs(layers) do
		-- Sube rapido y baja despacio.
		local goal = if index == level then layer.volume else 0
		local rate = if goal > layer.sound.Volume then audio.Music.FadeIn else audio.Music.FadeOut
		layer.sound.Volume += (goal - layer.sound.Volume) * math.min(1, dt / rate)
	end
	local goal = if aimed then audio.Music.Heartbeat.Volume else 0
	heartbeat.Volume += (goal - heartbeat.Volume) * math.min(1, dt * 4)
end)


----------------------------------------------------------------------
-- Boton de musica (tecla M)
----------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "MusicaBoton"
gui.ResetOnSpawn = false
gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
gui.DisplayOrder = 19
gui.Parent = playerGui
TouchControls.fitTv(gui)

local button = Instance.new("TextButton")
button.Name = "Musica"
button.AnchorPoint = Vector2.new(0, 1)

button.Size = UDim2.fromOffset(116, 36)
button.TextSize = 12
Style.pill(button)
button.Parent = gui

local musicOn = true
local function refreshButton()
	button.Text = if musicOn then "MÚSICA: sí" else "MÚSICA: no"
	music.Volume = if musicOn then audio.Music.Volume else 0
end
local function toggleMusic()
	musicOn = not musicOn
	refreshButton()
end
button.Activated:Connect(toggleMusic)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed
		and (input.KeyCode == Enum.KeyCode.M or input.KeyCode == Config.Gamepad.Keys.Music)
	then
		toggleMusic()
	end
end)
refreshButton()

-- Al lado del boton VHS. En el telefono ahi taparia la mira, asi que el
-- francotirador lo tiene debajo de los puntos.
local function placeButton()
	local below = UserInputService.TouchEnabled and isSniper()
	button.Position = if below
		then UDim2.new(0, 16, 0.5, 92)
		else UDim2.new(TouchControls.tvMargin(), 196, 0.5, -36)
end
remotes:GetAttributeChangedSignal("FrancotiradorId"):Connect(placeButton)
placeButton()


-- Precarga de los efectos cortos, para que el primero no llegue tarde.
task.spawn(function()
	-- Como objetos Sound: PreloadAsync no acepta audio por texto.
	local sounds, seen = {}, {}
	local function collect(value)
		if typeof(value) == "number" and value > 1e6 and not seen[value] then
			seen[value] = true
			table.insert(sounds, newSound(nil, value, 0))
		elseif typeof(value) == "table" then
			for _, item in pairs(value) do
				collect(item)
			end
		end
	end
	collect(audio)
	local failed = 0
	ContentProvider:PreloadAsync(sounds, function(id, status)
		if status ~= Enum.AssetFetchStatus.Success then
			failed += 1
			warn("[SoundClient] No cargo el sonido " .. id .. ": " .. status.Name)
		end
	end)
	print(string.format("[SoundClient] Sonidos listos: %d de %d (v%s).", #sounds - failed, #sounds, Config.Version))
end)
