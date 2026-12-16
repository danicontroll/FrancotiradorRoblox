--[[
	TouchControls.luau
	ModuleScript (cliente) que debe vivir en StarterPlayerScripts.

	Lo comun a moviles y tabletas: saber si se juega con el dedo, crear los
	botones tactiles y rebajar los efectos (Config.Mobile). Cada script
	decide que hace su boton y cuando se ve; aqui no hay reglas de juego.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local mobile = Config.Mobile

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local TouchControls = {}


function TouchControls.isTouch()
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end


-- Cantidad de un efecto visual: completa en PC, rebajada en movil.
function TouchControls.effectCount(count)
	if not TouchControls.isTouch() then
		return count
	end
	return math.max(1, math.floor(count * mobile.EffectsScale))
end


function TouchControls.onChanged(callback)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(callback)
end


-- En movil Roblox salta solo al tocar un obstaculo: al rozar la barandilla
-- el personaje la saltaba y caia al vacio.
local function disableAutoJump(character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid then
		humanoid.AutoJumpEnabled = false
	end
end

player.AutoJumpEnabled = false
player.CharacterAdded:Connect(disableAutoJump)
if player.Character then
	task.spawn(disableAutoJump, player.Character)
end


-- La pista es larga y estrecha: en vertical no se veria casi nada.
playerGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor


----------------------------------------------------------------------
-- Botones
----------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "TouchHUD"
gui.ResetOnSpawn = false
-- Fuera de la muesca y de las esquinas redondeadas.
gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
gui.DisplayOrder = 12 -- por encima de la mira (10) y de los puntos (11)
gui.Parent = playerGui

local scale = Instance.new("UIScale")
scale.Parent = gui

local function refresh()
	gui.Enabled = TouchControls.isTouch()
	-- El mismo limite que usa Roblox para su boton de saltar.
	local size = gui.AbsoluteSize
	local isTablet = math.min(size.X, size.Y) > 500
	scale.Scale = if isTablet then mobile.TabletScale else 1
end

TouchControls.onChanged(refresh)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh)
refresh()


-- right y bottom: distancia a la esquina inferior derecha. Responde al
-- apoyar el dedo, sin esperar a levantarlo.
function TouchControls.addButton(name, text, size, right, bottom, color, onPress)
	local button = Instance.new("TextButton")
	button.Name = name
	button.AnchorPoint = Vector2.new(1, 1)
	button.Position = UDim2.new(1, -right, 1, -bottom)
	button.Size = UDim2.fromOffset(size, size)
	button.BackgroundColor3 = color
	button.BackgroundTransparency = 0.35
	button.AutoButtonColor = true
	button.Text = text
	button.TextColor3 = Color3.new(1, 1, 1)
	button.TextSize = 11
	button.Font = Enum.Font.GothamBold
	button.TextStrokeTransparency = 0.6
	button.Visible = false

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = button

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Transparency = 0.5
	stroke.Thickness = 2
	stroke.Parent = button

	button.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			onPress()
		end
	end)

	button.Parent = gui
	return button
end


return TouchControls
