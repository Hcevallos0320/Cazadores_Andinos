--!strict
-- MiniBossService.luau — Minijefe Carmesí: LA DONCELLA CARMESÍ (1,300 HP, WalkSpeed = 19, +300 XP, +350 Monedas)
-- Ubicación: Workspace.BasilicaInteriorChamber.MiniBossSpawn (Cámara de la Linterna)
-- Moveset:
--   1. Ráfaga de Garras (combo rápido 2–3 zarpazos alternando 4 brazos con estelas carmesí)
--   2. Dardos Carmesí (3 proyectiles afilados brillantes hacia el jugador)
--   3. Latigazo del Abismo (0.65s arco rojo brillante en el suelo de 200° y radio 18 studs -> azote de cola articulada Tail_1/2/3 + Trail + polvo + empuje)

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local CombatBalanceConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("CombatBalanceConfig"))
local OverheadHealthBar = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("OverheadHealthBar"))
local CombatService = require(script.Parent.Parent:WaitForChild("CombatService"))
local BossAdaptiveAI = require(script.Parent:WaitForChild("BossAdaptiveAI"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local EnemyRewardService = require(script.Parent:WaitForChild("EnemyRewardService"))

local MiniBossService = {}
local mbAdaptiveTracker = BossAdaptiveAI.NewTracker()

local MB_STATS = CombatBalanceConfig.ComputeEnemyStats("MinijefeSalaLlave", 22)
local MINIBOSS_NAME = MB_STATS.Profile.DisplayName
local FIXED_LEVEL = MB_STATS.Level
local MAX_HP = MB_STATS.MaxHP
local BASE_DMG = MB_STATS.Damage
local WALK_SPEED = MB_STATS.Profile.WalkSpeed
local INTRO_DURATION = 1.2
local LEASH_RADIUS = 58
local TARGET_HEIGHT = 11.8 -- 3.40 m (~11.8 studs: imponente frente al jugador, menor que Iwia)
local XP_REWARD = MB_STATS.XP
local COIN_REWARD = MB_STATS.Coins

type MiniBossState = "Idle" | "Intro" | "Combat" | "Dead"
type AttackKind = "None" | "ClawFlurry" | "CrimsonDarts" | "AbyssWhip"

type JointEntry = {
	Motor: Motor6D,
	BaseC0: CFrame,
	Cur: CFrame,
}

type MiniBossRig = {
	Model: Model,
	Root: BasePart,
	Humanoid: Humanoid,
	OverheadBar: BillboardGui?,
	ArenaZone: BasePart,
	Chamber: Instance,
	Joints: { [string]: JointEntry },
	TailTip: BasePart?,
	ClawParts: { BasePart },
	HomeCF: CFrame,
	FloorY: number,
	State: MiniBossState,
	IntroStart: number,
	Dead: boolean,
	Attack: AttackKind,
	AttackStart: number,
	AttackDuration: number,
	NextAttackTime: number,
}

local activeMiniBoss: MiniBossRig? = nil
local hbConn: RBXScriptConnection? = nil

local function resolvePart(root: Instance, name: string): BasePart?
	local f = root:FindFirstChild(name, true)
	if not f then return nil end
	if f:IsA("BasePart") then return f end
	return f:FindFirstChildWhichIsA("BasePart", true)
end

local function makeMotor(p0: BasePart, p1: BasePart, pivotWorld: Vector3, mName: string): JointEntry
	local m = Instance.new("Motor6D")
	m.Name = mName
	m.Part0 = p0
	m.Part1 = p1
	local jCF = CFrame.new(pivotWorld)
	m.C0 = p0.CFrame:ToObjectSpace(jCF)
	m.C1 = p1.CFrame:ToObjectSpace(jCF)
	m.Parent = p0
	return { Motor = m, BaseC0 = m.C0, Cur = CFrame.identity }
end

local function lerpJoint(j: JointEntry?, target: CFrame, alpha: number)
	if j and j.Motor.Parent then
		j.Cur = j.Cur:Lerp(target, alpha)
		j.Motor.C0 = j.BaseC0 * j.Cur
	end
end

local function isPointInZone(pos: Vector3, zone: BasePart): boolean
	local localPos = zone.CFrame:PointToObjectSpace(pos)
	local half = zone.Size * 0.5
	return math.abs(localPos.X) <= half.X
		and math.abs(localPos.Y) <= half.Y
		and math.abs(localPos.Z) <= half.Z
end

local function isMiniBossDoorAccessible(chamber: Instance, playerPos: Vector3, zone: BasePart): boolean
	if chamber:GetAttribute("MiniBossDoorOpened") == true then
		return true
	end
	local gate = chamber:FindFirstChild("MiniBoss_LockedGate", true)
	if gate and gate:IsA("BasePart") and not gate.CanCollide then
		return true
	end
	-- Si el jugador logró cruzar físicamente dentro de la zona interior (bien adentro de la cámara), también cuenta
	return isPointInZone(playerPos, zone)
end

local function ensureMiniBossArenaZone(chamber: Instance, room: BasePart?, spawnPos: Vector3, floorY: number): BasePart
	local existing = chamber:FindFirstChild("BossArenaZone")
	if existing and existing:IsA("BasePart") then
		existing:Destroy()
	end
	local zone = Instance.new("Part")
	zone.Name = "BossArenaZone"
	zone.Anchored = true
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	zone.Transparency = 1
	zone.CastShadow = false
	if room then
		-- Estrictamente dentro de la cámara circular (empieza desde Z=156.5 hacia el fondo Z=211, nunca alcanza puerta Z=151 ni escaleras)
		local szX = math.max(18, room.Size.X - 8)
		local szZ = math.max(18, room.Size.Z - 11)
		zone.Size = Vector3.new(szX, 26, szZ)
		zone.CFrame = CFrame.new(room.Position.X, floorY + 13, room.Position.Z + 3.0)
	else
		zone.Size = Vector3.new(54, 26, 52)
		zone.CFrame = CFrame.new(spawnPos.X, floorY + 13, 185.0)
	end
	zone.Parent = chamber
	return zone
end

local function findPlayerInArenaZone(zone: BasePart, chamber: Instance): (Player?, BasePart?, number)
	local bestP: Player? = nil
	local bestR: BasePart? = nil
	local bestD = math.huge
	for _, plr in ipairs(Players:GetPlayers()) do
		local ch = plr.Character
		if (plr:GetAttribute("DevNoAggro") == true or (ch and ch:GetAttribute("DevNoAggro") == true))
			and plr:GetAttribute("DevForceBossAggro") ~= true
		then
			continue
		end
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hum and r and hum.Health > 0 and isPointInZone(r.Position, zone) and isMiniBossDoorAccessible(chamber, r.Position, zone) then
			local d = (r.Position - zone.Position).Magnitude
			if d < bestD then
				bestD = d
				bestP = plr
				bestR = r
			end
		end
	end
	return bestP, bestR, bestD
end

local function playRoarSound(host: BasePart, pitch: number, vol: number)
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://9114221580"
	s.PlaybackSpeed = pitch
	s.Volume = vol
	s.RollOffMaxDistance = 120
	s.Parent = host
	s:Play()
	Debris:AddItem(s, 2.6)
end

local function broadcastMiniBossHUD(payload: { [string]: any }, zone: BasePart)
	local ev = Remotes.Get("BossHUDUpdate")
	for _, plr in ipairs(Players:GetPlayers()) do
		local ch = plr.Character
		local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if r and isPointInZone(r.Position, zone) then
			ev:FireClient(plr, payload)
		elseif payload.Visible == false and r and (r.Position - zone.Position).Magnitude <= LEASH_RADIUS + 40 then
			ev:FireClient(plr, payload)
		end
	end
end

local function buildFallbackMiniBoss(pos: Vector3): Model
	local m = Instance.new("Model")
	m.Name = "MiniBoss_Crimson"
	local function mk(n: string, sz: Vector3, off: Vector3, col: Color3)
		local p = Instance.new("Part")
		p.Name = n
		p.Size = sz
		p.CFrame = CFrame.new(pos + off)
		p.Color = col
		p.Material = Enum.Material.Slate
		p.Parent = m
		return p
	end
	mk("LowerTorso", Vector3.new(2.2, 2.2, 1.6), Vector3.new(0, 5.2, 0), Color3.fromRGB(95, 22, 28))
	mk("UpperTorso", Vector3.new(2.4, 2.8, 1.6), Vector3.new(0, 7.6, 0), Color3.fromRGB(115, 28, 34))
	mk("Head", Vector3.new(1.4, 1.8, 1.4), Vector3.new(0, 10.0, 0), Color3.fromRGB(85, 18, 24))
	mk("LeftUpperArm", Vector3.new(0.8, 2.4, 0.8), Vector3.new(-1.8, 7.6, 0), Color3.fromRGB(105, 24, 30))
	mk("LeftLowerArm", Vector3.new(0.7, 2.4, 0.7), Vector3.new(-2.4, 5.8, 0), Color3.fromRGB(35, 20, 24))
	mk("RightUpperArm", Vector3.new(0.8, 2.4, 0.8), Vector3.new(1.8, 7.6, 0), Color3.fromRGB(105, 24, 30))
	mk("RightLowerArm", Vector3.new(0.7, 2.4, 0.7), Vector3.new(2.4, 5.8, 0), Color3.fromRGB(35, 20, 24))
	mk("MidArm_L", Vector3.new(0.65, 2.2, 0.65), Vector3.new(-1.6, 6.4, -0.4), Color3.fromRGB(85, 18, 24))
	mk("MidArm_R", Vector3.new(0.65, 2.2, 0.65), Vector3.new(1.6, 6.4, -0.4), Color3.fromRGB(85, 18, 24))
	mk("LeftUpperLeg", Vector3.new(0.9, 2.6, 0.9), Vector3.new(-0.8, 3.2, 0), Color3.fromRGB(95, 22, 28))
	mk("LeftLowerLeg", Vector3.new(0.7, 2.6, 0.7), Vector3.new(-0.8, 1.2, 0), Color3.fromRGB(30, 22, 26))
	mk("RightUpperLeg", Vector3.new(0.9, 2.6, 0.9), Vector3.new(0.8, 3.2, 0), Color3.fromRGB(95, 22, 28))
	mk("RightLowerLeg", Vector3.new(0.7, 2.6, 0.7), Vector3.new(0.8, 1.2, 0), Color3.fromRGB(30, 22, 26))
	mk("Tail_1", Vector3.new(0.8, 2.8, 0.8), Vector3.new(0, 4.2, 1.4), Color3.fromRGB(78, 16, 22))
	mk("Tail_2", Vector3.new(0.65, 3.0, 0.65), Vector3.new(0, 2.0, 3.0), Color3.fromRGB(68, 14, 20))
	mk("Tail_3", Vector3.new(0.5, 3.2, 0.5), Vector3.new(0, 0.8, 5.2), Color3.fromRGB(165, 22, 34))
	return m
end

-- ============================================================================
-- ATAQUES DEL MINIFEJE CARMESÍ
-- ============================================================================

local function castCrimsonDarts(mb: MiniBossRig, targetRoot: BasePart)
	local startPos = mb.Root.Position + Vector3.new(0, 2.6, 0)
	local toTarget = (targetRoot.Position - startPos) * Vector3.new(1, 0, 1)
	local baseDir = if toTarget.Magnitude > 0.1 then toTarget.Unit else mb.Root.CFrame.LookVector

	for _, deg in ipairs({ -14, 0, 14 }) do
		local dir = (CFrame.Angles(0, math.rad(deg), 0):VectorToWorldSpace(baseDir)).Unit
		local dart = Instance.new("Part")
		dart.Name = "CrimsonDartFX"
		dart.Size = Vector3.new(0.8, 0.8, 4.2)
		dart.Color = Color3.fromRGB(235, 28, 52)
		dart.Material = Enum.Material.Neon
		dart.Anchored = true
		dart.CanCollide = false
		dart.CanQuery = false
		dart.CFrame = CFrame.lookAt(startPos + dir * 3.5, startPos + dir * 20)
		dart.Parent = Workspace

		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(235, 28, 52)
		pl.Brightness = 2.6
		pl.Range = 14
		pl.Parent = dart

		task.spawn(function()
			local t0 = os.clock()
			local hit = false
			while dart.Parent and (os.clock() - t0) < 2.2 and not hit do
				local dt = RunService.Heartbeat:Wait()
				local prevPos = dart.Position
				local nextPos = prevPos + dir * (62 * dt)
				if not CombatService.HasLineOfSight(prevPos, nextPos, { mb.Model, dart }) then
					break
				end
				dart.CFrame = dart.CFrame + dir * (62 * dt)
				for _, plr in ipairs(Players:GetPlayers()) do
					local ch = plr.Character
					local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
					if r and (r.Position - dart.Position).Magnitude <= 3.6 then
						CombatService.ResolveIncomingEnemyHit(plr, mb.Model, math.floor(BASE_DMG * 0.72 + 0.5), false)
						Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "GroundWave", Position = dart.Position, Radius = 5, Theme = "MiniBoss" })
						hit = true
						break
					end
				end
			end
			if dart.Parent then dart:Destroy() end
		end)
	end
