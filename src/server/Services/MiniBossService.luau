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
local CombatService = require(script.Parent.Parent:WaitForChild("CombatService"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))

local MiniBossService = {}

local MINIBOSS_NAME = "LA TUNDA — ACECHADORA CARMESÍ"
local MAX_HP = 1300
local WALK_SPEED = 19.0
local AGGRO_RADIUS = 32
local LEASH_RADIUS = 58
local TARGET_HEIGHT = 11.8 -- 3.40 m (~11.8 studs: imponente frente al jugador, menor que Iwia)
local XP_REWARD = 300
local COIN_REWARD = 350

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
	Joints: { [string]: JointEntry },
	TailTip: BasePart?,
	ClawParts: { BasePart },
	HomeCF: CFrame,
	FloorY: number,
	Engaged: boolean,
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

local function findNearestPlayer(origin: Vector3, maxDist: number): (Player?, BasePart?, number)
	local bestP: Player? = nil
	local bestR: BasePart? = nil
	local bestD = maxDist
	for _, plr in ipairs(Players:GetPlayers()) do
		local ch = plr.Character
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hum and r and hum.Health > 0 then
			local d = (r.Position - origin).Magnitude
			if d < bestD then
				bestD = d
				bestP = plr
				bestR = r
			end
		end
	end
	return bestP, bestR, bestD
end

