--[[
	ExplosionClient.client.luau
	LocalScript que debe vivir en StarterPlayerScripts.

	Dibuja las minas y sus explosiones en cada cliente: parpadeo, destello,
	bola de fuego, onda a ras de suelo, humo, chispas, trozos de concreto,
	crater, sonido y sacudida de camara. Tambien aplica el empuje al propio
	personaje, porque es su cliente quien lo simula.

	No decide nada: el servidor (MineService) calcula dano, empuje, huecos y
	cadena, y avisa con un evento por explosion. Los numeros estan en
	Config.Mine.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local ContentProvider = game:GetService("ContentProvider")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local mineConfig = Config.Mine
local explosion = mineConfig.Explosion
local shake = mineConfig.Shake
local crater = mineConfig.Crater
local effectCount = require(script.Parent:WaitForChild("TouchControls")).effectCount

local player = Players.LocalPlayer
local rng = Random.new()

local effectsFolder = Instance.new("Folder")
effectsFolder.Name = "EfectosExplosion"
effectsFolder.Parent = Workspace

local craterFolder = Instance.new("Folder")
craterFolder.Name = "CrateresCliente"
craterFolder.Parent = Workspace


local function newPart(name, parent, props)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in pairs(props) do
		part[key] = value
	end
	part.Parent = parent
	return part
end


----------------------------------------------------------------------
-- Parpadeo de las minas
----------------------------------------------------------------------
local function updateBlink(now)
	for _, model in ipairs(CollectionService:GetTagged(mineConfig.Tag)) do
		local dome = model:FindFirstChild("Luz")
		local light = dome and dome:FindFirstChild("LuzRoja")
		if light then
			local interval = mineConfig.BlinkInterval
			local fusing = model:GetAttribute("Fusing")
			if fusing then
				interval = math.max(0.08, interval / math.max(1, mineConfig.FuseBlinkSpeed))
			end
			local phase = model:GetAttribute("BlinkPhase") or 0
			local on = (now + phase) % interval < interval * mineConfig.BlinkOnFraction
			if light.Enabled ~= on then
				light.Enabled = on
				dome.Transparency = on
					and mineConfig.DomeBrightTransparency
					or mineConfig.DomeDimTransparency
				-- Con la mecha encendida pasa de rojo a amarillo.
				local color = if fusing then mineConfig.FuseColor else mineConfig.DomeColor
				dome.Color = color
				light.Color = color
				for _, part in ipairs(model:GetChildren()) do
					if part.Name == "Piloto" then -- alterna con la luz grande
						part.Color = if on then mineConfig.BaseColor else color
					end
				end
			end
		end
	end
end

task.spawn(function()
	while true do
		updateBlink(os.clock())
		task.wait(mineConfig.BlinkUpdateInterval)
	end
end)


----------------------------------------------------------------------
-- Juegos de piezas reutilizables
----------------------------------------------------------------------
local function newEmitter(parent, name, props)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name
	emitter.Enabled = false
	emitter.Rate = 0
	for key, value in pairs(props) do
		emitter[key] = value
	end
	emitter.Parent = parent
	return emitter
end


local function buildRig(index)
	local model = Instance.new("Folder")
	model.Name = "Explosion_" .. index
	model.Parent = effectsFolder

	local core = newPart("Centro", model, {
		Size = Vector3.new(4, 1, 4),
		Transparency = 1,
	})

	local light = Instance.new("PointLight")
	light.Color = explosion.LightColor
	light.Range = explosion.LightRange
	light.Brightness = 0
	light.Shadows = false
	light.Parent = core

	local rig = {
		core = core,
		light = light,
		flash = newPart("Destello", model, {
			Shape = Enum.PartType.Ball,
			Material = Enum.Material.Neon,
			Color = explosion.FlashColor,
			Transparency = 1,
		}),
		fire = newPart("Fuego", model, {
			Shape = Enum.PartType.Ball,
			Material = Enum.Material.Neon,
			Color = explosion.FireColor,
			Transparency = 1,
		}),
		wave = newPart("Onda", model, {
			Shape = Enum.PartType.Cylinder,
			Material = Enum.Material.Neon,
			Color = explosion.WaveColor,
			Transparency = 1,
		}),
		chunks = {},
		chunksUntil = 0,
	}

	rig.flames = newEmitter(core, "Llamas", {
		Texture = "rbxasset://textures/particles/fire_main.dds",
		Color = ColorSequence.new(explosion.FlashColor, explosion.FireColor),
		LightEmission = 0.8,
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, explosion.FlameSize * 0.4),
			NumberSequenceKeypoint.new(0.4, explosion.FlameSize),
			NumberSequenceKeypoint.new(1, explosion.FlameSize * 0.6),
		}),
		Transparency = NumberSequence.new(0.1, 1),
		Lifetime = NumberRange.new(0.35, 0.7),
		Speed = NumberRange.new(8, 26),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-90, 90),
		Drag = 3,
	})

	rig.smoke = newEmitter(core, "Humo", {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(explosion.SmokeColor),
		Size = NumberSequence.new(explosion.SmokeSize * 0.4, explosion.SmokeSize),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(0.5, 0.6),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(explosion.SmokeLifetime * 0.6, explosion.SmokeLifetime),
		Speed = NumberRange.new(4, 14),
		SpreadAngle = Vector2.new(70, 70),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-30, 30),
		Acceleration = Vector3.new(0, 4, 0),
		Drag = 2,
	})

	rig.sparks = newEmitter(core, "Chispas", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(explosion.SparkColor),
		LightEmission = 1,
		Size = NumberSequence.new(explosion.SparkSize, 0),
		Lifetime = NumberRange.new(explosion.SparkLifetime * 0.5, explosion.SparkLifetime),
		Speed = NumberRange.new(explosion.SparkSpeed * 0.5, explosion.SparkSpeed),
		SpreadAngle = Vector2.new(80, 80),
		Acceleration = Vector3.new(0, -70, 0),
	})

	for i = 1, effectCount(explosion.ChunkCount) do
		rig.chunks[i] = {
			part = newPart("Trozo", model, {
				Material = Enum.Material.Concrete,
				Color = explosion.ChunkColor,
				Transparency = 1,
			}),
		}
	end

	local settings = mineConfig.Sound
	if settings.Enabled then
		local sound = Instance.new("Sound")
		sound.Name = "ExplosionMina"
		sound.SoundId = settings.SoundId
		sound.Volume = settings.Volume
		sound.RollOffMinDistance = settings.RollOffMinDistance
		sound.RollOffMaxDistance = settings.RollOffMaxDistance
		sound.RollOffMode = settings.RollOffMode
		sound.Parent = core
		rig.sound = sound
	end

	return rig