end

local function castAbyssWhip(mb: MiniBossRig)
	-- FASE 1: Aviso / Windup obligatorio (0.68 s) — Diamante ROJO IMBLOQUEABLE + círculo/arco rojo llenándose en el suelo
	local origin = Vector3.new(mb.Root.Position.X, mb.FloorY + 0.2, mb.Root.Position.Z)
	local fwd = mb.Root.CFrame.LookVector * Vector3.new(1, 0, 1)
	fwd = if fwd.Magnitude > 0.1 then fwd.Unit else Vector3.new(0, 0, -1)

	Remotes.Get("EnemyVFX"):FireAllClients({
		Kind = "Telegraph",
		Position = mb.Root.Position + Vector3.new(0, 4.4, 0),
		Theme = "MiniBoss",
		AttackKind = "Heavy",
		Duration = 0.68,
	})
	Remotes.Get("EnemyVFX"):FireAllClients({
		Kind = "GroundTelegraph",
		Position = origin + fwd * 4.5,
		Radius = 18.0,
		Duration = 0.68,
	})

	local arcParts: { Part } = {}
	for i = -4, 4 do
		local ang = math.rad(i * 25) -- 200° total (-100°..+100°)
		local dir = CFrame.Angles(0, ang, 0):VectorToWorldSpace(fwd)
		local seg = Instance.new("Part")
		seg.Name = "WhipArcTelegraph"
		seg.Size = Vector3.new(3.2, 0.25, 18.0)
		seg.CFrame = CFrame.lookAt(origin + dir * 9.0, origin + dir * 18.0)
		seg.Color = Color3.fromRGB(235, 24, 45)
		seg.Material = Enum.Material.Neon
		seg.Transparency = 0.52
		seg.Anchored = true
		seg.CanCollide = false
		seg.CanQuery = false
		seg.Parent = Workspace
		TweenService:Create(seg, TweenInfo.new(0.64), { Transparency = 0.12 }):Play()
		table.insert(arcParts, seg)
	end

	task.delay(0.68, function()
		for _, p in ipairs(arcParts) do
			if p.Parent then p:Destroy() end
		end
		if not activeMiniBoss or activeMiniBoss.Dead or activeMiniBoss.State ~= "Combat" then return end
		local stun = activeMiniBoss.Model:GetAttribute("StunUntil")
		if type(stun) == "number" and os.clock() < stun then return end

		-- FASE 2: Activa — Estela carmesí gruesa en Tail_3 + Arco de Corte 3D + onda de polvo/chispas + daño IMBLOQUEABLE (requiere Dash)
		if mb.TailTip then
			Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SwingTrail", Part = mb.TailTip, Theme = "MiniBoss", Duration = 0.45 })
		end
		Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SlashArc", CFrame = mb.Root.CFrame, Style = "HorizontalRL", Theme = "MiniBoss", Scale = 1.9 })
		Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "GroundWave", Position = origin + fwd * 4, Radius = 18, Theme = "MiniBoss" })

		for _, plr in ipairs(Players:GetPlayers()) do
			local ch = plr.Character
			local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
			if r and isPointInZone(r.Position, mb.ArenaZone) then
				-- Si el jugador saltó alto (> 6.5 studs sobre el suelo) o hizo Dash con i-frames esquiva el latigazo
				local heightAbove = r.Position.Y - mb.FloorY
				local delta = (r.Position - origin) * Vector3.new(1, 0, 1)
				local dist = delta.Magnitude
				if dist <= 18.5 and heightAbove < 6.5 then
					local dot = if dist > 0.1 then delta.Unit:Dot(fwd) else 1
					if dot >= math.cos(math.rad(100)) then -- 200° de barrido
						CombatService.ResolveIncomingEnemyHit(plr, mb.Model, math.floor(BASE_DMG * 1.15 + 0.5), true)
						local pushDir = if dist > 0.1 then delta.Unit else fwd
						r.AssemblyLinearVelocity = pushDir * 62 + Vector3.new(0, 16, 0)
					end
				end
			end
		end
	end)
