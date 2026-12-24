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
		{ Pos = Vector3.new(-65, 0, -40), YawDeg = 0 },
		{ Pos = Vector3.new(65, 0, -40), YawDeg = 180 },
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

-- Parámetros del Enemigo (Aya Huma)
Config.Demon = {
	DisplayName = "Aya Huma",
	MaxHealth = 210,
	WalkSpeed = 14,
	ChaseSpeed = 17.5,
	AggroRange = 54,
	AttackRange = 10.0,
	AttackDamage = 20,
	TelegraphDuration = 0.45,
	AttackCooldown = 1.45,
	CoinReward = 55,
	RespawnDelay = 16,

	-- Límite Sur de la Zona 2 (Gran Plaza de la Basílica). Más allá de Z = 74 comienza la Zona 1 (Paseo Comercial Seguro).
	CombatZoneMaxZ = 74.0,

	-- 13 puntos de patrulla bien distribuidos en la Plaza Principal (6 base + 7 nuevos, lejos de SpawnLocation Z=210 y SafeZone Z>74)
	SpawnPoints = {
		Vector3.new(-30, 0, 12),
		Vector3.new(30, 0, 12),
		Vector3.new(-26, 0, -16),
		Vector3.new(26, 0, -16),
		Vector3.new(-16, 0, -38),
		Vector3.new(16, 0, -38),
		-- 7 nuevos puntos en Plaza Central y costados (verificados por Raycast)
		Vector3.new(-52, 0, 26),
		Vector3.new(52, 0, 26),
		Vector3.new(-54, 0, -10),
		Vector3.new(54, 0, -10),
		Vector3.new(-42, 0.88, -44),
		Vector3.new(42, 0.88, -44),
		Vector3.new(0, 0.08, 44),
	},
}

-- 6 puntos de aparición en la Zona del Río (orilla firme / RiverStoneWalkway, cero agua profunda)
Config.RiverSpawnPoints = {
	Vector3.new(-304.0, -13.5, -272.4),
	Vector3.new(-400.0, -13.1, -267.5),
	Vector3.new(-496.0, -13.2, -265.2),
	Vector3.new(-592.0, -12.5, -265.8),
	Vector3.new(-712.0, -12.4, -270.6),
	Vector3.new(-808.0, -13.5, -276.7),
}

-- 5 puntos de aparición escalonados en el Camino de la Cueva (entrada y pasarela TunnelRightWalkway)
Config.CavePathSpawnPoints = {
	Vector3.new(-856.0, -13.5, -280.1),
	Vector3.new(-880.0, -13.5, -258.2),
	Vector3.new(-908.0, -13.5, -258.2),
	Vector3.new(-936.0, -13.5, -258.2),
	Vector3.new(-964.0, -13.5, -258.2),
}

-- Zonas Seguras (Paseo Comercial inicial + Gran Plaza Colonial Redonda + SafeZone_Anciano abajo)
Config.SafeZones = {
	ColonialPlazaCenter = Vector3.new(-665, 0, 20),
	ColonialPlazaRadius = 160,
	AncianoCenter = Vector3.new(-1024, -104, -228),
	AncianoSize = Vector3.new(68, 46, 92),
}

function Config.IsInAncianoSafeZone(pos: Vector3): boolean
	local c = Config.SafeZones.AncianoCenter
	local half = Config.SafeZones.AncianoSize * 0.5
	return math.abs(pos.X - c.X) <= half.X
		and math.abs(pos.Y - c.Y) <= half.Y
		and math.abs(pos.Z - c.Z) <= half.Z
end

function Config.IsInSafeZone(pos: Vector3): boolean
	-- 0. SafeZone_Anciano (zona inferior alrededor del Anciano Guardián)
	if Config.IsInAncianoSafeZone(pos) then
		return true
	end
	-- Interiores (Basílica en X~3000, Catacumbas en X~6000) nunca son Zona Segura
	if pos.X > 500 or pos.Y > 80 then
		return false
	end
	-- 1. Paseo Comercial Seguro (frente al SpawnLocation)
	if pos.Z > (Config.Demon.CombatZoneMaxZ or 74.0) and pos.X > -125 and pos.X < 125 then
		return true
	end
	-- 2. Gran Plaza Colonial Redonda (solo el círculo de la plaza en (-665, 20), radio 160 studs)
	local dx = pos.X - Config.SafeZones.ColonialPlazaCenter.X
	local dz = pos.Z - Config.SafeZones.ColonialPlazaCenter.Z
	if (dx * dx + dz * dz) <= (Config.SafeZones.ColonialPlazaRadius * Config.SafeZones.ColonialPlazaRadius) then
		return true
	end
	return false
end

return table.freeze(Config)
