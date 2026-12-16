--[[
	CoverDestructionClient.luau
	ModuleScript local (StarterPlayerScripts) que dibuja la destruccion.

	El servidor es el unico que decide que celdas se rompen y donde caen los
	escombros fisicos. Este modulo solo escucha "CoverImpact" y genera:
	  - astillas pequenas con pooling y presupuesto,
	  - polvo con ParticleEmitter (barato, sin replicar Parts).

	Las astillas usan la posicion, tamano y color reales de cada celda
	destruida, por eso se ven coherentes con la geometria de la cobertura.
	Nada de lo que ocurre aqui altera la estructura real del mapa.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local destruction = Config.Destruction
local TouchControls = require(script.Parent:WaitForChild("TouchControls"))

local remotes = ReplicatedStorage:WaitForChild("SniperRemotes")
local CoverImpact = remotes:WaitForChild(destruction.RemoteName or "CoverImpact")

local rng = Random.new()


----------------------------------------------------------------------
-- Contenedor de escombros locales
----------------------------------------------------------------------
local function getDebrisFolder()
	local folder = Workspace:FindFirstChild("EscombrosCliente")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "EscombrosCliente"
		folder.Parent = Workspace
	end
	return folder
end


----------------------------------------------------------------------
-- Astillas con pooling
----------------------------------------------------------------------
local grainPool = {}
local activeGrains = {}

local function newGrain()
	local grain = Instance.new("Part")
	grain.Name = "AstillaCliente"
	grain.Shape = Enum.PartType.Block
	grain.Anchored = true
	grain.CanCollide = false
	grain.CanQuery = false
	grain.CanTouch = false
	grain.CastShadow = false
	grain.Material = Enum.Material.SmoothPlastic
	grain.TopSurface = Enum.SurfaceType.Smooth
	grain.BottomSurface = Enum.SurfaceType.Smooth
	return grain
end

local function acquireGrain()
	local grain = table.remove(grainPool)
	if not grain then
		grain = newGrain()
	end
	return grain
end

local function releaseGrain(grain)
	grain.Anchored = true
	grain.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
	grain.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
	grain.Parent = nil
	grainPool[#grainPool + 1] = grain
end

local function randomUnit()
	return Vector3.new(
		rng:NextNumber(-1, 1),
		rng:NextNumber(-1, 1),
		rng:NextNumber(-1, 1)
	).Unit
end

local function saturate(value)
	return math.clamp(value, 0, 1)
end


----------------------------------------------------------------------
-- Forma de la astilla segun el material de la cobertura
----------------------------------------------------------------------
local function shardSizeFor(kind, base)
	if kind == "Crate" then
		-- Madera: astillas alargadas.
		return Vector3.new(
			base * rng:NextNumber(0.25, 0.45),
			base * rng:NextNumber(0.25, 0.45),
			base * rng:NextNumber(1.8, 4.2)
		)
	elseif kind == "Barrel" then
		-- Metal: placas delgadas y largas.
		return Vector3.new(
			base * rng:NextNumber(0.12, 0.25),
			base * rng:NextNumber(0.7, 1.4),
			base * rng:NextNumber(1.4, 2.8)
		)
	end
	-- Concreto: bloques mas cubicos.
	local cube = base * rng:NextNumber(0.7, 1.6)
	return Vector3.new(cube, cube * rng:NextNumber(0.7, 1.2), cube)
end


----------------------------------------------------------------------
-- Astillas por celda destruida
----------------------------------------------------------------------
local function spawnCellShards(kind, settings, cellData, payload, available)
	local position = cellData[1]
	local size = cellData[2]
	local color = cellData[3]
	local cellCFrame = cellData[5]
	if typeof(position) ~= "Vector3" or typeof(size) ~= "Vector3" then
		return 0
	end
	if typeof(color) ~= "Color3" then
		color = settings.Color
	end
	if typeof(cellCFrame) ~= "CFrame" then
		cellCFrame = CFrame.new(position)
	end

	local minDimension = math.min(size.X, size.Y, size.Z)
	local base = math.clamp(
		minDimension * (destruction.ShardBaseSizeFactor or 0.13),
		destruction.ShardMinBase or 0.07,
		destruction.ShardMaxBase or 0.5
	)
	-- ShardScale reduce todas las astillas por igual para que vuelen como
	-- fragmentos finos y no como trozos del tamano de la celda.
	base *= (destruction.ShardScale or 1)
	local requested = math.clamp(destruction.ShardsPerCell or 6, 1, destruction.ShardMaxPerCell or 10)
	local count = math.min(requested, available)
	if count <= 0 then
		return 0
	end

	local normal = payload.normal
	local direction = payload.direction
	local folder = getDebrisFolder()
	local now = os.clock()

	for _ = 1, count do
		local grain = acquireGrain()
		local shardSize = shardSizeFor(kind, base)
		-- Grosor minimo: las placas de metal quedaban tan finas que casi
		-- no se veian a distancia. Siguen siendo astillas pequenas.
		local minGrain = destruction.GrainMinSize or 0.05
		shardSize = Vector3.new(
			math.max(shardSize.X, minGrain),
			math.max(shardSize.Y, minGrain),
			math.max(shardSize.Z, minGrain)
		)

		local shape = Enum.PartType.Block
		if kind == "LowWall" and rng:NextNumber() < 0.3 then
			shape = Enum.PartType.Ball
		end
		grain.Shape = shape
		grain.Size = shardSize
		grain.Material = settings.Material
		grain.Color = color:Lerp(Color3.new(1, 1, 1), rng:NextNumber(0.02, 0.16))
		grain.Transparency = 0
		grain.CanCollide = rng:NextNumber() < (destruction.GrainCollideRatio or 0.15)

		local inside = Vector3.new(
			rng:NextNumber(-0.42, 0.42) * size.X,
			rng:NextNumber(-0.42, 0.42) * size.Y,
			rng:NextNumber(-0.42, 0.42) * size.Z
		)
		-- La celda puede estar rotada (por ejemplo, los barriles van
		-- girados 90 grados): el offset se transforma con su CFrame real.
		local worldPosition = cellCFrame * inside
		grain.CFrame = CFrame.new(worldPosition + normal * 0.08)
			* CFrame.Angles(
				rng:NextNumber(0, math.pi * 2),
				rng:NextNumber(0, math.pi * 2),
				rng:NextNumber(0, math.pi * 2)
			)
		grain.Anchored = false
		grain.Parent = folder

		-- Direccion: la celda se abre hacia fuera del impacto, con un
		-- componente de la normal y de la direccion real del disparo.
		local away = worldPosition - payload.position
		if away.Magnitude < 0.01 then
			away = normal
		end
		local push = (away.Unit * 0.45
			+ normal.Unit * 0.3
			+ direction.Unit * 0.2
			+ randomUnit() * 0.45).Unit

		local speed = rng:NextNumber(
			destruction.GrainSpeedMin or 3,
			destruction.GrainSpeedMax or 11
		) * 0.8
		grain.AssemblyLinearVelocity = push * speed
			+ Vector3.new(0, rng:NextNumber(0.8, 3.5), 0)
		grain.AssemblyAngularVelocity = randomUnit() * rng:NextNumber(8, 24)

		local lifetime = (destruction.GrainLifetime or 1.4)
			* rng:NextNumber(0.75, 1.35)
		local expires = now + lifetime
		activeGrains[#activeGrains + 1] = {
			part = grain,
			expires = expires,
			fadeAt = expires - (destruction.GrainFadeTime or 0.35),
		}
	end

	return count
end


----------------------------------------------------------------------
-- Polvo por celda
----------------------------------------------------------------------
local activeDust = {}

local function spawnDustAt(kind, settings, position, normal, count)
	if #activeDust >= (destruction.MaxActiveDust or 56) then
		return
	end
	count = math.clamp(math.floor(count), 0, 30)
	if count <= 0 then
		return
	end

	local folder = getDebrisFolder()
	local holder = Instance.new("Part")
	holder.Name = "NubeDePolvo"
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.Transparency = 1
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.CastShadow = false
	holder.CFrame = CFrame.new(position + normal * 0.3)
	holder.Parent = folder

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Polvo"
	emitter.Texture = destruction.DustTexture
	emitter.Color = ColorSequence.new(settings.DustColor)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, (destruction.DustSize or 0.9) * 0.35),
		NumberSequenceKeypoint.new(0.35, destruction.DustSize or 0.9),
		NumberSequenceKeypoint.new(1, (destruction.DustSize or 0.9) * 1.8),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, destruction.DustTransparency or 0.5),
		NumberSequenceKeypoint.new(0.5, 0.75),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(
		(destruction.DustLifetime or 1.1) * 0.7,
		(destruction.DustLifetime or 1.1) * 1.3
	)
	emitter.Speed = NumberRange.new(
		(destruction.DustSpeed or 4) * 0.2,
		destruction.DustSpeed or 4
	)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-60, 60)
	emitter.Drag = 2
	emitter.Acceleration = Vector3.new(0, 2.5, 0)
	emitter.LightEmission = 0
	emitter.Rate = 0
	emitter.Parent = holder
	emitter:Emit(count)

	activeDust[#activeDust + 1] = {
		part = holder,
		expires = os.clock() + (destruction.DustLifetime or 1.1) * 1.4 + 0.2,
	}
