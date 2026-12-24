--!strict
-- BossService.luau — Jefe Final de las Catacumbas: EL ARCONTE DEL ABISMO (3,000 HP, 2 Fases, 6 Brazos Motor6D)
-- Estado inicial sentado sobre BossArena_Throne -> Despertar (1.8s) a <38 studs -> Combate con Espada + Poderes -> Reset / Victoria.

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

local BossService = {}
local adaptiveTracker = BossAdaptiveAI.NewTracker()

local BOSS_STATS = CombatBalanceConfig.ComputeEnemyStats("JefeCatacumbas", 25)
local BOSS_NAME = BOSS_STATS.Profile.DisplayName
local FIXED_LEVEL = BOSS_STATS.Level
local MAX_HP = BOSS_STATS.MaxHP
local PHASE2_HP = math.floor(MAX_HP * (BOSS_STATS.Profile.RageThreshold or 0.50))
local BASE_DMG = BOSS_STATS.Damage
local INTRO_DURATION = 1.3
local ARENA_LEASH_RADIUS = 135
local BOSS_TARGET_HEIGHT = 18.5 -- 5.40 m colosal (~3.4x jugador, encaja exacto en asiento BossArena_Throne3)
local COIN_REWARD = BOSS_STATS.Coins
local WALK_SPEED_P1 = BOSS_STATS.Profile.WalkSpeed
local WALK_SPEED_P2 = BOSS_STATS.Profile.ChaseSpeed

type BossState = "Seated" | "Waking" | "Combat" | "Dead"
type AttackKind = "None" | "ColossalSweep" | "VerticalSlam" | "AbyssPillars" | "ArcaneProjectiles" | "ColossalCombo" | "RangedPunish"

type JointEntry = {
	Motor: Motor6D,
	BaseC0: CFrame,
	Cur: CFrame,
}

type BossRig = {
	Model: Model,
	Root: BasePart,
	Humanoid: Humanoid,
	OverheadBar: BillboardGui?,
	ArenaZone: BasePart,
	HaloLight: PointLight?,
	ArcaneLights: { PointLight },
	Joints: { [string]: JointEntry },
	ThroneSeatCF: CFrame,
	CombatStartCF: CFrame,
	FloorY: number,
	State: BossState,
	Phase: number,
	Attack: AttackKind,
	AttackStart: number,
	AttackDuration: number,
	NextAttackTime: number,
	WakeStart: number,
	DeathStart: number,
	LastTarget: Player?,
}

local activeBoss: BossRig? = nil
local heartbeatConn: RBXScriptConnection? = nil

local function resolvePart(root: Instance, name: string): BasePart?
	local f = root:FindFirstChild(name, true)
	if not f then
		return nil
	end
	if f:IsA("BasePart") then
		return f
	end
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

local function ensureBossArenaZone(cc: Instance, bfloor: BasePart?, combatStartPos: Vector3, floorY: number): BasePart
	local existing = cc:FindFirstChild("BossArenaZone")
	if existing and existing:IsA("BasePart") then
		return existing
	end
	local zone = Instance.new("Part")
	zone.Name = "BossArenaZone"
	zone.Anchored = true
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	zone.Transparency = 1
	zone.CastShadow = false
	if bfloor then
		-- Recorte interior de 10 studs en los bordes para que NUNCA se active desde afuera del arco o galería del riachuelo
		local szX = math.max(30, bfloor.Size.X - 10)
		local szZ = math.max(30, bfloor.Size.Z - 14)
		zone.Size = Vector3.new(szX, 46, szZ)
		zone.CFrame = CFrame.new(bfloor.Position.X, floorY + 23, bfloor.Position.Z + 2)
	else
		zone.Size = Vector3.new(72, 46, 72)
		zone.CFrame = CFrame.new(combatStartPos.X, floorY + 23, combatStartPos.Z + 4)
	end
	zone.Parent = cc
	return zone
end

local function broadcastHUD(payload: { [string]: any }, zone: BasePart)
	local ev = Remotes.Get("BossHUDUpdate")
	for _, plr in ipairs(Players:GetPlayers()) do
		local ch = plr.Character
		local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if r and isPointInZone(r.Position, zone) then
			ev:FireClient(plr, payload)
		elseif payload.Visible == false and r and (r.Position - zone.Position).Magnitude <= ARENA_LEASH_RADIUS + 40 then
			ev:FireClient(plr, payload)
		end
	end
end

local function findPlayerInArenaZone(zone: BasePart, refOrigin: Vector3): (Player?, BasePart?, number)
	local bestPlr: Player? = nil
	local bestRoot: BasePart? = nil
	local bestDist = math.huge
	for _, plr in ipairs(Players:GetPlayers()) do
		local ch = plr.Character
		if (plr:GetAttribute("DevNoAggro") == true or (ch and ch:GetAttribute("DevNoAggro") == true))
			and plr:GetAttribute("DevForceBossAggro") ~= true
		then
			continue
		end
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hum and r and hum.Health > 0 and isPointInZone(r.Position, zone) then
			local d = (r.Position - refOrigin).Magnitude
			if d < bestDist then
				bestDist = d
				bestPlr = plr
				bestRoot = r
			end
		end
	end
	return bestPlr, bestRoot, bestDist
end

local function spawnBurstFX(pos: Vector3, colA: Color3, colB: Color3, count: number, speed: number, size: number)
	local p = Instance.new("Part")
	p.Size = Vector3.new(0.5, 0.5, 0.5)
	p.CFrame = CFrame.new(pos)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.Transparency = 1
	p.Parent = Workspace

	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(colA, colB)
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(0.45, 0.95)
	pe.Speed = NumberRange.new(speed * 0.5, speed)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.LightEmission = 0.9
	pe.Rate = 0
	pe.Parent = p
	pe:Emit(count)
	Debris:AddItem(p, 1.3)
end

local function playRoarSound(host: BasePart, pitch: number, vol: number)
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://9114221580"
	s.PlaybackSpeed = pitch
	s.Volume = vol
	s.RollOffMaxDistance = 160
	s.Parent = host
	s:Play()
	Debris:AddItem(s, 3.0)
end

-- ============================================================================
-- PODERES MÁGICOS DEL ARCONTE
-- ============================================================================

