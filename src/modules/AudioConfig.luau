--!strict
-- AudioConfig.luau — Configuración centralizada de Audio Dinámico, Ambientación y Jefes
-- CAZADORES ANDINOS: LA BASÍLICA (QUITO)
-- Todos los SoundId han sido verificados con ContentProvider:PreloadAsync (IsLoaded == true, TimeLength > 0).
-- Para cambiar cualquier pista, solo reemplaza su Id en la tabla TRACKS.

local AudioConfig = {}

export type TrackCategory = "Zona" | "Ambiente" | "OneShot" | "Jefe"

export type TrackDef = {
	Id: string,
	Category: TrackCategory,
	Volume: number,
	PlaybackSpeed: number,
	Description: string,
}

export type ReverbPreset = {
	DecayTime: number,
	Density: number,
	Diffusion: number,
	WetLevel: number,
	DryLevel: number,
}

export type EQPreset = {
	LowGain: number,
	MidGain: number,
	HighGain: number,
}

export type OneShotRule = {
	Keys: { string },
	MinInterval: number,
	MaxInterval: number,
	Volume: number,
	MinPitch: number,
	MaxPitch: number,
}

export type ZoneProfile = {
	DisplayName: string,
	MusicKey: string,
	AmbienceKey: string,
	Reverb: ReverbPreset,
	MusicEQ: EQPreset,
	AmbienceEQ: EQPreset,
	OneShots: { OneShotRule },
}

export type BossProfile = {
	DisplayName: string,
	Phase1Key: string,
	Phase2Key: string?,
	Phase2SpeedBoost: number,
	AmbienceDuck: number,
	Reverb: ReverbPreset,
	EQ: EQPreset,
}

-- ============================================================================
-- PISTAS LEGACY REEMPLAZADAS (Solo referencia para auditoría en Output)
-- ============================================================================
AudioConfig.LEGACY_AUDIT = {
	{ Source = "SoundController.ZONE_MUSIC.Plaza", SoundId = "rbxassetid://9112775175", Role = "Zona (Anterior)" },
	{ Source = "SoundController.ZONE_MUSIC.Basilica", SoundId = "rbxassetid://1843463175", Role = "Zona (Anterior)" },
	{ Source = "SoundController.ZONE_MUSIC.Catacombs", SoundId = "rbxassetid://1837849285", Role = "Zona (Anterior)" },
	{ Source = "SoundController.ZONE_MUSIC.BossIwia", SoundId = "rbxassetid://1836842889", Role = "Jefe (Anterior)" },
}