end

local rigs = {}
for index = 1, explosion.PoolSize do
	rigs[index] = buildRig(index)
end
local nextRig = 1

-- Carga texturas y sonido al entrar: si no, la primera explosion se ve
-- sin humo y da un tiron.
task.spawn(function()
	ContentProvider:PreloadAsync({ rigs[1].core })
end)


----------------------------------------------------------------------
-- Explosion
----------------------------------------------------------------------
local function tween(instance, duration, goal)
	TweenService:Create(
		instance,
		TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		goal
	):Play()
end


local function launchChunks(rig, position, floorY)
	rig.chunksUntil = os.clock() + explosion.ChunkLifetime
	rig.floorY = floorY
	for _, chunk in ipairs(rig.chunks) do
		local angle = rng:NextNumber(0, math.pi * 2)
		local speed = explosion.ChunkSpeed * rng:NextNumber(0.35, 1)
		local size = explosion.ChunkSize
		chunk.part.Size = Vector3.new(
			size * rng:NextNumber(0.5, 1.2),
			size * rng:NextNumber(0.4, 0.8),
			size * rng:NextNumber(0.5, 1.2)
		)
		chunk.part.Transparency = 0
		chunk.position = position
		chunk.velocity = Vector3.new(
			math.cos(angle) * speed,
			explosion.ChunkUp * rng:NextNumber(0.5, 1),
			math.sin(angle) * speed
		)
		chunk.rotation = CFrame.Angles(angle, angle * 2, 0)
		chunk.spin = Vector3.new(rng:NextNumber(-9, 9), rng:NextNumber(-9, 9), rng:NextNumber(-9, 9))
		chunk.resting = false
	end
end


