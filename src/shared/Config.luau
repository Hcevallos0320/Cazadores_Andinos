--!strict
-- Config.luau — Parámetros centrales del Vertical Slice (Fase 3)

local Config = {}

-- Coordenadas de integración de activos importados en la plaza 200x200
Config.World = {
	-- La Basílica reemplaza la vieja fachada de bloques al norte de la plaza
	BasilicaPosition = Vector3.new(0, 0, -90),
	BasilicaYawDeg = 0, -- Exportada con +Y arriba desde Blender (-Y frontal -> +Z mirando hacia la plaza)

	-- 8 ubicaciones controladas para los faroles coloniales de Blender
	LanternSpots = {
		{ Pos = Vector3.new(-16, 0, -16), YawDeg = 45 },
		{ Pos = Vector3.new(16, 0, -16), YawDeg = 135 },
		{ Pos = Vector3.new(-16, 0, 16), YawDeg = -45 },
		{ Pos = Vector3.new(16, 0, 16), YawDeg = -135 },
		{ Pos = Vector3.new(-24, 0, -48), YawDeg = 0 },
		{ Pos = Vector3.new(24, 0, -48), YawDeg = 180 },
		{ Pos = Vector3.new(-24, 0, 52), YawDeg = 0 },
		{ Pos = Vector3.new(24, 0, 52), YawDeg = 180 },
	},

	-- Luz cálida controlada para cada ColonialLantern (sin círculos amarillos quemados)
	LanternLight = {
		Color = Color3.fromRGB(255, 198, 135),
		Brightness = 1.15,
		Range = 38,
		Shadows = true,
	},
}

-- Parámetros de la Espada del Cazador (HunterSword)
Config.Sword = {
	ToolName = "Espada del Cazador",
	Damage = 35,
	CritDamage = 55,
	CritChance = 0.22,
	Cooldown = 0.52,
	HitboxSize = Vector3.new(8.5, 6.5, 9.5),
	HitboxForwardOffset = 5.0,
	KnockbackSpeed = 38,
}

-- Parámetros del Demonio Élite (El Penitente del Abismo)
Config.Demon = {
	DisplayName = "El Penitente del Abismo",
	MaxHealth = 180,
	WalkSpeed = 13,
	ChaseSpeed = 16,
	AggroRange = 52,
	AttackRange = 9.5,
	AttackDamage = 18,
	TelegraphDuration = 0.45,
	AttackCooldown = 1.85,
	CoinReward = 50,
	RespawnDelay = 16,

	-- Límite Sur de la Zona 2 (Gran Plaza de la Basílica). Más allá de Z = 74 comienza la Zona 1 (Paseo Comercial Seguro).
	CombatZoneMaxZ = 74.0,

	-- 4 puntos de patrulla despejados en la Zona 2 (2 a los costados de la fuente y 2 frente a la escalinata)
	SpawnPoints = {
		Vector3.new(-26, 0, 4),
		Vector3.new(26, 0, 4),
		Vector3.new(-18, 0, -34),
		Vector3.new(18, 0, -34),
	},
}

return table.freeze(Config)
