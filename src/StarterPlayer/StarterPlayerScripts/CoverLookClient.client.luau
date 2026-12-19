--[[
	CoverLookClient.client.luau
	LocalScript que debe vivir en StarterPlayerScripts.

	Da detalle a las coberturas: marcos y herrajes de las cajas, aros de los
	barriles, remates y piedras de los muros. Cada detalle cuelga de su
	celda, asi que desaparece con ella y la sigue al arrastrarla.

	Tambien ensena el dano que registra el servidor (atributo CellStage):
	grietas cada vez mayores, piezas que se sueltan y agujeros de bala.

	Solo es aspecto: no choca, no frena balas y no se replica. El servidor
	ve las celdas lisas de siempre. Los valores viven en Config.CoverLook.
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local look = Config.CoverLook
if not look.Enabled then
	return
end
local cellsConfig = Config.Destruction.Cells
local marks = Config.Destruction.Marks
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


-- Sacos: cada celda son dos sacos abultados, trabados por hileras.
function builders.Sandbags(add, size, _, sy, _, rng)
	local shift = if sy == 0 then size.X * 0.08 else 0
	for _, x in ipairs({ -0.25, 0.25 }) do
		add(
			Vector3.new(size.X * 0.47, size.Y * 0.84, size.Z + rng:NextNumber(0.2, 0.6)),
			CFrame.new(size.X * x + shift, 0, 0) * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-4, 4))),
			Enum.Material.Sand, look.BagColor:Lerp(look.BagDarkColor, rng:NextNumber())
		)
	end
end

-- Contenedor: chapa nervada, aristas de acero y barras de puerta.
function builders.Container(add, size, sx, sy, sz)
	local half = size / 2
	for _, x in ipairs({ -0.25, 0.25 }) do
		add(Vector3.new(size.X * 0.2, size.Y, 0.3), CFrame.new(size.X * x, 0, sz * half.Z),
			Enum.Material.Metal, look.RibColor)
	end
	add(Vector3.new(size.X, 0.6, 0.6), CFrame.new(0, sy * (half.Y - 0.15), sz * (half.Z - 0.1)),
		Enum.Material.Metal, look.IronColor)
	if math.abs(sx) == 1 then
		add(Vector3.new(0.6, size.Y, 0.6), CFrame.new(sx * (half.X - 0.1), 0, sz * (half.Z - 0.1)),
			Enum.Material.Metal, look.IronColor)
		add(Vector3.new(0.3, size.Y * 0.9, 0.3), CFrame.new(sx * half.X, 0, 0),
			Enum.Material.Metal, look.IronColor)
	end
end

-- Columna: basa y capitel mas anchos, y juntas entre tambores.
function builders.Column(add, size, sx)
	local round = Enum.PartType.Cylinder
	if sx < 1 then
		add(Vector3.new(0.3, size.Y + 0.25, size.Z + 0.25), CFrame.new(size.X / 2, 0, 0),
			look.WallMaterial, look.StoneColor, round)
	end
	if sx ~= 0 then
		add(Vector3.new(1, size.Y + 1, size.Z + 1), CFrame.new(sx * (size.X / 2 - 0.5), 0, 0),
			look.WallMaterial, look.CapColor, round)
	end
end


----------------------------------------------------------------------
-- Marcas de dano
----------------------------------------------------------------------
-- Madera: rajas largas a favor de la veta. Piedra: quebradas y mas anchas.
local function addCrack(place, kind, size, rng)
	local width = rng:NextNumber(0.05, 0.12)
	if cellsConfig[kind].Round then
		local angle = rng:NextNumber(0, math.pi * 2)
		place(
			Vector3.new(size.X * rng:NextNumber(0.4, 0.95), 0.06, width),
			CFrame.Angles(angle, 0, 0) * CFrame.new(0, size.Y / 2, 0),
			Enum.Material.SmoothPlastic, marks.CrackColor
		)
		return
	end

	-- Una cara al azar: Z adelante o atras, X a los lados (solo las cajas).
	local onSide = kind == "Crate" and rng:NextNumber() < 0.4
	local span = if onSide then size.Z else size.X
	local depth = if onSide then size.X else size.Z
	local face = CFrame.Angles(0, if onSide then math.pi / 2 else 0, 0)
		* CFrame.new(0, 0, (if rng:NextNumber() < 0.5 then 1 else -1) * depth / 2)
	if kind == "Crate" then
		place(
			Vector3.new(span * rng:NextNumber(0.35, 0.85), width, 0.06),
			face * CFrame.new(span * rng:NextNumber(-0.1, 0.1), size.Y * rng:NextNumber(-0.4, 0.4), 0)
				* CFrame.Angles(0, 0, rng:NextNumber(-0.12, 0.12)),
			Enum.Material.SmoothPlastic, marks.CrackColor
		)
		return
	end
	local point = face * CFrame.new(span * rng:NextNumber(-0.2, 0.2), size.Y * rng:NextNumber(-0.25, 0.25), 0)
	local angle = rng:NextNumber(0, math.pi)
	for _ = 1, 2 do
		local length = size.Y * rng:NextNumber(0.25, 0.4)
		local step = point * CFrame.Angles(0, 0, angle)
		place(Vector3.new(length, width * 1.6, 0.08), step * CFrame.new(length / 2, 0, 0),
			Enum.Material.SmoothPlastic, marks.CrackColor)
		point = step * CFrame.new(length, 0, 0) * CFrame.Angles(0, 0, -angle)
		angle += rng:NextNumber(-0.9, 0.9)
	end
