--[[
	PrisonClient.client.luau
	LocalScript que debe vivir en StarterPlayerScripts.

	Pone la imagen de los carteles gigantes (tag "Cartel") y mueve los
	reflectores de las torres de vigilancia (tag "Reflector"). Solo aspecto.

	De donde sale cada imagen:
	  1) Config.Posters.Images, si tiene el ID de la imagen en Roblox.
	  2) Si no, y solo en Studio: la copia que generar_place.ps1 mete en
	     ReplicatedStorage.CartelesDatos. No se usa en el juego publicado:
	     lo que ven los jugadores debe pasar por la revision de Roblox.
	  3) Si no, el lema en texto.
]]

local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Style = require(ReplicatedStorage:WaitForChild("Style"))

local posters = Config.Posters
local prison = Config.Prison


----------------------------------------------------------------------
-- Copia para Studio: "ancho;alto;paleta;" y los pixeles en base64, a
-- 4 bits por pixel, repartidos en varios StringValue.
----------------------------------------------------------------------
local function decodeBase64(text)
	local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	local values = table.create(256, 0)
	for index = 1, #alphabet do
		values[string.byte(alphabet, index)] = index - 1
	end
	local result = buffer.create(#text // 4 * 3)
	local target = 0
	for index = 1, #text - 3, 4 do
		local a, b, c, d = string.byte(text, index, index + 3)
		local value = values[a] * 262144 + values[b] * 4096 + values[c] * 64 + values[d]
		buffer.writeu8(result, target, value // 65536)
		buffer.writeu8(result, target + 1, value // 256 % 256)
		buffer.writeu8(result, target + 2, value % 256)
		target += 3
	end
	return result
end

local function loadStudioCopy(image)
	local data = ReplicatedStorage:FindFirstChild("CartelesDatos")
	local source = data and data:FindFirstChild("Cartel_" .. image)
	if not source then
		return nil
	end
	local parts = {}
	for index = 1, #source:GetChildren() do
		parts[index] = source:WaitForChild("Parte_" .. index).Value
	end
	local width, height, palette, encoded = string.match(table.concat(parts), "^(%d+);(%d+);(%x+);(.+)$")
	width, height = tonumber(width), tonumber(height)

	local colors = {}
	for index = 0, 15 do
		local red = tonumber(string.sub(palette, index * 6 + 1, index * 6 + 2), 16)
		local green = tonumber(string.sub(palette, index * 6 + 3, index * 6 + 4), 16)
		local blue = tonumber(string.sub(palette, index * 6 + 5, index * 6 + 6), 16)
		colors[index] = 4278190080 + blue * 65536 + green * 256 + red -- opaco, RGBA
	end

	local packed = decodeBase64(encoded)
	local pixels = buffer.create(width * height * 4)
	for index = 0, width * height / 2 - 1 do
		local pair = buffer.readu8(packed, index)
		buffer.writeu32(pixels, index * 8, colors[pair // 16])
		buffer.writeu32(pixels, index * 8 + 4, colors[pair % 16])
	end

	local editable = AssetService:CreateEditableImage({ Size = Vector2.new(width, height) })
	editable:WritePixelsBuffer(Vector2.zero, Vector2.new(width, height), pixels)
	return Content.fromObject(editable)
end


----------------------------------------------------------------------
-- Carteles
----------------------------------------------------------------------
local contents = {}

local function getContent(image)
	if contents[image] == nil then
		contents[image] = false
		local id = posters.Images[image]
		if id and id ~= "" then
			contents[image] = Content.fromUri(id)
		elseif RunService:IsStudio() then
			local ok, result = pcall(loadStudioCopy, image)
			if ok then
				contents[image] = result or false
			else
				warn("[PrisonClient] No se pudo crear la imagen " .. image .. ": " .. tostring(result))
			end
		end
	end
	return contents[image]
end

local function newText(parent, text, color, y, height)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(0.06, y)
	label.Size = UDim2.fromScale(0.88, height)
	label.Text = text
	label.TextColor3 = color
	label.FontFace = Style.TITLE
	label.TextScaled = true
	label.Parent = parent
end

-- La luz de los focos: fuerte abajo y cada vez menos hacia arriba.
local function addShade(object)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(
		Color3.new(posters.TopShade, posters.TopShade, posters.TopShade), Color3.new(1, 1, 1)
	)
	gradient.Parent = object
end

local function paintFace(panel, face, content)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "CaraCartel"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(480, 640)
	gui.LightInfluence = 0 -- se lee igual con los graficos al minimo
	gui.MaxDistance = 4000
	gui.Parent = panel
	if content then
		local picture = Instance.new("ImageLabel")
		picture.Size = UDim2.fromScale(1, 1)
		picture.BorderSizePixel = 0
		picture.BackgroundColor3 = posters.PaperColor
		picture.ImageContent = content
		picture.Parent = gui
		addShade(picture)
	else
		local paper = Instance.new("Frame")
		paper.Size = UDim2.fromScale(1, 1)
		paper.BorderSizePixel = 0
		paper.BackgroundColor3 = posters.PaperColor
		paper.Parent = gui
		addShade(paper)
		newText(paper, posters.FallbackTop, Color3.fromRGB(24, 22, 26), 0.2, 0.2)
		newText(paper, posters.FallbackMain, posters.InkColor, 0.42, 0.34)
	end
end

local function onPoster(panel)
	local content = getContent(panel:GetAttribute("Imagen") or 1)
	paintFace(panel, Enum.NormalId.Front, content)
	if panel:GetAttribute("DosCaras") then
		paintFace(panel, Enum.NormalId.Back, content)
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
