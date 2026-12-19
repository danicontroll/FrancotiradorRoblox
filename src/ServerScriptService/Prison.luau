--[[
	Prison.luau
	ModuleScript (servidor) que debe vivir en ServerScriptService.

	Patio de prision alrededor de la pista: carteles gigantes con focos desde
	abajo, muros con alambre, torres de vigilancia, porticos de sector,
	farolas y detalles del suelo. Es solo decorado (Config.Prison y
	Config.Posters): nada choca, frena balas ni activa minas, y nada tapa la
	linea de tiro de la torre.

	PrisonClient pone la imagen de los carteles (tag "Cartel") y mueve los
	reflectores (tag "Reflector").
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Style = require(ReplicatedStorage:WaitForChild("Style"))

local Prison = {}

-- La pone Scenery: crea una pieza fija sin colision ni consulta.
local block


local function newModel(parent, name)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	return model
end


-- Haz de luz visible entre dos puntos (locales) de una pieza.
local function addBeam(part, from, to, startWidth, endWidth, color, transparency)
	local a = Instance.new("Attachment")
	a.Position = from
	a.Parent = part
	local b = Instance.new("Attachment")
	b.Position = to
	b.Parent = part
	local beam = Instance.new("Beam")
	beam.Name = "Haz"
	beam.Attachment0 = a
	beam.Attachment1 = b
	beam.Width0 = startWidth
	beam.Width1 = endWidth
	beam.FaceCamera = true
	beam.Segments = 1
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Color = ColorSequence.new(color)
	beam.Transparency = NumberSequence.new(transparency, 1)
	beam.Parent = part
end


----------------------------------------------------------------------
-- Carteles gigantes
----------------------------------------------------------------------
-- cframe: centro del cartel, con el frente (-Z) hacia quien lo mira.
local function buildPoster(folder, config, name, cframe, size, image, lamps, haze, supportBottom, twoSided)
	local posters = config.Posters
	local prison = config.Prison
	local model = newModel(folder, name)

	local panel = block(model, "Panel", Vector3.new(size.X, size.Y, 1), cframe,
		Enum.Material.SmoothPlastic, posters.PaperColor, { CastShadow = false })
	panel:SetAttribute("Imagen", image)
	panel:SetAttribute("DosCaras", twoSided)
	CollectionService:AddTag(panel, "Cartel")

	-- Marco de acero, mas ancho que el cartel y algo mas grueso.
	local rim = size.X * 0.035
	for _, side in ipairs({ -1, 1 }) do
		block(model, "Marco", Vector3.new(rim, size.Y + rim * 2, 2),
			cframe * CFrame.new(side * (size.X + rim) / 2, 0, 0), Enum.Material.Metal, prison.SteelColor)
		block(model, "Marco", Vector3.new(size.X, rim, 2),
			cframe * CFrame.new(0, side * (size.Y + rim) / 2, 0), Enum.Material.Metal, prison.SteelColor)
		-- Patas hasta el abismo, pegadas a los bordes para no tapar el dorso.
		local leg = cframe * Vector3.new(side * (size.X / 2 + rim), 0, 0)
		local legTop = cframe.Position.Y + size.Y / 2
		block(model, "Pata", Vector3.new(2.5, legTop - supportBottom, 2.5),
			CFrame.new(leg.X, (legTop + supportBottom) / 2, leg.Z), Enum.Material.Metal, prison.SteelColor)
	end

	-- Repisa con los focos, por delante y por debajo: alumbran hacia arriba.
	local reach = size.Y * 0.2
	local ledgeY = -size.Y / 2 - rim - 2
	block(model, "Repisa", Vector3.new(size.X * 0.94, 1.6, reach + 4),
		cframe * CFrame.new(0, ledgeY, -reach / 2), prison.ConcreteMaterial, prison.ConcreteColor)
	local lampSize = size.X * 0.06
	for index = 1, lamps do
		local x = (index - (lamps + 1) / 2) * size.X * 0.84 / lamps
		local base = cframe * Vector3.new(x, ledgeY + 1.6, -reach)
		local target = cframe * Vector3.new(x * 0.9, size.Y * 0.2, 0)
		local lamp = block(model, "Foco", Vector3.new(lampSize, lampSize * 0.7, lampSize * 0.6),
			CFrame.lookAt(base, target), Enum.Material.Metal, prison.SteelColor)
		block(model, "Cristal", Vector3.new(lampSize * 0.84, lampSize * 0.54, 0.2),
			lamp.CFrame * CFrame.new(0, 0, -lampSize * 0.32), Enum.Material.Neon, posters.LampColor,
			{ CastShadow = false })

		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Front
		light.Range = 60
		light.Angle = posters.LampAngle
		light.Brightness = posters.LampBrightness
		light.Color = posters.LampColor
		light.Shadows = false
		light.Parent = lamp

		local length = (target - base).Magnitude
		addBeam(lamp, Vector3.new(0, 0, -lampSize * 0.3), Vector3.new(0, 0, -length),
			lampSize * 0.7, size.X * 0.42, posters.LampColor, haze)
	end
end

local function buildPosters(folder, config, towerZ)
	local posters = config.Posters
	if not posters.Enabled then
		return
	end
	local bottom = config.Look.Scenery.AbyssY
	for index, entry in ipairs(posters.List) do
		local side, z, image = entry[1], entry[2], entry[3]
		local center = Vector3.new(side * posters.OffsetX, posters.BaseY + posters.Size.Y / 2, z)
		local target = Vector3.new(0, center.Y, z - posters.LookAhead)
		buildPoster(folder, config, "Cartel_" .. index, CFrame.lookAt(center, target),
			posters.Size, image, posters.Lamps, posters.BeamTransparency, bottom, true)
	end

	local main = posters.Main
	local center = Vector3.new(0, main.BaseY + main.Size.Y / 2, towerZ + main.Behind)
	buildPoster(folder, config, "Cartel_Principal",
		CFrame.lookAt(center, center - Vector3.zAxis), main.Size, main.Image, posters.MainLamps,
		main.BeamTransparency, bottom, false)
end


----------------------------------------------------------------------
-- Muros, torres y porticos
----------------------------------------------------------------------
local function buildWalls(folder, config, edge, length)
	local prison = config.Prison
	local x = edge + prison.WallOffset
	local top, bottom = prison.WallTop, config.Look.Scenery.AbyssY
	local span = length - prison.WallStartZ
	local centerZ = prison.WallStartZ + span / 2
	for _, side in ipairs({ -1, 1 }) do
		block(folder, "Muro", Vector3.new(3, top - bottom, span),
			CFrame.new(side * x, (top + bottom) / 2, centerZ), prison.ConcreteMaterial, prison.ConcreteColor)
		block(folder, "MuroRemate", Vector3.new(4.2, 1, span),
			CFrame.new(side * x, top, centerZ), prison.ConcreteMaterial, prison.ConcreteDark)
		-- Alambre inclinado hacia dentro, como en una prision.
		local tilt = CFrame.Angles(0, 0, math.rad(side * 28))
		for z = prison.WallStartZ, length, prison.WirePostSpacing do
			block(folder, "PosteAlambre", Vector3.new(0.35, 4.5, 0.35),
				CFrame.new(side * x, top, z) * tilt * CFrame.new(0, 2.2, 0),
				Enum.Material.Metal, prison.SteelColor, { CastShadow = false })
		end
		for _, height in ipairs({ 1.5, 2.9, 4.3 }) do
			block(folder, "Alambre", Vector3.new(0.14, 0.14, span),
				CFrame.new(side * x, top, centerZ) * tilt * CFrame.new(0, height, 0),
				Enum.Material.Metal, prison.SteelColor, { CastShadow = false })
		end
	end
end


local function buildWatchtower(folder, config, x, z, side)
	local prison = config.Prison
	local bottom = config.Look.Scenery.AbyssY
	local top = prison.TowerHeight
	local model = newModel(folder, "TorreVigia")
	block(model, "Fuste", Vector3.new(9, top - bottom, 9), CFrame.new(x, (top + bottom) / 2, z),
		prison.ConcreteMaterial, prison.ConcreteColor)
	block(model, "Suelo", Vector3.new(16, 1.4, 16), CFrame.new(x, top, z),
		prison.ConcreteMaterial, prison.ConcreteDark)
	block(model, "Garita", Vector3.new(10, 8, 10), CFrame.new(x, top + 4.5, z),
		prison.ConcreteMaterial, prison.ConcreteColor)
	block(model, "Cristalera", Vector3.new(10.4, 2.6, 10.4), CFrame.new(x, top + 5.6, z),
		Enum.Material.Neon, prison.LampColor, { Transparency = 0.25, CastShadow = false })
	block(model, "Tejado", Vector3.new(14, 1.4, 14), CFrame.new(x, top + 9.2, z),
		Enum.Material.Metal, prison.SteelColor)
	for _, offset in ipairs({ -7.6, 7.6 }) do
		block(model, "Baranda", Vector3.new(0.4, 3, 16), CFrame.new(x + offset, top + 2, z),
			Enum.Material.DiamondPlate, prison.SteelColor, { CastShadow = false })
	end
	-- Estandarte hacia la pista.
	block(model, "Estandarte", Vector3.new(0.3, 22, 6), CFrame.new(x - side * 4.8, top - 13, z),
		Enum.Material.Fabric, prison.ClothColor, { CastShadow = false })
	block(model, "Franja", Vector3.new(0.34, 22, 1), CFrame.new(x - side * 4.8, top - 13, z),
		Enum.Material.Fabric, prison.StarColor, { CastShadow = false })

	-- Mira hacia fuera de la pista y hacia arriba.
	local center = CFrame.new(x, top + 11.4, z)
		* CFrame.Angles(0, if side > 0 then -math.pi / 2 else math.pi / 2, 0)
		* CFrame.Angles(math.rad(prison.SearchPitch), 0, 0)
	local head = block(model, "Reflector", Vector3.new(3.4, 3.4, 3), center, Enum.Material.Metal, prison.SteelColor)
	addBeam(head, Vector3.new(0, 0, -1.5), Vector3.new(0, 0, -prison.SearchLength), 3, 30,
		prison.SearchColor, 0.55)
	head:SetAttribute("Centro", center)
	CollectionService:AddTag(head, "Reflector")
end


-- Portico al empezar cada tramo, con su letra por los dos lados.
local function buildGate(folder, config, edge, z, letter)
	local prison = config.Prison
	local bottom = config.Look.Scenery.AbyssY
	local top = prison.GateHeight
	local model = newModel(folder, "Portico_" .. letter)
	local bars = { { -2, -2 }, { 0, -2 }, { 2, -2 }, { -2, 2 }, { 0, 2 }, { 2, 2 }, { -2, 0 }, { 2, 0 } }
	for _, side in ipairs({ -1, 1 }) do
		block(model, "Columna", Vector3.new(5, top + 4 - bottom, 5),
			CFrame.new(side * (edge + 5), (top + 4 + bottom) / 2, z), prison.ConcreteMaterial, prison.ConcreteColor)
		block(model, "Estandarte", Vector3.new(4, 20, 0.3),
			CFrame.new(side * (edge + 5), top - 11, z - 2.7), Enum.Material.Fabric, prison.ClothColor,
			{ CastShadow = false })
		-- Jaula colgante a cada lado.
		local cage = Vector3.new(side * (edge - 8), top - 9, z)
		block(model, "Cadena", Vector3.new(0.3, 6, 0.3), CFrame.new(cage + Vector3.new(0, 6, 0)),
			Enum.Material.Metal, prison.SteelColor)
		for _, y in ipairs({ -3, 3 }) do
			block(model, "Jaula", Vector3.new(4.4, 0.4, 4.4), CFrame.new(cage + Vector3.new(0, y, 0)),
				Enum.Material.CorrodedMetal, prison.SteelColor)
		end
		for _, offset in ipairs(bars) do
			block(model, "Barrote", Vector3.new(0.25, 6, 0.25),
				CFrame.new(cage + Vector3.new(offset[1], 0, offset[2])),
				Enum.Material.CorrodedMetal, prison.SteelColor, { CastShadow = false })
		end
	end
	local beam = block(model, "Dintel", Vector3.new(edge * 2 + 15, 7, 4), CFrame.new(0, top + 2, z),
		prison.ConcreteMaterial, prison.ConcreteDark)
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 12
		gui.LightInfluence = 0
		gui.Parent = beam
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = "SECTOR " .. letter
		label.TextColor3 = Style.GREEN
		label.FontFace = Style.TITLE
		label.TextSize = 62
		label.Parent = gui
	end
end


----------------------------------------------------------------------
-- Detalles de la pista
----------------------------------------------------------------------
local function buildTrackDetails(folder, config, edge, length, rng)
	local prison = config.Prison
	local flat = { CastShadow = false }

	-- Farolas enjauladas, alternando con las antorchas.
	local side = -1
	for z = 34, length, prison.LampSpacing do
		local x = side * (edge + 0.6)
		block(folder, "Farola", Vector3.new(0.6, 11, 0.6), CFrame.new(x, 5.5, z),
			Enum.Material.Metal, prison.SteelColor)
		block(folder, "Brazo", Vector3.new(3, 0.5, 0.5), CFrame.new(x - side * 1.3, 11, z),
			Enum.Material.Metal, prison.SteelColor)
		local bulb = block(folder, "Bombilla", Vector3.new(1, 1.2, 1), CFrame.new(x - side * 2.6, 10.3, z),
			Enum.Material.Neon, prison.LampColor, flat)
		local light = Instance.new("PointLight")
		light.Color = prison.LampColor
		light.Range = prison.LampRange
		light.Brightness = prison.LampBrightness
		light.Shadows = false
		light.Parent = bulb
		side = -side
	end

	-- Reja sobre la barandilla: deja claro que por ahi no se pasa.
	local rail = config.Map.RailHeight
	for _, fenceSide in ipairs({ -1, 1 }) do
		local x = fenceSide * edge
		for z = prison.FenceSpacing / 2, length, prison.FenceSpacing do
			block(folder, "PosteReja", Vector3.new(0.4, prison.FenceHeight, 0.4),
				CFrame.new(x, rail + prison.FenceHeight / 2, z), Enum.Material.Metal, prison.SteelColor, flat)
		end
		for level = 1, 4 do
			block(folder, "Reja", Vector3.new(0.16, 0.16, length),
				CFrame.new(x, rail + prison.FenceHeight * level / 4 - 0.1, length / 2),
				Enum.Material.Metal, prison.SteelColor, flat)
		end
	end

	-- Escombros pequenos junto a la barandilla: no parecen cobertura.
	for z = 24, length - 6, prison.RubbleSpacing do
		for _, edgeSide in ipairs({ -1, 1 }) do
			local size = rng:NextNumber(0.4, 1.3)
			block(folder, "Cascote", Vector3.new(size * 1.4, size, size * 1.1),
				CFrame.new(edgeSide * (edge - rng:NextNumber(1.2, 3)), size * 0.3, z + rng:NextNumber(-4, 4))
					* CFrame.Angles(rng:NextNumber(-0.5, 0.5), rng:NextNumber(0, 6), rng:NextNumber(-0.5, 0.5)),
				Enum.Material.Slate, prison.ConcreteColor:Lerp(prison.StarColor, rng:NextNumber(0, 0.2)), flat)
		end
	end

	-- Franjas de aviso al entrar en cada tramo, y canaletas con rejilla.
	for _, section in ipairs(config.Map.Sections) do
		if section.ZStart > 0 then
			for x = -edge + 4, edge - 4, 8 do
				block(folder, "FranjaAviso", Vector3.new(4.6, 0.06, 1.6),
					CFrame.new(x, 0.04, section.ZStart + 4) * CFrame.Angles(0, math.rad(32), 0),
					Enum.Material.SmoothPlastic, prison.HazardColor, flat)
			end
		end
	end
	for _, channel in ipairs({ -1, 1 }) do
		block(folder, "Canaleta", Vector3.new(1.4, 0.06, length - 24),
			CFrame.new(channel * (edge - 4), 0.04, length / 2 + 10),
			Enum.Material.DiamondPlate, prison.SteelColor, flat)
	end
	-- Parches de hormigon para romper el suelo liso.
	for z = 30, length - 10, 14 do
		block(folder, "Parche", Vector3.new(rng:NextNumber(5, 13), 0.05, rng:NextNumber(4, 10)),
			CFrame.new(rng:NextNumber(-edge + 9, edge - 9), 0.03, z) * CFrame.Angles(0, rng:NextNumber(0, 3), 0),
			prison.ConcreteMaterial, prison.ConcreteColor:Lerp(prison.StarColor, rng:NextNumber(0.1, 0.35)),
			{ CastShadow = false, Transparency = 0.45 })
	end
end


function Prison.build(folder, config, makeBlock)
	local prison = config.Prison
	block = makeBlock
	local map = config.Map
	local length = map.TrackLength
	local edge = map.TrackWidth / 2
	local towerZ = length + map.Sniper.RampLength + map.Sniper.PlatformSize / 2
	local rng = Random.new(map.Seed + 1)

	buildPosters(folder, config, towerZ)
	if not prison.Enabled then
		return
	end
	buildWalls(folder, config, edge, length)
	for _, entry in ipairs(prison.Towers) do
		buildWatchtower(folder, config, entry[1] * (edge + prison.TowerOffset), entry[2], entry[1])
	end
	for index, section in ipairs(map.Sections) do
		if section.ZStart > 0 then
			buildGate(folder, config, edge, section.ZStart, string.char(64 + index))
		end
	end
	buildTrackDetails(folder, config, edge, length, rng)
end


return Prison
