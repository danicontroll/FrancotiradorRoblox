--[[
	ScoreboardClient.client.luau
	LocalScript que debe vivir en StarterPlayerScripts.

	Escribe los dos tableros de la salida (los paneles los construye
	MapBuilder con el tag "ScoreBoard" y el atributo Tablero):

	  - Partida: mejores de este servidor y quien es el francotirador.
	  - Historico: mejores de siempre (lo publica ScoreStore).

	Se dibujan en cada cliente para poder resaltar la fila propia. Solo
	lee datos del servidor: no puede cambiar ninguna puntuacion.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Style = require(ReplicatedStorage:WaitForChild("Style"))
local boards = Config.Map.Boards
local rowCount = Config.Score.Save.BoardRows

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("SniperRemotes")

local GREEN = Style.GREEN
local WHITE = Color3.fromRGB(240, 240, 240)
local GREY = Color3.fromRGB(170, 176, 186)
local OWN_COLOR = Style.DARK_GREEN

local PADDING = 24
local TITLE_HEIGHT = 84
local SUBTITLE_HEIGHT = 50
local OWN_HEIGHT = 72

local RANKING_MESSAGES = {
	cargando = "Cargando...",
	desactivado = "Se activa al publicar el juego en Roblox",
	error = "Ranking no disponible por ahora",
}


----------------------------------------------------------------------
-- Construccion de un tablero
----------------------------------------------------------------------
local function newLabel(parent, name, size, position, textSize, color, align)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Size = size
	label.Position = position
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Text = ""
	label.TextSize = textSize
	label.TextColor3 = color
	label.FontFace = Style.TITLE
	label.TextXAlignment = align
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Parent = parent
	return label
end

local function createBoard(kind, titleText)
	local pixels = boards.PixelsPerStud
	local width = boards.Size.X * pixels
	local height = boards.Size.Y * pixels
	local innerWidth = width - PADDING * 2

	local gui = Instance.new("SurfaceGui")
	gui.Name = "Tablero" .. kind
	gui.ResetOnSpawn = false
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = pixels
	gui.LightInfluence = 0
	gui.Parent = playerGui

	local background = Instance.new("Frame")
	background.Name = "Fondo"
	background.Size = UDim2.fromScale(1, 1)
	background.BackgroundColor3 = Style.INK
	background.BorderSizePixel = 0
	background.Parent = gui

	local center = Enum.TextXAlignment.Center
	local title = newLabel(
		background, "Titulo",
		UDim2.fromOffset(innerWidth, TITLE_HEIGHT), UDim2.fromOffset(PADDING, 8),
		60, GREEN, center
	)
	title.Text = titleText

	local subtitle = newLabel(
		background, "Subtitulo",
		UDim2.fromOffset(innerWidth, SUBTITLE_HEIGHT), UDim2.fromOffset(PADDING, 8 + TITLE_HEIGHT),
		42, GREY, center
	)

	local rowsTop = 8 + TITLE_HEIGHT + SUBTITLE_HEIGHT + 8
	local ownTop = height - OWN_HEIGHT - 12
	local rowHeight = (ownTop - 8 - rowsTop) / rowCount

	local rows = {}
	for index = 1, rowCount do
		local row = Instance.new("Frame")
		row.Name = "Fila" .. index
		row.Size = UDim2.fromOffset(innerWidth, rowHeight - 4)
		row.Position = UDim2.fromOffset(PADDING, rowsTop + (index - 1) * rowHeight)
		row.BackgroundColor3 = OWN_COLOR
		row.BackgroundTransparency = 1
		row.BorderSizePixel = 0
		row.Parent = background

		local color = WHITE
		if index == 1 then
			color = GREEN
		end
		table.insert(rows, {
			frame = row,
			rank = newLabel(
				row, "Puesto", UDim2.new(0, 80, 1, 0), UDim2.fromOffset(8, 0),
				50, color, Enum.TextXAlignment.Left
			),
			name = newLabel(
				row, "Nombre", UDim2.new(1, -330, 1, 0), UDim2.fromOffset(96, 0),
				50, color, Enum.TextXAlignment.Left
			),
			points = newLabel(
				row, "Puntos", UDim2.new(0, 220, 1, 0), UDim2.new(1, -228, 0, 0),
				50, color, Enum.TextXAlignment.Right
			),
		})
	end

	local message = newLabel(
		background, "Mensaje",
		UDim2.fromOffset(innerWidth, 160), UDim2.fromOffset(PADDING, rowsTop + 120),
		52, GREY, center
	)
	message.TextWrapped = true

	local own = newLabel(
		background, "Tu",
		UDim2.fromOffset(innerWidth, OWN_HEIGHT), UDim2.fromOffset(PADDING, ownTop),
		52, WHITE, center
	)
	own.BackgroundColor3 = OWN_COLOR
	own.BackgroundTransparency = 0.35

	return {
		gui = gui,
		subtitle = subtitle,
		rows = rows,
		message = message,
		own = own,
	}
end

-- list: { id, name, points } ya ordenada de mayor a menor.
local function drawRows(board, list)
	for index, row in ipairs(board.rows) do
		local item = list[index]
		if item then
			row.rank.Text = index .. "."
			row.name.Text = item.name
			row.points.Text = tostring(item.points)
		else
			row.rank.Text = ""
			row.name.Text = ""
			row.points.Text = ""
		end
		local isOwn = item ~= nil and item.id == player.UserId
		row.frame.BackgroundTransparency = isOwn and 0.35 or 1
	end
end


----------------------------------------------------------------------
-- Tablero de la partida
----------------------------------------------------------------------
local matchBoard = createBoard("Partida", "PUNTOS DE LA PARTIDA")

local function updateMatch()
	local list = {}
	for _, other in ipairs(Players:GetPlayers()) do
		local stats = other:FindFirstChild("leaderstats")
		local points = stats and stats:FindFirstChild("Puntos")
		if points then
			table.insert(list, { id = other.UserId, name = other.DisplayName, points = points.Value })
		end
	end
	table.sort(list, function(a, b)
		if a.points ~= b.points then
			return a.points > b.points
		end
		return a.id < b.id
	end)
	drawRows(matchBoard, list)

	local sniperId = remotes:GetAttribute("FrancotiradorId")
	local sniper = sniperId and Players:GetPlayerByUserId(sniperId)
	if sniper then
		matchBoard.subtitle.Text = "Francotirador: " .. sniper.DisplayName
	else
		matchBoard.subtitle.Text = "Puesto libre: sube y toma la franco"
	end

	matchBoard.own.Text = ""
	for index, item in ipairs(list) do
		if item.id == player.UserId then
			matchBoard.own.Text = string.format("TU: puesto %d  -  %d pts", index, item.points)
		end
	end
end


----------------------------------------------------------------------
-- Tablero historico
----------------------------------------------------------------------
local historyBoard = createBoard("Historico", "MEJORES DE SIEMPRE")
local lastRanking = nil

local function updateHistory()
	local state = remotes:GetAttribute("RankingEstado") or "cargando"
	local ranking = remotes:GetAttribute("RankingDatos")
	if ranking and ranking ~= lastRanking then
		lastRanking = ranking
		local list = HttpService:JSONDecode(ranking)
		drawRows(historyBoard, list)
		historyBoard.message.Text = ""
		if #list == 0 then
			historyBoard.message.Text = "Todavia no hay puntuaciones"
		end
	elseif not ranking then
		historyBoard.message.Text = RANKING_MESSAGES[state] or ""
	end

	historyBoard.subtitle.Text = "Suma de todas tus partidas"
	local total = player:GetAttribute("PuntosTotales")
	local rank = player:GetAttribute("PuestoHistorico")
	historyBoard.own.Visible = total ~= nil
	if total and rank then
		historyBoard.own.Text = string.format("TU: puesto %d  -  %d pts", rank, total)
	elseif total then
		historyBoard.own.Text = string.format("TU: %d pts", total)
	end
end


----------------------------------------------------------------------
-- Conexion con los paneles del mapa
----------------------------------------------------------------------
local guiByKind = {
	Partida = matchBoard.gui,
	Historico = historyBoard.gui,
}

local function attach(part)
	local gui = guiByKind[part:GetAttribute("Tablero")]
	if gui then
		gui.Adornee = part
	end
end

CollectionService:GetInstanceAddedSignal("ScoreBoard"):Connect(attach)
for _, part in ipairs(CollectionService:GetTagged("ScoreBoard")) do
	attach(part)
end

print("[ScoreboardClient] Tableros listos (v" .. Config.Version .. ").")

while true do
	updateMatch()
	updateHistory()
	task.wait(boards.UpdateInterval)
end
