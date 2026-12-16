--[[
	SpawnProtection.luau
	ModuleScript (servidor) que debe vivir en ServerScriptService.

	Implementa D-05: cada personaje nace con un escudo visible durante
	Config.Combat.RespawnInvulnerability segundos.

	El propio ForceField es el estado: mientras exista, el personaje esta
	protegido. Roblox solo hace que frene TakeDamage, no Health = 0, asi
	que el rifle y las minas deben consultar isProtected ANTES de danar.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local Config = require(ReplicatedStorage:WaitForChild("Config"))

local SpawnProtection = {}


function SpawnProtection.isProtected(character)
	return character ~= nil and character:FindFirstChildOfClass("ForceField") ~= nil
end


local function protect(character)
	local duration = Config.Combat.RespawnInvulnerability or 0
	if duration <= 0 then
		return
	end

	local shield = Instance.new("ForceField")
	shield.Name = "ProteccionSalida"
	shield.Visible = true
	shield.Parent = character
	Debris:AddItem(shield, duration)
end


local function onPlayerAdded(player)
	player.CharacterAdded:Connect(protect)
	if player.Character then
		protect(player.Character)
	end
end


Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)
end


return SpawnProtection
