--[[
	MapBuilder.luau
	ModuleScript que debe vivir en ServerScriptService con el nombre "MapBuilder".

	Construye la pista recta y el puesto del francotirador a partir de Config.

	Uso:
	  1) En modo edicion (Command Bar):
	       require(game.ServerScriptService.MapBuilder).build()
	     Asi los objetos quedan en Workspace y se pueden editar y guardar.
	  2) Para rehacer el mapa desde cero (BORRA tus cambios manuales):
	       require(game.ServerScriptService.MapBuilder).build(true)
	  3) En Play, el Script "BuildMapOnStart" lo construye solo si no existe.

	Todo el mapa queda dentro de una carpeta llamada "FrancotiradorMapa".
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")

local Style = require(game:GetService("ReplicatedStorage"):WaitForChild("Style"))
local RestoreQueue = require(script.Parent:WaitForChild("RestoreQueue"))
local Scenery = require(script.Parent:WaitForChild("Scenery"))

local MAP_NAME = "FrancotiradorMapa"

local MapBuilder = {}


----------------------------------------------------------------------
-- Utilidades
----------------------------------------------------------------------
local function getConfig()
	local module = ReplicatedStorage:FindFirstChild("Config")
	if not module or not module:IsA("ModuleScript") then
		error("[MapBuilder] Falta ReplicatedStorage.Config. Copia el ModuleScript Config antes de construir.")
	end

	local ok, config = pcall(require, module)
	if not ok then
		error("[MapBuilder] ReplicatedStorage.Config tiene un error: " .. tostring(config))
	end
	return config
end


local function makePart(props, parent)
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in pairs(props) do
		part[key] = value
	end
	part.Parent = parent
	return part
end


local function box(parent, name, size, cframe, material, color, opts)
	local props = {
		Name = name,
		Size = size,
		CFrame = cframe,
		Material = material,
		Color = color,
	}
	if opts then
		for key, value in pairs(opts) do
			props[key] = value
		end
	end
	return makePart(props, parent)
end


local function newFolder(parent, name)
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end


----------------------------------------------------------------------
-- Pista, barandillas y marcas
----------------------------------------------------------------------
local function buildTrack(root, config)
	local map = config.Map
	local folder = newFolder(root, "Pista")

	local thickness = map.FloorThickness
	for _, section in ipairs(map.Sections) do
		local length = section.ZEnd - section.ZStart
		local floor = box(
			folder,
			"Pista_" .. section.Name,
			Vector3.new(map.TrackWidth, thickness, length),
			CFrame.new(0, -thickness / 2, section.ZStart + length / 2),
			map.FloorMaterial,
			section.Color
		)
		floor:SetAttribute("Tramo", section.Name)
		CollectionService:AddTag(floor, "TrackFloor")
	end

	-- Barandillas laterales (evitan caerse de la pista)
	local rails = newFolder(root, "Barandillas")
	for _, side in ipairs({ -1, 1 }) do
		local rail = box(
			rails,
			"Barandilla_" .. (side < 0 and "Izquierda" or "Derecha"),
			Vector3.new(1, map.RailHeight, map.TrackLength),
			CFrame.new(side * (map.TrackWidth / 2), map.RailHeight / 2, map.TrackLength / 2),
			map.RailMaterial,
			map.RailColor
		)
		CollectionService:AddTag(rail, "TrackRail")
	end

	-- Cierre de los dos extremos: detras de la salida y a los lados de la
	-- rampa de la torre.
	local rampHalf = map.Sniper.RampWidth / 2
	local frontWidth = map.TrackWidth / 2 - rampHalf
	for _, piece in ipairs({
		{ 0, map.TrackWidth, 0.5 },
		{ rampHalf + frontWidth / 2, frontWidth, map.TrackLength - 0.5 },
		{ -rampHalf - frontWidth / 2, frontWidth, map.TrackLength - 0.5 },
	}) do
		local rail = box(
			rails,
			"Barandilla_Extremo",
			Vector3.new(piece[2], map.RailHeight, 1),
			CFrame.new(piece[1], map.RailHeight / 2, piece[3]),
			map.RailMaterial,
			map.RailColor
		)
		CollectionService:AddTag(rail, "TrackRail")
	end

	-- Marcas cada 100 studs, utiles para medir distancias al balancear
	local markers = newFolder(root, "Marcas")
	for distance = 100, map.TrackLength - 10, 100 do
		local marker = box(
			markers,
			"Marca_" .. distance,
			Vector3.new(map.TrackWidth, 0.1, 0.8),
			CFrame.new(0, 0.05, distance),
			Enum.Material.Neon,
			map.MarkerColor,
			{ CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }
		)
		marker:SetAttribute("Distancia", distance)
	end
