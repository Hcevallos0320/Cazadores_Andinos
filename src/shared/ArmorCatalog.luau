--!strict
-- ArmorCatalog.luau — Catálogo compartido de las 9 Armaduras de Cazadores Andinos: La Basílica
--   - 6 Comunes (desbloqueables jugando: misiones, bajas, nivel y jefes; estética colonial/indígena x Souls/Bloodborne)
--   - 3 Premium (Robux / GamePass: superiores a las comunes, situacionales entre sí con 2 pasivas equilibradas cada una)

export type ArmorPassive = {
	Name: string,
	Description: string,
}

export type ArmorDef = {
	Id: string,
	Order: number,
	Name: string,
	Tier: "Common" | "Premium",
	EraStyle: string,
	Lore: string,
	UnlockText: string,
	CoinCost: number?, -- Si también puede desbloquearse con monedas al cumplir requisito
	RequiredLevel: number?,
	RequiredKills: number?,
	RequiredQuest: string?,
	RequiredBoss: string?,
	RobuxPrice: number?,
	GamePassId: number?, -- Reemplazar 0 por el GamePassId real al publicar en Roblox Creator Hub
	AccentColor: { number },
	Stats: {
		BonusHP: number,
		BonusStamina: number,
		BonusDefense: number, -- Fracción: 0.10 = +10% reducción de daño
		BonusSkillDmg: number, -- Fracción: 0.12 = +12% daño en Q/E/R
		SkillCooldownReduction: number, -- Fracción: 0.10 = -10% CD en Q/E/R
	},
	Passives: { ArmorPassive },
}

