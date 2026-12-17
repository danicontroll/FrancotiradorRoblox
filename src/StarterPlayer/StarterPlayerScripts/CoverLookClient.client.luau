--[[
	CoverLookClient.client.luau
	LocalScript que debe vivir en StarterPlayerScripts.

	Da detalle a las coberturas: marcos y herrajes de las cajas, aros de los
	barriles, remates y piedras de los muros. Cada detalle cuelga de su
	celda, asi que desaparece con ella y la sigue al arrastrarla.

	Solo es aspecto: no choca, no frena balas y no se replica. El servidor
	ve las celdas lisas de siempre. Los valores viven en Config.CoverLook.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local look = Config.CoverLook
if not look.Enabled then
	return
end
local cellsConfig = Config.Destruction.Cells
local TouchControls = require(script.Parent:WaitForChild("TouchControls"))


-- Lugar de la celda en la rejilla, de -1 a 1 en cada eje (0 = centro).
local function gridPlace(index, divisions)
	local zero = index - 1
	local iz = zero % divisions.Z
	local iy = math.floor(zero / divisions.Z) % divisions.Y
	local ix = math.floor(zero / (divisions.Z * divisions.Y))
	local function side(value, count)
		return if count > 1 then value / (count - 1) * 2 - 1 else 0
	end
	return side(ix, divisions.X), side(iy, divisions.Y), side(iz, divisions.Z)
end


local builders = {}

-- Caja: listones en las aristas y escuadras de hierro en las esquinas.
function builders.Crate(add, size, sx, sy, sz)
	local half = size / 2
	local w = look.BeamWidth
	local out = w / 2 - look.BeamOut
	local x, y, z = sx * (half.X - out), sy * (half.Y - out), sz * (half.Z - out)
	add(Vector3.new(size.X, w, w), CFrame.new(0, y, z), Enum.Material.Wood, look.BeamColor)
	add(Vector3.new(w, size.Y, w), CFrame.new(x, 0, z), Enum.Material.Wood, look.BeamColor)
	add(Vector3.new(w, w, size.Z), CFrame.new(x, y, 0), Enum.Material.Wood, look.BeamColor)
	if not TouchControls.isTouch() then
		local corner = w * 1.35
		add(Vector3.new(corner, corner, corner), CFrame.new(x, y, z),
			Enum.Material.CorrodedMetal, look.IronColor)
	end
end

-- Muro: piedras que sobresalen, remate irregular arriba y algo de musgo.
function builders.LowWall(add, size, _, sy, _, rng)
	for _, face in ipairs({ -1, 1 }) do
		add(
			Vector3.new(size.X * rng:NextNumber(0.35, 0.6), size.Y * rng:NextNumber(0.18, 0.3), 0.3),
			CFrame.new(
				size.X * rng:NextNumber(-0.18, 0.18),
				size.Y * rng:NextNumber(-0.3, 0.3),
				face * size.Z / 2
			),
			look.WallMaterial,
			look.StoneColor:Lerp(look.StoneLightColor, rng:NextNumber())
		)
	end
	if sy > 0 then
		add(
			Vector3.new(size.X * 1.02, rng:NextNumber(0.4, 0.8), size.Z * 1.25),
			CFrame.new(0, size.Y / 2, 0) * CFrame.Angles(0, math.rad(rng:NextNumber(-3, 3)), 0),
			Enum.Material.Slate, look.CapColor
		)
	elseif rng:NextNumber() < look.MossChance then
		add(
			Vector3.new(size.X * 0.9, size.Y * 0.14, size.Z + 0.2),
			CFrame.new(0, -size.Y * 0.43, 0), Enum.Material.Grass, look.MossColor
		)
	end
end

-- Barril: acostado sobre X (hacia arriba), con un aro por seccion.
function builders.Barrel(add, size, sx)
	local hoop = Enum.PartType.Cylinder
	add(Vector3.new(look.HoopWidth, size.Y + 0.16, size.Z + 0.16),
		CFrame.new(sx * size.X * 0.3, 0, 0), Enum.Material.CorrodedMetal, look.IronColor, hoop)
	if sx ~= 0 then
		add(Vector3.new(0.14, size.Y * 0.86, size.Z * 0.86),
			CFrame.new(sx * size.X / 2, 0, 0), Enum.Material.Wood, look.BeamColor, hoop)
	end
end


----------------------------------------------------------------------
-- Enganchar los detalles a cada celda
----------------------------------------------------------------------
local function decorate(cell)
	if not cell:IsA("BasePart") or not cell:GetAttribute("CoverCell") then
		return
	end
	local kind = cell:GetAttribute("CoverType")
	local settings = cellsConfig[kind]
	local build = builders[kind]
	local index = cell:GetAttribute("CellIndex")
	if not settings or not build or not index then
		return
	end

	local details = {}
	local function attach(size, offset, material, color, shape)
		local part = Instance.new("Part")
		part.Name = "Detalle"
		part.Shape = shape or Enum.PartType.Block
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Size = size
		part.Material = material
		part.Color = color
		part.CFrame = cell.CFrame * offset
		part.Parent = cell
		table.insert(details, { part = part, offset = offset })
	end

	local sx, sy, sz = gridPlace(index, settings.Divisions)
	local position = cell.Position
	local rng = Random.new(index * 7919 + math.floor(position.X * 31 + position.Z * 17))
	build(attach, cell:GetAttribute("CellBaseSize") or cell.Size, sx, sy, sz, rng)

	cell:GetPropertyChangedSignal("CFrame"):Connect(function()
		for _, detail in ipairs(details) do
			detail.part.CFrame = cell.CFrame * detail.offset
		end
	end)
end

local function watchCover(model)
	if not model:IsA("Model") or not model:IsDescendantOf(workspace) then
		return
	end
	model.ChildAdded:Connect(decorate)
	for _, cell in ipairs(model:GetChildren()) do
		decorate(cell)
	end
end

CollectionService:GetInstanceAddedSignal("Cover"):Connect(watchCover)
for _, model in ipairs(CollectionService:GetTagged("Cover")) do
	watchCover(model)
end