end


----------------------------------------------------------------------
-- Coberturas (P-06)
----------------------------------------------------------------------
-- Generador pseudoaleatorio determinista (Lehmer / MINSTD).
-- Se usa en lugar de Random.new para que el mapa sea identico en cada
-- ejecucion y se pueda reproducir fuera de Roblox (herramienta del place).
-- Todos los productos caben exactos en un double (< 2^53).
local FUNCTION_MASK = 2147483647

local function makeRng(seed)
	local state = math.floor(math.abs(seed)) % FUNCTION_MASK
	if state == 0 then
		state = 1
	end
	return function(minValue, maxValue)
		state = (state * 48271) % FUNCTION_MASK
		return minValue + (state % (maxValue - minValue + 1))
	end
end


local function newCoverModel(parent, name, kind, config)
	local settings = config.Destruction.Cells[kind]
	if not settings then
		return nil, nil
	end
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("CoverType", kind)
	model:SetAttribute("DestructibleCover", true)
	CollectionService:AddTag(model, "Cover")
	model.Parent = parent
	return model, settings
end


local function buildCellGrid(model, settings, kind, baseCFrame, baseSize)
	-- Tono de cada celda: distinto en cada cobertura, igual en cada partida.
	local place = baseCFrame.Position
	local shade = Random.new(math.floor(place.X * 97 + place.Z * 13))
	local divisions = settings.Divisions
	local divX = math.max(1, math.floor(divisions.X))
	local divY = math.max(1, math.floor(divisions.Y))
	local divZ = math.max(1, math.floor(divisions.Z))
	local cellSize = Vector3.new(
		baseSize.X / divX,
		baseSize.Y / divY,
		baseSize.Z / divZ
	)

	local index = 0
	local totalHealth = 0
	for ix = 1, divX do
		for iy = 1, divY do
			for iz = 1, divZ do
				index += 1
				local offset = Vector3.new(
					(ix - (divX + 1) / 2) * cellSize.X,
					(iy - (divY + 1) / 2) * cellSize.Y,
					(iz - (divZ + 1) / 2) * cellSize.Z
				)

				local size = cellSize
				if settings.Bulge and ix > 1 and ix < divX then
					size = Vector3.new(cellSize.X, cellSize.Y * settings.Bulge, cellSize.Z * settings.Bulge)
				end
				local spread = (settings.ColorSpread or 0) * shade:NextNumber(-1, 1)
				local color = settings.Color:Lerp(
					if spread > 0 then Color3.new(1, 1, 1) else Color3.new(0, 0, 0), math.abs(spread)
				)

				local cell = Instance.new("Part")
				cell.Name = "Celda"
				cell.Shape = if settings.Round then Enum.PartType.Cylinder else Enum.PartType.Block
				cell.Size = size
				cell.CFrame = baseCFrame * CFrame.new(offset)
				cell.Anchored = true
				cell.CanCollide = true
				cell.CanQuery = true
				cell.CanTouch = false
				cell.CastShadow = true
				cell.Material = settings.Material
				cell.Color = color
				cell.TopSurface = Enum.SurfaceType.Smooth
				cell.BottomSurface = Enum.SurfaceType.Smooth
				cell:SetAttribute("CoverCell", true)
				cell:SetAttribute("CoverType", kind)
				cell:SetAttribute("CellIndex", index)
				cell:SetAttribute("CellHealth", settings.CellHealth)
				cell:SetAttribute("CellBaseColor", color)
				cell:SetAttribute("CellBaseSize", size)
				cell:SetAttribute("CellStage", 1)
				cell:SetAttribute("CellRatio", 1)
				cell.Parent = model

				totalHealth += settings.CellHealth
			end
		end
	end

	model:SetAttribute("Integrity", totalHealth)
	model:SetAttribute("IntegrityMax", totalHealth)
end


