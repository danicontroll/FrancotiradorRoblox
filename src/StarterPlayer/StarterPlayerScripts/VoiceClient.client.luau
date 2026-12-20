--[[
	VoiceClient.client.luau
	LocalScript que debe vivir en StarterPlayerScripts.

	La voz del dictador: dice "Has ganado 10 puntos" a quien los gana.
	La genera Roblox (AudioTextToSpeech): no hay audios que subir y vale para
	cualquier cantidad. Suena grave y con eco de plaza, como por megafonia.

	Puntos seguidos se dicen juntos, para que las frases no se pisen. Si
	Roblox no puede generar la voz, queda el sonido de puntos de SoundClient.
	Todo se ajusta en Config.Audio.Voice.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local voice = Config.Audio.Voice
if not (Config.Audio.Enabled and voice.Enabled) then
	return
end


----------------------------------------------------------------------
-- Megafonia: voz > ecualizador > distorsion > eco > altavoces
----------------------------------------------------------------------
local folder = Instance.new("Folder")
folder.Name = "VozDictador"
folder.Parent = SoundService

local function newPart(class, properties)
	local part = Instance.new(class)
	for name, value in pairs(properties) do
		part[name] = value
	end
	part.Parent = folder
	return part
end

local function connect(source, target)
	local wire = Instance.new("Wire")
	wire.SourceInstance = source
	wire.TargetInstance = target
	wire.Parent = target
end

local equalizer = newPart("AudioEqualizer", voice.Equalizer)
local distortion = newPart("AudioDistortion", voice.Distortion)
local reverb = newPart("AudioReverb", voice.Reverb)
local output = newPart("AudioDeviceOutput", {})
connect(equalizer, distortion)
connect(distortion, reverb)
connect(reverb, output)


----------------------------------------------------------------------
-- Frases: cada cantidad se genera una vez y se guarda
----------------------------------------------------------------------
local phrases = {}

-- Puede tardar. Devuelve nil si Roblox no la ha podido generar.
local function getPhrase(amount)
	local speech = phrases[amount]
	if not speech then
		speech = newPart("AudioTextToSpeech", {
			Name = "Puntos" .. amount,
			AutoLocalize = false, -- siempre en espanol, como el resto del juego
			VoiceId = voice.VoiceId,
			Pitch = voice.Pitch,
			Speed = voice.Speed,
			Volume = voice.Volume,
			Text = string.format(voice.Text, amount),
		})
		connect(speech, equalizer)
		phrases[amount] = speech
	end
	if not speech.IsLoaded then
		local ok, status = pcall(speech.LoadAsync, speech)
		if not ok or status ~= Enum.AssetFetchStatus.Success then
			return nil
		end
	end
	return speech
end


----------------------------------------------------------------------
-- Hablar
----------------------------------------------------------------------
local pending = 0
local speaking = false

local function speakPending()
	speaking = true
	while pending > 0 do
		task.wait(voice.GatherTime)
		local amount = pending
		pending = 0
		local askedAt = os.clock()
		local speech = getPhrase(amount)
		-- Una frase que llega tarde ya no se entiende.
		if speech and os.clock() - askedAt < voice.MaxDelay then
			speech.TimePosition = 0
			speech:Play()
			task.wait(speech.TimeLength + voice.Pause)
		end
	end
	speaking = false
end

local remotes = ReplicatedStorage:WaitForChild("SniperRemotes")
remotes:WaitForChild("ScoreNotice").OnClientEvent:Connect(function(amount)
	pending += amount
	if not speaking then
		speakPending()
	end
end)

-- Las cantidades mas comunes, listas desde el principio.
local ready = 0
for _, amount in ipairs(voice.Preload) do
	if getPhrase(amount) then
		ready += 1
	end
end
print(string.format("[VoiceClient] Voz lista: %d de %d frases (v%s).", ready, #voice.Preload, Config.Version))
