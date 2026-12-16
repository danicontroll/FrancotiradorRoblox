--[[
	ScoreService.luau
	ModuleScript (servidor) que debe vivir en ServerScriptService.

	Lleva los puntos de la partida. Todos los valores estan en Config.Score.

	  - Corredor: cada tramo de pista alcanzado (una vez por vida), quitar
	    el puesto al francotirador u ocuparlo vacio.
	  - Francotirador: eliminar corredores (mas puntos cuanto mas habian
	    avanzado), extra si fue con una mina y extra por rachas.

	Los demas servicios del servidor avisan de lo ocurrido (setSniper,
	addPostTaken, addElimination). El cliente no puede pedir puntos: solo
	recibe el aviso ScoreNotice y lee leaderstats.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local ScoreStore = require(script.Parent:WaitForChild("ScoreStore"))
local MatchStats = require(script.Parent:WaitForChild("MatchStats"))

local score = Config.Score
local trackLength = Config.Map.TrackLength

local REMOTES_NAME = "SniperRemotes"

local ScoreService = {}

-- Por jugador: valores de leaderstats, avance de la vida actual y racha.
local records = {}
local sniper = nil


----------------------------------------------------------------------
-- Aviso al cliente
----------------------------------------------------------------------
local remotes = ReplicatedStorage:FindFirstChild(REMOTES_NAME)
if not remotes then
	remotes = Instance.new("Folder")
	remotes.Name = REMOTES_NAME
	remotes.Parent = ReplicatedStorage
end

local NoticeEvent = remotes:FindFirstChild("ScoreNotice")
if not NoticeEvent then
	NoticeEvent = Instance.new("RemoteEvent")
	NoticeEvent.Name = "ScoreNotice"
	NoticeEvent.Parent = remotes
end


----------------------------------------------------------------------
-- Suma de puntos
----------------------------------------------------------------------
local function award(player, roleName, amount, text)
	local record = records[player]
	-- Sin rivales no hay partida: correr solo no da puntos.
	if not record or amount <= 0 or #Players:GetPlayers() < score.MinPlayers then
		return
	end
	record.points.Value += amount
	ScoreStore.add(player, amount)
	MatchStats.addPoints(roleName, amount)
	NoticeEvent:FireClient(player, amount, text)
end


----------------------------------------------------------------------
-- Avance por la pista
----------------------------------------------------------------------
-- Actualiza la distancia maxima de esta vida. Devuelve nil si el jugador
-- no tiene un personaje valido.
local function updateDistance(player, record)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or character ~= record.character then
		return nil
	end
	record.distance = math.clamp(root.Position.Z, record.distance, trackLength)
	return record.distance
end

local function checkProgress(player, record)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if player == sniper or not humanoid or humanoid.Health <= 0 then
		return
	end

	local distance = updateDistance(player, record)
	if not distance then
		return
	end

	-- El ultimo tramo no cuenta: ese premio es llegar al puesto.
	local lastMilestone = math.floor((trackLength - 1) / score.StepLength)
	local reached = math.min(math.floor(distance / score.StepLength), lastMilestone)
	while record.milestone < reached do
		record.milestone += 1
		award(
			player,
			"Corredor",
			score.StepPoints,
			string.format("%d STUDS", record.milestone * score.StepLength)
		)
	end
end


----------------------------------------------------------------------
-- Avisos de los demas servicios
----------------------------------------------------------------------
-- Quien ocupa el puesto ahora (nil = vacio). La racha dura lo que dure el
-- puesto, asi que cada cambio la reinicia.
function ScoreService.setSniper(player)
	sniper = player
	-- Lo lee el tablero de la salida, tambien quien entra a mitad de partida.
	remotes:SetAttribute("FrancotiradorId", player and player.UserId)
	for _, record in pairs(records) do
		record.streak = 0
	end
end

function ScoreService.addPostTaken(player, wasRelief)
	local record = records[player]
	if not record then
		return
	end
	MatchStats.addArrival(os.clock() - record.lifeStart)
	if wasRelief then
		record.reliefs.Value += 1
		award(player, "Corredor", score.ReliefPoints, "RELEVO")
	else
		award(player, "Corredor", score.EmptyPostPoints, "PUESTO OCUPADO")
	end
end

-- Anota de que muere un jugador, para el informe de MatchStats.
function ScoreService.noteDeathCause(victim, cause)
	local record = records[victim]
	if record then
		record.deathCause = cause
	end
end

-- Se llama una sola vez por muerte, cuando el golpe deja al corredor sin
-- vida. byMine indica que el francotirador lo hizo detonando una mina.
function ScoreService.addElimination(attacker, victim, byMine)
	local record = records[attacker]
	local victimRecord = records[victim]
	if not record or not victimRecord or attacker == victim then
		return
	end

	ScoreService.noteDeathCause(victim, byMine and "mina disparada" or "rifle")

	local distance = updateDistance(victim, victimRecord) or victimRecord.distance
	local steps = math.floor(distance / score.StepLength)
	award(
		attacker,
		"Francotirador",
		score.KillPoints + score.KillPointsPerStep * steps,
		"ELIMINADO: " .. victim.DisplayName
	)
	if byMine then
		award(attacker, "Francotirador", score.MineKillBonus, "CON MINA")
	end

	-- Una mina puede explotar cuando su autor ya perdio el puesto: cobra la
	-- eliminacion, pero no alarga una racha terminada.
	if attacker ~= sniper then
		return
	end
	record.streak += 1
	for _, streak in ipairs(score.Streaks) do
		if record.streak == streak.Kills then
			award(attacker, "Francotirador", streak.Points, string.format("RACHA DE %d", streak.Kills))
		end
	end
end


----------------------------------------------------------------------
-- Jugadores
----------------------------------------------------------------------
local function newStat(name, parent)
	local value = Instance.new("IntValue")
	value.Name = name
	value.Parent = parent
	return value
end

local function startLife(record, character)
	record.character = character
	record.distance = 0
	record.milestone = 0
	record.lifeStart = os.clock()
	record.deathCause = nil

	local humanoid = character and character:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end
	humanoid.Died:Once(function()
		-- El francotirador no corre: su final ya lo cuenta el puesto.
		local wasSniper = record.player == sniper
		-- Quien lo mato anota la causa justo despues de quitarle la vida.
		task.defer(function()
			if not wasSniper then
				MatchStats.addDeath(record.deathCause or "caida u otra", record.distance)
			end
		end)
	end)
end

local function onPlayerAdded(player)
	if records[player] then
		return
	end

	-- Roblox muestra en la lista de jugadores lo que haya en "leaderstats".
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"
	local record = {
		player = player,
		points = newStat("Puntos", folder),
		reliefs = newStat("Relevos", folder),
		streak = 0,
	}
	-- Marca Puntos como dato principal: la lista se ordena por el.
	local primary = Instance.new("BoolValue")
	primary.Name = "IsPrimary"
	primary.Parent = record.points
	records[player] = record
	folder.Parent = player
	task.spawn(startLife, record, player.Character)

	player.CharacterAdded:Connect(function(character)
		startLife(record, character)
	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)
end

Players.PlayerRemoving:Connect(function(player)
	records[player] = nil
end)

task.spawn(function()
	while true do
		for player, record in pairs(records) do
			checkProgress(player, record)
		end
		task.wait(score.CheckInterval)
	end
end)


return ScoreService