local function castAbyssPillars(boss: BossRig, targetRoot: BasePart)
	local centerPos = Vector3.new(targetRoot.Position.X, boss.FloorY + 0.15, targetRoot.Position.Z)
	local offsets = {
		Vector3.new(0, 0, 0),
		Vector3.new(14, 0, 9),
		Vector3.new(-13, 0, -10),
	}

	Remotes.Get("EnemyVFX"):FireAllClients({
		Kind = "Telegraph",
		Position = boss.Root.Position + Vector3.new(0, 9.5, 0),
		Theme = "Iwia",
		AttackKind = "Heavy",
		Duration = 1.05,
	})

	for _, off in ipairs(offsets) do
		local spot = centerPos + off
		-- Círculo rojo translúcido en el suelo llenándose durante el windup (1.1 s) — IMBLOQUEABLE (requiere Dash)
		Remotes.Get("EnemyVFX"):FireAllClients({
			Kind = "GroundTelegraph",
			Position = spot,
			Radius = 8.5,
			Duration = 1.10,
		})
		local ring = Instance.new("Part")
		ring.Name = "AbyssPillarTelegraph"
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(0.45, 16.0, 16.0)
		ring.CFrame = CFrame.new(spot) * CFrame.Angles(0, 0, math.rad(90))
		ring.Color = Color3.fromRGB(235, 35, 35)
		ring.Material = Enum.Material.Neon
		ring.Transparency = 0.55
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.Parent = Workspace

		TweenService:Create(ring, TweenInfo.new(1.05, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
			Transparency = 0.12,
			Color = Color3.fromRGB(255, 75, 35),
		}):Play()

		task.delay(1.10, function()
			if ring.Parent then
				ring:Destroy()
			end
			if not activeBoss or activeBoss.State ~= "Combat" then
				return
			end

			-- Columna vertical colosal de energía dorada/oscura
			local pillar = Instance.new("Part")
			pillar.Name = "AbyssPillarBlast"
			pillar.Shape = Enum.PartType.Cylinder
			pillar.Size = Vector3.new(44, 15.0, 15.0)
			pillar.CFrame = CFrame.new(spot + Vector3.new(0, 22, 0)) * CFrame.Angles(0, 0, math.rad(90))
			pillar.Color = Color3.fromRGB(255, 188, 56)
			pillar.Material = Enum.Material.Neon
			pillar.Transparency = 0.15
			pillar.Anchored = true
			pillar.CanCollide = false
			pillar.CanQuery = false
			pillar.Parent = Workspace

			local pl = Instance.new("PointLight")
			pl.Color = Color3.fromRGB(255, 175, 45)
			pl.Brightness = 4.5
			pl.Range = 34
			pl.Parent = pillar

			spawnBurstFX(spot + Vector3.new(0, 2.5, 0), Color3.fromRGB(255, 195, 65), Color3.fromRGB(35, 15, 40), 32, 26, 1.8)

			-- Daño IMBLOQUEABLE a jugadores dentro del radio (8.5 studs) dentro de BossArenaZone
			for _, plr in ipairs(Players:GetPlayers()) do
				local ch = plr.Character
				local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
				if r and isPointInZone(r.Position, boss.ArenaZone) then
					local flatDist = ((r.Position - spot) * Vector3.new(1, 0, 1)).Magnitude
					if flatDist <= 8.5 then
						CombatService.ResolveIncomingEnemyHit(plr, boss.Model, math.floor(BASE_DMG * 1.15 + 0.5), true)
					end
				end
			end

			TweenService:Create(pillar, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Transparency = 1,
				Size = Vector3.new(48, 19, 19),
			}):Play()
			Debris:AddItem(pillar, 0.5)
		end)
	end
end

local function castArcaneProjectiles(boss: BossRig, targetRoot: BasePart)
	local startPos = boss.Root.Position + Vector3.new(0, 6.5, 0)
	local toTarget = (targetRoot.Position - startPos) * Vector3.new(1, 0, 1)
	local baseDir = if toTarget.Magnitude > 0.1 then toTarget.Unit else boss.Root.CFrame.LookVector

	local angles = { -16, 0, 16 }
	for _, deg in ipairs(angles) do
		local dir = (CFrame.Angles(0, math.rad(deg), 0):VectorToWorldSpace(baseDir)).Unit
		local orb = Instance.new("Part")
		orb.Name = "ArcaneOrb"
		orb.Shape = Enum.PartType.Ball
		orb.Size = Vector3.new(3.8, 3.8, 3.8)
		orb.CFrame = CFrame.new(startPos + dir * 6.0)
		orb.Color = Color3.fromRGB(255, 185, 55)
		orb.Material = Enum.Material.Neon
		orb.Anchored = true
		orb.CanCollide = false
		orb.CanQuery = false
		orb.Parent = Workspace

		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 175, 45)
		pl.Brightness = 3.0
		pl.Range = 22
		pl.Parent = orb

		task.spawn(function()
			local t0 = os.clock()
			local speed = 62
			local hitDone = false
			while orb.Parent and (os.clock() - t0) < 2.6 and not hitDone do
				local dt = RunService.Heartbeat:Wait()
				local prevPos = orb.Position
				local nextPos = prevPos + dir * (speed * dt)
				if not CombatService.HasLineOfSight(prevPos, nextPos, { boss.Model, orb }) then
					break
				end
				orb.CFrame = orb.CFrame + dir * (speed * dt)
				for _, plr in ipairs(Players:GetPlayers()) do
					local ch = plr.Character
					local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
					if r and isPointInZone(r.Position, boss.ArenaZone) and (r.Position - orb.Position).Magnitude <= 5.0 then
						CombatService.ResolveIncomingEnemyHit(plr, boss.Model, math.floor(BASE_DMG * 0.78 + 0.5), false)
						spawnBurstFX(orb.Position, Color3.fromRGB(255, 200, 75), Color3.fromRGB(45, 20, 50), 22, 20, 1.1)
						hitDone = true
						break
					end
				end
			end
			if orb.Parent then
				orb:Destroy()
			end
		end)
	end
end

local function spawnGroundSlamWave(boss: BossRig)
	local origin = Vector3.new(boss.Root.Position.X, boss.FloorY + 0.25, boss.Root.Position.Z)
		+ boss.Root.CFrame.LookVector * 8.5

	local wave = Instance.new("Part")
	wave.Name = "ArchonSlamWave"
	wave.Shape = Enum.PartType.Cylinder
	wave.Size = Vector3.new(0.7, 7, 7)
	wave.CFrame = CFrame.new(origin) * CFrame.Angles(0, 0, math.rad(90))
	wave.Color = Color3.fromRGB(255, 185, 55)
	wave.Material = Enum.Material.Neon
	wave.Transparency = 0.25
	wave.Anchored = true
	wave.CanCollide = false
	wave.CanQuery = false
	wave.Parent = Workspace

	TweenService:Create(wave, TweenInfo.new(0.48, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.35, 48, 48),
		Transparency = 1,
	}):Play()
	Debris:AddItem(wave, 0.55)
	spawnBurstFX(origin + Vector3.new(0, 1.5, 0), Color3.fromRGB(255, 195, 70), Color3.fromRGB(65, 55, 50), 42, 30, 1.8)

	for _, plr in ipairs(Players:GetPlayers()) do
		local ch = plr.Character
		local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if r and isPointInZone(r.Position, boss.ArenaZone) and ((r.Position - origin) * Vector3.new(1, 0, 1)).Magnitude <= 24.0 then
			-- Aplastamiento Vertical = Ataque Pesado Rojo IMBLOQUEABLE (requiere Dash con i-frames)
			CombatService.ResolveIncomingEnemyHit(plr, boss.Model, math.floor(BASE_DMG * 1.28 + 0.5), true)
		end
	end
end

-- ============================================================================
-- CONSTRUCCIÓN Y RIG MOTOR6D DEL ARCONTE (6 BRAZOS + AUREOLA + PIERNAS)
-- ============================================================================

