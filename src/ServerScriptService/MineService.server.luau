--[[
	MineService.server.luau
	Script (servidor) que debe vivir en ServerScriptService.

	Coloca minas explosivas visibles a lo largo de la pista y las hace
	parpadear con una luz roja. Todo lo decide el servidor:

	  - Donde aparecen (busca carriles libres para que no queden dentro
	    de una cobertura y siempre se vean).
	  - Cuando se activan al acercarse un jugador, o cuando una
	    cobertura (o uno de sus escombros) entra en contacto con la
	    mina.
	  - La explosion, el radio de dano y la reaparicion.

	El cliente no puede activar ni desactivar minas: solo ve el parpadeo
	y los efectos que replica el servidor. Todos los numeros viven en
	Config.Mine.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local mineConfig = Config.Mine
local CoverDestruction = require(script.Parent:WaitForChild("CoverDestructionService"))
local RestoreQueue = require(script.Parent:WaitForChild("RestoreQueue"))
local SpawnProtection = require(script.Parent:WaitForChild("SpawnProtection"))
local ScoreService = require(script.Parent:WaitForChild("ScoreService"))

local MAP_NAME = "FrancotiradorMapa"

local mines = {}
local folder = nil
local craterFolder = nil
local started = false

-- Huecos reales abiertos en el piso por explosiones repetidas.
local removedFloorParts = {}
local addedFloorParts = {}

-- Conteo de explosiones y huecos por lugar (clave por posicion de mina).
-- Se lleva por posicion, no por mina, porque las minas reaparecen en sitios
-- aleatorios: la regla del hueco es "4 explosiones en el MISMO lugar".
local explosionCountsByPos = {}
local holesByPos = {}

-- Canal solo-servidor para que el rifle detone una mina. No es un
-- RemoteEvent: el cliente no puede invocarlo.
local previousHitSignal = script.Parent:FindFirstChild("MineHit")
if previousHitSignal then
	previousHitSignal:Destroy()
end
local hitSignal = Instance.new("BindableFunction")
hitSignal.Name = "MineHit"
hitSignal.Parent = script.Parent

-- Canal solo-servidor para reactivar todas las minas de golpe (rondas/pruebas).
-- No es un RemoteEvent.
local previousResetSignal = script.Parent:FindFirstChild("MineReset")
if previousResetSignal then
	previousResetSignal:Destroy()
end
local resetSignal = Instance.new("BindableFunction")
resetSignal.Name = "MineReset"
resetSignal.Parent = script.Parent


----------------------------------------------------------------------
-- Utilidades
----------------------------------------------------------------------
local function getMap()
	return Workspace:FindFirstChild(MAP_NAME)
end


local function waitForMap()
	local map = getMap()
	if map then
		return map
	end

	local waited = 0
	while not map and waited < 10 do
		task.wait(0.2)
		waited += 0.2
		map = getMap()
	end
	return map
end


-- Carpeta de marcas/crateres. Se declara aqui (antes de isClear) porque
-- isClear la usa para excluir escombros al buscar un sitio libre.
local function getCraterFolder()
	if craterFolder and craterFolder.Parent then
		return craterFolder
	end
	craterFolder = Workspace:FindFirstChild("MarcasExplosion")
	if not craterFolder then
		craterFolder = Instance.new("Folder")
		craterFolder.Name = "MarcasExplosion"
		craterFolder.Parent = Workspace
	end
	return craterFolder
end


local function makePart(props, parent)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	-- Las piezas de la mina SI son consultables: el rifle debe poder
	-- acertarles para detonarla. Las chispas y la esfera de la explosion
	-- se crean aparte con CanQuery = false.
	part.CanQuery = true
	part.CanTouch = false
	part.CastShadow = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in pairs(props) do
		part[key] = value
	end
	part.Parent = parent
	return part
end


----------------------------------------------------------------------
-- Construccion de una mina
----------------------------------------------------------------------
local function buildMine(position, index)
	local model = Instance.new("Model")
	model.Name = string.format("Mina_%02d", index)
	model:SetAttribute("Mine", true)
	model:SetAttribute("MineIndex", index)
	model:SetAttribute("MineX", position.X)
	model:SetAttribute("MineZ", position.Z)
	model:SetAttribute("BlinkPhase", index * mineConfig.BlinkPhaseStep)
	model:SetAttribute("Fusing", false)
	CollectionService:AddTag(model, mineConfig.Tag)

	-- Cuerpo: cilindro bajo apoyado en la pista.
	local base = makePart({
		Name = "Cuerpo",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(mineConfig.BaseThickness, mineConfig.BaseSize, mineConfig.BaseSize),
		CFrame = CFrame.new(position + Vector3.new(0, mineConfig.BaseThickness / 2, 0))
			* CFrame.Angles(0, 0, math.rad(90)),
		Material = mineConfig.BaseMaterial,
		Color = mineConfig.BaseColor,
	}, model)

	-- Aro rojo que asoma por el borde: hace la mina visible desde lejos.
	local rim = makePart({
		Name = "Aro",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.12, mineConfig.BaseSize + 0.5, mineConfig.BaseSize + 0.5),
		CFrame = CFrame.new(position + Vector3.new(0, 0.16, 0))
			* CFrame.Angles(0, 0, math.rad(90)),
		Material = Enum.Material.Neon,
		Color = mineConfig.RimColor,
		Transparency = mineConfig.RimTransparency,
		CastShadow = false,
	}, model)

	-- Cupula roja: parte visible que parpadea con la luz.
	local dome = makePart({
		Name = "Luz",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(mineConfig.DomeSize, mineConfig.DomeSize, mineConfig.DomeSize),
		CFrame = CFrame.new(position + Vector3.new(
			0,
			mineConfig.BaseThickness + mineConfig.DomeSize / 2,
			0
		)),
		Material = Enum.Material.Neon,
		Color = mineConfig.DomeColor,
		Transparency = mineConfig.DomeBrightTransparency,
		CastShadow = false,
	}, model)

	local light = Instance.new("PointLight")
	light.Name = "LuzRoja"
	light.Color = mineConfig.LightColor
	light.Range = mineConfig.LightRange
	light.Brightness = mineConfig.LightBrightness
	light.Shadows = mineConfig.LightShadows
	light.Parent = dome

	model.PrimaryPart = base
	model.Parent = folder

	return {
		model = model,
		base = base,
		rim = rim,
		dome = dome,
		light = light,
		position = position,
		spawnPosition = position,
		index = index,
		phase = index * mineConfig.BlinkPhaseStep,
		active = true,
		fusing = false,
		fuseEnd = 0,
		blinkOn = true,
	}
end


----------------------------------------------------------------------
-- Colocacion sobre la pista
----------------------------------------------------------------------
-- Las carpetas del propio mapa (suelo, barandillas, marcas, salida y
-- puesto) no cuentan como obstaculo. Cualquier otra parte dentro de la
-- caja de comprobacion bloquea la posicion (normalmente una cobertura).
local function isIgnoredPart(part)
	local map = getMap()
	if not map then
		return false
	end

	for _, folderName in ipairs({
		"Pista",
		"Barandillas",
		"Marcas",
		"Salida",
		"PuestoFrancotirador",
	}) do
		local ignore = map:FindFirstChild(folderName)
		if ignore and part:IsDescendantOf(ignore) then
			return true
		end
	end
	return false
end


local function isClear(x, z, ignoreMine)
	if not folder then
		return true
	end

	-- Evita colocar una mina encima de otra (isClear ignora la carpeta
	-- completa de minas para no bloquearse a si misma).
	local clearance = mineConfig.Clearance or 5
	local minDist2 = (clearance * 2) * (clearance * 2)
	for _, other in ipairs(mines) do
		if other ~= ignoreMine then
			local dx = other.position.X - x
			local dz = other.position.Z - z
			if (dx * dx + dz * dz) < minDist2 then
				return false
			end
		end
	end

	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { folder, getCraterFolder() }
	params.RespectCanCollide = false

	local size = Vector3.new(clearance * 2, 8, clearance * 2)
	local parts = Workspace:GetPartBoundsInBox(CFrame.new(x, 4, z), size, params)
	for _, part in ipairs(parts) do
		if not isIgnoredPart(part) then
			return false
		end
	end

	-- Debe haber piso debajo (si hubo un hueco, no reaparecer ahi).
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { folder, getCraterFolder() }
	rayParams.IgnoreWater = true
	local result = Workspace:Raycast(Vector3.new(x, 4, z), Vector3.new(0, -20, 0), rayParams)
	if not result or not result.Instance then
		return false
	end
	local hit = result.Instance
	local isFloor = CollectionService:HasTag(hit, "TrackFloor")
		or (hit.Name and string.sub(hit.Name, 1, 6) == "Pista_")
	if not isFloor then
		return false
	end

	return true
end


local function getMineRows()
	local rows = {}
	local z = mineConfig.StartZ
	while z <= mineConfig.EndZ do
		table.insert(rows, z)
		z += mineConfig.RowSpacing
	end
	return rows
end


local function findRandomMinePosition(ignoreMine)
	local lanes = mineConfig.Lanes or {}
	local laneCount = #lanes
	if laneCount == 0 then
		return nil
	end

	local rows = getMineRows()
	local rowCount = #rows
	if rowCount == 0 then
		return nil
	end

	local rng = Random.new()
	local rowStart = rng:NextInteger(1, rowCount)
	local laneStart = rng:NextInteger(1, laneCount)

	for rowOffset = 0, rowCount - 1 do
		local z = rows[((rowStart - 1 + rowOffset) % rowCount) + 1]
		for laneOffset = 0, laneCount - 1 do
			local x = lanes[((laneStart - 1 + laneOffset) % laneCount) + 1]
			if isClear(x, z, ignoreMine) then
				return Vector3.new(x, 0, z)
			end
		end
	end

	return nil
end


local function moveMine(mine, newPosition)
	if not mine or not mine.model then
		return
	end
	local old = mine.position
	local delta = newPosition - old
	if delta.Magnitude > 0.01 then
		mine.model:PivotTo(mine.model:GetPivot() + delta)
	end
	mine.position = newPosition
end


local function posKey(position)
	return string.format("%d:%d", math.floor(position.X + 0.5), math.floor(position.Z + 0.5))
end


local function placeMines()
	local map = waitForMap()

	folder = Instance.new("Folder")
	folder.Name = mineConfig.FolderName
	folder.Parent = map or Workspace

	local lanes = mineConfig.Lanes
	local laneCount = #lanes
	if laneCount == 0 then
		warn("[MineService] Config.Mine.Lanes esta vacio: no se colocan minas.")
		return
	end

	local placed = 0
	local z = mineConfig.StartZ
	while z <= mineConfig.EndZ and placed < mineConfig.MaxMines do
		-- Se rota el carril inicial para repartir las minas por la pista.
		local firstLane = (placed % laneCount) + 1
		for offset = 0, laneCount - 1 do
			local laneIndex = ((firstLane - 1 + offset) % laneCount) + 1
			local x = lanes[laneIndex]
			if isClear(x, z) then
				placed += 1
				local mine = buildMine(Vector3.new(x, 0, z), placed)
				table.insert(mines, mine)
				break
			end
		end
		z += mineConfig.RowSpacing
	end
end


----------------------------------------------------------------------
-- Parpadeo de la luz roja
----------------------------------------------------------------------
local function setBlink(mine, on)
	if mine.blinkOn == on then
		return
	end
	mine.blinkOn = on
	mine.light.Enabled = on
	mine.dome.Transparency = on
		and mineConfig.DomeBrightTransparency
		or mineConfig.DomeDimTransparency
end


local function updateBlink(now)
	for _, mine in ipairs(mines) do
		if mine.active then
			local interval = mineConfig.BlinkInterval
			if mine.fusing then
				interval = math.max(0.08, interval / math.max(1, mineConfig.FuseBlinkSpeed))
			end
			local t = (now + mine.phase) % interval
			setBlink(mine, t < interval * mineConfig.BlinkOnFraction)
		end
	end
end


----------------------------------------------------------------------
-- Activacion por proximidad
----------------------------------------------------------------------
local function getRoot(player)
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


local function clearCraters()
	local target = Workspace:FindFirstChild("MarcasExplosion")
	if target then
		target:ClearAllChildren()
	end
	if craterFolder and craterFolder.Parent then
		craterFolder:ClearAllChildren()
	end
end


local function restoreFloorHoles()
	for _, part in ipairs(addedFloorParts) do
		if part and part.Parent then
			part:Destroy()
		end
	end
	table.clear(addedFloorParts)

	for _, info in ipairs(removedFloorParts) do
		local part = info.part
		local parent = info.parent
		if part and parent and parent.Parent then
			part.Parent = parent
		end
	end
	table.clear(removedFloorParts)
end


local function openFloorHole(position)
	local settings = mineConfig.Hole
	if not settings or not settings.Enabled then
		return false
	end

	local origin = position + Vector3.new(0, 4, 0)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { getCraterFolder(), folder }
	params.IgnoreWater = true

	local result = Workspace:Raycast(origin, Vector3.new(0, -20, 0), params)
	if not result or not result.Instance then
		return false
	end

	local floor = result.Instance
	local isFloor = CollectionService:HasTag(floor, "TrackFloor")
		or (floor.Name and string.sub(floor.Name, 1, 6) == "Pista_")
	if not isFloor or not floor:IsA("BasePart") then
		return false
	end
	-- No recortar piezas ya generadas por otro hueco (evita duplicados).
	if floor:GetAttribute("MineHolePiece") == true then
		return false
	end

	local floorMinX = floor.Position.X - floor.Size.X / 2
	local floorMaxX = floor.Position.X + floor.Size.X / 2
	local floorMinZ = floor.Position.Z - floor.Size.Z / 2
	local floorMaxZ = floor.Position.Z + floor.Size.Z / 2

	local halfX = (settings.SizeX or 10) / 2
	local halfZ = (settings.SizeZ or 10) / 2
	local holeMinX = math.clamp(position.X - halfX, floorMinX, floorMaxX)
	local holeMaxX = math.clamp(position.X + halfX, floorMinX, floorMaxX)
	local holeMinZ = math.clamp(position.Z - halfZ, floorMinZ, floorMaxZ)
	local holeMaxZ = math.clamp(position.Z + halfZ, floorMinZ, floorMaxZ)

	-- Si el hueco no queda valido (demasiado chico o fuera), no tocar el piso.
	if holeMaxX - holeMinX < 1 or holeMaxZ - holeMinZ < 1 then
		return false
	end

	local parent = floor.Parent
	local y = floor.Position.Y
	local thickness = floor.Size.Y
	local tramo = floor:GetAttribute("Tramo")
	local rng = Random.new()

	local function makeFloorPiece(name, minX, maxX, minZ, maxZ)
		local sx = maxX - minX
		local sz = maxZ - minZ
		if sx < 0.5 or sz < 0.5 then
			return nil
		end
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.CanCollide = floor.CanCollide
		part.CanQuery = floor.CanQuery
		part.CanTouch = floor.CanTouch
		part.CastShadow = floor.CastShadow
		part.Material = floor.Material
		part.Color = floor.Color
		part.Transparency = floor.Transparency
		part.Reflectance = floor.Reflectance
		part.Size = Vector3.new(sx, thickness, sz)
		part.CFrame = CFrame.new((minX + maxX) / 2, y, (minZ + maxZ) / 2)
		if tramo ~= nil then
			part:SetAttribute("Tramo", tramo)
		end
		part:SetAttribute("MineHolePiece", true)
		CollectionService:AddTag(part, "TrackFloor")
		part.Parent = parent
		table.insert(addedFloorParts, part)
		return part
	end

	-- Guardar original para poder restaurarlo luego.
	table.insert(removedFloorParts, { part = floor, parent = parent })
	floor.Parent = nil

	-- 4 piezas alrededor del hueco (deja el centro vacio).
	makeFloorPiece(floor.Name, floorMinX, holeMinX, floorMinZ, floorMaxZ)
	makeFloorPiece(floor.Name, holeMaxX, floorMaxX, floorMinZ, floorMaxZ)
	makeFloorPiece(floor.Name, holeMinX, holeMaxX, floorMinZ, holeMinZ)
	makeFloorPiece(floor.Name, holeMinX, holeMaxX, holeMaxZ, floorMaxZ)

	-- Borde roto alrededor del hueco para que se vea fracturado.
	local edgeCount = settings.EdgeChunkCount or 6
	local minSize = settings.EdgeChunkSizeMin or Vector3.new(0.8, 0.4, 1.0)
	local maxSize = settings.EdgeChunkSizeMax or Vector3.new(2.2, 0.9, 2.8)
	local edgeColor = settings.EdgeColor or Color3.fromRGB(62, 62, 66)
	local topColor = settings.EdgeTopColor or Color3.fromRGB(40, 40, 44)
	local surfaceY = y + thickness / 2

	for i = 1, edgeCount do
		local side = ((i - 1) % 4) + 1
		local px, pz
		if side == 1 then
			px = rng:NextNumber(holeMinX, holeMaxX)
			pz = holeMinZ + rng:NextNumber(-0.4, 0.4)
		elseif side == 2 then
			px = rng:NextNumber(holeMinX, holeMaxX)
			pz = holeMaxZ + rng:NextNumber(-0.4, 0.4)
		elseif side == 3 then
			px = holeMinX + rng:NextNumber(-0.4, 0.4)
			pz = rng:NextNumber(holeMinZ, holeMaxZ)
		else
			px = holeMaxX + rng:NextNumber(-0.4, 0.4)
			pz = rng:NextNumber(holeMinZ, holeMaxZ)
		end

		local size = Vector3.new(
			rng:NextNumber(minSize.X, maxSize.X),
			rng:NextNumber(minSize.Y, maxSize.Y),
			rng:NextNumber(minSize.Z, maxSize.Z)
		)
		local lift = rng:NextNumber(-0.1, 0.35)
		local tilt = math.rad(rng:NextNumber(-18, 18))
		local cf = CFrame.new(px, surfaceY + size.Y / 2 + lift, pz)
			* CFrame.Angles(0, rng:NextNumber(-math.pi, math.pi), 0)
			* CFrame.Angles(tilt, 0, rng:NextNumber(-math.rad(18), math.rad(18)))

		local chunk = Instance.new("Part")
		chunk.Name = "BordeHueco"
		chunk.Anchored = true
		chunk.CanCollide = false
		chunk.CanQuery = false
		chunk.CanTouch = false
		chunk.CastShadow = true
		chunk.Material = floor.Material
		chunk.Color = edgeColor
		chunk.Size = size
		chunk.CFrame = cf
		chunk.Parent = getCraterFolder()
		table.insert(addedFloorParts, chunk)

		local top = Instance.new("Part")
		top.Name = "BordeHuecoTop"
		top.Anchored = true
		top.CanCollide = false
		top.CanQuery = false
		top.CanTouch = false
		top.CastShadow = false
		top.Material = Enum.Material.Slate
		top.Color = topColor
		top.Size = Vector3.new(size.X * 0.96, math.max(0.05, size.Y * 0.2), size.Z * 0.96)
		top.CFrame = cf * CFrame.new(0, size.Y / 2 - top.Size.Y / 2, 0)
		top.Parent = getCraterFolder()
		table.insert(addedFloorParts, top)
	end

	return true
end


-- owner es el francotirador que la detono de un disparo; nil si la activo
-- la proximidad de alguien (nadie cobra esa muerte).
local function armMine(mine, now, fuseTime, owner)
	if not mine.active or mine.fusing then
		return false
	end
	mine.fusing = true
	mine.owner = owner
	mine.fuseEnd = now + math.max(0, fuseTime or mineConfig.FuseTime)
	mine.model:SetAttribute("Fusing", true)
	return true
end


local function triggerMine(mine, now)
	return armMine(mine, now, mineConfig.FuseTime)
end


local DEBRIS_FOLDERS = {
	EscombrosServidor = true,
	EscombrosCliente = true,
}


-- Una parte activa la mina si es una celda de cobertura o si cuelga de
-- una carpeta de escombros (los fragmentos que deja la destruccion).
local function isTriggerPart(part, checkCovers, checkDebris)
	if checkCovers and part:GetAttribute("CoverCell") == true then
		return true
	end
	if checkDebris then
		local node = part
		while node and node ~= Workspace do
			if DEBRIS_FOLDERS[node.Name] then
				return true
			end
			node = node.Parent
		end
	end
	return false
end


-- Comprueba si hay una cobertura o un escombro dentro del volumen de
-- activacion de la mina. Se consulta la fisica una vez por mina y se
-- filtra solo lo que interesa: la pista, las barandillas y demas
-- partes del mapa no cuentan.
local function hasNearbyTriggerObject(mine)
	local checkCovers = mineConfig.TriggerCovers
	local checkDebris = mineConfig.TriggerDebris
	if not checkCovers and not checkDebris then
		return false
	end

	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { mine.model }
	-- RespectCanCollide = false para incluir escombros pequenos aunque
	-- tengan CanCollide desactivado.
	params.RespectCanCollide = false

	local radius = mineConfig.ObjectTriggerRadius or mineConfig.TriggerRadius
	local height = mineConfig.ObjectTriggerHeight or mineConfig.TriggerHeight
	local size = Vector3.new(radius * 2, height, radius * 2)
	local center = mine.position + Vector3.new(0, height / 2, 0)
	local parts = Workspace:GetPartBoundsInBox(CFrame.new(center), size, params)
	for _, part in ipairs(parts) do
		if isTriggerPart(part, checkCovers, checkDebris) then
			return true
		end
	end
	return false
end


local function updateTriggers(now)
	local radius = mineConfig.TriggerRadius
	local height = mineConfig.TriggerHeight
	local radius2 = radius * radius

	for _, mine in ipairs(mines) do
		if mine.active and not mine.fusing then
			local triggered = false
			for _, player in ipairs(Players:GetPlayers()) do
				local root = getRoot(player)
				if root then
					local delta = root.Position - mine.position
					if math.abs(delta.Y) <= height
						and delta.X * delta.X + delta.Z * delta.Z <= radius2 then
						triggerMine(mine, now)
						triggered = true
						break
					end
				end
			end
			if not triggered and hasNearbyTriggerObject(mine) then
				triggerMine(mine, now)
			end
		end
	end
end


----------------------------------------------------------------------
-- Explosion
----------------------------------------------------------------------
local function spawnCrater(position)
	local settings = mineConfig.Crater
	if not settings or not settings.Enabled then
		return
	end

	local origin = position + Vector3.new(0, 4, 0)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { getCraterFolder(), folder }
	params.IgnoreWater = true

	local result = Workspace:Raycast(origin, Vector3.new(0, -20, 0), params)
	if not result or not result.Instance then
		return
	end

	local hit = result.Instance
	local isFloor = CollectionService:HasTag(hit, "TrackFloor")
		or (hit.Name and string.sub(hit.Name, 1, 6) == "Pista_")
	if not isFloor then
		-- Solo marcamos el piso de la pista, no coberturas ni otras partes.
		return
	end

	local surfaceY = result.Position.Y
	local center = Vector3.new(position.X, surfaceY, position.Z)
	local rng = Random.new()
	local crater = Instance.new("Model")
	crater.Name = "CraterMina"
	crater.Parent = getCraterFolder()

	local floorColor = hit.Color
	local function blendColor(a, b, t)
		return Color3.new(
			a.R + (b.R - a.R) * t,
			a.G + (b.G - a.G) * t,
			a.B + (b.B - a.B) * t
		)
	end

	local scarColor = settings.ScarColor or Color3.fromRGB(28, 28, 30)
	local edgeColor = settings.RingColor or Color3.fromRGB(52, 46, 38)
	local innerColor = blendColor(scarColor, floorColor, 0.08)
	local midColor = blendColor(edgeColor, floorColor, 0.18)

	local function scarDisc(name, radius, thickness, cframe, color, transparency, material)
		local part = Instance.new("Part")
		part.Name = name
		part.Shape = Enum.PartType.Cylinder
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = material or Enum.Material.Slate
		part.Color = color
		part.Transparency = transparency or 0
		-- Cylinder: X es el grosor (eje), Y/Z son el diametro.
		part.Size = Vector3.new(thickness, radius * 2, radius * 2)
		part.CFrame = cframe
		part.Parent = crater
		return part
	end

	local function scarChunk(name, size, cframe, color, transparency, material)
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = material or Enum.Material.Slate
		part.Color = color
		part.Transparency = transparency or 0
		part.Size = size
		part.CFrame = cframe
		part.Parent = crater
		return part
	end

	-- Marca quemada organica: varias manchas superpuestas (sin cuadrado).
	local radius = settings.Radius or 9
	local scarDepth = settings.ScarDepth or 0.35
	local baseY = surfaceY + 0.03

	local patchCount = settings.ScarPatches or 8
	for i = 1, patchCount do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = rng:NextNumber(0, radius * 0.45) * (i / patchCount)
		local r = radius * rng:NextNumber(0.28, 0.72)
		local thickness = scarDepth * rng:NextNumber(0.45, 1)
		local x = center.X + math.cos(angle) * dist
		local z = center.Z + math.sin(angle) * dist
		local y = baseY + (i - 1) * 0.004
		local color = if i <= 2 then innerColor else blendColor(midColor, innerColor, rng:NextNumber(0.2, 0.8))
		local transparency = (settings.ScarTransparency or 0.15) + rng:NextNumber(-0.05, 0.08)

		scarDisc(
			"Mancha",
			r,
			math.max(0.06, thickness),
			CFrame.new(x, y, z) * CFrame.Angles(0, 0, math.rad(90)),
			color,
			math.clamp(transparency, 0, 0.45),
			Enum.Material.Slate
		)
	end

	-- Borde irregular chamuscado (parches pequenos alrededor).
	local edgeCount = settings.EdgePatches or 14
	for _ = 1, edgeCount do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = radius * rng:NextNumber(0.55, 1.05)
		local w = rng:NextNumber(1.2, 3.2)
		local d = rng:NextNumber(1.0, 2.8)
		local h = scarDepth * rng:NextNumber(0.25, 0.55)
		local pos = Vector3.new(center.X + math.cos(angle) * dist, baseY + h / 2, center.Z + math.sin(angle) * dist)
		local rot = CFrame.Angles(0, rng:NextNumber(-math.pi, math.pi), 0)
		scarChunk(
			"BordeQuemado",
			Vector3.new(w, h, d),
			CFrame.new(pos) * rot,
			blendColor(midColor, floorColor, rng:NextNumber(0.1, 0.35)),
			math.clamp((settings.ScarTransparency or 0.15) + rng:NextNumber(0.05, 0.2), 0, 0.55),
			Enum.Material.Slate
		)
	end

	-- Centro mas oscuro para dar sensacion de impacto.
	scarDisc(
		"Centro",
		radius * 0.28,
		scarDepth * 0.9,
		CFrame.new(center.X, baseY + 0.02, center.Z) * CFrame.Angles(0, 0, math.rad(90)),
		blendColor(scarColor, Color3.new(0, 0, 0), 0.2),
		0.08,
		Enum.Material.Asphalt
	)

	-- Grietas radiales irregulares.
	local crackCount = settings.CrackCount or 10
	for _ = 1, crackCount do
		local angle = rng:NextNumber(0, math.pi * 2)
		local length = rng:NextNumber(settings.CrackLengthMin or 4, settings.CrackLengthMax or 10)
		local width = (settings.CrackWidth or 0.35) * rng:NextNumber(0.7, 1.5)
		local dist = rng:NextNumber(0.6, radius * 0.35)
		local mid = center + Vector3.new(math.cos(angle) * (dist + length / 2), 0, math.sin(angle) * (dist + length / 2))
		local yawJitter = rng:NextNumber(-0.18, 0.18)
		scarChunk(
			"Grieta",
			Vector3.new(width, 0.07, length),
			CFrame.new(mid.X, surfaceY + 0.045, mid.Z) * CFrame.Angles(0, -angle + yawJitter, 0),
			settings.CrackColor or Color3.fromRGB(18, 18, 20),
			0.05,
			Enum.Material.Slate
		)
	end

	-- Trozos de piso fracturado/levantado (mas concentrados al centro).
	local fractureCount = settings.FractureCount or 9
	local minSize = settings.FractureSizeMin or Vector3.new(1.8, 0.35, 2.2)
	local maxSize = settings.FractureSizeMax or Vector3.new(3.8, 0.7, 4.8)
	for _ = 1, fractureCount do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = radius * math.pow(rng:NextNumber(0, 1), 0.7) * 0.8
		local size = Vector3.new(
			rng:NextNumber(minSize.X, maxSize.X),
			rng:NextNumber(minSize.Y, maxSize.Y),
			rng:NextNumber(minSize.Z, maxSize.Z)
		)
		local lift = rng:NextNumber(settings.FractureLiftMin or 0.05, settings.FractureLiftMax or 0.55)
		local tilt = math.rad(settings.FractureTilt or 18)
		local pos = center + Vector3.new(math.cos(angle) * dist, size.Y / 2 + lift, math.sin(angle) * dist)
		local cf = CFrame.new(pos)
			* CFrame.Angles(0, rng:NextNumber(-math.pi, math.pi), 0)
			* CFrame.Angles(rng:NextNumber(-tilt, tilt), 0, rng:NextNumber(-tilt, tilt))

		local chunk = Instance.new("Part")
		chunk.Name = "Fractura"
		chunk.Anchored = true
		chunk.CanCollide = false
		chunk.CanQuery = false
		chunk.CanTouch = false
		chunk.CastShadow = true
		chunk.Material = hit.Material
		chunk.Color = blendColor(floorColor, settings.FractureColor or Color3.fromRGB(72, 72, 76), 0.55)
		chunk.Size = size
		chunk.CFrame = cf
		chunk.Parent = crater

		-- Cara superior chamuscada para que se lea como piso roto y quemado.
		local top = Instance.new("Part")
		top.Name = "FracturaTop"
		top.Anchored = true
		top.CanCollide = false
		top.CanQuery = false
		top.CanTouch = false
		top.CastShadow = false
		top.Material = Enum.Material.Slate
		top.Color = blendColor(settings.FractureTopColor or Color3.fromRGB(44, 44, 48), scarColor, 0.35)
		top.Size = Vector3.new(size.X * 0.98, math.max(0.05, size.Y * 0.18), size.Z * 0.98)
		top.CFrame = cf * CFrame.new(0, size.Y / 2 - top.Size.Y / 2, 0)
		top.Parent = crater
	end

	-- Humo oscuro breve sobre el crater.
	local smokeCount = settings.SmokeCount or 6
	for _ = 1, smokeCount do
		local smoke = Instance.new("Part")
		smoke.Name = "HumoCrater"
		smoke.Shape = Enum.PartType.Ball
		smoke.Anchored = true
		smoke.CanCollide = false
		smoke.CanQuery = false
		smoke.CanTouch = false
		smoke.CastShadow = false
		smoke.Material = Enum.Material.SmoothPlastic
		smoke.Color = settings.SmokeColor or Color3.fromRGB(90, 90, 90)
		local s = (settings.SmokeSize or 2.2) * rng:NextNumber(0.6, 1.3)
		smoke.Size = Vector3.new(s, s, s)
		smoke.Transparency = 0.35
		local offset = Vector3.new(
			rng:NextNumber(-2, 2),
			rng:NextNumber(0.5, 2.5),
			rng:NextNumber(-2, 2)
		)
		smoke.CFrame = CFrame.new(center + offset)
		smoke.Parent = crater

		local t = (settings.SmokeLifetime or 1.8) * rng:NextNumber(0.7, 1.2)
		TweenService:Create(smoke, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = smoke.Size * 1.8,
			Transparency = 1,
			CFrame = CFrame.new(center + offset + Vector3.new(0, rng:NextNumber(1.5, 3.5), 0)),
		}):Play()
		Debris:AddItem(smoke, t + 0.1)
	end