local function broadcastMiniBossHUD(payload: { [string]: any }, origin: Vector3)
	local ev = Remotes.Get("BossHUDUpdate")
	for _, plr in ipairs(Players:GetPlayers()) do
		local ch = plr.Character
		local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if r and (r.Position - origin).Magnitude <= LEASH_RADIUS + 20 then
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

	Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "Telegraph", Position = startPos, Theme = "MiniBoss" })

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
				dart.CFrame = dart.CFrame + dir * (66 * dt)
				for _, plr in ipairs(Players:GetPlayers()) do
					local ch = plr.Character
					local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
					if r and (r.Position - dart.Position).Magnitude <= 3.6 then
						CombatService.ResolveIncomingEnemyHit(plr, mb.Model, 22)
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
	-- Anticipación (0.65 s): arco rojo brillante en el suelo marcando 200° y radio 18 studs
	local origin = Vector3.new(mb.Root.Position.X, mb.FloorY + 0.2, mb.Root.Position.Z)
	local fwd = mb.Root.CFrame.LookVector * Vector3.new(1, 0, 1)
	fwd = if fwd.Magnitude > 0.1 then fwd.Unit else Vector3.new(0, 0, -1)

	Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "Telegraph", Position = mb.Root.Position + Vector3.new(0, 2, 0), Theme = "MiniBoss" })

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
		TweenService:Create(seg, TweenInfo.new(0.60), { Transparency = 0.12 }):Play()
		table.insert(arcParts, seg)
	end

	task.delay(0.65, function()
		for _, p in ipairs(arcParts) do
			if p.Parent then p:Destroy() end
		end
		if not activeMiniBoss or activeMiniBoss.Dead then return end
		local stun = activeMiniBoss.Model:GetAttribute("StunUntil")
		if type(stun) == "number" and os.clock() < stun then return end

		-- Estela carmesí gruesa en Tail_3 + Arco de Corte 3D + onda de polvo/chispas rojas en el suelo
		if mb.TailTip then
			Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SwingTrail", Part = mb.TailTip, Theme = "MiniBoss", Duration = 0.45 })
		end
		Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SlashArc", CFrame = mb.Root.CFrame, Style = "HorizontalRL", Theme = "MiniBoss", Scale = 1.9 })
		Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "GroundWave", Position = origin + fwd * 4, Radius = 18, Theme = "MiniBoss" })

		for _, plr in ipairs(Players:GetPlayers()) do
			local ch = plr.Character
			local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
			if r then
				-- Si el jugador saltó alto (> 3.5 studs sobre el suelo) esquiva el latigazo rasante
				local heightAbove = r.Position.Y - mb.FloorY
				local delta = (r.Position - origin) * Vector3.new(1, 0, 1)
				local dist = delta.Magnitude
				if dist <= 18.5 and heightAbove < 6.5 then
					local dot = if dist > 0.1 then delta.Unit:Dot(fwd) else 1
					if dot >= math.cos(math.rad(100)) then -- 200° de barrido
						CombatService.ResolveIncomingEnemyHit(plr, mb.Model, 36)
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

	local sp = chamber:FindFirstChild("MiniBossSpawn", true) :: BasePart?
	local room = chamber:FindFirstChild("L4_MiniBoss_Chamber", true) :: BasePart?
	local floorY = if room then (room.Position.Y + room.Size.Y * 0.5) else 207.5
	local spawnPos = if sp then Vector3.new(sp.Position.X, floorY, sp.Position.Z) else Vector3.new(3000, floorY, 165.2)

	local mb = Instance.new("Model")
	mb.Name = "LaTunda_MiniBoss"
	mb:SetAttribute("IsEnemy", true)
	mb:SetAttribute("IsMiniBoss", true)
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

	mb.Parent = chamber
	task.defer(function()
		if root.Parent then root:SetNetworkOwner(nil) end
	end)

	local rig: MiniBossRig = {
		Model = mb,
		Root = root,
		Humanoid = hum,
		Joints = joints,
		TailTip = t3 or t2 or t1,
		ClawParts = clawParts,
		HomeCF = root.CFrame,
		FloorY = floorY,
		Engaged = false,
		Dead = false,
		Attack = "None",
		AttackStart = 0,
		AttackDuration = 0,
		NextAttackTime = 0,
	}

	hum.HealthChanged:Connect(function(hp)
		if rig.Dead then return end
		if rig.Engaged then
			broadcastMiniBossHUD({
				Visible = true,
				Name = MINIBOSS_NAME,
				Health = math.max(0, math.floor(hp)),
				MaxHealth = MAX_HP,
				Phase = 1,
			}, rig.HomeCF.Position)
		end

		if hp <= 0 then
			rig.Dead = true
			rig.Root.Anchored = true
			Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "DeathAshes", Position = rig.Root.Position + Vector3.new(0, 3, 0), Theme = "MiniBoss" })

			for _, plr in ipairs(Players:GetPlayers()) do
				local ch = plr.Character
				local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
				if r and (r.Position - rig.HomeCF.Position).Magnitude <= LEASH_RADIUS then
					plr:SetAttribute("DefeatedLaTunda", true)
					GameLoop.AddCoins(plr, COIN_REWARD)
					ProgressionService.AddXP(plr, XP_REWARD)
					local okA, ArmorService = pcall(function()
						return require(script.Parent:WaitForChild("ArmorService"))
					end)
					if okA and ArmorService then
						ArmorService.GrantUnlock(plr, "Armor_05_InquisidorVoto")
					end
					local api = game:GetService("ServerStorage"):FindFirstChild("PlayerDataAPI")
					local getFn = api and api:FindFirstChild("GetData")
					local saveFn = api and api:FindFirstChild("ForceSave")
					if getFn and getFn:IsA("BindableFunction") then
						local data = getFn:Invoke(plr)
						if type(data) == "table" and type(data.Materials) == "table" then
							data.Materials.NucleoTunda = (tonumber(data.Materials.NucleoTunda) or 0) + 1
						end
					end
					if saveFn and saveFn:IsA("BindableFunction") then
						task.spawn(function() saveFn:Invoke(plr) end)
					end
					Remotes.Get("VendorNotify"):FireClient(plr, {
						Text = "¡La Tunda derrotada! +1 Núcleo de La Tunda | +" .. tostring(XP_REWARD) .. " XP",
						Success = true,
					})
				end
			end

			broadcastMiniBossHUD({
				Visible = true,
				Name = MINIBOSS_NAME,
				Health = 0,
				MaxHealth = MAX_HP,
				Phase = 1,
				Defeated = true,
			}, rig.HomeCF.Position)

			task.delay(3.0, function()
				broadcastMiniBossHUD({ Visible = false }, rig.HomeCF.Position)
				if rig.Model.Parent then rig.Model:Destroy() end
				activeMiniBoss = nil
			end)
		end
	end)

	activeMiniBoss = rig
	print("[MiniBossService] LA DONCELLA CARMESÍ activa en Cámara de la Linterna (1,300 HP).")