local function playExplosion(position, floorY)
	local rig = rigs[nextRig]
	nextRig = nextRig % #rigs + 1

	rig.core.CFrame = CFrame.new(position)

	local flashSize = explosion.FlashSize
	rig.flash.CFrame = CFrame.new(position)
	rig.flash.Size = Vector3.new(flashSize, flashSize, flashSize)
	rig.flash.Transparency = 0
	tween(rig.flash, explosion.FlashTime, {
		Size = rig.flash.Size * 1.6,
		Transparency = 1,
	})

	local fireSize = explosion.FireSize
	rig.fire.CFrame = CFrame.new(position)
	rig.fire.Size = Vector3.new(fireSize, fireSize, fireSize) * 0.35
	rig.fire.Transparency = 0.15
	tween(rig.fire, explosion.FireTime, {
		Size = Vector3.new(fireSize, fireSize, fireSize),
		Transparency = 1,
	})

	-- La onda llega justo hasta el limite del dano: ensena el alcance real.
	-- Cilindro tumbado: X es el grosor, Y/Z el diametro.
	local waveSize = mineConfig.BlastRadius * 2
	rig.wave.CFrame = CFrame.new(position.X, position.Y - 0.75, position.Z)
		* CFrame.Angles(0, 0, math.rad(90))
	rig.wave.Size = Vector3.new(0.2, 2, 2)
	rig.wave.Transparency = 0.35
	tween(rig.wave, explosion.WaveTime, {
		Size = Vector3.new(0.2, waveSize, waveSize),
		Transparency = 1,
	})

	rig.light.Brightness = explosion.LightBrightness
	tween(rig.light, explosion.LightTime, { Brightness = 0 })

	rig.flames:Emit(effectCount(explosion.FlameCount))
	rig.smoke:Emit(effectCount(explosion.SmokeCount))
	rig.sparks:Emit(effectCount(explosion.SparkCount))
	launchChunks(rig, position, floorY)

	if rig.sound then
		local settings = mineConfig.Sound
		local variance = settings.PlaybackSpeedVariance
		rig.sound.PlaybackSpeed = settings.PlaybackSpeed + rng:NextNumber(-variance, variance)
		rig.sound.TimePosition = 0
		rig.sound:Play()
	end
end


-- Los trozos se mueven a mano: sin fisica no empujan a nadie ni cuestan red.
local function updateChunks(dt)
	local now = os.clock()
	for _, rig in ipairs(rigs) do
		if rig.chunksUntil > 0 then
			local left = rig.chunksUntil - now
			for _, chunk in ipairs(rig.chunks) do
				if left <= 0 then
					chunk.part.Transparency = 1
				else
					if not chunk.resting then
						chunk.velocity += Vector3.new(0, -Workspace.Gravity * 0.5 * dt, 0)
						chunk.position += chunk.velocity * dt
						local spin = chunk.spin * dt
						chunk.rotation *= CFrame.Angles(spin.X, spin.Y, spin.Z)
						local restY = rig.floorY + chunk.part.Size.Y / 2
						if chunk.position.Y <= restY and chunk.velocity.Y < 0 then
							chunk.position = Vector3.new(chunk.position.X, restY, chunk.position.Z)
							chunk.resting = true
						end
						chunk.part.CFrame = CFrame.new(chunk.position) * chunk.rotation
					end
					if left < 0.5 then
						chunk.part.Transparency = 1 - left / 0.5
					end
				end
			end
			if left <= 0 then
				rig.chunksUntil = 0
			end
		end
	end
end


----------------------------------------------------------------------
-- Sacudida de camara
----------------------------------------------------------------------
-- Solo desplaza el encuadre y lo inclina: nunca cambia hacia donde apunta
-- el jugador, asi que no desvia la punteria.
local shakeStrength = 0
local shakenHumanoid = nil

local function addShake(position)
	local camera = Workspace.CurrentCamera
	if not shake.Enabled or GuiService.ReducedMotionEnabled or not camera then
		return
	end
	local distance = (camera.CFrame.Position - position).Magnitude
	local strength = math.clamp(1 - distance / shake.Radius, 0, 1) ^ 1.5
	shakeStrength = math.max(shakeStrength, strength)
end


local function resetShake()
	if shakenHumanoid then
		shakenHumanoid.CameraOffset = Vector3.zero
		shakenHumanoid = nil
	end
end


