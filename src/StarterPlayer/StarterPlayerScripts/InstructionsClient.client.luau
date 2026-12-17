--[[
	InstructionsClient.client.luau
	LocalScript que debe vivir en StarterPlayerScripts.

	Explica el juego en el centro de la pantalla al entrar en la partida.
	Se cierra con el boton, con Intro, al echar a correr o pasado
	Config.Instructions.MaxTime. El boton "?" (o la tecla H) la reabre.

	Mientras se lee la primera vez, el servidor mantiene el escudo de salida
	(SpawnProtection): aqui solo se avisa de que se cerro.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local settings = Config.Instructions
if not settings.Enabled then
	return
end

local TouchControls = require(script.Parent:WaitForChild("TouchControls"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local GOLD = Color3.fromRGB(255, 214, 110)
local WHITE = Color3.fromRGB(240, 240, 240)
local GREY = Color3.fromRGB(190, 196, 205)
local BLUE = Color3.fromRGB(120, 200, 255)
local RED = Color3.fromRGB(255, 120, 105)

-- Medidas del panel sin escalar; despues se ajusta a cada pantalla.
local PANEL_SIZE = Vector2.new(660, 374)


----------------------------------------------------------------------
-- Interfaz
----------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "InstruccionesHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 20
gui.Parent = playerGui

local function addCorner(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function newLabel(parent, text, textSize, color, font, position, size)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextSize = textSize
	label.TextColor3 = color
	label.Font = font
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.Position = position
	label.Size = size
	label.Parent = parent
	return label
end

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(PANEL_SIZE.X, PANEL_SIZE.Y)
panel.BackgroundColor3 = Color3.fromRGB(12, 15, 20)
panel.BackgroundTransparency = 0.08
panel.Active = true -- un clic en el panel no dispara
panel.Visible = false
panel.Parent = gui
addCorner(panel, 14)

local stroke = Instance.new("UIStroke")
stroke.Color = GOLD
stroke.Transparency = 0.5
stroke.Parent = panel

local panelScale = Instance.new("UIScale")
panelScale.Parent = panel

local title = newLabel(
	panel, "CÓMO SE JUEGA", 24, GOLD, Enum.Font.GothamBold,
	UDim2.fromOffset(20, 12), UDim2.new(1, -40, 0, 28)
)
title.TextXAlignment = Enum.TextXAlignment.Center

local goal = newLabel(
	panel, "Llega a la torre y quédate con el puesto de francotirador.",
	16, WHITE, Enum.Font.GothamMedium,
	UDim2.fromOffset(20, 42), UDim2.new(1, -40, 0, 20)
)
goal.TextXAlignment = Enum.TextXAlignment.Center

local function newCard(x, heading, color, lines)
	local card = Instance.new("Frame")
	card.Name = heading
	card.Position = UDim2.fromOffset(x, 72)
	card.Size = UDim2.fromOffset(304, 192)
	card.BackgroundColor3 = Color3.fromRGB(28, 33, 42)
	card.BorderSizePixel = 0
	card.Parent = panel
	addCorner(card, 10)

	newLabel(
		card, heading, 16, color, Enum.Font.GothamBold,
		UDim2.fromOffset(12, 9), UDim2.new(1, -24, 0, 18)
	)
	newLabel(
		card, "•  " .. table.concat(lines, "\n•  "), 15, WHITE, Enum.Font.GothamMedium,
		UDim2.fromOffset(12, 32), UDim2.new(1, -24, 0, 112)
	)
	-- Controles: cambian segun se juegue con teclado o con el dedo.
	return newLabel(
		card, "", 14, color, Enum.Font.GothamBold,
		UDim2.fromOffset(12, 148), UDim2.new(1, -24, 0, 40)
	)
end

local runnerControls = newCard(18, "SI CORRES", BLUE, {
	"Corre por la pista hasta la torre del fondo.",
	"Cúbrete: un solo disparo te elimina.",
	"Rodea las minas rojas.",
	"Toca al francotirador para quitarle el puesto.",
})

local sniperControls = newCard(338, "SI ERES FRANCOTIRADOR", RED, {
	"Elimina corredores o revienta minas a su lado.",
	"No puedes salir de la torre.",
	"Si te tocan, vuelves a la salida.",
})

local score = Config.Score
local pointsText = newLabel(
	panel,
	string.format(
		"Puntos: +%d por cada tramo  ·  +%d por quitar el puesto  ·  de +%d en adelante por eliminar",
		score.StepPoints, score.ReliefPoints, score.KillPoints
	),
	13, GREY, Enum.Font.Gotham,
	UDim2.fromOffset(18, 272), UDim2.new(1, -36, 0, 18)
)
pointsText.TextXAlignment = Enum.TextXAlignment.Center

local vhsText = newLabel(
	panel, "", 13, GREY, Enum.Font.Gotham,
	UDim2.fromOffset(18, 291), UDim2.new(1, -36, 0, 18)
)
vhsText.TextXAlignment = Enum.TextXAlignment.Center
vhsText.Visible = Config.Vhs.Enabled

local playButton = Instance.new("TextButton")
playButton.Name = "Jugar"
playButton.AnchorPoint = Vector2.new(0.5, 1)
playButton.Position = UDim2.new(0.5, 0, 1, -12)
playButton.Size = UDim2.fromOffset(240, 44)
playButton.BackgroundColor3 = Color3.fromRGB(46, 160, 90)
playButton.Text = "¡A JUGAR!"
playButton.TextSize = 20
playButton.TextColor3 = Color3.new(1, 1, 1)
playButton.Font = Enum.Font.GothamBold
playButton.Parent = panel
addCorner(playButton, 10)

-- Justo encima del panel de puntos (ScoreClient).
local helpButton = Instance.new("TextButton")
helpButton.Name = "Ayuda"
helpButton.AnchorPoint = Vector2.new(0, 1)
helpButton.Position = UDim2.new(0, 16, 0.5, -36)
helpButton.Size = UDim2.fromOffset(40, 40)
helpButton.BackgroundColor3 = Color3.fromRGB(10, 12, 16)
helpButton.BackgroundTransparency = 0.3
helpButton.Text = "?"
helpButton.TextSize = 22
helpButton.TextColor3 = GOLD
helpButton.Font = Enum.Font.GothamBold
helpButton.Parent = gui
addCorner(helpButton, 20)


local function refreshControls()
	if TouchControls.isTouch() then
		playButton.Text = "¡A JUGAR!"
		runnerControls.Text = "Joystick: moverte  ·  Flecha: saltar\nAGARRAR: llevarte una cobertura"
		sniperControls.Text = "Desliza el dedo: apuntar\nBotones: DISPARAR, MIRA y RECARGAR"
		vhsText.Text = "¿Te molesta el efecto de cinta? Quítalo con el botón VHS"
	else
		playButton.Text = "¡A JUGAR!  (Intro)"
		runnerControls.Text = "WASD: moverte  ·  Espacio: saltar\nMantén E: arrastrar una cobertura"
		sniperControls.Text = "Ratón: apuntar  ·  Clic: disparar\nRueda o T: cambiar mira  ·  R: recargar"
		vhsText.Text = "¿Te molesta el efecto de cinta? Quítalo con el botón VHS o la tecla V"
	end
end

local function refreshScale()
	local size = gui.AbsoluteSize
	local fit = math.min(size.X / (PANEL_SIZE.X + 40), size.Y / (PANEL_SIZE.Y + 30))
	panelScale.Scale = math.clamp(fit, 0.4, settings.MaxScale)
end

TouchControls.onChanged(refreshControls)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refreshScale)
refreshControls()
refreshScale()


----------------------------------------------------------------------
-- Abrir y cerrar
----------------------------------------------------------------------
local remotes = ReplicatedStorage:WaitForChild("SniperRemotes")
local ClosedEvent = remotes:WaitForChild(settings.ClosedRemote)

local firstRead = true
local openToken = 0

local function close()
	if not panel.Visible then
		return
	end
	openToken += 1
	panel.Visible = false
	helpButton.Visible = true
	if firstRead then
		firstRead = false
		ClosedEvent:FireServer()
	end
end

local function getPosition()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and root.Position
end

local function open()
	openToken += 1
	local token = openToken
	panel.Visible = true
	helpButton.Visible = false

	-- Quien echa a correr ya no esta leyendo: no se le tapa la vista.
	task.spawn(function()
		local startedAt = os.clock()
		local origin = getPosition()
		while token == openToken do
			task.wait(0.2)
			local position = getPosition()
			origin = origin or position
			if os.clock() - startedAt > settings.MaxTime
				or (position and (position - origin).Magnitude > settings.CloseDistance)
			then
				if token == openToken then
					close()
				end
				return
			end
		end
	end)
end

local function toggle()
	if panel.Visible then
		close()
	else
		open()
	end
end

-- Con la mira puesta Roblox deja el raton fijo en el centro y no se llega
-- al boton: vale un clic en cualquier parte del panel.
panel.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		and player.CameraMode == Enum.CameraMode.LockFirstPerson
	then
		close()
	end
end)

playButton.Activated:Connect(close)
helpButton.Activated:Connect(toggle)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.H then
		toggle()
	elseif input.KeyCode == Enum.KeyCode.Return then
		close()
	end
end)

if not player.Character then
	player.CharacterAdded:Wait()
end
open()

print("[InstructionsClient] Instrucciones listas (v" .. Config.Version .. ").")
