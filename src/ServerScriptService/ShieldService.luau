--[[
	ShieldService.luau
	ModuleScript (servidor) que debe vivir en ServerScriptService.

	Escudo comprado (ShopService): durante Config.Shield.Duration segundos ni
	el rifle ni las minas hacen dano. Es un ForceField, lo mismo que ya miran
	SpawnProtection.isProtected y, con el, WeaponService y MineService.

	El tiempo solo corre con el personaje vivo y fuera del puesto, y se
	conserva al reaparecer o al volver a entrar en el mismo servidor: lo
	pagado no se pierde. Dos compras se suman. Quien cae por un hueco de las
	minas vuelve al ultimo suelo firme.

	Publica en cada Player el atributo Escudo: segundos que le quedan.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local settings = Config.Shield

local SHIELD_NAME = "EscudoComprado"
local INTERVAL = 0.1

local ShieldService = {}

local remaining = {} -- por UserId: segundos que quedan

local function getLiveCharacter(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 and character:IsDescendantOf(workspace) then
		return character
	end
	return nil
end

----------------------------------------------------------------------
-- Caidas por un hueco
----------------------------------------------------------------------
local safeSpots = {} -- por personaje: ultimas posiciones con suelo debajo
local SAFE_COUNT = 10 -- la mas vieja es de hace 1 s: lejos del borde
setmetatable(safeSpots, { __mode = "k" })

-- Donde dejarlo si el propio suelo firme ya es un hueco.
local OFFSETS = {
	Vector3.zero, Vector3.new(0, 0, -8), Vector3.new(0, 0, -14),
	Vector3.new(14, 0, 0), Vector3.new(-14, 0, 0), Vector3.new(0, 0, 14),
}

local function rescue(character, root)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local safe = safeSpots[character][1]
	for _, offset in ipairs(OFFSETS) do
		local spot = safe + offset
		if workspace:Raycast(spot + Vector3.yAxis * 2, Vector3.yAxis * -10, params) then
			root.AssemblyLinearVelocity = Vector3.zero
			character:PivotTo(CFrame.new(spot + Vector3.yAxis) * root.CFrame.Rotation)
			return
		end
	end
	character:PivotTo(CFrame.new(0, safe.Y + 1, Config.Map.Spawn.Z))
end

local function checkFall(character)
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root then
		return
	end
	local spots = safeSpots[character]
	if not spots then
		spots = {}
		safeSpots[character] = spots
	end
	if root.Position.Y < -settings.RescueDepth then
		if spots[1] then
			rescue(character, root)
		end
	elseif humanoid.FloorMaterial ~= Enum.Material.Air then
		table.insert(spots, root.Position)
		if #spots > SAFE_COUNT then
			table.remove(spots, 1)
		end
	end
end


----------------------------------------------------------------------
-- Tiempo
----------------------------------------------------------------------
local function update(player, elapsed)
	local left = remaining[player.UserId]
	if not left then
		return
	end
	local character = getLiveCharacter(player)
	local shield = character and character:FindFirstChild(SHIELD_NAME)
	local remotes = ReplicatedStorage:FindFirstChild("SniperRemotes")
	local isSniper = remotes and remotes:GetAttribute("FrancotiradorId") == player.UserId

	if isSniper then
		-- En el puesto no hace falta y taparia la mira: queda en pausa.
		if shield then
			shield:Destroy()
		end
	elseif character then
		left -= elapsed
		if left <= 0 then
			remaining[player.UserId] = nil
			player:SetAttribute("Escudo", nil)
			if shield then
				shield:Destroy()
			end
			return
		end
		remaining[player.UserId] = left
		if not shield then
			shield = Instance.new("ForceField")
			shield.Name = SHIELD_NAME
			shield.Parent = character
		end
		checkFall(character)
	end
	player:SetAttribute("Escudo", math.ceil(left))
end

function ShieldService.add(player)
	remaining[player.UserId] = (remaining[player.UserId] or 0) + settings.Duration
	update(player, 0)
end

task.spawn(function()
	while true do
		local elapsed = task.wait(INTERVAL)
		for _, player in ipairs(Players:GetPlayers()) do
			update(player, elapsed)
		end
	end
end)

return ShieldService