end


local function spawnExplosion(position)
	local settings = mineConfig.Explosion

	local sphere = Instance.new("Part")
	sphere.Name = "ExplosionMina"
	sphere.Shape = Enum.PartType.Ball
	sphere.Size = Vector3.new(settings.Size, settings.Size, settings.Size)
	sphere.CFrame = CFrame.new(position)
	sphere.Anchored = true
	sphere.CanCollide = false
	sphere.CanQuery = false
	sphere.CanTouch = false
	sphere.CastShadow = false
	sphere.Material = Enum.Material.Neon
	sphere.Color = settings.Color
	sphere.Transparency = 0.1
	sphere.Parent = Workspace

	local light = Instance.new("PointLight")
	light.Color = settings.LightColor
	light.Range = settings.LightRange
	light.Brightness = settings.LightBrightness
	light.Shadows = false
	light.Parent = sphere

	local info = TweenInfo.new(
		settings.Lifetime,
		Enum.EasingStyle.Quad,
		Enum.EasingDirection.Out
	)
	TweenService:Create(sphere, info, {
		Size = Vector3.new(
			settings.Size * settings.Expand,
			settings.Size * settings.Expand,
			settings.Size * settings.Expand
		),
		Transparency = 1,
	}):Play()
	TweenService:Create(light, info, { Brightness = 0 }):Play()
	Debris:AddItem(sphere, settings.Lifetime + 0.1)

	-- Chispas que salen del punto de la explosion.
	local random = Random.new()
	for _ = 1, settings.SparkCount do
		local spark = Instance.new("Part")
		spark.Name = "ChispaMina"
		spark.Shape = Enum.PartType.Ball
		spark.Size = Vector3.new(settings.SparkSize, settings.SparkSize, settings.SparkSize)
		spark.CFrame = CFrame.new(position)
		spark.Anchored = true
		spark.CanCollide = false
		spark.CanQuery = false
		spark.CanTouch = false
		spark.CastShadow = false
		spark.Material = Enum.Material.Neon
		spark.Color = settings.SparkColor
		spark.Parent = Workspace

		local direction = Vector3.new(
			random:NextNumber(-1, 1),
			random:NextNumber(0.2, 1),
			random:NextNumber(-1, 1)
		)
		if direction.Magnitude < 0.1 then
			direction = Vector3.new(0, 1, 0)
		end
		direction = direction.Unit
		local target = position + direction * settings.SparkDistance

		local sparkInfo = TweenInfo.new(
			settings.SparkLifetime,
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.Out
		)
		TweenService:Create(spark, sparkInfo, {
			CFrame = CFrame.new(target),
			Size = Vector3.new(
				settings.SparkSize * 0.2,
				settings.SparkSize * 0.2,
				settings.SparkSize * 0.2
			),
			Transparency = 1,
		}):Play()
		Debris:AddItem(spark, settings.SparkLifetime + 0.1)
	end