end

local function stepMiniBoss(dt: number)
	local mb = activeMiniBoss
	if not mb or mb.Dead or not mb.Model.Parent then
		return
	end

	local now = os.clock()
	local alpha = math.clamp(dt * 11, 0.08, 0.4)
	local j = mb.Joints

	local plr, pRoot, dist = findNearestPlayer(mb.HomeCF.Position, LEASH_RADIUS)
	if not plr or not pRoot then
		if mb.Engaged then
			mb.Engaged = false
			mb.Humanoid.Health = MAX_HP
			broadcastMiniBossHUD({ Visible = false }, mb.HomeCF.Position)
		end
		return
	end

	if not mb.Engaged then
		if dist <= AGGRO_RADIUS then
			mb.Engaged = true
			broadcastMiniBossHUD({
				Visible = true,
				Name = MINIBOSS_NAME,
				Health = math.floor(mb.Humanoid.Health),
				MaxHealth = MAX_HP,
				Phase = 1,
			}, mb.HomeCF.Position)
		else
			return
		end
	end

	local stunUntil = mb.Model:GetAttribute("StunUntil")
	if type(stunUntil) == "number" and now < stunUntil then
		mb.Humanoid:MoveTo(mb.Root.Position)
		return
	end

	local distToPlayer = (pRoot.Position - mb.Root.Position).Magnitude
	if mb.Attack ~= "None" and (now - mb.AttackStart) >= mb.AttackDuration then
		mb.Attack = "None"
	end

	if mb.Attack == "None" then
		if distToPlayer > 10.5 then
			mb.Humanoid:MoveTo(pRoot.Position)
		else
			mb.Humanoid:MoveTo(mb.Root.Position)
		end
		if now >= mb.NextAttackTime then
			mb.AttackStart = now
			local flatLook = Vector3.new(pRoot.Position.X, mb.Root.Position.Y, pRoot.Position.Z)
			mb.Root.CFrame = CFrame.lookAt(mb.Root.Position, flatLook)

			if distToPlayer <= 12.0 then
				if math.random() < 0.58 then
					mb.Attack = "ClawFlurry"
					mb.AttackDuration = 1.15
					-- Combo rápido de 3 zarpazos alternando los 4 brazos
					for hitIdx = 1, 3 do
						task.delay(0.24 * hitIdx, function()
							if not activeMiniBoss or activeMiniBoss.Dead then return end
							local st = activeMiniBoss.Model:GetAttribute("StunUntil")
							if type(st) == "number" and os.clock() < st then return end
							local claw = mb.ClawParts[((hitIdx - 1) % math.max(1, #mb.ClawParts)) + 1]
							if claw then
								Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SwingTrail", Part = claw, Theme = "MiniBoss", Duration = 0.25 })
							end
							if pRoot.Parent and (pRoot.Position - mb.Root.Position).Magnitude <= 12.5 then
								CombatService.ResolveIncomingEnemyHit(plr, mb.Model, 19)
							end
						end)
					end
				else
					mb.Attack = "AbyssWhip"
					mb.AttackDuration = 1.35
					castAbyssWhip(mb)
				end
			elseif distToPlayer <= 19.0 then
				mb.Attack = "AbyssWhip"
				mb.AttackDuration = 1.35
				castAbyssWhip(mb)
			else
				mb.Attack = "CrimsonDarts"
				mb.AttackDuration = 0.95
				task.delay(0.32, function()
					if activeMiniBoss and not activeMiniBoss.Dead and pRoot.Parent then
						castCrimsonDarts(mb, pRoot)
					end
				end)
			end
			mb.NextAttackTime = now + mb.AttackDuration + 1.10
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
