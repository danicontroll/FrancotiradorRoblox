--[[
	TouchControls.luau
	ModuleScript (cliente) que debe vivir en StarterPlayerScripts.

	Lo comun a moviles, tabletas y mando: saber con que se juega, crear los
	botones tactiles, rebajar los efectos (Config.Mobile), nombrar los
	botones del mando y ampliar los textos en un televisor (Config.Gamepad).
	Cada script decide que hace su boton; aqui no hay reglas de juego.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Style = require(ReplicatedStorage:WaitForChild("Style"))
local mobile = Config.Mobile

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local TouchControls = {}


function TouchControls.isTouch()
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end


function TouchControls.isGamepad()
	return UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
end


-- Nombre del boton tal como sale en el mando conectado.
local XBOX = {
	ButtonA = "A", ButtonB = "B", ButtonX = "X", ButtonY = "Y",
	ButtonL1 = "LB", ButtonR1 = "RB", ButtonL2 = "LT", ButtonR2 = "RT",
}
local PLAYSTATION = {
	ButtonA = "Cruz", ButtonB = "Círculo", ButtonX = "Cuadrado", ButtonY = "Triángulo",
	ButtonL1 = "L1", ButtonR1 = "R1", ButtonL2 = "L2", ButtonR2 = "R2",
}
function TouchControls.isPlayStation()
	return UserInputService:GetStringForKeyCode(Enum.KeyCode.ButtonA) == "ButtonCross"
end

function TouchControls.keyName(keyCode)
	local names = if TouchControls.isPlayStation() then PLAYSTATION else XBOX
	return names[keyCode.Name] or keyCode.Name
end


local function isTv()
	return GuiService:IsTenFootInterface()
		or GuiService.ViewportDisplaySize == Enum.DisplaySize.Large
end

-- Parte de la pantalla que hay que dejar libre en cada borde.
function TouchControls.tvMargin()
	return if isTv() then Config.Gamepad.TvMargin else 0
end

-- Amplia los textos de una interfaz en el televisor.
function TouchControls.fitTv(gui)
	local scale = Instance.new("UIScale")
	scale.Parent = gui
	local function refresh()
		scale.Scale = if isTv() then Config.Gamepad.TvScale else 1
	end
	GuiService:GetPropertyChangedSignal("ViewportDisplaySize"):Connect(refresh)
	refresh()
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
	-- Al arrancar, el nombre de los botones llega despues que el mando.
	UserInputService.GamepadConnected:Connect(callback)
	UserInputService.LastInputTypeChanged:Connect(callback)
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
	button.AutoButtonColor = true
	button.Text = text
	button.TextScaled = true -- "RECARGAR" tiene que caber en el circulo
	button.Visible = false
	Style.pill(button, color)

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0.08, 0)
	padding.PaddingRight = UDim.new(0.08, 0)
	padding.Parent = button
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 13
	limit.Parent = button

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