end


-- Sonido de la explosion: una pieza invisible en el punto exacto hace
-- que todos los clientes lo oigan en 3D, con volumen y velocidad
-- configurables.
local function playExplosionSound(position)
	local settings = mineConfig.Sound
	if not settings or not settings.Enabled then
		return
	end

	local carrier = Instance.new("Part")
	carrier.Name = "SonidoExplosionMina"
	carrier.Size = Vector3.new(0.2, 0.2, 0.2)
	carrier.CFrame = CFrame.new(position)
	carrier.Anchored = true
	carrier.CanCollide = false
	carrier.CanQuery = false
	carrier.CanTouch = false
	carrier.CastShadow = false
	carrier.Transparency = 1
	carrier.Parent = Workspace

	local sound = Instance.new("Sound")
	sound.Name = "ExplosionMina"
	sound.SoundId = settings.SoundId
	sound.Volume = settings.Volume or 1

	local speed = settings.PlaybackSpeed or 1
	local variance = settings.PlaybackSpeedVariance or 0
	if variance > 0 then
		local soundRng = Random.new()
		speed += soundRng:NextNumber(-variance, variance)
	end
	sound.PlaybackSpeed = math.max(0.05, speed)
	sound.RollOffMinDistance = settings.RollOffMinDistance or 30
	sound.RollOffMaxDistance = settings.RollOffMaxDistance or 260
	sound.RollOffMode = settings.RollOffMode or Enum.RollOffMode.InverseTapered
	sound.Parent = carrier
	sound:Play()

	Debris:AddItem(carrier, settings.Lifetime or 6)