local function buildFallbackArchon(pos: Vector3): Model
	local m = Instance.new("Model")
	m.Name = "Catacombs_FinalBoss"
	local function mk(n: string, sz: Vector3, offset: Vector3, col: Color3, mat: Enum.Material)
		local p = Instance.new("Part")
		p.Name = n
		p.Size = sz
		p.CFrame = CFrame.new(pos + offset)
		p.Color = col
		p.Material = mat
		p.Parent = m
		return p
	end
	mk("LowerTorso", Vector3.new(3.2, 2.8, 2.2), Vector3.new(0, 6.8, 0), Color3.fromRGB(26, 24, 30), Enum.Material.Slate)
	mk("UpperTorso", Vector3.new(4.2, 3.8, 2.4), Vector3.new(0, 9.8, 0), Color3.fromRGB(110, 112, 108), Enum.Material.Slate)
	mk("Head", Vector3.new(1.8, 2.2, 1.8), Vector3.new(0, 12.8, 0), Color3.fromRGB(115, 118, 114), Enum.Material.Slate)
	mk("GoldenHalo", Vector3.new(3.8, 3.8, 0.35), Vector3.new(0, 13.4, 0.8), Color3.fromRGB(255, 184, 48), Enum.Material.Neon)
	mk("LeftUpperArm", Vector3.new(1.2, 3.2, 1.2), Vector3.new(-2.8, 9.8, 0), Color3.fromRGB(108, 110, 106), Enum.Material.Slate)
	mk("LeftLowerArm", Vector3.new(1.0, 3.0, 1.0), Vector3.new(-3.2, 6.8, 0), Color3.fromRGB(108, 110, 106), Enum.Material.Slate)
	mk("RightUpperArm", Vector3.new(1.2, 3.2, 1.2), Vector3.new(2.8, 9.8, 0), Color3.fromRGB(108, 110, 106), Enum.Material.Slate)
	mk("RightLowerArm", Vector3.new(1.0, 3.0, 1.0), Vector3.new(3.2, 6.8, 0), Color3.fromRGB(108, 110, 106), Enum.Material.Slate)
	mk("PrayerArm_L", Vector3.new(0.8, 2.6, 0.8), Vector3.new(-1.0, 9.2, -1.3), Color3.fromRGB(108, 110, 106), Enum.Material.Slate)
	mk("PrayerArm_R", Vector3.new(0.8, 2.6, 0.8), Vector3.new(1.0, 9.2, -1.3), Color3.fromRGB(108, 110, 106), Enum.Material.Slate)
	mk("ArcaneArm_L", Vector3.new(0.9, 4.2, 0.9), Vector3.new(-2.6, 12.8, 1.0), Color3.fromRGB(52, 54, 62), Enum.Material.Slate)
	mk("ArcaneArm_R", Vector3.new(0.9, 4.2, 0.9), Vector3.new(2.6, 12.8, 1.0), Color3.fromRGB(52, 54, 62), Enum.Material.Slate)
	mk("LeftUpperLeg", Vector3.new(1.3, 3.2, 1.3), Vector3.new(-1.1, 4.4, 0), Color3.fromRGB(28, 28, 34), Enum.Material.Metal)
	mk("LeftLowerLeg", Vector3.new(1.1, 3.2, 1.1), Vector3.new(-1.1, 1.6, 0), Color3.fromRGB(28, 28, 34), Enum.Material.Metal)
	mk("RightUpperLeg", Vector3.new(1.3, 3.2, 1.3), Vector3.new(1.1, 4.4, 0), Color3.fromRGB(28, 28, 34), Enum.Material.Metal)
	mk("RightLowerLeg", Vector3.new(1.1, 3.2, 1.1), Vector3.new(1.1, 1.6, 0), Color3.fromRGB(28, 28, 34), Enum.Material.Metal)
	return m
end

