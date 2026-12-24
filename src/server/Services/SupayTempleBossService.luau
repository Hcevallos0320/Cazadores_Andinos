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
type ShamanPose = "Chained" | "CutsceneThrash" | "Dance" | "Thrust" | "Sweep" | "CrossSlash" | "LeapCharge" | "LeapAir" | "Chant" | "Spin" | "PhaseTransition"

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
local activeJoints: { [string]: JointRef } = {}
local activeMinions: { Model } = {}
local activeChainsFolder: Folder? = nil
local animConn: RBXScriptConnection? = nil

local currentPhase = 1
local phase1Summoned = false
local isTransitioning = false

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
		elseif st == "Spin" then
			spinYaw += dt * math.rad(if currentPhase == 2 then 960 else 780)
			setJ("LowerTorso", CFrame.new(0, -0.25, 0) * CFrame.Angles(0, spinYaw, 0), 0.7)
			setJ("UpperTorso", CFrame.Angles(math.rad(14), 0, 0), 0.35)
			setJ("RightUpperArm", CFrame.Angles(math.rad(-88), 0, math.rad(78)), 0.48)
			setJ("RightLowerArm", CFrame.Angles(math.rad(-6), 0, 0), 0.48)
			setJ("LeftUpperArm", CFrame.Angles(math.rad(-75), 0, math.rad(-72)), 0.48)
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

		summonRitualSkeletons(mt, zone)
		task.wait(1.1)
		if currentState ~= "Combat" or not hum.Parent or not boss.Parent then
			isTransitioning = false
			return
		end

		hum.WalkSpeed = phase2WalkSpeed
		boss:SetAttribute("Invulnerable", false)
		isTransitioning = false
		setPose("Dance")
		broadcastBossHUD(zone, true)
	end)
end

local function spawnChainedSupay(mt: Model, zone: BasePart)
	if animConn then
		animConn:Disconnect()
		animConn = nil
	end
	cleanupMinions()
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

	if eyes and head then weldPart(head, eyes); bound[eyes] = true end
	if tattoos and upperTorso then weldPart(upperTorso, tattoos); bound[tattoos] = true end
	if swordGuard and rLowerArm then weldPart(rLowerArm, swordGuard); bound[swordGuard] = true end
	if swordBlade and (swordGuard or rLowerArm) then weldPart((swordGuard or rLowerArm) :: BasePart, swordBlade); bound[swordBlade] = true end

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
			local cdScale = if isP2 then 0.72 else 1.0
			local unblockable = isP2 -- En Fase II TODOS sus ataques rompen bloqueo y no aceptan Parry

			local stunUntil = activeBoss:GetAttribute("StunUntil")
			if not isP2 and type(stunUntil) == "number" and now < stunUntil then
				activeHum:MoveTo(activeRoot.Position)
				continue
			end

			-- Objetivo más cercano dentro de la arena
			local targetPlr: Player? = nil
			local targetRoot: BasePart? = nil
			local bestDist = 999
			for _, plr in ipairs(inside) do
				local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if r then
					local d = (r.Position - activeRoot.Position).Magnitude
					if d < bestDist then
						bestDist = d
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
				if isKiting and bestDist > 20 then
					attackCycle = 2 -- Priorizar Salto Meteórico / Embestida contra kiting
				elseif decision.ForceUnblockable then
					attackCycle = if math.random() < 0.5 then 2 else 4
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
						CombatService.ResolveIncomingEnemyHit(targetPlr, boss, math.floor(bossDamage * (if isP2 then 0.95 else 0.85)), unblockable)
					end

					-- Golpe 2: Barrido Horizontal
					task.wait(0.16)
					if currentState ~= "Combat" or isTransitioning or not root.Parent then continue end
					setPose("Sweep")
					if activeSwordPart then
						Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SwingTrail", Part = activeSwordPart, Theme = "MiniBoss", Duration = 0.40 })
					end
					task.wait(0.24)
					if currentState == "Combat" and not isTransitioning and targetRoot.Parent and (targetRoot.Position - root.Position).Magnitude <= 15.0 then
						CombatService.ResolveIncomingEnemyHit(targetPlr, boss, bossDamage, unblockable)
					end

					-- Extra Fase II: Tajo Cruzado + Proyectil de Llama Carmesí Imbloqueable
					if isP2 and currentState == "Combat" and not isTransitioning and targetRoot.Parent then
						task.wait(0.15)
						setPose("CrossSlash")
						local aimDir = (Vector3.new(targetRoot.Position.X, root.Position.Y, targetRoot.Position.Z) - root.Position)
						local fDir = if aimDir.Magnitude > 0.1 then aimDir.Unit else root.CFrame.LookVector
						root.CFrame = CFrame.lookAt(root.Position, root.Position + fDir)
						fireRitualFlame(root.Position + fDir * 3 + Vector3.new(0, 1.4, 0), fDir, boss, math.floor(bossDamage * 0.92), true, zone)
						task.wait(0.24)
						if currentState == "Combat" and targetRoot.Parent and (targetRoot.Position - root.Position).Magnitude <= 16.0 then
							CombatService.ResolveIncomingEnemyHit(targetPlr, boss, math.floor(bossDamage * 1.15), true)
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
							local slamDmg = math.floor(bossDamage * (if isP2 then 1.22 else 1.05))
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
								fireRitualFlame(root.Position + fDir * 3 + Vector3.new(0, 1.4, 0), fDir, boss, math.floor(bossDamage * 0.75), true, zone)
							end
							for _, plr in ipairs(getPlayersInArena(zone)) do
								local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
								if pr and (pr.Position - root.Position).Magnitude <= 14.0 then
									CombatService.ResolveIncomingEnemyHit(plr, boss, math.floor(bossDamage * (if isP2 then 0.72 else 0.58)), unblockable)
								end
							end
						end
						task.wait(0.07)
					end

					setPose("Dance")
					hum:MoveTo(root.Position)
					task.wait(if isP2 then 0.65 else 0.85)
					nextAttackTime = os.clock() + (2.4 * cdScale)

				else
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
										CombatService.ResolveIncomingEnemyHit(plr, boss, math.floor(bossDamage * 1.30), true)
									end
								end
							end)
						end
					end
					task.wait(0.45)
					setPose("Dance")
					isAttacking = false
					nextAttackTime = os.clock() + (2.9 * cdScale)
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
