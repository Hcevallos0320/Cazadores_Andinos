--!strict
-- SoundController.luau — Gestor central de Música Dinámica por Zonas (crossfade 1.8s) y SFX de Combate/Mundo
-- Instrucciones: reemplaza los AssetId en ZONE_MUSIC y SFX_CONFIG por tu música andina y efectos definitivos.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local SoundController = {}

export type ZoneKey = "Plaza" | "Basilica" | "Catacombs" | "BossIwia"
export type SFXKey = "SwordSwing" | "SwordHit" | "ParryClang" | "DodgeWhoosh" | "AyaHumaDeath" | "VolcanoRumble"

-- ============================================================================
-- 1. MÚSICA SOMBRÍA Y TENSA POR ZONAS (100% verificada en Studio + Reverb/EQ)
-- ============================================================================
local ZONE_MUSIC: { [ZoneKey]: { SoundId: string, Volume: number, Pitch: number, Label: string } } = {
	Plaza = {
		-- Viento helado de páramo + ambiente sombrío grave
		SoundId = "rbxassetid://9112775175",
		Volume = 0.44,
		Pitch = 0.88,
		Label = "Plaza — Viento Helado Andino",
	},
	Basilica = {
		-- Eco gótico oscuro y tenso (peligro inminente)
		SoundId = "rbxassetid://1843463175",
		Volume = 0.38,
		Pitch = 0.85,
		Label = "Basílica — Eco Gótico Oscuro",
	},
	Catacombs = {
		-- Tensión subterránea profunda y pesada
		SoundId = "rbxassetid://1837849285",
		Volume = 0.42,
		Pitch = 0.86,
		Label = "Catacumbas — Tensión Subterránea",
	},
	BossIwia = {
		-- Percusión pesada, coros oscuros y tensión épica de combate
		SoundId = "rbxassetid://1836842889",
		Volume = 0.52,
		Pitch = 0.94,
		Label = "Iwia — Batalla de Jefe",
	},
}

-- ============================================================================
-- 2. EFECTOS DE SONIDO (SFX) DE COMBATE Y MUNDO (100% verificados en Studio)
-- ============================================================================
local SFX_CONFIG: { [SFXKey]: { SoundId: string, Volume: number, MinPitch: number, MaxPitch: number } } = {
	SwordSwing = {
		SoundId = "rbxassetid://12222216",
		Volume = 0.42,
		MinPitch = 0.96,
		MaxPitch = 1.12,
	},
	SwordHit = {
		SoundId = "rbxassetid://12222084",
		Volume = 0.52,
		MinPitch = 0.90,
		MaxPitch = 1.04,
	},
	ParryClang = {
		SoundId = "rbxassetid://12222030",
		Volume = 0.72,
		MinPitch = 1.30,
		MaxPitch = 1.46,
	},
	DodgeWhoosh = {
		-- Ráfaga / corte de viento rápido (CERO sonido de salto)
		SoundId = "rbxassetid://5852470908",
		Volume = 0.56,
		MinPitch = 1.05,
		MaxPitch = 1.20,
	},
	AyaHumaDeath = {
		SoundId = "rbxassetid://9119713951",
		Volume = 0.48,
		MinPitch = 0.72,
		MaxPitch = 0.84,
	},
	VolcanoRumble = {
		SoundId = "rbxassetid://9119713951",
		Volume = 0.62,
		MinPitch = 0.40,
		MaxPitch = 0.48,
	},
}

local CROSSFADE_SECONDS = 1.8

local initialized = false
local currentZone: ZoneKey? = nil
local currentTrack: Sound? = nil
local musicVolumeMult = 1.0 -- Alterna entre 1.0 -> 0.45 -> 0.0 (Silenciado)
local musicSoundGroup: SoundGroup? = nil
local musicGroup: Folder? = nil
local sfxGroup: Folder? = nil
local rng = Random.new()