-- Devuelve la lista de modelos creados (una cobertura puede ser un grupo)
local function createCover(parent, kind, x, z, rotationY, config)
	if kind == "Crate" then
		local model, settings = newCoverModel(parent, "Caja", kind, config)
		if not model then
			return {}
		end
		buildCellGrid(
			model,
			settings,
			kind,
			CFrame.new(x, 3, z) * CFrame.Angles(0, rotationY, 0),
			Vector3.new(6, 6, 6)
		)
		return { model }
	elseif kind == "LowWall" then
		local model, settings = newCoverModel(parent, "MuroBajo", kind, config)
		if not model then
			return {}
		end
		buildCellGrid(
			model,
			settings,
			kind,
			CFrame.new(x, 3, z),
			Vector3.new(10, 6, 1.5)
		)
		return { model }
	elseif kind == "Barrel" then
		-- Grupo de dos barriles, cada uno con sus secciones apiladas.
		local models = {}
		for _, offsetX in ipairs({ -2.1, 2.1 }) do
			local model, settings = newCoverModel(parent, "Barril", kind, config)
			if model then
				buildCellGrid(
					model,
					settings,
					kind,
					CFrame.new(x + offsetX, 2.75, z) * CFrame.Angles(0, 0, math.rad(90)),
					Vector3.new(5.5, 3.6, 3.6)
				)
				table.insert(models, model)
			end
		end
		return models
	elseif kind == "Sandbags" or kind == "Container" or kind == "Column" then
		local shapes = {
			Sandbags = { "Sacos", CFrame.new(x, 2.6, z), Vector3.new(9, 5.2, 3) },
			Container = { "Contenedor", CFrame.new(x, 3.75, z) * CFrame.Angles(0, rotationY, 0), Vector3.new(14, 7.5, 7) },
			Column = { "Columna", CFrame.new(x, 4.5, z) * CFrame.Angles(0, 0, math.rad(90)), Vector3.new(9, 4.6, 4.6) },
		}
		local name, cframe, size = table.unpack(shapes[kind])
		local model, settings = newCoverModel(parent, name, kind, config)
		if not model then
			return {}
		end
		buildCellGrid(model, settings, kind, cframe, size)
		return { model }
	end
	return {}
end


