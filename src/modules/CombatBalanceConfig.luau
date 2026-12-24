--!strict
-- CombatBalanceConfig.luau (ReplicatedStorage/Modules/CombatBalanceConfig)
-- Fuente ÚNICA de verdad para:
--   1. Fórmulas de escalado de enemigos por Nivel (L): HP, DMG, XP, Monedas
--   2. Perfiles oficiales: AyaHuma, BellaAurora, MinijefeSalaLlave (Nvl 22 fijo), JefeCatacumbas (Nvl 25 fijo)
--   3. Pipeline de daño entrante al jugador (varianza 0.92..1.08 + defensa con tope 55%)
--   4. Progresión, costes y escalado de Forja & Ascensión de Armas (1.0 -> 5.0)

local CombatBalanceConfig = {}

export type EnemyRank = "Normal" | "MiniBoss" | "Boss"
export type EnemyProfileKey = "AyaHuma" | "BellaAurora" | "ElChuzalongo" | "LaDamaTapada" | "MinijefeSalaLlave" | "JefeCatacumbas" | "SupayChaman"

export type EnemyProfile = {
	Key: EnemyProfileKey,
	DisplayName: string,
	Rank: EnemyRank,
	FixedLevel: number?,
	BaseHP: number,
	BaseDMG: number,
	HPMult: number,
	DMGMult: number,
	BaseXP: number,
	BaseCoins: number,
	RewardMult: number,
	WalkSpeed: number,
	ChaseSpeed: number,
	StunImmuneBasic: boolean,
	RageThreshold: number?,
	RageSpeedMult: number?,
	RespawnMin: number,
	RespawnMax: number,
}

export type ComputedEnemyStats = {
	Level: number,
	MaxHP: number,
	Damage: number,
	XP: number,
	Coins: number,
	Profile: EnemyProfile,
}

export type WeaponLevel = {
	Tier: number, -- 1..5
	Sub: number,  -- 0..5 (en Tier 5 siempre 0 -> 5.0 MAX)
}

export type EffectiveWeaponStats = {
	Tier: number,
	Sub: number,
	LevelLabel: string,
	Ascensions: number,
	TotalSublevels: number,
	IsMax: boolean,
	Damage: number,
	CritChance: number,     -- 0.0..0.65
	AttackSpeed: number,
	CritMultiplier: number, -- 1.50..1.58
}

export type UpgradeCost = {
	IsAscension: boolean,
	AscensionNumber: number,
	NextTier: number,
	NextSub: number,
	NextLabel: string,
	Coins: number,
	Silver: number,          -- Material normal unificado: Plata
	NormalMaterials: number, -- Alias compatible de Silver
	Constellations: number,  -- Constelaciones del Abismo (1, 2, 3, 5)
}

export type EffectiveArmorStats = {
	Tier: number,
	Sub: number,
	LevelLabel: string,
	Ascensions: number,
	TotalSublevels: number,
	IsMax: boolean,
	MaxHPBonus: number,
	DefenseBonus: number, -- 0.00..0.42
}

