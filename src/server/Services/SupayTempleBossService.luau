--!strict
-- SupayTempleBossService.luau — Supay Chamán (Nivel 45) en la Sala Interior del Templo Dorado (Ciudad Oculta)
--   - Estado inicial "Chained": inmovilizado en el centro del círculo ritual con 4 cadenas 3D reales + grilletes + cadena pectoral.
--   - Cinemática sincronizada (~5.8s) vía SupayCutsceneEvent al cruzar BossArenaZone: ruptura explosiva de las 4 cadenas con chispas.
--   - Combate Nvl 45 de 2 Fases Reales con animación Motor6D estilo Odolwa (Majora's Mask) / Chamán Inca:
--       * FASE I (Barra 1): Danza chamánica lateral, combos de espada colonial parryables/bloqueables, Salto Ritual, Giro del Sol,
--         Sello del Abismo e INVOCACIÓN DE 2 ACÓLITOS ESQUELETO al 50% HP.
--       * TRANSICIÓN FASE II ("DESPERTAR DEL UKU PACHA"): Al vaciar la Barra 1, Supay recarga una SEGUNDA BARRA COMPLETA de vida,
--         desata onda expansiva, enciende sus ojos y tatuajes incas en rojo carmesí e invoca refuerzos rituales.
--       * FASE II (Barra 2 — IMBLOQUEABLE / SIN PARRY): Velocidad aumentada, -28% cooldowns y TODOS sus ataques evolucionan
--         (Tajo Cruzado con onda de fuego, Doble Salto Meteórico, Giro con 6 llamas en espiral y Sello Doble) rompiendo guardia/parry.
--   - Botín garantizado: 2–3 Constelaciones del Abismo + Plata + Monedas + XP + Desbloqueo de Armor_04_ChamanYachak.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local CombatBalanceConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("CombatBalanceConfig"))
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local CombatService = require(script.Parent.Parent:WaitForChild("CombatService"))
local BossAdaptiveAI = require(script.Parent:WaitForChild("BossAdaptiveAI"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local ArmorService = require(script.Parent:WaitForChild("ArmorService"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))

local SupayTempleBossService = {}

local BOSS_LEVEL = 45
local TARGET_HEIGHT = 11.5
local RESPAWN_COOLDOWN = 105
local EMPTY_RESET_GRACE_SEC = 6.0
local MAX_MINIONS = 2

type BossState = "Chained" | "Cutscene" | "Combat" | "Dead"
type ShamanPose = "Chained" | "CutsceneThrash" | "Dance" | "Thrust" | "Sweep" | "CrossSlash" | "LeapCharge" | "LeapAir" | "Chant" | "Stomp" | "Spin" | "PhaseTransition" | "FlutePlay"
type MelodyName = "None" | "Serenata" | "Soneto" | "Requiem"

type JointRef = {
	Motor: Motor6D,
	BaseC0: CFrame,
}

local currentState: BossState = "Dead"
local currentPose: ShamanPose = "Chained"
local poseStart = os.clock()
local spinYaw = 0

local activeBoss: Model? = nil
local activeRoot: BasePart? = nil
local activeHum: Humanoid? = nil
local activeSwordPart: BasePart? = nil
local activeEyesPart: BasePart? = nil
local activeTattoosPart: BasePart? = nil
local activeMusicParts: { BasePart } = {}
local activePanFluteRunes: BasePart? = nil
local activeJoints: { [string]: JointRef } = {}
local activeMinions: { Model } = {}
local activeChainsFolder: Folder? = nil
local animConn: RBXScriptConnection? = nil

local currentPhase = 1
local phase1Summoned = false
local isTransitioning = false
local isAshInterlude = false
local activeMelody: MelodyName = "None"
local requiemTriggered = false
local isEnhancedDuel = false
local sonetoSwordBuffUntil = 0.0
local nextMelodyAt = 0.0
local nextSerenataPulseAt = 0.0

local phase1MaxHP = 1000
local phase2MaxHP = 1150
local totalPoolHP = 2150
local baseWalkSpeed = 17.5
local phase2WalkSpeed = 21.5
local bossDamage = 120
local bossXP = 900
local bossCoins = 600
local floorY = 200.0
local homeCF = CFrame.new(8000, 205.75, 0)
local emptySince: number? = nil
local combatParticipants: { [Player]: boolean } = {}
local supayAdaptive = BossAdaptiveAI.NewTracker()
local isAttacking = false
local attackStartedAt = 0.0
local recentDamageByPlayer: { [Player]: { Amount: number, LastTime: number } } = {}

function SupayTempleBossService.RegisterDamage(player: Player, enemyModel: Model, damage: number)
	if not activeBoss or enemyModel ~= activeBoss or damage <= 0 then
		return
	end
	local now = os.clock()
	local entry = recentDamageByPlayer[player]
	if not entry or (now - entry.LastTime) > 8.0 then
		recentDamageByPlayer[player] = { Amount = damage, LastTime = now }
	else
		entry.Amount += damage
		entry.LastTime = now
	end
end

local function countPlayersNear(playersList: { Player }, origin: Vector3, radius: number): number
	local count = 0
	for _, plr in ipairs(playersList) do
		local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if r and (r.Position - origin).Magnitude <= radius then
			count += 1
		end
	end
	return count
end

local function clampPosToArena(pos: Vector3, zone: BasePart): Vector3
	local rel = zone.CFrame:PointToObjectSpace(pos)
	local half = zone.Size * 0.5
	local margin = 5.0
	local cx = math.clamp(rel.X, -half.X + margin, half.X - margin)
	local cz = math.clamp(rel.Z, -half.Z + margin, half.Z - margin)
	return zone.CFrame:PointToWorldSpace(Vector3.new(cx, rel.Y, cz))
end

local function getMainTemple(): Model?
	local dedicated = Workspace:FindFirstChild("SupayTempleChamber")
	if dedicated and dedicated:IsA("Model") then
		return dedicated
	end
	local hidden = Workspace:FindFirstChild("CiudadOcultaChimborazo")
	local temples = hidden and hidden:FindFirstChild("AndeanTemplesAndRuins")
	local mt = temples and temples:FindFirstChild("MainSunTemple")
	return if mt and mt:IsA("Model") then mt else nil
end

local function isPointInPart(pos: Vector3, zone: BasePart): boolean
	local rel = zone.CFrame:PointToObjectSpace(pos)
	local half = zone.Size * 0.5
	return math.abs(rel.X) <= half.X and math.abs(rel.Y) <= (half.Y + 14) and math.abs(rel.Z) <= half.Z
end

local function isIgnoredByDevNoAggro(plr: Player, char: Model?): boolean
	if plr:GetAttribute("DevForceBossAggro") == true then
		return false
	end
	if plr:GetAttribute("DevNoAggro") == true then
		return true
	end
	if char and char:GetAttribute("DevNoAggro") == true then
		return true
	end
	return false
end

local function getPlayersInArena(zone: BasePart): { Player }
	local seen: { [Player]: boolean } = {}
	local list: { Player } = {}

	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Include
	local chars: { Instance } = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character and not isIgnoredByDevNoAggro(plr, plr.Character) then
			table.insert(chars, plr.Character)
		end
	end
	if #chars > 0 then
		op.FilterDescendantsInstances = chars
		for _, part in ipairs(Workspace:GetPartsInPart(zone, op)) do
			local model = part:FindFirstAncestorOfClass("Model")
			local plr = if model then Players:GetPlayerFromCharacter(model) else nil
			if plr and not seen[plr] and not isIgnoredByDevNoAggro(plr, model) then
				local hum = model and model:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 then
					seen[plr] = true
					table.insert(list, plr)
				end
			end
		end
	end

	-- Respaldo por volumen exacto de la zona (por si el personaje está pegado al techo/esquina)
	for _, plr in ipairs(Players:GetPlayers()) do
		if not seen[plr] and not isIgnoredByDevNoAggro(plr, plr.Character) then
			local ch = plr.Character
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hum and r and hum.Health > 0 and isPointInPart(r.Position, zone) then
				seen[plr] = true
				table.insert(list, plr)
			end
		end
	end
	return list
end

local function setDoorBarrier(mt: Model, active: boolean)
	local b = mt:FindFirstChild("ArenaDoorBarrier")
	if b and b:IsA("BasePart") then
		b.CanCollide = active
		TweenService:Create(b, TweenInfo.new(0.45), { Transparency = if active then 0.48 else 1 }):Play()
	end
end

local function setPose(pose: ShamanPose)
	currentPose = pose
	poseStart = os.clock()
end

local function playShamanChantSound(parent: BasePart, pitch: number, vol: number)
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://9114221580"
	s.PlaybackSpeed = pitch
	s.Volume = vol
	s.RollOffMaxDistance = 95
	s.Parent = parent
	s:Play()
	Debris:AddItem(s, 3.0)
end

local function spawnGroundRing(pos: Vector3, startRadius: number, endRadius: number, col: Color3, dur: number, parentInst: Instance?)
	local ring = Instance.new("Part")
	ring.Name = "SupayRitualRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.28, startRadius * 2, startRadius * 2)
	ring.CFrame = CFrame.new(pos.X, floorY + 0.18, pos.Z) * CFrame.Angles(0, 0, math.rad(90))
	ring.Anchored = true
	ring.CanCollide = false
	ring.Material = Enum.Material.Neon
	ring.Color = col
	ring.Transparency = 0.22
	ring.Parent = parentInst or Workspace
	TweenService:Create(ring, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.18, endRadius * 2, endRadius * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, dur + 0.1)
end

local function telegraphFlash(root: BasePart, isRed: boolean)
	local orb = Instance.new("Part")
	orb.Shape = Enum.PartType.Ball
	orb.Size = Vector3.new(1.8, 1.8, 1.8)
	orb.CFrame = root.CFrame * CFrame.new(0, 5.2, -1.2)
	orb.Anchored = true
	orb.CanCollide = false
	orb.Material = Enum.Material.Neon
	orb.Color = if isRed then Color3.fromRGB(255, 38, 38) else Color3.fromRGB(255, 224, 62)
	orb.Parent = Workspace
	TweenService:Create(orb, TweenInfo.new(0.42), { Size = Vector3.new(3.4, 3.4, 3.4), Transparency = 1 }):Play()
	Debris:AddItem(orb, 0.48)
end

local function fireRitualFlame(origin: Vector3, dir: Vector3, bossModel: Model, dmg: number, unblockable: boolean, zone: BasePart)
	local wave = Instance.new("Part")
	wave.Name = "SupayFlameWave"
	wave.Size = Vector3.new(6.2, 2.2, 1.6)
	wave.CFrame = CFrame.lookAt(origin, origin + dir)
	wave.Anchored = true
	wave.CanCollide = false
	wave.Material = Enum.Material.Neon
	wave.Color = Color3.fromRGB(255, 58, 22)
	wave.Transparency = 0.15
	wave.Parent = Workspace

	local hitPlayers: { [Player]: boolean } = {}
	local speed = 46
	local life = 1.25
	local t0 = os.clock()
	task.spawn(function()
		while wave.Parent and (os.clock() - t0) < life and currentState == "Combat" do
			local dt = task.wait(0.04)
			wave.CFrame = wave.CFrame + (dir * (speed * dt))
			for _, plr in ipairs(getPlayersInArena(zone)) do
				if not hitPlayers[plr] then
					local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if pr and (pr.Position - wave.Position).Magnitude <= 5.4 then
						hitPlayers[plr] = true
						CombatService.ResolveIncomingEnemyHit(plr, bossModel, dmg, unblockable)
					end
				end
			end
		end
		if wave.Parent then
			TweenService:Create(wave, TweenInfo.new(0.2), { Transparency = 1 }):Play()
			Debris:AddItem(wave, 0.25)
		end
	end)
end

local function broadcastBossHUD(zone: BasePart, visible: boolean)
	local ev = Remotes.Get("BossHUDUpdate")
	local rawHP = if activeHum then math.max(0, activeHum.Health) else 0
	local dispHP: number
	local dispMax: number
	local nameStr: string
	local phaseTitle: string
	if currentPhase == 1 then
		dispHP = math.max(0, math.floor(rawHP - phase2MaxHP))
		dispMax = phase1MaxHP
		nameStr = "SUPAY CHAMÁN — SEÑOR ENCADENADO"
		phaseTitle = "FASE I · NIVEL 45"
	else
		dispHP = math.max(0, math.min(phase2MaxHP, math.floor(rawHP)))
		dispMax = phase2MaxHP
		nameStr = "SUPAY CHAMÁN — DESPERTAR DEL UKU PACHA"
		phaseTitle = "FASE II · IMBLOQUEABLE"
	end

	local payload = {
		Visible = visible,
		Name = nameStr,
		BossName = nameStr,
		Health = dispHP,
		HP = dispHP,
		MaxHealth = dispMax,
		MaxHP = dispMax,
		Phase = currentPhase,
		PhaseTitle = phaseTitle,
		Level = BOSS_LEVEL,
	}
	for _, plr in ipairs(Players:GetPlayers()) do
		local ch = plr.Character
		local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if r and (isPointInPart(r.Position, zone) or (not visible and (r.Position - zone.Position).Magnitude < 125)) then
			ev:FireClient(plr, payload)
		end
	end
end

-- ============================================================================
-- GESTIÓN DE ACÓLITOS ESQUELETO RITUALES (INVOCADOS AL 50% FASE I Y EN FASE II)
-- ============================================================================
local function cleanupMinions()
	for _, m in ipairs(activeMinions) do
		if m and m.Parent then
			m:Destroy()
		end
	end
	table.clear(activeMinions)
end

local function countAliveMinions(): number
	local alive = 0
	for i = #activeMinions, 1, -1 do
		local m = activeMinions[i]
		local h = m and m:FindFirstChildOfClass("Humanoid")
		if m and m.Parent and h and h.Health > 0 then
			alive += 1
		else
			table.remove(activeMinions, i)
		end
	end
	return alive
end

local function findSkeletonTemplate(): Model?
	local ssEnemies = ServerStorage:FindFirstChild("Enemies")
	local sk1 = ssEnemies and ssEnemies:FindFirstChild("EsqueletoInvocado")
	if sk1 and sk1:IsA("Model") then
		return sk1
	end
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local rsEnemies = assets and assets:FindFirstChild("Enemies")
	local sk2 = rsEnemies and rsEnemies:FindFirstChild("SummonedSkeleton")
	if sk2 and sk2:IsA("Model") then
		return sk2
	end
	return nil
end

local function summonRitualSkeletons(mt: Model, zone: BasePart)
	local root = activeRoot
	if not root or currentState ~= "Combat" then
		return
	end
	local needed = MAX_MINIONS - countAliveMinions()
	if needed <= 0 then
		return
	end

	local skelTpl = findSkeletonTemplate()
	if not skelTpl then
		return
	end

	playShamanChantSound(root, 0.88, 0.95)
	spawnGroundRing(root.Position, 2, 16, Color3.fromRGB(255, 65, 25), 0.7, mt)

	local minionHP = math.max(180, math.floor(phase1MaxHP * 0.16))
	local minionDmg = math.max(28, math.floor(bossDamage * 0.42))

	for i = 1, needed do
		local sideOff = Vector3.new(if i == 1 then -8.5 else 8.5, 0, -4.5)
		local sPos = Vector3.new(root.Position.X + sideOff.X, floorY + 2.8, root.Position.Z + sideOff.Z)
		spawnGroundRing(sPos, 1, 6, Color3.fromRGB(255, 110, 35), 0.6, mt)

		local skel = Instance.new("Model")
		skel.Name = "AcolitoDeSupay"
		skel:SetAttribute("IsEnemy", true)
		skel:SetAttribute("EnemyLevel", 38)
		skel:SetAttribute("CoinReward", 35)

		local sRoot = Instance.new("Part")
		sRoot.Name = "HumanoidRootPart"
		sRoot.Size = Vector3.new(2, 4.8, 2)
		sRoot.Transparency = 1
		sRoot.CanCollide = true
		sRoot.Anchored = false
		sRoot.CFrame = CFrame.new(sPos)
		sRoot.Parent = skel
		skel.PrimaryPart = sRoot

		local sHum = Instance.new("Humanoid")
		sHum.MaxHealth = minionHP
		sHum.Health = minionHP
		sHum.WalkSpeed = 17.5
		sHum.Parent = skel

		local vis = skelTpl:Clone()
		vis.Name = "Visual"
		vis.Parent = skel
		local _, sz = vis:GetBoundingBox()
		if sz.Y > 0.2 then
			vis:ScaleTo(5.8 / sz.Y)
		end
		vis:PivotTo(sRoot.CFrame)
		for _, d in ipairs(vis:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = false
				d.CanCollide = false
				d.Massless = true
				local w = Instance.new("WeldConstraint")
				w.Part0 = sRoot
				w.Part1 = d
				w.Parent = sRoot
			end
		end

		skel.Parent = mt
		table.insert(activeMinions, skel)

		sHum.Died:Connect(function()
			Debris:AddItem(skel, 1.0)
		end)

		task.spawn(function()
			local nextHit = os.clock() + 0.9
			while skel.Parent and sHum.Health > 0 and currentState == "Combat" do
				local inside = getPlayersInArena(zone)
				local bestP: Player? = nil
				local bestR: BasePart? = nil
				local bestD = 80
				for _, plr in ipairs(inside) do
					local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if pr then
						local d = (pr.Position - sRoot.Position).Magnitude
						if d < bestD then
							bestD = d
							bestP = plr
							bestR = pr
						end
					end
				end
				if bestP and bestR then
					sHum:MoveTo(bestR.Position)
					if bestD <= 6.2 and os.clock() >= nextHit then
						nextHit = os.clock() + 1.35
						CombatService.ResolveIncomingEnemyHit(bestP, skel, minionDmg, false)
					end
				end
				task.wait(0.25)
			end
		end)
	end
end

local function findGolemPachaTemplate(): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local rsEnemies = assets and assets:FindFirstChild("Enemies")
	local g1 = rsEnemies and rsEnemies:FindFirstChild("GolemPacha")
	if g1 and g1:IsA("Model") then
		return g1
	end
	local ssEnemies = ServerStorage:FindFirstChild("Enemies")
	local g2 = ssEnemies and ssEnemies:FindFirstChild("GolemPacha")
	if g2 and g2:IsA("Model") then
		return g2
	end
	-- Fallback si aún no se importó GolemPacha.fbx en Studio
	local fb1 = rsEnemies and rsEnemies:FindFirstChild("ElChuzalongo")
	if fb1 and fb1:IsA("Model") then
		return fb1
	end
	local fb2 = ssEnemies and ssEnemies:FindFirstChild("ElChuzalongo")
	if fb2 and fb2:IsA("Model") then
		return fb2
	end
	return findSkeletonTemplate()
end

local function summonGolemsPacha(mt: Model, zone: BasePart)
	local root = activeRoot
	if not root or currentState ~= "Combat" then
		return
	end
	local insidePlayers = getPlayersInArena(zone)
	local targetCount = math.min(4, 1 + math.floor(#insidePlayers / 2))
	local golemTpl = findGolemPachaTemplate()
	if not golemTpl then
		return
	end

	playShamanChantSound(root, 0.72, 1.05)
	spawnGroundRing(root.Position, 2, 20, Color3.fromRGB(255, 165, 35), 0.85, mt)

	local baseHP = math.max(360, math.floor(phase2MaxHP * 0.22))
	local baseDmg = math.max(40, math.floor(bossDamage * 0.60))

	for i = 1, targetCount do
		local ang = ((i - 1) / math.max(1, targetCount)) * math.pi * 2 + 0.6
		local gPos = Vector3.new(
			root.Position.X + math.cos(ang) * 12.0,
			floorY + 3.2,
			root.Position.Z + math.sin(ang) * 12.0
		)
		spawnGroundRing(gPos, 1.5, 8.5, Color3.fromRGB(220, 120, 35), 0.75, mt)

		local golem = Instance.new("Model")
		golem.Name = "GolemPacha_Supay"
		golem:SetAttribute("IsEnemy", true)
		golem:SetAttribute("EnemyType", "GolemPacha")
		golem:SetAttribute("EnemyLevel", 42)
		golem:SetAttribute("EnemyRank", "Elite")
		golem:SetAttribute("CoinReward", 60)

		local gRoot = Instance.new("Part")
		gRoot.Name = "HumanoidRootPart"
		gRoot.Size = Vector3.new(3.2, 6.2, 2.8)
		gRoot.Transparency = 1
		gRoot.CanCollide = true
		gRoot.Anchored = false
		gRoot.CFrame = CFrame.new(gPos)
		gRoot.Parent = golem
		golem.PrimaryPart = gRoot

		local gHum = Instance.new("Humanoid")
		gHum.MaxHealth = baseHP
		gHum.Health = baseHP
		gHum.WalkSpeed = 13.5
		gHum.Parent = golem

		local furyLight = Instance.new("PointLight")
		furyLight.Name = "FuryLight"
		furyLight.Color = Color3.fromRGB(255, 165, 35)
		furyLight.Brightness = 0
		furyLight.Range = 14
		furyLight.Parent = gRoot

		local vis = golemTpl:Clone()
		vis.Name = "Visual"
		vis.Parent = golem
		local _, sz = vis:GetBoundingBox()
		if sz.Y > 0.2 then
			vis:ScaleTo(7.2 / sz.Y)
		end
		vis:PivotTo(gRoot.CFrame)
		local runeParts: { BasePart } = {}
		for _, d in ipairs(vis:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = false
				d.CanCollide = false
				d.Massless = true
				if d.Name == "Runes_Emissive" or d.Name == "Eyes_Emissive" then
					table.insert(runeParts, d)
				end
				local w = Instance.new("WeldConstraint")
				w.Part0 = gRoot
				w.Part1 = d
				w.Parent = gRoot
			end
		end

		golem.Parent = mt
		table.insert(activeMinions, golem)

		gHum.Died:Connect(function()
			Debris:AddItem(golem, 1.2)
		end)

		task.spawn(function()
			local nextSlam = os.clock() + 1.4
			local lastBuffed = false
			while golem.Parent and gHum.Health > 0 and currentState == "Combat" do
				local isBuffed = activeBoss ~= nil and activeBoss.Parent ~= nil and (currentPose == "Dance" or currentPose == "Chant")
				if isBuffed ~= lastBuffed then
					lastBuffed = isBuffed
					golem:SetAttribute("TeluricFury", isBuffed)
					gHum.WalkSpeed = if isBuffed then 17.5 else 13.5
					furyLight.Brightness = if isBuffed then 2.8 else 0
					for _, rp in ipairs(runeParts) do
						if rp.Parent then
							rp.Color = if isBuffed then Color3.fromRGB(255, 200, 45) else Color3.fromRGB(215, 110, 35)
						end
					end
				end

				local inside = getPlayersInArena(zone)
				local bestP: Player? = nil
				local bestR: BasePart? = nil
				local bestD = 90
				for _, plr in ipairs(inside) do
					local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if pr then
						local d = (pr.Position - gRoot.Position).Magnitude
						if d < bestD then
							bestD = d
							bestP = plr
							bestR = pr
						end
					end
				end

				if bestP and bestR then
					if bestD <= 9.0 and os.clock() >= nextSlam then
						nextSlam = os.clock() + 2.8
						gHum:MoveTo(gRoot.Position)
						local hasSoneto = golem:GetAttribute("SonetoBuff") == true
						local slamRadius = if (isBuffed or hasSoneto) then 12.8 else 10.0
						local dmgMult = (if isBuffed then 1.25 else 1.0) * (if hasSoneto then 1.30 else 1.0)
						local slamDmg = math.floor(baseDmg * dmgMult)
						local ringCol = if hasSoneto then Color3.fromRGB(255, 195, 35) elseif isBuffed then Color3.fromRGB(255, 145, 30) else Color3.fromRGB(235, 55, 35)
						spawnGroundRing(gRoot.Position, 2.0, slamRadius, ringCol, 0.65, mt)
						task.wait(0.65)
						if not golem.Parent or gHum.Health <= 0 or currentState ~= "Combat" then
							break
						end
						local slamOrigin = gRoot.Position
						local function doWave(r: number, d: number)
							Remotes.Get("EnemyVFX"):FireAllClients({
								Kind = "GroundWave",
								Position = Vector3.new(slamOrigin.X, floorY + 0.2, slamOrigin.Z),
								Radius = r,
								Theme = "MiniBoss",
							})
							for _, plr in ipairs(getPlayersInArena(zone)) do
								local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
								if pr and (pr.Position - slamOrigin).Magnitude <= r + 0.5 then
									CombatService.ResolveIncomingEnemyHit(plr, golem, d, false)
								end
							end
						end
						doWave(slamRadius, slamDmg)
						-- Soneto Demoníaco: doble onda sísmica con retraso de 0.45s
						if hasSoneto then
							task.delay(0.45, function()
								if currentState == "Combat" and golem.Parent and gHum.Health > 0 then
									spawnGroundRing(slamOrigin, 3.0, slamRadius + 2.5, Color3.fromRGB(255, 110, 20), 0.35, mt)
									doWave(slamRadius + 2.5, math.floor(slamDmg * 0.72))
								end
							end)
						end
					else
						gHum:MoveTo(bestR.Position)
					end
				end
				task.wait(0.22)
			end
		end)
	end
end

-- ============================================================================
-- FASE II: BRAZOS MUSICALES, CENIZAS, 3 MELODÍAS Y MÍMICOS OSCUROS (RÉQUIEM)
-- ============================================================================
local function setMusicPartsVisible(visible: boolean)
	for _, p in ipairs(activeMusicParts) do
		if p and p.Parent then
			p.Transparency = if visible then 0 else 1
		end
	end
end

local function spawnAshBurst(pos: Vector3, color: Color3, mt: Model)
	local holder = Instance.new("Part")
	holder.Name = "SupayAshBurst"
	holder.Size = Vector3.new(1, 1, 1)
	holder.Transparency = 1
	holder.Anchored = true
	holder.CanCollide = false
	holder.CFrame = CFrame.new(pos)
	holder.Parent = mt

	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, color),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(52, 42, 46)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(20, 16, 18)),
	})
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.4),
		NumberSequenceKeypoint.new(0.6, 2.2),
		NumberSequenceKeypoint.new(1, 0.2),
	})
	pe.Lifetime = NumberRange.new(0.7, 1.4)
	pe.Speed = NumberRange.new(8, 22)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Drag = 3
	pe.Parent = holder
	pe:Emit(48)
	Debris:AddItem(holder, 1.8)