end


----------------------------------------------------------------------
-- Impacto completo (compatible con payload viejo y nuevo)
----------------------------------------------------------------------
local function handleImpact(payload)
	local kind = payload.coverType
	local settings = destruction.Cells[kind]
	if not settings then
		return
	end

	local position = payload.position
	local normal = payload.normal
	local direction = payload.direction
	if typeof(position) ~= "Vector3"
		or typeof(normal) ~= "Vector3"
		or typeof(direction) ~= "Vector3"
	then
		return
	end
	if normal.Magnitude < 0.001 then
		normal = Vector3.new(0, 1, 0)
	end
	if direction.Magnitude < 0.001 then
		direction = normal
	end

	normal = normal.Unit
	direction = direction.Unit

	local safePayload = {
		position = position,
		normal = normal,
		direction = direction,
		coverType = kind,
		phase = payload.phase,
		grains = payload.grains,
		dust = payload.dust,
		destroyed = payload.destroyed,
		collapsed = payload.collapsed == true,
		integrityRatio = payload.integrityRatio,
	}

	local cells = payload.cells
	local cellCount = if typeof(cells) == "table" then #cells else 0

	-- Astillas: una tanda por cada celda destruida, con su geometria.
	local available = TouchControls.effectCount(destruction.MaxActiveGrains or 180) - #activeGrains
	if payload.phase ~= "gone" and available > 0 and cellCount > 0 then
		for _, cellData in ipairs(cells) do
			if available <= 0 then
				break
			end
			local used = spawnCellShards(kind, settings, cellData, safePayload, available)
			available -= used
		end
	elseif payload.phase ~= "gone" and available > 0 and (tonumber(payload.grains) or 0) > 0 then
		-- Compatibilidad: payload antiguo sin celdas. Se usa el punto de
		-- impacto como unica fuente de astillas.
		local legacyCell = { position, Vector3.new(0.8, 0.8, 0.8), settings.Color }
		spawnCellShards(kind, settings, legacyCell, safePayload, available)
	end

	-- Polvo: si hay celdas, nace desde cada una. Si no, desde el impacto.
	local dustBudget = TouchControls.effectCount(destruction.MaxActiveDust or 56) - #activeDust
	if dustBudget > 0 and cellCount > 0 then
		local perCell = math.max(1, math.floor((tonumber(payload.dust) or settings.DustPerHit) / cellCount))
		for _, cellData in ipairs(cells) do
			if dustBudget <= 0 then
				break
			end
			local cellPosition = cellData[1]
			if typeof(cellPosition) == "Vector3" then
				spawnDustAt(kind, settings, cellPosition, normal, perCell)
				dustBudget -= perCell
			end
		end
	elseif dustBudget > 0 then
		local count = tonumber(payload.dust) or settings.DustPerHit
		spawnDustAt(kind, settings, position, normal, count)
	end

	-- El colapso final deja una nube extra en el ultimo punto conocido.
	if payload.phase == "gone" and payload.collapsed == true and dustBudget > 0 then
		spawnDustAt(kind, settings, position, normal, math.min(8, settings.DustPerHit + 3))
	end
end


----------------------------------------------------------------------
-- Limpieza por presupuesto
----------------------------------------------------------------------
RunService.Heartbeat:Connect(function()
	local now = os.clock()

	for index = #activeGrains, 1, -1 do
		local entry = activeGrains[index]
		if now >= entry.expires or not entry.part.Parent then
			table.remove(activeGrains, index)
			releaseGrain(entry.part)
		elseif now >= entry.fadeAt then
			local fade = math.max(0.001, entry.expires - entry.fadeAt)
			entry.part.Transparency = saturate((now - entry.fadeAt) / fade)
		end
	end

	for index = #activeDust, 1, -1 do
		local entry = activeDust[index]
		if now >= entry.expires or not entry.part.Parent then
			table.remove(activeDust, index)
			entry.part:Destroy()
		end
	end
end)


----------------------------------------------------------------------
-- Evento del servidor
----------------------------------------------------------------------
CoverImpact.OnClientEvent:Connect(function(payload)
	if typeof(payload) ~= "table" then
		return
	end
	handleImpact(payload)
end)


-- Un ModuleScript debe devolver un valor; SniperClient lo carga con require.
return true