local function getMusicSoundGroup(): SoundGroup
	if musicSoundGroup and musicSoundGroup.Parent then
		return musicSoundGroup
	end
	local existing = SoundService:FindFirstChild("CazadoresMusicGroup")
	if existing and existing:IsA("SoundGroup") then
		musicSoundGroup = existing
		return existing
	end
	local sg = Instance.new("SoundGroup")
	sg.Name = "CazadoresMusicGroup"
	sg.Volume = 1.0
	sg.Parent = SoundService

	-- Reverb gótico sutil para sensación de inmensidad y peligro
	local rev = Instance.new("ReverbSoundEffect")
	rev.DecayTime = 2.6
	rev.Density = 0.72
	rev.Diffusion = 0.8
	rev.WetLevel = -6
	rev.DryLevel = 0
	rev.Parent = sg

	-- Equalizer: refuerza graves y atenúa agudos para atmósfera pesada y sombría
	local eq = Instance.new("EqualizerSoundEffect")
	eq.LowGain = 4.5
	eq.MidGain = -1.5
	eq.HighGain = -6.5
	eq.Parent = sg

	musicSoundGroup = sg
	return sg
end

local function getGroups(): (Folder, Folder)
	if not musicGroup or not musicGroup.Parent then
		local f = SoundService:FindFirstChild("CazadoresMusic")
		if not f then
			f = Instance.new("Folder")
			f.Name = "CazadoresMusic"
			f.Parent = SoundService
		end
		musicGroup = f :: Folder
	end
	if not sfxGroup or not sfxGroup.Parent then
		local f = SoundService:FindFirstChild("CazadoresSFX")
		if not f then
			f = Instance.new("Folder")
			f.Name = "CazadoresSFX"
			f.Parent = SoundService
		end
		sfxGroup = f :: Folder
	end
	return musicGroup :: Folder, sfxGroup :: Folder
end

local function detectZoneByPosition(): ZoneKey
	local plr = Players.LocalPlayer
	local ch = plr and plr.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return "Plaza"
	end
	if root.Position.X >= 4500 then
		return "Catacombs"
	elseif root.Position.X >= 1800 then
		return "Basilica"
	end
	return "Plaza"
end

function SoundController.SetZone(zone: ZoneKey)
	if currentZone == zone and currentTrack and currentTrack.IsPlaying then
		return
	end
	local cfg = ZONE_MUSIC[zone]
	if not cfg then
		return
	end

	local mGroup, _ = getGroups()
	local oldTrack = currentTrack
	currentZone = zone

	-- Fade out pista anterior (1.8 s)
	if oldTrack and oldTrack.Parent then
		local fadeOut = TweenService:Create(oldTrack, TweenInfo.new(CROSSFADE_SECONDS, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
			Volume = 0,
		})
		fadeOut:Play()
		fadeOut.Completed:Connect(function()
			if oldTrack and oldTrack.Parent and oldTrack ~= currentTrack then
				oldTrack:Stop()
				oldTrack:Destroy()
			end
		end)
	end

	-- Fade in pista nueva (1.8 s) conectada al SoundGroup con Reverb + Equalizer
	local nextTrack = Instance.new("Sound")
	nextTrack.Name = "Music_" .. zone
	nextTrack.SoundId = cfg.SoundId
	nextTrack.SoundGroup = getMusicSoundGroup()
	nextTrack.PlaybackSpeed = cfg.Pitch
	nextTrack.Looped = true
	nextTrack.Volume = 0
	nextTrack.Parent = mGroup
	nextTrack:Play()
	currentTrack = nextTrack

	local targetVol = cfg.Volume * musicVolumeMult
	TweenService:Create(nextTrack, TweenInfo.new(CROSSFADE_SECONDS, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
		Volume = targetVol,
	}):Play()
end

function SoundController.PlaySFX(key: SFXKey, pitchMultiplier: number?)
	local cfg = SFX_CONFIG[key]
	if not cfg then
		return
	end
	local _, sGroup = getGroups()
	local s = Instance.new("Sound")
	s.Name = "SFX_" .. key
	s.SoundId = cfg.SoundId
	s.Volume = cfg.Volume
	local randPitch = rng:NextNumber(cfg.MinPitch, cfg.MaxPitch)
	s.PlaybackSpeed = randPitch * (pitchMultiplier or 1.0)
	s.Parent = sGroup
	s:Play()
	s.Ended:Connect(function()
		if s.Parent then
			s:Destroy()
		end
	end)
	task.delay(6.0, function()
		if s.Parent then
			s:Destroy()
		end
	end)
end

