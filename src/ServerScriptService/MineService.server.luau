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
	  - La explosion: dano, proteccion de las coberturas, empuje,
	    reaccion en cadena, huecos en el piso y reaparicion.

	El cliente no puede activar ni desactivar minas. Por cada explosion
	recibe un evento y ExplosionClient dibuja los efectos, los crateres y
	el parpadeo. Todos los numeros viven en Config.Mine.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local mineConfig = Config.Mine
local CoverDestruction = require(script.Parent:WaitForChild("CoverDestructionService"))
local MapBuilder = require(script.Parent:WaitForChild("MapBuilder"))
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

-- Donde exploto cada mina y donde hay huecos desde la ultima reparacion.
-- Se lleva por zona, no por mina: dos minas vecinas suman.
local recentBlasts = {}
local holes = {} -- { position = Vector3, edges = { piezas del borde } }

-- Avisos a los clientes: una explosion, y la pista reparada.
local remotes = ReplicatedStorage:FindFirstChild("SniperRemotes")
if not remotes then
	remotes = Instance.new("Folder")
	remotes.Name = "SniperRemotes"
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

local ExplodedEvent = getRemote(mineConfig.ExplodedRemote)
local RepairedEvent = getRemote(mineConfig.RepairedRemote)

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


-- Carpeta de los bordes de los huecos. Se declara aqui (antes de isClear) porque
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
	-- acertarles para detonarla. Los bordes de los huecos la desactivan.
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
	makePart({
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

	-- Detalle. No cuenta para los disparos: el blanco sigue siendo el mismo.
	local function detail(name, shape, size, offset, material, color)
		makePart({
			Name = name,
			Shape = shape,
			Size = size,
			CFrame = CFrame.new(position) * offset,
			Material = material,
			Color = color,
			CanQuery = false,
			CastShadow = false,
		}, model)
	end
	local disc, block = Enum.PartType.Cylinder, Enum.PartType.Block
	local flat = CFrame.Angles(0, 0, math.rad(90))
	detail("Escalon", disc, Vector3.new(0.28, 2.6, 2.6), CFrame.new(0, 0.59, 0) * flat,
		Enum.Material.CorrodedMetal, mineConfig.ShellColor)
	detail("Placa", disc, Vector3.new(0.14, 1.95, 1.95), CFrame.new(0, 0.8, 0) * flat,
		Enum.Material.DiamondPlate, mineConfig.BaseColor)
	detail("Tapa", disc, Vector3.new(0.18, 0.85, 0.85), CFrame.new(0, 2.2, 0) * flat,
		mineConfig.BaseMaterial, mineConfig.BaseColor)
	-- Cada mina queda girada distinto.
	for side = 0, 2 do
		local turn = CFrame.Angles(0, math.rad(side * 120 + index * 37), 0)
		local claw = turn * CFrame.new(0, 0.42, -1.75) * CFrame.Angles(math.rad(-16), 0, 0)
		detail("Garra", block, Vector3.new(0.75, 0.3, 1.35), claw, Enum.Material.Metal, mineConfig.ClawColor)
		detail("Franja", block, Vector3.new(0.77, 0.32, 0.3), claw, Enum.Material.Metal, mineConfig.BaseColor)
		-- Barrote de la jaula: del borde de la placa a la tapa.
		detail("Barrote", block, Vector3.new(0.14, 1.64, 0.14),
			turn * CFrame.new(0, 1.5, -0.73) * CFrame.Angles(math.rad(31), 0, 0),
			mineConfig.BaseMaterial, mineConfig.BaseColor)
		detail("Piloto", Enum.PartType.Ball, Vector3.one * 0.34,
			turn * CFrame.Angles(0, math.rad(60), 0) * CFrame.new(0, 0.5, -1.5),
			Enum.Material.Neon, mineConfig.DomeColor)
	end

	model.PrimaryPart = base
	model.Parent = folder

	return {
		model = model,
		position = position,
		index = index,
		active = true,
		fusing = false,
		fuseEnd = 0,
		chain = nil,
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


-- Hay un hueco tan cerca de position que algo de ese radio lo pisaria.
local function isNearHole(position, margin)
	local settings = mineConfig.Hole
	for _, hole in ipairs(holes) do
		if math.abs(hole.position.X - position.X) < settings.SizeX / 2 + margin
			and math.abs(hole.position.Z - position.Z) < settings.SizeZ / 2 + margin then
			return true
		end
	end
	return false
end


-- Jugadores, coberturas o escombros encima del sitio de una mina.
local function isOccupied(x, z)
	local clearance = mineConfig.Clearance or 5
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { folder, getCraterFolder() }
	params.RespectCanCollide = false

	local size = Vector3.new(clearance * 2, 8, clearance * 2)
	for _, part in ipairs(Workspace:GetPartBoundsInBox(CFrame.new(x, 4, z), size, params)) do
		if not isIgnoredPart(part) then
			return true
		end
	end
	return false
end


local function isClear(x, z)
	if not folder then
		return true
	end

	-- Evita colocar una mina encima de otra.
	local clearance = mineConfig.Clearance or 5
	local minDist2 = (clearance * 2) * (clearance * 2)
	for _, other in ipairs(mines) do
		local dx = other.position.X - x
		local dz = other.position.Z - z
		if (dx * dx + dz * dz) < minDist2 then
			return false
		end
	end

	if isOccupied(x, z) then
		return false
	end

	-- Debe haber piso debajo.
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


-- Parte una pieza de piso en hasta 4 trozos y deja vacio el rectangulo.
local function cutFloor(floor, minX, maxX, minZ, maxZ)
	local floorMinX = floor.Position.X - floor.Size.X / 2
	local floorMaxX = floor.Position.X + floor.Size.X / 2
	local floorMinZ = floor.Position.Z - floor.Size.Z / 2
	local floorMaxZ = floor.Position.Z + floor.Size.Z / 2

	local holeMinX = math.clamp(minX, floorMinX, floorMaxX)
	local holeMaxX = math.clamp(maxX, floorMinX, floorMaxX)
	local holeMinZ = math.clamp(minZ, floorMinZ, floorMaxZ)
	local holeMaxZ = math.clamp(maxZ, floorMinZ, floorMaxZ)
	if holeMaxX - holeMinX < 0.05 or holeMaxZ - holeMinZ < 0.05 then
		return
	end

	local parent = floor.Parent

	local function makeFloorPiece(x0, x1, z0, z1)
		if x1 - x0 < 0.05 or z1 - z0 < 0.05 then
			return
		end
		local piece = floor:Clone()
		piece.Size = Vector3.new(x1 - x0, floor.Size.Y, z1 - z0)
		piece.CFrame = CFrame.new((x0 + x1) / 2, floor.Position.Y, (z0 + z1) / 2)
		piece:SetAttribute("MineHolePiece", true)
		piece.Parent = parent
		table.insert(addedFloorParts, piece)
	end

	makeFloorPiece(floorMinX, holeMinX, floorMinZ, floorMaxZ)
	makeFloorPiece(holeMaxX, floorMaxX, floorMinZ, floorMaxZ)
	makeFloorPiece(holeMinX, holeMaxX, floorMinZ, holeMinZ)
	makeFloorPiece(holeMinX, holeMaxX, holeMaxZ, floorMaxZ)

	if floor:GetAttribute("MineHolePiece") == true then
		floor:Destroy()
	else
		-- Pieza original: se guarda para reponerla al reparar la pista.
		table.insert(removedFloorParts, { part = floor, parent = parent })
		floor.Parent = nil
	end
end


-- Quita el suelo del rectangulo del hueco. Devuelve una pieza cortada, o
-- nil si ahi no habia suelo.
local function cutHole(position)
	local settings = mineConfig.Hole

	local halfX = settings.SizeX / 2
	local halfZ = settings.SizeZ / 2
	local minX, maxX = position.X - halfX, position.X + halfX
	local minZ, maxZ = position.Z - halfZ, position.Z + halfZ

	-- Puede tocar varias piezas: dos tramos, o restos de otro hueco.
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = CollectionService:GetTagged("TrackFloor")
	local floors = Workspace:GetPartBoundsInBox(
		CFrame.new(position.X, 0, position.Z),
		Vector3.new(settings.SizeX, 1, settings.SizeZ),
		params
	)
	for _, floor in ipairs(floors) do
		cutFloor(floor, minX, maxX, minZ, maxZ)
	end
	return floors[1]
end


-- Tapa los huecos que pisaria algo de ese radio. Las piezas de suelo se
-- comparten entre huecos: se repone todo y se vuelven a cortar los demas.
local function repairFloor(position, radius)
	if not isNearHole(position, radius) then
		return
	end
	local settings = mineConfig.Hole
	local closed = {}
	for index = #holes, 1, -1 do
		local hole = holes[index]
		if math.abs(hole.position.X - position.X) < settings.SizeX / 2 + radius
			and math.abs(hole.position.Z - position.Z) < settings.SizeZ / 2 + radius then
			for _, part in ipairs(hole.edges) do
				part:Destroy()
			end
			table.insert(closed, hole.position)
			table.remove(holes, index)
		end
	end

	restoreFloorHoles()
	for _, hole in ipairs(holes) do
		cutHole(hole.position)
	end
	-- El suelo vuelve nuevo: harian falta otra vez todas las explosiones.
	for index = #recentBlasts, 1, -1 do
		for _, center in ipairs(closed) do
			if (recentBlasts[index] - center).Magnitude <= settings.ZoneRadius then
				table.remove(recentBlasts, index)
				break
			end
		end
	end
	for _, center in ipairs(closed) do
		RepairedEvent:FireAllClients(center)
	end
end

MapBuilder.repairFloor = repairFloor


local function openFloorHole(position)
	local settings = mineConfig.Hole
	local floor = cutHole(position)
	if not floor then
		return false
	end

	local material = floor.Material
	local surfaceY = floor.Position.Y + floor.Size.Y / 2
	local minX, maxX = position.X - settings.SizeX / 2, position.X + settings.SizeX / 2
	local minZ, maxZ = position.Z - settings.SizeZ / 2, position.Z + settings.SizeZ / 2
	local hole = { position = position, edges = {} }
	table.insert(holes, hole)

	-- Borde roto alrededor del hueco para que se vea fracturado.
	local rng = Random.new()
	local minSize = settings.EdgeChunkSizeMin
	local maxSize = settings.EdgeChunkSizeMax

	for i = 1, settings.EdgeChunkCount do
		local side = ((i - 1) % 4) + 1
		local px = rng:NextNumber(minX, maxX)
		local pz = rng:NextNumber(minZ, maxZ)
		if side == 1 then
			pz = minZ
		elseif side == 2 then
			pz = maxZ
		elseif side == 3 then
			px = minX
		else
			px = maxX
		end

		local size = Vector3.new(
			rng:NextNumber(minSize.X, maxSize.X),
			rng:NextNumber(minSize.Y, maxSize.Y),
			rng:NextNumber(minSize.Z, maxSize.Z)
		)
		local tilt = math.rad(18)
		local cf = CFrame.new(px, surfaceY + size.Y / 2 + rng:NextNumber(-0.1, 0.35), pz)
			* CFrame.Angles(0, rng:NextNumber(-math.pi, math.pi), 0)
			* CFrame.Angles(rng:NextNumber(-tilt, tilt), 0, rng:NextNumber(-tilt, tilt))

		local edge = makePart({
			Name = "BordeHueco",
			CanQuery = false,
			Material = material,
			Color = settings.EdgeColor,
			Size = size,
			CFrame = cf,
		}, getCraterFolder())

		local topHeight = math.max(0.05, size.Y * 0.2)
		table.insert(hole.edges, edge)
		table.insert(hole.edges, makePart({
			Name = "BordeHuecoTop",
			CanQuery = false,
			CastShadow = false,
			Material = Enum.Material.Slate,
			Color = settings.EdgeTopColor,
			Size = Vector3.new(size.X * 0.96, topHeight, size.Z * 0.96),
			CFrame = cf * CFrame.new(0, size.Y / 2 - topHeight / 2, 0),
		}, getCraterFolder()))
	end

	return true
end


-- Cuenta las explosiones de la zona y abre el hueco cuando toca. Siempre
-- queda paso: los huecos guardan una separacion minima entre si.
local function registerBlast(position)
	local settings = mineConfig.Hole
	if not settings.Enabled then
		return
	end
	table.insert(recentBlasts, position)

	if #holes >= settings.MaxHoles then
		return
	end
	for _, hole in ipairs(holes) do
		if (hole.position - position).Magnitude < settings.MinSpacing then
			return
		end
	end

	local count = 0
	for _, blast in ipairs(recentBlasts) do
		if (blast - position).Magnitude <= settings.ZoneRadius then
			count += 1
		end
	end
	if count >= settings.ExplosionCount then
		openFloorHole(position)
	end
end


-- owner es el francotirador que la detono de un disparo; nil si la activo
-- la proximidad de alguien (nadie cobra esa muerte). chain lleva la cuenta
-- de minas de la misma cadena, compartida entre todas ellas.
local function armMine(mine, now, fuseTime, owner, chain)
	if not mine.active or mine.fusing then
		return false
	end
	mine.fusing = true
	mine.owner = owner
	mine.chain = chain or { count = 1 }
	mine.fuseEnd = now + math.max(0, fuseTime or mineConfig.FuseTime)
	mine.model:SetAttribute("Fusing", true)
	return true
end


-- La explosion hace estallar a las minas vecinas un instante despues. Las
-- muertes de toda la cadena son del autor del primer disparo.
local function chainMines(mine, now)
	local settings = mineConfig.Chain
	local chain = mine.chain
	if not settings.Enabled then
		return
	end
	for _, other in ipairs(mines) do
		if other ~= mine and other.active
			and (other.position - mine.position).Magnitude <= settings.Radius then
			if other.fusing then
				other.fuseEnd = math.min(other.fuseEnd, now + settings.Delay)
				other.owner = other.owner or mine.owner
			elseif chain.count < settings.MaxMines then
				chain.count += 1
				armMine(other, now, settings.Delay, mine.owner, chain)
			end
		end
	end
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


-- Deja la mina lista en el mapa (al reaparecer o al reparar la pista).
local function activateMine(mine)
	mine.active = true
	mine.fusing = false
	mine.owner = nil
	mine.model:SetAttribute("Fusing", false)
	mine.model.Parent = folder
end


-- Vuelve a poner una mina en su sitio pasado ese tiempo. Si el sitio esta
-- ocupado espera: reaparecer debajo de alguien lo mataria sin aviso.
local function scheduleMine(mine, delay)
	MapBuilder.getRestoreQueue():schedule("mine:" .. mine.index, delay, function()
		if not started or not folder or not folder.Parent or mine.active then
			return true
		end
		if isOccupied(mine.position.X, mine.position.Z) then
			return false
		end
		repairFloor(mine.position, mineConfig.BaseSize / 2)
		activateMine(mine)
		return true
	end)
end

-- Cubierto = una cobertura tapa tanto el torso como la cabeza.
local function isCovered(position, character, params)
	for _, partName in ipairs({ "HumanoidRootPart", "Head" }) do
		local part = character:FindFirstChild(partName)
		if part and not Workspace:Raycast(position, part.Position - position, params) then
			return false
		end
	end
	return true
end


-- Dana a los jugadores cercanos. Devuelve el empuje de cada superviviente:
-- lo aplica su propio cliente, que es quien simula su personaje.
local function damagePlayers(position, owner)
	local blast = mineConfig.BlastRadius
	local lethal = math.min(mineConfig.LethalRadius, blast)
	local span = math.max(0.01, blast - lethal)
	local pushes = {}

	local coverParams = RaycastParams.new()
	coverParams.FilterType = Enum.RaycastFilterType.Include
	coverParams.FilterDescendantsInstances = CollectionService:GetTagged("Cover")

	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = getRoot(player)
		if root and humanoid and not SpawnProtection.isProtected(character) then
			local offset = root.Position - position
			local distance = offset.Magnitude
			if distance <= blast then
				local scale = 1
				if isCovered(position, character, coverParams) then
					scale = mineConfig.CoverDamageScale
				end

				if distance <= lethal and scale >= 1 then
					humanoid.Health = 0
				else
					local falloff = math.clamp(1 - (distance - lethal) / span, 0, 1)
					humanoid:TakeDamage(math.max(1, mineConfig.BlastDamage * falloff * scale))
				end

				if humanoid.Health > 0 then
					local flat = Vector3.new(offset.X, 0, offset.Z)
					if flat.Magnitude < 0.1 then
						flat = Vector3.new(0, 0, -1)
					end
					local strength = (1 - distance / blast) * scale
					local push = mineConfig.Push
					if push.Enabled and strength > 0.05 then
						pushes[player] = flat.Unit * push.Force * strength
							+ Vector3.new(0, push.Up * strength, 0)
					end
				elseif owner then
					ScoreService.addElimination(owner, player, true)
				else
					ScoreService.noteDeathCause(player, "mina pisada")
				end
			end
		end
	end
	return pushes
end


local function detonate(mine, now)
	if not mine.active then
		return
	end

	mine.active = false
	mine.fusing = false
	mine.model:SetAttribute("Fusing", false)
	mine.model.Parent = nil

	-- La mina entra en la cola FIFO en el instante en que explota,
	-- antes de que su onda destruya coberturas: asi reaparece antes que
	-- los objetos que rompio.
	if Config.Restore.Enabled then
		scheduleMine(mine, Config.Restore.Delay)
	end

	local position = mine.position + Vector3.new(0, 1, 0)
	registerBlast(mine.position)

	-- Primero los jugadores: la cobertura protege aunque esta misma
	-- explosion la rompa despues.
	local pushes = damagePlayers(position, mine.owner)
	damageCovers(position)
	chainMines(mine, now)

	-- Sobre un hueco no se dibuja crater: taparia la abertura.
	local showCrater = not isNearHole(mine.position, mineConfig.Crater.Radius)
	for _, player in ipairs(Players:GetPlayers()) do
		ExplodedEvent:FireClient(player, position, showCrater, pushes[player])
	end
end


local function updateFuses(now)
	for _, mine in ipairs(mines) do
		if mine.fusing and now >= mine.fuseEnd then
			detonate(mine, now)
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
		local fuseStep = math.max(0.02, mineConfig.FuseUpdateInterval)
		local checkStep = math.max(0.02, mineConfig.CheckInterval)
		local nextCheck = 0

		while started do
			local now = os.clock()
			updateFuses(now)

			if now >= nextCheck then
				updateTriggers(now)
				nextCheck = now + checkStep
			end

			task.wait(fuseStep)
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
	table.clear(recentBlasts)
	table.clear(holes)
	RepairedEvent:FireAllClients()

	local queue = MapBuilder.getRestoreQueue()
	local count = 0
	for _, mine in ipairs(mines) do
		queue:cancel("mine:" .. mine.index)
		if not mine.active then
			-- Sin jugadores ni coberturas encima vuelve ya; si no, espera.
			if isOccupied(mine.position.X, mine.position.Z) then
				scheduleMine(mine, 0)
			else
				activateMine(mine)
				count += 1
			end
		end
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
