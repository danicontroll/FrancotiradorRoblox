--[[
	InstructionsClient.client.luau
	LocalScript que debe vivir en StarterPlayerScripts.

	Explica el juego en el centro de la pantalla al entrar en la partida.
	Se cierra con el boton, con Intro, con A o B del mando, al echar a correr
	o pasado Config.Instructions.MaxTime. El boton "?", la tecla H o la
	cruceta hacia arriba la reabren.

	Mientras se lee la primera vez, el servidor mantiene el escudo de salida
	(SpawnProtection): aqui solo se avisa de que se cerro.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Style = require(ReplicatedStorage:WaitForChild("Style"))
local settings = Config.Instructions
if not settings.Enabled then
	return
end

local TouchControls = require(script.Parent:WaitForChild("TouchControls"))
local PadIcons = require(script.Parent:WaitForChild("PadIcons"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")


local WHITE = Color3.fromRGB(240, 240, 240)
local GREY = Color3.fromRGB(70, 70, 66) -- sobre papel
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
	label.FontFace = font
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
panel.BackgroundColor3 = Style.PAPER
panel.BackgroundTransparency = 0.02
panel.Active = true -- un clic en el panel no dispara
panel.Visible = false
panel.Parent = gui
addCorner(panel, 14)

local stroke = Instance.new("UIStroke")
stroke.Color = Style.INK
stroke.Thickness = 4
stroke.Parent = panel

local panelScale = Instance.new("UIScale")
panelScale.Parent = panel

local title = newLabel(
	panel, "CÓMO SE JUEGA", 30, Style.INK, Style.TITLE,
	UDim2.fromOffset(20, 12), UDim2.new(1, -40, 0, 28)
)
title.TextXAlignment = Enum.TextXAlignment.Center

local goal = newLabel(
	panel, "Llega a la torre y quédate con el puesto de francotirador.",
	16, Style.INK, Style.BODY,
	UDim2.fromOffset(20, 44), UDim2.new(1, -40, 0, 20)
)
goal.TextXAlignment = Enum.TextXAlignment.Center

local function newCard(x, heading, color, lines)
	local card = Instance.new("Frame")
	card.Name = heading
	card.Position = UDim2.fromOffset(x, 72)
	card.Size = UDim2.fromOffset(304, 192)
	card.BackgroundColor3 = Style.INK
	card.BorderSizePixel = 0
	card.Parent = panel
	addCorner(card, 10)

	newLabel(
		card, heading, 16, color, Style.TITLE,
		UDim2.fromOffset(12, 9), UDim2.new(1, -24, 0, 18)
	)
	newLabel(
		card, "•  " .. table.concat(lines, "\n•  "), 14, WHITE, Style.BODY,
		UDim2.fromOffset(12, 32), UDim2.new(1, -24, 0, 112)
	)
	-- Controles: cambian segun se juegue con teclado o con el dedo.
	return newLabel(
		card, "", 13, color, Style.TITLE,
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
	13, GREY, Style.BODY,
	UDim2.fromOffset(18, 272), UDim2.new(1, -36, 0, 18)
)
pointsText.TextXAlignment = Enum.TextXAlignment.Center

local vhsText = newLabel(
	panel, "", 13, GREY, Style.BODY,
	UDim2.fromOffset(18, 291), UDim2.new(1, -36, 0, 18)
)
vhsText.TextXAlignment = Enum.TextXAlignment.Center
vhsText.Visible = Config.Vhs.Enabled

local playButton = Instance.new("TextButton")
playButton.Name = "Jugar"
playButton.AnchorPoint = Vector2.new(0.5, 1)
playButton.Position = UDim2.new(0.5, 0, 1, -12)
playButton.Size = UDim2.fromOffset(240, 44)

playButton.Text = "¡A JUGAR!"
playButton.TextSize = 20
playButton.Parent = panel
Style.pill(playButton)
Style.burst(playButton)

-- En su propia interfaz: en el televisor crece con los demas botones.
local helpGui = Instance.new("ScreenGui")
helpGui.Name = "AyudaBoton"
helpGui.ResetOnSpawn = false
helpGui.IgnoreGuiInset = true
helpGui.DisplayOrder = 20
helpGui.Parent = playerGui
TouchControls.fitTv(helpGui)

-- Justo encima del panel de puntos (ScoreClient).
local helpButton = Instance.new("TextButton")
helpButton.Name = "Ayuda"
helpButton.AnchorPoint = Vector2.new(0, 1)
helpButton.Position = UDim2.new(TouchControls.tvMargin(), 16, 0.5, -36)
helpButton.Size = UDim2.fromOffset(40, 40)

helpButton.Text = "?"
helpButton.TextSize = 22
helpButton.Parent = helpGui
Style.pill(helpButton)


-- Con mando, los controles se dibujan con los botones del que este conectado.
local padRows = {}
local drawnPad = nil

local function refreshPad()
	local pad = nil
	if TouchControls.isGamepad() then
		pad = if TouchControls.isPlayStation() then "PlayStation" else "Xbox"
	end
	if pad == drawnPad then
		return
	end
	drawnPad = pad
	for _, item in ipairs(padRows) do
		item:Destroy()
	end
	table.clear(padRows)
	if not pad then
		return
	end

	local keys = Config.Gamepad.Keys
	local function cardRow(label, y, items)
		table.insert(padRows, PadIcons.row(label.Parent, items, {
			Position = UDim2.fromOffset(12, y), Size = UDim2.new(1, -24, 0, 26), Gap = 14,
			IconSize = 24, TextSize = 13, Color = label.TextColor3, Font = Style.TITLE,
		}))
	end
	cardRow(runnerControls, 128, {
		{ keys = { Enum.KeyCode.Thumbstick1 }, text = "Moverte" },
		{ keys = { keys.Accept }, text = "Saltar" },
	})
	cardRow(runnerControls, 158, {
		{ keys = { keys.Grab }, text = "Coger o soltar una cobertura" },
	})
	cardRow(sniperControls, 128, {
		{ keys = { Enum.KeyCode.Thumbstick2 }, text = "Apuntar" },
		{ keys = { keys.Fire }, text = "Disparar" },
	})
	cardRow(sniperControls, 158, {
		{ keys = { keys.ScopePrevious, keys.ScopeNext }, text = "Cambiar mira" },
		{ keys = { keys.Reload }, text = "Recargar" },
	})
	table.insert(padRows, PadIcons.row(panel, {
		{ keys = { keys.Help }, text = "Esta ayuda" },
		{ keys = { keys.Vhs }, text = "Efecto de cinta" },
		{ keys = { keys.Music }, text = "Música" },
	}, {
		Position = UDim2.fromOffset(18, 290), Size = UDim2.new(1, -36, 0, 20), Gap = 22,
		Align = Enum.HorizontalAlignment.Center,
		IconSize = 18, TextSize = 13, Color = GREY, Font = Style.BODY,
	}))
	-- Por encima del boton, que ya va sobre su estallido.
	local accept = PadIcons.draw(playButton, keys.Accept, 28, playButton.ZIndex + 1)
	accept.AnchorPoint = Vector2.new(1, 0.5)
	accept.Position = UDim2.new(1, -24, 0.5, 0)
	table.insert(padRows, accept)
end

local function refreshControls()
	refreshPad()
	if TouchControls.isTouch() then
		playButton.Text = "¡A JUGAR!"
		runnerControls.Text = "Joystick: moverte  ·  Flecha: saltar\nAGARRAR: llevarte una cobertura"
		sniperControls.Text = "Desliza el dedo: apuntar\nBotones: DISPARAR, MIRA y RECARGAR"
		vhsText.Text = "¿Te molesta el efecto de cinta? Quítalo con el botón VHS"
	elseif TouchControls.isGamepad() then
		playButton.Text = "¡A JUGAR!"
		runnerControls.Text = ""
		sniperControls.Text = ""
		vhsText.Text = ""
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
			refreshPad() -- el mando puede identificarse despues de abrir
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
	local keys = Config.Gamepad.Keys
	-- Antes de mirar "processed": Roblox ya usa ese boton para saltar.
	if (input.KeyCode == keys.Accept or input.KeyCode == keys.Back)
		and not GuiService.MenuIsOpen
	then
		close()
		return
	end
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.H or input.KeyCode == keys.Help then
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