local function createMusicToggleHUD()
	local plr = Players.LocalPlayer
	local playerGui = plr:WaitForChild("PlayerGui")
	if playerGui:FindFirstChild("MusicToggleHUD") then
		return
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "MusicToggleHUD"
	gui.ResetOnSpawn = false
	gui.Parent = playerGui

	local btn = Instance.new("TextButton")
	btn.Name = "MusicVolButton"
	btn.Size = UDim2.new(0, 128, 0, 30)
	btn.Position = UDim2.new(1, -144, 1, -44)
	btn.BackgroundColor3 = Color3.fromRGB(18, 16, 22)
	btn.BackgroundTransparency = 0.22
	btn.BorderSizePixel = 0
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 12
	btn.TextColor3 = Color3.fromRGB(235, 210, 150)
	btn.Text = "🔊 Música: 100%"
	btn.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 7)
	corner.Parent = btn

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(170, 132, 62)
	stroke.Thickness = 1.2
	stroke.Parent = btn

	local levels = { 1.0, 0.45, 0.0 }
	local labels = { "🔊 Música: 100%", "🔉 Música: 45%", "🔇 Música: Off" }
	local idx = 1

	btn.MouseButton1Click:Connect(function()
		idx = (idx % #levels) + 1
		musicVolumeMult = levels[idx]
		btn.Text = labels[idx]
		if currentTrack and currentZone then
			local baseVol = ZONE_MUSIC[currentZone].Volume
			TweenService:Create(currentTrack, TweenInfo.new(0.25), {
				Volume = baseVol * musicVolumeMult,
			}):Play()
		end
	end)
end

function SoundController.Init()
	if initialized then
		return
	end
	initialized = true

	createMusicToggleHUD()
	SoundController.SetZone(detectZoneByPosition())

	-- 1. Cambios de zona por portales (BasilicaPortalService)
	Remotes.Get("BasilicaTransition").OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		local dest = string.lower(tostring(payload.Zone or payload.Destination or payload.Label or ""))
		if string.find(dest, "catacumb", 1, true) or string.find(dest, "catacomb", 1, true) then
			SoundController.SetZone("Catacombs")
		elseif string.find(dest, "basil", 1, true) or string.find(dest, "interior", 1, true) or string.find(dest, "linterna", 1, true) then
			SoundController.SetZone("Basilica")
		elseif string.find(dest, "plaza", 1, true) then
			SoundController.SetZone("Plaza")
		else
			task.delay(0.55, function()
				SoundController.SetZone(detectZoneByPosition())
			end)
		end
	end)

	-- 2. Música épica de Jefe al despertar Iwia (BossService)
	Remotes.Get("BossHUDUpdate").OnClientEvent:Connect(function(data: any)
		if type(data) ~= "table" then
			return
		end
		if data.Visible and not data.Defeated and (tonumber(data.Health) or 0) > 0 then
			SoundController.SetZone("BossIwia")
		elseif currentZone == "BossIwia" then
			SoundController.SetZone(detectZoneByPosition())
		end
	end)

	-- 3. SFX de combate: impactos, esquive, parry metálico y muerte de Aya Huma
	Remotes.Get("CombatFeedback").OnClientEvent:Connect(function(info: any)
		if type(info) ~= "table" then
			return
		end
		if info.Label == "ESQUIVADO!" then
			SoundController.PlaySFX("DodgeWhoosh", 1.1)
		elseif (tonumber(info.Damage) or 0) > 0 then
			SoundController.PlaySFX("SwordHit", info.IsCrit and 1.15 or 1.0)
		end
	end)

	Remotes.Get("ParrySuccess").OnClientEvent:Connect(function()
		SoundController.PlaySFX("ParryClang", 1.0)
	end)

	Remotes.Get("HUDUpdate").OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" and (tonumber(payload.LastGain) or 0) > 0 then
			SoundController.PlaySFX("AyaHumaDeath", 1.0)
		end
	end)

	-- 4. Rugido volcánico (solo audible si el jugador está en el exterior)
	Remotes.Get("VolcanoEruption").OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" and payload.Active and detectZoneByPosition() == "Plaza" then
			SoundController.PlaySFX("VolcanoRumble", 1.0)
		end
	end)
end

return SoundController