local function spawnArchonBoss()
	local cc = Workspace:FindFirstChild("CatacombsChamber")
	if not cc then
		warn("[BossService] No se encontró Workspace.CatacombsChamber; Jefe Final en espera.")
		return
	end

	local old = cc:FindFirstChild("IwiaFinalBoss") or cc:FindFirstChild("ArchonFinalBoss")
	if old then
		old:Destroy()
	end

	local throneDais = cc:FindFirstChild("BossArena_Throne", true) :: BasePart?
	local throneSeat = cc:FindFirstChild("BossArena_Throne3", true) :: BasePart?
	local bsp = cc:FindFirstChild("BossSpawnPoint", true) :: BasePart?
	local bfloor = cc:FindFirstChild("BossArena_Floor", true) :: BasePart?

	local floorY = if bfloor then (bfloor.Position.Y + bfloor.Size.Y * 0.5) else 120.0
	local daisTopY = if throneDais then (throneDais.Position.Y + throneDais.Size.Y * 0.5) else (floorY + 3.7)
	local seatPos = Vector3.new(6000, daisTopY + 8.4, 474.5)
	if throneSeat then
		seatPos = Vector3.new(throneSeat.Position.X, throneSeat.Position.Y + throneSeat.Size.Y * 0.5, throneSeat.Position.Z)
	end

	local combatStartPos = if bsp then Vector3.new(bsp.Position.X, floorY, bsp.Position.Z) else Vector3.new(6000, floorY, 444.7)
	local arenaZone = ensureBossArenaZone(cc, bfloor, combatStartPos, floorY)
	local lookDir = (combatStartPos - seatPos) * Vector3.new(1, 0, 1)
	lookDir = if lookDir.Magnitude > 0.1 then lookDir.Unit else Vector3.new(0, 0, -1)

	-- Caderas apoyadas exactas sobre BossArena_Throne3 (Y = 132.1) con pies sobre la tarima (Y = 123.7)
	local throneSeatCF = CFrame.lookAt(seatPos + Vector3.new(0, 0.3, 0), seatPos + Vector3.new(0, 0.3, 0) + lookDir)
	local combatStartCF = CFrame.lookAt(combatStartPos + Vector3.new(0, BOSS_TARGET_HEIGHT * 0.45, 0), combatStartPos + Vector3.new(0, BOSS_TARGET_HEIGHT * 0.45, 0) + lookDir)

	local boss = Instance.new("Model")
	boss.Name = "IwiaFinalBoss"
	boss:SetAttribute("IsEnemy", true)
	boss:SetAttribute("IsBoss", true)
	boss:SetAttribute("Invulnerable", true)
	boss:SetAttribute("CoinReward", COIN_REWARD)
	boss.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local enemiesFolder = assets and assets:FindFirstChild("Enemies")
	local template = enemiesFolder
		and (enemiesFolder:FindFirstChild("Iwia") or enemiesFolder:FindFirstChild("Catacombs_FinalBoss"))

	local visual: Model
	if template and template:IsA("Model") then
		visual = template:Clone()
	else
		visual = buildFallbackArchon(combatStartPos)
	end
	visual.Name = "VisualBody"
	visual.Parent = boss
	visual.PrimaryPart = nil

	-- Escalar a 15.5 studs colosales en ejes del mundo
	local _, rawSize = visual:GetBoundingBox()
	if rawSize.Y > 0.1 and rawSize.Y < 10.0 then
		visual:ScaleTo(BOSS_TARGET_HEIGHT / rawSize.Y)
	end

	-- Posicionar inicialmente de pie en combatStartPos para construir Motor6D exactos
	local vCF, vSize = visual:GetBoundingBox()
	local targetOrigin = CFrame.lookAt(combatStartPos, combatStartPos + lookDir)
	local shift = targetOrigin.Position - Vector3.new(vCF.Position.X, vCF.Position.Y - vSize.Y * 0.5, vCF.Position.Z)
	for _, d in ipairs(visual:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CFrame = d.CFrame + shift
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = true
			d.Massless = true
		end
	end

	local finalCF, finalSize = visual:GetBoundingBox()
	local rootHeight = 6.4
	local rootCenterY = floorY + finalSize.Y * 0.45
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(5.8, rootHeight, 4.2)
	root.CFrame = CFrame.lookAt(
		Vector3.new(finalCF.Position.X, rootCenterY, finalCF.Position.Z),
		Vector3.new(finalCF.Position.X, rootCenterY, finalCF.Position.Z) + lookDir
	)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = true
	root.CanQuery = true
	root.Parent = boss
	boss.PrimaryPart = root

	-- Rig Motor6D para los 6 brazos + aureola + torso + piernas
	local joints: { [string]: JointEntry } = {}
	local rigged: { [BasePart]: boolean } = { [root] = true }

	local lowerTorso = resolvePart(visual, "LowerTorso")
	local upperTorso = resolvePart(visual, "UpperTorso")
	local head = resolvePart(visual, "Head")
	local halo = resolvePart(visual, "GoldenHalo")
	local lUA = resolvePart(visual, "LeftUpperArm")
	local lLA = resolvePart(visual, "LeftLowerArm")
	local rUA = resolvePart(visual, "RightUpperArm")
	local rLA = resolvePart(visual, "RightLowerArm")
	local rSword = resolvePart(visual, "RightHand_SwordAttachment")
	local pArmL = resolvePart(visual, "PrayerArm_L")
	local pArmR = resolvePart(visual, "PrayerArm_R")
	local aArmL = resolvePart(visual, "ArcaneArm_L")
	local aArmR = resolvePart(visual, "ArcaneArm_R")
	local lUL = resolvePart(visual, "LeftUpperLeg")
	local lLL = resolvePart(visual, "LeftLowerLeg")
	local rUL = resolvePart(visual, "RightUpperLeg")
	local rLL = resolvePart(visual, "RightLowerLeg")

	local function bind(key: string, p0: BasePart?, p1: BasePart?, pivot: Vector3)
		if p0 and p1 and p0 ~= p1 and not rigged[p1] then
			rigged[p1] = true
			joints[key] = makeMotor(p0, p1, pivot, key)
		end
	end

	local torsoBase = lowerTorso or root
	if lowerTorso then bind("LowerTorso", root, lowerTorso, lowerTorso.Position) end
	local chest = upperTorso or torsoBase
	if upperTorso then bind("UpperTorso", torsoBase, upperTorso, upperTorso.Position - Vector3.new(0, upperTorso.Size.Y * 0.42, 0)) end
	if head then bind("Head", chest, head, head.Position - Vector3.new(0, head.Size.Y * 0.42, 0)) end
	if halo then bind("GoldenHalo", head or chest, halo, halo.Position) end

	if lUA then bind("LeftUpperArm", chest, lUA, lUA.Position + Vector3.new(0, lUA.Size.Y * 0.38, 0)) end
	if lLA then bind("LeftLowerArm", lUA or chest, lLA, lLA.Position + Vector3.new(0, lLA.Size.Y * 0.38, 0)) end
	if rUA then bind("RightUpperArm", chest, rUA, rUA.Position + Vector3.new(0, rUA.Size.Y * 0.38, 0)) end
	if rLA then bind("RightLowerArm", rUA or chest, rLA, rLA.Position + Vector3.new(0, rLA.Size.Y * 0.38, 0)) end
	if rSword and (rLA or rUA) then
		rigged[rSword] = true
		local w = Instance.new("WeldConstraint")
		w.Part0 = (rLA or rUA) :: BasePart
		w.Part1 = rSword
		w.Parent = w.Part0
	end

	if pArmL then bind("PrayerArm_L", chest, pArmL, pArmL.Position + Vector3.new(0, pArmL.Size.Y * 0.30, 0)) end
	if pArmR then bind("PrayerArm_R", chest, pArmR, pArmR.Position + Vector3.new(0, pArmR.Size.Y * 0.30, 0)) end
	if aArmL then bind("ArcaneArm_L", chest, aArmL, aArmL.Position - Vector3.new(0, aArmL.Size.Y * 0.38, 0)) end
	if aArmR then bind("ArcaneArm_R", chest, aArmR, aArmR.Position - Vector3.new(0, aArmR.Size.Y * 0.38, 0)) end

	if lUL then bind("LeftUpperLeg", torsoBase, lUL, lUL.Position + Vector3.new(0, lUL.Size.Y * 0.42, 0)) end
	if lLL then bind("LeftLowerLeg", lUL or torsoBase, lLL, lLL.Position + Vector3.new(0, lLL.Size.Y * 0.42, 0)) end
	if rUL then bind("RightUpperLeg", torsoBase, rUL, rUL.Position + Vector3.new(0, rUL.Size.Y * 0.42, 0)) end
	if rLL then bind("RightLowerLeg", rUL or torsoBase, rLL, rLL.Position + Vector3.new(0, rLL.Size.Y * 0.42, 0)) end

	for _, d in ipairs(visual:GetDescendants()) do
		if d:IsA("BasePart") and not rigged[d] then
			rigged[d] = true
			local w = Instance.new("WeldConstraint")
			w.Part0 = chest
			w.Part1 = d
			w.Parent = chest
		end
	end

	-- Luz de la aureola dorada (#FFB830) y luces en brazos arcanos
	local haloLight: PointLight? = nil
	if halo then
		local pl = Instance.new("PointLight")
		pl.Name = "HaloGlow"
		pl.Color = Color3.fromRGB(255, 184, 48)
		pl.Brightness = 1.4
		pl.Range = 28
		pl.Parent = halo
		haloLight = pl
	end
	local arcaneLights: { PointLight } = {}
	for _, arm in ipairs({ aArmL, aArmR }) do
		if arm then
			local al = Instance.new("PointLight")
			al.Color = Color3.fromRGB(255, 184, 48)
			al.Brightness = 0
			al.Range = 20
			al.Parent = arm
			table.insert(arcaneLights, al)
		end
	end

	local hum = Instance.new("Humanoid")
	hum.MaxHealth = MAX_HP
	hum.Health = MAX_HP
	hum.WalkSpeed = WALK_SPEED_P1
	-- HipHeight matemático exacto para jefe de 18.5 studs: evita que se hunda o flote al caminar
	hum.HipHeight = math.max(2.0, (rootCenterY - floorY) - (rootHeight * 0.5))
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.BreakJointsOnDeath = false
	hum.Parent = boss

	boss:SetAttribute("EnemyProfile", "JefeCatacumbas")
	boss:SetAttribute("EnemyLevel", FIXED_LEVEL)
	boss:SetAttribute("EnemyRank", "Boss")
	boss:SetAttribute("StunImmuneBasic", true)

	local headPart = boss:FindFirstChild("Head", true) :: BasePart?
	local overheadBar = OverheadHealthBar.Attach(boss, {
		Adornee = headPart or root,
		Humanoid = hum,
		DisplayName = BOSS_NAME,
		Level = FIXED_LEVEL,
		Rank = "Boss",
		StudsOffsetY = if headPart then 4.5 else 11.5,
	})
	-- Ocultar barra sobre cabeza mientras Iwia está sentado (Idle) antes de entrar a BossArenaZone
	if overheadBar then
		overheadBar.Enabled = false
	end

	boss.Parent = cc
	boss:PivotTo(throneSeatCF)

	local rig: BossRig = {
		Model = boss,
		Root = root,
		Humanoid = hum,
		OverheadBar = overheadBar,
		ArenaZone = arenaZone,
		HaloLight = haloLight,
		ArcaneLights = arcaneLights,
		Joints = joints,
		ThroneSeatCF = throneSeatCF,
		CombatStartCF = combatStartCF,
		FloorY = floorY,
		State = "Seated",
		Phase = 1,
		Attack = "None",
		AttackStart = 0,
		AttackDuration = 0,
		NextAttackTime = 0,
		WakeStart = 0,
		DeathStart = 0,
		LastTarget = nil,
	}

	-- Monitor de vida: Fase 2 al bajar del 50% y Victoria a 0 HP
	hum.HealthChanged:Connect(function(hp)
		if rig.State == "Seated" or rig.State == "Dead" then
			return
		end
		if rig.Phase == 1 and hp > 0 and hp <= PHASE2_HP then
			rig.Phase = 2
			hum.WalkSpeed = WALK_SPEED_P2
			if rig.HaloLight then
				rig.HaloLight.Brightness = 4.8
				rig.HaloLight.Range = 46
			end
			-- Aura visual oscura de Fase de Furia (< 50% HP, +15% velocidad de ataque)
			local rageAura = Instance.new("ParticleEmitter")
			rageAura.Name = "BossFuryAura"
			rageAura.Color = ColorSequence.new(Color3.fromRGB(195, 20, 42), Color3.fromRGB(16, 10, 22))
			rageAura.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.2), NumberSequenceKeypoint.new(1, 0) })
			rageAura.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
			rageAura.Lifetime = NumberRange.new(0.8, 1.5)
			rageAura.Speed = NumberRange.new(3, 8)
			rageAura.SpreadAngle = Vector2.new(180, 180)
			rageAura.Rate = 28
			rageAura.Parent = rig.Root
			local rageHL = Instance.new("Highlight")
			rageHL.Name = "BossFuryHighlight"
			rageHL.FillColor = Color3.fromRGB(130, 14, 32)
			rageHL.OutlineColor = Color3.fromRGB(255, 190, 52)
			rageHL.FillTransparency = 0.65
			rageHL.Adornee = rig.Model
			rageHL.Parent = rig.Model
			spawnBurstFX(rig.Root.Position + Vector3.new(0, 5, 0), Color3.fromRGB(255, 195, 55), Color3.fromRGB(220, 45, 35), 60, 36, 2.1)
			playRoarSound(rig.Root, 0.70, 1.45)

			-- Onda de empuje de Fase 2 (Furia de Iwia): aleja a jugadores pegados spameando clic
			local pushRing = Instance.new("Part")
			pushRing.Shape = Enum.PartType.Cylinder
			pushRing.Size = Vector3.new(0.8, 8, 8)
			pushRing.CFrame = CFrame.new(rig.Root.Position.X, rig.FloorY + 0.5, rig.Root.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
			pushRing.Color = Color3.fromRGB(255, 184, 48)
			pushRing.Material = Enum.Material.Neon
			pushRing.Transparency = 0.2
			pushRing.Anchored = true
			pushRing.CanCollide = false
			pushRing.CanQuery = false
			pushRing.Parent = Workspace
			TweenService:Create(pushRing, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = Vector3.new(0.3, 56, 56),
				Transparency = 1,
			}):Play()
			Debris:AddItem(pushRing, 0.6)

			for _, plr in ipairs(Players:GetPlayers()) do
				local ch = plr.Character
				local pr = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
				if pr then
					local delta = (pr.Position - rig.Root.Position) * Vector3.new(1, 0, 1)
					if delta.Magnitude <= 26.0 then
						local dir = if delta.Magnitude > 0.1 then delta.Unit else rig.Root.CFrame.LookVector
						pr.AssemblyLinearVelocity = dir * 68 + Vector3.new(0, 16, 0)
					end
				end
			end
		end

		broadcastHUD({
			Visible = true,
			Name = BOSS_NAME,
			Health = math.max(0, math.floor(hp)),
			MaxHealth = MAX_HP,
			Phase = rig.Phase,
		}, rig.ArenaZone)

		if hp <= 0 and rig.State ~= "Dead" then
			rig.State = "Dead"
			rig.DeathStart = os.clock()
			rig.Model:SetAttribute("Invulnerable", true)
			rig.Root.Anchored = true
			if rig.OverheadBar then
				rig.OverheadBar.Enabled = false
			end
			playRoarSound(rig.Root, 0.55, 1.4)
			Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "DeathAshes", Position = rig.Root.Position + Vector3.new(0, 5, 0), Theme = "Iwia" })
			spawnBurstFX(rig.Root.Position + Vector3.new(0, 4, 0), Color3.fromRGB(255, 200, 65), Color3.fromRGB(25, 22, 28), 75, 24, 2.0)

			-- Marcar logro en arena + distribuir recompensas centralizadas (2 Constelaciones garantizadas + 50% extra + materiales + XP/Monedas)
			for _, plr in ipairs(Players:GetPlayers()) do
				local ch = plr.Character
				local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
				if r and isPointInZone(r.Position, rig.ArenaZone) then
					plr:SetAttribute("DefeatedArchonBoss", true)
					local okA, ArmorService = pcall(function()
						return require(script.Parent:WaitForChild("ArmorService"))
					end)
					if okA and ArmorService then
						ArmorService.GrantUnlock(plr, "Armor_06_CaciqueAbismo")
					end
				end
			end
			EnemyRewardService.DistributeDeathRewards(rig.Model, "JefeCatacumbas", FIXED_LEVEL, MAX_HP, rig.LastTarget)

			broadcastHUD({
				Visible = true,
				Name = BOSS_NAME,
				Health = 0,
				MaxHealth = MAX_HP,
				Phase = 2,
				Defeated = true,
			}, rig.ArenaZone)

			task.delay(4.0, function()
				broadcastHUD({ Visible = false }, rig.ArenaZone)
				if rig.Model.Parent then
					rig.Model:Destroy()
				end
				activeBoss = nil
			end)

			-- Respawn largo de Jefe Principal (180–240s) siempre en Nivel 25 fijo
			local respawnSec = math.random(BOSS_STATS.Profile.RespawnMin, BOSS_STATS.Profile.RespawnMax)
			task.delay(respawnSec, function()
				spawnArchonBoss()
			end)
		end
	end)

	activeBoss = rig
	print(string.format("[BossService] %s sentado en BossArena_Throne en espera Idle dentro de BossArenaZone (Nvl %d fijo | %d HP | DMG %d).", BOSS_NAME, FIXED_LEVEL, MAX_HP, BASE_DMG))