-- ============================================================================
-- 1. PERFILES OFICIALES DE ENEMIGOS
-- ============================================================================
CombatBalanceConfig.ENEMY_PROFILES = {
	AyaHuma = {
		Key = "AyaHuma",
		DisplayName = "Aya Huma",
		Rank = "Normal",
		FixedLevel = nil,
		BaseHP = 75,
		BaseDMG = 10,
		HPMult = 1.0,
		DMGMult = 1.0,
		BaseXP = 22,
		BaseCoins = 12,
		RewardMult = 1.0,
		WalkSpeed = 14,
		ChaseSpeed = 17.5,
		StunImmuneBasic = false,
		RespawnMin = 20,
		RespawnMax = 30,
	},
	BellaAurora = {
		Key = "BellaAurora",
		DisplayName = "Bella Aurora",
		Rank = "Normal",
		FixedLevel = nil,
		BaseHP = 65,
		BaseDMG = 13,
		HPMult = 1.0,
		DMGMult = 1.0,
		BaseXP = 28,
		BaseCoins = 16,
		RewardMult = 1.0,
		WalkSpeed = 16,
		ChaseSpeed = 19.5,
		StunImmuneBasic = false,
		RespawnMin = 22,
		RespawnMax = 30,
	},
	ElChuzalongo = {
		Key = "ElChuzalongo",
		DisplayName = "El Chuzalongo",
		Rank = "Normal",
		FixedLevel = nil,
		BaseHP = 72,
		BaseDMG = 12,
		HPMult = 1.0,
		DMGMult = 1.0,
		BaseXP = 30,
		BaseCoins = 18,
		RewardMult = 1.0,
		WalkSpeed = 16.5,
		ChaseSpeed = 20.5,
		StunImmuneBasic = false,
		RespawnMin = 22,
		RespawnMax = 30,
	},
	LaDamaTapada = {
		Key = "LaDamaTapada",
		DisplayName = "La Dama Tapada",
		Rank = "Normal",
		FixedLevel = nil,
		BaseHP = 82,
		BaseDMG = 15,
		HPMult = 1.0,
		DMGMult = 1.0,
		BaseXP = 36,
		BaseCoins = 22,
		RewardMult = 1.0,
		WalkSpeed = 15.5,
		ChaseSpeed = 19.0,
		StunImmuneBasic = false,
		RespawnMin = 24,
		RespawnMax = 32,
	},
	SupayChaman = {
		Key = "SupayChaman",
		DisplayName = "Supay Chamán — Señor de la Ceniza",
		Rank = "MiniBoss",
		FixedLevel = 45,
		BaseHP = 88,
		BaseDMG = 13,
		HPMult = 7.15, -- +30% dureza base sobre 5.5
		DMGMult = 1.65,
		BaseXP = 65,
		BaseCoins = 50,
		RewardMult = 6.0,
		WalkSpeed = 17.5,
		ChaseSpeed = 19.5,
		StunImmuneBasic = true,
		RageThreshold = 0.50,
		RageSpeedMult = 1.15,
		RespawnMin = 150,
		RespawnMax = 210,
	},
	MinijefeSalaLlave = {
		Key = "MinijefeSalaLlave",
		DisplayName = "La Tunda — Acechadora Carmesí",
		Rank = "MiniBoss",
		FixedLevel = 22,
		BaseHP = 80,
		BaseDMG = 11,
		HPMult = 5.46, -- +30% dureza base sobre 4.2
		DMGMult = 1.45,
		BaseXP = 42,
		BaseCoins = 30,
		RewardMult = 4.0,
		WalkSpeed = 19,
		ChaseSpeed = 20.5,
		StunImmuneBasic = true,
		RageThreshold = 0.50,
		RageSpeedMult = 1.15,
		RespawnMin = 120,
		RespawnMax = 180,
	},
	JefeCatacumbas = {
		Key = "JefeCatacumbas",
		DisplayName = "Iwia — Señor del Abismo",
		Rank = "Boss",
		FixedLevel = 25,
		BaseHP = 85,
		BaseDMG = 12,
		HPMult = 9.75, -- +30% dureza base sobre 7.5
		DMGMult = 1.75,
		BaseXP = 55,
		BaseCoins = 42,
		RewardMult = 8.0,
		WalkSpeed = 16.5,
		ChaseSpeed = 18.0,
		StunImmuneBasic = true,
		RageThreshold = 0.50,
		RageSpeedMult = 1.15,
		RespawnMin = 180,
		RespawnMax = 240,
	},
} :: { [EnemyProfileKey]: EnemyProfile }

CombatBalanceConfig.PLAYER_DEFENSE_CAP = 0.55
CombatBalanceConfig.REWARD_DAMAGE_SHARE_MIN = 0.15
CombatBalanceConfig.TEST_FREE_MODE = false
CombatBalanceConfig.SUPAY_CHAMAN_ENABLED = false
CombatBalanceConfig.CHEST_GOLD_REWARD = 5
CombatBalanceConfig.CHEST_COOLDOWN_SECONDS = 86400

-- ============================================================================
-- 2. FÓRMULAS EXACTAS POR NIVEL (L)
-- ============================================================================
function CombatBalanceConfig.ComputeHP(profile: EnemyProfile, level: number): number
	local L = math.max(1, math.floor(level))
	local d = L - 1
	return math.max(1, math.floor(profile.BaseHP * (1 + 0.14 * d + 0.004 * d * d) * profile.HPMult))