local function buildCovers(root, config)
	local map = config.Map
	local folder = newFolder(root, "Coberturas")
	local rng = makeRng(map.Seed)

	for _, section in ipairs(map.Sections) do
		local z = section.ZStart + map.FirstRowOffset
		local zLimit = section.ZEnd - 8

		while z < zLimit do
			local available = {}
			for _, laneX in ipairs(map.CoverLanes) do
				table.insert(available, laneX)
			end

			local count = math.min(rng(section.MinCovers, section.MaxCovers), #available)

			for _ = 1, count do
				if #available == 0 then
					break
				end
				local index = rng(1, #available)
				local laneX = table.remove(available, index)

				local kind = section.CoverTypes[rng(1, #section.CoverTypes)]
				-- El contenedor ocupa tambien los carriles de al lado: sin
				-- los dos libres se pone una caja.
				if kind == "Container" then
					local near = {}
					for _, other in ipairs(available) do
						if math.abs(other - laneX) < 12 then
							table.insert(near, other)
						end
					end
					if #near < 2 then
						kind = "Crate"
					else
						for _, other in ipairs(near) do
							table.remove(available, table.find(available, other))
						end
					end
				end
				-- El muro bajo es el mas ancho: sin desvio lateral para no solaparse
				local jitterX = laneX
				if kind ~= "LowWall" and kind ~= "Sandbags" then
					jitterX = laneX + rng(-1, 1)
				end
				local jitterZ = z + rng(-2, 2)

				local rotationY = 0
				if kind == "Crate" then
					rotationY = math.rad(rng(-20, 20))
				elseif kind == "Container" then
					rotationY = math.rad(rng(-6, 6))
				end

				local cover = createCover(folder, kind, jitterX, jitterZ, rotationY, config)
				if #cover > 0 then
					cover[1]:SetAttribute("Row", z)
				end
			end

			z += section.RowSpacing + rng(-3, 3)
		end
	end
end


----------------------------------------------------------------------
-- Puesto del francotirador
----------------------------------------------------------------------
local function buildSniperPost(root, config)
	local map = config.Map
	local sniper = map.Sniper

	local folder = newFolder(root, "PuestoFrancotirador")

	local frontZ = map.TrackLength -- el puesto empieza donde acaba la pista
	local topY = sniper.PlatformHeight
	local platformCenterZ = frontZ + sniper.RampLength + sniper.PlatformSize / 2

	-- Rampa: sube desde el suelo (y=0) hasta la plataforma (y=topY)
	local run = sniper.RampLength
	local rise = topY
	local angle = math.atan(rise / run)
	local slabLength = math.sqrt(run * run + rise * rise)
	local slabThickness = 2

	local topMid = Vector3.new(0, rise / 2, frontZ + run / 2)
	local normal = Vector3.new(0, math.cos(angle), -math.sin(angle))
	local slabCenter = topMid - normal * (slabThickness / 2)

	local ramp = box(
		folder,
		"Rampa",
		Vector3.new(sniper.RampWidth, slabThickness, slabLength),
		CFrame.new(slabCenter) * CFrame.Angles(-angle, 0, 0),
		Enum.Material.Slate,
		map.RampColor
	)
	CollectionService:AddTag(ramp, "SniperRamp")

	-- Barandillas de la rampa (se apoyan en la superficie inclinada)
	for _, side in ipairs({ -1, 1 }) do
		local railCenter = topMid + Vector3.new(side * (sniper.RampWidth / 2), 0, 0) + normal * 1.5
		box(
			folder,
			"Barandilla_Rampa_" .. (side < 0 and "Izquierda" or "Derecha"),
			Vector3.new(0.6, 3, slabLength),
			CFrame.new(railCenter) * CFrame.Angles(-angle, 0, 0),
			Enum.Material.Cobblestone,
			map.RailColor
		)
	end

	-- Plataforma
	local platform = box(
		folder,
		"Plataforma",
		Vector3.new(sniper.PlatformSize, sniper.PlatformThickness, sniper.PlatformSize),
		CFrame.new(0, topY - sniper.PlatformThickness / 2, platformCenterZ),
		Enum.Material.Slate,
		map.PlatformColor
	)
	CollectionService:AddTag(platform, "SniperPlatform")

	-- Cuatro soportes
	local columnHeight = topY - sniper.PlatformThickness + 2
	local columnY = (topY - sniper.PlatformThickness - 2) / 2
	for _, sideX in ipairs({ -1, 1 }) do
		for _, sideZ in ipairs({ -1, 1 }) do
			box(
				folder,
				"Soporte",
				Vector3.new(3, columnHeight, 3),
				CFrame.new(sideX * 9, columnY, platformCenterZ + sideZ * 9),
				Enum.Material.Metal,
				map.PlatformColor
			)
		end
	end

	-- Peto trasero (protege la espalda del francotirador, deja libre el frente)
	local parapetHeight = 4
	box(
		folder,
		"Peto_Trasero",
		Vector3.new(sniper.PlatformSize, parapetHeight, 1),
		CFrame.new(0, topY + parapetHeight / 2, platformCenterZ + sniper.PlatformSize / 2 - 0.5),
		Enum.Material.Cobblestone,
		map.PlatformColor
	)

	-- Zona de captura: volumen alto sobre toda la plataforma para que
	-- tocar/pisar la zona sea facil y fiable (no una lamina fina).
	local zoneHeight = 10
	local zone = Instance.new("Part")
	zone.Name = "ZonaCaptura"
	zone.Size = Vector3.new(sniper.PlatformSize, zoneHeight, sniper.PlatformSize)
	zone.CFrame = CFrame.new(0, topY + zoneHeight / 2, platformCenterZ)
	zone.Anchored = true
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = true
	zone.Material = Enum.Material.Neon
	zone.Color = Color3.fromRGB(255, 210, 80)
	zone.Transparency = 0.8
	zone.Parent = folder
	zone:SetAttribute("Ancho", sniper.PlatformSize)
	CollectionService:AddTag(zone, "CaptureZone")

	-- Cuatro balizas marcan las esquinas de la zona
	for _, sideX in ipairs({ -1, 1 }) do
		for _, sideZ in ipairs({ -1, 1 }) do
			box(
				folder,
				"Baliza",
				Vector3.new(0.6, 3, 0.6),
				CFrame.new(
					sideX * (sniper.PlatformSize / 2 - 0.4),
					topY + 1.5,
					platformCenterZ + sideZ * (sniper.PlatformSize / 2 - 0.4)
				),
				Enum.Material.Neon,
				Color3.fromRGB(255, 210, 80)
			)
		end
	end

	-- Haz de luz: referencia visible desde la salida
	local beacon = Instance.new("Part")
	beacon.Name = "HazGuia"
	beacon.Shape = Enum.PartType.Cylinder
	beacon.Size = Vector3.new(sniper.BeaconHeight, 4, 4)
	beacon.CFrame = CFrame.new(0, topY + sniper.BeaconHeight / 2, platformCenterZ) * CFrame.Angles(0, 0, math.rad(90))
	beacon.Anchored = true
	beacon.CanCollide = false
	beacon.CanQuery = false
	beacon.CanTouch = false
	beacon.CastShadow = false
	beacon.Material = Enum.Material.Neon
	beacon.Color = Color3.fromRGB(255, 214, 110)
	beacon.Transparency = 0.9
	beacon.Parent = folder

	-- Cartel sobre el puesto
	local board = Instance.new("BillboardGui")
	board.Name = "CartelPuesto"
	board.Size = UDim2.fromScale(20, 4.5)
	board.StudsOffset = Vector3.new(0, 8, 0)
	board.AlwaysOnTop = true
	board.Adornee = platform
	board.Parent = platform

	local label = Instance.new("TextLabel")
	label.Name = "Texto"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = "PUESTO DEL FRANCOTIRADOR"
	label.TextColor3 = Style.GREEN
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.TextStrokeTransparency = 0.4
	label.TextScaled = true
	label.FontFace = Style.TITLE
	label.Parent = board

	return platformCenterZ, topY
end


----------------------------------------------------------------------
-- Limites del mapa
----------------------------------------------------------------------
-- Antes se podia saltar a la barandilla y recorrer la pista por encima,
-- sin pasar por las coberturas. Estos muros invisibles cierran pista,
-- rampa y torre a ras de la cara interior de las barandillas. Su grupo de
-- colision (PlayerCollisions) solo choca con los personajes, asi que los
-- rayos de las balas, el laser y las explosiones no los ven.
local function buildLimits(root, config)
	local map = config.Map
	local sniper = map.Sniper
	local folder = newFolder(root, "Limites")
	local thickness = 4
	local bottom = -2
	local height = map.LimitHeight - bottom

	-- Muro entre dos esquinas de su cara interior; crece hacia (outX, outZ).
	local function wall(x1, z1, x2, z2, outX, outZ)
		local size = Vector3.new(math.abs(x2 - x1), height, math.abs(z2 - z1))
			+ Vector3.new(math.abs(outX), 0, math.abs(outZ)) * thickness
		local part = box(
			folder,
			"Limite",
			size,
			CFrame.new((x1 + x2) / 2 + outX * thickness / 2, bottom + height / 2, (z1 + z2) / 2 + outZ * thickness / 2),
			Enum.Material.SmoothPlastic,
			map.RailColor
		)
		part.Transparency = 1
		part.CastShadow = false
		part.CanTouch = false
		part.CollisionGroup = map.LimitGroup
	end

	local track = map.TrackWidth / 2 - 0.5
	local ramp = sniper.RampWidth / 2 - 0.3
	local platform = sniper.PlatformSize / 2
	local trackEnd = map.TrackLength
	local rampEnd = trackEnd + sniper.RampLength
	local back = rampEnd + sniper.PlatformSize
	wall(-track, 1, track, 1, 0, -1)
	wall(-platform, back, platform, back, 0, 1)
	for _, side in ipairs({ -1, 1 }) do
		wall(side * track, -3, side * track, trackEnd, side, 0)
		wall(side * ramp, trackEnd - 1, side * (track + thickness), trackEnd - 1, 0, 1)
		wall(side * ramp, trackEnd, side * ramp, rampEnd, side, 0)
		wall(side * platform, rampEnd, side * platform, back, side, 0)
		wall(side * ramp, rampEnd, side * (platform + thickness), rampEnd, 0, -1)
	end

	-- Rejas laterales, solo donde no pisan una cobertura.
	local gates = map.SideGates
	local covers = OverlapParams.new()
	covers.FilterType = Enum.RaycastFilterType.Include
	covers.FilterDescendantsInstances = { root.Coberturas }
	local ghost = { CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }
	for _, side in ipairs({ -1, 1 }) do
		local x = side * (track - gates.Length / 2)
		local z = gates.StartZ
		while z < trackEnd - 10 do
			local space = Vector3.new(gates.Length + 3, 8, 8)
			if #workspace:GetPartBoundsInBox(CFrame.new(x, 4.5, z), space, covers) > 0 then
				z += gates.Step
				continue
			end
			wall(side * track, z - 0.25, side * (track - gates.Length), z - 0.25, 0, 0.5 / thickness)
			for _, y in ipairs({ 0.6, gates.Height - 0.4 }) do
				box(folder, "Reja", Vector3.new(gates.Length, 0.5, 0.5), CFrame.new(x, y, z),
					Enum.Material.CorrodedMetal, gates.Color, ghost)
			end
			for index = 0, 5 do
				local barX = side * (track - gates.Length * index / 5)
				box(folder, "Barrote", Vector3.new(0.4, gates.Height, 0.4), CFrame.new(barX, gates.Height / 2, z),
					Enum.Material.CorrodedMetal, gates.Color, ghost)
			end
			z += gates.Gap
		end
	end
end


----------------------------------------------------------------------
-- Salida
----------------------------------------------------------------------
local function buildSpawn(root, config)
	local folder = newFolder(root, "Salida")

	local spawnLocation = Instance.new("SpawnLocation")
	spawnLocation.Name = "Salida"
	spawnLocation.Size = config.Map.Spawn.Size
	-- Girado 180 grados: el personaje debe mirar hacia la pista (+Z), no al vacio
	spawnLocation.CFrame = CFrame.new(0, 0.5, config.Map.Spawn.Z) * CFrame.Angles(0, math.pi, 0)
	spawnLocation.Anchored = true
	spawnLocation.Neutral = true
	spawnLocation.Duration = 0 -- sin ForceField: la proteccion la controla el codigo del juego
	spawnLocation.AllowTeamChangeOnTouch = false
	spawnLocation.Material = Enum.Material.Neon
	spawnLocation.Color = config.Map.Spawn.Color
	spawnLocation.Transparency = config.Map.Spawn.Transparency
	spawnLocation.Parent = folder
	CollectionService:AddTag(spawnLocation, "RunnerSpawn")
end


----------------------------------------------------------------------
-- Tableros de puntos
----------------------------------------------------------------------
-- Dos paneles fuera de la pista, girados hacia el punto de aparicion. Aqui
-- solo se construye el panel: el texto lo dibuja ScoreboardClient.
local function buildBoards(root, config)
	local boards = config.Map.Boards
	local folder = newFolder(root, "Tableros")
	local size = boards.Size
	local centerY = boards.BaseHeight + size.Y / 2
	local ghost = { CanCollide = false, CanQuery = false, CanTouch = false }

	-- El corredor mira hacia +Z, asi que su izquierda es +X.
	for kind, side in pairs({ Partida = 1, Historico = -1 }) do
		local position = Vector3.new(side * boards.OffsetX, centerY, boards.Z)
		local cframe = CFrame.lookAt(position, Vector3.new(0, centerY, boards.FaceZ))

		local panel = box(
			folder,
			"Tablero_" .. kind,
			size,
			cframe,
			Enum.Material.SmoothPlastic,
			Color3.fromRGB(14, 17, 23),
			ghost
		)
		panel:SetAttribute("Tablero", kind)
		CollectionService:AddTag(panel, "ScoreBoard")

		-- Marco: sobresale por los lados y queda detras de la cara escrita.
		box(
			folder,
			"Marco",
			size + Vector3.new(1.6, 1.6, 0),
			cframe * CFrame.new(0, 0, 0.3),
			Enum.Material.Metal,
			config.Map.RailColor,
			ghost
		)

		local postTop = boards.BaseHeight + 1
		local postBottom = -config.Map.FloorThickness
		for _, offset in ipairs({ -size.X * 0.35, size.X * 0.35 }) do
			local top = cframe * Vector3.new(offset, 0, 0.6)
			box(
				folder,
				"PosteTablero",
				Vector3.new(1.5, postTop - postBottom, 1.5),
				CFrame.new(top.X, (postTop + postBottom) / 2, top.Z),
				Enum.Material.Metal,
				config.Map.RailColor,
				ghost
			)
		end
	end
end


----------------------------------------------------------------------
-- Limpieza del escenario por defecto
----------------------------------------------------------------------
local function clearDefaultMap(config)
	if not config.Map.RemoveDefaultBaseplate then
		return
	end
	for _, name in ipairs({ "Baseplate", "SpawnLocation" }) do
		local old = Workspace:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
end


----------------------------------------------------------------------
-- Restauracion de coberturas
----------------------------------------------------------------------
-- Al iniciar el servidor se guarda un clon limpio de cada cobertura.
-- Los clones no tienen Parent (no se replican) y conservan atributos,
-- tamano, color y CFrame. Al quedar destruida, una cobertura se apunta en
-- la cola compartida con las minas y vuelve pasado Config.Restore.Delay a
-- su sitio original, en el orden en que cayo. La que solo esta danada no
-- se repara sola: conserva su dano hasta romperse o hasta el relevo.
local coverSnapshots = {}
local coverCounter = 0
local restoreQueue = nil

-- La rellena MineService: repara el suelo bajo algo que va a volver.
MapBuilder.repairFloor = nil


function MapBuilder.getRestoreQueue()
	if not restoreQueue then
		restoreQueue = RestoreQueue.new(getConfig().Restore)
	end
	return restoreQueue
end


local function allocCoverId()
	while true do
		coverCounter += 1
		local id = string.format("Cover_%03d", coverCounter)
		if not coverSnapshots[id] then
			return id
		end
	end
end


function MapBuilder.captureCovers()
	local root = Workspace:FindFirstChild(MAP_NAME)
	local covers = root and root:FindFirstChild("Coberturas")
	if not covers then
		return
	end

	for _, item in ipairs(covers:GetChildren()) do
		if item:IsA("Model") and item:GetAttribute("CoverType") then
			local id = item:GetAttribute("CoverId")
			if typeof(id) ~= "string" then
				id = allocCoverId()
				item:SetAttribute("CoverId", id)
			end
			if not coverSnapshots[id] then
				local snapshot = item:Clone()
				snapshot:SetAttribute("CoverId", id)
				snapshot:SetAttribute("Collapsing", nil)
				snapshot:SetAttribute("GrabbedBy", nil)
				coverSnapshots[id] = snapshot
			end
		end
	end
end


-- Indica si algun personaje ocupa el sitio de una cobertura. Restaurarla
-- ahi lo dejaria atrapado dentro o lo lanzaria por el aire.
local function isOccupied(snapshot)
	local margin = Vector3.new(1.5, 1.5, 1.5)
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root then
			for _, cell in ipairs(snapshot:GetChildren()) do
				if cell:IsA("BasePart") then
					local offset = cell.CFrame:PointToObjectSpace(root.Position)
					local limit = cell.Size * 0.5 + margin
					if math.abs(offset.X) <= limit.X
						and math.abs(offset.Y) <= limit.Y
						and math.abs(offset.Z) <= limit.Z
					then
						return true
					end
				end
			end
		end
	end
	return false
end


-- Otra cobertura arrastrada hasta el sitio de esta.
local function isBlockedByCover(snapshot, covers)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { covers }
	for _, cell in ipairs(snapshot:GetChildren()) do
		if cell:IsA("BasePart")
			and #Workspace:GetPartBoundsInBox(cell.CFrame, cell.Size * 0.9, params) > 0 then
			return true
		end
	end
	return false
end


local function placeCover(snapshot, covers)
	if MapBuilder.repairFloor then
		local cframe, size = snapshot:GetBoundingBox()
		MapBuilder.repairFloor(cframe.Position, math.max(size.X, size.Z) / 2)
	end
	local clone = snapshot:Clone()
	CollectionService:AddTag(clone, "Cover")
	clone.Parent = covers
end


-- Devuelve true cuando ya no queda nada que hacer (restaurada o
-- inexistente) y false si su sitio esta ocupado: la cola lo reintenta
-- sin que pierda el turno.
function MapBuilder.restoreCover(id)
	local snapshot = coverSnapshots[id]
	local root = Workspace:FindFirstChild(MAP_NAME)
	local covers = root and root:FindFirstChild("Coberturas")
	if not snapshot or not covers then
		return true
	end

	for _, item in ipairs(covers:GetChildren()) do
		if item:GetAttribute("CoverId") == id then
			return true -- ya esta en pie: no se duplica
		end
	end
	if isOccupied(snapshot) or isBlockedByCover(snapshot, covers) then
		return false
	end

	placeCover(snapshot, covers)
	return true
end


-- Reparacion de la pista en cada relevo: devuelve las coberturas a su
-- copia limpia y cancela su restauracion pendiente. Las que tienen un
-- jugador encima se saltan y conservan su turno en la cola. A diferencia
-- de la restauracion normal, ignora el agarre: es un reinicio forzado.
function MapBuilder.resetCovers()
	local root = Workspace:FindFirstChild(MAP_NAME)
	local covers = root and root:FindFirstChild("Coberturas")
	if not covers then
		return 0
	end

	local restored = 0
	for id, snapshot in pairs(coverSnapshots) do
		if isOccupied(snapshot) then
			continue
		end
		MapBuilder.getRestoreQueue():cancel("cover:" .. id)

		for _, item in ipairs(covers:GetChildren()) do
			if item:GetAttribute("CoverId") == id then
				item:Destroy()
			end
		end

		placeCover(snapshot, covers)
		restored += 1
	end
	return restored
end


-- La llama CoverDestructionService cuando la cobertura queda destruida del
-- todo: en ese momento empieza a contar su tiempo.
function MapBuilder.scheduleCoverRestore(root)
	if not root or not root:IsA("Model") then
		return
	end

	local config = getConfig()
	local restore = config.Restore
	if not restore or restore.Enabled == false then
		return
	end

	local id = root:GetAttribute("CoverId")
	if typeof(id) ~= "string" then
		return
	end
	if not coverSnapshots[id] then
		return
	end

	MapBuilder.getRestoreQueue():schedule("cover:" .. id, restore.Delay, function()
		return MapBuilder.restoreCover(id)
	end)
end


local function resetCoverRestore()
	for id in pairs(coverSnapshots) do
		MapBuilder.getRestoreQueue():cancel("cover:" .. id)
	end
	coverSnapshots = {}
	coverCounter = 0
end


----------------------------------------------------------------------
-- Tags sobre un mapa ya existente
----------------------------------------------------------------------
-- Los .rbxlx no guardan los tags de CollectionService de forma legible, asi
-- que si el mapa viene hecho desde el archivo (sin pasar por build) hay que
-- volver a etiquetarlo. Es idempotente.
function MapBuilder.tagExisting()
	local root = Workspace:FindFirstChild(MAP_NAME)
	if not root then
		return
	end

	local config = getConfig()
	local cellsConfig = config.Destruction.Cells

	local function tagFolder(folderName, tagName)
		local folder = root:FindFirstChild(folderName)
		if not folder then
			return
		end
		for _, item in ipairs(folder:GetChildren()) do
			if item:IsA("BasePart") or item:IsA("Model") then
				CollectionService:AddTag(item, tagName)
			end
		end
	end

	tagFolder("Pista", "TrackFloor")
	tagFolder("Barandillas", "TrackRail")
	tagFolder("Coberturas", "Cover")
	tagFolder("Salida", "RunnerSpawn")

	-- El tipo de cobertura se guarda como atributo. En los places nuevos
	-- la cobertura es un Model con celdas; en los antiguos era una Part
	-- unica. Aqui se reparan los atributos que el .rbxlx no conserva.
	local covers = root:FindFirstChild("Coberturas")
	if covers then
		local coverTypes = {
			Caja = "Crate",
			MuroBajo = "LowWall",
			Barril = "Barrel",
			Sacos = "Sandbags",
			Contenedor = "Container",
			Columna = "Column",
		}

		for _, item in ipairs(covers:GetChildren()) do
			local kind = item:GetAttribute("CoverType") or coverTypes[item.Name]
			local settings = kind and cellsConfig[kind]
			if settings then
				item:SetAttribute("CoverType", kind)
				CollectionService:AddTag(item, "Cover")

				if item:IsA("Model") then
					item:SetAttribute("DestructibleCover", true)
					local index = 0
					local total = 0
					for _, cell in ipairs(item:GetChildren()) do
						if cell:IsA("BasePart") then
							index += 1
							if not cell:GetAttribute("CoverCell") then
								cell:SetAttribute("CoverCell", true)
								cell:SetAttribute("CoverType", kind)
								cell:SetAttribute("CellIndex", index)
								cell:SetAttribute("CellHealth", settings.CellHealth)
								cell:SetAttribute("CellBaseColor", cell.Color)
								cell.Anchored = true
								cell.CanCollide = true
								cell.CanQuery = true
								cell.CanTouch = false
							end
							if not cell:GetAttribute("CellBaseSize") then
								cell:SetAttribute("CellBaseSize", cell.Size)
							end
							if not cell:GetAttribute("CellStage") then
								cell:SetAttribute("CellStage", 1)
								cell:SetAttribute("CellRatio", 1)
							end
							total += cell:GetAttribute("CellHealth") or settings.CellHealth
						end
					end
					if index > 0 then
						item:SetAttribute("Integrity", total)
						item:SetAttribute("IntegrityMax", total)
					end
				end
			end
		end
	end

	local boardFolder = root:FindFirstChild("Tableros")
	if boardFolder then
		for _, item in ipairs(boardFolder:GetChildren()) do
			if item:GetAttribute("Tablero") then
				CollectionService:AddTag(item, "ScoreBoard")
			end
		end
	end

	local post = root:FindFirstChild("PuestoFrancotirador")
	if post then
		for _, item in ipairs(post:GetChildren()) do
			if item:IsA("BasePart") then
				if item.Name == "Rampa" then
					CollectionService:AddTag(item, "SniperRamp")
				elseif item.Name == "Plataforma" then
					CollectionService:AddTag(item, "SniperPlatform")
				elseif item.Name == "ZonaCaptura" then
					CollectionService:AddTag(item, "CaptureZone")
				end
			end
		end
	end

	MapBuilder.captureCovers()
end


----------------------------------------------------------------------
-- API publica
----------------------------------------------------------------------
function MapBuilder.build(force)
	local config = getConfig()
	if force then
		resetCoverRestore()
	end

	local previous = Workspace:FindFirstChild(MAP_NAME)
	if previous then
		if not force then
			print("[MapBuilder] El mapa ya existe. Usa build(true) para reconstruirlo desde cero.")
			return previous
		end
		previous:Destroy()
	end

	clearDefaultMap(config)

	local root = Instance.new("Folder")
	root.Name = MAP_NAME
	root.Parent = Workspace

	buildTrack(root, config)
	buildCovers(root, config)
	local platformZ, platformY = buildSniperPost(root, config)
	buildLimits(root, config)
	buildSpawn(root, config)
	buildBoards(root, config)
	Scenery.build(root, config)

	local total = #root:GetDescendants()
	print(string.format(
		"[MapBuilder] Mapa construido: pista de %.0f studs, puesto a %.0f studs de altura (z=%.0f), %d objetos.",
		config.Map.TrackLength,
		platformY,
		platformZ,
		total
	))

	MapBuilder.captureCovers()
	return root
end


return MapBuilder