end


-- La explosion tambien destruye coberturas y lanza los escombros que
-- ya estuvieran en la pista. Todo el calculo es del servidor; el
-- cliente solo recibe los eventos de destruccion de siempre.
local function damageCovers(position)
	local settings = mineConfig.CoverBlast
	if not settings or not settings.Enabled then
		return
	end

	local radius = settings.Radius or mineConfig.BlastRadius
	CoverDestruction.ApplyBlast(
		position,
		radius,
		settings.Damage or mineConfig.BlastDamage,
		{ Falloff = settings.Falloff }
	)
	CoverDestruction.PushDebris(
		position,
		radius,
		settings.DebrisPush,
		settings.DebrisUp,
		settings.DebrisSpin
	)
end


local function damagePlayers(position, owner)
	local blast = mineConfig.BlastRadius
	local lethal = math.min(mineConfig.LethalRadius, blast)
	local span = math.max(0.01, blast - lethal)

	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = getRoot(player)
		if root and humanoid and humanoid.Health > 0
			and not SpawnProtection.isProtected(character) then
			local distance = (root.Position - position).Magnitude
			if distance <= blast then
				if distance <= lethal then
					humanoid.Health = 0
				else
					local falloff = 1 - (distance - lethal) / span
					humanoid:TakeDamage(math.max(1, mineConfig.BlastDamage * falloff))
				end
				if owner and humanoid.Health <= 0 then
					ScoreService.addElimination(owner, player, true)
				end
			end
		end
	end