local function updateShake(dt)
	if shakeStrength <= 0 then
		return
	end
	shakeStrength = math.max(0, shakeStrength - dt / shake.Duration)
	if shakeStrength <= 0 then
		resetShake()
		return
	end

	local camera = Workspace.CurrentCamera
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid ~= shakenHumanoid then
		resetShake()
		shakenHumanoid = humanoid
	end

	-- Con la mira puesta el campo de vision es menor y la sacudida tambien.
	local scale = shakeStrength * math.clamp(camera.FieldOfView / 70, 0, 1)
	local t = os.clock() * shake.Speed
	if humanoid then
		humanoid.CameraOffset = Vector3.new(
			math.noise(t, 0.5),
			math.noise(t, 10.5),
			math.noise(t, 20.5)
		) * 2 * shake.Offset * scale
	end
	camera.CFrame *= CFrame.Angles(0, 0, math.rad(shake.Roll) * 2 * math.noise(t, 30.5) * scale)
end


-- Despues de la camara de Roblox y de la camara bloqueada de SniperClient.
RunService:BindToRenderStep("ExplosionFx", Enum.RenderPriority.Last.Value - 1, function(dt)
	updateChunks(math.min(dt, 0.1))
	updateShake(dt)
end)


----------------------------------------------------------------------
-- Empuje
----------------------------------------------------------------------
local pushToken = 0

local function applyPush(push)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or humanoid.Health <= 0 then
		return
	end

	-- Sin PlatformStand el Humanoid frena el empuje en un par de frames.
	pushToken += 1
	local token = pushToken
	humanoid.PlatformStand = true
	local velocity = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(
		velocity.X + push.X,
		math.max(velocity.Y, 0) + push.Y,
		velocity.Z + push.Z
	)
	task.delay(mineConfig.Push.StunTime, function()
		if token == pushToken and humanoid.Parent then
			humanoid.PlatformStand = false
		end
	end)
end


----------------------------------------------------------------------
-- Crateres
----------------------------------------------------------------------
local craters = {}

local function fadeCrater(entry)
	for _, part in ipairs(entry.model:GetChildren()) do
		tween(part, crater.FadeTime, { Transparency = 1 })
	end
	task.delay(crater.FadeTime + 0.1, function()
		entry.model:Destroy()
	end)
end


local function clearCraters()
	for _, entry in ipairs(craters) do
		entry.model:Destroy()
	end
	table.clear(craters)
end


-- Un hueco recien abierto: fuera las marcas que taparian la abertura.
local function removeCratersNear(position)
	local reach = crater.Radius + mineConfig.Hole.SizeX
	for index = #craters, 1, -1 do
		if (craters[index].position - position).Magnitude < reach then
			craters[index].model:Destroy()
			table.remove(craters, index)
		end
	end
end


