--!strict
-- WeaponAnimations.luau — Animaciones procedurales Souls/Bloodborne por Clase de Arma (Motor6D.C0 puro)
-- Funciona 100% sin AnimationId externos bloqueados:
--   - Rapier (Estoque): Pose de esgrima elegante + combo rápido 4 golpes (estocada -> diagonal -> doble -> perforante)
--   - MediumSword (Espada Media): Guardia firme + combo fluido 4 golpes (der -> izq -> giro asc -> golpe fuerte desc)
--   - Heavy (Pesada): Arma sobre el hombro estilo Dark Souls + combo 3 golpes (barrido -> ascendente -> aplastamiento vertical)
--   - Spear (Lanza): Pose a dos manos + combo 4 golpes (estocada larga -> barrido 360 -> doble rápida -> salto estocada desc)

local WeaponAnimations = {}

export type PoseTuple = {
	Waist: CFrame,
	RSh: CFrame,
	REl: CFrame,
	LSh: CFrame,
	LEl: CFrame,
}

local function lerpCF(a: CFrame, b: CFrame, t: number): CFrame
	return a:Lerp(b, math.clamp(t, 0, 1))
end

local function easeOut(t: number): number
	local c = math.clamp(t, 0, 1)
	return math.sin(c * math.pi * 0.5)
end

local function easeInPow(t: number): number
	local c = math.clamp(t, 0, 1)
	return c * c
end

function WeaponAnimations.GetIdlePose(weaponClass: string, now: number): (CFrame, CFrame, CFrame, CFrame, CFrame)
	local breath = math.sin(now * 2.5)

	if weaponClass == "Rapier" then
		-- Pose de esgrima elegante: perfil ladeado, brazo derecho extendido en guardia, mano izquierda equilibrada atrás
		return CFrame.Angles(math.rad(-3), math.rad(36 + breath * 1.6), 0),
			CFrame.Angles(math.rad(68 + breath * 2.0), math.rad(-14), math.rad(-10)),
			CFrame.Angles(math.rad(28), 0, 0),
			CFrame.Angles(math.rad(-18 - breath * 2.0), math.rad(32), math.rad(38)),
			CFrame.Angles(math.rad(65), 0, 0)
	elseif weaponClass == "Heavy" then
		-- Pose Dark Souls: arma pesada descansando sobre el hombro derecho
		return CFrame.Angles(math.rad(-6), math.rad(18 + breath * 1.4), math.rad(3)),
			CFrame.Angles(math.rad(138 + breath * 2.2), math.rad(-18), math.rad(-16)),
			CFrame.Angles(math.rad(68), 0, 0),
			CFrame.Angles(math.rad(32 - breath * 1.5), math.rad(24), math.rad(16)),
			CFrame.Angles(math.rad(52), 0, 0)
	elseif weaponClass == "Spear" then
		-- Pose de combate a dos manos con lanza baja lista para estocada
		return CFrame.Angles(math.rad(-6), math.rad(28 + breath * 1.5), 0),
			CFrame.Angles(math.rad(52 + breath * 2.0), math.rad(-22), math.rad(-16)),
			CFrame.Angles(math.rad(46), 0, 0),
			CFrame.Angles(math.rad(66 - breath * 1.8), math.rad(-26), math.rad(-18)),
			CFrame.Angles(math.rad(42), 0, 0)
	else
		-- MediumSword: Guardia firme y equilibrada
		return CFrame.Angles(math.rad(-4), math.rad(16 + breath * 1.5), 0),
			CFrame.Angles(math.rad(36 + breath * 2.4), math.rad(-16), math.rad(-14)),
			CFrame.Angles(math.rad(38), 0, 0),
			CFrame.Angles(math.rad(22 - breath * 2.0), math.rad(18), math.rad(14)),
			CFrame.Angles(math.rad(42), 0, 0)
	end
end