-- ============================================================================
-- 1. CATÁLOGO VERIFICADO DE SOUND IDs (FÁCIL DE REEMPLAZAR EN 10 SEGUNDOS)
-- ============================================================================
AudioConfig.TRACKS = {
	-- MÚSICA DE ZONA (Dark Fantasy / Gótico / Melancólico — Cero pistas alegres)
	PlazaMusic = {
		Id = "rbxassetid://9045766377", -- Gymnopedie No. 1 (piano melancólico lento nocturno)
		Category = "Zona",
		Volume = 0.34,
		PlaybackSpeed = 0.88,
		Description = "Quito Colonial Nocturno — Piano melancólico lento",
	},
	BasilicaMusic = {
		Id = "rbxassetid://1843463175", -- Phantom At The Opera (órgano gótico oscuro)
		Category = "Zona",
		Volume = 0.36,
		PlaybackSpeed = 0.88,
		Description = "Basílica Interior — Órgano gótico y tensión sacra",
	},
	CatacombsMusic = {
		Id = "rbxassetid://1837849285", -- Night Vision (ambiente oscuro opresivo subterráneo)
		Category = "Zona",
		Volume = 0.36,
		PlaybackSpeed = 0.86,
		Description = "Catacumbas — Tensión subterránea opresiva",
	},
	CiudadOcultaMusic = {
		Id = "rbxassetid://1846999567", -- Creepy Night (misterio oscuro abisal)
		Category = "Zona",
		Volume = 0.34,
		PlaybackSpeed = 0.90,
		Description = "Ciudad Oculta bajo Quito — Misterio ancestral oscuro",
	},

	-- CAPA DE AMBIENTACIÓN CONTINUA (LOOPS)
	NocturnalWindAmb = {
		Id = "rbxassetid://9114625745", -- Gods Wind Spooky Eerie 2 (SFX)
		Category = "Ambiente",
		Volume = 0.28,
		PlaybackSpeed = 0.92,
		Description = "Viento nocturno andino de plaza colonial",
	},
	CathedralEchoAmb = {
		Id = "rbxassetid://9112775175", -- Eerie Ambience 1 (SFX)
		Category = "Ambiente",
		Volume = 0.24,
		PlaybackSpeed = 0.86,
		Description = "Eco grave de nave gótica y piedra antigua",
	},
	OverheadWaterAmb = {
		Id = "rbxassetid://9112854440", -- Rain On Leaves 2 (SFX) filtrado con EQ amortiguado
		Category = "Ambiente",
		Volume = 0.34,
		PlaybackSpeed = 0.82,
		Description = "Corriente de agua filtrada sobre el techo de piedra",
	},

	-- ONE-SHOTS NATURALES (ALEATORIOS POR ZONA)
	DistantChurchBell = {
		Id = "rbxassetid://9114352428", -- Evil Church Bell (ProSoundEffects)
		Category = "OneShot",
		Volume = 0.18,
		PlaybackSpeed = 0.88,
		Description = "Campanada lejana de iglesia colonial",
	},
	WindGust = {
		Id = "rbxassetid://224339308", -- Gust of Wind
		Category = "OneShot",
		Volume = 0.20,
		PlaybackSpeed = 0.88,
		Description = "Ráfaga ocasional de viento frío nocturno",
	},
	WaterDropA = {
		Id = "rbxassetid://9126190654", -- Cave Water Drips 5 (ProSoundEffects)
		Category = "OneShot",
		Volume = 0.24,
		PlaybackSpeed = 1.0,
		Description = "Goteo de agua resonante en piedra (Variante A)",
	},
	WaterDropB = {
		Id = "rbxassetid://9126190860", -- Cave Water Drips 8 (ProSoundEffects)
		Category = "OneShot",
		Volume = 0.20,
		PlaybackSpeed = 0.96,
		Description = "Goteo de agua resonante en piedra (Variante B)",
	},

	-- CAPA DE JEFES Y MINIJEFES
	MiniBossMusic = {
		Id = "rbxassetid://1837853076", -- See You In Hell (combate oscuro intenso)
		Category = "Jefe",
		Volume = 0.46,
		PlaybackSpeed = 0.96,
		Description = "Minijefes (La Tunda, Chuzalongo, Dama Tapada)",
	},
	FinalBossPhase1 = {
		Id = "rbxassetid://1836842889", -- Solar Flares (orquestal oscuro épico)
		Category = "Jefe",
		Volume = 0.50,
		PlaybackSpeed = 0.94,
		Description = "Jefes Principales Fase 1 (Iwia / Supay Chamán)",
	},
	FinalBossPhase2 = {
		Id = "rbxassetid://1837844069", -- Suicide Mission (clímax orquestal intenso)
		Category = "Jefe",
		Volume = 0.56,
		PlaybackSpeed = 1.00,
		Description = "Jefes Principales Fase 2 (<50% HP)",
	},
} :: { [string]: TrackDef }

