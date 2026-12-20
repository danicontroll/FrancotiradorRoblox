--[[
	ScoreClient.client.luau
	LocalScript que debe vivir en StarterPlayerScripts.

	Muestra los puntos del jugador y un aviso corto cada vez que gana
	("+100  RELEVO"). Solo dibuja: el servidor (ScoreService) decide y suma.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Style = require(ReplicatedStorage:WaitForChild("Style"))
local TouchControls = require(script.Parent:WaitForChild("TouchControls"))
local score = Config.Score

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local GREEN = Style.GREEN
local FADE_TIME = 0.35


----------------------------------------------------------------------
-- Interfaz
----------------------------------------------------------------------
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "ScoreHUD"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
-- Por encima de la mira (SniperHUD usa 10): el francotirador la lleva
-- siempre puesta y tambien necesita ver sus puntos.
screenGui.DisplayOrder = 11
screenGui.Parent = playerGui
TouchControls.fitTv(screenGui)

local function newLabel(parent, name, textSize, color, font)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Text = ""
	label.TextSize = textSize
	label.TextColor3 = color
	label.FontFace = font
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.TextStrokeTransparency = 0.4
	label.Parent = parent
	return label
end

-- A media altura en el borde izquierdo: arriba va el chat de Roblox y
-- abajo el joystick tactil.
local panel = Instance.new("Frame")
panel.Name = "Puntos"
panel.AnchorPoint = Vector2.new(0, 0.5)
panel.Position = UDim2.new(TouchControls.tvMargin(), 16, 0.5, 0)
panel.Size = UDim2.fromOffset(130, 56)
panel.BackgroundColor3 = Style.INK
panel.BackgroundTransparency = 0.15
panel.BorderSizePixel = 0
panel.Parent = screenGui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 10)
corner.Parent = panel

local titleLabel = newLabel(panel, "Titulo", 12, GREEN, Style.TITLE)
titleLabel.Text = "PUNTOS"
titleLabel.Size = UDim2.new(1, -20, 0, 16)
titleLabel.Position = UDim2.fromOffset(10, 6)
titleLabel.TextXAlignment = Enum.TextXAlignment.Left

local pointsLabel = newLabel(panel, "Valor", 26, Color3.new(1, 1, 1), Style.TITLE)
pointsLabel.Text = "0"
pointsLabel.Size = UDim2.new(1, -20, 0, 28)
pointsLabel.Position = UDim2.fromOffset(10, 22)
pointsLabel.TextXAlignment = Enum.TextXAlignment.Left

-- Explica por que no suben los puntos cuando no hay nadie mas.
local aloneLabel = newLabel(panel, "FaltanRivales", 12, Color3.fromRGB(225, 225, 225), Style.BODY)
aloneLabel.Text = "Espera a un rival para sumar"
aloneLabel.Size = UDim2.fromOffset(200, 16)
aloneLabel.Position = UDim2.new(0, 2, 1, 4)
aloneLabel.TextXAlignment = Enum.TextXAlignment.Left

-- Avisos: centrados, debajo de los textos de rol y de mira.
local noticeList = Instance.new("Frame")
noticeList.Name = "Avisos"
noticeList.AnchorPoint = Vector2.new(0.5, 0)
-- En el telefono, por debajo de los botones de la izquierda.
local noticeY = if UserInputService.TouchEnabled then 138 else 92
noticeList.Position = UDim2.new(0.5, 0, 0, noticeY)
noticeList.Size = UDim2.fromOffset(420, 120)
noticeList.BackgroundTransparency = 1
noticeList.Parent = screenGui

local layout = Instance.new("UIListLayout")
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.Padding = UDim.new(0, 2)
layout.Parent = noticeList


----------------------------------------------------------------------
-- Avisos de puntos
----------------------------------------------------------------------
local noticeCounter = 0
local activeNotices = {}

local function removeNotice(label)
	local index = table.find(activeNotices, label)
	if index then
		table.remove(activeNotices, index)
	end
	label:Destroy()
end

local function showNotice(amount, text)
	if #activeNotices >= score.MaxNotices then
		removeNotice(activeNotices[1])
	end

	noticeCounter += 1
	local label = newLabel(noticeList, "Aviso", 20, GREEN, Style.TITLE)
	label.LayoutOrder = noticeCounter
	label.Size = UDim2.new(1, 0, 0, 26)
	label.Text = string.format("+%d  %s", amount, text)
	table.insert(activeNotices, label)

	task.delay(score.NoticeDuration - FADE_TIME, function()
		if not label.Parent then
			return
		end
		TweenService:Create(label, TweenInfo.new(FADE_TIME), {
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}):Play()
		task.wait(FADE_TIME)
		if label.Parent then
			removeNotice(label)
		end
	end)
end


----------------------------------------------------------------------
-- Conexiones
----------------------------------------------------------------------
local function updateAlone()
	aloneLabel.Visible = #Players:GetPlayers() < score.MinPlayers
end

Players.PlayerAdded:Connect(updateAlone)
Players.PlayerRemoving:Connect(function()
	-- El jugador que sale aun cuenta durante este evento.
	task.defer(updateAlone)
end)
updateAlone()

local remotes = ReplicatedStorage:WaitForChild("SniperRemotes")
remotes:WaitForChild("ScoreNotice").OnClientEvent:Connect(showNotice)

local points = player:WaitForChild("leaderstats"):WaitForChild("Puntos")
local function updatePoints()
	pointsLabel.Text = tostring(points.Value)
end
points.Changed:Connect(updatePoints)
updatePoints()

print("[ScoreClient] Marcador listo (v" .. Config.Version .. ").")
