--[[
	Style.luau
	ModuleScript en ReplicatedStorage. Tipografia, colores y botones del
	juego en un solo sitio: lo usan los carteles del mapa y todos los HUD.

	Estilo: letra geometrica muy gruesa, papel crema, tinta negra, un solo
	acento verde neon, botones en pildora y un estallido de picos detras del
	boton principal.
]]

local Style = {}

local FAMILY = "rbxasset://fonts/families/Montserrat.json"
Style.TITLE = Font.new(FAMILY, Enum.FontWeight.Heavy)
Style.BODY = Font.new(FAMILY, Enum.FontWeight.Medium)

Style.INK = Color3.fromRGB(17, 19, 22)
Style.PAPER = Color3.fromRGB(243, 238, 226)
Style.GREEN = Color3.fromRGB(88, 226, 20)
Style.DARK_GREEN = Color3.fromRGB(34, 122, 12) -- el verde que se lee sobre papel
Style.WHITE = Color3.fromRGB(250, 250, 246)


-- Pildora negra con borde. accent: color del borde (verde por defecto).
function Style.pill(button, accent)
	button.BackgroundColor3 = Style.INK
	button.BackgroundTransparency = 0.08
	button.BorderSizePixel = 0
	button.TextColor3 = Style.WHITE
	button.FontFace = Style.TITLE

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = button

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = accent or Style.GREEN
	stroke.Thickness = 2
	stroke.Parent = button
end


-- Estallido verde detras de un boton: cuadrados girados que asoman por el
-- borde como picos. Debe llamarse con el boton ya colocado en su padre.
function Style.burst(button)
	local holder = Instance.new("Frame")
	holder.Name = "Estallido"
	holder.AnchorPoint = button.AnchorPoint
	holder.Position = button.Position
	holder.Size = button.Size
	holder.BackgroundTransparency = 1
	holder.ZIndex = button.ZIndex
	button.ZIndex += 1
	holder.Parent = button.Parent

	local rng = Random.new(7) -- siempre el mismo dibujo
	local function spike(x, y, size, turn)
		local part = Instance.new("Frame")
		part.AnchorPoint = Vector2.new(0.5, 0.5)
		part.Position = UDim2.fromScale(x, y)
		part.Size = UDim2.fromOffset(size, size)
		part.Rotation = 45 + turn
		part.BackgroundColor3 = Style.GREEN
		part.BorderSizePixel = 0
		part.ZIndex = holder.ZIndex
		part.Parent = holder
	end
	for index = 0, 10 do
		local x = 0.04 + index * 0.092
		spike(x, 0.14, rng:NextNumber(15, 25), rng:NextNumber(-16, 16))
		spike(x, 0.86, rng:NextNumber(15, 25), rng:NextNumber(-16, 16))
	end
	for _, x in ipairs({ 0.01, 0.99 }) do
		spike(x, 0.5, 30, 0)
	end
	return holder
end


return Style