end

-- ============================================================================
-- SPAWN Y LOOP PRINCIPAL DE LA DONCELLA CARMESÍ
-- ============================================================================

local function spawnMiniBoss()
	local chamber = Workspace:FindFirstChild("BasilicaInteriorChamber")
	if not chamber then
		return
	end
	local old = chamber:FindFirstChild("LaTunda_MiniBoss") or chamber:FindFirstChild("CrimsonMiniBoss")
	if old then old:Destroy() end

	local room = chamber:FindFirstChild("L4_MiniBoss_Chamber", true) :: BasePart?
	local floorY = if room then (room.Position.Y + room.Size.Y * 0.5) else 207.5
	-- Posición en el FONDO OPUESTO de la sala circular (detrás del anillo dorado central en Z=182.1), mirando hacia la entrada (Z=151.2)
	local backZ = if room then (room.Position.Z + room.Size.Z * 0.32) else 202.0
	local spawnPos = Vector3.new(if room then room.Position.X else 3000.0, floorY, backZ)
	local entrancePos = Vector3.new(spawnPos.X, floorY, if room then (room.Position.Z - room.Size.Z * 0.45) else 152.0)
	local arenaZone = ensureMiniBossArenaZone(chamber, room, spawnPos, floorY)

	local mb = Instance.new("Model")
	mb.Name = "LaTunda_MiniBoss"
	mb:SetAttribute("IsEnemy", true)
	mb:SetAttribute("IsMiniBoss", true)
	mb:SetAttribute("Invulnerable", true) -- Dormida/Idle hasta que el jugador entre a BossArenaZone
	mb:SetAttribute("EnemyProfile", "MinijefeSalaLlave")
	mb:SetAttribute("EnemyLevel", FIXED_LEVEL)
	mb:SetAttribute("EnemyRank", "MiniBoss")
	mb:SetAttribute("StunImmuneBasic", true)
	mb:SetAttribute("CoinReward", COIN_REWARD)
	mb.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local enemies = assets and assets:FindFirstChild("Enemies")
	local template = enemies and (enemies:FindFirstChild("LaTunda_MiniBoss") or enemies:FindFirstChild("MiniBoss_Crimson"))

	local visual: Model = if template and template:IsA("Model") then template:Clone() else buildFallbackMiniBoss(spawnPos)
	visual.Name = "VisualBody"
	visual.Parent = mb
	visual.PrimaryPart = nil

	local _, rawSz = visual:GetBoundingBox()
	if rawSz.Y > 0.1 and rawSz.Y < 8.5 then
		visual:ScaleTo(TARGET_HEIGHT / rawSz.Y)
	end

	local vCF, vSz = visual:GetBoundingBox()
	local shift = spawnPos - Vector3.new(vCF.Position.X, vCF.Position.Y - vSz.Y * 0.5, vCF.Position.Z)
	for _, d in ipairs(visual:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CFrame = d.CFrame + shift
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = true
			d.Massless = true
		end
	end

	local fCF, fSz = visual:GetBoundingBox()
	local rootH = 4.2
	local rootY = floorY + fSz.Y * 0.45
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(3.4, rootH, 2.8)
	root.CFrame = CFrame.new(fCF.Position.X, rootY, fCF.Position.Z)
	root.Transparency = 1
	root.Anchored = false
	root.CanCollide = true
	root.CanQuery = true
	root.Parent = mb
	mb.PrimaryPart = root

	local joints: { [string]: JointEntry } = {}
	local rigged: { [BasePart]: boolean } = { [root] = true }

	local lt = resolvePart(visual, "LowerTorso")
	local ut = resolvePart(visual, "UpperTorso")
	local hd = resolvePart(visual, "Head")
	local lUA, lLA = resolvePart(visual, "LeftUpperArm"), resolvePart(visual, "LeftLowerArm")
	local rUA, rLA = resolvePart(visual, "RightUpperArm"), resolvePart(visual, "RightLowerArm")
	local mAL, mAR = resolvePart(visual, "MidArm_L"), resolvePart(visual, "MidArm_R")
	local lUL, lLL = resolvePart(visual, "LeftUpperLeg"), resolvePart(visual, "LeftLowerLeg")
	local rUL, rLL = resolvePart(visual, "RightUpperLeg"), resolvePart(visual, "RightLowerLeg")
	local t1, t2, t3 = resolvePart(visual, "Tail_1"), resolvePart(visual, "Tail_2"), resolvePart(visual, "Tail_3")

	local function bind(k: string, p0: BasePart?, p1: BasePart?, piv: Vector3)
		if p0 and p1 and p0 ~= p1 and not rigged[p1] then
			rigged[p1] = true
			joints[k] = makeMotor(p0, p1, piv, k)
		end
	end

	local base = lt or root
	if lt then bind("LowerTorso", root, lt, lt.Position) end
	local chest = ut or base
	if ut then bind("UpperTorso", base, ut, ut.Position - Vector3.new(0, ut.Size.Y * 0.42, 0)) end
	if hd then bind("Head", chest, hd, hd.Position - Vector3.new(0, hd.Size.Y * 0.42, 0)) end

	if lUA then bind("LeftUpperArm", chest, lUA, lUA.Position + Vector3.new(0, lUA.Size.Y * 0.35, 0)) end
	if lLA then bind("LeftLowerArm", lUA or chest, lLA, lLA.Position + Vector3.new(0, lLA.Size.Y * 0.35, 0)) end
	if rUA then bind("RightUpperArm", chest, rUA, rUA.Position + Vector3.new(0, rUA.Size.Y * 0.35, 0)) end
	if rLA then bind("RightLowerArm", rUA or chest, rLA, rLA.Position + Vector3.new(0, rLA.Size.Y * 0.35, 0)) end
	if mAL then bind("MidArm_L", chest, mAL, mAL.Position + Vector3.new(0, mAL.Size.Y * 0.35, 0)) end
	if mAR then bind("MidArm_R", chest, mAR, mAR.Position + Vector3.new(0, mAR.Size.Y * 0.35, 0)) end

	if lUL then bind("LeftUpperLeg", base, lUL, lUL.Position + Vector3.new(0, lUL.Size.Y * 0.42, 0)) end
	if lLL then bind("LeftLowerLeg", lUL or base, lLL, lLL.Position + Vector3.new(0, lLL.Size.Y * 0.42, 0)) end
	if rUL then bind("RightUpperLeg", base, rUL, rUL.Position + Vector3.new(0, rUL.Size.Y * 0.42, 0)) end
	if rLL then bind("RightLowerLeg", rUL or base, rLL, rLL.Position + Vector3.new(0, rLL.Size.Y * 0.42, 0)) end

	-- 3 segmentos de cola articulados en cadena: LowerTorso -> Tail_1 -> Tail_2 -> Tail_3
	if t1 then bind("Tail_1", base, t1, t1.Position + Vector3.new(0, t1.Size.Y * 0.42, 0)) end
	if t2 then bind("Tail_2", t1 or base, t2, t2.Position + Vector3.new(0, t2.Size.Y * 0.42, 0)) end
	if t3 then bind("Tail_3", t2 or t1 or base, t3, t3.Position + Vector3.new(0, t3.Size.Y * 0.42, 0)) end

	for _, d in ipairs(visual:GetDescendants()) do
		if d:IsA("BasePart") and not rigged[d] then
			rigged[d] = true
			local w = Instance.new("WeldConstraint")
			w.Part0 = chest
			w.Part1 = d
			w.Parent = chest
		end
	end

	local clawParts: { BasePart } = {}
	for _, p in ipairs({ lLA, rLA, mAL, mAR }) do
		if p then table.insert(clawParts, p) end
	end

	local hum = Instance.new("Humanoid")
	hum.MaxHealth = MAX_HP
	hum.Health = MAX_HP
	hum.WalkSpeed = WALK_SPEED
	hum.HipHeight = math.max(1.5, (rootY - floorY) - (rootH * 0.5))
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.BreakJointsOnDeath = false
	hum.Parent = mb

	local overheadBar = OverheadHealthBar.Attach(mb, {
		Adornee = hd or root,
		Humanoid = hum,
		DisplayName = MINIBOSS_NAME,
		Level = FIXED_LEVEL,
		Rank = "MiniBoss",
		StudsOffsetY = if hd then 3.2 else 8.4,
	})
	-- Ocultar barra sobre cabeza mientras está en Idle (antes de que el jugador cruce a BossArenaZone)
	if overheadBar then
		overheadBar.Enabled = false
	end

	root.Anchored = true
	mb.Parent = chamber
	-- Girar todo el rig ensamblado hacia la entrada de la sala circular (Z=152)
	local facingCF = CFrame.lookAt(root.Position, Vector3.new(entrancePos.X, root.Position.Y, entrancePos.Z))
	mb:PivotTo(facingCF)

	local rig: MiniBossRig = {
		Model = mb,
		Root = root,
		Humanoid = hum,
		OverheadBar = overheadBar,
		ArenaZone = arenaZone,
		Chamber = chamber,
		Joints = joints,
		TailTip = t3 or t2 or t1,
		ClawParts = clawParts,
		HomeCF = facingCF,
		FloorY = floorY,
		State = "Idle",
		IntroStart = 0,
		Dead = false,
		Attack = "None",
		AttackStart = 0,
		AttackDuration = 0,
		NextAttackTime = 0,
	}

	hum.HealthChanged:Connect(function(hp)
		if rig.Dead or rig.State == "Idle" then return end
		local maxHPNow = math.max(1, hum.MaxHealth)
		local curPhase = if (hp / maxHPNow) < 0.50 then 2 else 1
		if curPhase == 2 then
			BossAdaptiveAI.ActivateRageAura(mbAdaptiveTracker, rig.Model, Color3.fromRGB(220, 28, 56))
		end
		if rig.State == "Combat" or rig.State == "Intro" then
			broadcastMiniBossHUD({
				Visible = true,
				Name = MINIBOSS_NAME,
				Health = math.max(0, math.floor(hp)),
				MaxHealth = math.floor(maxHPNow),
				Phase = curPhase,
			}, rig.ArenaZone)
		end

		if hp <= 0 then
			rig.Dead = true
			rig.State = "Dead"
			rig.Root.Anchored = true
			if rig.OverheadBar then
				rig.OverheadBar.Enabled = false
			end
			Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "DeathAshes", Position = rig.Root.Position + Vector3.new(0, 3, 0), Theme = "MiniBoss" })

			-- Desbloqueo de armadura R15 (Armor_05_InquisidorVoto) + recompensas centralizadas (Monedas + XP + Constelaciones)
			for _, plr in ipairs(Players:GetPlayers()) do
				local ch = plr.Character
				local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
				if r and (r.Position - rig.HomeCF.Position).Magnitude <= LEASH_RADIUS then
					plr:SetAttribute("DefeatedLaTunda", true)
					local okA, ArmorService = pcall(function()
						return require(script.Parent:WaitForChild("ArmorService"))
					end)
					if okA and ArmorService then
						ArmorService.GrantUnlock(plr, "Armor_05_InquisidorVoto")
					end
				end
			end
			EnemyRewardService.DistributeDeathRewards(rig.Model, "MinijefeSalaLlave", FIXED_LEVEL, MAX_HP, nil)

			broadcastMiniBossHUD({
				Visible = true,
				Name = MINIBOSS_NAME,
				Health = 0,
				MaxHealth = MAX_HP,
				Phase = 1,
				Defeated = true,
			}, rig.ArenaZone)

			task.delay(3.0, function()
				broadcastMiniBossHUD({ Visible = false }, rig.ArenaZone)
				if rig.Model.Parent then rig.Model:Destroy() end
				activeMiniBoss = nil
			end)

			-- Respawn largo de Minijefe (120–180s) siempre en Nivel 22 fijo
			local respawnSec = math.random(MB_STATS.Profile.RespawnMin, MB_STATS.Profile.RespawnMax)
			task.delay(respawnSec, function()
				spawnMiniBoss()
			end)
		end
	end)

	activeMiniBoss = rig
	print(string.format("[MiniBossService] %s en espera Idle dentro de BossArenaZone (Nvl %d fijo | %d HP | DMG %d).", MINIBOSS_NAME, FIXED_LEVEL, MAX_HP, BASE_DMG))