end


local function detonate(mine)
	if not mine.active then
		return
	end

	mine.active = false
	mine.fusing = false
	mine.model:SetAttribute("Fusing", false)
	mine.light.Enabled = false
	mine.dome.Transparency = mineConfig.DomeDimTransparency

	local key = posKey(mine.position)
	explosionCountsByPos[key] = (explosionCountsByPos[key] or 0) + 1
	local explosionCount = explosionCountsByPos[key]

	local position = mine.position + Vector3.new(0, 1, 0)
	spawnExplosion(position)
	spawnCrater(position)

	local holeSettings = mineConfig.Hole
	if holeSettings
		and holeSettings.Enabled
		and explosionCount >= (holeSettings.ExplosionCount or 4)
		and not holesByPos[key]
	then
		if openFloorHole(mine.position) then
			holesByPos[key] = true
		end
	end

	playExplosionSound(position)
	mine.model.Parent = nil

	-- La mina entra en la cola FIFO en el instante en que explota,
	-- antes de que su onda destruya coberturas: asi reaparece antes que
	-- los objetos que rompio. Al reaparecer elige una posicion aleatoria
	-- libre; si no hay sitio, vuelve a su posicion original.
	if mineConfig.RespawnTime > 0 then
		RestoreQueue.schedule(
			"mine:" .. tostring(mine.index),
			function()
				if not started or not folder or not folder.Parent then
					return true
				end
				local newPos = findRandomMinePosition(mine) or mine.spawnPosition
				if newPos then
					moveMine(mine, newPos)
				end
				mine.active = true
				mine.fusing = false
				mine.fuseEnd = 0
				mine.blinkOn = true
				mine.light.Enabled = true
				mine.dome.Transparency = mineConfig.DomeBrightTransparency
				mine.model:SetAttribute("Fusing", false)
				mine.model.Parent = folder
				return true
			end,
			mineConfig.RespawnTime,
			true
		)
	end

	damageCovers(position)
	damagePlayers(position, mine.owner)
