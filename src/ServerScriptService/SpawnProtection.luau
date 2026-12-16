--[[
	SpawnProtection.luau
	ModuleScript (servidor) que debe vivir en ServerScriptService.

	Implementa D-05: cada personaje nace con un escudo visible durante
	Config.Combat.RespawnInvulnerability segundos. Al entrar en la partida
	dura, ademas, mientras se leen las instrucciones.

	El propio ForceField es el estado: mientras exista, el personaje esta
	protegido. Roblox solo hace que frene TakeDamage, no Health = 0, asi
	que el rifle y las minas deben consultar isProtected ANTES de danar.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local Config = require(ReplicatedStorage:WaitForChild("Config"))

local instructions = Config.Instructions

local SpawnProtection = {}

-- Jugadores que aun leen las instrucciones por primera vez.
local reading = {}

local remotes = ReplicatedStorage:FindFirstChild("SniperRemotes")
if not remotes then
	remotes = Instance.new("Folder")
	remotes.Name = "SniperRemotes"
	remotes.Parent = ReplicatedStorage
end

local ClosedEvent = Instance.new("RemoteEvent")
ClosedEvent.Name = instructions.ClosedRemote
ClosedEvent.Parent = remotes
ClosedEvent.OnServerEvent:Connect(function(player)
	reading[player] = nil
end)


function SpawnProtection.isProtected(character)
	return character ~= nil and character:FindFirstChildOfClass("ForceField") ~= nil
end


-- El escudo largo solo vale sin salir a la pista: no sirve para correr.
local function waitForReader(player, character)
	local spawnZone = Config.Map.Spawn
	local limitZ = spawnZone.Z + spawnZone.Size.Z / 2 + instructions.CloseDistance
	local deadline = os.clock() + instructions.MaxTime
	while reading[player] and player.Character == character and os.clock() < deadline do
		local root = character:FindFirstChild("HumanoidRootPart")
		if root and root.Position.Z > limitZ then
			break
		end
		task.wait(0.25)
	end
	reading[player] = nil
end


local function protect(player, character)
	local duration = Config.Combat.RespawnInvulnerability or 0
	if duration <= 0 then
		return
	end

	local shield = Instance.new("ForceField")
	shield.Name = "ProteccionSalida"
	shield.Visible = true
	shield.Parent = character
	if reading[player] then
		waitForReader(player, character)
	end
	Debris:AddItem(shield, duration)
end


local function onPlayerAdded(player)
	reading[player] = instructions.Enabled or nil
	player.CharacterAdded:Connect(function(character)
		protect(player, character)
	end)
	if player.Character then
		task.spawn(protect, player, player.Character)
	end
end


Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(function(player)
	reading[player] = nil
end)
for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)
end


return SpawnProtection