local function findFloor(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = CollectionService:GetTagged("TrackFloor")
	return Workspace:Raycast(position + Vector3.new(0, 4, 0), Vector3.new(0, -20, 0), params)
end


local function spawnCrater(position, floorHit)
	if not crater.Enabled then
		return
	end

	local surfaceY = floorHit.Position.Y
	local floorColor = floorHit.Instance.Color
	local floorMaterial = floorHit.Instance.Material
	local radius = crater.Radius
	local depth = crater.ScarDepth

	local model = Instance.new("Model")
	model.Name = "CraterMina"

	local flat = CFrame.Angles(0, 0, math.rad(90))
	local innerColor = crater.ScarColor:Lerp(floorColor, 0.08)
	local midColor = crater.RingColor:Lerp(floorColor, 0.18)

	-- Punto al azar a cierta distancia del centro.
	local function around(distance, y)
		local angle = rng:NextNumber(0, math.pi * 2)
		return Vector3.new(
			position.X + math.cos(angle) * distance,
			y,
			position.Z + math.sin(angle) * distance
		), angle
	end

	-- Marca quemada: manchas superpuestas, cada una un poco mas alta para
	-- que no parpadeen entre si.
	for i = 1, crater.ScarPatches do
		local spot = around(rng:NextNumber(0, radius * 0.45), surfaceY + 0.03 + i * 0.004)
		local diameter = radius * rng:NextNumber(0.56, 1.44)
		newPart("Mancha", model, {
			Shape = Enum.PartType.Cylinder,
			Material = Enum.Material.Slate,
			Color = midColor:Lerp(innerColor, rng:NextNumber(0.3, 1)),
			Transparency = crater.ScarTransparency + rng:NextNumber(0, 0.08),
			Size = Vector3.new(math.max(0.06, depth * rng:NextNumber(0.45, 1)), diameter, diameter),
			CFrame = CFrame.new(spot) * flat,
		})
	end

	newPart("Centro", model, {
		Shape = Enum.PartType.Cylinder,
		Material = Enum.Material.Asphalt,
		Color = crater.ScarColor:Lerp(Color3.new(0, 0, 0), 0.2),
		Transparency = 0.08,
		Size = Vector3.new(depth, radius * 0.56, radius * 0.56),
		CFrame = CFrame.new(position.X, surfaceY + 0.08, position.Z) * flat,
	})

	for _ = 1, crater.EdgePatches do
		local spot = around(radius * rng:NextNumber(0.55, 1.05), surfaceY + 0.05)
		newPart("BordeQuemado", model, {
			Material = Enum.Material.Slate,
			Color = midColor:Lerp(floorColor, rng:NextNumber(0.1, 0.35)),
			Transparency = crater.ScarTransparency + rng:NextNumber(0.05, 0.2),
			Size = Vector3.new(rng:NextNumber(1.2, 3.2), depth * 0.4, rng:NextNumber(1, 2.8)),
			CFrame = CFrame.new(spot) * CFrame.Angles(0, rng:NextNumber(-math.pi, math.pi), 0),
		})
	end

	-- Grietas que salen del centro.
	for _ = 1, crater.CrackCount do
		local length = rng:NextNumber(crater.CrackLengthMin, crater.CrackLengthMax)
		local spot, angle = around(rng:NextNumber(0.6, radius * 0.35) + length / 2, surfaceY + 0.045)
		newPart("Grieta", model, {
			Material = Enum.Material.Slate,
			Color = crater.CrackColor,
			Transparency = 0.05,
			Size = Vector3.new(length, 0.07, crater.CrackWidth * rng:NextNumber(0.7, 1.5)),
			CFrame = CFrame.new(spot) * CFrame.Angles(0, -angle + rng:NextNumber(-0.18, 0.18), 0),
		})
	end

	-- Trozos de piso levantados.
	local tilt = math.rad(crater.FractureTilt)
	for _ = 1, crater.FractureCount do
		local size = Vector3.new(
			rng:NextNumber(crater.FractureSizeMin.X, crater.FractureSizeMax.X),
			rng:NextNumber(crater.FractureSizeMin.Y, crater.FractureSizeMax.Y),
			rng:NextNumber(crater.FractureSizeMin.Z, crater.FractureSizeMax.Z)
		)
		local lift = rng:NextNumber(crater.FractureLiftMin, crater.FractureLiftMax)
		local spot = around(radius * rng:NextNumber(0.1, 0.8), surfaceY + lift)
		newPart("Fractura", model, {
			Material = floorMaterial,
			Color = floorColor:Lerp(crater.FractureColor, 0.75),
			CastShadow = true,
			Size = size,
			CFrame = CFrame.new(spot)
				* CFrame.Angles(0, rng:NextNumber(-math.pi, math.pi), 0)
				* CFrame.Angles(rng:NextNumber(-tilt, tilt), 0, rng:NextNumber(-tilt, tilt)),
		})
	end

	model.Parent = craterFolder
	table.insert(craters, { model = model, position = position })
	if #craters > effectCount(crater.MaxCount) then
		fadeCrater(table.remove(craters, 1))
	end
end


----------------------------------------------------------------------
-- Eventos del servidor
----------------------------------------------------------------------
local remotes = ReplicatedStorage:WaitForChild("SniperRemotes")

remotes:WaitForChild(mineConfig.ExplodedRemote).OnClientEvent:Connect(function(position, showCrater, push)
	local floorHit = findFloor(position)
	if showCrater and floorHit then
		playExplosion(position, floorHit.Position.Y)
		spawnCrater(position, floorHit)
	else
		-- Hay un hueco: los trozos caen por el.
		playExplosion(position, position.Y - 60)
		removeCratersNear(position)
	end
	addShake(position)
	if push then
		applyPush(push)
	end
end)

-- Con posicion solo se ha reparado ese trozo de suelo; sin ella, la pista.
remotes:WaitForChild(mineConfig.RepairedRemote).OnClientEvent:Connect(function(position)
	if position then
		removeCratersNear(position)
	else
		clearCraters()
	end
end)

print("[ExplosionClient] Efectos de minas listos (v" .. Config.Version .. ").")
