--[[
	PrisonClient.client.luau
	LocalScript que debe vivir en StarterPlayerScripts.

	Pinta los carteles gigantes (tag "Cartel", dibujo en PosterArt) y mueve
	los reflectores de las torres de vigilancia (tag "Reflector"). Solo
	aspecto.
]]

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local PosterArt = require(script.Parent:WaitForChild("PosterArt"))

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local posters = Config.Posters
local prison = Config.Prison


----------------------------------------------------------------------
-- Carteles
----------------------------------------------------------------------
-- Cuelga de PlayerGui: dentro de Workspace, Roblox no dibuja el 3D.
local function paintFace(panel, face)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "CaraCartel"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = posters.CanvasSize
	gui.LightInfluence = 0 -- se lee igual con los graficos al minimo
	gui.Brightness = posters.Brightness
	gui.MaxDistance = 4000
	gui.ResetOnSpawn = false
	gui.Adornee = panel
	gui.Parent = playerGui
	PosterArt.draw(gui, panel:GetAttribute("Imagen") or 1)
end

local function onPoster(panel)
	paintFace(panel, Enum.NormalId.Front)
	if panel:GetAttribute("DosCaras") then
		paintFace(panel, Enum.NormalId.Back)
	end
end

CollectionService:GetInstanceAddedSignal("Cartel"):Connect(onPoster)
for _, panel in ipairs(CollectionService:GetTagged("Cartel")) do
	onPoster(panel)
end


----------------------------------------------------------------------
-- Reflectores
----------------------------------------------------------------------
local sweep = math.rad(prison.SearchSweep)
RunService.Heartbeat:Connect(function()
	if GuiService.ReducedMotionEnabled then
		return
	end
	local now = os.clock() * prison.SearchSpeed
	for index, head in ipairs(CollectionService:GetTagged("Reflector")) do
		local center = head:GetAttribute("Centro")
		if center then
			head.CFrame = CFrame.new(center.Position)
				* CFrame.Angles(0, math.sin(now + index * 1.7) * sweep, 0) * center.Rotation
		end
	end
end)