end

function CombatBalanceConfig.ComputeDMG(profile: EnemyProfile, level: number): number
	local L = math.max(1, math.floor(level))
	local d = L - 1
	return math.max(1, math.floor(profile.BaseDMG * (1 + 0.11 * d + 0.0025 * d * d) * profile.DMGMult))
end

-- Curva oficial de XP requerida para subir de nivel (rápida Nvl 1-5, exigente Nvl 5+)
function CombatBalanceConfig.ComputeXPRequired(level: number): number
	local L = math.max(1, math.floor(level))
	if L == 1 then
		return 80
	elseif L == 2 then
		return 120
	elseif L == 3 then
		return 170
	elseif L == 4 then
		return 230
	else
		local d = L - 4
		return math.floor(230 + 115 * d + 34 * d * d)
	end
end

function CombatBalanceConfig.ComputeXP(profile: EnemyProfile, level: number): number
	local L = math.max(1, math.floor(level))
	if profile.Key == "MinijefeSalaLlave" then
		return 380
	elseif profile.Key == "JefeCatacumbas" then
		return 750
	end
	if L <= 3 then
		-- Enemigos de Plaza (Nvl 1-3): 22, 27, 32 XP
		return 22 + (L - 1) * 5
	end
	-- Enemigos Basílica/Catacumbas (Nvl 10-20): ~68 XP en Nvl 10 hasta ~114 XP en Nvl 20
	return math.floor(22 + 4.6 * L)
end

function CombatBalanceConfig.ComputeCoins(profile: EnemyProfile, level: number): number
	local L = math.max(1, math.floor(level))
	local d = L - 1
	return math.max(1, math.floor(profile.BaseCoins * (1 + 0.15 * d) * profile.RewardMult))
end

function CombatBalanceConfig.ComputeEnemyStats(profileKey: EnemyProfileKey, requestedLevel: number?): ComputedEnemyStats
	local profile = CombatBalanceConfig.ENEMY_PROFILES[profileKey] or CombatBalanceConfig.ENEMY_PROFILES.AyaHuma
	local L = profile.FixedLevel or math.max(1, math.floor(requestedLevel or 1))
	return {
		Level = L,
		MaxHP = CombatBalanceConfig.ComputeHP(profile, L),
		Damage = CombatBalanceConfig.ComputeDMG(profile, L),
		XP = CombatBalanceConfig.ComputeXP(profile, L),
		Coins = CombatBalanceConfig.ComputeCoins(profile, L),
		Profile = profile,
	}
end

-- Pipeline de daño entrante al jugador: varianza natural 0.92..1.08 + defensa tope 55%
function CombatBalanceConfig.ComputeIncomingPlayerDamage(rawDamage: number, defenseReduction: number, extraBonusReduction: number?): number
	local variance = math.random(92, 108) / 100
	local clampedDef = math.clamp(defenseReduction, 0, CombatBalanceConfig.PLAYER_DEFENSE_CAP)
	local totalDef = math.min(0.70, clampedDef + (extraBonusReduction or 0))
	return math.max(1, math.floor(rawDamage * variance * (1 - totalDef) + 0.5))
end

-- ============================================================================
-- 3. SISTEMA DE FORJA Y ASCENSIÓN DE ARMAS Y ARMADURAS (1.0 -> 5.0)
--    - Escalado por rareza: Common 1.0x | Rare 1.4x | Epic 1.9x | Legendary 2.5x
--    - Subniveles (X.0 -> X.5): Plata + Monedas
--    - Ascensiones (X.5 -> (X+1).0): 1, 2, 3, 5 Constelaciones del Abismo + Plata + Monedas
-- ============================================================================
CombatBalanceConfig.RARITY_FORGE_MULT = {
	Common = 1.0,
	Rare = 1.4,
	Epic = 1.9,
	Legendary = 2.5,
	Celestial = 2.5,
}

function CombatBalanceConfig.GetForgeRarityMultiplier(rarity: string?): number
	if type(rarity) == "string" and CombatBalanceConfig.RARITY_FORGE_MULT[rarity] then
		return CombatBalanceConfig.RARITY_FORGE_MULT[rarity]
	end
	return 1.0
end