end

local function playFluteMelodySound(root: BasePart, melody: MelodyName)
	local pitch = if melody == "Serenata" then 1.28 elseif melody == "Soneto" then 0.86 else 0.62
	playShamanChantSound(root, pitch, 1.1)
end

local function setBossAshGhostState(boss: Model, root: BasePart, isGhost: boolean, melodyColor: Color3?, mt: Model)
	spawnAshBurst(root.Position, melodyColor or Color3.fromRGB(255, 85, 30), mt)
	local visual = boss:FindFirstChild("VisualBody")
	local existingLight = root:FindFirstChild("MelodyAuraLight") :: PointLight?
	if isGhost then
		boss:SetAttribute("Invulnerable", true)
		root.Anchored = true
		root.AssemblyLinearVelocity = Vector3.zero
		root.CFrame = homeCF + Vector3.new(0, 11.5, 0)
		if visual then
			for _, d in ipairs(visual:GetDescendants()) do
				if d:IsA("BasePart") then
					if d.Name == "PanFlute" or d.Name == "PanFluteRunes_Emissive" or d.Name == "Eyes_Emissive" then
						d.Transparency = 0.15
					else
						d.Transparency = 0.70
					end
				end
			end
		end
		if activePanFluteRunes and activePanFluteRunes.Parent and melodyColor then
			activePanFluteRunes.Color = melodyColor
		end
		if not existingLight then
			local ml = Instance.new("PointLight")
			ml.Name = "MelodyAuraLight"
			ml.Range = 36
			ml.Brightness = 5.0
			ml.Parent = root
			existingLight = ml
		end
		if existingLight then
			existingLight.Color = melodyColor or Color3.fromRGB(185, 70, 255)
		end
	else
		if existingLight then
			existingLight:Destroy()
		end
		root.CFrame = homeCF
		root.Anchored = false
		root.AssemblyLinearVelocity = Vector3.zero
		if visual then
			for _, d in ipairs(visual:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Transparency = 0
				end
			end
		end
		setMusicPartsVisible(currentPhase == 2)
		if activePanFluteRunes and activePanFluteRunes.Parent then
			activePanFluteRunes.Color = Color3.fromRGB(255, 65, 25)
		end
		spawnAshBurst(root.Position, Color3.fromRGB(255, 110, 35), mt)
	end
end

local function applySerenataPulse(mt: Model, zone: BasePart, boss: Model, root: BasePart)
	playFluteMelodySound(root, "Serenata")
	spawnGroundRing(Vector3.new(root.Position.X, floorY + 0.15, root.Position.Z), 3.0, 34.0, Color3.fromRGB(165, 60, 245), 0.75, mt)
	local burstDmg = math.floor(bossDamage * 0.55)
	for _, plr in ipairs(getPlayersInArena(zone)) do
		CombatService.ApplyAbyssCurse(plr, 1, burstDmg)
		Remotes.Get("VendorNotify"):FireClient(plr, {
			Text = "♪ Serenata de Supay — La melodía del rondador debilita tu cuerpo.",
			Success = false,
		})
	end
end

local function applySonetoToGolems(mt: Model, zone: BasePart, root: BasePart): number
	playFluteMelodySound(root, "Soneto")
	spawnGroundRing(Vector3.new(root.Position.X, floorY + 0.15, root.Position.Z), 3.0, 32.0, Color3.fromRGB(255, 185, 35), 0.75, mt)
	local buffed = 0
	for _, m in ipairs(activeMinions) do
		local h = m and m:FindFirstChildOfClass("Humanoid")
		if m and m.Parent and h and h.Health > 0 and m:GetAttribute("EnemyType") == "GolemPacha" then
			buffed += 1
			if m:GetAttribute("SonetoBuff") ~= true then
				m:SetAttribute("SonetoBuff", true)
				local bonusHP = math.floor(h.MaxHealth * 0.25)
				h.MaxHealth += bonusHP
				h.Health = math.min(h.MaxHealth, h.Health + bonusHP)
				local vis = m:FindFirstChild("Visual")
				if vis and vis:IsA("Model") then
					local curScale = vis:GetScale()
					vis:ScaleTo(curScale * 1.12)
				end
			else
				h.Health = math.min(h.MaxHealth, h.Health + math.floor(h.MaxHealth * 0.15))
			end
			local gRoot = m:FindFirstChild("HumanoidRootPart") :: BasePart?
			if gRoot then
				spawnGroundRing(gRoot.Position, 1.5, 9.5, Color3.fromRGB(255, 195, 45), 0.55, mt)
			end
		end
	end
	for _, plr in ipairs(getPlayersInArena(zone)) do
		Remotes.Get("VendorNotify"):FireClient(plr, {
			Text = if buffed > 0
				then "♪ Soneto Demoníaco — ¡Los Golems Pacha arden con furia y doble onda sísmica!"
				else "♪ Soneto Demoníaco — ¡La espada de Supay arde con fuego dorado!",
			Success = false,
		})
	end
	return buffed
end

local function empowerRemainingMimics(deadMimic: Model, victimName: string, zone: BasePart, mt: Model)
	local empoweredCount = 0
	for _, m in ipairs(activeMinions) do
		if m ~= deadMimic and m.Parent and m:GetAttribute("EnemyType") == "MimicoOscuro" then
			local h = m:FindFirstChildOfClass("Humanoid")
			if h and h.Health > 0 then
				empoweredCount += 1
				local stacks = (tonumber(m:GetAttribute("MimicEmpowered")) or 0) + 1
				m:SetAttribute("MimicEmpowered", stacks)
				local curDmg = tonumber(m:GetAttribute("MimicDamage")) or math.floor(bossDamage * 0.78)
				m:SetAttribute("MimicDamage", math.floor(curDmg * 1.25))
				h.WalkSpeed = math.min(28, h.WalkSpeed * 1.20)
				h.Health = math.min(h.MaxHealth, h.Health + math.floor(h.MaxHealth * 0.25))
				local hl = m:FindFirstChildOfClass("Highlight")
				if hl then
					hl.OutlineColor = Color3.fromRGB(255, 45, 45)
					hl.FillColor = Color3.fromRGB(65, 8, 18)
				end
				local mRoot = m:FindFirstChild("HumanoidRootPart") :: BasePart?
				if mRoot then
					spawnAshBurst(mRoot.Position, Color3.fromRGB(255, 35, 45), mt)
				end
			end
		end
	end
	if empoweredCount > 0 then
		for _, plr in ipairs(getPlayersInArena(zone)) do
			Remotes.Get("VendorNotify"):FireClient(plr, {
				Text = "☠ ¡El Mímico de " .. victimName .. " desapareció y potenció a las demás sombras!",
				Success = false,
			})
		end
	end
end

local function findMimicoOscuroTemplate(): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local rsEnemies = assets and assets:FindFirstChild("Enemies")
	local m1 = rsEnemies and rsEnemies:FindFirstChild("MimicoOscuro")
	if m1 and m1:IsA("Model") then
		return m1
	end
	local ssEnemies = ServerStorage:FindFirstChild("Enemies")
	local m2 = ssEnemies and ssEnemies:FindFirstChild("MimicoOscuro")
	if m2 and m2:IsA("Model") then
		return m2
	end
	return nil
end

local function summonDarkMimics(mt: Model, zone: BasePart)
	local root = activeRoot
	if not root or currentState ~= "Combat" then
		return
	end
	local insidePlayers = getPlayersInArena(zone)
	if #insidePlayers == 0 then
		return
	end
	local targetCount = math.min(4, 1 + math.floor(#insidePlayers / 2))

	playFluteMelodySound(root, "Requiem")
	spawnGroundRing(Vector3.new(root.Position.X, floorY + 0.15, root.Position.Z), 2.5, 26.0, Color3.fromRGB(190, 20, 45), 0.9, mt)

	-- Menos vida (~45% de un Golem Pacha), pero más daño (+25%)
	local mimicHP = math.max(175, math.floor(phase2MaxHP * 0.10))
	local mimicDmg = math.max(52, math.floor(bossDamage * 0.78))

	for i = 1, targetCount do
		local copiedPlr = insidePlayers[((i - 1) % #insidePlayers) + 1]
		local copiedChar = copiedPlr.Character
		local ang = ((i - 1) / math.max(1, targetCount)) * math.pi * 2 + 0.4
		local mPos = Vector3.new(
			homeCF.Position.X + math.cos(ang) * 12.5,
			floorY + 3.2,
			homeCF.Position.Z + math.sin(ang) * 12.5
		)
		spawnAshBurst(mPos, Color3.fromRGB(190, 20, 45), mt)
		spawnGroundRing(mPos, 1.5, 7.5, Color3.fromRGB(160, 20, 45), 0.75, mt)

		local mimic = Instance.new("Model")
		mimic.Name = "MimicoOscuro_" .. copiedPlr.Name
		mimic:SetAttribute("IsEnemy", true)
		mimic:SetAttribute("EnemyType", "MimicoOscuro")
		mimic:SetAttribute("EnemyLevel", 45)
		mimic:SetAttribute("EnemyRank", "Elite")
		mimic:SetAttribute("CoinReward", 75)
		mimic:SetAttribute("MimicDamage", mimicDmg)
		mimic:SetAttribute("MimicEmpowered", 0)
		mimic:SetAttribute("CopiedUserId", copiedPlr.UserId)

		local mRoot = Instance.new("Part")
		mRoot.Name = "HumanoidRootPart"
		mRoot.Size = Vector3.new(2.2, 5.2, 2.0)
		mRoot.Transparency = 1
		mRoot.CanCollide = true
		mRoot.Anchored = false
		mRoot.CFrame = CFrame.new(mPos)
		mRoot.Parent = mimic
		mimic.PrimaryPart = mRoot

		local mHum = Instance.new("Humanoid")
		mHum.MaxHealth = mimicHP
		mHum.Health = mimicHP
		mHum.WalkSpeed = 19.2
		mHum.DisplayName = "Mímico de " .. copiedPlr.DisplayName
		mHum.Parent = mimic

		-- Usar modelo MimicoOscuro.fbx si está importado en Studio; si no, clonar apariencia del jugador en sombra
		local copiedVisualOk = false
		local mimicTpl = findMimicoOscuroTemplate()
		if mimicTpl then
			local vis = mimicTpl:Clone()
			vis.Name = "ShadowBody"
			vis.Parent = mimic
			local _, sz = vis:GetBoundingBox()
			if sz.Y > 0.2 then
				vis:ScaleTo(6.0 / sz.Y)
			end
			vis:PivotTo(mRoot.CFrame)
			for _, d in ipairs(vis:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = false
					d.CanCollide = false
					d.Massless = true
					if string.find(d.Name, "Emissive", 1, true) then
						local sa = d:FindFirstChildOfClass("SurfaceAppearance")
						if sa then sa:Destroy() end
						if d:IsA("MeshPart") then d.TextureID = "" end
						d.Material = Enum.Material.Neon
						d.Color = Color3.fromRGB(135, 72, 255)
					else
						local sa = d:FindFirstChildOfClass("SurfaceAppearance")
						if sa then sa:Destroy() end
						if d:IsA("MeshPart") then d.TextureID = "" end
						d.Material = Enum.Material.SmoothPlastic
						d.Color = Color3.fromRGB(10, 8, 16)
					end
					local w = Instance.new("WeldConstraint")
					w.Part0 = mRoot
					w.Part1 = d
					w.Parent = mRoot
				end
			end
			copiedVisualOk = true
		elseif copiedChar then
			local prevArch = copiedChar.Archivable
			copiedChar.Archivable = true
			local cloneChar = copiedChar:Clone()
			copiedChar.Archivable = prevArch
			if cloneChar then
				for _, d in ipairs(cloneChar:GetDescendants()) do
					if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Humanoid") or d:IsA("ForceField") then
						d:Destroy()
					end
				end
				cloneChar.Name = "ShadowBody"
				cloneChar.Parent = mimic
				cloneChar:PivotTo(mRoot.CFrame)
				for _, d in ipairs(cloneChar:GetDescendants()) do
					if d:IsA("BasePart") then
						d.Anchored = false
						d.CanCollide = false
						d.Massless = true
						if d.Name ~= "HumanoidRootPart" then
							d.Color = Color3.fromRGB(20, 14, 24)
							d.Material = Enum.Material.SmoothPlastic
							d.Transparency = math.min(d.Transparency, 0.12)
							if d:IsA("MeshPart") then
								d.TextureID = ""
							end
						else
							d.Transparency = 1
						end
						local w = Instance.new("WeldConstraint")
						w.Part0 = mRoot
						w.Part1 = d
						w.Parent = mRoot
					elseif d:IsA("Shirt") or d:IsA("Pants") or d:IsA("SurfaceAppearance") then
						d:Destroy()
					end
				end
				copiedVisualOk = true
			end
		end

		if not copiedVisualOk then
			local fbTpl = findSkeletonTemplate()
			if fbTpl then
				local vis = fbTpl:Clone()
				vis.Name = "ShadowBody"
				vis.Parent = mimic
				vis:PivotTo(mRoot.CFrame)
				for _, d in ipairs(vis:GetDescendants()) do
					if d:IsA("BasePart") then
						d.Anchored = false
						d.CanCollide = false
						d.Massless = true
						d.Color = Color3.fromRGB(20, 14, 24)
						local w = Instance.new("WeldConstraint")
						w.Part0 = mRoot
						w.Part1 = d
						w.Parent = mRoot
					end
				end
			end
		end

		-- Aura estilo Noob Saibot: silueta negro puro + contorno espectral violeta + humo de sombra ascendente + estela
		local hl = Instance.new("Highlight")
		hl.FillColor = Color3.fromRGB(6, 4, 12)
		hl.FillTransparency = 0.15
		hl.OutlineColor = Color3.fromRGB(135, 70, 255)
		hl.OutlineTransparency = 0.05
		hl.Parent = mimic

		local shadowSmoke = Instance.new("ParticleEmitter")
		shadowSmoke.Name = "NoobSaibotAura"
		shadowSmoke.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(8, 6, 14)),
			ColorSequenceKeypoint.new(0.65, Color3.fromRGB(32, 16, 58)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(110, 55, 220)),
		})
		shadowSmoke.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.3),
			NumberSequenceKeypoint.new(0.6, 2.0),
			NumberSequenceKeypoint.new(1, 0.3),
		})
		shadowSmoke.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(0.7, 0.55),
			NumberSequenceKeypoint.new(1, 1.0),
		})
		shadowSmoke.Lifetime = NumberRange.new(0.55, 1.1)
		shadowSmoke.Rate = 28
		shadowSmoke.Speed = NumberRange.new(2.5, 5.5)
		shadowSmoke.SpreadAngle = Vector2.new(35, 35)
		shadowSmoke.Parent = mRoot

		local attTop = Instance.new("Attachment")
		attTop.Position = Vector3.new(0, 2.0, 0)
		attTop.Parent = mRoot
		local attBot = Instance.new("Attachment")
		attBot.Position = Vector3.new(0, -1.8, 0)
		attBot.Parent = mRoot
		local shadowTrail = Instance.new("Trail")
		shadowTrail.Attachment0 = attTop
		shadowTrail.Attachment1 = attBot
		shadowTrail.Lifetime = 0.42
		shadowTrail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(12, 8, 22)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(125, 60, 255)),
		})
		shadowTrail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(1, 1.0),
		})
		shadowTrail.Parent = mRoot

		local auraLight = Instance.new("PointLight")
		auraLight.Color = Color3.fromRGB(115, 55, 255)
		auraLight.Brightness = 1.8
		auraLight.Range = 11
		auraLight.Parent = mRoot

		local parryLight = Instance.new("PointLight")
		parryLight.Color = Color3.fromRGB(255, 255, 255)
		parryLight.Brightness = 0
		parryLight.Range = 12
		parryLight.Parent = mRoot

		mimic.Parent = mt
		table.insert(activeMinions, mimic)

		mHum.Died:Connect(function()
			spawnAshBurst(mRoot.Position, Color3.fromRGB(30, 18, 36), mt)
			Debris:AddItem(mimic, 0.8)
		end)

		-- Opción C mejorada: si el jugador copiado muere, este Mímico desaparece y potencia a los demás
		local copiedHum = copiedChar and copiedChar:FindFirstChildOfClass("Humanoid")
		local vanishedForKill = false
		if copiedHum then
			copiedHum.Died:Connect(function()
				if not vanishedForKill and mimic.Parent and mHum.Health > 0 and currentState == "Combat" then
					vanishedForKill = true
					spawnAshBurst(mRoot.Position, Color3.fromRGB(220, 28, 48), mt)
					empowerRemainingMimics(mimic, copiedPlr.DisplayName, zone, mt)
					mimic:Destroy()
				end
			end)
		end

		-- IA tipo jugador: combo rápido de 3 golpes, dash sombrío y postura de Parry
		task.spawn(function()
			local nextCombo = os.clock() + 1.0
			local nextDash = os.clock() + 2.2
			local nextParry = os.clock() + 3.5
			while mimic.Parent and mHum.Health > 0 and currentState == "Combat" and not vanishedForKill do
				local nowM = os.clock()
				local inside = getPlayersInArena(zone)
				if #inside == 0 then
					task.wait(0.25)
					continue
				end

				-- Prioriza al jugador que copió si está vivo en la arena
				local targetP: Player? = nil
				local targetR: BasePart? = nil
				local targetD = 999
				for _, plr in ipairs(inside) do
					local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if pr then
						local d = (pr.Position - mRoot.Position).Magnitude
						local effD = if plr == copiedPlr then d * 0.65 else d
						if effD < targetD then
							targetD = d
							targetP = plr
							targetR = pr
						end
					end
				end

				if targetP and targetR then
					local flatLook = Vector3.new(targetR.Position.X, mRoot.Position.Y, targetR.Position.Z)
					if (flatLook - mRoot.Position).Magnitude > 0.3 then
						mRoot.CFrame = CFrame.lookAt(mRoot.Position, flatLook)
					end

					-- Postura de Parry (0.85s): si le pegan, hace Parry y contraataca
					if targetD <= 10.5 and nowM >= nextParry then
						nextParry = nowM + 5.8
						mHum:MoveTo(mRoot.Position)
						mimic:SetAttribute("MimicParryUntil", nowM + 0.85)
						hl.OutlineColor = Color3.fromRGB(255, 255, 255)
						parryLight.Brightness = 4.0
						task.wait(0.85)
						if mimic.Parent then
							parryLight.Brightness = 0
							local stacks = tonumber(mimic:GetAttribute("MimicEmpowered")) or 0
							hl.OutlineColor = if stacks > 0 then Color3.fromRGB(255, 45, 95) else Color3.fromRGB(135, 70, 255)
						end
						continue
					end

					-- Dash lateral/ofensivo de sombra
					if targetD > 8.5 and targetD <= 22.0 and nowM >= nextDash then
						nextDash = nowM + 3.2
						local toT = (Vector3.new(targetR.Position.X - mRoot.Position.X, 0, targetR.Position.Z - mRoot.Position.Z))
						if toT.Magnitude > 0.2 then
							local side = Vector3.new(-toT.Unit.Z, 0, toT.Unit.X) * (if math.random() < 0.5 then 1 else -1)
							mRoot.AssemblyLinearVelocity = (toT.Unit * 0.8 + side * 0.45).Unit * 44 + Vector3.new(0, 8, 0)
						end
					end

					-- Combo rápido de 3 golpes
					if targetD <= 6.8 and nowM >= nextCombo then
						nextCombo = nowM + 1.85
						local curDmg = tonumber(mimic:GetAttribute("MimicDamage")) or mimicDmg
						local mults = { 0.75, 0.85, 1.15 }
						for _, mult in ipairs(mults) do
							if not mimic.Parent or mHum.Health <= 0 or currentState ~= "Combat" then
								break
							end
							if targetR.Parent and (targetR.Position - mRoot.Position).Magnitude <= 7.8 then
								CombatService.ResolveIncomingEnemyHit(targetP, mimic, math.floor(curDmg * mult), false)
							end
							task.wait(0.22)
						end
					else
						mHum:MoveTo(targetR.Position)
					end
				end
				task.wait(0.18)
			end
		end)
	end
