--[[
	PadIcons.luau
	ModuleScript (cliente) que debe vivir en StarterPlayerScripts.

	Dibuja los botones del mando conectado con sus colores: letras de Xbox o
	simbolos de PlayStation, gatillos, palancas y cruceta. Todo son marcos de
	interfaz: no hace falta subir imagenes a Roblox.

	PadIcons.row(parent, items, options) crea una fila. Cada elemento de
	items es { keys = { KeyCode, ... }, text = "Recargar" }.
]]

local Style = require(game:GetService("ReplicatedStorage"):WaitForChild("Style"))
local TouchControls = require(script.Parent:WaitForChild("TouchControls"))

local PadIcons = {}

local WHITE = Color3.new(1, 1, 1)
local BODY = Color3.fromRGB(58, 62, 70) -- plastico oscuro del mando
local METAL = Color3.fromRGB(222, 225, 230) -- gatillos

local XBOX = {
	ButtonA = Color3.fromRGB(62, 168, 52),
	ButtonB = Color3.fromRGB(214, 48, 44),
	ButtonX = Color3.fromRGB(32, 108, 214),
	ButtonY = Color3.fromRGB(236, 172, 16),
}
local PLAYSTATION = {
	ButtonA = Color3.fromRGB(124, 178, 232), -- cruz
	ButtonB = Color3.fromRGB(240, 92, 98), -- circulo
	ButtonX = Color3.fromRGB(226, 138, 196), -- cuadrado
	ButtonY = Color3.fromRGB(64, 204, 168), -- triangulo
}
local ARMS = {
	DPadUp = Vector2.new(0, -1),
	DPadDown = Vector2.new(0, 1),
	DPadLeft = Vector2.new(-1, 0),
	DPadRight = Vector2.new(1, 0),
}


-- Marco centrado. x, y: distancia al centro del icono, en pixeles.
local function piece(parent, x, y, width, height, color, round)
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.new(0.5, x, 0.5, y)
	frame.Size = UDim2.fromOffset(width, height)
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.ZIndex = parent.ZIndex
	if round then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, round)
		corner.Parent = frame
	end
	frame.Parent = parent
	return frame
end

local function letter(parent, text, size, color)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = text
	label.TextSize = size
	label.TextColor3 = color
	label.FontFace = Style.TITLE
	label.ZIndex = parent.ZIndex
	label.Parent = parent
end

local function line(parent, from, to, thickness, color)
	local middle, offset = (from + to) / 2, to - from
	local frame = piece(
		parent, middle.X, middle.Y, offset.Magnitude + thickness, thickness, color, thickness / 2
	)
	frame.Rotation = math.deg(math.atan2(offset.Y, offset.X))
end

-- Marco hueco: cuadrado o circulo de PlayStation.
local function outline(parent, size, thickness, color, round)
	local frame = piece(parent, 0, 0, size, size, color, round)
	frame.BackgroundTransparency = 1
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Parent = frame
end

local function drawSymbol(parent, name, size, color)
	local thickness = size * 0.09
	local reach = size * 0.2
	if name == "ButtonA" then
		line(parent, Vector2.new(-reach, -reach), Vector2.new(reach, reach), thickness, color)
		line(parent, Vector2.new(-reach, reach), Vector2.new(reach, -reach), thickness, color)
	elseif name == "ButtonB" then
		outline(parent, size * 0.46, thickness, color, size)
	elseif name == "ButtonX" then
		outline(parent, size * 0.4, thickness, color, 1)
	else
		local top = Vector2.new(0, -size * 0.27)
		local left = Vector2.new(-size * 0.25, size * 0.16)
		local right = Vector2.new(size * 0.25, size * 0.16)
		line(parent, top, left, thickness, color)
		line(parent, top, right, thickness, color)
		line(parent, left, right, thickness, color)
	end
end


function PadIcons.draw(parent, keyCode, size, zIndex)
	local name = keyCode.Name
	local isShoulder = XBOX[name] == nil and string.match(name, "^Button[LR][12]$") ~= nil
	local icon = Instance.new("Frame")
	icon.Name = name
	icon.BackgroundTransparency = 1
	icon.Size = UDim2.fromOffset(if isShoulder then size * 1.4 else size, size)
	icon.ZIndex = zIndex or 1

	if XBOX[name] then
		if TouchControls.isPlayStation() then
			piece(icon, 0, 0, size, size, BODY, size)
			drawSymbol(icon, name, size, PLAYSTATION[name])
		else
			letter(piece(icon, 0, 0, size, size, XBOX[name], size), TouchControls.keyName(keyCode), size * 0.66, WHITE)
		end
	elseif isShoulder then
		-- El gatillo es mas alto que el boton de encima.
		local isTrigger = string.sub(name, -1) == "2"
		local height = if isTrigger then size else size * 0.76
		letter(
			piece(icon, 0, 0, size * 1.4, height, METAL, if isTrigger then size * 0.38 else size * 0.22),
			TouchControls.keyName(keyCode), size * 0.52, Style.INK
		)
	elseif ARMS[name] then
		local arm = size * 0.34
		piece(icon, 0, 0, size, arm, BODY, 2)
		piece(icon, 0, 0, arm, size, BODY, 2)
		local at = ARMS[name] * (size - arm) / 2
		piece(icon, at.X, at.Y, arm, arm, Style.GREEN, 2)
	else
		-- Palanca: anillo, seta y su letra.
		piece(icon, 0, 0, size, size, METAL, size)
		letter(
			piece(icon, 0, 0, size * 0.78, size * 0.78, BODY, size),
			if name == "Thumbstick1" then "L" else "R", size * 0.5, WHITE
		)
	end

	icon.Parent = parent
	return icon
end


function PadIcons.row(parent, items, options)
	local row = Instance.new("Frame")
	row.Name = "Botones"
	row.BackgroundTransparency = 1
	row.Position = options.Position
	row.Size = options.Size
	row.Parent = parent

	local function list(holder, gap, align)
		local layout = Instance.new("UIListLayout")
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
		layout.HorizontalAlignment = align
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, gap)
		layout.Parent = holder
	end
	list(row, options.Gap, options.Align or Enum.HorizontalAlignment.Left)

	for index, item in ipairs(items) do
		local group = Instance.new("Frame")
		group.BackgroundTransparency = 1
		group.AutomaticSize = Enum.AutomaticSize.X
		group.Size = UDim2.new(0, 0, 1, 0)
		group.LayoutOrder = index
		group.Parent = row
		list(group, 5, Enum.HorizontalAlignment.Left)

		for order, keyCode in ipairs(item.keys) do
			PadIcons.draw(group, keyCode, options.IconSize).LayoutOrder = order
		end
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.AutomaticSize = Enum.AutomaticSize.X
		label.Size = UDim2.new(0, 0, 1, 0)
		label.LayoutOrder = 10
		label.Text = item.text
		label.TextSize = options.TextSize
		label.TextColor3 = options.Color
		label.FontFace = options.Font
		label.Parent = group
	end
	return row
end


return PadIcons
