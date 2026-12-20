--[[
	ReloadClient.client.luau
	LocalScript que debe vivir en StarterPlayerScripts.

	Animacion de recarga, en dos vistas:
	- Francotirador: rifle y manos en primera persona, dibujados en un
	  ViewportFrame por encima de la mira. Con el zoom puesto, el rifle real
	  queda fuera de la vista; este no depende del zoom.
	- Los demas: el personaje baja el rifle y cambia el cargador. El servidor
	  marca el rifle con la etiqueta Config.Weapon.ReloadTag.

	No usa animaciones ni modelos subidos a Roblox. Los tiempos estan en
	Config.Weapon.ReloadView y SoundClient usa los mismos.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Style = require(ReplicatedStorage:WaitForChild("Style"))
local TouchControls = require(script.Parent:WaitForChild("TouchControls"))
local weapon = Config.Weapon
local view = weapon.ReloadView
if not view.Enabled then
	return
end

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("SniperRemotes")
local times = view.Times


----------------------------------------------------------------------
-- Utilidades
----------------------------------------------------------------------
local function smooth(from, to, value)
	local t = math.clamp((value - from) / (to - from), 0, 1)
	return t * t * (3 - 2 * t)
end

-- Sube entre a y b, y baja entre c y d.
local function bump(a, b, c, d, value)
	return smooth(a, b, value) * (1 - smooth(c, d, value))
end

-- Posicion en una lista de poses { tiempo, CFrame }.
local function follow(keys, value)
	for index = #keys, 1, -1 do
		local key = keys[index]
		if value >= key[1] then
			local after = keys[index + 1]
			return if after then key[2]:Lerp(after[2], smooth(key[1], after[1], value)) else key[2]
		end
	end
	return keys[1][2]
end

local function angles(x, y, z)
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end


----------------------------------------------------------------------
-- Rifle y manos (el canon apunta a -Z, la derecha es +X)
----------------------------------------------------------------------
local ALONG = CFrame.Angles(0, math.rad(90), 0) -- cilindro tumbado a lo largo
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- cilindro de pie

local function buildScene()
	local gui = Instance.new("ScreenGui")
	gui.Name = "RecargaHUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 10 -- con la mira; los puntos y botones van encima
	gui.Enabled = false

	local shade = Instance.new("Frame")
	shade.Name = "Sombra"
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BorderSizePixel = 0
	shade.Parent = gui

	local frame = Instance.new("ViewportFrame")
	frame.Name = "Rifle"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Ambient = Color3.fromRGB(150, 150, 165)
	frame.LightColor = Color3.fromRGB(255, 240, 220)
	frame.LightDirection = Vector3.new(-0.4, -1, -0.7)
	frame.Parent = gui

	local camera = Instance.new("Camera")
	camera.FieldOfView = view.FieldOfView
	camera.CFrame = CFrame.new()
	camera.Parent = frame
	frame.CurrentCamera = camera

	local pieces = {} -- { part, group, offset }
	local function add(group, shape, size, offset, color, material)
		local part = Instance.new("Part")
		part.Anchored = true
		part.Shape = shape
		part.Size = size
		part.Color = color
		part.Material = material or Enum.Material.Metal
		part.Parent = frame
		table.insert(pieces, { part, group, offset })
		return part
	end
	local BLOCK, TUBE, BALL = Enum.PartType.Block, Enum.PartType.Cylinder, Enum.PartType.Ball
	local colors = view.Colors
	local function block(group, x, y, z, sx, sy, sz, color, material, turn)
		return add(group, BLOCK, Vector3.new(sx, sy, sz), CFrame.new(x, y, z) * (turn or CFrame.identity), color, material)
	end
	local function tube(group, x, y, z, length, width, color, material, turn)
		return add(group, TUBE, Vector3.new(length, width, width), CFrame.new(x, y, z) * (turn or ALONG), color, material)
	end

	-- Cajon de mecanismos, guardamanos y canon
	block("rifle", 0, 0, 0, 0.34, 0.42, 2.1, colors.Body)
	block("rifle", 0, -0.27, -0.1, 0.28, 0.2, 2.2, colors.Chassis, Enum.Material.SmoothPlastic)
	block("rifle", 0, -0.04, -2.1, 0.38, 0.4, 2.2, colors.Chassis, Enum.Material.SmoothPlastic)
	for index = 0, 4 do
		block("rifle", 0, -0.04, -1.3 - index * 0.4, 0.4, 0.14, 0.2, colors.Body)
	end
	block("rifle", 0, 0.24, -1, 0.2, 0.07, 3.4, colors.Metal) -- riel
	tube("rifle", 0, 0.04, -4.2, 2.4, 0.17, colors.Metal)
	tube("rifle", 0, 0.04, -5.5, 0.6, 0.3, colors.Body) -- freno de boca
	block("rifle", 0, 0.04, -5.4, 0.32, 0.1, 0.1, Color3.new(0, 0, 0))
	block("rifle", 0, 0.04, -5.6, 0.32, 0.1, 0.1, Color3.new(0, 0, 0))
	block("rifle", 0.165, 0.07, -0.15, 0.03, 0.2, 0.75, Color3.new(0.02, 0.02, 0.02)) -- ventana
	-- Culata, empunadura y guardamonte
	block("rifle", 0, -0.1, 1.5, 0.24, 0.26, 1, colors.Body)
	block("rifle", 0, -0.22, 2.2, 0.3, 0.62, 0.9, colors.Chassis, Enum.Material.SmoothPlastic)
	block("rifle", 0, 0.14, 2.05, 0.26, 0.14, 0.9, colors.Body, Enum.Material.SmoothPlastic)
	block("rifle", 0, -0.22, 2.7, 0.32, 0.7, 0.12, Color3.fromRGB(12, 12, 12), Enum.Material.SmoothPlastic)
	block("rifle", 0, -0.68, 0.95, 0.24, 0.72, 0.34, colors.Body, Enum.Material.SmoothPlastic, angles(-20, 0, 0))
	block("rifle", 0, -0.62, 0.42, 0.06, 0.05, 0.6, colors.Metal)
	block("rifle", 0, -0.48, 0.45, 0.05, 0.22, 0.06, colors.Accent, nil, angles(15, 0, 0))
	-- Mira telescopica
	tube("rifle", 0, 0.58, -0.2, 1.7, 0.28, colors.Body)
	tube("rifle", 0, 0.58, -1.2, 0.6, 0.46, colors.Body)
	tube("rifle", 0, 0.58, 0.75, 0.45, 0.4, colors.Body)
	tube("rifle", 0, 0.58, -1.51, 0.04, 0.4, colors.Lens, Enum.Material.Neon)
	tube("rifle", 0, 0.8, -0.15, 0.2, 0.22, colors.Metal, nil, UPRIGHT)
	tube("rifle", 0.2, 0.58, -0.15, 0.2, 0.22, colors.Metal, nil, CFrame.identity)
	for _, z in ipairs({ -0.65, 0.3 }) do
		block("rifle", 0, 0.42, z, 0.34, 0.3, 0.16, colors.Metal)
	end

	-- Cerrojo
	tube("bolt", 0, 0.07, 0.1, 1.1, 0.2, colors.Steel)
	tube("bolt", 0.3, 0.02, 0.5, 0.42, 0.1, colors.Steel, nil, angles(0, 0, -20))
	add("bolt", BALL, Vector3.one * 0.22, CFrame.new(0.52, -0.06, 0.5), colors.Accent)

	-- Cargador (origen en su boca) con la primera bala a la vista
	block("mag", 0, -0.42, 0, 0.23, 0.84, 0.62, colors.Metal, nil, angles(6, 0, 0))
	for _, z in ipairs({ -0.16, 0.16 }) do
		block("mag", 0, -0.42, z, 0.25, 0.6, 0.06, colors.Body, nil, angles(6, 0, 0))
	end
	block("mag", 0, -0.86, -0.05, 0.29, 0.1, 0.7, colors.Accent, nil, angles(6, 0, 0))
	tube("mag", 0, 0.05, 0.06, 0.36, 0.13, colors.Brass)
	tube("mag", 0, 0.05, -0.2, 0.18, 0.08, colors.Copper)

	-- Casquillo que salta
	tube("case", 0, 0, 0, 0.36, 0.13, colors.Brass)

	-- Manos con guante: origen en la palma, dedos hacia -Z, antebrazo a +Z.
	for _, hand in ipairs({ "left", "right" }) do
		local inner = if hand == "left" then 1 else -1
		local plastic = Enum.Material.SmoothPlastic
		block(hand, 0, 0, 0, 0.46, 0.2, 0.46, colors.Glove, plastic)
		block(hand, 0, 0.11, 0.02, 0.36, 0.05, 0.3, colors.Accent, plastic)
		for finger = 0, 3 do
			local x = -0.17 + finger * 0.113
			block(hand, x, -0.03, -0.32, 0.1, 0.13, 0.26, colors.Glove, plastic, angles(-25, 0, 0))
			block(hand, x, -0.18, -0.44, 0.095, 0.12, 0.2, colors.Glove, plastic, angles(-80, 0, 0))
		end
		block(hand, inner * 0.27, -0.06, -0.08, 0.13, 0.13, 0.34, colors.Glove, plastic, angles(-20, inner * 25, 0))
		tube(hand, 0, 0, 0.38, 0.34, 0.4, Style.INK, plastic)
		tube(hand, 0, 0, 0.62, 0.16, 0.54, colors.Accent, plastic)
		tube(hand, 0, 0, 1.9, 2.5, 0.52, colors.Sleeve, plastic)
	end

	-- Rotulo con barra de progreso
	local pill = Instance.new("TextLabel")
	pill.Name = "Estado"
	pill.AnchorPoint = Vector2.new(0.5, 0)
	pill.Position = UDim2.fromScale(0.5, 0.2)
	pill.Size = UDim2.fromOffset(230, 34)
	pill.TextSize = 16
	Style.pill(pill)
	pill.Parent = gui
	local track = Instance.new("Frame")
	track.AnchorPoint = Vector2.new(0.5, 0)
	track.Position = UDim2.new(0.5, 0, 1, 8)
	track.Size = UDim2.new(0.8, 0, 0, 6)
	track.BackgroundColor3 = Style.INK
	track.BorderSizePixel = 0
	track.Parent = pill
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = Style.GREEN
	fill.BorderSizePixel = 0
	fill.Parent = track

	gui.Parent = playerGui
	TouchControls.fitTv(pill)
	return { gui = gui, shade = shade, pieces = pieces, pill = pill, fill = fill }
end


----------------------------------------------------------------------
-- Vista del francotirador
----------------------------------------------------------------------
local MAG_HOME = CFrame.new(0, -0.3, -0.3)
-- Mano en un punto: hacia donde sale el antebrazo y a donde mira el dorso.
-- Los antebrazos bajan, para no tapar el rifle.
local function hand(x, y, z, arm, back)
	return CFrame.lookAlong(Vector3.new(x, y, z), -arm, back)
end
local LEFT_HOLD = hand(-0.1, -0.36, -2, Vector3.new(-0.6, -0.75, 0.3), Vector3.new(0.3, -1, 0))
local LEFT_ON_MAG = hand(0, -0.7, -0.45, Vector3.new(-0.3, -0.95, -0.1), Vector3.new(0.2, 0, -1))
local RIGHT_GRIP = hand(0.2, -0.68, 1.08, Vector3.new(0.25, -0.75, 0.6), Vector3.new(1, 0.3, 0))
local RIGHT_BOLT = hand(0.6, 0.02, 0.66, Vector3.new(0.45, -0.8, 0.45), Vector3.new(0.6, 0.7, 0.4))

local LOWERED = CFrame.new(0.4, -5.4, -6.2) * angles(-12, 40, 0)
local SHOWN = CFrame.new(0.5, -0.65, -6.4) * angles(9, 64, -10)

local scene = nil
local running = nil -- { startAt, total, stopAt }

-- magDrop: 0 puesto, 1 fuera de la pantalla.
local function draw(t, presence)
	local out = smooth(times.MagOut, times.MagGone, t)
	local back = smooth(times.MagBack, times.MagIn, t)
	local magDrop = out * (1 - back)
	local mag = MAG_HOME
		* CFrame.new(0, -3.6 * magDrop, 0.9 * magDrop)
		* angles(-22 * magDrop, 0, 14 * magDrop)

	local lift = bump(times.BoltUp, times.BoltUp + 0.03, times.BoltClose, times.BoltClose + 0.03, t)
	local pull = bump(times.BoltUp + 0.03, times.BoltBack, times.BoltBack + 0.02, times.BoltClose, t)
	local boltMove = CFrame.new(0, 0.07, 0.75 * pull) * angles(0, 0, 55 * lift) * CFrame.new(0, -0.07, 0)

	local onMag = LEFT_ON_MAG
	local left = follow({
		{ 0, LEFT_HOLD },
		{ times.Raised, LEFT_HOLD },
		{ times.MagOut, MAG_HOME * onMag },
	}, t)
	if t > times.MagOut then
		left = mag * onMag
	end
	if t > times.MagIn + 0.03 then
		left = (MAG_HOME * onMag):Lerp(LEFT_HOLD, smooth(times.MagIn + 0.03, times.MagIn + 0.13, t))
	end

	local toBolt = bump(times.BoltUp - 0.07, times.BoltUp, times.BoltClose + 0.03, times.BoltClose + 0.08, t)
	local right = RIGHT_GRIP:Lerp(boltMove * RIGHT_BOLT, toBolt)

	-- Golpes: sacar, encajar y cerrar mueven todo el rifle.
	local function knock(at, strength)
		local since = (t - at) * 20
		return if since < 0 then 0 else math.exp(-since * 2.2) * math.sin(since * 7) * strength
	end
	local jolt = knock(times.MagOut, -0.05) + knock(times.MagIn, 0.16) + knock(times.BoltBack, 0.07)
		+ knock(times.BoltClose, -0.08)
	local sway = math.sin(t * 17) * 0.025
	local tilt = bump(times.Raised, times.MagOut, times.MagIn, times.BoltUp, t) -- ensena el hueco
	local rifle = LOWERED:Lerp(SHOWN, presence)
		* CFrame.new(0, jolt + sway, 0)
		* angles(5 * tilt + jolt * 25, 0, -14 * tilt)

	-- Casquillo: sale por la ventana al tirar del cerrojo.
	local flight = math.max(0, t - times.BoltBack) * view.CaseSpeed
	local case = if flight > 0 and flight < 3
		then CFrame.new(0.3 + flight * 1.6, 0.15 + flight * 1.9 - flight * flight * 1.3, 0.1 + flight * 0.5)
			* angles(flight * 400, flight * 250, 0)
		else CFrame.new(0, 0, 50) -- detras de la camara

	local groups = { rifle = rifle, bolt = rifle * boltMove, mag = rifle * mag, case = rifle * case,
		left = rifle * left, right = rifle * right }
	for _, piece in ipairs(scene.pieces) do
		piece[1].CFrame = groups[piece[2]] * piece[3]
	end
end

local function hasRifle()
	local character = player.Character
	return character ~= nil and character:FindFirstChild(weapon.ToolName) ~= nil
end

RunService.RenderStepped:Connect(function()
	if not running then
		return
	end
	local now = os.clock()
	local t = math.clamp((now - running.startAt) / running.total, 0, 1)
	if not hasRifle() or t >= 1 then
		running = nil
		scene.gui.Enabled = false
		return
	end
	local presence = bump(0, times.Raised, times.Lower, 1, t)
	scene.shade.BackgroundTransparency = 1 - view.Shade * presence
	scene.fill.Size = UDim2.fromScale(t, 1)
	scene.pill.Text = string.format("RECARGANDO  %.1f s", running.total * (1 - t))
	draw(t, presence)
end)

task.spawn(function()
	local event = remotes:WaitForChild("WeaponState", 30)
	if not event then
		return
	end
	local was = false
	event.OnClientEvent:Connect(function(state)
		if typeof(state) ~= "table" then
			return
		end
		local now = state.reloading == true
		if now and not was then
			scene = scene or buildScene()
			running = { startAt = os.clock(), total = tonumber(state.reloadTime) or Config.Combat.ReloadTime }
			scene.gui.Enabled = true
		elseif not now and running then
			running = nil
			scene.gui.Enabled = false
		end
		was = now
	end)
end)


----------------------------------------------------------------------
-- Vista de los demas: personaje y rifle en el mundo
----------------------------------------------------------------------
local bodyPose = view.Body

-- Gira una articulacion respecto al personaje, no al hueso, encima de la
-- animacion que tenga. El Animator escribe Transform antes de PreSimulation;
-- si no lo ha hecho, se parte de la pose anterior para no acumular giro.
-- Vale para Motor6D y para AnimationConstraint (avatares actuales).
local function turnJoint(joint, degrees, rootRotation)
	local motor = joint and joint.motor
	if not motor or not motor.Parent then
		return
	end
	local base
	if motor:IsA("Motor6D") then
		base = motor.Part0 and motor.Part0.CFrame * motor.C0
	else
		base = motor.Attachment0 and motor.Attachment0.WorldCFrame
	end
	if not base then
		return
	end
	if motor.Transform ~= joint.written then
		joint.pose = motor.Transform
	end
	local toLocal = base.Rotation:Inverse() * rootRotation
	motor.Transform = toLocal * angles(degrees.X, degrees.Y, degrees.Z) * toLocal:Inverse() * joint.pose
	joint.written = motor.Transform
end

local function animateTool(tool)
	local character = tool.Parent
	local owner = character and Players:GetPlayerFromCharacter(character)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local handle = tool:FindFirstChild("Handle")
	local magazine = tool:FindFirstChild("Cargador")
	if owner == player or not root or not handle or not magazine then
		return
	end

	local joints, grip = {}, nil
	for _, item in ipairs(character:GetDescendants()) do
		if item:IsA("Motor6D") or item:IsA("AnimationConstraint") then
			joints[item.Name] = { motor = item, pose = item.Transform }
		elseif item.Name == "RightGrip" and item:IsA("Weld") then
			grip = item
		end
	end
	local gripHome = grip and grip.C0
	local magOffset = handle.CFrame:ToObjectSpace(magazine.CFrame)
	local fake = magazine:Clone()
	fake:ClearAllChildren()
	fake.Anchored = true
	fake.Parent = workspace
	magazine.LocalTransparencyModifier = 1

	local startAt = os.clock()
	local connection
	connection = RunService.PreSimulation:Connect(function()
		local t = (os.clock() - startAt) / Config.Combat.ReloadTime
		if t >= 1 or not CollectionService:HasTag(tool, weapon.ReloadTag) or tool.Parent ~= character then
			connection:Disconnect()
			fake:Destroy()
			magazine.LocalTransparencyModifier = 0
			if grip and grip.Parent then
				grip.C0 = gripHome
			end
			for _, joint in pairs(joints) do
				if joint.written and joint.motor.Transform == joint.written then
					joint.motor.Transform = joint.pose
				end
			end
			return
		end
		local pose = bump(0, times.Raised, times.Lower, 1, t)
		local reach = bump(times.Raised, times.MagOut, times.MagIn, times.MagIn + 0.13, t)
		local drop = smooth(times.MagOut, times.MagGone, t) * (1 - smooth(times.MagBack, times.MagIn, t))
		if grip then
			grip.C0 = gripHome * CFrame.new(bodyPose.GripOffset * pose)
				* angles(bodyPose.GripTurn.X * pose, bodyPose.GripTurn.Y * pose, bodyPose.GripTurn.Z * pose)
		end
		fake.CFrame = handle.CFrame * magOffset * CFrame.new(0, -1.6 * drop, 0) * angles(0, 0, 20 * drop)
		local facing = root.CFrame.Rotation
		for name, degrees in pairs(bodyPose.Arms) do
			turnJoint(joints[name], degrees * pose, facing)
		end
		for name, degrees in pairs(bodyPose.LeftArm) do
			turnJoint(joints[name], degrees * reach, facing)
		end
	end)
end

CollectionService:GetInstanceAddedSignal(weapon.ReloadTag):Connect(animateTool)