end

local function startAshInterlude(mt: Model, zone: BasePart, melody: MelodyName)
	local boss = activeBoss
	local root = activeRoot
	local hum = activeHum
	if not boss or not root or not hum or currentState ~= "Combat" then
		return
	end

	isAshInterlude = true
	activeMelody = melody
	isAttacking = false
	hum.WalkSpeed = 0
	setPose("FlutePlay")

	local melodyColor = if melody == "Serenata"
		then Color3.fromRGB(165, 60, 245)
		elseif melody == "Soneto" then Color3.fromRGB(255, 185, 35)
		else Color3.fromRGB(215, 22, 48)

	local banner = if melody == "Serenata"
		then "♪ SERENATA DE SUPAY — ¡Supay se desvanece en cenizas! Derrota a los Golems Pacha para romper la melodía."
		elseif melody == "Soneto" then "♪ SONETO DEMONÍACO — ¡Supay potencia a los Golems Pacha desde las cenizas!"
		else "♪ RÉQUIEM DEL OCASO — ¡Los Golems se transforman en MÍMICOS OSCUROS! Cuidado con su Parry."

	for _, plr in ipairs(getPlayersInArena(zone)) do
		Remotes.Get("VendorNotify"):FireClient(plr, {
			Text = banner,
			Success = false,
		})
	end

	setBossAshGhostState(boss, root, true, melodyColor, mt)
	cleanupMinions()

	if melody == "Requiem" then
		summonDarkMimics(mt, zone)
	else
		summonGolemsPacha(mt, zone)
		if melody == "Soneto" then
			task.delay(0.35, function()
				if isAshInterlude and activeRoot then
					applySonetoToGolems(mt, zone, activeRoot)
				end
			end)
		elseif melody == "Serenata" then
			nextSerenataPulseAt = os.clock() + 3.2
		end
	end
