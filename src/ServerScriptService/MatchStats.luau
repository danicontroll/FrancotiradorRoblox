--[[
	MatchStats.luau
	ModuleScript (servidor) que debe vivir en ServerScriptService.

	Mide la partida para ajustar el equilibrio (Config.Stats): cuanto dura
	cada francotirador, puntos por minuto de cada rol, donde y de que muere
	la gente. No cambia nada del juego ni guarda datos de jugadores.

	Escribe un informe cada ReportInterval segundos y al cerrar el servidor.
	Se lee en Output (Studio) o, con el juego publicado, pulsando F9 >
	Log > Server, que solo ve el dueno del juego.

	Solo cuenta el tiempo con Config.Score.MinPlayers jugadores o mas: con
	menos no hay partida.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local settings = Config.Stats

local MatchStats = {}

local seconds = 0
local playerSeconds = 0
local sniperSeconds = 0
local peakPlayers = 0

local points = { Corredor = 0, Francotirador = 0 }
local arrivals = {} -- segundos desde que aparecio hasta tomar el puesto
local tenures = {} -- segundos que duro cada francotirador
local endReasons = {} -- motivo del cambio -> veces
local deathCauses = {} -- causa -> veces
local deathZones = {} -- indice de tramo -> veces
local deathCount = 0

local sniper = nil
local sniperSince = 0
-- Hubo rivales en algun momento de este turno. No basta con mirarlo al
-- acabar: si el francotirador se va, puede quedar una sola persona.
local sniperHadRivals = false


local function isActive()
	return settings.Enabled and #Players:GetPlayers() >= Config.Score.MinPlayers
end

local function increment(counts, key)
	counts[key] = (counts[key] or 0) + 1
end


----------------------------------------------------------------------
-- Avisos de los demas servicios
----------------------------------------------------------------------
-- player es el nuevo francotirador, o nil si el puesto queda libre.
-- reason explica por que se fue el anterior.
function MatchStats.postChanged(player, reason)
	local now = os.clock()
	if sniper and sniperHadRivals then
		table.insert(tenures, now - sniperSince)
		increment(endReasons, reason)
	end
	sniper = player
	sniperSince = now
	sniperHadRivals = isActive()
end

function MatchStats.addArrival(duration)
	if isActive() then
		table.insert(arrivals, duration)
	end
end

function MatchStats.addPoints(roleName, amount)
	points[roleName] += amount
end

function MatchStats.addDeath(cause, distance)
	if isActive() then
		deathCount += 1
		increment(deathCauses, cause)
		increment(deathZones, math.floor(distance / settings.ZoneLength))
	end
end


----------------------------------------------------------------------
-- Informe
----------------------------------------------------------------------
local function median(values)
	if #values == 0 then
		return nil
	end
	local sorted = table.clone(values)
	table.sort(sorted)
	local middle = math.ceil(#sorted / 2)
	if #sorted % 2 == 0 then
		return (sorted[middle] + sorted[middle + 1]) / 2
	end
	return sorted[middle]
end

local function formatSeconds(value)
	if not value then
		return "sin datos"
	end
	return string.format("%.0f s", value)
end

-- "rifle 12, mina pisada 4", de mas a menos.
local function formatCounts(counts)
	local keys = {}
	for key in pairs(counts) do
		table.insert(keys, key)
	end
	if #keys == 0 then
		return "sin datos"
	end
	table.sort(keys, function(a, b)
		return counts[a] > counts[b]
	end)
	local texts = {}
	for _, key in ipairs(keys) do
		table.insert(texts, string.format("%s %d", key, counts[key]))
	end
	return table.concat(texts, ", ")
end

local function formatZones()
	local texts = {}
	for index = 0, math.ceil(Config.Map.TrackLength / settings.ZoneLength) do
		if deathZones[index] then
			table.insert(texts, string.format("%d-%d: %d",
				index * settings.ZoneLength,
				(index + 1) * settings.ZoneLength,
				deathZones[index]
			))
		end
	end
	if #texts == 0 then
		return "sin datos"
	end
	return table.concat(texts, " | ")
end

local function perMinute(amount, duration)
	if duration <= 0 then
		return 0
	end
	return amount / (duration / 60)
end

-- Devuelve las lineas del informe de todo lo medido en este servidor.
function MatchStats.getReport()
	if seconds <= 0 then
		return { "Sin datos: hacen falta " .. Config.Score.MinPlayers .. " jugadores." }
	end

	local verdict = "aun sin datos"
	local tenure = median(tenures)
	if tenure and tenure < settings.TargetTenureMin then
		verdict = "el puesto cambia demasiado rapido"
	elseif tenure and tenure > settings.TargetTenureMax then
		verdict = "el francotirador aguanta demasiado"
	elseif tenure then
		verdict = "dentro del objetivo"
	end

	return {
		string.format("v%s | %.1f min medidos | jugadores: media %.1f, maximo %d",
			Config.Version, seconds / 60, playerSeconds / seconds, peakPlayers),
		string.format("Puesto: %d cambios (%s) | dura %s (mediana) | objetivo %d-%d s: %s | vacio el %.0f %% del tiempo",
			#tenures, formatCounts(endReasons), formatSeconds(tenure),
			settings.TargetTenureMin, settings.TargetTenureMax, verdict,
			100 * (1 - sniperSeconds / seconds)),
		string.format("Llegadas al puesto: %d | tardan %s (mediana)",
			#arrivals, formatSeconds(median(arrivals))),
		string.format("Puntos por minuto y persona: corredor %.1f, francotirador %.1f",
			perMinute(points.Corredor, playerSeconds - sniperSeconds),
			perMinute(points.Francotirador, sniperSeconds)),
		string.format("Muertes: %d (%s)", deathCount, formatCounts(deathCauses)),
		"Muertes por distancia a la salida: " .. formatZones(),
	}
end

local function printReport()
	for _, line in ipairs(MatchStats.getReport()) do
		print("[Informe] " .. line)
	end
end


----------------------------------------------------------------------
-- Medicion
----------------------------------------------------------------------
if settings.Enabled then
	task.spawn(function()
		local nextReport = settings.ReportInterval
		while true do
			local elapsed = task.wait(1)
			if isActive() then
				local count = #Players:GetPlayers()
				seconds += elapsed
				playerSeconds += elapsed * count
				peakPlayers = math.max(peakPlayers, count)
				if sniper then
					sniperSeconds += elapsed
					sniperHadRivals = true
				end
				if seconds >= nextReport then
					nextReport += settings.ReportInterval
					printReport()
				end
			end
		end
	end)

	game:BindToClose(function()
		if seconds > 0 then
			printReport()
		end
	end)
end


return MatchStats
