--[[
	ScoreStore.luau
	ModuleScript (servidor) que debe vivir en ServerScriptService.

	Guarda el total historico de puntos de cada jugador y publica el
	ranking que dibuja ScoreboardClient. Valores en Config.Score.Save.

	Usa un unico OrderedDataStore: la misma cifra es el total guardado y
	la posicion en el ranking. Siempre SUMA lo ganado (IncrementAsync), no
	escribe el total, asi que una carga fallida nunca puede pisar lo que
	ya habia.

	Solo funciona con el juego publicado en Roblox. Sin publicar, la
	partida es igual pero no se guarda nada. Las pruebas en Studio usan un
	almacen aparte para no ensuciar el ranking real.

	Publica (los clientes solo leen):
	  - SniperRemotes: atributos RankingEstado y RankingDatos (JSON)
	  - cada Player: atributos PuntosTotales y PuestoHistorico
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local settings = Config.Score.Save

local REMOTES_NAME = "SniperRemotes"
local PUBLISH_INTERVAL = 1

local ScoreStore = {}

local store = nil
-- Jugadores conectados: total guardado (nil = aun sin cargar) y puntos
-- ganados que todavia no se han guardado.
local entries = {}
-- Guardados en curso, tambien de jugadores que ya salieron.
local activeSaves = 0

local topScores = {} -- ultima lectura del ranking: { id, points }
local nameCache = {}
local rankingLoaded = false
local dirty = false

local remotes = ReplicatedStorage:FindFirstChild(REMOTES_NAME)
if not remotes then
	remotes = Instance.new("Folder")
	remotes.Name = REMOTES_NAME
	remotes.Parent = ReplicatedStorage
end


----------------------------------------------------------------------
-- Acceso al almacen
----------------------------------------------------------------------
local function openStore()
	if not settings.Enabled or game.GameId == 0 then
		return nil
	end
	local name = settings.StoreName
	if RunService:IsStudio() then
		name ..= "_Studio"
	end
	local ok, result = pcall(function()
		return DataStoreService:GetOrderedDataStore(name)
	end)
	if not ok then
		warn("[ScoreStore] No se pudo abrir el almacen: " .. tostring(result))
		return nil
	end
	return result
end

-- Las llamadas a Roblox pueden fallar por cortes puntuales: se reintentan.
local function callWithRetries(action, callback)
	local lastError = nil
	for attempt = 1, settings.Retries do
		local ok, result = pcall(callback)
		if ok then
			return true, result
		end
		lastError = result
		if attempt < settings.Retries then
			task.wait(settings.RetryDelay)
		end
	end
	warn(string.format("[ScoreStore] Fallo al %s: %s", action, tostring(lastError)))
	return false, nil
end


----------------------------------------------------------------------
-- Cargar y guardar
----------------------------------------------------------------------
local function updateTotal(entry)
	if entry.total then
		entry.player:SetAttribute("PuntosTotales", entry.total + entry.pending)
		dirty = true
	end
end

local function loadTotal(entry)
	local ok, value = callWithRetries("cargar a " .. entry.player.Name, function()
		return store:GetAsync(entry.key)
	end)
	-- Un guardado pudo terminar mientras tanto: su total es mas reciente.
	if ok and entry.total == nil then
		entry.total = value or 0
		updateTotal(entry)
	end
end

local function save(entry)
	-- Cuenta desde antes de esperar: el cierre del servidor tambien debe
	-- aguardar a quien hace cola detras de otro guardado.
	activeSaves += 1
	while entry.saving do
		task.wait(0.1)
	end
	local amount = entry.pending
	if amount <= 0 then
		activeSaves -= 1
		return
	end

	entry.saving = true
	local ok, total = callWithRetries("guardar a " .. entry.player.Name, function()
		return store:IncrementAsync(entry.key, amount)
	end)
	if ok then
		-- Lo ganado durante la llamada sigue pendiente.
		entry.pending -= amount
		entry.total = total
		updateTotal(entry)
	end
	entry.saving = false
	activeSaves -= 1
end


----------------------------------------------------------------------
-- Ranking
----------------------------------------------------------------------
local function resolveName(id)
	if nameCache[id] then
		return
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(id)
	end)
	if ok then
		nameCache[id] = name
	end
end

local function refreshRanking()
	local ok, page = callWithRetries("leer el ranking", function()
		return store:GetSortedAsync(false, settings.RankingSize):GetCurrentPage()
	end)
	if not ok then
		if not rankingLoaded then
			remotes:SetAttribute("RankingEstado", "error")
		end
		return
	end

	local list = {}
	for index, item in ipairs(page) do
		local id = tonumber(item.key)
		if id then
			table.insert(list, { id = id, points = item.value })
			if index <= settings.BoardRows then
				resolveName(id)
			end
		end
	end
	topScores = list
	rankingLoaded = true
	dirty = true
end

-- Quien sale ya no cuenta como presente: su total pasa a la lista leida
-- para que no retroceda en el tablero hasta la siguiente lectura.
local function rememberScore(id, points)
	for index, item in ipairs(topScores) do
		if item.id == id then
			table.remove(topScores, index)
			break
		end
	end
	table.insert(topScores, { id = id, points = points })
	dirty = true
end

-- Combina la ultima lectura con los totales de quienes estan jugando, para
-- que el tablero no vaya minutos por detras de la partida.
local function publishRanking()
	local merged = {}
	local present = {}
	for _, entry in pairs(entries) do
		local points = entry.total and entry.total + entry.pending
		if points then
			present[entry.player.UserId] = true
			if points > 0 then
				table.insert(merged, { id = entry.player.UserId, points = points, player = entry.player })
			end
		end
		entry.player:SetAttribute("PuestoHistorico", nil)
	end
	for _, item in ipairs(topScores) do
		if not present[item.id] then
			table.insert(merged, item)
		end
	end
	table.sort(merged, function(a, b)
		if a.points ~= b.points then
			return a.points > b.points
		end
		return a.id < b.id
	end)

	local rows = {}
	for index, item in ipairs(merged) do
		-- Mas abajo de lo leido no se conoce la posicion real.
		if index > settings.RankingSize then
			break
		end
		if item.player then
			item.player:SetAttribute("PuestoHistorico", index)
		end
		if index <= settings.BoardRows then
			table.insert(rows, {
				id = item.id,
				name = nameCache[item.id] or ("Jugador " .. item.id),
				points = item.points,
			})
		end
	end
	remotes:SetAttribute("RankingDatos", HttpService:JSONEncode(rows))
	remotes:SetAttribute("RankingEstado", "listo")
end


----------------------------------------------------------------------
-- API publica
----------------------------------------------------------------------
-- ScoreService lo llama con cada punto ganado.
function ScoreStore.add(player, amount)
	local entry = entries[player]
	if entry then
		entry.pending += amount
		updateTotal(entry)
	end
end


----------------------------------------------------------------------
-- Arranque
----------------------------------------------------------------------
local function onPlayerAdded(player)
	if entries[player] then
		return
	end
	local entry = {
		player = player,
		key = tostring(player.UserId),
		pending = 0,
		total = nil,
		saving = false,
	}
	entries[player] = entry
	nameCache[player.UserId] = player.Name
	loadTotal(entry)
end

local function start()
	store = openStore()
	if not store then
		remotes:SetAttribute("RankingEstado", "desactivado")
		print("[ScoreStore] Sin guardado: el juego no esta publicado o Config.Score.Save esta desactivado.")
		return
	end
	remotes:SetAttribute("RankingEstado", "cargando")

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		local entry = entries[player]
		if entry then
			entries[player] = nil
			if entry.total then
				rememberScore(player.UserId, entry.total + entry.pending)
			end
			save(entry)
		end
	end)

	-- Al cerrarse el servidor hay que esperar a los guardados: sin esto se
	-- perderia lo ganado desde el ultimo autoguardado.
	game:BindToClose(function()
		for _, entry in pairs(entries) do
			task.spawn(save, entry)
		end
		task.wait()
		local limit = os.clock() + settings.CloseTimeout
		while activeSaves > 0 and os.clock() < limit do
			task.wait(0.1)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(settings.AutosaveInterval)
			for _, entry in pairs(entries) do
				task.spawn(function()
					save(entry)
					if entry.total == nil then
						loadTotal(entry)
					end
				end)
			end
		end
	end)

	task.spawn(function()
		while true do
			refreshRanking()
			task.wait(settings.RankingInterval)
		end
	end)

	task.spawn(function()
		while true do
			if dirty and rankingLoaded then
				dirty = false
				publishRanking()
			end
			task.wait(PUBLISH_INTERVAL)
		end
	end)

	print("[ScoreStore] Guardado de puntos activo.")
end

start()


return ScoreStore
