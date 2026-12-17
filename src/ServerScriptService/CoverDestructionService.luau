--[[
	CoverDestructionService.luau
	ModuleScript (servidor) que debe vivir en ServerScriptService.

	Responsabilidad:
	  - Recibir impactos de WeaponService (que es el unico que raycastea).
	  - Aplicar dano LOCALIZADO a las celdas de una cobertura.
	  - Llevar tres etapas de dano por celda (atributo CellStage); las
	    grietas las dibuja CoverLookClient.
	  - Destruir celdas, y las que se quedan sin apoyo, y convertirlas en
	    escombros fisicos segun su material.
	  - Colapsar la cobertura por pasos, no toda en un solo frame.
	  - Emitir un evento compacto para que los clientes dibujen astillas y polvo.

	El cliente NO puede destruir celdas: solo recibe el resultado.
	Los escombros viven en el servidor, con tiempo de vida y un tope duro
	para no degradar la partida. No chocan con los personajes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local destruction = Config.Destruction
local MapBuilder = require(script.Parent:WaitForChild("MapBuilder"))

local REMOTES_NAME = "SniperRemotes"

local CoverDestruction = {}


----------------------------------------------------------------------
-- Remote de efectos (compacto)
----------------------------------------------------------------------
local remotes = ReplicatedStorage:FindFirstChild(REMOTES_NAME)
if not remotes then
	remotes = Instance.new("Folder")
	remotes.Name = REMOTES_NAME
	remotes.Parent = ReplicatedStorage
end

local function getRemote(name)
	local remote = remotes:FindFirstChild(name)
	if not remote then
		remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = remotes
	end
	return remote
end

local CoverImpact = getRemote(destruction.RemoteName or "CoverImpact")


local LEGACY_TYPES_BY_NAME = {
	Caja = "Crate",
	MuroBajo = "LowWall",
	Barril = "Barrel",
}

local rng = Random.new()


----------------------------------------------------------------------
-- Escombros fisicos del servidor
----------------------------------------------------------------------
-- Cada celda destruida suelta dos o tres trozos fisicos. El presupuesto
-- (Debris.MaxActive) evita cientos de objetos: si se supera, los mas
-- viejos se desvanecen.
local debrisFolder = nil
local activeDebris = {}

local function getDebrisFolder()
	if debrisFolder and debrisFolder.Parent then
		return debrisFolder
	end
	local name = (destruction.Debris and destruction.Debris.FolderName) or "EscombrosServidor"
	debrisFolder = Workspace:FindFirstChild(name)
	if not debrisFolder then
		debrisFolder = Instance.new("Folder")
		debrisFolder.Name = name
		debrisFolder.Parent = Workspace
	end
	return debrisFolder
end

local function fadeAndDestroy(part)
	if not part or not part.Parent then
		return
	end
	local fade = math.max(0.1, (destruction.Debris and destruction.Debris.FadeTime) or 0.6)
	part.CanCollide = false
	part.Anchored = true
	task.spawn(function()
		local started = os.clock()
		while part.Parent do
			local alpha = (os.clock() - started) / fade
			if alpha >= 1 then
				break
			end
			part.Transparency = math.clamp(alpha, 0, 1)
			task.wait(0.05)
		end
		if part.Parent then
			part:Destroy()
		end
	end)
end

local function pruneDebris()
	for index = #activeDebris, 1, -1 do
		local entry = activeDebris[index]
		if not entry.part or not entry.part.Parent then
			table.remove(activeDebris, index)
		end
	end
end

local function enforceDebrisBudget()
	local settings = destruction.Debris
	if not settings or not settings.Enabled then
		return
	end
	pruneDebris()
	local maxActive = math.max(1, settings.MaxActive or 80)
	while #activeDebris > maxActive do
		local entry = table.remove(activeDebris, 1)
		if entry and entry.part and entry.part.Parent then
			fadeAndDestroy(entry.part)
		end
	end
end

local function trackDebris(part)
	activeDebris[#activeDebris + 1] = { part = part }
	enforceDebrisBudget()

	local lifetime = destruction.Debris and destruction.Debris.Lifetime or 0
	if typeof(lifetime) == "number" and lifetime > 0 then
		task.delay(lifetime, function()
			if part.Parent then
				fadeAndDestroy(part)
			end
		end)
	end
end


----------------------------------------------------------------------
-- Identificacion del objeto impactado
----------------------------------------------------------------------
local function getCoverRoot(instance)
	if not instance then
		return nil, nil, false
	end

	-- Celdas nuevas: la celda es un BasePart hijo de un Model destructible.
	if instance:GetAttribute("CoverCell") then
		local model = instance.Parent
		if not (model and model:IsA("Model")) then
			model = instance:FindFirstAncestorOfClass("Model")
		end
		local kind = model and model:GetAttribute("CoverType")
			or instance:GetAttribute("CoverType")
		if model and kind and destruction.Cells[kind] then
			return model, kind, true
		end
	end

	-- Compatibilidad con el place anterior: una sola Part por cobertura.
	local kind = instance:GetAttribute("CoverType")
	if not kind and CollectionService:HasTag(instance, "Cover") then
		kind = LEGACY_TYPES_BY_NAME[instance.Name]
	end
	if kind and destruction.Cells[kind] then
		return instance, kind, false
	end

	return nil, nil, false
end


----------------------------------------------------------------------
-- Etapas visuales
----------------------------------------------------------------------
local function stageForRatio(ratio)
	local stages = destruction.Stages
	if typeof(stages) ~= "table" or #stages == 0 then
		return 1, { Tint = 1, Shrink = 1, DustBoost = 0 }
	end
	for index, stage in ipairs(stages) do
		if ratio >= (stage.MinRemaining or 0) then
			return index, stage
		end
	end
	return #stages, stages[#stages]
end

local function getCellHealth(cell, settings)
	local health = cell:GetAttribute("CellHealth")
	if typeof(health) ~= "number" then
		health = settings.CellHealth
		cell:SetAttribute("CellHealth", health)
	end
	return health
end

local function applyStageVisual(cell, settings, ratio)
	local baseColor = cell:GetAttribute("CellBaseColor")
	if typeof(baseColor) ~= "Color3" then
		baseColor = settings.Color
		cell:SetAttribute("CellBaseColor", baseColor)
	end
	local baseSize = cell:GetAttribute("CellBaseSize")
	if typeof(baseSize) ~= "Vector3" then
		baseSize = cell.Size
		cell:SetAttribute("CellBaseSize", baseSize)
	end

	local stageIndex, stage = stageForRatio(ratio)
	cell.Color = baseColor:Lerp(settings.DamageTint, stage.Tint or 0)
	cell.Size = baseSize * (stage.Shrink or 1)
	cell:SetAttribute("CellStage", stageIndex)
	cell:SetAttribute("CellRatio", math.clamp(ratio, 0, 1))
	return stageIndex, stage
end


----------------------------------------------------------------------
-- Datos compactos para el cliente
----------------------------------------------------------------------
-- Se envia un arreglo por celda: posicion, tamano, color, indice y CFrame.
-- El CFrame permite que el cliente genere astillas dentro del volumen real
-- de la celda aunque este rotada (barriles). Nada de instancias.
local function makeCellData(cell)
	return {
		cell.Position,
		cell.Size,
		cell.Color,
		cell:GetAttribute("CellIndex") or 0,
		cell.CFrame,
	}
end

local function emitImpact(kind, position, normal, direction, phase, cellsData, integrityRatio, collapsed)
	local settings = destruction.Cells[kind]
	if not settings then
		return
	end

	local count = #cellsData
	CoverImpact:FireAllClients({
		position = position,
		normal = normal,
		direction = direction,
		coverType = kind,
		phase = phase,
		destroyed = count,
		collapsed = collapsed == true,
		integrityRatio = math.clamp(integrityRatio or 0, 0, 1),
		grains = settings.GrainsPerHit + count * 6,
		dust = settings.DustPerHit + count * 2 + (collapsed and 8 or 0),
		cells = cellsData,
	})
end


----------------------------------------------------------------------
-- Escombros por celda
----------------------------------------------------------------------
-- Cada celda rota se convierte en los trozos propios de su material
-- (Cells[kind].Pieces): tablas, duelas de barril o bloques de piedra.
local function spawnPiece(cell, kind, size, offset, push, speed)
	local settings = destruction.Debris
	-- Tope duro, contando los que se estan desvaneciendo: en una cadena de
	-- explosiones el resto de la rotura ya la cuentan las astillas.
	local folder = getDebrisFolder()
	if #folder:GetChildren() >= settings.HardLimit then
		return
	end
	local part = Instance.new("Part")
	part.Name = "Escombro_" .. kind
	part.Size = size
	part.CFrame = cell.CFrame * CFrame.new(offset)
	part.Anchored = false
	part.CanCollide = settings.CanCollide == true
	part.CollisionGroup = settings.CollisionGroup
	part.CanTouch = false
	part.CastShadow = true
	part.Material = cell.Material
	part.Color = cell.Color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CustomPhysicalProperties = PhysicalProperties.new(
		destruction.Cells[kind].Density, settings.Friction, settings.Elasticity
	)
	part.Parent = folder

	part.AssemblyLinearVelocity = push * speed + Vector3.new(0, settings.UpVelocity, 0)
	part.AssemblyAngularVelocity = Vector3.new(
		rng:NextNumber(-1, 1),
		rng:NextNumber(-1, 1),
		rng:NextNumber(-1, 1)
	) * rng:NextNumber(settings.AngularMin, settings.AngularMax)

	-- El servidor conserva la propiedad de la fisica: los clientes no
	-- pueden empujar ni teletransportar escombros.
	pcall(function()
		part:SetNetworkOwner(nil)
	end)
	trackDebris(part)
end

local function spawnCellDebris(cell, kind, hitPosition, hitNormal, shotDirection, force)
	local settings = destruction.Debris
	if not settings or not settings.Enabled then
		return
	end

	-- Direccion de salida: mezcla la normal de impacto, la direccion del
	-- disparo y el vector desde el punto de golpe hasta la celda. Asi las
	-- piezas no salen todas en el mismo sentido.
	local outward = cell.Position - hitPosition
	if outward.Magnitude < 0.01 then
		outward = hitNormal
	end
	local push = (outward.Unit * 0.45
		+ hitNormal.Unit * 0.35
		+ shotDirection.Unit * 0.2
		+ Vector3.new(0, 0.35, 0)).Unit

	for _, piece in ipairs(destruction.Cells[kind].Pieces) do
		local size = cell.Size * piece * rng:NextNumber(0.8, 1.1)
		local room = (cell.Size - size) * 0.5
		spawnPiece(cell, kind, size, Vector3.new(
			rng:NextNumber(-1, 1) * math.max(0, room.X),
			rng:NextNumber(-1, 1) * math.max(0, room.Y),
			rng:NextNumber(-1, 1) * math.max(0, room.Z)
		), push, rng:NextNumber(settings.VelocityMin, settings.VelocityMax) * force)
	end
end


----------------------------------------------------------------------
-- Apoyo
----------------------------------------------------------------------
-- Celdas que ya no llegan al suelo por ningun lado: sin esto, la mitad de
-- arriba de un barril o de un muro se quedaba flotando.
local function findUnsupported(cells, settings)
	local divisions = settings.Divisions
	local byPlace = {}
	local places = {}
	local queue = {}
	for _, cell in ipairs(cells) do
		local index = cell:GetAttribute("CellIndex")
		if not index then
			return {}
		end
		local zero = index - 1
		local place = Vector3.new(
			math.floor(zero / (divisions.Z * divisions.Y)),
			math.floor(zero / divisions.Z) % divisions.Y,
			zero % divisions.Z
		)
		places[cell] = place
		byPlace[place] = cell
		-- Los barriles estan girados: su altura es el eje X.
		local height = if settings.Round then place.X else place.Y
		if height == 0 then
			table.insert(queue, cell)
		end
	end

	local held = {}
	for _, cell in ipairs(queue) do
		held[cell] = true
	end
	while #queue > 0 do
		local place = places[table.remove(queue)]
		for _, axis in ipairs({ Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }) do
			for _, side in ipairs({ place + axis, place - axis }) do
				local neighbour = byPlace[side]
				if neighbour and not held[neighbour] then
					held[neighbour] = true
					table.insert(queue, neighbour)
				end
			end
		end
	end

	local loose = {}
	for _, cell in ipairs(cells) do
		if not held[cell] then
			table.insert(loose, cell)
		end
	end
	return loose
end


----------------------------------------------------------------------
-- Dano sobre celdas
----------------------------------------------------------------------
local applyLegacyHit = nil

local function collectCells(root)
	local cells = {}
	for _, child in ipairs(root:GetChildren()) do
		if child:IsA("BasePart") and child:GetAttribute("CoverCell") then
			table.insert(cells, child)
		end
	end
	return cells
end

local function sumCellHealth(cells)
	local total = 0
	for _, cell in ipairs(cells) do
		if cell.Parent then
			total += math.max(0, cell:GetAttribute("CellHealth") or 0)
		end
	end
	return total
end

local function maxHealthOf(cells, settings)
	return math.max(1, #cells * settings.CellHealth)
end


-- Suelta lo que se ha quedado sin apoyo y lo anade a data (lo que ven los
-- clientes). Devuelve las celdas que siguen en pie.
local function dropUnsupported(root, kind, settings, center, data)
	local down = -Vector3.yAxis
	for _, cell in ipairs(findUnsupported(collectCells(root), settings)) do
		table.insert(data, makeCellData(cell))
		spawnCellDebris(cell, kind, center, down, down, 0.4)
		cell:Destroy()
	end
	return collectCells(root)
end


----------------------------------------------------------------------
-- Colapso progresivo
----------------------------------------------------------------------
-- Se desprenden primero las celdas mas debiles y cercanas al impacto.
-- Cada paso destruye pocas celdas, asi el jugador ve caer la cobertura
-- en vez de verla desaparecer entera de golpe.
local function startCollapse(root, kind, settings, hitPosition, hitNormal, shotDirection)
	if not root.Parent or root:GetAttribute("Collapsing") then
		return
	end
	root:SetAttribute("Collapsing", true)

	local maxHealth = root:GetAttribute("IntegrityMax") or maxHealthOf(collectCells(root), settings)
	local collapse = destruction.Collapse or {}
	local perStep = math.max(1, collapse.CellsPerStep or 2)
	local interval = math.max(0.05, collapse.StepInterval or 0.16)

	task.spawn(function()
		local guard = 0
		local lastAnchor = hitPosition
		while root.Parent and guard < 100 do
			guard += 1
			local cells = collectCells(root)
			if #cells == 0 then
				break
			end

			table.sort(cells, function(a, b)
				local healthA = getCellHealth(a, settings) / settings.CellHealth
				local healthB = getCellHealth(b, settings) / settings.CellHealth
				local distA = (a.Position - hitPosition).Magnitude
				local distB = (b.Position - hitPosition).Magnitude
				return (healthA + distA * 0.02) < (healthB + distB * 0.02)
			end)

			local batch = {}
			for index = 1, math.min(perStep, #cells) do
				table.insert(batch, cells[index])
			end

			local data = {}
			for _, cell in ipairs(batch) do
				if cell.Parent then
					table.insert(data, makeCellData(cell))
					spawnCellDebris(cell, kind, hitPosition, hitNormal, shotDirection, 0.8)
					cell:Destroy()
				end
			end

			local remainingCells = dropUnsupported(root, kind, settings, hitPosition, data)
			local remaining = sumCellHealth(remainingCells)
			local ratio = remaining / maxHealth
			root:SetAttribute("Integrity", remaining)
			root:SetAttribute("IntegrityRatio", ratio)

			if #data > 0 then
				local anchor = data[1][1]
				lastAnchor = anchor
				emitImpact(kind, anchor, hitNormal, shotDirection, "collapse", data, ratio, false)
			end

			if #remainingCells == 0 then
				break
			end
			task.wait(interval)
		end

		if root.Parent then
			root:SetAttribute("Collapsing", false)
			MapBuilder.scheduleCoverRestore(root)
			root:Destroy()
		end
		emitImpact(kind, lastAnchor, hitNormal, shotDirection, "gone", {}, 0, true)
	end)
end


----------------------------------------------------------------------
-- Impacto normal sobre celdas
----------------------------------------------------------------------
local function applyCellHit(root, kind, hitInstance, hitPosition, hitNormal, shotDirection, damage)
	local settings = destruction.Cells[kind]
	local cells = collectCells(root)
	if #cells == 0 then
		-- Modelo ya vacio: no queda nada que destruir.
		if root:IsA("Model") then
			MapBuilder.scheduleCoverRestore(root)
			root:Destroy()
			return true
		end
		return applyLegacyHit(root, kind, hitPosition, hitNormal, shotDirection, damage)
	end

	local maxHealth = root:GetAttribute("IntegrityMax") or maxHealthOf(cells, settings)
	local radius = destruction.DamageRadius or 5
	local falloff = destruction.DamageFalloff or 0.6
	local directFactor = destruction.DirectHitFactor or 1
	local directCell = nil
	if hitInstance and hitInstance:GetAttribute("CoverCell") then
		directCell = hitInstance
	end

	local destroyedCells = {}

	for _, cell in ipairs(cells) do
		if cell.Parent then
			local distance = (cell.Position - hitPosition).Magnitude
			local factor = 0
			if cell == directCell then
				factor = directFactor
			elseif distance <= radius then
				factor = math.clamp(1 - (distance / radius) * falloff, 0, 1)
			end

			if factor > 0 then
				local health = getCellHealth(cell, settings)
				local newHealth = math.max(0, health - damage * factor)
				cell:SetAttribute("CellHealth", newHealth)

				local ratio = newHealth / settings.CellHealth
				applyStageVisual(cell, settings, ratio)

				if newHealth <= 0 then
					table.insert(destroyedCells, cell)
				end
			end
		end
	end

	local data = {}
	for _, cell in ipairs(destroyedCells) do
		if cell.Parent then
			table.insert(data, makeCellData(cell))
			spawnCellDebris(cell, kind, hitPosition, hitNormal, shotDirection, 1)
			cell:Destroy()
		end
	end

	local remainingCells = dropUnsupported(root, kind, settings, hitPosition, data)
	local remaining = sumCellHealth(remainingCells)
	local ratio = remaining / maxHealth
	root:SetAttribute("Integrity", remaining)
	root:SetAttribute("IntegrityRatio", ratio)

	emitImpact(kind, hitPosition, hitNormal, shotDirection, "break", data, ratio, false)

	local collapse = destruction.Collapse or {}
	local collapseAt = collapse.AtRemainingFraction or 0.22
	if ratio <= collapseAt and #remainingCells > 0 then
		startCollapse(root, kind, settings, hitPosition, hitNormal, shotDirection)
	elseif #remainingCells == 0 then
		MapBuilder.scheduleCoverRestore(root)
		if root.Parent then
			root:Destroy()
		end
		emitImpact(kind, hitPosition, hitNormal, shotDirection, "gone", {}, 0, true)
	end

	return true
end


----------------------------------------------------------------------
-- Dano sobre coberturas antiguas de una pieza
----------------------------------------------------------------------
local function applyLegacyHitCompat(root, kind, hitPosition, hitNormal, shotDirection, damage)
	local settings = destruction.Cells[kind]
	local shots = destruction.LegacyShotsToBreak[kind] or 4

	local health = root:GetAttribute("CoverHealth")
	if typeof(health) ~= "number" then
		health = shots
		root:SetAttribute("CoverBaseColor", root.Color)
	end

	health -= 1
	root:SetAttribute("CoverHealth", math.max(0, health))

	local baseColor = root:GetAttribute("CoverBaseColor") or root.Color
	local ratio = 1 - math.clamp(math.max(0, health) / shots, 0, 1)
	root.Color = baseColor:Lerp(settings.DamageTint, ratio * 0.85)

	local collapsed = health <= 0
	if collapsed then
		root:Destroy()
	end

	emitImpact(kind, hitPosition, hitNormal, shotDirection, collapsed and "gone" or "break", {}, collapsed and 0 or 1, collapsed)
	return collapsed
end

applyLegacyHit = applyLegacyHitCompat


----------------------------------------------------------------------
-- Explosion sobre coberturas
----------------------------------------------------------------------
-- Aplica dano radial a cada celda. Las celdas cercanas se destruyen y
-- las del borde quedan agrietadas: se reutilizan las mismas etapas
-- visuales, escombros y colapso que los disparos, asi que una mina no
-- se salta ninguna regla de destruccion.
local function blastCover(root, kind, center, radius, damage, falloff)
	local settings = destruction.Cells[kind]
	if not settings then
		return false
	end
	if not root.Parent or root:GetAttribute("Collapsing") then
		return false
	end

	local cells = collectCells(root)
	if #cells == 0 then
		return false
	end

	local maxHealth = root:GetAttribute("IntegrityMax") or maxHealthOf(cells, settings)
	local destroyed = {}
	local touched = false

	for _, cell in ipairs(cells) do
		if cell.Parent then
			local offset = cell.Position - center
			local distance = offset.Magnitude
			if distance <= radius then
				local factor = math.clamp(1 - distance / radius, 0, 1) ^ falloff
				if factor > 0 then
					local health = getCellHealth(cell, settings)
					local newHealth = math.max(0, health - damage * factor)
					cell:SetAttribute("CellHealth", newHealth)
					applyStageVisual(cell, settings, newHealth / settings.CellHealth)
					touched = true
					if newHealth <= 0 then
						local normal = offset
						if normal.Magnitude < 0.01 then
							normal = Vector3.new(0, 1, 0)
						else
							normal = normal.Unit
						end
						table.insert(destroyed, { cell = cell, normal = normal })
					end
				end
			end
		end
	end

	if not touched then
		return false
	end

	local data = {}
	for _, entry in ipairs(destroyed) do
		local cell = entry.cell
		if cell.Parent then
			table.insert(data, makeCellData(cell))
			-- Empuje mayor que un disparo: los trozos salen despedidos.
			spawnCellDebris(cell, kind, center, entry.normal, entry.normal, 2.2)
			cell:Destroy()
		end
	end

	local remainingCells = dropUnsupported(root, kind, settings, center, data)
	local remaining = sumCellHealth(remainingCells)
	local ratio = remaining / maxHealth
	root:SetAttribute("Integrity", remaining)
	root:SetAttribute("IntegrityRatio", ratio)

	local up = Vector3.new(0, 1, 0)
	if #data > 0 then
		emitImpact(kind, center, up, up, "break", data, ratio, false)
	end

	local collapse = destruction.Collapse or {}
	local collapseAt = collapse.AtRemainingFraction or 0.22
	if ratio <= collapseAt and #remainingCells > 0 then
		startCollapse(root, kind, settings, center, up, up)
	elseif #remainingCells == 0 then
		MapBuilder.scheduleCoverRestore(root)
		if root.Parent then
			root:Destroy()
		end
		emitImpact(kind, center, up, up, "gone", {}, 0, true)
	end

	return true
end


----------------------------------------------------------------------
-- API publica
----------------------------------------------------------------------
-- Devuelve true si la cobertura cambio (dano aplicado).
function CoverDestruction.ApplyHit(instance, hitPosition, hitNormal, shotDirection, damage)
	if not destruction.Enabled then
		return false
	end
	if typeof(hitPosition) ~= "Vector3" or typeof(hitNormal) ~= "Vector3" then
		return false
	end
	if typeof(damage) ~= "number" then
		damage = Config.Weapon.CoverDamage or 55
	end

	local root, kind, hasCells = getCoverRoot(instance)
	if not root or not kind then
		return false
	end

	if root:GetAttribute("Collapsing") then
		-- La cobertura ya se esta cayendo: el disparo no reabre el colapso,
		-- pero si genera polvo en el punto de impacto.
		emitImpact(kind, hitPosition, hitNormal, shotDirection, "break", {}, 0, false)
		return true
	end

	if hasCells then
		return applyCellHit(root, kind, instance, hitPosition, hitNormal, shotDirection, damage)
	end
	return applyLegacyHit(root, kind, hitPosition, hitNormal, shotDirection, damage)
end

-- Explosion: dana todas las coberturas alcanzadas por el radio. La usa
-- MineService al detonar una mina. Devuelve cuantas coberturas cambio.
function CoverDestruction.ApplyBlast(center, radius, damage, options)
	if not destruction.Enabled then
		return 0
	end
	if typeof(center) ~= "Vector3" then
		return 0
	end
	if typeof(radius) ~= "number" or radius <= 0 then
		return 0
	end
	if typeof(damage) ~= "number" then
		damage = 0
	end

	local falloff = (options and options.Falloff) or 1.2
	if falloff <= 0 then
		falloff = 1
	end

	local changed = 0
	for _, item in ipairs(CollectionService:GetTagged("Cover")) do
		if item.Parent then
			local kind = item:GetAttribute("CoverType")
			if item:IsA("Model") then
				if kind and blastCover(item, kind, center, radius, damage, falloff) then
					changed += 1
				end
			elseif item:IsA("BasePart") then
				-- Compatibilidad con coberturas antiguas de una pieza.
				if not kind then
					kind = LEGACY_TYPES_BY_NAME[item.Name]
				end
				if kind and destruction.Cells[kind]
					and (item.Position - center).Magnitude <= radius then
					item:Destroy()
					changed += 1
				end
			end
		end
	end
	return changed
end

-- Empuja los escombros fisicos que ya estan en el suelo para que la
-- explosion los lance. Solo mueve piezas no ancladas del servidor.
function CoverDestruction.PushDebris(center, radius, force, up, spin)
	if typeof(center) ~= "Vector3" then
		return
	end
	if typeof(radius) ~= "number" or radius <= 0 then
		return
	end

	local folder = Workspace:FindFirstChild(
		(destruction.Debris and destruction.Debris.FolderName) or "EscombrosServidor"
	)
	if not folder then
		return
	end

	local blastRng = Random.new()
	for _, part in ipairs(folder:GetChildren()) do
		if part:IsA("BasePart") and not part.Anchored then
			local offset = part.Position - center
			local distance = offset.Magnitude
			if distance <= radius then
				local factor = 1 - distance / radius
				local direction = offset
				if direction.Magnitude < 0.01 then
					direction = Vector3.new(0, 1, 0)
				else
					direction = direction.Unit
				end
				part.AssemblyLinearVelocity = part.AssemblyLinearVelocity
					+ direction * (force or 20) * factor
					+ Vector3.new(0, (up or 6) * factor, 0)
				part.AssemblyAngularVelocity = part.AssemblyAngularVelocity
					+ Vector3.new(
						blastRng:NextNumber(-1, 1),
						blastRng:NextNumber(-1, 1),
						blastRng:NextNumber(-1, 1)
					) * (spin or 6) * factor
			end
		end
	end
end

-- Limpieza para el final de ronda. La ronda aun no existe, pero deja el
-- gancho listo para llamarlo desde el sistema de rondas sin tocar esto.
function CoverDestruction.ClearDebris()
	for index = #activeDebris, 1, -1 do
		local entry = table.remove(activeDebris, index)
		if entry.part and entry.part.Parent then
			entry.part:Destroy()
		end
	end
	local folder = Workspace:FindFirstChild(
		(destruction.Debris and destruction.Debris.FolderName) or "EscombrosServidor"
	)
	if folder then
		folder:ClearAllChildren()
	end
end

return CoverDestruction