end


-- Un liston, un aro o una piedra se suelta y cae. Solo se ve: no choca.
local function dropDetail(detail, cell)
	local part = detail.part
	part.Parent = workspace
	part.Anchored = false
	local away = part.Position - cell.Position
	if away.Magnitude < 0.1 then
		away = Vector3.xAxis
	end
	part.AssemblyLinearVelocity = away.Unit * 5 + Vector3.new(0, 4, 0)
	part.AssemblyAngularVelocity = Vector3.new(4, 2, 5)
	Debris:AddItem(part, marks.LooseFallTime)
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

	local own = #details -- los detalles originales van primero en la lista
	cell:GetPropertyChangedSignal("CFrame"):Connect(function()
		for _, detail in ipairs(details) do
			detail.part.CFrame = cell.CFrame * detail.offset
		end
	end)

	local drawn = 0
	local lastStage = 1
	local function showStage()
		local stage = cell:GetAttribute("CellStage") or 1
		local wanted = TouchControls.effectCount(marks.CracksPerStage[stage] or 0)
		if stage <= 1 then
			return
		end
		for _ = drawn + 1, wanted do
			addCrack(attach, kind, cell.Size, rng)
		end
		drawn = math.max(drawn, wanted)
		if stage > lastStage and stage >= #marks.CracksPerStage and own > 0 then
			local index = rng:NextInteger(1, own)
			dropDetail(table.remove(details, index), cell)
			own -= 1
		end
		lastStage = stage
	end
	cell:GetAttributeChangedSignal("CellStage"):Connect(showStage)
	showStage()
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

----------------------------------------------------------------------
-- Agujeros de bala
----------------------------------------------------------------------
local holes = {}
local remotes = ReplicatedStorage:WaitForChild("SniperRemotes")
remotes:WaitForChild(Config.Destruction.RemoteName).OnClientEvent:Connect(function(payload)
	if payload.phase ~= "break" then
		return
	end
	-- La celda puede acabar de romperse: entonces no queda donde marcar.
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = CollectionService:GetTagged("Cover")
	local hit = workspace:Raycast(
		payload.position + payload.normal * 0.5, -payload.normal, params
	)
	if not hit then
		return
	end
	local hole = Instance.new("Part")
	hole.Name = "AgujeroBala"
	hole.Shape = Enum.PartType.Cylinder
	hole.Anchored = true
	hole.CanCollide = false
	hole.CanQuery = false
	hole.CanTouch = false
	hole.CastShadow = false
	hole.Material = Enum.Material.SmoothPlastic
	hole.Color = marks.HoleColor
	hole.Size = Vector3.new(0.08, marks.HoleSize, marks.HoleSize)
	hole.CFrame = CFrame.lookAlong(hit.Position, hit.Normal) * CFrame.Angles(0, math.pi / 2, 0)
	hole.Parent = hit.Instance

	-- Va pegado a la celda aunque la arrastren.
	local offset = hit.Instance.CFrame:ToObjectSpace(hole.CFrame)
	local follow = hit.Instance:GetPropertyChangedSignal("CFrame"):Connect(function()
		hole.CFrame = hit.Instance.CFrame * offset
	end)
	table.insert(holes, { part = hole, follow = follow })
	if #holes > marks.MaxHoles then
		local oldest = table.remove(holes, 1)
		oldest.follow:Disconnect()
		oldest.part:Destroy()
	end
end)


CollectionService:GetInstanceAddedSignal("Cover"):Connect(watchCover)
for _, model in ipairs(CollectionService:GetTagged("Cover")) do
	watchCover(model)
end