end


local function updateFuses(now)
	for _, mine in ipairs(mines) do
		if mine.fusing and now >= mine.fuseEnd then
			detonate(mine)
		end
	end
end


-- El rifle llama a esta funcion al acertar una pieza de la mina.
-- Devuelve true solo si la mina queda armada por el disparo; si ya
-- estaba en mecha o reapareciendo, el disparo no la reinicia.
hitSignal.OnInvoke = function(model, shooter)
	if typeof(model) ~= "Instance" then
		return false
	end
	if not mineConfig.Enabled or not mineConfig.Shootable then
		return false
	end
	for _, mine in ipairs(mines) do
		if mine.model == model then
			return armMine(mine, os.clock(), mineConfig.ShotFuseTime, shooter)
		end
	end
	return false
end


----------------------------------------------------------------------
-- Arranque
----------------------------------------------------------------------
local function start()
	if started or not mineConfig.Enabled then
		return
	end
	started = true

	placeMines()
	if #mines == 0 then
		warn("[MineService] No se pudo colocar ninguna mina: revisa Config.Mine.")
		return
	end

	task.spawn(function()
		local blinkStep = math.max(0.02, mineConfig.BlinkUpdateInterval)
		local checkStep = math.max(0.02, mineConfig.CheckInterval)
		local nextCheck = 0

		while started do
			local now = os.clock()
			updateBlink(now)

			if now >= nextCheck then
				updateTriggers(now)
				updateFuses(now)
				nextCheck = now + checkStep
			end

			task.wait(blinkStep)
		end
	end)

	print(string.format(
		"[MineService] %d minas explosivas colocadas en la pista (visibles, luz roja intermitente).",
		#mines
	))