local LIST: { ArmorDef } = {
	-- ========================================================================
	-- 6 ARMADURAS COMUNES (DESBLOQUEABLES POR TODOS LOS JUGADORES)
	-- ========================================================================
	{
		Id = "Armor_01_RondadorQuito",
		Order = 1,
		Name = "Capote del Rondador Nocturno",
		Tier = "Common",
		EraStyle = "Guardia Colonial de Quito (s. XVIII) × Bloodborne",
		Lore = "Tricornio oscuro y esclavina de cuero curtido usada por los vigías que patrullaban las calles neblinosas de Quito.",
		UnlockText = "Alcanzar Nivel 2 (o 120 Monedas)",
		CoinCost = 120,
		RequiredLevel = 2,
		AccentColor = { 168, 124, 64 },
		Stats = {
			BonusHP = 25,
			BonusStamina = 15,
			BonusDefense = 0.04,
			BonusSkillDmg = 0.0,
			SkillCooldownReduction = 0.0,
		},
		Passives = {},
	},
	{
		Id = "Armor_02_GuerreroCaranqui",
		Order = 2,
		Name = "Atuendo del Centinela Caranqui",
		Tier = "Common",
		EraStyle = "Guerrero Indígena Andino × Dark Souls",
		Lore = "Unku reforzado con placas pectorales de cobre martillado y tejido carmesí de resistencia ancestral.",
		UnlockText = "Completar la misión de Cantuña ('La Piedra que Faltó')",
		RequiredQuest = "MissingStone",
		AccentColor = { 195, 118, 56 },
		Stats = {
			BonusHP = 40,
			BonusStamina = 20,
			BonusDefense = 0.06,
			BonusSkillDmg = 0.0,
			SkillCooldownReduction = 0.0,
		},
		Passives = {},
	},
	{
		Id = "Armor_03_TercioReal",
		Order = 3,
		Name = "Coraza del Tercio Marchito",
		Tier = "Common",
		EraStyle = "Infantería Española Colonial × Dark Souls",
		Lore = "Morrión crestado y peto de acero abollado de un veterano español que juró custodiar el atrio de la Basílica.",
		UnlockText = "Derrotar 20 enemigos (o 260 Monedas)",
		CoinCost = 260,
		RequiredKills = 20,
		AccentColor = { 145, 152, 168 },
		Stats = {
			BonusHP = 55,
			BonusStamina = 10,
			BonusDefense = 0.09,
			BonusSkillDmg = 0.0,
			SkillCooldownReduction = 0.0,
		},
		Passives = {},
	},
	{
		Id = "Armor_04_ChamanYachak",
		Order = 4,
		Name = "Manto Ritual del Yachak",
		Tier = "Common",
		EraStyle = "Chamán Indígena del Páramo × Fantasía Oscura",
		Lore = "Máscara ritual astada y poncho ceremonial tejido con ceniza volcánica que canaliza los espíritus de la cordillera.",
		UnlockText = "Derrotar a Supay Chamán (Piso 2 de la Basílica)",
		RequiredBoss = "SupayChaman",
		AccentColor = { 225, 92, 38 },
		Stats = {
			BonusHP = 45,
			BonusStamina = 25,
			BonusDefense = 0.07,
			BonusSkillDmg = 0.08,
			SkillCooldownReduction = 0.0,
		},
		Passives = {},
	},
	{
		Id = "Armor_05_InquisidorVoto",
		Order = 5,
		Name = "Hábito Negro del Inquisidor",
		Tier = "Common",
		EraStyle = "Clérigo Gótico Colonial × Bloodborne",
		Lore = "Sombrero de ala ancha, media máscara de plata y estola carmesí consagrada para cazar horrores nocturnos.",
		UnlockText = "Derrotar a La Tunda — Acechadora Carmesí (Piso 4)",
		RequiredBoss = "LaTunda",
		AccentColor = { 190, 48, 62 },
		Stats = {
			BonusHP = 65,
			BonusStamina = 20,
			BonusDefense = 0.10,
			BonusSkillDmg = 0.0,
			SkillCooldownReduction = 0.0,
		},
		Passives = {},
	},
	{
		Id = "Armor_06_CaciqueAbismo",
		Order = 6,
		Name = "Armadura del Cacique del Abismo",
		Tier = "Common",
		EraStyle = "Élite Inca-Obsidiana × Dark Souls",
		Lore = "Forjada en obsidiana volcánica y oro viejo sobre las brasas del trono subterráneo de las Catacumbas.",
		UnlockText = "Derrotar a Iwia — Señor del Abismo (Catacumbas)",
		RequiredBoss = "Iwia",
		AccentColor = { 215, 135, 45 },
		Stats = {
			BonusHP = 85,
			BonusStamina = 25,
			BonusDefense = 0.12,
			BonusSkillDmg = 0.05,
			SkillCooldownReduction = 0.0,
		},
		Passives = {},
	},

	-- ========================================================================
	-- 3 ARMADURAS PREMIUM (ROBUX — SITUACIONALES Y EQUILIBRADAS ENTRE SÍ)
	-- ========================================================================
	{
		Id = "Armor_07_IntiReySol",
		Order = 7,
		Name = "Armadura Sagrada de Inti, Rey del Sol",
		Tier = "Premium",
		EraStyle = "Emperador Solar Inca • Rol: Habilidades y Ofensiva",
		Lore = "Corona radiante de nueve rayos de oro imperial, turquesa sagrada y alas de cóndor que irradian el fuego eterno del Inti.",
		UnlockText = "Exclusiva Premium (399 Robux)",
		RobuxPrice = 399,
		GamePassId = 2133130469, -- Armadura Sagrada de Inti, Rey del Sol (Creator Hub Pass)
		AccentColor = { 255, 205, 55 },
		Stats = {
			BonusHP = 95,
			BonusStamina = 35,
			BonusDefense = 0.13,
			BonusSkillDmg = 0.12,
			SkillCooldownReduction = 0.10,
		},
		Passives = {
			{
				Name = "Bendición del Cenit",
				Description = "+12% daño en Habilidades (Q, E, R) y -10% tiempo de enfriamiento.",
			},
			{
				Name = "Resplandor de Inti",
				Description = "Cada 5to golpe de espada libera un pulso solar (+10 daño extra en área corta).",
			},
		},
	},
	{
		Id = "Armor_08_ConquistadorReal",
		Order = 8,
		Name = "Gala Áurea del Gran Hidalgo Español",
		Tier = "Premium",
		EraStyle = "Noble Conquistador / Burgués • Rol: Duelo, Parry y Fortuna",
		Lore = "Acero negro pavonado con filigrana barroca de oro, gola imperial, penacho real y capa de terciopelo de la corte.",
		UnlockText = "Exclusiva Premium (399 Robux)",
		RobuxPrice = 399,
		GamePassId = 2132884869, -- Gala Áurea del Gran Hidalgo Español (Creator Hub Pass)
		AccentColor = { 235, 185, 85 },
		Stats = {
			BonusHP = 105,
			BonusStamina = 30,
			BonusDefense = 0.15,
			BonusSkillDmg = 0.0,
			SkillCooldownReduction = 0.0,
		},
		Passives = {
			{
				Name = "Esgrima de la Corte",
				Description = "Ventana de Parry +0.05 s; cada Parry restaura +18 Estamina y potencia Riposte +15%.",
			},
			{
				Name = "Tributo de la Corona",
				Description = "+15% Monedas y +10% XP al abatir enemigos, y esquivar cuesta 3 menos de Estamina.",
			},
		},
	},
	{
		Id = "Armor_09_SincretismoDemoniaco",
		Order = 9,
		Name = "Armadura del Pacto Mestizo",
		Tier = "Premium",
		EraStyle = "Fusión Español-Indígena Rúnica • Rol: Agresión y Caza de Jefes",
		Lore = "Mitad morrión español quebrado, mitad cráneo ritual inca, unidos por runas demoníacas ardientes del Uku Pacha.",
		UnlockText = "Exclusiva Premium (399 Robux)",
		RobuxPrice = 399,
		GamePassId = 2133018747, -- Armadura del Pacto Mestizo (Creator Hub Pass)
		AccentColor = { 255, 68, 42 },
		Stats = {
			BonusHP = 100,
			BonusStamina = 30,
			BonusDefense = 0.14,
			BonusSkillDmg = 0.0,
			SkillCooldownReduction = 0.0,
		},
		Passives = {
			{
				Name = "Sed del Pacto",
				Description = "Tus golpes de espada absorben +2 HP de vitalidad (enfriamiento interno 0.45 s).",
			},
			{
				Name = "Runas de Sangre Mestiza",
				Description = "Con menos de 40% de Vida: +14% daño con espada y +8% reducción de daño adicional.",
			},
		},
	},
}

local BY_ID: { [string]: ArmorDef } = {}
for _, def in ipairs(LIST) do
	BY_ID[def.Id] = def
end

local ArmorCatalog = {
	List = LIST,
	ById = BY_ID,
}

function ArmorCatalog.Get(armorId: string): ArmorDef?
	return BY_ID[armorId]
end

return ArmorCatalog