end

local function endAshInterlude(mt: Model, zone: BasePart)
	local boss = activeBoss
	local root = activeRoot
	local hum = activeHum
	if not boss or not root or not hum then
		isAshInterlude = false
		activeMelody = "None"
		return
	end

	local wasRequiem = (activeMelody == "Requiem")
	isAshInterlude = false
	activeMelody = "None"

	setBossAshGhostState(boss, root, false, nil, mt)
	spawnGroundRing(root.Position, 3.0, 22.0, Color3.fromRGB(255, 110, 35), 0.7, mt)
	boss:SetAttribute("Invulnerable", false)
	boss:SetAttribute("StunUntil", os.clock() + 1.8)
	hum.WalkSpeed = phase2WalkSpeed
	setPose("Dance")

	if wasRequiem then
		isEnhancedDuel = true
		nextMelodyAt = os.clock() + 15.0
		for _, plr in ipairs(getPlayersInArena(zone)) do
			Remotes.Get("VendorNotify"):FireClient(plr, {
				Text = "¡Las sombras cayeron! Supay desata todo su poder — ¡DUELO FINAL MEJORADO!",
				Success = true,
			})
		end
	else
		nextMelodyAt = os.clock() + 22.0
		for _, plr in ipairs(getPlayersInArena(zone)) do
			Remotes.Get("VendorNotify"):FireClient(plr, {
				Text = "¡Los Golems cayeron! Supay reaparece aturdido — ¡ATACA AHORA!",
				Success = true,
			})
		end
	end
end

-- ============================================================================
-- CONSTRUCCIÓN DE SUPAY CHAMÁN (NVL 45), RIG MOTOR6D ODOLWA Y 4 CADENAS 3D
-- ============================================================================
local function clearChains()
	if activeChainsFolder and activeChainsFolder.Parent then
		activeChainsFolder:Destroy()
	end
	activeChainsFolder = nil
end

local function build4Chains(mt: Model, boss: Model)
	clearChains()
	local anchors = mt:FindFirstChild("SupayChainAnchors")
	if not anchors then
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = "SupayChainsFolder"
	folder.Parent = mt
	activeChainsFolder = folder

	local limbPairs = {
		{ LimbName = "LeftLowerArm", AnchorName = "UpperLeft" },
		{ LimbName = "RightLowerArm", AnchorName = "UpperRight" },
		{ LimbName = "LeftLowerLeg", AnchorName = "FloorLeft" },
		{ LimbName = "RightLowerLeg", AnchorName = "FloorRight" },
	}

	for _, pair in ipairs(limbPairs) do
		local limb = boss:FindFirstChild(pair.LimbName, true) :: BasePart?
		local anc = anchors:FindFirstChild(pair.AnchorName) :: BasePart?
		if limb and anc then
			local cuff = Instance.new("Part")
			cuff.Name = "Shackle_" .. pair.LimbName
			cuff.Size = Vector3.new(1.15, 0.55, 1.15)
			cuff.CFrame = limb.CFrame
			cuff.Color = Color3.fromRGB(42, 40, 48)
			cuff.Material = Enum.Material.Metal
			cuff.Anchored = false
			cuff.CanCollide = false
			cuff.Massless = true
			cuff.Parent = folder
			local wc = Instance.new("WeldConstraint")
			wc.Part0 = limb
			wc.Part1 = cuff
			wc.Parent = cuff

			local p0 = limb.Position
			local p1 = anc.Position
			local segs = 10
			for i = 1, segs do
				local u = (i - 0.5) / segs
				local pos = p0:Lerp(p1, u)
				local link = Instance.new("Part")
				link.Name = string.format("ChainLink_%s_%d", pair.AnchorName, i)
				link.Size = Vector3.new(0.42, 0.42, (p1 - p0).Magnitude / segs + 0.35)
				link.CFrame = CFrame.lookAt(pos, p1) * CFrame.Angles(0, 0, if i % 2 == 0 then math.rad(45) else 0)
				link.Color = Color3.fromRGB(48, 46, 54)
				link.Material = Enum.Material.Metal
				link.Anchored = true
				link.CanCollide = false
				link:SetAttribute("IsChainLink", true)
				link:SetAttribute("IsCenterLink", i >= 3 and i <= 8)
				link.Parent = folder
			end

			local a0 = Instance.new("Attachment")
			a0.Parent = cuff
			local a1 = Instance.new("Attachment")
			a1.Parent = anc
			local beam = Instance.new("Beam")
			beam.Name = "ChainBeam_" .. pair.AnchorName
			beam.Attachment0 = a0
			beam.Attachment1 = a1
			beam.Width0 = 0.28
			beam.Width1 = 0.28
			beam.Color = ColorSequence.new(Color3.fromRGB(68, 64, 74))
			beam.FaceCamera = true
			beam.Parent = folder
		end
	end

	local torso = boss:FindFirstChild("UpperTorso", true) :: BasePart?
	if torso then
		local chestChain = Instance.new("Part")
		chestChain.Name = "ChestChainBand"
		chestChain.Size = Vector3.new(3.2, 0.48, 2.2)
		chestChain.CFrame = torso.CFrame * CFrame.Angles(0, 0, math.rad(16))
		chestChain.Color = Color3.fromRGB(52, 48, 58)
		chestChain.Material = Enum.Material.Metal
		chestChain.Anchored = true
		chestChain.CanCollide = false
		chestChain:SetAttribute("IsChainLink", true)
		chestChain:SetAttribute("IsCenterLink", true)
		chestChain.Parent = folder
	end
end