end


-- Reparacion de la pista en cada relevo: cancela las reapariciones
-- pendientes, borra crateres y huecos y devuelve las minas a su sitio.
-- Devuelve cuantas reactivo. RoleService lo invoca por MineReset.
local function respawnAllMines()
	if not started or not folder or not folder.Parent then
		return 0
	end

	clearCraters()
	restoreFloorHoles()
	table.clear(explosionCountsByPos)
	table.clear(holesByPos)

	for _, mine in ipairs(mines) do
		RestoreQueue.cancel("mine:" .. tostring(mine.index))
		moveMine(mine, mine.spawnPosition)
	end

	local count = 0
	for _, mine in ipairs(mines) do
		-- Si hay un corredor o una cobertura en su sitio, la mina explotaria
		-- al instante: se busca otra posicion libre.
		if not isClear(mine.position.X, mine.position.Z, mine) then
			moveMine(mine, findRandomMinePosition(mine) or mine.spawnPosition)
		end

		mine.active = true
		mine.fusing = false
		mine.fuseEnd = 0
		mine.blinkOn = true
		mine.light.Enabled = true
		mine.dome.Transparency = mineConfig.DomeBrightTransparency
		mine.model:SetAttribute("Fusing", false)
		mine.model.Parent = folder
		count += 1
	end
	return count
end

resetSignal.OnInvoke = function()
	return respawnAllMines()
end


if not mineConfig.Enabled then
	print("[MineService] Desactivado por Config.Mine.Enabled.")
else
	start()
end