local ASCENSION_COSTS: { [number]: { Constellations: number, Silver: number, Coins: number } } = {
	[1] = { Constellations = 1, Silver = 8, Coins = 400 },   -- 1.5 -> 2.0 (Ascensión I)
	[2] = { Constellations = 2, Silver = 14, Coins = 900 },  -- 2.5 -> 3.0 (Ascensión II)
	[3] = { Constellations = 3, Silver = 22, Coins = 1800 }, -- 3.5 -> 4.0 (Ascensión III)
	[4] = { Constellations = 5, Silver = 30, Coins = 3500 }, -- 4.5 -> 5.0 (Ascensión Final)
}

function CombatBalanceConfig.NormalizeWeaponLevel(raw: any): WeaponLevel
	local tier = 1
	local sub = 0
	if type(raw) == "table" then
		tier = math.clamp(math.floor(tonumber(raw.Tier) or 1), 1, 5)
		sub = math.clamp(math.floor(tonumber(raw.Sub) or 0), 0, 5)
	end
	if tier >= 5 then
		tier = 5
		sub = 0
	end
	return { Tier = tier, Sub = sub }
end

CombatBalanceConfig.NormalizeEquipmentLevel = CombatBalanceConfig.NormalizeWeaponLevel

function CombatBalanceConfig.FormatWeaponLevel(tier: number, sub: number): string
	local norm = CombatBalanceConfig.NormalizeWeaponLevel({ Tier = tier, Sub = sub })
	return string.format("%d.%d", norm.Tier, norm.Sub)
end

CombatBalanceConfig.FormatEquipmentLevel = CombatBalanceConfig.FormatWeaponLevel

function CombatBalanceConfig.GetNextWeaponUpgrade(tier: number, sub: number, rarity: string?): UpgradeCost?
	local norm = CombatBalanceConfig.NormalizeWeaponLevel({ Tier = tier, Sub = sub })
	if norm.Tier >= 5 then
		return nil -- 5.0 = Tope Máximo
	end

	local mult = CombatBalanceConfig.GetForgeRarityMultiplier(rarity)
	if norm.Sub < 5 then
		-- Mejora normal de subnivel (ej. 1.0 -> 1.1 ... 1.4 -> 1.5): Plata + Monedas escaladas por rareza
		local nextSub = norm.Sub + 1
		local baseSilver = (norm.Tier * 2) + norm.Sub
		local baseCoins = math.floor((60 + (norm.Tier - 1) * 110 + norm.Sub * 30) * (1 + (norm.Tier - 1) * 0.25))
		local silverCost = math.max(1, math.floor(baseSilver * mult + 0.5))
		local coinCost = math.max(10, math.floor(baseCoins * mult + 0.5))
		return {
			IsAscension = false,
			AscensionNumber = 0,
			NextTier = norm.Tier,
			NextSub = nextSub,
			NextLabel = string.format("%d.%d", norm.Tier, nextSub),
			Coins = coinCost,
			Silver = silverCost,
			NormalMaterials = silverCost,
			Constellations = 0,
		}
	else
		-- Ascensión de rango (1.5 -> 2.0, 2.5 -> 3.0, 3.5 -> 4.0, 4.5 -> 5.0)
		local asc = ASCENSION_COSTS[norm.Tier]
		if not asc then
			return nil
		end
		local nextTier = norm.Tier + 1
		local silverCost = math.max(1, math.floor(asc.Silver * mult + 0.5))
		local coinCost = math.max(50, math.floor(asc.Coins * mult + 0.5))
		return {
			IsAscension = true,
			AscensionNumber = norm.Tier,
			NextTier = nextTier,
			NextSub = 0,
			NextLabel = string.format("%d.0", nextTier),
			Coins = coinCost,
			Silver = silverCost,
			NormalMaterials = silverCost,
			Constellations = asc.Constellations,
		}
	end
end

CombatBalanceConfig.GetNextEquipmentUpgrade = CombatBalanceConfig.GetNextWeaponUpgrade