end

local function resetMiniBossToIdle(mb: MiniBossRig)
	mbAdaptiveTracker = BossAdaptiveAI.NewTracker()
	mb.State = "Idle"
	mb.Attack = "None"
	mb.Humanoid.MaxHealth = MAX_HP
	mb.Humanoid.Health = MAX_HP
	mb.Model:SetAttribute("Invulnerable", true)
	mb.Root.Anchored = true
	mb.Model:PivotTo(mb.HomeCF)
	if mb.OverheadBar then
		mb.OverheadBar.Enabled = false
	end
	broadcastMiniBossHUD({ Visible = false }, mb.ArenaZone)
end

local function stepMiniBoss(dt: number)
	local mb = activeMiniBoss
	if not mb or mb.Dead or not mb.Model.Parent then
		return
	end

	local now = os.clock()
	local alpha = math.clamp(dt * 11, 0.08, 0.4)
	local j = mb.Joints

	-- ESTADO IDLE: Dormida/observando sin barra de vida ni ataques hasta que el jugador entre físicamente a BossArenaZone
	if mb.State == "Idle" then
		local sway = math.sin(now * 2.1)
		lerpJoint(j.LowerTorso, CFrame.identity, alpha)
		lerpJoint(j.UpperTorso, CFrame.Angles(math.rad(6) + sway * 0.04, 0, 0), alpha)
		lerpJoint(j.LeftUpperArm, CFrame.Angles(math.rad(14), 0, math.rad(-10)), alpha)
		lerpJoint(j.RightUpperArm, CFrame.Angles(math.rad(14), 0, math.rad(10)), alpha)
		lerpJoint(j.MidArm_L, CFrame.Angles(math.rad(22) + sway * 0.08, 0, 0), alpha)
		lerpJoint(j.MidArm_R, CFrame.Angles(math.rad(22) - sway * 0.08, 0, 0), alpha)
		lerpJoint(j.Tail_1, CFrame.Angles(0, sway * 0.22, 0), alpha)
		lerpJoint(j.Tail_2, CFrame.Angles(0, math.sin(now * 2.1 - 0.7) * 0.28, 0), alpha)
		lerpJoint(j.Tail_3, CFrame.Angles(0, math.sin(now * 2.1 - 1.4) * 0.35, 0), alpha)

		local plr, pRoot = findPlayerInArenaZone(mb.ArenaZone, mb.Chamber)
		if plr and pRoot then
			mb.State = "Intro"
			mb.IntroStart = now
			local flatLook = Vector3.new(pRoot.Position.X, mb.Root.Position.Y, pRoot.Position.Z)
			mb.Root.CFrame = CFrame.lookAt(mb.Root.Position, flatLook)
			if mb.OverheadBar then
				mb.OverheadBar.Enabled = true
			end
			playRoarSound(mb.Root, 1.15, 1.35)
			Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "GroundWave", Position = mb.Root.Position - Vector3.new(0, 4.0, 0), Radius = 14, Theme = "MiniBoss" })
			broadcastMiniBossHUD({
				Visible = true,
				Name = MINIBOSS_NAME,
				Health = math.floor(mb.Humanoid.Health),
				MaxHealth = MAX_HP,
				Phase = 1,
			}, mb.ArenaZone)
		end
		return
	end

	-- ESTADO INTRO: Animación/rugido de entrada obligatorio de 1.3s antes de comenzar a pelear
	if mb.State == "Intro" then
		local t = math.clamp((now - mb.IntroStart) / INTRO_DURATION, 0, 1)
		local roarPulse = math.sin(t * math.pi)
		lerpJoint(j.UpperTorso, CFrame.Angles(math.rad(-22 * roarPulse), 0, 0), 0.25)
		lerpJoint(j.LeftUpperArm, CFrame.Angles(math.rad(130 * roarPulse), 0, math.rad(-35 * roarPulse)), 0.25)
		lerpJoint(j.RightUpperArm, CFrame.Angles(math.rad(130 * roarPulse), 0, math.rad(35 * roarPulse)), 0.25)
		lerpJoint(j.MidArm_L, CFrame.Angles(math.rad(95 * roarPulse), 0, math.rad(-25 * roarPulse)), 0.25)
		lerpJoint(j.MidArm_R, CFrame.Angles(math.rad(95 * roarPulse), 0, math.rad(25 * roarPulse)), 0.25)
		lerpJoint(j.Tail_1, CFrame.Angles(math.rad(-20 * roarPulse), math.sin(now * 14) * 0.4, 0), 0.3)

		if t >= 1 then
			mb.State = "Combat"
			mb.Model:SetAttribute("Invulnerable", false)
			mb.Root.Anchored = false
			pcall(function() mb.Root:SetNetworkOwner(nil) end)
			mb.NextAttackTime = now + 0.65
		end
		return
	end

	-- ESTADO COMBAT: Solo persigue/ataca jugadores que estén dentro de BossArenaZone
	if mb.Root.Anchored then
		mb.Root.Anchored = false
	end
	mb.Humanoid.WalkSpeed = WALK_SPEED

	local plr, pRoot = findPlayerInArenaZone(mb.ArenaZone, mb.Chamber)
	if not plr or not pRoot then
		resetMiniBossToIdle(mb)
		return
	end

	local stunUntil = mb.Model:GetAttribute("StunUntil")
	if type(stunUntil) == "number" and now < stunUntil then
		mb.Humanoid:MoveTo(mb.Root.Position)
		return
	end

	local distToPlayer = (pRoot.Position - mb.Root.Position).Magnitude
	local playersInRoom = 0
	for _, p in ipairs(Players:GetPlayers()) do
		local ch = p.Character
		local h = ch and ch:FindFirstChildOfClass("Humanoid")
		local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if h and r and h.Health > 0 and isPointInZone(r.Position, mb.ArenaZone) then
			playersInRoom += 1
		end
	end
	BossAdaptiveAI.ApplyMultiplayerScaling(mbAdaptiveTracker, mb.Model, mb.Humanoid, MAX_HP, playersInRoom)
	local isRage = (mb.Humanoid.MaxHealth > 0 and (mb.Humanoid.Health / mb.Humanoid.MaxHealth) < 0.50)
	local isKiting, kiteSpeedMult = BossAdaptiveAI.UpdateKiting(mbAdaptiveTracker, distToPlayer, dt)
	mb.Humanoid.WalkSpeed = WALK_SPEED * (if isRage then 1.15 else 1.0) * kiteSpeedMult

	if mb.Attack ~= "None" and (now - mb.AttackStart) >= mb.AttackDuration then
		mb.Attack = "None"
	end

	if mb.Attack == "None" then
		-- Parada en 9.0 studs (estrictamente menor que AttackRange = 11.5 studs)
		if distToPlayer > 9.0 then
			mb.Humanoid:MoveTo(pRoot.Position)
		else
			mb.Humanoid:MoveTo(mb.Root.Position)
		end
		if now >= mb.NextAttackTime then
			local decision = BossAdaptiveAI.EvaluateAttack(mb.Model, isRage)
			mb.AttackStart = now
			local flatLook = Vector3.new(pRoot.Position.X, mb.Root.Position.Y, pRoot.Position.Z)
			mb.Root.CFrame = CFrame.lookAt(mb.Root.Position, flatLook)

			if decision.ForceUnblockable then
				mb.Attack = "AbyssWhip"
				mb.AttackDuration = 1.50
				pcall(castAbyssWhip, mb)
			elseif isKiting and distToPlayer > 18.0 then
				mb.Attack = "CrimsonDarts"
				mb.AttackDuration = 1.15
				pcall(function()
					Remotes.Get("EnemyVFX"):FireAllClients({
						Kind = "Telegraph",
						Position = mb.Root.Position + Vector3.new(0, 4.4, 0),
						Theme = "MiniBoss",
						AttackKind = "Heavy",
						Duration = 0.45,
					})
				end)
				task.delay(0.45, function()
					if activeMiniBoss and not activeMiniBoss.Dead and activeMiniBoss.State == "Combat" and pRoot.Parent then
						pcall(castCrimsonDarts, mb, pRoot)
					end
				end)
			elseif distToPlayer <= 12.0 then
				if math.random() < 0.58 then
					mb.Attack = "ClawFlurry"
					mb.AttackDuration = 1.45
					local windupDur = math.max(0.35, 0.48 + decision.WindupDelta)
					-- FASE 1: Windup obligatorio con Diamante Amarillo/Blanco Parryable protegido por pcall
					pcall(function()
						Remotes.Get("EnemyVFX"):FireAllClients({
							Kind = "Telegraph",
							Position = mb.Root.Position + Vector3.new(0, 4.4, 0),
							Theme = "MiniBoss",
							AttackKind = "Parryable",
							Duration = windupDur,
						})
					end)
					-- FASE 2: 3 zarpazos alternando los 4 brazos tras el windup
					for hitIdx = 1, 3 do
						task.delay(windupDur + 0.24 * (hitIdx - 1), function()
							if not activeMiniBoss or activeMiniBoss.Dead or activeMiniBoss.State ~= "Combat" then return end
							local st = activeMiniBoss.Model:GetAttribute("StunUntil")
							if type(st) == "number" and os.clock() < st then
								warn("[CombatDiag] ClawFlurry de La Tunda cancelado — Aturdida")
								return
							end
							local claw = mb.ClawParts[((hitIdx - 1) % math.max(1, #mb.ClawParts)) + 1]
							if claw then
								pcall(function()
									Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SwingTrail", Part = claw, Theme = "MiniBoss", Duration = 0.25 })
								end)
							end
							pcall(function()
								Remotes.Get("EnemyVFX"):FireAllClients({
									Kind = "SlashArc",
									CFrame = mb.Root.CFrame,
									Style = if hitIdx % 2 == 1 then "HorizontalRL" else "HorizontalLR",
									Theme = "MiniBoss",
									Scale = 1.25,
								})
							end)
							if pRoot.Parent and isPointInZone(pRoot.Position, mb.ArenaZone) then
								local curD = (pRoot.Position - mb.Root.Position).Magnitude
								if curD <= 12.5 then
									CombatService.ResolveIncomingEnemyHit(plr, mb.Model, math.floor(BASE_DMG * 0.68 + 0.5), false)
								elseif hitIdx == 1 then
									warn(string.format("[CombatDiag] ClawFlurry de La Tunda cancelado — Fuera de rango (%.1f > 12.5)", curD))
								end
							end
						end)
					end
				else
					mb.Attack = "AbyssWhip"
					mb.AttackDuration = 1.50
					pcall(castAbyssWhip, mb)
				end
			elseif distToPlayer <= 19.5 then
				mb.Attack = "AbyssWhip"
				mb.AttackDuration = 1.50
				pcall(castAbyssWhip, mb)
			else
				mb.Attack = "CrimsonDarts"
				mb.AttackDuration = 1.15
				pcall(function()
					Remotes.Get("EnemyVFX"):FireAllClients({
						Kind = "Telegraph",
						Position = mb.Root.Position + Vector3.new(0, 4.4, 0),
						Theme = "MiniBoss",
						AttackKind = "Parryable",
						Duration = 0.50,
					})
				end)
				task.delay(0.50, function()
					if activeMiniBoss and not activeMiniBoss.Dead and activeMiniBoss.State == "Combat" and pRoot.Parent then
						pcall(castCrimsonDarts, mb, pRoot)
					end
				end)
			end
			-- FASE 3: Recuperación clara (-22% en Fase II)
			mb.NextAttackTime = now + mb.AttackDuration + (0.85 * decision.CooldownMult)
			if decision.ShouldChainRedFollowup then
				mb.NextAttackTime = now + mb.AttackDuration + 0.35
			end
		end
	end

	-- Animaciones procedurales de los 4 brazos + cola articulada de 3 segmentos
	local speed = (mb.Root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
	local walk = math.sin(now * 7.2) * math.clamp(speed / WALK_SPEED, 0, 1)
	lerpJoint(j.LeftUpperLeg, CFrame.Angles(walk * 0.55, 0, 0), alpha)
	lerpJoint(j.RightUpperLeg, CFrame.Angles(-walk * 0.55, 0, 0), alpha)

	if mb.Attack == "AbyssWhip" then
		local t = math.clamp((now - mb.AttackStart) / mb.AttackDuration, 0, 1)
		local sweep = if t < 0.48 then math.rad(-95 * (t / 0.48)) else math.rad(-95 + 210 * ((t - 0.48) / 0.52))
		lerpJoint(j.LowerTorso, CFrame.Angles(math.rad(16), sweep * 0.4, 0), 0.38)
		lerpJoint(j.Tail_1, CFrame.Angles(math.rad(12), sweep * 0.85, 0), 0.45)
		lerpJoint(j.Tail_2, CFrame.Angles(0, sweep * 0.65, 0), 0.45)
		lerpJoint(j.Tail_3, CFrame.Angles(0, sweep * 0.55, 0), 0.45)
	elseif mb.Attack == "ClawFlurry" then
		local s = math.sin((now - mb.AttackStart) * 20)
		lerpJoint(j.UpperTorso, CFrame.Angles(math.rad(14), s * 0.35, 0), 0.4)
		lerpJoint(j.LeftUpperArm, CFrame.Angles(math.rad(65) + s * 0.7, 0, math.rad(-15)), 0.45)
		lerpJoint(j.RightUpperArm, CFrame.Angles(math.rad(65) - s * 0.7, 0, math.rad(15)), 0.45)
		lerpJoint(j.MidArm_L, CFrame.Angles(math.rad(55) - s * 0.6, 0, 0), 0.45)
		lerpJoint(j.MidArm_R, CFrame.Angles(math.rad(55) + s * 0.6, 0, 0), 0.45)
	elseif mb.Attack == "CrimsonDarts" then
		lerpJoint(j.LeftUpperArm, CFrame.Angles(math.rad(125), 0, math.rad(-20)), 0.35)
		lerpJoint(j.RightUpperArm, CFrame.Angles(math.rad(125), 0, math.rad(20)), 0.35)
	else
		local sway = math.sin(now * 2.8)
		lerpJoint(j.LowerTorso, CFrame.identity, alpha)
		lerpJoint(j.UpperTorso, CFrame.Angles(math.rad(6), 0, 0), alpha)
		lerpJoint(j.LeftUpperArm, CFrame.Angles(math.rad(14) + walk * 0.3, 0, math.rad(-10)), alpha)
		lerpJoint(j.RightUpperArm, CFrame.Angles(math.rad(14) - walk * 0.3, 0, math.rad(10)), alpha)
		lerpJoint(j.MidArm_L, CFrame.Angles(math.rad(20) + sway * 0.1, 0, 0), alpha)
		lerpJoint(j.MidArm_R, CFrame.Angles(math.rad(20) - sway * 0.1, 0, 0), alpha)
		-- Movimiento sinusoidal natural de la cola de 3 segmentos
		lerpJoint(j.Tail_1, CFrame.Angles(0, sway * 0.25, 0), alpha)
		lerpJoint(j.Tail_2, CFrame.Angles(0, math.sin(now * 2.8 - 0.7) * 0.32, 0), alpha)
		lerpJoint(j.Tail_3, CFrame.Angles(0, math.sin(now * 2.8 - 1.4) * 0.40, 0), alpha)
	end
end

function MiniBossService.Init()
	task.defer(function()
		spawnMiniBoss()
		if not hbConn then
			hbConn = RunService.Heartbeat:Connect(stepMiniBoss)
		end
	end)
end

return MiniBossService