-- Evalúa los 5 Motor6D durante el ataque (t en 0..1) según clase de arma y golpe del combo (1..4)
function WeaponAnimations.EvaluateAttack(
	weaponClass: string,
	step: number,
	t: number,
	idleW: CFrame,
	idleRS: CFrame,
	idleRE: CFrame,
	idleLS: CFrame,
	idleLE: CFrame
): (CFrame, CFrame, CFrame, CFrame, CFrame)
	local waist, rSh, rEl, lSh, lEl = idleW, idleRS, idleRE, idleLS, idleLE

	-- ========================================================================
	-- CLASE 1: ESTOQUE (RAPIER) — 4 golpes veloces de esgrima
	-- ========================================================================
	if weaponClass == "Rapier" then
		if step == 1 then
			-- 1. Estocada recta veloz
			if t < 0.22 then
				local p = t / 0.22
				waist = lerpCF(idleW, CFrame.Angles(math.rad(4), math.rad(52), 0), p)
				rSh = lerpCF(idleRS, CFrame.Angles(math.rad(42), math.rad(-22), math.rad(-12)), p)
				rEl = lerpCF(idleRE, CFrame.Angles(math.rad(78), 0, 0), p)
			elseif t < 0.65 then
				local s = easeOut((t - 0.22) / 0.43)
				waist = lerpCF(CFrame.Angles(math.rad(4), math.rad(52), 0), CFrame.Angles(math.rad(-16), math.rad(-12), 0), s)
				rSh = lerpCF(CFrame.Angles(math.rad(42), math.rad(-22), math.rad(-12)), CFrame.Angles(math.rad(96), math.rad(12), math.rad(4)), s)
				rEl = lerpCF(CFrame.Angles(math.rad(78), 0, 0), CFrame.Angles(math.rad(4), 0, 0), s)
			else
				local p = (t - 0.65) / 0.35
				waist = lerpCF(CFrame.Angles(math.rad(-16), math.rad(-12), 0), idleW, p)
				rSh = lerpCF(CFrame.Angles(math.rad(96), math.rad(12), math.rad(4)), idleRS, p)
				rEl = lerpCF(CFrame.Angles(math.rad(4), 0, 0), idleRE, p)
			end
		elseif step == 2 then
			-- 2. Corte diagonal fino
			if t < 0.20 then
				local p = t / 0.20
				waist = lerpCF(idleW, CFrame.Angles(math.rad(8), math.rad(-32), 0), p)
				rSh = lerpCF(idleRS, CFrame.Angles(math.rad(126), math.rad(-28), math.rad(-26)), p)
			elseif t < 0.68 then
				local s = easeOut((t - 0.20) / 0.48)
				waist = lerpCF(CFrame.Angles(math.rad(8), math.rad(-32), 0), CFrame.Angles(math.rad(-14), math.rad(42), 0), s)
				rSh = lerpCF(CFrame.Angles(math.rad(126), math.rad(-28), math.rad(-26)), CFrame.Angles(math.rad(10), math.rad(38), math.rad(34)), s)
				rEl = lerpCF(idleRE, CFrame.Angles(math.rad(8), 0, 0), s)
			else
				local p = (t - 0.68) / 0.32
				waist = lerpCF(CFrame.Angles(math.rad(-14), math.rad(42), 0), idleW, p)
				rSh = lerpCF(CFrame.Angles(math.rad(10), math.rad(38), math.rad(34)), idleRS, p)
			end
		elseif step == 3 then
			-- 3. Doble estocada rápida (dos pulsos de extensión)
			local pulse = math.abs(math.sin(t * math.pi * 2))
			waist = CFrame.Angles(math.rad(-12 * pulse), math.rad(28 - 40 * pulse), 0)
			rSh = CFrame.Angles(math.rad(55 + 46 * pulse), math.rad(-10 + 22 * pulse), math.rad(-8 + 14 * pulse))
			rEl = CFrame.Angles(math.rad(64 - 58 * pulse), 0, 0)
		else
			-- 4. Estocada perforante final con inclinación profunda hacia adelante
			if t < 0.28 then
				local p = t / 0.28
				waist = lerpCF(idleW, CFrame.Angles(math.rad(10), math.rad(64), 0), p)
				rSh = lerpCF(idleRS, CFrame.Angles(math.rad(34), math.rad(-36), math.rad(-18)), p)
				rEl = lerpCF(idleRE, CFrame.Angles(math.rad(92), 0, 0), p)
			elseif t < 0.66 then
				local s = easeInPow((t - 0.28) / 0.38)
				waist = lerpCF(CFrame.Angles(math.rad(10), math.rad(64), 0), CFrame.Angles(math.rad(-28), math.rad(-18), 0), s)
				rSh = lerpCF(CFrame.Angles(math.rad(34), math.rad(-36), math.rad(-18)), CFrame.Angles(math.rad(104), math.rad(16), math.rad(4)), s)
				rEl = lerpCF(CFrame.Angles(math.rad(92), 0, 0), CFrame.Angles(math.rad(2), 0, 0), s)
				lSh = lerpCF(idleLS, CFrame.Angles(math.rad(-42), math.rad(36), math.rad(46)), s)
			else
				local p = (t - 0.66) / 0.34
				waist = lerpCF(CFrame.Angles(math.rad(-28), math.rad(-18), 0), idleW, p)
				rSh = lerpCF(CFrame.Angles(math.rad(104), math.rad(16), math.rad(4)), idleRS, p)
				lSh = lerpCF(CFrame.Angles(math.rad(-42), math.rad(36), math.rad(46)), idleLS, p)
			end
		end
		return waist, rSh, rEl, lSh, lEl
	end

	-- ========================================================================
	-- CLASE 2: PESADA (HEAVY — Macana, Espadón Inquisidor, Tumi) — 3 golpes brutales
	-- ========================================================================
	if weaponClass == "Heavy" then
		if step == 1 then
			-- 1. Barrido amplio pesado desde el hombro derecho hacia la izquierda
			if t < 0.32 then
				local p = t / 0.32
				waist = lerpCF(idleW, CFrame.Angles(math.rad(10), math.rad(-54), 0), p)
				rSh = lerpCF(idleRS, CFrame.Angles(math.rad(102), math.rad(-58), math.rad(-56)), p)
				lSh = lerpCF(idleLS, CFrame.Angles(math.rad(72), math.rad(-20), math.rad(-14)), p)
			elseif t < 0.68 then
				local s = easeOut((t - 0.32) / 0.36)
				waist = lerpCF(CFrame.Angles(math.rad(10), math.rad(-54), 0), CFrame.Angles(math.rad(-18), math.rad(62), 0), s)
				rSh = lerpCF(CFrame.Angles(math.rad(102), math.rad(-58), math.rad(-56)), CFrame.Angles(math.rad(38), math.rad(56), math.rad(48)), s)
				rEl = lerpCF(idleRE, CFrame.Angles(math.rad(10), 0, 0), s)
				lSh = lerpCF(CFrame.Angles(math.rad(72), math.rad(-20), math.rad(-14)), CFrame.Angles(math.rad(32), math.rad(44), math.rad(36)), s)
			else
				local p = (t - 0.68) / 0.32
				waist = lerpCF(CFrame.Angles(math.rad(-18), math.rad(62), 0), idleW, p)
				rSh = lerpCF(CFrame.Angles(math.rad(38), math.rad(56), math.rad(48)), idleRS, p)
				lSh = lerpCF(CFrame.Angles(math.rad(32), math.rad(44), math.rad(36)), idleLS, p)
			end
		elseif step == 2 then
			-- 2. Corte ascendente pesado desde abajo izquierda hacia arriba derecha
			if t < 0.30 then
				local p = t / 0.30
				waist = lerpCF(idleW, CFrame.Angles(math.rad(-22), math.rad(56), 0), p)
				rSh = lerpCF(idleRS, CFrame.Angles(math.rad(-28), math.rad(48), math.rad(38)), p)
			elseif t < 0.68 then
				local s = easeOut((t - 0.30) / 0.38)
				waist = lerpCF(CFrame.Angles(math.rad(-22), math.rad(56), 0), CFrame.Angles(math.rad(18), math.rad(-48), 0), s)
				rSh = lerpCF(CFrame.Angles(math.rad(-28), math.rad(48), math.rad(38)), CFrame.Angles(math.rad(148), math.rad(-32), math.rad(-42)), s)
				rEl = lerpCF(idleRE, CFrame.Angles(math.rad(14), 0, 0), s)
			else
				local p = (t - 0.68) / 0.32
				waist = lerpCF(CFrame.Angles(math.rad(18), math.rad(-48), 0), idleW, p)
				rSh = lerpCF(CFrame.Angles(math.rad(148), math.rad(-32), math.rad(-42)), idleRS, p)
			end
		else
			-- 3. Aplastamiento vertical al suelo a dos manos con gran inercia
			if t < 0.40 then
				local p = t / 0.40
				waist = lerpCF(idleW, CFrame.Angles(math.rad(28), math.rad(-8), 0), p)
				rSh = lerpCF(idleRS, CFrame.Angles(math.rad(178), math.rad(-6), math.rad(-10)), p)
				lSh = lerpCF(idleLS, CFrame.Angles(math.rad(165), math.rad(16), math.rad(12)), p)
			elseif t < 0.66 then
				local s = easeInPow((t - 0.40) / 0.26)
				waist = lerpCF(CFrame.Angles(math.rad(28), math.rad(-8), 0), CFrame.Angles(math.rad(-36), math.rad(12), 0), s)
				rSh = lerpCF(CFrame.Angles(math.rad(178), math.rad(-6), math.rad(-10)), CFrame.Angles(math.rad(-52), math.rad(10), math.rad(8)), s)
				lSh = lerpCF(CFrame.Angles(math.rad(165), math.rad(16), math.rad(12)), CFrame.Angles(math.rad(-42), math.rad(-12), math.rad(-8)), s)
				rEl = lerpCF(idleRE, CFrame.Angles(math.rad(8), 0, 0), s)
			else
				local p = (t - 0.66) / 0.34
				waist = lerpCF(CFrame.Angles(math.rad(-36), math.rad(12), 0), idleW, p)
				rSh = lerpCF(CFrame.Angles(math.rad(-52), math.rad(10), math.rad(8)), idleRS, p)
				lSh = lerpCF(CFrame.Angles(math.rad(-42), math.rad(-12), math.rad(-8)), idleLS, p)
			end
		end
		return waist, rSh, rEl, lSh, lEl
	end

	-- ========================================================================
	-- CLASE 3: LANZA (SPEAR — Virgen Apocalíptica) — 4 golpes a dos manos
	-- ========================================================================
	if weaponClass == "Spear" then
		if step == 1 then
			-- 1. Estocada larga a dos manos
			if t < 0.24 then
				local p = t / 0.24
				waist = lerpCF(idleW, CFrame.Angles(math.rad(6), math.rad(48), 0), p)
				rSh = lerpCF(idleRS, CFrame.Angles(math.rad(28), math.rad(-26), math.rad(-16)), p)
				rEl = lerpCF(idleRE, CFrame.Angles(math.rad(82), 0, 0), p)
				lSh = lerpCF(idleLS, CFrame.Angles(math.rad(44), math.rad(-18), math.rad(-12)), p)
			elseif t < 0.65 then
				local s = easeOut((t - 0.24) / 0.41)
				waist = lerpCF(CFrame.Angles(math.rad(6), math.rad(48), 0), CFrame.Angles(math.rad(-20), math.rad(-18), 0), s)
				rSh = lerpCF(CFrame.Angles(math.rad(28), math.rad(-26), math.rad(-16)), CFrame.Angles(math.rad(96), math.rad(10), math.rad(6)), s)
				rEl = lerpCF(CFrame.Angles(math.rad(82), 0, 0), CFrame.Angles(math.rad(6), 0, 0), s)
				lSh = lerpCF(CFrame.Angles(math.rad(44), math.rad(-18), math.rad(-12)), CFrame.Angles(math.rad(82), math.rad(12), math.rad(10)), s)
			else
				local p = (t - 0.65) / 0.35
				waist = lerpCF(CFrame.Angles(math.rad(-20), math.rad(-18), 0), idleW, p)
				rSh = lerpCF(CFrame.Angles(math.rad(96), math.rad(10), math.rad(6)), idleRS, p)
				lSh = lerpCF(CFrame.Angles(math.rad(82), math.rad(12), math.rad(10)), idleLS, p)
			end
		elseif step == 2 then
			-- 2. Barrido giratorio amplio
			local spin = easeOut(t) * math.rad(360)
			waist = CFrame.Angles(math.rad(-10), spin, 0)
			rSh = CFrame.Angles(math.rad(78), math.rad(-28), math.rad(-42))
			rEl = CFrame.Angles(math.rad(14), 0, 0)
			lSh = CFrame.Angles(math.rad(72), math.rad(28), math.rad(36))
		elseif step == 3 then
			-- 3. Doble estocada rápida celestial
			local pulse = math.abs(math.sin(t * math.pi * 2))
			waist = CFrame.Angles(math.rad(-14 * pulse), math.rad(32 - 44 * pulse), 0)
			rSh = CFrame.Angles(math.rad(48 + 50 * pulse), math.rad(-16 + 24 * pulse), math.rad(-10))
			rEl = CFrame.Angles(math.rad(72 - 64 * pulse), 0, 0)
			lSh = CFrame.Angles(math.rad(56 + 32 * pulse), math.rad(-14 + 20 * pulse), 0)
		else
			-- 4. Salto corto y estocada celestial descendente (invoca pilar en Modo Celestial)
			if t < 0.35 then
				local p = t / 0.35
				waist = lerpCF(idleW, CFrame.Angles(math.rad(24), math.rad(-12), 0), p)
				rSh = lerpCF(idleRS, CFrame.Angles(math.rad(168), math.rad(-14), math.rad(-12)), p)
				lSh = lerpCF(idleLS, CFrame.Angles(math.rad(148), math.rad(18), math.rad(14)), p)
			elseif t < 0.68 then
				local s = easeInPow((t - 0.35) / 0.33)
				waist = lerpCF(CFrame.Angles(math.rad(24), math.rad(-12), 0), CFrame.Angles(math.rad(-32), math.rad(16), 0), s)
				rSh = lerpCF(CFrame.Angles(math.rad(168), math.rad(-14), math.rad(-12)), CFrame.Angles(math.rad(18), math.rad(12), math.rad(6)), s)
				lSh = lerpCF(CFrame.Angles(math.rad(148), math.rad(18), math.rad(14)), CFrame.Angles(math.rad(28), math.rad(-10), math.rad(-8)), s)
				rEl = lerpCF(idleRE, CFrame.Angles(math.rad(6), 0, 0), s)
			else
				local p = (t - 0.68) / 0.32
				waist = lerpCF(CFrame.Angles(math.rad(-32), math.rad(16), 0), idleW, p)
				rSh = lerpCF(CFrame.Angles(math.rad(18), math.rad(12), math.rad(6)), idleRS, p)
				lSh = lerpCF(CFrame.Angles(math.rad(28), math.rad(-10), math.rad(-8)), idleLS, p)
			end
		end
		return waist, rSh, rEl, lSh, lEl
	end

	-- ========================================================================
	-- CLASE 4: ESPADA MEDIA (MEDIUMSWORD) — 4 golpes fluidos Souls/Bloodborne
	-- ========================================================================
	if step == 1 then
		-- 1. Tajo horizontal derecha
		if t < 0.22 then
			local p = t / 0.22
			waist = lerpCF(idleW, CFrame.Angles(math.rad(8), math.rad(-38), 0), p)
			rSh = lerpCF(idleRS, CFrame.Angles(math.rad(132), math.rad(-28), math.rad(-32)), p)
			rEl = lerpCF(idleRE, CFrame.Angles(math.rad(32), 0, 0), p)
		elseif t < 0.68 then
			local s = easeOut((t - 0.22) / 0.46)
			waist = lerpCF(CFrame.Angles(math.rad(8), math.rad(-38), 0), CFrame.Angles(math.rad(-16), math.rad(48), 0), s)
			rSh = lerpCF(CFrame.Angles(math.rad(132), math.rad(-28), math.rad(-32)), CFrame.Angles(math.rad(-24), math.rad(44), math.rad(40)), s)
			rEl = lerpCF(CFrame.Angles(math.rad(32), 0, 0), CFrame.Angles(math.rad(10), 0, 0), s)
		else
			local p = (t - 0.68) / 0.32
			waist = lerpCF(CFrame.Angles(math.rad(-16), math.rad(48), 0), idleW, p)
			rSh = lerpCF(CFrame.Angles(math.rad(-24), math.rad(44), math.rad(40)), idleRS, p)
		end
	elseif step == 2 then
		-- 2. Tajo inverso izquierda
		if t < 0.20 then
			local p = t / 0.20
			waist = lerpCF(idleW, CFrame.Angles(math.rad(-6), math.rad(50), 0), p)
			rSh = lerpCF(idleRS, CFrame.Angles(math.rad(58), math.rad(58), math.rad(48)), p)
			rEl = lerpCF(idleRE, CFrame.Angles(math.rad(46), 0, 0), p)
		elseif t < 0.68 then
			local s = easeOut((t - 0.20) / 0.48)
			waist = lerpCF(CFrame.Angles(math.rad(-6), math.rad(50), 0), CFrame.Angles(math.rad(-10), math.rad(-48), 0), s)
			rSh = lerpCF(CFrame.Angles(math.rad(58), math.rad(58), math.rad(48)), CFrame.Angles(math.rad(72), math.rad(-44), math.rad(-56)), s)
			rEl = lerpCF(CFrame.Angles(math.rad(46), 0, 0), CFrame.Angles(math.rad(10), 0, 0), s)
		else
			local p = (t - 0.68) / 0.32
			waist = lerpCF(CFrame.Angles(math.rad(-10), math.rad(-48), 0), idleW, p)
			rSh = lerpCF(CFrame.Angles(math.rad(72), math.rad(-44), math.rad(-56)), idleRS, p)
		end
	elseif step == 3 then
		-- 3. Giro ascendente fluido
		local spin = easeOut(math.clamp(t / 0.72, 0, 1)) * math.rad(360)
		waist = CFrame.Angles(math.rad(10), spin, 0)
		rSh = lerpCF(CFrame.Angles(math.rad(12), math.rad(40), math.rad(36)), CFrame.Angles(math.rad(138), math.rad(-32), math.rad(-44)), easeOut(t))
		rEl = CFrame.Angles(math.rad(12), 0, 0)
	else
		-- 4. Golpe descendente fuerte a dos manos
		if t < 0.34 then
			local p = t / 0.34
			waist = lerpCF(idleW, CFrame.Angles(math.rad(22), math.rad(-10), 0), p)
			rSh = lerpCF(idleRS, CFrame.Angles(math.rad(174), math.rad(-8), math.rad(-10)), p)
			lSh = lerpCF(idleLS, CFrame.Angles(math.rad(148), math.rad(22), math.rad(12)), p)
		elseif t < 0.64 then
			local s = easeInPow((t - 0.34) / 0.30)
			waist = lerpCF(CFrame.Angles(math.rad(22), math.rad(-10), 0), CFrame.Angles(math.rad(-28), math.rad(18), 0), s)
			rSh = lerpCF(CFrame.Angles(math.rad(174), math.rad(-8), math.rad(-10)), CFrame.Angles(math.rad(-48), math.rad(14), math.rad(10)), s)
			lSh = lerpCF(CFrame.Angles(math.rad(148), math.rad(22), math.rad(12)), CFrame.Angles(math.rad(-28), math.rad(-14), math.rad(16)), s)
		else
			local p = (t - 0.64) / 0.36
			waist = lerpCF(CFrame.Angles(math.rad(-28), math.rad(18), 0), idleW, p)
			rSh = lerpCF(CFrame.Angles(math.rad(-48), math.rad(14), math.rad(10)), idleRS, p)
			lSh = lerpCF(CFrame.Angles(math.rad(-28), math.rad(-14), math.rad(16)), idleLS, p)
		end
	end

	return waist, rSh, rEl, lSh, lEl
end

return WeaponAnimations
