--[[
	VhsClient.client.luau
	LocalScript que debe vivir en StarterPlayerScripts. Sistema reutilizable:
	no depende de las reglas de este juego (ver el README, ficha VHS-001).

	Capa de cinta VHS: lineas de barrido, bordes con color corrido, ruido de
	cinta y una banda de seguimiento. Va POR DEBAJO del resto de la
	interfaz, asi que nunca tapa la mira, los avisos ni las instrucciones.

	El boton "VHS" (o la tecla V) cambia entre Completo, Suave y Apagado.
	Con zoom se quita el ruido, para no confundirlo con un corredor, y con
	"reducir movimiento" de Roblox no se mueve nada.
]]

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local vhs = Config.Vhs
if not vhs.Enabled then
	return
end
local TouchControls = require(script.Parent:WaitForChild("TouchControls"))

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local rng = Random.new()

local LEVELS = { "Completo", "Suave", "Apagado" }
local level = if TouchControls.isTouch() then vhs.TouchLevel else vhs.StartLevel


----------------------------------------------------------------------
-- Interfaz
----------------------------------------------------------------------
local function newGui(name, order)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.DisplayOrder = order
	gui.Parent = playerGui
	return gui
end

local overlay = newGui("VhsCapa", -10)

local function frame(parent, name, size, position, color, transparency)
	local item = Instance.new("Frame")
	item.Name = name
	item.Size = size
	item.Position = position
	item.BackgroundColor3 = color
	item.BackgroundTransparency = transparency
	item.BorderSizePixel = 0
	item.Active = false
	item.Parent = parent
	return item
end

-- Franja que se desvanece desde un borde de la pantalla.
local function fade(name, size, position, color, strength, rotation)
	local item = frame(overlay, name, size, position, color, 0)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = rotation
	gradient.Transparency = NumberSequence.new(1 - strength, 1)
	gradient.Parent = item
end

local BLACK = Color3.new(0, 0, 0)
fade("SombraArriba", UDim2.fromScale(1, 0.2), UDim2.fromScale(0, 0), BLACK, vhs.Vignette, 90)
fade("SombraAbajo", UDim2.fromScale(1, 0.2), UDim2.fromScale(0, 0.8), BLACK, vhs.Vignette, 270)
fade("BordeRojo", UDim2.fromScale(0.06, 1), UDim2.fromScale(0, 0), vhs.LeftColor, vhs.Fringe, 0)
fade("BordeCian", UDim2.fromScale(0.06, 1), UDim2.fromScale(0.94, 0), vhs.RightColor, vhs.Fringe, 180)

local lines = frame(overlay, "Lineas", UDim2.fromScale(1, 1), UDim2.new(), BLACK, 1)
local function buildLines()
	lines:ClearAllChildren()
	local height = overlay.AbsoluteSize.Y
	local spacing = math.max(vhs.LineSpacing, height / vhs.MaxLines)
	for y = 0, height, spacing do
		frame(lines, "L", UDim2.new(1, 0, 0, math.max(1, spacing * 0.4)),
			UDim2.fromOffset(0, math.floor(y)), BLACK, 1 - vhs.LineStrength)
	end
end

local band = frame(overlay, "Seguimiento", UDim2.fromScale(1, 0.09), UDim2.fromScale(0, -0.2),
	Color3.new(1, 1, 1), 0)
local bandGradient = Instance.new("UIGradient")
bandGradient.Rotation = 90
bandGradient.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.7, 1 - vhs.BandStrength),
	NumberSequenceKeypoint.new(1, 1),
})
bandGradient.Parent = band

local noise = {}
for index = 1, vhs.NoiseCount do
	noise[index] = frame(overlay, "Ruido", UDim2.new(), UDim2.new(), Color3.new(1, 1, 1), 1)
end

local tape = Instance.new("TextLabel")
tape.Name = "Cinta"
tape.BackgroundTransparency = 1
tape.AnchorPoint = Vector2.new(0, 1)
tape.Position = UDim2.new(0, 22, 1, -20)
tape.Size = UDim2.fromOffset(220, 22)
tape.Font = Enum.Font.Code
tape.TextSize = 20
tape.TextXAlignment = Enum.TextXAlignment.Left
tape.TextColor3 = Color3.fromRGB(230, 235, 240)
tape.TextTransparency = 0.35
tape.Parent = overlay

local bloom = Instance.new("BloomEffect")
bloom.Name = "VhsBrillo"
bloom.Intensity = vhs.Bloom
bloom.Size = 18
bloom.Threshold = 1.2
bloom.Parent = Lighting


----------------------------------------------------------------------
-- Nivel
----------------------------------------------------------------------
local controls = newGui("VhsBoton", 19)
-- Los mismos margenes que el boton "?" de las instrucciones, para ir al lado.
controls.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets

local button = Instance.new("TextButton")
button.Name = "Vhs"
button.AnchorPoint = Vector2.new(0, 1)
button.Position = UDim2.new(0, 64, 0.5, -36)
button.Size = UDim2.fromOffset(112, 40)
button.BackgroundColor3 = Color3.fromRGB(10, 12, 16)
button.BackgroundTransparency = 0.3
button.TextColor3 = Color3.fromRGB(205, 196, 225)
button.TextSize = 13
button.Font = Enum.Font.GothamBold
button.Parent = controls
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 20)
corner.Parent = button

local moving = false
local function refresh()
	overlay.Enabled = level < 3
	bloom.Enabled = level == 1
	lines.Visible = level < 3
	moving = level == 1 and not GuiService.ReducedMotionEnabled
	tape.Visible = level == 1 and not TouchControls.isTouch()
	if not moving then
		band.Position = UDim2.fromScale(0, -0.2)
		for _, item in ipairs(noise) do
			item.BackgroundTransparency = 1
		end
	end
	button.Text = "VHS: " .. string.lower(LEVELS[level])
end

local function nextLevel()
	level = level % #LEVELS + 1
	refresh()
end

button.Activated:Connect(nextLevel)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.V then
		nextLevel()
	end
end)
GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(refresh)
overlay:GetPropertyChangedSignal("AbsoluteSize"):Connect(buildLines)
buildLines()
refresh()


----------------------------------------------------------------------
-- Movimiento de la cinta
----------------------------------------------------------------------
local started = os.clock()
local nextNoise = 0
RunService.Heartbeat:Connect(function()
	if not moving then
		return
	end
	local now = os.clock()
	local camera = workspace.CurrentCamera
	local zoomed = camera ~= nil and camera.FieldOfView < vhs.CleanBelowFov

	-- La banda baja despacio y descansa hasta la siguiente pasada.
	local pass = ((now - started) % vhs.BandInterval) / vhs.BandTime
	band.Position = UDim2.fromScale(0, if pass < 1 and not zoomed then pass * 1.3 - 0.15 else -0.2)

	if now < nextNoise then
		return
	end
	nextNoise = now + 1 / vhs.NoiseRate
	for _, item in ipairs(noise) do
		local shown = not zoomed and rng:NextNumber() < vhs.NoiseChance
		item.BackgroundTransparency = if shown then 1 - vhs.NoiseStrength * rng:NextNumber(0.4, 1) else 1
		if shown then
			item.Size = UDim2.new(rng:NextNumber(0.01, 0.07), 0, 0, rng:NextInteger(1, 2))
			item.Position = UDim2.fromScale(rng:NextNumber(), rng:NextNumber())
		end
	end

	local seconds = math.floor(now - started)
	tape.Text = string.format("PLAY  SP %d:%02d:%02d",
		seconds // 3600, seconds // 60 % 60, seconds % 60)
end)
