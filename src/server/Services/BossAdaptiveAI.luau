--!strict
-- BossAdaptiveAI.luau — IA Adaptativa compartida para TODOS los Jefes y Minijefes
--   1. Escalado dinámico multijugador (+35% vida/defensa efectiva por jugador adicional en BossArenaZone)
--   2. Anti-cheese Parry spam (tras 2 Parrys consecutivos: 75% ataque Rojo imbloqueable + variación windup ±0.12s)
--   3. Anti-kiting (si el objetivo se queda a > 24 studs por 3.5s: +20% velocidad + prioriza embestida/alcance)
--   4. Fase de Furia (< 50% HP): -22% cooldown entre ataques + aura visual intensa + etiqueta FASE II

local BossAdaptiveAI = {}

export type AdaptiveTracker = {
	MaxPlayersScaled: number,
	KiteSeconds: number,
	KiteBoostUntil: number,
	RageApplied: boolean,
}

export type AttackDecision = {
	ForceUnblockable: boolean,
	WindupDelta: number,
	CooldownMult: number,
	ShouldChainRedFollowup: boolean,
}

function BossAdaptiveAI.NewTracker(): AdaptiveTracker
	return {
		MaxPlayersScaled = 1,
		KiteSeconds = 0,
		KiteBoostUntil = 0,
		RageApplied = false,
	}
end

-- Escalado multijugador (+35% HP por jugador adicional en la arena)
function BossAdaptiveAI.ApplyMultiplayerScaling(tracker: AdaptiveTracker, bossModel: Model, hum: Humanoid, baseMaxHP: number, activePlayerCount: number)
	local count = math.max(1, activePlayerCount)
	if count <= tracker.MaxPlayersScaled then
		return
	end
	tracker.MaxPlayersScaled = count
	local mult = 1.0 + 0.35 * (count - 1)
	local newMax = math.floor(baseMaxHP * mult + 0.5)
	if newMax > hum.MaxHealth then
		local ratio = if hum.MaxHealth > 0 then math.clamp(hum.Health / hum.MaxHealth, 0, 1) else 1
		hum.MaxHealth = newMax
		hum.Health = math.max(1, math.floor(newMax * ratio + 0.5))
		bossModel:SetAttribute("MultiplayerScale", mult)
	end
end

-- Anti-kiting: si el objetivo está a > 24 studs durante 3.5s -> +20% velocidad y priorizar gap-closer
function BossAdaptiveAI.UpdateKiting(tracker: AdaptiveTracker, distToTarget: number, dt: number): (boolean, number)
	local now = os.clock()
	if distToTarget > 24.0 then
		tracker.KiteSeconds += dt
		if tracker.KiteSeconds >= 3.5 then
			tracker.KiteBoostUntil = now + 4.5
			tracker.KiteSeconds = 0
		end
	else
		tracker.KiteSeconds = math.max(0, tracker.KiteSeconds - dt * 1.5)
	end
	local boosted = now < tracker.KiteBoostUntil
	return boosted, if boosted then 1.20 else 1.0
end

-- Decisión adaptativa pre-ataque (anti-spam de Parry + reducción de cooldown -22% en Fase II)
function BossAdaptiveAI.EvaluateAttack(bossModel: Model, isRage: boolean): AttackDecision
	local consecParries = tonumber(bossModel:GetAttribute("ConsecutiveParries")) or 0
	local forceUnblockable = false
	local windupDelta = 0.0

	if consecParries >= 2 then
		bossModel:SetAttribute("ConsecutiveParries", 0)
		if math.random() <= 0.75 then
			forceUnblockable = true
		end
		windupDelta = if math.random() < 0.5 then -0.12 else 0.12
	elseif isRage then
		windupDelta = (math.random() - 0.5) * 0.16
	end

	return {
		ForceUnblockable = forceUnblockable,
		WindupDelta = windupDelta,
		CooldownMult = if isRage then 0.78 else 1.0,
		ShouldChainRedFollowup = isRage and (not forceUnblockable) and (math.random() <= 0.45),
	}
end

-- Aura visual de Fase II (< 50% HP)
function BossAdaptiveAI.ActivateRageAura(tracker: AdaptiveTracker, bossModel: Model, auraColor: Color3)
	if tracker.RageApplied then
		return
	end
	tracker.RageApplied = true
	bossModel:SetAttribute("IsRagePhase", true)

	local existingHL = bossModel:FindFirstChild("RagePhaseHighlight")
	if not existingHL then
		local hl = Instance.new("Highlight")
		hl.Name = "RagePhaseHighlight"
		hl.FillColor = auraColor
		hl.FillTransparency = 0.78
		hl.OutlineColor = auraColor
		hl.OutlineTransparency = 0.12
		hl.Parent = bossModel
	end

	local hrp = bossModel:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") and not hrp:FindFirstChild("RageAuraLight") then
		local pl = Instance.new("PointLight")
		pl.Name = "RageAuraLight"
		pl.Color = auraColor
		pl.Brightness = 3.2
		pl.Range = 22
		pl.Parent = hrp
	end
end

return BossAdaptiveAI