-- Calcula la Plata total invertida en forjar un ítem desde 1.0 hasta (tier, sub) según su rareza
function CombatBalanceConfig.ComputeTotalInvestedSilver(tier: number, sub: number, rarity: string?): number
	local target = CombatBalanceConfig.NormalizeWeaponLevel({ Tier = tier, Sub = sub })
	local curT, curS = 1, 0
	local totalSilver = 0
	local safety = 0
	while (curT < target.Tier or (curT == target.Tier and curS < target.Sub)) and safety < 40 do
		safety += 1
		local step = CombatBalanceConfig.GetNextWeaponUpgrade(curT, curS, rarity)
		if not step then
			break
		end
		totalSilver += step.Silver
		curT = step.NextTier
		curS = step.NextSub
	end
	return totalSilver
end

-- Fórmula oficial de venta: 40% Monedas base + 50% Plata invertida en forja + 0 Constelaciones
function CombatBalanceConfig.ComputeSellRefund(basePrice: number, tier: number, sub: number, rarity: string?): { Coins: number, Silver: number, Constellations: number }
	local safeBase = math.max(0, math.floor(basePrice or 0))
	local investedSilver = CombatBalanceConfig.ComputeTotalInvestedSilver(tier, sub, rarity)
	return {
		Coins = math.floor(safeBase * 0.40),
		Silver = math.floor(investedSilver * 0.50),
		Constellations = 0,
	}
end

function CombatBalanceConfig.ComputeEffectiveWeaponStats(baseDef: { Damage: number, CritChance: number?, AttackSpeed: number }, tier: number, sub: number): EffectiveWeaponStats
	local norm = CombatBalanceConfig.NormalizeWeaponLevel({ Tier = tier, Sub = sub })
	local ascensions = norm.Tier - 1
	local totalSublevels = (norm.Tier - 1) * 5 + norm.Sub
	local isMax = (norm.Tier >= 5)

	-- Maestría 5.0: +5% daño final extra real al alcanzar 5.0
	local baseScaled = baseDef.Damage * (1 + 0.05 * totalSublevels + 0.12 * ascensions)
	local effDamage = math.max(1, math.floor(baseScaled * (if isMax then 1.05 else 1.0)))
	local baseCrit = baseDef.CritChance or 0.05
	local effCrit = math.min(0.65, baseCrit + (0.0025 * totalSublevels) + (0.006 * ascensions))
	local effSpeed = (baseDef.AttackSpeed or 1.0) + (0.004 * totalSublevels) + (0.012 * ascensions)
	local effCritMult = 1.50 + (0.02 * ascensions)

	return {
		Tier = norm.Tier,
		Sub = norm.Sub,
		LevelLabel = string.format("%d.%d", norm.Tier, norm.Sub),
		Ascensions = ascensions,
		TotalSublevels = totalSublevels,
		IsMax = isMax,
		Damage = effDamage,
		CritChance = effCrit,
		AttackSpeed = effSpeed,
		CritMultiplier = effCritMult,
	}
end

function CombatBalanceConfig.ComputeEffectiveArmorStats(baseDef: { MaxHPBonus: number?, DefenseBonus: number? }, tier: number, sub: number): EffectiveArmorStats
	local norm = CombatBalanceConfig.NormalizeWeaponLevel({ Tier = tier, Sub = sub })
	local ascensions = norm.Tier - 1
	local totalSublevels = (norm.Tier - 1) * 5 + norm.Sub
	local isMax = (norm.Tier >= 5)

	local baseHP = baseDef.MaxHPBonus or 0
	local baseDefPct = baseDef.DefenseBonus or 0
	local hpGain = math.floor(totalSublevels * 6 + ascensions * 16 + baseHP * (0.045 * totalSublevels + 0.10 * ascensions))
	local effHP = baseHP + hpGain + (if isMax then 20 else 0)
	-- Maestría 5.0: +3% reducción de daño extra (respetando el tope global de defensa)
	local masteryDef = if isMax then 0.03 else 0.0
	local effDef = math.min(CombatBalanceConfig.PLAYER_DEFENSE_CAP, baseDefPct + (0.003 * totalSublevels) + (0.010 * ascensions) + masteryDef)

	return {
		Tier = norm.Tier,
		Sub = norm.Sub,
		LevelLabel = string.format("%d.%d", norm.Tier, norm.Sub),
		Ascensions = ascensions,
		TotalSublevels = totalSublevels,
		IsMax = isMax,
		MaxHPBonus = effHP,
		DefenseBonus = effDef,
	}
end

return table.freeze(CombatBalanceConfig)