end

-- ============================================================================
-- LOOP PRINCIPAL: ANIMACIÓN 6 BRAZOS + TRIGGER BossArenaZone + IA DE 2 FASES
-- ============================================================================

local function resetBossToThrone(boss: BossRig)
	boss.State = "Seated"
	boss.Phase = 1
	boss.Attack = "None"
	boss.Humanoid.Health = MAX_HP
	boss.Humanoid.WalkSpeed = WALK_SPEED_P1
	boss.Model:SetAttribute("Invulnerable", true)
	boss.Root.Anchored = true
	boss.Model:PivotTo(boss.ThroneSeatCF)
	if boss.OverheadBar then
		boss.OverheadBar.Enabled = false
	end
	if boss.HaloLight then
		boss.HaloLight.Brightness = 1.4
		boss.HaloLight.Range = 28
	end
	for _, al in ipairs(boss.ArcaneLights) do
		al.Brightness = 0
	end
	broadcastHUD({ Visible = false }, boss.ArenaZone)
end

local function flashParryWindow(boss: BossRig, attackKind: ("Parryable" | "Heavy")?, duration: number?)
	local kind = attackKind or "Parryable"
	local dur = duration or 0.50
	local swordPart = resolvePart(boss.Model, "RightHand_SwordAttachment")
	local flashPos = if swordPart then swordPart.Position else (boss.Root.Position + Vector3.new(0, 9.0, 0))
	pcall(function()
		Remotes.Get("EnemyVFX"):FireAllClients({
			Kind = "Telegraph",
			Position = flashPos,
			Theme = "Iwia",
			AttackKind = kind,
			Duration = dur,
		})
	end)
	if swordPart then
		pcall(function()
			Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SwingTrail", Part = swordPart, Theme = "Iwia", Duration = 0.45 })
		end)
		local hl = Instance.new("Highlight")
		hl.FillColor = if kind == "Heavy" then Color3.fromRGB(255, 32, 32) else Color3.fromRGB(255, 225, 95)
		hl.OutlineColor = if kind == "Heavy" then Color3.fromRGB(255, 115, 90) else Color3.fromRGB(255, 255, 255)
		hl.FillTransparency = 0.08
		hl.Adornee = swordPart
		hl.Parent = swordPart
		Debris:AddItem(hl, dur)
	end
