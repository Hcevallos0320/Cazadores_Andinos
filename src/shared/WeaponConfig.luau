--!strict
-- WeaponConfig.luau — Configuración definitiva de las 10 armas oficiales de Cazadores Andinos
-- Incluye stats, subestadísticas Souls/Bloodborne, paletas anti-gris por MeshPart, estelas (Trail),
-- clases de animación, costes de tienda/forja/misión/Robux y parámetros del Modo Celestial (12 combos).

export type WeaponRarity = "Common" | "Rare" | "Epic" | "Legendary"
export type WeaponClass = "Rapier" | "MediumSword" | "Heavy" | "Spear"

export type PartStyle = {
	Color: Color3,
	Material: Enum.Material,
}

export type TrailStyle = {
	ColorA: Color3,
	ColorB: Color3,
	Lifetime: number,
	LightEmission: number,
	TransparencyStart: number,
	WidthFactor: number,
}

export type WeaponDef = {
	Id: string,
	DisplayName: string,
	Order: number,
	Rarity: WeaponRarity,
	WeaponClass: WeaponClass,
	IsRobux: boolean?,
	GamepassId: number?,
	AcquireSource: "Shop" | "Forge" | "Quest" | "Boss" | "Robux",
	Price: number,
	MaterialCost: { [string]: number }?,
	Description: string,
	SubstatSummary: string,

	-- Stats base
	Damage: number,
	AttackSpeed: number,
	ComboCount: number,
	HitstopSec: number,
	ShakeIntensity: number,
	ScaleStuds: number,

	-- Subestadísticas Souls/Bloodborne
	CritChance: number?,
	BleedBuildUp: number?,
	BleedStaminaRestore: number?,
	StaminaCostMult: number?,
	BossDamageMult: number?,
	PoiseDamage: number?,
	GuardBreak: boolean?,
	HyperArmorDef: number?,
	WideConeHitbox: boolean?,
	FireDamageBonus: number?,
	BurnDPS: number?,
	BurnDuration: number?,
	Lifesteal: number?,
	AshDebuffDef: number?,
	CombatWalkSpeedBonus: number?,
	ArmorPenetration: number?,
	RangeBonus: number?,

	-- Modo Celestial exclusivo (12 combos)
	HasCelestial12: boolean?,
	CelestialModeName: string?,
	CelestialType: ("ArchangelFire" | "ApocalypticStar")?,

	-- Visuales anti-gris, estela y partículas
	PartStyles: { [string]: PartStyle },
	Trail: TrailStyle,
	ImpactColorA: Color3,
	ImpactColorB: Color3,
	IdleVFX: ("None" | "LavaEmbers" | "GoldenFlames" | "StarDust")?,
}

local WeaponConfig = {}

-- Control único del modo de prueba (false = precios reales en Monedas, Plata y Constelaciones del Abismo)
WeaponConfig.TEST_FREE_MODE = false
WeaponConfig.TEST_MODE_FREE = WeaponConfig.TEST_FREE_MODE

WeaponConfig.RARITY_COLORS = {
	Common = Color3.fromRGB(165, 170, 180),
	Rare = Color3.fromRGB(72, 145, 245),
	Epic = Color3.fromRGB(172, 78, 242),
	Legendary = Color3.fromRGB(245, 195, 65),
	Celestial = Color3.fromRGB(115, 220, 255),
}

WeaponConfig.CELESTIAL_12 = {
	RequiredHits = 12,
	DecaySeconds = 10.0,
	DurationSeconds = 12.0,
	CooldownSeconds = 15.0,
}

WeaponConfig.CELESTIAL_30 = {
	RequiredHits = 30,
	DecaySeconds = 10.0,
	DurationSeconds = 12.0,
	CooldownSeconds = 18.0,
}

