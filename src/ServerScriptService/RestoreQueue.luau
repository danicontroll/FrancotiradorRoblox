--[[
	RestoreQueue.luau
	ModuleScript (servidor). Sistema reutilizable: no depende de ningun
	objeto, nombre ni regla de este juego (ver el README, ficha QUEUE-001).

	Cola de restauraciones por orden de llegada (FIFO). Cada objeto se
	apunta cuando se destruye y vuelve pasado su tiempo, en el mismo orden.

	local queue = RestoreQueue.new({ Interval = 0.2, Retry = 1 })
	queue:schedule("caja-1", 30, function(key)
		return true  -- restaurado: sale de la cola
		-- false: su sitio esta ocupado, se reintenta
	end)

	Reglas:
	  - Cada clave solo puede estar una vez: apuntarla de nuevo no hace
	    nada, asi que no se puede duplicar ni reiniciar su tiempo.
	  - Si un objeto no puede volver aun, conserva su turno: se prueba
	    antes que los que llegaron despues. Los demas no se quedan
	    esperando, para que nadie pueda atascar la cola ocupando un sitio.
	  - Solo se restaura un objeto a la vez, con Interval segundos entre
	    uno y otro: se ve el orden y se reparte el trabajo.
]]

local RestoreQueue = {}
RestoreQueue.__index = RestoreQueue

local POLL = 0.1 -- segundos entre revisiones cuando no toca nada


function RestoreQueue.new(options)
	options = options or {}
	local self = setmetatable({
		interval = math.max(0, options.Interval or 0.2),
		retry = math.max(POLL, options.Retry or 1),
		entries = {},
		byKey = {},
		stopped = false,
	}, RestoreQueue)
	task.spawn(function()
		while not self.stopped do
			task.wait(if self:step() then self.interval else POLL)
		end
	end)
	return self
end


function RestoreQueue:remove(entry)
	local index = table.find(self.entries, entry)
	if index then
		table.remove(self.entries, index)
	end
	if self.byKey[entry.key] == entry then
		self.byKey[entry.key] = nil
	end
end


-- Restaura el primer objeto que este listo. Devuelve true si lo hizo.
function RestoreQueue:step()
	local now = os.clock()
	for _, entry in ipairs(table.clone(self.entries)) do
		if self.byKey[entry.key] == entry and now >= entry.dueAt then
			local called, result = pcall(entry.callback, entry.key)
			if not called then
				-- Un objeto con error no puede parar a todos los demas.
				warn("[RestoreQueue] Error al restaurar " .. entry.key .. ": " .. tostring(result))
			end
			if not called or result ~= false then
				self:remove(entry)
				return true
			end
			entry.dueAt = now + self.retry
		end
	end
	return false
end


-- Apunta un objeto. Devuelve false si ya estaba en la cola.
function RestoreQueue:schedule(key, delay, callback)
	assert(typeof(key) == "string", "key debe ser texto")
	assert(typeof(callback) == "function", "callback debe ser una funcion")
	if self.byKey[key] then
		return false
	end
	local entry = { key = key, dueAt = os.clock() + math.max(0, delay), callback = callback }
	table.insert(self.entries, entry)
	self.byKey[key] = entry
	return true
end


function RestoreQueue:cancel(key)
	local entry = self.byKey[key]
	if entry then
		self:remove(entry)
	end
	return entry ~= nil
end


function RestoreQueue:count()
	return #self.entries
end


function RestoreQueue:destroy()
	self.stopped = true
	table.clear(self.entries)
	table.clear(self.byKey)
end


return RestoreQueue
