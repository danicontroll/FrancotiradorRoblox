--[[
	PosterArt.luau
	ModuleScript que debe vivir en StarterPlayerScripts.

	Dibuja los carteles gigantes: el personaje de Roblox del dueno con
	uniforme y la mano en el pecho, el lema y su usuario. El dibujo es 3D
	(ViewportFrame) con letras encima: no usa imagenes, asi que no hay nada
	que subir a Roblox ni que pase por revision.

	El personaje se pide a Roblox por su ID (Config.Posters.UserId): si el
	dueno cambia de ropa, cambia en los carteles. Si no carga, queda el
	cartel con el fondo y las letras.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local posters = Config.Posters

local PosterArt = {}

local BLOCK_FONT = Font.new("rbxasset://fonts/families/Sarpanch.json", Enum.FontWeight.Heavy)
local NAME_FONT = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy, Enum.FontStyle.Italic)

local RED = posters.InkColor
local BLACK = posters.DarkColor
local GOLD = posters.GoldColor


----------------------------------------------------------------------
-- Piezas 3D
----------------------------------------------------------------------
local function newPart(parent, size, cframe, color, class)
	local part = Instance.new(class or "Part")
	part.Anchored = true
	part.CanCollide = false
	part.Material = Enum.Material.SmoothPlastic
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Parent = parent
	return part
end

local function newBall(parent, size, cframe, color)
	local ball = newPart(parent, Vector3.one * size, cframe, color)
	ball.Shape = Enum.PartType.Ball
	return ball
end


----------------------------------------------------------------------
-- Personaje: mira a -Z. Su derecha (+X) queda a la izquierda del cartel.
----------------------------------------------------------------------
local function angles(x, y, z)
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

-- Giro de cada articulacion: mano derecha al pecho y cabeza alta.
local POSE = {
	Neck = angles(0, 24, 0) * angles(17, 0, 5),
	RightShoulder = angles(14, 0, 6) * angles(0, 76, 0),
	RightElbow = angles(88, 0, 0),
	LeftShoulder = angles(-4, 0, -9),
}

-- Gesto: sonrisa abierta. La lengua es una pieza: su cabeza no tiene.
local FACE = { JawDrop = 0.55, LeftLipCornerPuller = 1, RightLipCornerPuller = 1 }
local TONGUE_COLOR = Color3.fromRGB(214, 84, 92)

-- Coloca cada pieza a partir de la anterior, siguiendo las uniones. Segun
-- el personaje, Roblox une con Motor6D o con AnimationConstraint.
local function applyPose(model, root)
	local joints = {}
	for _, joint in ipairs(model:GetDescendants()) do
		if joint:IsA("JointInstance") and joint.Part0 and joint.Part1 then
			table.insert(joints, { joint.Name, joint.Part0, joint.Part1, joint.C0, joint.C1 })
		elseif joint:IsA("AnimationConstraint") and joint.Attachment0 and joint.Attachment1 then
			local a, b = joint.Attachment0, joint.Attachment1
			table.insert(joints, {
				joint.Name, a:FindFirstAncestorWhichIsA("BasePart"), b:FindFirstAncestorWhichIsA("BasePart"),
				a.CFrame, b.CFrame,
			})
		elseif joint:IsA("FaceControls") then
			for name, value in pairs(FACE) do
				joint[name] = value
			end
		end
	end
	local placed = { [root] = true }
	root.CFrame = CFrame.identity
	local moved = true
	while moved do
		moved = false
		for _, joint in ipairs(joints) do
			local name, from, to, c0, c1 = table.unpack(joint)
			local offset = c0 * (POSE[name] or CFrame.identity) * c1:Inverse()
			if placed[from] and not placed[to] then
				to.CFrame = from.CFrame * offset
				placed[to], moved = true, true
			elseif placed[to] and not placed[from] then
				from.CFrame = to.CFrame * offset:Inverse()
				placed[from], moved = true, true
			end
		end
	end
end

-- Uniforme sobre su ropa: cuello, hombreras, cordones, banda y medallas.
local function addUniform(model, torso)
	local uniform = Instance.new("Model")
	uniform.Name = "Uniforme"
	uniform.Parent = model
	local base = torso.CFrame
	local half = torso.Size / 2
	local front = -half.Z - 0.2

	for _, side in ipairs({ -1, 1 }) do
		local shoulder = base * CFrame.new(side * (half.X + 0.28), half.Y + 0.1, 0) * angles(0, 0, side * -9)
		newPart(uniform, Vector3.new(1.15, 0.14, 1.15), shoulder, BLACK)
		newPart(uniform, Vector3.new(1.2, 0.1, 0.12), shoulder * CFrame.new(0, 0.05, -0.56), GOLD)
		for index = -3, 3 do
			newPart(uniform, Vector3.new(0.09, 0.3, 0.09),
				shoulder * CFrame.new(side * 0.6, -0.14, index * 0.16), GOLD)
		end
		-- Cuello alto con vivo dorado.
		local collar = base * CFrame.new(side * 0.36, half.Y + 0.12, front + 0.42) * angles(-12, side * -24, 0)
		newPart(uniform, Vector3.new(0.66, 0.36, 0.1), collar, BLACK)
		newPart(uniform, Vector3.new(0.66, 0.06, 0.12), collar * CFrame.new(0, 0.17, 0), GOLD)
		newPart(uniform, Vector3.new(0.34, 0.06, 0.12), collar * CFrame.new(0, -0.02, 0) * angles(0, 0, side * 24), GOLD)
	end

	-- Banda: del hombro derecho a la cadera izquierda.
	local sash = base * CFrame.new(0, -0.05, front) * angles(0, 0, -42)
	newPart(uniform, Vector3.new(0.42, half.Y * 3.1, 0.08), sash, RED)
	for _, side in ipairs({ -1, 1 }) do
		newPart(uniform, Vector3.new(0.05, half.Y * 3.1, 0.1), sash * CFrame.new(side * 0.2, 0, 0), GOLD)
	end

	-- Cordones trenzados desde la hombrera derecha.
	for cord = 0, 1 do
		for index = 0, 9 do
			local t = index / 9
			newBall(uniform, 0.15, base * CFrame.new(
				half.X - 0.02 - cord * 0.2 - t * 0.12,
				half.Y - 0.02 - t * (1.05 + cord * 0.15),
				front - 0.04 - math.sin(t * math.pi) * 0.06), GOLD)
		end
	end

	-- Estrella y medallas en el lado izquierdo.
	local star = base * CFrame.new(-half.X * 0.68, half.Y * 0.42, front - 0.06)
	for index = 0, 3 do
		newPart(uniform, Vector3.new(0.1, 0.62, 0.05), star * angles(0, 0, index * 45), GOLD)
	end
	newBall(uniform, 0.28, star * CFrame.new(0, 0, -0.02), RED)
	for index = -1, 1 do
		local ribbon = base * CFrame.new(-half.X * 0.68 + index * 0.21, -half.Y * 0.3, front - 0.03)
		newPart(uniform, Vector3.new(0.14, 0.24, 0.05), ribbon, RED)
		newPart(uniform, Vector3.new(0.04, 0.24, 0.06), ribbon, posters.PaperColor)
		newBall(uniform, 0.17, ribbon * CFrame.new(0, -0.2, 0), GOLD)
	end
end

local function buildCharacter()
	local model = Players:CreateHumanoidModelFromUserIdAsync(posters.UserId)
	for _, item in ipairs(model:GetDescendants()) do
		if item:IsA("LuaSourceContainer") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
		elseif item:IsA("Humanoid") then
			item.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		elseif item:IsA("Accessory") and item.AccessoryType == Enum.AccessoryType.Shoulder then
			item:Destroy() -- tapa las letras y el fondo
		end
	end
	applyPose(model, model:WaitForChild("HumanoidRootPart", 5))
	addUniform(model, model:WaitForChild("UpperTorso", 5))
	local head = model:WaitForChild("Head", 5)
	local tongue = newPart(model, Vector3.new(0.2, 0.3, 0.1),
		head.CFrame * CFrame.new(-0.02, -head.Size.Y * 0.36, -head.Size.Z * 0.5) * angles(12, 0, 0), TONGUE_COLOR)
	local round = Instance.new("SpecialMesh")
	round.MeshType = Enum.MeshType.Sphere
	round.Parent = tongue
	return model
end

-- Uno para todos los carteles: cada uno recibe una copia.
local character
local loading = false
local waiting = {}

local function withCharacter(callback)
	if character then
		callback(character:Clone())
		return
	end
	table.insert(waiting, callback)
	if loading then
		return
	end
	loading = true
	task.spawn(function()
		for attempt = 1, posters.LoadAttempts do
			local ok, result = pcall(buildCharacter)
			if ok then
				character = result
				for _, pending in ipairs(waiting) do
					pending(character:Clone())
				end
				table.clear(waiting)
				print(string.format("[PosterArt] Personaje de los carteles listo (v%s).", Config.Version))
				return
			end
			warn("[PosterArt] Intento " .. attempt .. ": " .. tostring(result))
			task.wait(5 * attempt)
		end
	end)
end


----------------------------------------------------------------------
-- Fondos. El plano del fondo esta en z = 5.
----------------------------------------------------------------------
-- Rayo: triangulo con la punta en el centro.
local function newRay(world, center, degrees, width, length)
	local angle = math.rad(degrees)
	local along = Vector3.new(math.cos(angle), math.sin(angle), 0)
	local across = Vector3.new(-along.Y, along.X, 0)
	local height = length * math.tan(math.rad(width))
	newPart(world, Vector3.new(0.05, height, length),
		CFrame.fromMatrix(center + along * length / 2 + across * height / 2, across:Cross(along), across, along),
		RED, "WedgePart")
end

local function newPerson(world, x, y, z, armUp)
	newBall(world, 0.42, CFrame.new(x, y + 0.5, z), BLACK)
	newPart(world, Vector3.new(0.62, 2, 0.3), CFrame.new(x, y - 0.75, z), BLACK)
	newPart(world, Vector3.new(0.17, 0.8, 0.2), CFrame.new(x + armUp * 0.36, y + 0.55, z) * angles(0, 0, armUp * -10), BLACK)
end

local function newFlag(world, x, y, z, side)
	newPart(world, Vector3.new(0.09, 3, 0.09), CFrame.new(x, y, z), BLACK)
	newPart(world, Vector3.new(1.15, 0.8, 0.06), CFrame.new(x + side * 0.6, y + 1.05, z) * angles(0, 0, side * 7), RED)
	newPart(world, Vector3.new(1.15, 0.2, 0.08), CFrame.new(x + side * 0.6, y + 1.05, z) * angles(0, 0, side * 7), BLACK)
end

-- Cartel 1: rayos, multitud con banderas.
local function drawCrowd(world)
	for index = 0, 11 do
		newRay(world, Vector3.new(0, 1.4, 5), index * 30 + 8, 15, 16)
	end
	for _, side in ipairs({ -1, 1 }) do
		newPerson(world, side * 2.2, -0.5, 4, side)
		newPerson(world, side * 2.75, -0.2, 4.2, -side)
		newPerson(world, side * 3.3, -0.6, 4, side)
		newFlag(world, side * 2.35, 1, 4.4, side)
	end
end

-- Cartel 2: tres franjas rojas.
local function drawStripes(world)
	for index = -1, 1 do
		newPart(world, Vector3.new(1.4, 12, 0.05), CFrame.new(index * 2.4, index == 0 and -1.9 or -2.4, 5), RED)
	end
end


----------------------------------------------------------------------
-- Letras
----------------------------------------------------------------------
local function newBox(parent, color, x, y, width, height, rotation)
	local box = Instance.new("Frame")
	box.BorderSizePixel = 0
	box.BackgroundColor3 = color
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromScale(x, y)
	box.Size = UDim2.fromScale(width, height)
	box.Rotation = rotation or 0
	box.Parent = parent
	return box
end

local function newText(parent, text, font, color, x, y, width, height, rotation)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(x, y)
	label.Size = UDim2.fromScale(width, height)
	label.Rotation = rotation or 0
	label.Text = text
	label.FontFace = font
	label.TextColor3 = color
	label.TextScaled = true
	label.Parent = parent
	return label
end

local function newStars(parent, y, colors, spacing, size)
	for index, color in ipairs(colors) do
		newText(parent, "★", NAME_FONT, color, 0.5 + (index - (#colors + 1) / 2) * spacing, y, 0.09, size)
	end
end


----------------------------------------------------------------------
-- Cartel completo. style: 1 (multitud) o 2 (franjas).
----------------------------------------------------------------------
function PosterArt.draw(parent, style)
	local paper = Instance.new("Frame")
	paper.Name = "Cartel"
	paper.Size = UDim2.fromScale(1, 1)
	paper.BorderSizePixel = 0
	paper.BackgroundColor3 = posters.PaperColor
	paper.Parent = parent

	local scene = Instance.new("ViewportFrame")
	scene.Size = UDim2.fromScale(0.96, 0.6)
	scene.Position = UDim2.fromScale(0.02, 0.015)
	scene.BorderSizePixel = 0
	scene.BackgroundColor3 = posters.PaperColor
	scene.Ambient = posters.Ambient
	scene.LightColor = posters.LightColor
	scene.LightDirection = Vector3.new(-0.5, -0.7, 1)
	scene.Parent = paper
	local world = Instance.new("WorldModel")
	world.Parent = scene
	local camera = Instance.new("Camera")
	camera.FieldOfView = 24
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 0.7, -9), Vector3.new(0, 1.06, 0))
	camera.Parent = scene
	scene.CurrentCamera = camera

	if style == 1 then
		drawCrowd(world)
	else
		drawStripes(world)
	end
	withCharacter(function(model)
		model.Parent = world
	end)

	newText(paper, posters.Title, BLOCK_FONT, BLACK, 0.5, 0.652, 0.72, 0.085)
	-- Una letra no pasa de 100 puntos: el resto lo pone la escala.
	local big = newText(paper, posters.BigTitle, BLOCK_FONT, RED, 0.5, 0.762, 1, 0.1)
	big.TextScaled = false
	big.TextSize = 100
	local enlarge = Instance.new("UIScale")
	enlarge.Scale = posters.BigTitleScale
	enlarge.Parent = big
	for _, side in ipairs({ -1, 1 }) do
		newText(paper, "★", NAME_FONT, RED, 0.5 + side * 0.43, 0.652, 0.08, 0.05)
		if style == 1 then
			-- Donde iban los logos de las redes: Roblox no los permite.
			newBox(paper, BLACK, 0.5 + side * 0.36, 0.125, 0.2, 0.15, side * 8)
			newText(paper, "★", NAME_FONT, side == 1 and RED or posters.PaperColor,
				0.5 + side * 0.36, 0.125, 0.2, 0.14, side * 8)
		end
	end
	newBox(paper, style == 1 and BLACK or RED, 0.5, 0.9, 0.94, 0.075)
	newText(paper, posters.UserName, NAME_FONT, posters.PaperColor, 0.5, 0.899, 0.8, 0.064)
	if style == 1 then
		newStars(paper, 0.967, { BLACK, RED, RED, BLACK, RED }, 0.08, 0.04)
	else
		newStars(paper, 0.967, { BLACK, RED, BLACK, RED, BLACK, RED, BLACK }, 0.08, 0.04)
		newStars(paper, 0.035, { RED, BLACK, RED, BLACK, RED, BLACK, RED }, 0.13, 0.035)
	end

	-- La luz de los focos: fuerte abajo y cada vez menos hacia arriba.
	local shade = newBox(paper, Color3.new(), 0.5, 0.5, 1, 1)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Transparency = NumberSequence.new(posters.TopShade, 1)
	gradient.Parent = shade
	return paper
end

return PosterArt
