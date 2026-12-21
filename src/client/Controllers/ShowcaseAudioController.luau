--!strict
-- ShowcaseAudioController.luau — Audio dedicado del Modo Showcase / Tráiler.
-- Silencia la música normal del gameplay, reproduce la pista andina del tráiler (fade-in 1.5 s / fade-out 2.0 s),
-- aplica EQ + Reverb cavernoso en las Catacumbas / Profundidades y SFX sutil por tarjeta.

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local ShowcaseAudioController = {}

-- ⬇⬇ CAMBIA AQUÍ la pista andina (quena / charango / bombos) si quieres probar otra ⬇⬇
local ANDEAN_TRAILER_MUSIC_ID = "rbxassetid://9112775175" -- reutiliza la pista andina ya configurada en SoundController (Plaza)
-- SFX suave al aparecer cada tarjeta (campana / chispazo metálico / viento). Reemplazable.
local CARD_SFX_ID = "rbxassetid://12222084"

local MUSIC_VOLUME = 0.62
local SWELL_VOLUME = 0.88

local musicGroup: SoundGroup? = nil
local eq: EqualizerSoundEffect? = nil
local reverb: ReverbSoundEffect? = nil
local music: Sound? = nil
local gameplayGroup: SoundGroup? = nil
local gameplaySavedVolume = 1.0

local ENV_PRESETS = {
	Surface = { Decay = 1.8, Wet = -14, Dry = -2, Low = 2, Mid = 0, High = -2 },
	Cave = { Decay = 5.6, Wet = -4, Dry = -3, Low = 5, Mid = -1, High = -7 },
}

local function tween(inst: Instance, t: number, props: { [string]: any })
	TweenService:Create(inst, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), props):Play()
end

local function ensureGroup()
	if musicGroup and musicGroup.Parent then
		return
	end
	local g = Instance.new("SoundGroup")
	g.Name = "ShowcaseMusicGroup"
	g.Volume = 1
	g.Parent = SoundService

	local e = Instance.new("EqualizerSoundEffect")
	e.LowGain = ENV_PRESETS.Surface.Low
	e.MidGain = ENV_PRESETS.Surface.Mid
	e.HighGain = ENV_PRESETS.Surface.High
	e.Parent = g

	local r = Instance.new("ReverbSoundEffect")
	r.DecayTime = ENV_PRESETS.Surface.Decay
	r.Density = 0.85
	r.Diffusion = 0.85
	r.DryLevel = ENV_PRESETS.Surface.Dry
	r.WetLevel = ENV_PRESETS.Surface.Wet
	r.Parent = g

	musicGroup, eq, reverb = g, e, r
end

function ShowcaseAudioController.Start()
	ensureGroup()
	gameplayGroup = SoundService:FindFirstChild("CazadoresMusicGroup") :: SoundGroup?
	if gameplayGroup then
		gameplaySavedVolume = gameplayGroup.Volume
		tween(gameplayGroup, 0.6, { Volume = 0 })
	end
	if music then
		music:Destroy()
	end
	local s = Instance.new("Sound")
	s.Name = "ShowcaseTrailerMusic"
	s.SoundId = ANDEAN_TRAILER_MUSIC_ID
	s.Looped = true
	s.Volume = 0
	s.SoundGroup = musicGroup
	s.Parent = SoundService
	s:Play()
	tween(s, 1.5, { Volume = MUSIC_VOLUME }) -- fade-in 1.5 s
	music = s
end

function ShowcaseAudioController.SetEnvironment(name: string)
	local p = ENV_PRESETS[name] or ENV_PRESETS.Surface
	if reverb then
		tween(reverb, 1.4, { DecayTime = p.Decay, WetLevel = p.Wet, DryLevel = p.Dry })
	end
	if eq then
		tween(eq, 1.4, { LowGain = p.Low, MidGain = p.Mid, HighGain = p.High })
	end
end

function ShowcaseAudioController.Swell()
	if music then
		tween(music, 2.0, { Volume = SWELL_VOLUME })
	end
end

function ShowcaseAudioController.CardSfx()
	local s = Instance.new("Sound")
	s.SoundId = CARD_SFX_ID
	s.Volume = 0.35
	s.PlaybackSpeed = 0.95 + math.random() * 0.12
	s.Parent = SoundService
	s:Play()
	task.delay(3, function()
		s:Destroy()
	end)
end

-- fast = true -> salida inmediata (Esc); false -> fade-out limpio de 2.0 s
function ShowcaseAudioController.Stop(fast: boolean)
	local m = music
	music = nil
	local fade = if fast then 0.25 else 2.0
	if m then
		tween(m, fade, { Volume = 0 })
		task.delay(fade + 0.1, function()
			m:Destroy()
		end)
	end
	local gg = gameplayGroup
	gameplayGroup = nil
	task.delay(if fast then 0.1 else 0.8, function()
		if gg and gg.Parent then
			tween(gg, 1.0, { Volume = gameplaySavedVolume })
		end
		ShowcaseAudioController.SetEnvironment("Surface")
	end)
end

-- Fade-out de la música del tráiler sin restaurar aún el gameplay (cierre comercial)
function ShowcaseAudioController.FadeOutMusic()
	if music then
		tween(music, 2.0, { Volume = 0 })
	end
end

return ShowcaseAudioController