end

local function chooseNextAttack(boss: BossRig, targetRoot: BasePart, dist: number, isKiting: boolean?)
	local now = os.clock()
	local isRage = (boss.Phase == 2)
	local decision = BossAdaptiveAI.EvaluateAttack(boss.Model, isRage)
	local cdMult = decision.CooldownMult

	local chosen: AttackKind
	if decision.ForceUnblockable then
		chosen = if dist <= 23.0 then "VerticalSlam" else "AbyssPillars"
	elseif isKiting and dist > 20.0 then
		chosen = if math.random() < 0.72 then "RangedPunish" else "AbyssPillars"
	elseif dist <= 23.0 then
		local r = math.random()
		if r < 0.48 or decision.ShouldChainRedFollowup then
			chosen = "ColossalCombo" -- Barrido 180° (Parryable) -> Aplastamiento Vertical (Rojo Imbloqueable)
		elseif r < 0.76 then
			chosen = "ColossalSweep"
		else
			chosen = "VerticalSlam"
		end
	else
		chosen = if math.random() < 0.65 then "RangedPunish" else "AbyssPillars"
	end

	boss.Attack = chosen
	boss.AttackStart = now

	if chosen == "ColossalCombo" then
		boss.AttackDuration = 2.55
		local w1 = math.max(0.38, 0.55 + decision.WindupDelta)
		-- Golpe 1: Windup Amarillo/Blanco Parryable -> Barrido 180°
		flashParryWindow(boss, "Parryable", w1)
		task.delay(w1, function()
			if not activeBoss or activeBoss.State ~= "Combat" then return end
			local stun = activeBoss.Model:GetAttribute("StunUntil")
			if type(stun) == "number" and os.clock() < stun then return end
			Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SlashArc", CFrame = boss.Root.CFrame, Style = "HorizontalRL", Theme = "Iwia", Scale = 2.1 })
			spawnBurstFX(boss.Root.Position + boss.Root.CFrame.LookVector * 9, Color3.fromRGB(255, 190, 60), Color3.fromRGB(30, 15, 35), 26, 22, 1.3)
			for _, plr in ipairs(Players:GetPlayers()) do
				local ch = plr.Character
				local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
				if r and isPointInZone(r.Position, boss.ArenaZone) and (r.Position - boss.Root.Position).Magnitude <= 22.0 then
					CombatService.ResolveIncomingEnemyHit(plr, boss.Model, math.floor(BASE_DMG * 0.95 + 0.5), false)
				end
			end
		end)
		-- Golpe 2: Windup 0.72s ROJO IMBLOQUEABLE + círculo rojo en el suelo -> Aplastamiento Vertical
		task.delay(1.10, function()
			if not activeBoss or activeBoss.State ~= "Combat" then return end
			flashParryWindow(boss, "Heavy", 0.72)
			local slamPos = Vector3.new(boss.Root.Position.X, boss.FloorY + 0.25, boss.Root.Position.Z) + boss.Root.CFrame.LookVector * 8.5
			Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "GroundTelegraph", Position = slamPos, Radius = 24.0, Duration = 0.72 })
		end)
		task.delay(1.82, function()
			if not activeBoss or activeBoss.State ~= "Combat" then return end
			local stun = activeBoss.Model:GetAttribute("StunUntil")
			if type(stun) == "number" and os.clock() < stun then return end
			spawnGroundSlamWave(boss)
			if boss.Phase == 2 and targetRoot.Parent then
				castAbyssPillars(boss, targetRoot)
			end
		end)
	elseif chosen == "ColossalSweep" then
		boss.AttackDuration = 1.30
		-- Windup 0.55s Amarillo/Blanco Parryable
		flashParryWindow(boss, "Parryable", 0.55)
		task.delay(0.55, function()
			if not activeBoss or activeBoss.State ~= "Combat" then return end
			local stun = activeBoss.Model:GetAttribute("StunUntil")
			if type(stun) == "number" and os.clock() < stun then return end
			Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SlashArc", CFrame = boss.Root.CFrame, Style = "HorizontalRL", Theme = "Iwia", Scale = 2.1 })
			spawnBurstFX(boss.Root.Position + boss.Root.CFrame.LookVector * 9, Color3.fromRGB(255, 190, 60), Color3.fromRGB(30, 15, 35), 28, 24, 1.4)
			for _, plr in ipairs(Players:GetPlayers()) do
				local ch = plr.Character
				local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
				if r and isPointInZone(r.Position, boss.ArenaZone) and (r.Position - boss.Root.Position).Magnitude <= 22.0 then
					CombatService.ResolveIncomingEnemyHit(plr, boss.Model, BASE_DMG, false)
				end
			end
			if boss.Phase == 2 and targetRoot.Parent then
				castAbyssPillars(boss, targetRoot)
			end
		end)
	elseif chosen == "VerticalSlam" then
		boss.AttackDuration = 1.55
		-- Windup 0.75s ROJO IMBLOQUEABLE + círculo rojo en suelo
		flashParryWindow(boss, "Heavy", 0.75)
		local slamPos = Vector3.new(boss.Root.Position.X, boss.FloorY + 0.25, boss.Root.Position.Z) + boss.Root.CFrame.LookVector * 8.5
		Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "GroundTelegraph", Position = slamPos, Radius = 24.0, Duration = 0.75 })
		task.delay(0.75, function()
			if not activeBoss or activeBoss.State ~= "Combat" then return end
			local stun = activeBoss.Model:GetAttribute("StunUntil")
			if type(stun) == "number" and os.clock() < stun then return end
			spawnGroundSlamWave(boss)
			if boss.Phase == 2 and targetRoot.Parent then
				task.delay(0.30, function()
					if activeBoss and activeBoss.State == "Combat" and targetRoot.Parent then
						castAbyssPillars(boss, targetRoot)
					end
				end)
			end
		end)
	elseif chosen == "RangedPunish" then
		boss.AttackDuration = 1.75
		castAbyssPillars(boss, targetRoot)
		task.delay(0.50, function()
			if activeBoss and activeBoss.State == "Combat" and targetRoot.Parent then
				flashParryWindow(boss, "Parryable", 0.45)
				task.delay(0.45, function()
					if activeBoss and activeBoss.State == "Combat" and targetRoot.Parent then
						castArcaneProjectiles(boss, targetRoot)
					end
				end)
			end
		end)
	elseif chosen == "AbyssPillars" then
		boss.AttackDuration = 1.45
		castAbyssPillars(boss, targetRoot)
	elseif chosen == "ArcaneProjectiles" then
		boss.AttackDuration = 1.25
		flashParryWindow(boss, "Parryable", 0.50)
		task.delay(0.50, function()
			if activeBoss and activeBoss.State == "Combat" and targetRoot.Parent then
				castArcaneProjectiles(boss, targetRoot)
			end
		end)
	end

	local speedMult = if boss.Phase == 2 then (BOSS_STATS.Profile.RageSpeedMult or 1.15) else 1.0
	boss.AttackDuration = boss.AttackDuration / speedMult
	boss.NextAttackTime = now + (boss.AttackDuration + 1.05) * (cdMult / speedMult)
end