local function shatterAllChains(centerPos: Vector3)
	if not activeChainsFolder then
		return
	end
	local folder = activeChainsFolder
	activeChainsFolder = nil

	for _, d in ipairs(folder:GetChildren()) do
		if d:IsA("BasePart") and d:GetAttribute("IsChainLink") then
			d.Color = Color3.fromRGB(255, 118, 32)
			d.Material = Enum.Material.Neon
		end
	end
	task.wait(0.32)

	for _, d in ipairs(folder:GetChildren()) do
		if d:IsA("Beam") then
			d:Destroy()
		elseif d:IsA("BasePart") and d:GetAttribute("IsChainLink") then
			local dir = (d.Position - centerPos)
			if dir.Magnitude < 0.1 then
				dir = Vector3.new(math.random(-10, 10), 6, math.random(-10, 10))
			end
			d.Anchored = false
			d.CanCollide = false
			d.AssemblyLinearVelocity = dir.Unit * math.random(28, 48) + Vector3.new(0, math.random(12, 24), 0)
			d.AssemblyAngularVelocity = Vector3.new(math.random(-14, 14), math.random(-14, 14), math.random(-14, 14))

			if d:GetAttribute("IsCenterLink") then
				local sparks = Instance.new("ParticleEmitter")
				sparks.Color = ColorSequence.new(Color3.fromRGB(255, 224, 98), Color3.fromRGB(255, 78, 18))
				sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
				sparks.Lifetime = NumberRange.new(0.35, 0.7)
				sparks.Speed = NumberRange.new(10, 22)
				sparks.SpreadAngle = Vector2.new(180, 180)
				sparks.LightEmission = 1
				sparks.Parent = d
				sparks:Emit(14)
			end
			TweenService:Create(d, TweenInfo.new(2.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
		end
	end
	Debris:AddItem(folder, 2.5)
end

local function attachMotor(parentPart: BasePart, childPart: BasePart, jointName: string): JointRef
	local m = Instance.new("Motor6D")
	m.Name = jointName
	m.Part0 = parentPart
	m.Part1 = childPart
	m.C0 = parentPart.CFrame:ToObjectSpace(childPart.CFrame)
	m.C1 = CFrame.identity
	m.Parent = parentPart
	return {
		Motor = m,
		BaseC0 = m.C0,
	}
end

local function weldPart(parentPart: BasePart, childPart: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = parentPart
	w.Part1 = childPart
	w.Parent = childPart
end

local function findSupayTemplate(): Model?
	local bosses = ServerStorage:FindFirstChild("Bosses")
	local s1 = bosses and bosses:FindFirstChild("SupayChaman")
	if s1 and s1:IsA("Model") then
		return s1
	end
	local inactive = ServerStorage:FindFirstChild("InactiveNPCs")
	local s2 = inactive and (inactive:FindFirstChild("SupayChaman") or inactive:FindFirstChild("SupayChaman_Guardian"))
	if s2 and s2:IsA("Model") then
		return s2
	end
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local enemies = assets and assets:FindFirstChild("Enemies")
	local s3 = enemies and (enemies:FindFirstChild("SupayChaman") or enemies:FindFirstChild("SupayChaman_Guardian"))
	if s3 and s3:IsA("Model") then
		return s3
	end
	return nil
end

local function startOdolwaAnimator(boss: Model, root: BasePart)
	if animConn then
		animConn:Disconnect()
		animConn = nil
	end
	animConn = RunService.Heartbeat:Connect(function(dt: number)
		if not boss.Parent or not root.Parent or currentState == "Dead" then
			if animConn then
				animConn:Disconnect()
				animConn = nil
			end
			return
		end

		local now = os.clock()
		local elapsed = now - poseStart
		local stunUntil = boss:GetAttribute("StunUntil")
		local isStunned = (currentPhase == 1) and (currentState == "Combat") and type(stunUntil) == "number" and now < stunUntil

		local function setJ(key: string, offset: CFrame, alpha: number)
			local j = activeJoints[key]
			if j and j.Motor.Parent then
				j.Motor.C0 = j.Motor.C0:Lerp(j.BaseC0 * offset, math.clamp(alpha, 0, 1))
			end
		end

		if isStunned then
			setJ("LowerTorso", CFrame.new(0, -0.3, 0.25) * CFrame.Angles(math.rad(-14), 0, 0), 0.22)
			setJ("UpperTorso", CFrame.Angles(math.rad(-18), 0, math.rad(math.sin(now * 24) * 6)), 0.22)
			setJ("Head", CFrame.Angles(math.rad(-22), math.rad(math.sin(now * 20) * 14), 0), 0.25)
			setJ("RightUpperArm", CFrame.Angles(math.rad(15), 0, math.rad(38)), 0.2)
			setJ("LeftUpperArm", CFrame.Angles(math.rad(15), 0, math.rad(-38)), 0.2)
			return
		end

		local speedMult = if currentPhase == 2 then 1.32 else 1.0
		local st = currentPose

		if st == "Chained" then
			-- Respiración tensa encadenado
			local b = math.sin(now * 2.1)
			setJ("LowerTorso", CFrame.new(0, -0.15 + b * 0.05, 0) * CFrame.Angles(math.rad(8), 0, 0), 0.16)
			setJ("UpperTorso", CFrame.Angles(math.rad(10 + b * 2.5), 0, 0), 0.16)
			setJ("Head", CFrame.Angles(math.rad(16 + b * 3), math.rad(math.sin(now * 0.8) * 5), 0), 0.16)
			setJ("LeftUpperArm", CFrame.Angles(math.rad(-35), 0, math.rad(-38)), 0.16)
			setJ("RightUpperArm", CFrame.Angles(math.rad(-35), 0, math.rad(38)), 0.16)
		elseif st == "CutsceneThrash" or st == "PhaseTransition" then
			local vib = math.sin(now * 34)
			setJ("LowerTorso", CFrame.new(0, -0.55, 0) * CFrame.Angles(math.rad(-14), 0, 0), 0.22)
			setJ("UpperTorso", CFrame.Angles(math.rad(-26), 0, math.rad(vib * 8)), 0.25)
			setJ("Head", CFrame.Angles(math.rad(-38), math.rad(vib * 14), 0), 0.28)
			setJ("RightUpperArm", CFrame.Angles(math.rad(-165), 0, math.rad(42 + vib * 10)), 0.25)
			setJ("LeftUpperArm", CFrame.Angles(math.rad(-165), 0, math.rad(-42 - vib * 10)), 0.25)
		elseif st == "Dance" then
			local beat = now * 7.2 * speedMult
			local stomp = math.abs(math.sin(beat))
			local sway = math.sin(beat * 0.5)
			local crouchY = -0.55 + stomp * 0.65

			setJ("LowerTorso", CFrame.new(sway * 0.35, crouchY, 0) * CFrame.Angles(math.rad(10), math.rad(sway * 18), math.rad(sway * 6)), 0.24)
			setJ("UpperTorso", CFrame.Angles(math.rad(12 + stomp * 6), math.rad(-sway * 22), math.rad(-sway * 8)), 0.24)
			setJ("Head", CFrame.Angles(math.rad(-14 + math.sin(beat) * 10), math.rad(sway * 26), math.rad(math.sin(beat * 0.5) * 12)), 0.26)
			setJ("LeftUpperArm", CFrame.Angles(math.rad(-55 - stomp * 35), math.rad(20), math.rad(-28 - sway * 16)), 0.24)
			setJ("LeftLowerArm", CFrame.Angles(math.rad(-48 - math.sin(beat) * 20), 0, 0), 0.24)
			setJ("RightUpperArm", CFrame.Angles(math.rad(-68 - stomp * 22), math.rad(-18), math.rad(32 + sway * 14)), 0.24)
			setJ("RightLowerArm", CFrame.Angles(math.rad(-32 + math.sin(beat) * 14), 0, 0), 0.24)

			local lLift = math.max(0, math.sin(beat))
			local rLift = math.max(0, -math.sin(beat))
			setJ("LeftUpperLeg", CFrame.Angles(math.rad(-22 - lLift * 36), 0, math.rad(-8)), 0.26)
			setJ("LeftLowerLeg", CFrame.Angles(math.rad(28 + lLift * 42), 0, 0), 0.26)
			setJ("RightUpperLeg", CFrame.Angles(math.rad(-22 - rLift * 36), 0, math.rad(8)), 0.26)
			setJ("RightLowerLeg", CFrame.Angles(math.rad(28 + rLift * 42), 0, 0), 0.26)
		elseif st == "Thrust" then
			local p = math.clamp(elapsed / 0.34, 0, 1)
			local thrust = if p < 0.4 then (p / 0.4) else (1 - (p - 0.4) / 0.6)
			setJ("LowerTorso", CFrame.new(0, -0.35, -thrust * 0.85) * CFrame.Angles(math.rad(18), math.rad(-28 * thrust), 0), 0.38)
			setJ("UpperTorso", CFrame.Angles(math.rad(22 * thrust), math.rad(42 * thrust), 0), 0.38)
			setJ("RightUpperArm", CFrame.Angles(math.rad(-95 * thrust - 25), math.rad(-10), math.rad(12)), 0.44)
			setJ("RightLowerArm", CFrame.Angles(math.rad(-8), 0, 0), 0.44)
		elseif st == "Sweep" or st == "CrossSlash" then
			local p = math.clamp(elapsed / 0.38, 0, 1)
			local swing = if st == "Sweep" then (-75 + p * 165) else (85 - p * 175)
			setJ("UpperTorso", CFrame.Angles(math.rad(18), math.rad(swing * 0.55), 0), 0.42)
			setJ("RightUpperArm", CFrame.Angles(math.rad(-85), math.rad(swing * 0.72), math.rad(48)), 0.45)
			setJ("RightLowerArm", CFrame.Angles(math.rad(-12), 0, 0), 0.45)
		elseif st == "LeapCharge" then
			setJ("LowerTorso", CFrame.new(0, -1.25, 0.25) * CFrame.Angles(math.rad(28), 0, 0), 0.3)
			setJ("UpperTorso", CFrame.Angles(math.rad(32), 0, 0), 0.3)
			setJ("RightUpperArm", CFrame.Angles(math.rad(-145), 0, math.rad(24)), 0.3)
			setJ("LeftUpperArm", CFrame.Angles(math.rad(-135), 0, math.rad(-24)), 0.3)
			setJ("LeftUpperLeg", CFrame.Angles(math.rad(-58), 0, 0), 0.3)
			setJ("LeftLowerLeg", CFrame.Angles(math.rad(78), 0, 0), 0.3)
			setJ("RightUpperLeg", CFrame.Angles(math.rad(-58), 0, 0), 0.3)
			setJ("RightLowerLeg", CFrame.Angles(math.rad(78), 0, 0), 0.3)
		elseif st == "LeapAir" then
			local p = math.clamp(elapsed / 0.52, 0, 1)
			setJ("LowerTorso", CFrame.new(0, 0.2, 0) * CFrame.Angles(math.rad(12 + p * 24), 0, 0), 0.32)
			setJ("UpperTorso", CFrame.Angles(math.rad(-20 + p * 70), 0, 0), 0.34)
			setJ("RightUpperArm", CFrame.Angles(math.rad(-160 + p * 140), 0, math.rad(15)), 0.38)
			setJ("LeftUpperArm", CFrame.Angles(math.rad(-120 + p * 95), 0, math.rad(-28)), 0.34)
		elseif st == "Chant" then
			local vib = math.sin(now * 28)
			setJ("LowerTorso", CFrame.new(0, -0.35, 0) * CFrame.Angles(math.rad(-8), 0, 0), 0.22)
			setJ("UpperTorso", CFrame.Angles(math.rad(-18), 0, math.rad(vib * 6)), 0.24)
			setJ("Head", CFrame.Angles(math.rad(-28), math.rad(vib * 12), 0), 0.28)
			setJ("RightUpperArm", CFrame.Angles(math.rad(-155), 0, math.rad(35 + vib * 10)), 0.25)
			setJ("LeftUpperArm", CFrame.Angles(math.rad(-155), 0, math.rad(-35 - vib * 10)), 0.25)
		elseif st == "Stomp" then
			if elapsed < 0.58 then
				setJ("LowerTorso", CFrame.new(0, 0.2, 0.15) * CFrame.Angles(math.rad(-12), 0, 0), 0.28)
				setJ("UpperTorso", CFrame.Angles(math.rad(-16), 0, 0), 0.28)
				setJ("RightUpperLeg", CFrame.Angles(math.rad(-72), 0, math.rad(12)), 0.34)
				setJ("RightLowerLeg", CFrame.Angles(math.rad(88), 0, 0), 0.34)
				setJ("RightUpperArm", CFrame.Angles(math.rad(-125), 0, math.rad(46)), 0.28)
				setJ("LeftUpperArm", CFrame.Angles(math.rad(-125), 0, math.rad(-46)), 0.28)
			else
				setJ("LowerTorso", CFrame.new(0, -0.75, -0.15) * CFrame.Angles(math.rad(18), 0, 0), 0.48)
				setJ("UpperTorso", CFrame.Angles(math.rad(24), 0, 0), 0.48)
				setJ("RightUpperLeg", CFrame.Angles(math.rad(12), 0, 0), 0.52)
				setJ("RightLowerLeg", CFrame.Angles(math.rad(10), 0, 0), 0.52)
				setJ("RightUpperArm", CFrame.Angles(math.rad(-35), 0, math.rad(38)), 0.44)
				setJ("LeftUpperArm", CFrame.Angles(math.rad(-35), 0, math.rad(-38)), 0.44)
			end
		elseif st == "FlutePlay" then
			local sway = math.sin(now * 4.5)
			local bob = math.sin(now * 9.0) * 0.08
			setJ("LowerTorso", CFrame.new(0, bob, 0) * CFrame.Angles(math.rad(-4), math.rad(sway * 10), 0), 0.22)
			setJ("UpperTorso", CFrame.Angles(math.rad(-8), math.rad(sway * 14), math.rad(sway * 5)), 0.22)
			setJ("Head", CFrame.Angles(math.rad(10 + math.sin(now * 9.0) * 5), math.rad(sway * 16), 0), 0.25)
			setJ("RightUpperArm", CFrame.Angles(math.rad(-42), 0, math.rad(55)), 0.22)
			setJ("LeftUpperArm", CFrame.Angles(math.rad(-42), 0, math.rad(-55)), 0.22)
			setJ("LeftMusicArm", CFrame.Angles(math.rad(-10 + math.sin(now * 9.0) * 6), math.rad(sway * 10), 0), 0.30)
			setJ("RightMusicArm", CFrame.Angles(math.rad(-10 + math.sin(now * 9.0) * 6), math.rad(sway * 10), 0), 0.30)
		elseif st == "Spin" then
			spinYaw += dt * math.rad(if currentPhase == 2 then 960 else 780)
			setJ("LowerTorso", CFrame.new(0, -0.25, 0) * CFrame.Angles(0, spinYaw, 0), 0.7)
			setJ("UpperTorso", CFrame.Angles(math.rad(14), 0, 0), 0.35)
			setJ("RightUpperArm", CFrame.Angles(math.rad(-88), 0, math.rad(78)), 0.48)
			setJ("RightLowerArm", CFrame.Angles(math.rad(-6), 0, 0), 0.48)
			setJ("LeftUpperArm", CFrame.Angles(math.rad(-75), 0, math.rad(-72)), 0.48)
		end

		if currentPhase == 2 and st ~= "FlutePlay" then
			local mSway = math.sin(now * 5.0) * 6
			setJ("LeftMusicArm", CFrame.Angles(math.rad(mSway), 0, math.rad(-6)), 0.20)
			setJ("RightMusicArm", CFrame.Angles(math.rad(-mSway), 0, math.rad(6)), 0.20)
		end

		local tw = math.sin(now * 6.5 * speedMult)
		setJ("Tail_1", CFrame.Angles(math.rad(8), math.rad(tw * 24), 0), 0.22)
		setJ("Tail_2", CFrame.Angles(math.rad(10), math.rad(math.sin(now * 6.5 * speedMult - 0.7) * 30), 0), 0.22)
		setJ("Tail_3", CFrame.Angles(math.rad(12), math.rad(math.sin(now * 6.5 * speedMult - 1.4) * 36), 0), 0.22)
	end)
end

local function triggerPhase2Awakening(mt: Model, zone: BasePart)
	if currentPhase ~= 1 or isTransitioning or currentState ~= "Combat" then
		return
	end
	local boss = activeBoss
	local root = activeRoot
	local hum = activeHum
	if not boss or not root or not hum then
		return
	end

	isTransitioning = true
	currentPhase = 2
	setPose("PhaseTransition")
	boss:SetAttribute("Invulnerable", true)
	hum.Health = phase2MaxHP
	hum.WalkSpeed = 0

	if activeEyesPart then
		activeEyesPart.Color = Color3.fromRGB(255, 225, 120)
	end
	if activeTattoosPart then
		activeTattoosPart.Color = Color3.fromRGB(255, 32, 16)
	end
	local p2Light = Instance.new("PointLight")
	p2Light.Color = Color3.fromRGB(255, 52, 20)
	p2Light.Brightness = 4.8
	p2Light.Range = 28
	p2Light.Parent = root

	playShamanChantSound(root, 0.62, 1.2)
	for _, plr in ipairs(getPlayersInArena(zone)) do
		Remotes.Get("VendorNotify"):FireClient(plr, {
			Text = "¡FASE II — DESPERTAR DEL UKU PACHA! Sus ataques ahora son IMBLOQUEABLES (¡esquiva!)",
			Success = false,
		})
	end
	broadcastBossHUD(zone, true)

	task.spawn(function()
		spawnGroundRing(root.Position, 2, 24, Color3.fromRGB(255, 45, 20), 1.05, mt)
		task.wait(1.1)
		if currentState ~= "Combat" or not root.Parent or not hum.Parent then
			isTransitioning = false
			return
		end

		-- Onda expansiva del Uku Pacha + refuerzo de acólitos rituales
		spawnGroundRing(root.Position, 3, 30, Color3.fromRGB(255, 165, 35), 0.75, mt)
		Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "GroundWave", Position = Vector3.new(root.Position.X, floorY + 0.2, root.Position.Z), Radius = 26, Theme = "MiniBoss" })
		for _, plr in ipairs(getPlayersInArena(zone)) do
			local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if pr and (pr.Position - root.Position).Magnitude <= 23 then
				local push = (pr.Position - root.Position) * Vector3.new(1, 0, 1)
				local dir = if push.Magnitude > 0.1 then push.Unit else root.CFrame.LookVector
				pr.AssemblyLinearVelocity = dir * 48 + Vector3.new(0, 18, 0)
			end
		end

		-- Revelar el 2.º par de brazos con el Rondador Andino y lanzar el 1er Interludio de Cenizas (100% Fase II)
		setMusicPartsVisible(true)
		spawnAshBurst(root.Position, Color3.fromRGB(255, 130, 35), mt)
		cleanupMinions()
		table.clear(recentDamageByPlayer)
		task.wait(0.85)
		if currentState ~= "Combat" or not hum.Parent or not boss.Parent then
			isTransitioning = false
			return
		end

		isTransitioning = false
		broadcastBossHUD(zone, true)
		local firstMelody: MelodyName = if math.random() < 0.5 then "Soneto" else "Serenata"
		startAshInterlude(mt, zone, firstMelody)
	end)
end

local function spawnChainedSupay(mt: Model, zone: BasePart)
	if animConn then
		animConn:Disconnect()
		animConn = nil
	end
	cleanupMinions()
	table.clear(recentDamageByPlayer)
	if activeBoss and activeBoss.Parent then
		activeBoss:Destroy()
	end
	clearChains()
	table.clear(activeJoints)

	local src = findSupayTemplate()
	if not src then
		warn("[SupayTempleBossService] Falta modelo SupayChaman en ServerStorage.Bosses / ReplicatedStorage.Assets.Enemies.")
		return
	end

	local computed = CombatBalanceConfig.ComputeEnemyStats("SupayChaman", BOSS_LEVEL)
	phase1MaxHP = computed.MaxHP
	phase2MaxHP = math.floor(computed.MaxHP * 1.15 + 0.5)
	totalPoolHP = phase1MaxHP + phase2MaxHP
	baseWalkSpeed = computed.Profile.WalkSpeed
	phase2WalkSpeed = math.max(21.5, computed.Profile.ChaseSpeed * 1.15)
	bossDamage = computed.Damage
	bossXP = computed.XP
	bossCoins = computed.Coins

	currentPhase = 1
	phase1Summoned = false
	isTransitioning = false
	isAshInterlude = false
	activeMelody = "None"
	requiemTriggered = false
	isEnhancedDuel = false
	sonetoSwordBuffUntil = 0.0
	nextMelodyAt = 0.0
	nextSerenataPulseAt = 0.0
	table.clear(activeMusicParts)
	activePanFluteRunes = nil

	local spawnMk = mt:FindFirstChild("MiniBossSpawn_TemploOculto") :: BasePart?
	local groundPos = if spawnMk then spawnMk.Position else Vector3.new(8000, 200.0, 0)
	-- Raycast exacto al suelo para apoyo de pies con gap 0.00
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	local arch = mt:FindFirstChild("TempleArchitecture")
	rp.FilterDescendantsInstances = if arch then { arch } else { mt }
	local downHit = Workspace:Raycast(Vector3.new(groundPos.X, groundPos.Y + 10, groundPos.Z), Vector3.new(0, -24, 0), rp)
	floorY = if downHit then downHit.Position.Y else groundPos.Y
	local lookTarget = Vector3.new(groundPos.X, floorY, groundPos.Z - 38.0)

	local boss = Instance.new("Model")
	boss.Name = "SupayChaman_TempleBoss"
	boss:SetAttribute("IsEnemy", true)
	boss:SetAttribute("IsBoss", true)
	boss:SetAttribute("EnemyProfile", "SupayChaman")
	boss:SetAttribute("EnemyType", "SupayChaman")
	boss:SetAttribute("EnemyLevel", BOSS_LEVEL)
	boss:SetAttribute("EnemyRank", "MiniBoss")
	boss:SetAttribute("EnemyDamage", bossDamage)
	boss:SetAttribute("BossState", "Chained")

	local visual = src:Clone()
	visual.Name = "VisualBody"
	visual.Parent = boss
	local _, rawSz = visual:GetBoundingBox()
	if rawSz.Y > 0.1 then
		visual:ScaleTo(TARGET_HEIGHT / rawSz.Y)
	end

	-- Alinear pies exactamente en floorY (gap 0.00) y calibrar HumanoidRootPart + HipHeight=0
	local vCF0, _ = visual:GetBoundingBox()
	visual:PivotTo(CFrame.lookAt(Vector3.new(groundPos.X, vCF0.Position.Y, groundPos.Z), Vector3.new(lookTarget.X, vCF0.Position.Y, lookTarget.Z)))
	local vCF1, vSz1 = visual:GetBoundingBox()
	local bottomY = vCF1.Position.Y - (vSz1.Y * 0.5)
	visual:PivotTo(visual:GetPivot() + Vector3.new(0, floorY - bottomY, 0))

	local finalCF, _ = visual:GetBoundingBox()
	local rootHeight = math.max(4.0, (finalCF.Position.Y - floorY) * 2.0)
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(3.2, rootHeight, 2.4)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = true
	local rootY = floorY + (rootHeight * 0.5)
	homeCF = CFrame.lookAt(Vector3.new(groundPos.X, rootY, groundPos.Z), Vector3.new(lookTarget.X, rootY, lookTarget.Z))
	root.CFrame = homeCF
	root.Parent = boss

	local function findPart(name: string): BasePart?
		local inst = visual:FindFirstChild(name, true)
		return if inst and inst:IsA("BasePart") then inst else nil
	end

	for _, d in ipairs(visual:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.Massless = true
			if string.find(d.Name, "Emissive", 1, true) then
				local sa = d:FindFirstChildOfClass("SurfaceAppearance")
				if sa then sa:Destroy() end
				if d:IsA("MeshPart") then d.TextureID = "" end
				d.Material = Enum.Material.Neon
				d.Color = Color3.fromRGB(255, 168, 36)
			end
		end
	end

	-- Rigging Motor6D completo para Danza Odolwa / Chamán Inca y golpes de espada colonial
	local lowerTorso = findPart("LowerTorso")
	local upperTorso = findPart("UpperTorso")
	local head = findPart("Head")
	local eyes = findPart("Eyes_Emissive")
	local tattoos = findPart("Inca_Tattoos_Emissive")
	local lUpperArm = findPart("LeftUpperArm")
	local lLowerArm = findPart("LeftLowerArm")
	local rUpperArm = findPart("RightUpperArm")
	local rLowerArm = findPart("RightLowerArm")
	local swordGuard = findPart("ColonialSword_Guard")
	local swordBlade = findPart("ColonialSword_Blade")
	local lUpperLeg = findPart("LeftUpperLeg")
	local lLowerLeg = findPart("LeftLowerLeg")
	local rUpperLeg = findPart("RightUpperLeg")
	local rLowerLeg = findPart("RightLowerLeg")
	local tail1 = findPart("Tail_1")
	local tail2 = findPart("Tail_2")
	local tail3 = findPart("Tail_3")
	local lMusicArm = findPart("LeftMusicArm")
	local rMusicArm = findPart("RightMusicArm")
	local panFlute = findPart("PanFlute")
	local panFluteRunes = findPart("PanFluteRunes_Emissive")

	local bound: { [BasePart]: boolean } = {}
	local function rig(parent: BasePart?, child: BasePart?, key: string)
		if parent and child and not bound[child] then
			activeJoints[key] = attachMotor(parent, child, key .. "Motor")
			bound[child] = true
		end
	end

	rig(root, lowerTorso, "LowerTorso")
	rig(lowerTorso or root, upperTorso, "UpperTorso")
	rig(upperTorso or root, head, "Head")
	rig(upperTorso or root, lUpperArm, "LeftUpperArm")
	rig(lUpperArm or upperTorso or root, lLowerArm, "LeftLowerArm")
	rig(upperTorso or root, rUpperArm, "RightUpperArm")
	rig(rUpperArm or upperTorso or root, rLowerArm, "RightLowerArm")
	rig(lowerTorso or root, lUpperLeg, "LeftUpperLeg")
	rig(lUpperLeg or lowerTorso or root, lLowerLeg, "LeftLowerLeg")
	rig(lowerTorso or root, rUpperLeg, "RightUpperLeg")
	rig(rUpperLeg or lowerTorso or root, rLowerLeg, "RightLowerLeg")
	rig(lowerTorso or root, tail1, "Tail_1")
	rig(tail1 or lowerTorso or root, tail2, "Tail_2")
	rig(tail2 or tail1 or root, tail3, "Tail_3")
	rig(upperTorso or root, lMusicArm, "LeftMusicArm")
	rig(upperTorso or root, rMusicArm, "RightMusicArm")

	if eyes and head then weldPart(head, eyes); bound[eyes] = true end
	if tattoos and upperTorso then weldPart(upperTorso, tattoos); bound[tattoos] = true end
	if swordGuard and rLowerArm then weldPart(rLowerArm, swordGuard); bound[swordGuard] = true end
	if swordBlade and (swordGuard or rLowerArm) then weldPart((swordGuard or rLowerArm) :: BasePart, swordBlade); bound[swordBlade] = true end
	if panFlute and (rMusicArm or upperTorso) then weldPart((rMusicArm or upperTorso) :: BasePart, panFlute); bound[panFlute] = true end
	if panFluteRunes and (panFlute or rMusicArm or upperTorso) then weldPart((panFlute or rMusicArm or upperTorso) :: BasePart, panFluteRunes); bound[panFluteRunes] = true end

	-- Guardar piezas de Fase II (brazos musicales + rondador) y ocultarlas durante Fase I
	for _, mp in ipairs({ lMusicArm, rMusicArm, panFlute, panFluteRunes }) do
		if mp then
			table.insert(activeMusicParts, mp)
		end
	end
	activePanFluteRunes = panFluteRunes
	setMusicPartsVisible(false)

	for _, d in ipairs(visual:GetDescendants()) do
		if d:IsA("BasePart") and not bound[d] then
			weldPart(root, d)
			bound[d] = true
		end
	end

	activeSwordPart = swordBlade or swordGuard or rLowerArm
	activeEyesPart = eyes
	activeTattoosPart = tattoos

	local hum = Instance.new("Humanoid")
	hum.RigType = Enum.HumanoidRigType.R15
	hum.AutomaticScalingEnabled = false
	hum.MaxHealth = totalPoolHP
	hum.Health = totalPoolHP
	hum.WalkSpeed = baseWalkSpeed
	hum.HipHeight = 0.0
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = boss

	hum.HealthChanged:Connect(function(newHP: number)
		if (currentState == "Chained" or currentState == "Cutscene") and newHP < totalPoolHP then
			hum.Health = totalPoolHP
			return
		end
		if currentState ~= "Combat" then
			return
		end
		if isTransitioning then
			if newHP < phase2MaxHP then
				hum.Health = phase2MaxHP
			end
			return
		end
		if currentPhase == 1 then
			local p1Hp = math.max(0, newHP - phase2MaxHP)
			if not phase1Summoned and p1Hp <= phase1MaxHP * 0.50 and p1Hp > 0 then
				phase1Summoned = true
				task.spawn(summonRitualSkeletons, mt, zone)
				for _, plr in ipairs(getPlayersInArena(zone)) do
					Remotes.Get("VendorNotify"):FireClient(plr, {
						Text = "¡Supay Chamán invoca a sus Acólitos Rituales!",
						Success = false,
					})
				end
			end
			if newHP <= phase2MaxHP then
				triggerPhase2Awakening(mt, zone)
			else
				broadcastBossHUD(zone, true)
			end
		else
			broadcastBossHUD(zone, true)
		end
	end)

	boss.PrimaryPart = root
	boss.Parent = mt

	activeBoss = boss
	activeRoot = root
	activeHum = hum
	currentState = "Chained"
	emptySince = nil
	isAttacking = false
	attackStartedAt = 0.0
	supayAdaptive = BossAdaptiveAI.NewTracker()
	setPose("Chained")
	table.clear(combatParticipants)
	setDoorBarrier(mt, false)

	build4Chains(mt, boss)
	startOdolwaAnimator(boss, root)
	print(string.format("[SupayTempleBossService] Supay Chamán (Nvl %d | Fase I: %d HP + Fase II: %d HP) encadenado en el Templo Dorado.", BOSS_LEVEL, phase1MaxHP, phase2MaxHP))
end

-- ============================================================================
-- CINEMÁTICA DE RUPTURA DE CADENAS (5.8s)
-- ============================================================================
local function runChainBreakCutscene(mt: Model, zone: BasePart)
	if currentState ~= "Chained" or not activeBoss or not activeRoot or not activeHum then
		return
	end
	currentState = "Cutscene"
	activeBoss:SetAttribute("BossState", "Cutscene")
	setDoorBarrier(mt, true)

	local playersInside = getPlayersInArena(zone)
	local frozenWalkSpeeds: { [Humanoid]: number } = {}
	local tempFields: { ForceField } = {}

	for _, plr in ipairs(playersInside) do
		combatParticipants[plr] = true
		local ch = plr.Character
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if hum and ch then
			frozenWalkSpeeds[hum] = hum.WalkSpeed
			hum.WalkSpeed = 0
			local ff = Instance.new("ForceField")
			ff.Visible = false
			ff.Parent = ch
			table.insert(tempFields, ff)
		end
		Remotes.Get("SupayCutsceneEvent"):FireClient(plr, {
			Action = "Start",
			BossPos = activeRoot.Position,
			LookPos = Vector3.new(activeRoot.Position.X, activeRoot.Position.Y, activeRoot.Position.Z - 38.0),
			Level = BOSS_LEVEL,
			MaxHP = phase1MaxHP,
		})
	end

	task.wait(1.5)
	setPose("CutsceneThrash")
	if activeBoss then
		for _, d in ipairs(activeBoss:GetDescendants()) do
			if d:IsA("BasePart") and string.find(d.Name, "Emissive", 1, true) then
				TweenService:Create(d, TweenInfo.new(0.4), { Color = Color3.fromRGB(255, 68, 22) }):Play()
			end
		end
	end

	if activeRoot then
		shatterAllChains(activeRoot.Position)
	end
	task.wait(1.6)

	if activeRoot then
		spawnGroundRing(activeRoot.Position, 2, 21, Color3.fromRGB(255, 168, 42), 0.85, mt)
	end
	broadcastBossHUD(zone, true)
	task.wait(2.2)

	for hum, origWS in pairs(frozenWalkSpeeds) do
		if hum and hum.Parent then
			hum.WalkSpeed = origWS
		end
	end
	for _, ff in ipairs(tempFields) do
		if ff and ff.Parent then
			ff:Destroy()
		end
	end

	if activeRoot and activeBoss and activeHum then
		activeRoot.Anchored = false
		activeHum.PlatformStand = false
		activeHum.Sit = false
		activeHum.AutoRotate = true
		activeBoss:SetAttribute("BossState", "Combat")
		currentState = "Combat"
		isAttacking = false
		setPose("Dance")
	end
end

-- ============================================================================
-- COMBATE DE 2 FASES (ODOLWA + IMBLOQUEABLE EN FASE II), BOTÍN Y RESETEO
-- ============================================================================
local function grantSupayLoot(zone: BasePart)
	local winners: { [Player]: boolean } = {}
	for plr in pairs(combatParticipants) do
		if plr.Parent then winners[plr] = true end
	end
	for _, plr in ipairs(getPlayersInArena(zone)) do
		winners[plr] = true
	end

	for plr in pairs(winners) do
		local constDrop = math.random(2, 3)
		local silverDrop = math.random(8, 12)
		plr:SetAttribute("DefeatedSupayChaman", true)
		PlayerDataService.GrantArmor(plr, "Armor_04_ChamanYachak", false)
		ArmorService.GrantUnlock(plr, "Armor_04_ChamanYachak")
		PlayerDataService.AddMaterial(plr, "Constelacion", constDrop)
		PlayerDataService.AddMaterial(plr, "Plata", silverDrop)
		GameLoop.AddKillReward(plr, bossCoins)
		ProgressionService.AddXP(plr, bossXP)
		PlayerDataService.SyncCoinsAndLevel(plr)
		task.spawn(PlayerDataService.ForceSave, plr)
		Remotes.Get("VendorNotify"):FireClient(plr, {
			Text = string.format("¡SUPAY CHAMÁN DERROTADO! +%d Constelaciones, +%d Plata, +%d M, +%d XP", constDrop, silverDrop, bossCoins, bossXP),
			Success = true,
			Golden = true,
		})
	end
end

local function runArenaLoop()
	local mt = getMainTemple()
	if not mt then
		return
	end
	local zone = mt:FindFirstChild("BossArenaZone") :: BasePart?
	if not zone then
		return
	end

	spawnChainedSupay(mt, zone)

	local nextAttackTime = 0
	local nextStompTime = 0
	local attackCycle = 0
	local strafeDir = 1
	local nextHopAt = 0
	local lastWatchdogAt = os.clock()
	local lastWatchdogPos = Vector3.zero
	local lastTickAt = os.clock()

	while true do
		task.wait(0.16)
		local tickNow = os.clock()
		local dt = math.clamp(tickNow - lastTickAt, 0.05, 0.5)
		lastTickAt = tickNow

		if currentState == "Chained" then
			local inside = getPlayersInArena(zone)
			if #inside > 0 then
				runChainBreakCutscene(mt, zone)
				nextAttackTime = os.clock() + 0.9
				nextHopAt = os.clock() + 0.4
				lastWatchdogAt = os.clock()
				lastWatchdogPos = if activeRoot then activeRoot.Position else Vector3.zero
			end
		elseif currentState == "Combat" then
			if isTransitioning then
				continue
			end

			-- Watchdog de seguridad de bandera isAttacking (> 3.5s)
			if isAttacking and (tickNow - attackStartedAt) > 3.5 then
				isAttacking = false
				setPose("Dance")
			end

			if not activeBoss or not activeRoot or not activeHum or activeHum.Health <= 0 then
				currentState = "Dead"
				cleanupMinions()
	table.clear(recentDamageByPlayer)
				broadcastBossHUD(zone, false)
				setDoorBarrier(mt, false)
				grantSupayLoot(zone)
				if activeBoss and activeBoss.Parent then
					Debris:AddItem(activeBoss, 2.2)
				end
				task.delay(RESPAWN_COOLDOWN, function()
					local m = getMainTemple()
					local z = m and m:FindFirstChild("BossArenaZone") :: BasePart?
					if m and z then
						spawnChainedSupay(m, z)
					end
				end)
				continue
			end

			local inside = getPlayersInArena(zone)
			if #inside == 0 then
				if not emptySince then
					emptySince = os.clock()
				elseif (os.clock() - emptySince) >= EMPTY_RESET_GRACE_SEC then
					emptySince = nil
					cleanupMinions()
	table.clear(recentDamageByPlayer)
					broadcastBossHUD(zone, false)
					spawnChainedSupay(mt, zone)
				end
				continue
			else
				emptySince = nil
			end

			local newJoiner = false
			for _, plr in ipairs(inside) do
				if not combatParticipants[plr] then
					combatParticipants[plr] = true
					newJoiner = true
				end
			end
			if newJoiner then
				broadcastBossHUD(zone, true)
			end

			local now = os.clock()
			local isP2 = (currentPhase == 2)
			local cdScale = if isP2 then (if isEnhancedDuel then 0.60 else 0.72) else 1.0
			local unblockable = isP2 -- En Fase II TODOS sus ataques rompen bloqueo y no aceptan Parry

			-- Interludio de Cenizas (Supay flotando tocando el Rondador hasta que caigan los Golems / Mímicos)
			if isAshInterlude then
				if activeMelody == "Serenata" and now >= nextSerenataPulseAt then
					nextSerenataPulseAt = now + 3.6
					applySerenataPulse(mt, zone, activeBoss, activeRoot)
				end
				if countAliveMinions() == 0 then
					endAshInterlude(mt, zone)
				end
				continue
			end

			-- Al 50% de Fase II: 2.º Interludio de Cenizas -> RÉQUIEM DEL OCASO (Mímicos Oscuros)
			if isP2 and not requiemTriggered and activeHum.Health <= (phase2MaxHP * 0.50) then
				requiemTriggered = true
				startAshInterlude(mt, zone, "Requiem")
				continue
			end

			-- Melodías periódicas en Fase II (sin desaparecer):
			-- Acto 2 (100% -> 50%): Serenata o Soneto cada 24s | Acto 3 (<50% Duelo Mejorado): Serenata cada 16s
			if isP2 and not isAttacking and now >= nextMelodyAt then
				if isEnhancedDuel then
					nextMelodyAt = now + 16.0
					applySerenataPulse(mt, zone, activeBoss, activeRoot)
				else
					nextMelodyAt = now + 24.0
					local pick: MelodyName = if math.random() < 0.5 then "Serenata" else "Soneto"
					if pick == "Serenata" then
						applySerenataPulse(mt, zone, activeBoss, activeRoot)
					else
						local buffed = applySonetoToGolems(mt, zone, activeRoot)
						if buffed == 0 then
							sonetoSwordBuffUntil = now + 8.0
						end
					end
				end
			end

			-- Daño dinámico en Fase II (Duelo Mejorado +15% / Soneto en espada +20%)
			local dmgBonus = (if isEnhancedDuel then 1.15 else 1.0) * (if now < sonetoSwordBuffUntil then 1.20 else 1.0)
			local effBossDamage = math.floor(bossDamage * dmgBonus)
			activeBoss:SetAttribute("EnemyDamage", effBossDamage)

			local stunUntil = activeBoss:GetAttribute("StunUntil")
			if type(stunUntil) == "number" and now < stunUntil and (not isP2 or isEnhancedDuel or countAliveMinions() == 0) then
				activeHum:MoveTo(activeRoot.Position)
				continue
			end

			-- Selección dinámica de objetivo: prioriza aggro por daño reciente sin descuidar cercanía
			local targetPlr: Player? = nil
			local targetRoot: BasePart? = nil
			local bestDist = 999
			local bestAggroScore = -1e9
			for _, plr in ipairs(inside) do
				local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if r then
					local d = (r.Position - activeRoot.Position).Magnitude
					if d < bestDist then
						bestDist = d
					end
					local dmgEntry = recentDamageByPlayer[plr]
					local recentDmg = if dmgEntry and (now - dmgEntry.LastTime) <= 8.0 then dmgEntry.Amount else 0
					local score = (recentDmg * 1.4) - (d * 2.5)
					if score > bestAggroScore then
						bestAggroScore = score
						targetPlr = plr
						targetRoot = r
					end
				end
			end

			if not targetPlr or not targetRoot then
				continue
			end

			local boss = activeBoss
			local root = activeRoot
			local hum = activeHum

			-- Garantizar que Supay nunca quede anclado, sentado o en PlatformStand durante el combate
			if root.Anchored then root.Anchored = false end
			if hum.PlatformStand then hum.PlatformStand = false end
			if hum.Sit then hum.Sit = false end

			-- IA Adaptativa: escalado multijugador (+35% HP por jugador extra), anti-kiting (+20% vel) y aura Fase II
			BossAdaptiveAI.ApplyMultiplayerScaling(supayAdaptive, boss, hum, totalPoolHP, #inside)
			if isP2 then
				BossAdaptiveAI.ActivateRageAura(supayAdaptive, boss, Color3.fromRGB(255, 58, 28))
			end
			local isKiting, kiteSpeedMult = BossAdaptiveAI.UpdateKiting(supayAdaptive, bestDist, dt)
			local desiredSpeed = (if isP2 then phase2WalkSpeed else baseWalkSpeed) * kiteSpeedMult
			hum.WalkSpeed = desiredSpeed

			-- Watchdog anti-atasco cada 1.5s: si cambió < 1.2 studs estando a > 10 studs, reinicia MoveTo y embiste
			if not isAttacking and (now - lastWatchdogAt) >= 1.5 then
				local movedDist = (root.Position - lastWatchdogPos).Magnitude
				lastWatchdogAt = now
				lastWatchdogPos = root.Position
				if movedDist < 1.2 and bestDist > 10.0 then
					local dest = clampPosToArena(targetRoot.Position, zone)
					hum:MoveTo(dest)
					local dir = Vector3.new(dest.X - root.Position.X, 0, dest.Z - root.Position.Z)
					if dir.Magnitude > 0.2 then
						root.AssemblyLinearVelocity = dir.Unit * (desiredSpeed * 1.45) + Vector3.new(0, 6, 0)
					end
				end
			end

			if now >= nextAttackTime and bestDist <= 38 then
				local decision = BossAdaptiveAI.EvaluateAttack(boss, isP2)
				cdScale = cdScale * decision.CooldownMult
				if decision.ForceUnblockable then
					unblockable = true
				end
				isAttacking = true
				attackStartedAt = now
				local nearbyCount = countPlayersNear(inside, root.Position, 16.0)
				if nearbyCount >= 2 and now >= nextStompTime and math.random() < 0.65 then
					attackCycle = 5 -- Pisotón de Ceniza anti-montón
				elseif isKiting and bestDist > 20 then
					attackCycle = 2 -- Priorizar Salto Meteórico / Embestida contra kiting
				elseif decision.ForceUnblockable then
					attackCycle = if math.random() < 0.5 then 2 else 4
				elseif bestDist <= 15.0 and now >= nextStompTime and math.random() < 0.22 then
					attackCycle = 5
				else
					attackCycle = (attackCycle % 4) + 1
				end

				local flatTarget = Vector3.new(targetRoot.Position.X, root.Position.Y, targetRoot.Position.Z)
				if (flatTarget - root.Position).Magnitude > 0.5 then
					root.CFrame = CFrame.lookAt(root.Position, flatTarget)
				end

				if attackCycle == 1 and bestDist <= 20 then
					-- ATAQUE 1: Combo Colonial Odolwa (Fase I: Amarillo Parryable | Fase II: Rojo IMBLOQUEABLE + 3er Tajo Cruzado con Onda de Fuego)
					telegraphFlash(root, isP2)
					local rightVec = root.CFrame.RightVector * strafeDir
					strafeDir = -strafeDir
					root.AssemblyLinearVelocity = rightVec * (if isP2 then 34 else 28) + Vector3.new(0, 14, 0)
					playShamanChantSound(root, if isP2 then 1.36 else 1.24, 0.78)
					task.wait(if isP2 then 0.22 else 0.30)
					if currentState ~= "Combat" or isTransitioning or not root.Parent then continue end

					-- Golpe 1: Estocada
					setPose("Thrust")
					if activeSwordPart then
						Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SwingTrail", Part = activeSwordPart, Theme = "MiniBoss", Duration = 0.38 })
					end
					local lungeDir = (Vector3.new(targetRoot.Position.X, root.Position.Y, targetRoot.Position.Z) - root.Position)
					if lungeDir.Magnitude > 0.2 then
						root.CFrame = CFrame.lookAt(root.Position, root.Position + lungeDir.Unit)
						root.AssemblyLinearVelocity = lungeDir.Unit * (if isP2 then 40 else 32)
					end
					task.wait(0.24)
					if currentState == "Combat" and not isTransitioning and targetRoot.Parent and (targetRoot.Position - root.Position).Magnitude <= 14.5 then
						CombatService.ResolveIncomingEnemyHit(targetPlr, boss, math.floor(effBossDamage * (if isP2 then 0.95 else 0.85)), unblockable)
					end

					-- Golpe 2: Barrido Horizontal (arco frontal golpea a todos los jugadores delante)
					task.wait(0.16)
					if currentState ~= "Combat" or isTransitioning or not root.Parent then continue end
					setPose("Sweep")
					if activeSwordPart then
						Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SwingTrail", Part = activeSwordPart, Theme = "MiniBoss", Duration = 0.40 })
					end
					task.wait(0.24)
					if currentState == "Combat" and not isTransitioning and root.Parent then
						local fwdXZ = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
						local fwdUnit = if fwdXZ.Magnitude > 0.05 then fwdXZ.Unit else Vector3.new(0, 0, -1)
						for _, plr in ipairs(getPlayersInArena(zone)) do
							local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
							if pr then
								local off = Vector3.new(pr.Position.X - root.Position.X, 0, pr.Position.Z - root.Position.Z)
								if off.Magnitude <= 15.5 and (off.Magnitude < 2.5 or fwdUnit:Dot(off.Unit) >= -0.15) then
									CombatService.ResolveIncomingEnemyHit(plr, boss, effBossDamage, unblockable)
								end
							end
						end
					end

					-- Extra Fase II: Tajo Cruzado + Proyectil de Llama Carmesí Imbloqueable
					if isP2 and currentState == "Combat" and not isTransitioning and targetRoot.Parent then
						task.wait(0.15)
						setPose("CrossSlash")
						local aimDir = (Vector3.new(targetRoot.Position.X, root.Position.Y, targetRoot.Position.Z) - root.Position)
						local fDir = if aimDir.Magnitude > 0.1 then aimDir.Unit else root.CFrame.LookVector
						root.CFrame = CFrame.lookAt(root.Position, root.Position + fDir)
						fireRitualFlame(root.Position + fDir * 3 + Vector3.new(0, 1.4, 0), fDir, boss, math.floor(effBossDamage * 0.92), true, zone)
						task.wait(0.24)
						if currentState == "Combat" and root.Parent then
							local fwdXZ = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
							local fwdUnit = if fwdXZ.Magnitude > 0.05 then fwdXZ.Unit else Vector3.new(0, 0, -1)
							for _, plr in ipairs(getPlayersInArena(zone)) do
								local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
								if pr then
									local off = Vector3.new(pr.Position.X - root.Position.X, 0, pr.Position.Z - root.Position.Z)
									if off.Magnitude <= 16.5 and (off.Magnitude < 2.5 or fwdUnit:Dot(off.Unit) >= -0.15) then
										CombatService.ResolveIncomingEnemyHit(plr, boss, math.floor(effBossDamage * 1.15), true)
									end
								end
							end
						end
					end

					setPose("Dance")
					nextAttackTime = os.clock() + (2.2 * cdScale)

				elseif attackCycle == 2 then
					-- ATAQUE 2: Salto Ritual del Chamán (Fase II: DOBLE SALTO encadenado IMBLOQUEABLE)
					local leaps = if isP2 then 2 else 1
					for leapNum = 1, leaps do
						if currentState ~= "Combat" or isTransitioning or not root.Parent or not targetRoot.Parent then break end
						setPose("LeapCharge")
						hum:MoveTo(root.Position)
						telegraphFlash(root, isP2)
						playShamanChantSound(root, if leapNum == 2 then 1.15 else 0.92, 0.85)
						local landingSpot = targetRoot.Position
						spawnGroundRing(landingSpot, 2, if isP2 then 17 else 14, if isP2 then Color3.fromRGB(255, 24, 24) else Color3.fromRGB(255, 85, 35), 0.45, mt)
						task.wait(if leapNum == 2 then 0.34 else 0.44)
						if currentState ~= "Combat" or isTransitioning or not root.Parent then break end

						setPose("LeapAir")
						local toLand = Vector3.new(landingSpot.X - root.Position.X, 0, landingSpot.Z - root.Position.Z)
						local horizDist = math.min(toLand.Magnitude, 34)
						local horizDir = if toLand.Magnitude > 0.2 then toLand.Unit else root.CFrame.LookVector
						root.CFrame = CFrame.lookAt(root.Position, root.Position + horizDir)
						root.AssemblyLinearVelocity = horizDir * (horizDist * 1.72) + Vector3.new(0, 48, 0)

						task.wait(0.55)
						if currentState == "Combat" and not isTransitioning and root.Parent then
							local radius = if isP2 then 18 else 15.5
							spawnGroundRing(root.Position, 2, radius, Color3.fromRGB(255, 165, 38), 0.55, mt)
							Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "GroundWave", Position = Vector3.new(root.Position.X, floorY + 0.2, root.Position.Z), Radius = radius, Theme = "MiniBoss" })
							local slamDmg = math.floor(effBossDamage * (if isP2 then 1.22 else 1.05))
							for _, plr in ipairs(getPlayersInArena(zone)) do
								local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
								if pr and (pr.Position - root.Position).Magnitude <= radius + 0.5 then
									CombatService.ResolveIncomingEnemyHit(plr, boss, slamDmg, unblockable)
								end
							end
						end
					end
					setPose("Dance")
					nextAttackTime = os.clock() + (2.7 * cdScale)

				elseif attackCycle == 3 then
					-- ATAQUE 3: Giro Ritual del Sol Odolwa (Fase II: IMBLOQUEABLE + 6 llamas en espiral)
					setPose("Chant")
					hum:MoveTo(root.Position)
					telegraphFlash(root, isP2)
					playShamanChantSound(root, if isP2 then 0.72 else 0.78, 0.95)
					spawnGroundRing(root.Position, 2, 14, if isP2 then Color3.fromRGB(255, 30, 20) else Color3.fromRGB(255, 200, 60), 0.58, mt)
					task.wait(if isP2 then 0.50 else 0.62)
					if currentState ~= "Combat" or isTransitioning or not root.Parent then continue end

					setPose("Spin")
					spinYaw = 0
					local spinDur = if isP2 then 1.60 else 1.30
					if activeSwordPart then
						Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SwingTrail", Part = activeSwordPart, Theme = "MiniBoss", Duration = spinDur })
					end

					local spinEnd = os.clock() + spinDur
					local nextTick = os.clock()
					local flameCount = 0
					while currentState == "Combat" and not isTransitioning and root.Parent and os.clock() < spinEnd do
						if not isP2 and type(boss:GetAttribute("StunUntil")) == "number" and os.clock() < (boss:GetAttribute("StunUntil") :: number) then
							break
						end
						if targetRoot.Parent then
							hum:MoveTo(targetRoot.Position)
						end
						if os.clock() >= nextTick then
							nextTick = os.clock() + (if isP2 then 0.28 else 0.34)
							if isP2 and flameCount < 6 then
								flameCount += 1
								local ang = (flameCount / 6) * math.pi * 2
								local fDir = Vector3.new(math.cos(ang), 0, math.sin(ang))
								fireRitualFlame(root.Position + fDir * 3 + Vector3.new(0, 1.4, 0), fDir, boss, math.floor(effBossDamage * 0.75), true, zone)
							end
							for _, plr in ipairs(getPlayersInArena(zone)) do
								local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
								if pr and (pr.Position - root.Position).Magnitude <= 14.0 then
									CombatService.ResolveIncomingEnemyHit(plr, boss, math.floor(effBossDamage * (if isP2 then 0.72 else 0.58)), unblockable)
								end
							end
						end
						task.wait(0.07)
					end

					setPose("Dance")
					hum:MoveTo(root.Position)
					task.wait(if isP2 then 0.65 else 0.85)
					nextAttackTime = os.clock() + (2.4 * cdScale)

				elseif attackCycle == 4 then
					-- ATAQUE 4: Sello del Abismo en el Suelo (Rojo AoE Imbloqueable; en Fase II invoca Sello bajo TODOS los jugadores en la arena + anillo doble)
					setPose("Chant")
					telegraphFlash(root, true)
					playShamanChantSound(root, 0.82, 0.90)
					local targets = if isP2 then getPlayersInArena(zone) else { targetPlr }
					for _, tPlr in ipairs(targets) do
						local tr = tPlr.Character and tPlr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
						if tr then
							local aimPos = Vector3.new(tr.Position.X, floorY + 0.15, tr.Position.Z)
							local rune = Instance.new("Part")
							rune.Shape = Enum.PartType.Cylinder
							rune.Size = Vector3.new(0.25, 17, 17)
							rune.CFrame = CFrame.new(aimPos) * CFrame.Angles(0, 0, math.rad(90))
							rune.Anchored = true
							rune.CanCollide = false
							rune.Material = Enum.Material.Neon
							rune.Color = Color3.fromRGB(235, 32, 42)
							rune.Transparency = 0.52
							rune.Parent = mt
							task.delay(if isP2 then 0.78 else 0.90, function()
								if rune.Parent then
									TweenService:Create(rune, TweenInfo.new(0.25), { Transparency = 1, Size = Vector3.new(0.25, 21, 21) }):Play()
									Debris:AddItem(rune, 0.3)
								end
								if currentState ~= "Combat" then return end
								for _, plr in ipairs(getPlayersInArena(zone)) do
									local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
									if r and (Vector3.new(r.Position.X, aimPos.Y, r.Position.Z) - aimPos).Magnitude <= 9.2 then
										CombatService.ResolveIncomingEnemyHit(plr, boss, math.floor(effBossDamage * 1.30), true)
									end
								end
							end)
						end
					end
					task.wait(0.45)
					setPose("Dance")
					isAttacking = false
					nextAttackTime = os.clock() + (2.9 * cdScale)

				else
					-- ATAQUE 5: Pisotón de Ceniza (Anti-montón: radio dinámico según jugadores cercanos + Maldición del Abismo acumulable)
					local nearbyNow = math.max(1, countPlayersNear(inside, root.Position, 16.0))
					local stompRadius = math.min(30, 14 + 4 * math.max(0, nearbyNow - 1))
					setPose("Stomp")
					hum:MoveTo(root.Position)
					telegraphFlash(root, true)
					playShamanChantSound(root, 0.68, 1.05)
					spawnGroundRing(root.Position, 2.0, stompRadius, Color3.fromRGB(235, 35, 35), 0.72, mt)
					task.wait(0.72)
					if currentState ~= "Combat" or isTransitioning or not root.Parent then continue end

					local impactPlayers = getPlayersInArena(zone)
					local crowdedImpact = math.max(nearbyNow, countPlayersNear(impactPlayers, root.Position, stompRadius))
					local addStacks = if crowdedImpact >= 3 then 2 else 1
					local stompDmg = math.floor(effBossDamage * (if isP2 then 1.08 else 0.92))
					local burstDmg = math.floor(effBossDamage * 0.65)

					Remotes.Get("EnemyVFX"):FireAllClients({
						Kind = "GroundWave",
						Position = Vector3.new(root.Position.X, floorY + 0.2, root.Position.Z),
						Radius = stompRadius,
						Theme = "MiniBoss",
					})
					for _, plr in ipairs(impactPlayers) do
						local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
						if pr and (pr.Position - root.Position).Magnitude <= stompRadius + 0.5 then
							CombatService.ResolveIncomingEnemyHit(plr, boss, stompDmg, true)
							CombatService.ApplyAbyssCurse(plr, addStacks, burstDmg)
							local push = (pr.Position - root.Position) * Vector3.new(1, 0, 1)
							local pDir = if push.Magnitude > 0.1 then push.Unit else root.CFrame.LookVector
							pr.AssemblyLinearVelocity = pDir * 36 + Vector3.new(0, 14, 0)
						end
					end

					setPose("Dance")
					nextStompTime = os.clock() + (if isP2 then 5.5 else 7.0)
					nextAttackTime = os.clock() + (2.5 * cdScale)
				end
				isAttacking = false
			else
				-- Desplazamiento activo por toda la arena (NUNCA quedarse quieto bailando)
				if bestDist > 11.5 then
					local chasePos = clampPosToArena(targetRoot.Position, zone)
					hum:MoveTo(chasePos)
				elseif now >= nextHopAt then
					-- Rodeo / strafe lateral agresivo de 14–22 studs respetando límites de BossArenaZone
					nextHopAt = now + (if isP2 then 0.85 else 1.15)
					strafeDir = if math.random() < 0.5 then -strafeDir else strafeDir
					local toPlayer = Vector3.new(targetRoot.Position.X - root.Position.X, 0, targetRoot.Position.Z - root.Position.Z)
					local fwd = if toPlayer.Magnitude > 0.2 then toPlayer.Unit else root.CFrame.LookVector
					local side = Vector3.new(-fwd.Z, 0, fwd.X) * strafeDir
					local strafeDist = math.random(14, 22)
					local strafeDest = clampPosToArena(root.Position + side * strafeDist + fwd * 4.0, zone)
					hum:MoveTo(strafeDest)
					local moveDir = Vector3.new(strafeDest.X - root.Position.X, 0, strafeDest.Z - root.Position.Z)
					if moveDir.Magnitude > 0.5 then
						root.AssemblyLinearVelocity = moveDir.Unit * (desiredSpeed * 1.15) + Vector3.new(0, 6, 0)
					end
				end
			end
		end
	end
end

function SupayTempleBossService.GetStatus(): { State: string, Level: number, MaxHP: number, Phase: number, ChainLinks: number }
	local links = 0
	if activeChainsFolder then
		for _, c in ipairs(activeChainsFolder:GetChildren()) do
			if c:IsA("BasePart") and c:GetAttribute("IsChainLink") then
				links += 1
			end
		end
	end
	return {
		State = currentState,
		Level = BOSS_LEVEL,
		MaxHP = if currentPhase == 1 then phase1MaxHP else phase2MaxHP,
		Phase = currentPhase,
		ChainLinks = links,
	}
end

function SupayTempleBossService.Init()
	task.spawn(runArenaLoop)
end

return SupayTempleBossService
