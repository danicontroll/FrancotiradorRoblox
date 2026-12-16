--[[
	RestoreQueue.luau
	ModuleScript (servidor) que debe vivir en ServerScriptService.

	Cola FIFO de restauraciones para coberturas y minas. Cada objeto se
	apunta cuando se destruye y vuelve a aparecer en el MISMO orden en que
	fue destruido, sin importar si es una cobertura o una mina.

	La cola es global: primero entra, primero se restaura. Entre dos
	restauraciones se espera Config.Restore.Interval para que el orden se
	vea claramente.

	El callback devuelve true cuando el objeto ya esta restaurado (se saca
	de la cola) o false si hay que reintentar sin perder la posicion
	(por ejemplo, una cobertura que un jugador esta arrastrando).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))

local RestoreQueue = {}

local entries = {}
local byKey = {}


local function getTiming()
	local restore = Config.Restore or {}

	local interval = restore.Interval
	if typeof(interval) ~= "number" then
		interval = 0.4
	end

	local retry = restore.Retry
	if typeof(retry) ~= "number" then
		retry = 2
	end

	return {
		interval = math.max(0, interval),
		retry = math.max(0.1, retry),
	}
end


local function removeEntry(entry)
	local index = table.find(entries, entry)
	if index then
		table.remove(entries, index)
	end
	if byKey[entry.key] == entry then
		byKey[entry.key] = nil
	end
end


-- Apunta un objeto. Si ya estaba en la cola:
--   restart = false -> se respeta su turno actual.
--   restart = true  -> se mueve al final (se destruyo mas tarde).
function RestoreQueue.schedule(key, callback, delay, restart)
	if typeof(key) ~= "string" or typeof(callback) ~= "function" then
		return false
	end

	if typeof(delay) ~= "number" then
		local restore = Config.Restore or {}
		delay = restore.CoverDelay or 120
	end

	local existing = byKey[key]
	if existing then
		if not restart then
			return false
		end
		removeEntry(existing)
	end

	local entry = {
		key = key,
		callback = callback,
		dueAt = os.clock() + math.max(0, delay),
	}
	entries[#entries + 1] = entry
	byKey[key] = entry
	return true
end


function RestoreQueue.cancel(key)
	local entry = byKey[key]
	if not entry then
		return false
	end
	removeEntry(entry)
	return true
end


function RestoreQueue.clear()
	entries = {}
	byKey = {}
end


function RestoreQueue.count()
	return #entries
end


function RestoreQueue.peekKey()
	local entry = entries[1]
	return entry and entry.key or nil
end


local function run()
	while true do
		local timing = getTiming()
		local entry = entries[1]

		if not entry then
			task.wait(0.25)
			continue
		end

		local now = os.clock()
		if now < entry.dueAt then
			task.wait(math.min(entry.dueAt - now, 0.25))
			continue
		end

		-- Solo se procesa la cabeza. Si el callback devuelve false se
		-- reintenta en unos segundos sin adelantar a los demas.
		local called, ok = pcall(entry.callback, entry.key)
		if not called then
			warn("[RestoreQueue] Error al restaurar " .. tostring(entry.key) .. ": " .. tostring(ok))
			ok = true
		end
		if ok == false then
			entry.dueAt = os.clock() + timing.retry
			task.wait(timing.retry)
			continue
		end

		if entries[1] == entry then
			table.remove(entries, 1)
		else
			local index = table.find(entries, entry)
			if index then
				table.remove(entries, index)
			end
		end
		if byKey[entry.key] == entry then
			byKey[entry.key] = nil
		end

		if timing.interval > 0 then
			task.wait(timing.interval)
		end
	end
end


task.spawn(run)


return RestoreQueue