local function stepBoss(dt: number)
	local boss = activeBoss
	if not boss or not boss.Model.Parent then
		return
	end

	local now = os.clock()
	local alpha = math.clamp(dt * 9, 0.05, 0.35)
	local j = boss.Joints

	-- Rotación constante de la aureola dorada
	local haloSpeed = if boss.Phase == 2 then 2.6 else 0.9
	lerpJoint(j.GoldenHalo, CFrame.Angles(0, 0, now * haloSpeed), 0.25)

	if boss.State == "Seated" then
		-- Postura sentada sobre el trono + respiración lenta + brazos en oración
		local breath = math.sin(now * 1.6) * 0.04
		lerpJoint(j.LowerTorso, CFrame.new(0, 0, 0), alpha)
		lerpJoint(j.UpperTorso, CFrame.Angles(math.rad(4) + breath, 0, 0), alpha)
		lerpJoint(j.Head, CFrame.Angles(math.rad(-8) - breath * 0.5, 0, 0), alpha)
		lerpJoint(j.LeftUpperLeg, CFrame.Angles(math.rad(82), 0, math.rad(-8)), alpha)
		lerpJoint(j.LeftLowerLeg, CFrame.Angles(math.rad(-82), 0, 0), alpha)
		lerpJoint(j.RightUpperLeg, CFrame.Angles(math.rad(82), 0, math.rad(8)), alpha)
		lerpJoint(j.RightLowerLeg, CFrame.Angles(math.rad(-82), 0, 0), alpha)
		lerpJoint(j.PrayerArm_L, CFrame.Angles(breath, 0, 0), alpha)
		lerpJoint(j.PrayerArm_R, CFrame.Angles(breath, 0, 0), alpha)
		lerpJoint(j.ArcaneArm_L, CFrame.Angles(math.rad(-12), 0, math.rad(10)), alpha)
		lerpJoint(j.ArcaneArm_R, CFrame.Angles(math.rad(-12), 0, math.rad(-10)), alpha)
		lerpJoint(j.LeftUpperArm, CFrame.Angles(math.rad(18), 0, math.rad(-6)), alpha)
		lerpJoint(j.RightUpperArm, CFrame.Angles(math.rad(18), 0, math.rad(6)), alpha)

		-- Trigger estricto: SOLO cuando el jugador entra físicamente dentro de BossArenaZone (nunca desde afuera del arco)
		local plr = findPlayerInArenaZone(boss.ArenaZone, boss.ThroneSeatCF.Position)
		if plr then
			boss.State = "Waking"
			boss.WakeStart = now
			if boss.OverheadBar then
				boss.OverheadBar.Enabled = true
			end
			playRoarSound(boss.Root, 0.65, 1.45)
			spawnBurstFX(boss.ThroneSeatCF.Position + Vector3.new(0, 4, 0), Color3.fromRGB(255, 190, 55), Color3.fromRGB(45, 15, 50), 45, 26, 1.6)
			broadcastHUD({
				Visible = true,
				Name = BOSS_NAME,
				Health = MAX_HP,
				MaxHealth = MAX_HP,
				Phase = 1,
			}, boss.ArenaZone)
		end
		return
	end

	if boss.State == "Waking" then
		-- Animación/rugido de entrada obligatorio de 1.3s antes de comenzar a pelear
		local t = math.clamp((now - boss.WakeStart) / INTRO_DURATION, 0, 1)
		local ease = t * t * (3 - 2 * t)
		-- Se levanta del trono y desciende hacia CombatStartCF
		boss.Model:PivotTo(boss.ThroneSeatCF:Lerp(boss.CombatStartCF, ease))
		lerpJoint(j.LowerTorso, CFrame.new(0, -1.6 * (1 - ease), 0), alpha)
		lerpJoint(j.LeftUpperLeg, CFrame.Angles(math.rad(78 * (1 - ease)), 0, 0), alpha)
		lerpJoint(j.LeftLowerLeg, CFrame.Angles(math.rad(-75 * (1 - ease)), 0, 0), alpha)
		lerpJoint(j.RightUpperLeg, CFrame.Angles(math.rad(78 * (1 - ease)), 0, 0), alpha)
		lerpJoint(j.RightLowerLeg, CFrame.Angles(math.rad(-75 * (1 - ease)), 0, 0), alpha)
		-- Abre los brazos traseros y enciende la aureola
		lerpJoint(j.ArcaneArm_L, CFrame.Angles(math.rad(-25 * ease), 0, math.rad(-24 * ease)), alpha)
		lerpJoint(j.ArcaneArm_R, CFrame.Angles(math.rad(-25 * ease), 0, math.rad(24 * ease)), alpha)
		lerpJoint(j.UpperTorso, CFrame.Angles(math.rad(-14 * math.sin(ease * math.pi)), 0, 0), alpha)
		if boss.HaloLight then
			boss.HaloLight.Brightness = 1.4 + 2.2 * ease
		end
		for _, al in ipairs(boss.ArcaneLights) do
			al.Brightness = 3.0 * ease
		end

		if t >= 1 then
			boss.State = "Combat"
			boss.Model:SetAttribute("Invulnerable", false)
			boss.Root.Anchored = false
			pcall(function() boss.Root:SetNetworkOwner(nil) end)
			boss.NextAttackTime = now + 0.75
		end
		return
	end

	if boss.State == "Dead" then
		local t = math.clamp((now - boss.DeathStart) / 2.2, 0, 1)
		lerpJoint(j.LowerTorso, CFrame.new(0, -6.0 * t, 0) * CFrame.Angles(math.rad(-78 * t), 0, 0), alpha)
		lerpJoint(j.ArcaneArm_L, CFrame.Angles(math.rad(45 * t), 0, math.rad(-35 * t)), alpha)
		lerpJoint(j.ArcaneArm_R, CFrame.Angles(math.rad(45 * t), 0, math.rad(35 * t)), alpha)
		if boss.HaloLight then
			boss.HaloLight.Brightness = math.max(0, 4.0 * (1 - t))
		end
		return
	end

	-- === ESTADO: COMBAT ===
	if boss.Root.Anchored then
		boss.Root.Anchored = false
	end
	local targetPlr, targetRoot, dist = findPlayerInArenaZone(boss.ArenaZone, boss.CombatStartCF.Position)
	if not targetPlr or not targetRoot then
		adaptiveTracker = BossAdaptiveAI.NewTracker()
		resetBossToThrone(boss)
		return
	end
	boss.LastTarget = targetPlr

	local playersInRoom = 0
	for _, plr in ipairs(Players:GetPlayers()) do
		local ch = plr.Character
		local h = ch and ch:FindFirstChildOfClass("Humanoid")
		local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if h and r and h.Health > 0 and isPointInZone(r.Position, boss.ArenaZone) then
			playersInRoom += 1
		end
	end
	BossAdaptiveAI.ApplyMultiplayerScaling(adaptiveTracker, boss.Model, boss.Humanoid, MAX_HP, playersInRoom)
	if boss.Phase == 2 then
		BossAdaptiveAI.ActivateRageAura(adaptiveTracker, boss.Model, Color3.fromRGB(255, 130, 32))
	end

	local distToPlayer = (targetRoot.Position - boss.Root.Position).Magnitude
	local isKiting, kiteSpeedMult = BossAdaptiveAI.UpdateKiting(adaptiveTracker, distToPlayer, dt)
	local baseChase = if boss.Phase == 2 then WALK_SPEED_P2 else WALK_SPEED_P1
	boss.Humanoid.WalkSpeed = baseChase * kiteSpeedMult
	local stunUntil = boss.Model:GetAttribute("StunUntil")
	local isStunned = type(stunUntil) == "number" and now < stunUntil

	-- Finalizar ataque si pasó su duración
	if boss.Attack ~= "None" and (now - boss.AttackStart) >= boss.AttackDuration then
		boss.Attack = "None"
	end

	-- IA de persecución y selección de ataques
	if isStunned then
		boss.Humanoid:MoveTo(boss.Root.Position)
		lerpJoint(j.UpperTorso, CFrame.Angles(math.rad(-18), 0, 0), alpha)
		lerpJoint(j.RightUpperArm, CFrame.Angles(math.rad(-30), 0, math.rad(40)), alpha)
		lerpJoint(j.LeftUpperArm, CFrame.Angles(math.rad(-30), 0, math.rad(-40)), alpha)
		return
	end

	if boss.Attack == "None" then
		-- Parada en 11.5 studs (estrictamente menor que el alcance de espada colosal)
		if distToPlayer > 11.5 then
			boss.Humanoid:MoveTo(targetRoot.Position)
		else
			boss.Humanoid:MoveTo(boss.Root.Position)
		end
		if now >= boss.NextAttackTime then
			local okAtk, errAtk = pcall(chooseNextAttack, boss, targetRoot, distToPlayer, isKiting)
			if not okAtk then
				boss.Attack = "None"
				boss.NextAttackTime = now + 1.0
				warn("[CombatDiag] Error en chooseNextAttack de Iwia: " .. tostring(errAtk))
			end
		end
	else
		-- Girar hacia el jugador mientras ataca
		local flatLook = Vector3.new(targetRoot.Position.X, boss.Root.Position.Y, targetRoot.Position.Z)
		boss.Root.CFrame = boss.Root.CFrame:Lerp(CFrame.lookAt(boss.Root.Position, flatLook), 0.14)
	end

	-- Animación procedural pesada de los 6 brazos + zancadas colosales
	local speed = (boss.Root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
	local walkCycle = math.sin(now * 3.8) * math.clamp(speed / WALK_SPEED_P1, 0, 1)

	lerpJoint(j.LowerTorso, CFrame.new(0, math.abs(walkCycle) * 0.35, 0), alpha)
	lerpJoint(j.LeftUpperLeg, CFrame.Angles(walkCycle * 0.48, 0, 0), alpha)
	lerpJoint(j.RightUpperLeg, CFrame.Angles(-walkCycle * 0.48, 0, 0), alpha)
	lerpJoint(j.LeftLowerLeg, CFrame.Angles(math.max(0, -walkCycle) * 0.45, 0, 0), alpha)
	lerpJoint(j.RightLowerLeg, CFrame.Angles(math.max(0, walkCycle) * 0.45, 0, 0), alpha)

	local isCasting = (boss.Attack == "AbyssPillars" or boss.Attack == "ArcaneProjectiles" or boss.Attack == "RangedPunish")
	for _, al in ipairs(boss.ArcaneLights) do
		al.Brightness = if isCasting then 4.5 else (if boss.Phase == 2 then 1.8 else 0.5)
	end

	if boss.Attack == "ColossalCombo" then
		local elapsed = now - boss.AttackStart
		if elapsed < 1.05 then
			-- Fase 1 del combo: Barrido 180°
			local t = math.clamp(elapsed / 1.05, 0, 1)
			local yaw = if t < 0.52 then math.rad(-60 * (t / 0.52)) else math.rad(-60 + 160 * ((t - 0.52) / 0.48))
			lerpJoint(j.UpperTorso, CFrame.Angles(math.rad(12), yaw * 0.65, 0), 0.38)
			lerpJoint(j.RightUpperArm, CFrame.Angles(math.rad(82), yaw, math.rad(25)), 0.42)
		else
			-- Fase 2 del combo: Aplastamiento Vertical
			local t = math.clamp((elapsed - 1.05) / 1.30, 0, 1)
			local pitch = if t < 0.38 then math.rad(140 * (t / 0.38)) else math.rad(140 - 200 * ((t - 0.38) / 0.62))
			lerpJoint(j.UpperTorso, CFrame.Angles(math.rad(t < 0.38 and -18 or 26), 0, 0), 0.38)
			lerpJoint(j.RightUpperArm, CFrame.Angles(pitch, 0, math.rad(10)), 0.42)
			lerpJoint(j.LeftUpperArm, CFrame.Angles(pitch * 0.7, 0, math.rad(-10)), 0.38)
		end
	elseif boss.Attack == "ColossalSweep" then
		local t = math.clamp((now - boss.AttackStart) / boss.AttackDuration, 0, 1)
		local yaw = if t < 0.48 then math.rad(-55 * (t / 0.48)) else math.rad(-55 + 145 * ((t - 0.48) / 0.52))
		lerpJoint(j.UpperTorso, CFrame.Angles(math.rad(10), yaw * 0.65, 0), 0.35)
		lerpJoint(j.RightUpperArm, CFrame.Angles(math.rad(78), yaw, math.rad(25)), 0.40)
		lerpJoint(j.RightLowerArm, CFrame.Angles(math.rad(12), 0, 0), 0.35)
	elseif boss.Attack == "VerticalSlam" then
		local t = math.clamp((now - boss.AttackStart) / boss.AttackDuration, 0, 1)
		local pitch = if t < 0.55 then math.rad(135 * (t / 0.55)) else math.rad(135 - 195 * ((t - 0.55) / 0.45))
		lerpJoint(j.UpperTorso, CFrame.Angles(math.rad(t < 0.55 and -16 or 24), 0, 0), 0.35)
		lerpJoint(j.RightUpperArm, CFrame.Angles(pitch, 0, math.rad(10)), 0.40)
		lerpJoint(j.LeftUpperArm, CFrame.Angles(pitch * 0.7, 0, math.rad(-10)), 0.35)
	elseif isCasting then
		local pulse = math.sin(now * 14) * 0.14
		lerpJoint(j.UpperTorso, CFrame.Angles(math.rad(-12), 0, 0), 0.25)
		lerpJoint(j.ArcaneArm_L, CFrame.Angles(math.rad(-35) + pulse, 0, math.rad(-28)), 0.35)
		lerpJoint(j.ArcaneArm_R, CFrame.Angles(math.rad(-35) - pulse, 0, math.rad(28)), 0.35)
		lerpJoint(j.PrayerArm_L, CFrame.Angles(math.rad(18), 0, math.rad(-14)), 0.25)
		lerpJoint(j.PrayerArm_R, CFrame.Angles(math.rad(18), 0, math.rad(14)), 0.25)
	else
		local idle = math.sin(now * 2.2) * 0.06
		lerpJoint(j.UpperTorso, CFrame.Angles(math.rad(8) + idle, 0, 0), alpha)
		lerpJoint(j.RightUpperArm, CFrame.Angles(math.rad(16) - walkCycle * 0.3, 0, math.rad(12)), alpha)
		lerpJoint(j.RightLowerArm, CFrame.Angles(math.rad(14), 0, 0), alpha)
		lerpJoint(j.LeftUpperArm, CFrame.Angles(math.rad(12) + walkCycle * 0.3, 0, math.rad(-10)), alpha)
		lerpJoint(j.PrayerArm_L, CFrame.Angles(idle, 0, 0), alpha)
		lerpJoint(j.PrayerArm_R, CFrame.Angles(idle, 0, 0), alpha)
		lerpJoint(j.ArcaneArm_L, CFrame.Angles(idle * 1.4, 0, math.rad(-8)), alpha)
		lerpJoint(j.ArcaneArm_R, CFrame.Angles(-idle * 1.4, 0, math.rad(8)), alpha)
	end
end

function BossService.Init()
	task.defer(function()
		spawnArchonBoss()
		if not heartbeatConn then
			heartbeatConn = RunService.Heartbeat:Connect(stepBoss)
		end
	end)
end

return BossService