WeaponConfig.WEAPONS = {
	-- ========================================================================
	-- COMUNES (Tienda — Monedas)
	-- ========================================================================
	EstoqueColonial = {
		Id = "EstoqueColonial",
		DisplayName = "Estoque Colonial",
		Order = 1,
		Rarity = "Common",
		WeaponClass = "Rapier",
		AcquireSource = "Shop",
		Price = 0,
		Description = "Ropera española de cazoleta brillante y hoja afilada.",
		SubstatSummary = "+12% Crítico (x1.5) | Vel. 1.35 | Estela plateada fina",
		Damage = 18,
		AttackSpeed = 1.35,
		ComboCount = 4,
		HitstopSec = 0.04,
		ShakeIntensity = 0.28,
		ScaleStuds = 5.2,
		CritChance = 0.12,
		PartStyles = {
			Blade = { Color = Color3.fromRGB(215, 222, 232), Material = Enum.Material.Metal },
			Guard = { Color = Color3.fromRGB(195, 202, 214), Material = Enum.Material.Metal },
			Grip = { Color = Color3.fromRGB(30, 28, 32), Material = Enum.Material.Leather },
			Pommel = { Color = Color3.fromRGB(135, 140, 150), Material = Enum.Material.Metal },
		},
		Trail = {
			ColorA = Color3.fromRGB(240, 245, 255),
			ColorB = Color3.fromRGB(185, 195, 215),
			Lifetime = 0.22,
			LightEmission = 0.55,
			TransparencyStart = 0.15,
			WidthFactor = 0.65,
		},
		ImpactColorA = Color3.fromRGB(245, 248, 255),
		ImpactColorB = Color3.fromRGB(180, 195, 220),
		IdleVFX = "None",
	},

	FiloEspinasCarmesi = {
		Id = "FiloEspinasCarmesi",
		DisplayName = "Filo de Espinas Carmesí",
		Order = 2,
		Rarity = "Common",
		WeaponClass = "MediumSword",
		AcquireSource = "Shop",
		Price = 950,
		MaterialCost = { Plata = 8 },
		Description = "Hoja Damasco con espinas negras, flores doradas y rubíes.",
		SubstatSummary = "Sangrado I (+15/golpe, detona -10% HP) | Daño 22",
		Damage = 22,
		AttackSpeed = 1.05,
		ComboCount = 4,
		HitstopSec = 0.045,
		ShakeIntensity = 0.36,
		ScaleStuds = 5.1,
		BleedBuildUp = 15,
		PartStyles = {
			Blade = { Color = Color3.fromRGB(122, 128, 138), Material = Enum.Material.Metal },
			Guard = { Color = Color3.fromRGB(30, 28, 34), Material = Enum.Material.Metal },
			Trim = { Color = Color3.fromRGB(220, 175, 65), Material = Enum.Material.Metal },
			Gems = { Color = Color3.fromRGB(195, 18, 42), Material = Enum.Material.Neon },
			Grip = { Color = Color3.fromRGB(34, 30, 36), Material = Enum.Material.Metal },
			Pommel = { Color = Color3.fromRGB(38, 36, 42), Material = Enum.Material.Metal },
		},
		Trail = {
			ColorA = Color3.fromRGB(145, 14, 32),
			ColorB = Color3.fromRGB(235, 45, 55),
			Lifetime = 0.26,
			LightEmission = 0.5,
			TransparencyStart = 0.15,
			WidthFactor = 0.95,
		},
		ImpactColorA = Color3.fromRGB(185, 16, 28),
		ImpactColorB = Color3.fromRGB(95, 8, 16),
		IdleVFX = "None",
	},

	-- ========================================================================
	-- RARAS (Forja — Materiales de Enemigos)
	-- ========================================================================
	EspadaCondorCarmesi = {
		Id = "EspadaCondorCarmesi",
		DisplayName = "Espada del Cóndor Carmesí",
		Order = 3,
		Rarity = "Rare",
		WeaponClass = "MediumSword",
		AcquireSource = "Forge",
		Price = 2400,
		MaterialCost = { Plata = 22 },
		Description = "Guarda de cóndor dorado con rubíes y empuñadura vino tinto.",
		SubstatSummary = "+15% Crítico | -12% Stamina | Vel. 1.2 | Daño 32",
		Damage = 32,
		AttackSpeed = 1.2,
		ComboCount = 4,
		HitstopSec = 0.048,
		ShakeIntensity = 0.40,
		ScaleStuds = 5.4,
		CritChance = 0.15,
		StaminaCostMult = 0.88,
		PartStyles = {
			Blade = { Color = Color3.fromRGB(205, 212, 224), Material = Enum.Material.Metal },
			Wings = { Color = Color3.fromRGB(225, 178, 62), Material = Enum.Material.Metal },
			Guard = { Color = Color3.fromRGB(225, 178, 62), Material = Enum.Material.Metal },
			Gems = { Color = Color3.fromRGB(210, 22, 42), Material = Enum.Material.Neon },
			Grip = { Color = Color3.fromRGB(98, 18, 28), Material = Enum.Material.Leather },
			Pommel = { Color = Color3.fromRGB(225, 178, 62), Material = Enum.Material.Metal },
		},
		Trail = {
			ColorA = Color3.fromRGB(255, 205, 65),
			ColorB = Color3.fromRGB(215, 28, 52),
			Lifetime = 0.27,
			LightEmission = 0.72,
			TransparencyStart = 0.15,
			WidthFactor = 1.0,
		},
		ImpactColorA = Color3.fromRGB(255, 210, 75),
		ImpactColorB = Color3.fromRGB(205, 25, 48),
		IdleVFX = "None",
	},

	AceroCatacumbas = {
		Id = "AceroCatacumbas",
		DisplayName = "Acero de las Catacumbas",
		Order = 4,
		Rarity = "Rare",
		WeaponClass = "MediumSword",
		AcquireSource = "Forge",
		Price = 2800,
		MaterialCost = { Plata = 25, Constelacion = 1 },
		Description = "Espada gótica de acero oscuro con gema carmesí central.",
		SubstatSummary = "Sangrado II (+22) | +15% Daño a Jefes | Daño 36",
		Damage = 36,
		AttackSpeed = 1.0,
		ComboCount = 4,
		HitstopSec = 0.052,
		ShakeIntensity = 0.44,
		ScaleStuds = 5.6,
		BleedBuildUp = 22,
		BossDamageMult = 1.15,
		PartStyles = {
			Blade = { Color = Color3.fromRGB(96, 98, 108), Material = Enum.Material.Metal },
			Guard = { Color = Color3.fromRGB(58, 58, 66), Material = Enum.Material.Metal },
			Gems = { Color = Color3.fromRGB(215, 20, 36), Material = Enum.Material.Neon },
			Grip = { Color = Color3.fromRGB(36, 34, 40), Material = Enum.Material.Leather },
			Pommel = { Color = Color3.fromRGB(58, 58, 66), Material = Enum.Material.Metal },
		},
		Trail = {
			ColorA = Color3.fromRGB(82, 82, 92),
			ColorB = Color3.fromRGB(205, 26, 42),
			Lifetime = 0.28,
			LightEmission = 0.55,
			TransparencyStart = 0.16,
			WidthFactor = 1.05,
		},
		ImpactColorA = Color3.fromRGB(200, 24, 38),
		ImpactColorB = Color3.fromRGB(48, 48, 56),
		IdleVFX = "None",
	},

	MacanaSolCaido = {
		Id = "MacanaSolCaido",
		DisplayName = "Macana del Sol Caído",
		Order = 5,
		Rarity = "Rare",
		WeaponClass = "Heavy",
		AcquireSource = "Forge",
		Price = 3200,
		MaterialCost = { Plata = 28, Constelacion = 1 },
		Description = "Maza estrellada andina de bronce y oro con plumas rituales.",
		SubstatSummary = "+35% Postura (Aturde 1.5s) | Rompe Guardia | Daño 44",
		Damage = 44,
		AttackSpeed = 0.8,
		ComboCount = 3,
		HitstopSec = 0.065,
		ShakeIntensity = 0.58,
		ScaleStuds = 6.0,
		PoiseDamage = 35,
		GuardBreak = true,
		PartStyles = {
			Blade = { Color = Color3.fromRGB(168, 122, 58), Material = Enum.Material.Metal },
			Guard = { Color = Color3.fromRGB(224, 178, 66), Material = Enum.Material.Metal },
			Feathers = { Color = Color3.fromRGB(64, 46, 38), Material = Enum.Material.Fabric },
			Grip = { Color = Color3.fromRGB(76, 44, 24), Material = Enum.Material.Wood },
			Pommel = { Color = Color3.fromRGB(152, 114, 58), Material = Enum.Material.Metal },
		},
		Trail = {
			ColorA = Color3.fromRGB(228, 180, 72),
			ColorB = Color3.fromRGB(150, 108, 48),
			Lifetime = 0.30,
			LightEmission = 0.62,
			TransparencyStart = 0.15,
			WidthFactor = 1.35,
		},
		ImpactColorA = Color3.fromRGB(255, 208, 88),
		ImpactColorB = Color3.fromRGB(145, 118, 86),
		IdleVFX = "None",
	},

	-- ========================================================================
	-- ÉPICAS (Forja — Jefes y Monedas)
	-- ========================================================================
	EspadonInquisidorAndino = {
		Id = "EspadonInquisidorAndino",
		DisplayName = "Espadón del Inquisidor Andino",
		Order = 6,
		Rarity = "Epic",
		WeaponClass = "Heavy",
		AcquireSource = "Boss",
		Price = 5800,
		MaterialCost = { Plata = 46, Constelacion = 2 },
		Description = "Espadón colosal de hierro gastado envuelto en cadenas.",
		SubstatSummary = "+40 Postura | +15% HyperArmor | Golpe en Cono | Daño 58",
		Damage = 58,
		AttackSpeed = 0.72,
		ComboCount = 3,
		HitstopSec = 0.07,
		ShakeIntensity = 0.68,
		ScaleStuds = 6.9,
		PoiseDamage = 40,
		HyperArmorDef = 0.15,
		WideConeHitbox = true,
		PartStyles = {
			Blade = { Color = Color3.fromRGB(98, 98, 104), Material = Enum.Material.Metal },
			Guard = { Color = Color3.fromRGB(76, 74, 80), Material = Enum.Material.Metal },
			Chains = { Color = Color3.fromRGB(84, 62, 48), Material = Enum.Material.Metal },
			Grip = { Color = Color3.fromRGB(64, 42, 30), Material = Enum.Material.Leather },
			Pommel = { Color = Color3.fromRGB(82, 80, 86), Material = Enum.Material.Metal },
		},
		Trail = {
			ColorA = Color3.fromRGB(48, 44, 48),
			ColorB = Color3.fromRGB(180, 120, 68),
			Lifetime = 0.32,
			LightEmission = 0.35,
			TransparencyStart = 0.15,
			WidthFactor = 1.5,
		},
		ImpactColorA = Color3.fromRGB(255, 195, 110),
		ImpactColorB = Color3.fromRGB(65, 62, 68),
		IdleVFX = "None",
	},

	TumiSacrificio = {
		Id = "TumiSacrificio",
		DisplayName = "Tumi del Sacrificio",
		Order = 7,
		Rarity = "Epic",
		WeaponClass = "Heavy",
		AcquireSource = "Boss",
		Price = 6900,
		MaterialCost = { Plata = 54, Constelacion = 3 },
		Description = "Hacha ceremonial andina de oro con turquesas y plumas.",
		SubstatSummary = "Sangrado III (+30, +10% Stamina al detonar) | +15% Fuego | Daño 52",
		Damage = 52,
		AttackSpeed = 0.9,
		ComboCount = 3,
		HitstopSec = 0.06,
		ShakeIntensity = 0.56,
		ScaleStuds = 5.8,
		BleedBuildUp = 30,
		BleedStaminaRestore = 0.10,
		FireDamageBonus = 0.15,
		PartStyles = {
			Blade = { Color = Color3.fromRGB(242, 196, 78), Material = Enum.Material.Metal },
			Guard = { Color = Color3.fromRGB(224, 174, 56), Material = Enum.Material.Metal },
			Gems = { Color = Color3.fromRGB(38, 212, 206), Material = Enum.Material.Neon },
			Feathers = { Color = Color3.fromRGB(152, 78, 42), Material = Enum.Material.Fabric },
			Grip = { Color = Color3.fromRGB(76, 44, 26), Material = Enum.Material.Wood },
			Pommel = { Color = Color3.fromRGB(224, 174, 56), Material = Enum.Material.Metal },
		},
		Trail = {
			ColorA = Color3.fromRGB(255, 212, 68),
			ColorB = Color3.fromRGB(255, 108, 26),
			Lifetime = 0.29,
			LightEmission = 0.78,
			TransparencyStart = 0.15,
			WidthFactor = 1.3,
		},
		ImpactColorA = Color3.fromRGB(255, 185, 52),
		ImpactColorB = Color3.fromRGB(235, 65, 25),
		IdleVFX = "None",
	},

	FiloPactoCantuna = {
		Id = "FiloPactoCantuna",
		DisplayName = "Filo del Pacto de Cantuña",
		Order = 8,
		Rarity = "Legendary",
		WeaponClass = "MediumSword",
		AcquireSource = "Forge",
		Price = 11500,
		MaterialCost = { Plata = 80, Constelacion = 5 },
		Description = "Roca volcánica dentada con runas incandescentes, cráneo y cadenas.",
		SubstatSummary = "Quemadura 8 DPS (3s) | +5% Robo Vida | Ceniza -10% Def | Daño 55",
		Damage = 55,
		AttackSpeed = 0.95,
		ComboCount = 4,
		HitstopSec = 0.056,
		ShakeIntensity = 0.52,
		ScaleStuds = 5.9,
		BurnDPS = 8,
		BurnDuration = 3.0,
		Lifesteal = 0.05,
		AshDebuffDef = 0.10,
		PartStyles = {
			Blade = { Color = Color3.fromRGB(38, 36, 42), Material = Enum.Material.Slate },
			Runes = { Color = Color3.fromRGB(255, 78, 18), Material = Enum.Material.Neon },
			Gems = { Color = Color3.fromRGB(255, 85, 20), Material = Enum.Material.Neon },
			Guard = { Color = Color3.fromRGB(62, 58, 66), Material = Enum.Material.Metal },
			Chains = { Color = Color3.fromRGB(58, 54, 58), Material = Enum.Material.Metal },
			Grip = { Color = Color3.fromRGB(56, 36, 28), Material = Enum.Material.Leather },
			Pommel = { Color = Color3.fromRGB(64, 60, 68), Material = Enum.Material.Metal },
		},
		Trail = {
			ColorA = Color3.fromRGB(255, 76, 18),
			ColorB = Color3.fromRGB(35, 24, 24),
			Lifetime = 0.29,
			LightEmission = 0.80,
			TransparencyStart = 0.15,
			WidthFactor = 1.15,
		},
		ImpactColorA = Color3.fromRGB(255, 92, 22),
		ImpactColorB = Color3.fromRGB(28, 24, 26),
		IdleVFX = "LavaEmbers",
	},

	-- ========================================================================
	-- LEGENDARIAS PREMIUM (ROBUX — Balanceadas Anti-P2W + Modo Celestial 12 Combos)
	-- ========================================================================
	EspadaFlamigeraSanMiguel = {
		Id = "EspadaFlamigeraSanMiguel",
		DisplayName = "Espada Flamígera de San Miguel",
		Order = 9,
		Rarity = "Legendary",
		WeaponClass = "MediumSword",
		IsRobux = true,
		GamepassId = 2129622217, -- Espada Flamígera de San Miguel (Creator Hub Pass)
		AcquireSource = "Robux",
		Price = 13500,
		MaterialCost = { Plata = 88, Constelacion = 5 },
		Description = "Hoja flamígera ondulada con alas doradas y pomo solar. [MODO CELESTIAL 12 COMBOS]",
		SubstatSummary = "Quemadura 10 DPS | +12% Crit | -10% Stamina | +8% Vel | Celestial 12",
		Damage = 54,
		AttackSpeed = 1.1,
		ComboCount = 4,
		HitstopSec = 0.052,
		ShakeIntensity = 0.50,
		ScaleStuds = 5.8,
		BurnDPS = 10,
		BurnDuration = 3.0,
		CritChance = 0.12,
		StaminaCostMult = 0.90,
		CombatWalkSpeedBonus = 0.08,
		HasCelestial12 = true,
		CelestialModeName = "IRA DEL ARCÁNGEL",
		CelestialType = "ArchangelFire",
		PartStyles = {
			Blade = { Color = Color3.fromRGB(232, 234, 242), Material = Enum.Material.Metal },
			Runes = { Color = Color3.fromRGB(255, 168, 36), Material = Enum.Material.Neon },
			Wings = { Color = Color3.fromRGB(245, 198, 68), Material = Enum.Material.Metal },
			Guard = { Color = Color3.fromRGB(245, 198, 68), Material = Enum.Material.Metal },
			Gems = { Color = Color3.fromRGB(220, 22, 38), Material = Enum.Material.Neon },
			Grip = { Color = Color3.fromRGB(132, 20, 28), Material = Enum.Material.Leather },
			Pommel = { Color = Color3.fromRGB(245, 198, 68), Material = Enum.Material.Metal },
		},
		Trail = {
			ColorA = Color3.fromRGB(255, 225, 95),
			ColorB = Color3.fromRGB(255, 110, 24),
			Lifetime = 0.30,
			LightEmission = 0.95,
			TransparencyStart = 0.12,
			WidthFactor = 1.2,
		},
		ImpactColorA = Color3.fromRGB(255, 225, 105),
		ImpactColorB = Color3.fromRGB(255, 115, 28),
		IdleVFX = "GoldenFlames",
	},

	LanzaVirgenApocaliptica = {
		Id = "LanzaVirgenApocaliptica",
		DisplayName = "Lanza de la Virgen Apocalíptica",
		Order = 10,
		Rarity = "Legendary",
		WeaponClass = "Spear",
		IsRobux = true,
		GamepassId = 2132972742, -- Lanza de la Virgen Apocalíptica (Creator Hub Pass)
		AcquireSource = "Robux",
		Price = 15000,
		MaterialCost = { Plata = 95, Constelacion = 6 },
		Description = "Lanza estelar plateada con figura alada sobre media luna y serpiente. [MODO CELESTIAL 12 COMBOS]",
		SubstatSummary = "+15% Perforación | +15% Crit | -12% Stamina | +10% Alcance | Celestial 12",
		Damage = 50,
		AttackSpeed = 1.2,
		ComboCount = 4,
		HitstopSec = 0.048,
		ShakeIntensity = 0.46,
		ScaleStuds = 7.4,
		ArmorPenetration = 0.15,
		CritChance = 0.15,
		StaminaCostMult = 0.88,
		RangeBonus = 0.10,
		HasCelestial12 = true,
		CelestialModeName = "ASCENSIÓN APOCALÍPTICA",
		CelestialType = "ApocalypticStar",
		PartStyles = {
			Blade = { Color = Color3.fromRGB(224, 232, 246), Material = Enum.Material.Metal },
			Runes = { Color = Color3.fromRGB(130, 220, 255), Material = Enum.Material.Neon },
			Wings = { Color = Color3.fromRGB(242, 202, 86), Material = Enum.Material.Metal },
			Guard = { Color = Color3.fromRGB(228, 234, 245), Material = Enum.Material.Metal },
			Chains = { Color = Color3.fromRGB(58, 66, 76), Material = Enum.Material.Metal },
			Feathers = { Color = Color3.fromRGB(230, 236, 248), Material = Enum.Material.Fabric },
			Grip = { Color = Color3.fromRGB(74, 34, 24), Material = Enum.Material.Wood },
			Pommel = { Color = Color3.fromRGB(215, 224, 238), Material = Enum.Material.Metal },
		},
		Trail = {
			ColorA = Color3.fromRGB(145, 225, 255),
			ColorB = Color3.fromRGB(255, 250, 230),
			Lifetime = 0.28,
			LightEmission = 0.95,
			TransparencyStart = 0.12,
			WidthFactor = 1.05,
		},
		ImpactColorA = Color3.fromRGB(150, 228, 255),
		ImpactColorB = Color3.fromRGB(255, 238, 170),
		IdleVFX = "StarDust",
	},
} :: { [string]: WeaponDef }

function WeaponConfig.Get(weaponId: string?): WeaponDef
	if weaponId and WeaponConfig.WEAPONS[weaponId] then
		return WeaponConfig.WEAPONS[weaponId]
	end
	return WeaponConfig.WEAPONS.EstoqueColonial
end

function WeaponConfig.GetOrderedList(): { WeaponDef }
	local list: { WeaponDef } = {}
	for _, def in pairs(WeaponConfig.WEAPONS) do
		table.insert(list, def)
	end
	table.sort(list, function(a, b)
		return a.Order < b.Order
	end)
	return list
end

return WeaponConfig
