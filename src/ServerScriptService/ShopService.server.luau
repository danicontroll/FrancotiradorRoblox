--[[
	ShopService.server.luau
	Script que debe vivir en ServerScriptService.

	Entrega lo que se compra con Robux. Roblox cobra y llama a ProcessReceipt;
	si aqui no se responde PurchaseGranted, vuelve a llamar mas tarde. El
	cliente solo abre la ventana de compra: no puede pedir el escudo.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local ShieldService = require(script.Parent:WaitForChild("ShieldService"))

-- Compras ya entregadas: Roblox puede repetir el mismo aviso.
local delivered = {}

MarketplaceService.ProcessReceipt = function(receipt)
	if delivered[receipt.PurchaseId] then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	-- Si ya salio, Roblox lo repite cuando vuelva a entrar.
	if not player or receipt.ProductId ~= Config.Shield.ProductId then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	ShieldService.add(player)
	delivered[receipt.PurchaseId] = true
	print(string.format("[ShopService] Escudo entregado a %s.", player.Name))
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

if Config.Shield.ProductId == 0 then
	warn("[ShopService] Falta Config.Shield.ProductId: el escudo no esta a la venta.")
else
	print("[ShopService] Tienda lista.")
end
