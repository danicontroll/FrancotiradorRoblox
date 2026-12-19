--[[
	Scenery.luau
	ModuleScript (servidor) que debe vivir en ServerScriptService.

	Ambiente dark fantasy: luz, niebla y ruinas alrededor de la pista. Es
	solo decorado: nada de esto choca, frena balas ni activa minas, y nada
	se coloca entre la torre y la pista. Los valores viven en Config.Look.
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")

local Prison = require(script.Parent:WaitForChild("Prison"))

local Scenery = {}

local GHOST = { CanCollide = false, CanQuery = false, CanTouch = false }


local function block(parent, name, size, cframe, material, color, props)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Material = material
	part.Color = color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in pairs(GHOST) do
		part[key] = value
	end
	for key, value in pairs(props or {}) do
		part[key] = value
	end
	part.Parent = parent
	return part
end


----------------------------------------------------------------------
-- Luz y niebla
----------------------------------------------------------------------
local function effect(class, name, props)
	local old = Lighting:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local instance = Instance.new(class)
	instance.Name = name
	for key, value in pairs(props) do
		instance[key] = value
	end
	instance.Parent = Lighting
end

function Scenery.applyLighting(config)
	local look = config.Look
	for key, value in pairs(look.Lighting) do
		Lighting[key] = value
	end
	effect("Sky", "AmbienteCielo", look.Sky)
	effect("Atmosphere", "AmbienteNiebla", look.Atmosphere)
	effect("ColorCorrectionEffect", "AmbienteColor", look.ColorCorrection)
end


----------------------------------------------------------------------
-- Ruinas
----------------------------------------------------------------------
local function buildTorch(folder, look, position)
	block(folder, "Antorcha", Vector3.new(0.5, 5, 0.5), CFrame.new(position + Vector3.new(0, 2.5, 0)),
		Enum.Material.Wood, look.WoodColor)
	local bowl = block(folder, "Brasero", Vector3.new(1.4, 0.6, 1.4),
		CFrame.new(position + Vector3.new(0, 5.2, 0)), Enum.Material.CorrodedMetal, look.IronColor)

	CollectionService:AddTag(bowl, "Antorcha") -- SoundClient le pone el fuego

	local fire = Instance.new("ParticleEmitter")
	fire.Name = "Llama"
	fire.Texture = "rbxasset://textures/particles/fire_main.dds"
	fire.Color = ColorSequence.new(look.FlameColor, look.FlameEndColor)
	fire.LightEmission = 0.9
	fire.Size = NumberSequence.new(1.6, 0.3)
	fire.Transparency = NumberSequence.new(0.25, 1)
	fire.Lifetime = NumberRange.new(0.5, 0.9)
	fire.Rate = look.FlameRate
	fire.Speed = NumberRange.new(2, 4)
	fire.SpreadAngle = Vector2.new(12, 12)
	fire.EmissionDirection = Enum.NormalId.Top
	fire.Parent = bowl

	local light = Instance.new("PointLight")
	light.Color = look.FlameColor
	light.Range = look.TorchRange
	light.Brightness = look.TorchBrightness
	light.Shadows = false
	light.Parent = bowl
end


-- Pilar que sube desde el abismo, con capitel. broken = partido en diagonal.
local function buildPillar(folder, look, x, z, top, broken, rng)
	local bottom = look.AbyssY
	local lean = if broken then math.rad(rng:NextNumber(-3, 3)) else 0
	local height = top - bottom
	local pillar = block(folder, "Pilar", Vector3.new(5, height, 5),
		CFrame.new(x, bottom + height / 2, z) * CFrame.Angles(lean, 0, lean),
		look.StoneMaterial, look.StoneColor)
	local head = pillar.CFrame * CFrame.new(0, height / 2, 0)
	if broken then
		block(folder, "PilarRoto", Vector3.new(4.4, 4, 4.4),
			head * CFrame.Angles(math.rad(24), math.rad(20), math.rad(18)),
			look.StoneMaterial, look.StoneColor)
	else
		block(folder, "Capitel", Vector3.new(7, 1.6, 7), head, look.StoneMaterial, look.TrimColor)
	end
end


-- Arco en ruinas sobre la pista. Su parte baja queda por encima de la
-- linea de tiro de la torre hasta la salida.
local function buildArch(folder, look, z, edge)
	local x = edge + 6
	for _, side in ipairs({ -1, 1 }) do
		local height = look.ArchHeight - look.AbyssY
		block(folder, "PilarArco", Vector3.new(6, height, 7),
			CFrame.new(side * x, look.AbyssY + height / 2, z), look.StoneMaterial, look.StoneColor)
		block(folder, "ImpostaArco", Vector3.new(8, 2, 9),
			CFrame.new(side * x, look.ArchHeight, z), look.StoneMaterial, look.TrimColor)
		-- Los dos brazos no llegan a tocarse: el arco esta partido.
		block(folder, "BrazoArco", Vector3.new(26, 4, 5),
			CFrame.new(side * (x - 12), look.ArchHeight + 8, z) * CFrame.Angles(0, 0, math.rad(-side * 32)),
			look.StoneMaterial, look.StoneColor)
	end
end


local function buildFarTower(folder, look, x, z, width, height, rng)
	local base = look.AbyssY
	block(folder, "TorreLejana", Vector3.new(width, height, width),
		CFrame.new(x, base + height / 2, z), Enum.Material.Slate, look.FarColor)
	-- Aguja: dos bloques girados que acaban en punta.
	for _, angle in ipairs({ 0, 45 }) do
		block(folder, "Aguja", Vector3.new(width * 0.62, width * 0.62, width * 0.62),
			CFrame.new(x, base + height, z) * CFrame.Angles(0, math.rad(angle), 0)
				* CFrame.Angles(math.rad(45), 0, math.rad(35)),
			Enum.Material.Slate, look.FarColor)
	end
	for _ = 1, 2 do
		local side = if x > 0 then -1 else 1
		block(folder, "Ventana", Vector3.new(0.4, 5, 2),
			CFrame.new(x + side * width / 2, base + height * rng:NextNumber(0.72, 0.92),
				z + rng:NextNumber(-width, width) * 0.3),
			Enum.Material.Neon, look.WindowColor)
	end
end


function Scenery.build(root, config)
	local look = config.Look.Scenery
	if not look.Enabled then
		return
	end
	local map = config.Map
	local rng = Random.new(map.Seed) -- el mismo decorado siempre
	local folder = Instance.new("Folder")
	folder.Name = "Decorado"
	folder.Parent = root

	local length = map.TrackLength
	local edge = map.TrackWidth / 2
	local sniper = map.Sniper
	local towerZ = length + sniper.RampLength + sniper.PlatformSize / 2

	block(folder, "Abismo", Vector3.new(2000, 2, 2000), CFrame.new(0, look.AbyssY - 1, length / 2),
		Enum.Material.Slate, look.AbyssColor, { CastShadow = false })

	-- La pista es un puente: pilas que bajan hasta el abismo.
	local depth = -map.FloorThickness - look.AbyssY
	for z = 30, length, look.PierSpacing do
		for _, side in ipairs({ -1, 1 }) do
			block(folder, "Pila", Vector3.new(7, depth, 7),
				CFrame.new(side * (edge - 8), look.AbyssY + depth / 2, z),
				look.StoneMaterial, look.StoneColor)
		end
	end

	-- Desde aqui hacia la torre, para no tapar los tableros de puntos.
	local index = 0
	for z = look.RuinsStartZ, length - 20, look.PillarSpacing do
		index += 1
		for _, side in ipairs({ -1, 1 }) do
			local broken = (index + side) % 3 ~= 0
			buildPillar(folder, look, side * (edge + 9), z + rng:NextNumber(-6, 6),
				rng:NextNumber(look.PillarMin, look.PillarMax), broken, rng)
		end
	end
	for _, z in ipairs(look.ArchZ) do
		buildArch(folder, look, z, edge)
	end

	-- Antorchas alternadas a los dos lados, por fuera de la barandilla.
	local side = 1
	for z = 20, length, look.TorchSpacing do
		buildTorch(folder, look, Vector3.new(side * (edge + 1.2), 0, z))
		side = -side
	end

	-- Torre: cuerpo de piedra bajo la plataforma y agujas a la espalda.
	local bodyTop = sniper.PlatformHeight - sniper.PlatformThickness
	local bodySize = sniper.PlatformSize - 5
	block(folder, "CuerpoTorre", Vector3.new(bodySize, bodyTop - look.AbyssY, bodySize),
		CFrame.new(0, (bodyTop + look.AbyssY) / 2, towerZ), look.StoneMaterial, look.StoneColor)
	block(folder, "Cornisa", Vector3.new(sniper.PlatformSize + 2, 1.4, sniper.PlatformSize + 2),
		CFrame.new(0, bodyTop - 0.7, towerZ), look.StoneMaterial, look.TrimColor)
	for _, offset in ipairs({ -11, 0, 11 }) do
		local height = if offset == 0 then 26 else 17
		local center = CFrame.new(offset, sniper.PlatformHeight + height / 2 - 4,
			towerZ + sniper.PlatformSize / 2 + 2)
		block(folder, "AgujaTorre", Vector3.new(4, height, 4), center, look.StoneMaterial, look.StoneColor)
		block(folder, "PuntaTorre", Vector3.new(2.6, 2.6, 2.6),
			center * CFrame.new(0, height / 2, 0) * CFrame.Angles(math.rad(45), 0, math.rad(35)),
			look.StoneMaterial, look.TrimColor)
	end

	for i = 1, look.FarTowers do
		local far = if i % 2 == 0 then 1 else -1
		buildFarTower(folder, look,
			far * rng:NextNumber(160, 340), rng:NextNumber(-60, length + 260),
			rng:NextNumber(18, 38), rng:NextNumber(110, 200), rng)
	end

	Prison.build(folder, config, block)
end


return Scenery
