--!strict
-- SoundController.luau — Gestor de SFX de Combate/Mundo y puente de volumen hacia DynamicAudioController
-- Toda la música de zonas, ambientación y jefes ahora vive centralizada en DynamicAudioController.client.luau
-- para evitar solapamientos y garantizar corte inmediato al morir.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local SoundController = {}

export type ZoneKey = "Plaza" | "Basilica" | "Catacombs" | "BossIwia"
export type SFXKey = "SwordSwing" | "SwordHit" | "ParryClang" | "DodgeWhoosh" | "AyaHumaDeath" | "VolcanoRumble"

-- ============================================================================
-- EFECTOS DE SONIDO (SFX) DE COMBATE Y MUNDO (Aislados del Reverb de Música)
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

local initialized = false
local sfxFolder: Folder? = nil
local rng = Random.new()

local musicLevelIdx = 1
local MUSIC_LEVELS = { 1.0, 0.5, 0.0 }
local MUSIC_LABELS = { "Música 100%", "Música 50%", "Música Mute" }

local function getSfxFolder(): Folder
	if not sfxFolder or not sfxFolder.Parent then
		local f = SoundService:FindFirstChild("CazadoresSFX")
		if not f then
			f = Instance.new("Folder")
			f.Name = "CazadoresSFX"
			f.Parent = SoundService
		end
		sfxFolder = f :: Folder
	end
	return sfxFolder :: Folder
end

local function isInExterior(): boolean
	local plr = Players.LocalPlayer
	local ch = plr and plr.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return true
	end
	return root.Position.X < 1800 and root.Position.Y >= -55
end

-- Mantiene compatibilidad de firma si algún script antiguo invoca SetZone,
-- delegando la gestión real exclusivamente a DynamicAudioController.
function SoundController.SetZone(_zone: ZoneKey)
	-- Centralizado en DynamicAudioController.client.luau (sin reproductor duplicado)
end

function SoundController.PlaySFX(key: SFXKey, pitchMultiplier: number?)
	local cfg = SFX_CONFIG[key]
	if not cfg then
		return
	end
	local folder = getSfxFolder()
	local s = Instance.new("Sound")
	s.Name = "SFX_" .. key
	s.SoundId = cfg.SoundId
	s.Volume = cfg.Volume
	local randPitch = rng:NextNumber(cfg.MinPitch, cfg.MaxPitch)
	s.PlaybackSpeed = randPitch * (pitchMultiplier or 1.0)
	s.Parent = folder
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

function SoundController.CycleMusicVolume(): string
	musicLevelIdx = (musicLevelIdx % #MUSIC_LEVELS) + 1
	local mult = MUSIC_LEVELS[musicLevelIdx]
	local plr = Players.LocalPlayer
	if plr then
		plr:SetAttribute("MusicVolumeMult", mult)
	end
	return MUSIC_LABELS[musicLevelIdx]
end

function SoundController.GetMusicLabel(): string
	return MUSIC_LABELS[musicLevelIdx]
end

function SoundController.Init()
	if initialized then
		return
	end
	initialized = true

	-- Inicializar atributo compartido de volumen para DynamicAudioController
	local plr = Players.LocalPlayer
	if plr and plr:GetAttribute("MusicVolumeMult") == nil then
		plr:SetAttribute("MusicVolumeMult", MUSIC_LEVELS[musicLevelIdx])
	end

	-- Limpiar cualquier carpeta/SoundGroup de música legacy si existiera
	local oldMusicFolder = SoundService:FindFirstChild("CazadoresMusic")
	if oldMusicFolder then
		oldMusicFolder:Destroy()
	end
	local oldMusicGroup = SoundService:FindFirstChild("CazadoresMusicGroup")
	if oldMusicGroup then
		oldMusicGroup:Destroy()
	end

	-- SFX de combate: impactos, esquive, parry metálico y derrota de enemigos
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

	Remotes.Get("VolcanoEruption").OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" and payload.Active and isInExterior() then
			SoundController.PlaySFX("VolcanoRumble", 1.0)
		end
	end)
end

return SoundController
