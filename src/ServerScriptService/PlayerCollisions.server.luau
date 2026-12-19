--[[
	PlayerCollisions.server.luau
	Script (servidor) que debe vivir en ServerScriptService.

	Los personajes no chocan entre si (Config.Runner.CollideWithPlayers).
	Con mas de 20 corredores en una rampa de 16 studs, unos pocos quietos
	cerrarian el paso al puesto. Siguen chocando con la pista y las
	coberturas, y el relevo no cambia: se mide por distancia.

	Tampoco chocan con los escombros (Config.Destruction.Debris): un monton
	de trozos no puede cerrar la pista ni servir de escalon.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PhysicsService = game:GetService("PhysicsService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))

local GROUP = "Personajes"
local DEBRIS_GROUP = Config.Destruction.Debris.CollisionGroup

PhysicsService:RegisterCollisionGroup(GROUP)
PhysicsService:RegisterCollisionGroup(DEBRIS_GROUP)
PhysicsService:CollisionGroupSetCollidable(GROUP, GROUP, Config.Runner.CollideWithPlayers)
PhysicsService:CollisionGroupSetCollidable(GROUP, DEBRIS_GROUP, false)

-- Muros invisibles del mapa (MapBuilder): solo paran a los personajes.
local LIMIT_GROUP = Config.Map.LimitGroup
PhysicsService:RegisterCollisionGroup(LIMIT_GROUP)
PhysicsService:CollisionGroupSetCollidable(LIMIT_GROUP, "Default", false)
PhysicsService:CollisionGroupSetCollidable(LIMIT_GROUP, DEBRIS_GROUP, false)
PhysicsService:CollisionGroupSetCollidable(LIMIT_GROUP, GROUP, true)

local function setGroup(instance)
	if instance:IsA("BasePart") then
		instance.CollisionGroup = GROUP
	end
end

local function onCharacter(character)
	-- Los accesorios y el rifle llegan despues que el cuerpo.
	character.DescendantAdded:Connect(setGroup)
	for _, instance in ipairs(character:GetDescendants()) do
		setGroup(instance)
	end
end

local function onPlayerAdded(player)
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)
end
