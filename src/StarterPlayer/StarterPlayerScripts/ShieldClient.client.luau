--[[
	ShieldClient.client.luau
	LocalScript que debe vivir en StarterPlayerScripts.

	Boton para comprar el escudo (solo en la salida, sin escudo y sin ser el
	francotirador) y cuenta atras mientras dura. Solo abre la ventana de
	compra de Roblox: lo entrega el servidor (ShopService).
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Style = require(ReplicatedStorage:WaitForChild("Style"))
local TouchControls = require(script.Parent:WaitForChild("TouchControls"))
local settings = Config.Shield

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("SniperRemotes")
local ROBUX = utf8.char(0xE002) -- simbolo de Robux en las letras de Roblox

local spawnZone = Config.Map.Spawn
local limitZ = spawnZone.Z + spawnZone.Size.Z / 2 + settings.BuyDistance


----------------------------------------------------------------------
-- Interfaz: a media altura en el borde derecho
----------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "ShieldHUD"
gui.ResetOnSpawn = false
gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
gui.DisplayOrder = 11
gui.Parent = player:WaitForChild("PlayerGui")
TouchControls.fitTv(gui)

local function newPill(class, name, height)
	local pill = Instance.new(class)
	pill.Name = name
	pill.AnchorPoint = Vector2.new(1, 0.5)
	pill.Position = UDim2.new(1 - TouchControls.tvMargin(), -16, 0.5, 0)
	pill.Size = UDim2.fromOffset(196, height)
	pill.TextSize = 15
	pill.Visible = false
	Style.pill(pill, settings.Color)
	pill.Parent = gui
	return pill
end

local button = newPill("TextButton", "Comprar", 54)
local timer = newPill("TextLabel", "Tiempo", 36)

local price = settings.Price

local function refreshText()
	local key = ""
	if TouchControls.isGamepad() then
		key = "  (Cruceta abajo)"
	elseif not TouchControls.isTouch() then
		key = "  (" .. settings.Key.Name .. ")"
	end
	button.Text = string.format("ESCUDO %d MIN\n%s %d%s", settings.Duration / 60, ROBUX, price, key)
end


----------------------------------------------------------------------
-- Estado
----------------------------------------------------------------------
local function canBuy()
	if settings.ProductId == 0 or player:GetAttribute("Escudo") then
		return false
	end
	if remotes:GetAttribute("FrancotiradorId") == player.UserId then
		return false
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return root ~= nil and humanoid ~= nil and humanoid.Health > 0 and root.Position.Z <= limitZ
end

local function refresh()
	local left = player:GetAttribute("Escudo")
	timer.Visible = left ~= nil
	if left then
		timer.Text = string.format("ESCUDO  %d:%02d", left // 60, left % 60)
		timer.TextColor3 = if left <= settings.WarnTime then settings.WarnColor else Style.WHITE
	end
	button.Visible = canBuy()
end

local function buy()
	if canBuy() then
		MarketplaceService:PromptProductPurchase(player, settings.ProductId)
	end
end

button.Activated:Connect(buy)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed
		and (input.KeyCode == settings.Key or input.KeyCode == Config.Gamepad.Keys.Shield)
	then
		buy()
	end
end)
player:GetAttributeChangedSignal("Escudo"):Connect(refresh)
TouchControls.onChanged(refreshText)
refreshText()

task.spawn(function()
	while true do
		refresh()
		task.wait(0.25)
	end
end)

-- El precio que se ensena es el que de verdad cobra Roblox.
if settings.ProductId ~= 0 then
	local ok, info = pcall(function()
		return MarketplaceService:GetProductInfoAsync(settings.ProductId, Enum.InfoType.Product)
	end)
	if ok and info.PriceInRobux then
		price = info.PriceInRobux
		refreshText()
	else
		warn("[ShieldClient] No se pudo leer el precio: " .. tostring(info))
	end
end
print("[ShieldClient] Escudo listo (v" .. Config.Version .. ").")