-- ============================================================================
-- 2. PERFILES ACÚSTICOS POR ZONA (REVERB, EQ Y ONE-SHOTS)
-- ============================================================================
AudioConfig.ZONES = {
	PlazaCentral = {
		DisplayName = "Plaza Central — Quito Colonial Nocturno",
		MusicKey = "PlazaMusic",
		AmbienceKey = "NocturnalWindAmb",
		Reverb = { DecayTime = 0.6, Density = 0.55, Diffusion = 0.70, WetLevel = -18, DryLevel = 0 },
		MusicEQ = { LowGain = 1.5, MidGain = -0.5, HighGain = -2.0 },
		AmbienceEQ = { LowGain = 1.0, MidGain = 0.0, HighGain = -2.0 },
		OneShots = {
			{
				Keys = { "DistantChurchBell" },
				MinInterval = 25,
				MaxInterval = 45,
				Volume = 0.16,
				MinPitch = 0.84,
				MaxPitch = 0.94,
			},
			{
				Keys = { "WindGust" },
				MinInterval = 18,
				MaxInterval = 34,
				Volume = 0.18,
				MinPitch = 0.80,
				MaxPitch = 0.96,
			},
		},
	},

	BasilicaInterior = {
		DisplayName = "Interior de la Basílica / Torre",
		MusicKey = "BasilicaMusic",
		AmbienceKey = "CathedralEchoAmb",
		Reverb = { DecayTime = 2.4, Density = 0.80, Diffusion = 0.85, WetLevel = -9, DryLevel = 0 },
		MusicEQ = { LowGain = 2.5, MidGain = -0.5, HighGain = -3.0 },
		AmbienceEQ = { LowGain = 2.0, MidGain = -1.0, HighGain = -4.0 },
		OneShots = {
			{
				Keys = { "DistantChurchBell" },
				MinInterval = 30,
				MaxInterval = 50,
				Volume = 0.15,
				MinPitch = 0.78,
				MaxPitch = 0.88,
			},
			{
				Keys = { "WindGust" },
				MinInterval = 22,
				MaxInterval = 40,
				Volume = 0.14,
				MinPitch = 0.72,
				MaxPitch = 0.86,
			},
		},
	},

	Catacombs = {
		DisplayName = "Catacumbas Subterráneas",
		MusicKey = "CatacombsMusic",
		AmbienceKey = "OverheadWaterAmb",
		Reverb = { DecayTime = 1.9, Density = 0.78, Diffusion = 0.82, WetLevel = -7, DryLevel = 0 },
		MusicEQ = { LowGain = 3.0, MidGain = -1.5, HighGain = -4.5 },
		-- Efecto acústico de agua corriendo por encima del techo de piedra
		AmbienceEQ = { LowGain = 2.0, MidGain = -3.0, HighGain = -10.0 },
		OneShots = {
			{
				Keys = { "WaterDropA", "WaterDropB" },
				MinInterval = 4,
				MaxInterval = 9,
				Volume = 0.24,
				MinPitch = 0.90,
				MaxPitch = 1.12,
			},
		},
	},

	CiudadOculta = {
		DisplayName = "Ciudad Subterránea bajo Quito",
		MusicKey = "CiudadOcultaMusic",
		AmbienceKey = "OverheadWaterAmb",
		Reverb = { DecayTime = 2.2, Density = 0.82, Diffusion = 0.86, WetLevel = -8, DryLevel = 0 },
		MusicEQ = { LowGain = 2.5, MidGain = -1.0, HighGain = -3.5 },
		AmbienceEQ = { LowGain = 2.0, MidGain = -2.0, HighGain = -6.0 },
		OneShots = {
			{
				Keys = { "WaterDropA", "WaterDropB" },
				MinInterval = 5,
				MaxInterval = 11,
				Volume = 0.20,
				MinPitch = 0.88,
				MaxPitch = 1.08,
			},
		},
	},
} :: { [string]: ZoneProfile }

-- ============================================================================
-- 3. PERFILES DE JEFES (MINIBOSS vs FINALBOSS)
-- ============================================================================
AudioConfig.BOSSES = {
	MiniBoss = {
		DisplayName = "Combate de Minijefe",
		Phase1Key = "MiniBossMusic",
		Phase2Key = nil,
		Phase2SpeedBoost = 1.03,
		AmbienceDuck = 0.30,
		Reverb = { DecayTime = 0.5, Density = 0.45, Diffusion = 0.60, WetLevel = -20, DryLevel = 0 },
		EQ = { LowGain = 2.0, MidGain = 0.5, HighGain = -1.0 },
	},
	FinalBoss = {
		DisplayName = "Combate de Jefe Principal",
		Phase1Key = "FinalBossPhase1",
		Phase2Key = "FinalBossPhase2",
		Phase2SpeedBoost = 1.00,
		AmbienceDuck = 0.25,
		Reverb = { DecayTime = 1.2, Density = 0.65, Diffusion = 0.75, WetLevel = -12, DryLevel = 0 },
		EQ = { LowGain = 2.5, MidGain = 0.5, HighGain = -1.5 },
	},
} :: { [string]: BossProfile }

-- ============================================================================
-- 4. CONFIGURACIÓN DE TIEMPOS Y CLASIFICACIÓN DE JEFES
-- ============================================================================
AudioConfig.TIMINGS = {
	ZoneCrossfade = 2.0,
	AmbienceCrossfade = 2.0,
	BossEnterFade = 1.2,
	BossPhase2Crossfade = 1.0,
	BossExitFade = 1.5,
	DeathFadeOut = 1.2,
	ZoneHysteresis = 0.6,
	MonitorInterval = 0.5,
}

-- Determina si un nombre de jefe corresponde a FinalBoss o MiniBoss
function AudioConfig.GetBossTier(bossName: string): "FinalBoss" | "MiniBoss"
	local lower = string.lower(bossName or "")
	if string.find(lower, "iwia", 1, true)
		or string.find(lower, "supay", 1, true)
		or string.find(lower, "catacumb", 1, true)
		or string.find(lower, "templo", 1, true)
	then
		return "FinalBoss"
	end
	return "MiniBoss"
end

return AudioConfig
