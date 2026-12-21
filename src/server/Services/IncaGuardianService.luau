--!strict
-- IncaGuardianService.luau — "Supay Chamán — Guardián de la Llave" (Piso 2 de la Basílica)
-- Combate de Jefe Difícil de 2 Fases (estilo Odolwa de Majora's Mask + Souls-like):
--   - FASE 1 (950 HP): Danza chamánica, ataques parryables/bloqueables, e INVOCACIÓN DE 2 ESQUELETOS RITUALES al 50% HP.
--   - TRANSICIÓN FASE 2 (Segunda barra completa de 1,150 HP): Al agotar la barra 1, Supay despierta el poder del
--     Uku Pacha (invulnerable 2.4 s + onda expansiva + tatuajes/ojos incandescentes + WalkSpeed 22 + -30% cooldowns).
--   - FASE 2 ("DESPERTAR DEL UKU PACHA"): Todos sus ataques evolucionan con extras brutales y son IMBLOQUEABLES / SIN PARRY
--     (rompen guardia si intentas bloquear o spamear parry; solo el esquive con i-frames y el posicionamiento te salvan).
-- Recompensa: Llave de la Linterna (HasLanternKey = true) + 450 XP + 400 monedas.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local CombatService = require(script.Parent.Parent:WaitForChild("CombatService"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local ArmorService = require(script.Parent:WaitForChild("ArmorService"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))

local IncaGuardianService = {}

local PHASE1_HP = 950
local PHASE2_HP = 1150
local TOTAL_POOL_HP = PHASE1_HP + PHASE2_HP -- Permite 2 barras reales sin que un golpe crítico mate antes de Fase 2
local PHASE1_WALK_SPEED = 18
local PHASE2_WALK_SPEED = 22
local XP_REWARD = 450
local COIN_REWARD = 400
local TARGET_HEIGHT_STUDS = 11.2
local AGGRO_RANGE = 58
local LEASH_RANGE = 78
local RESPAWN_SECONDS = 85
local MAX_MINIONS = 2

type JointRef = {
	Motor: Motor6D,
	BaseC0: CFrame,
}

type ShamanState = "Dance" | "Thrust" | "Sweep" | "CrossSlash" | "LeapCharge" | "LeapAir" | "Chant" | "Spin" | "PhaseTransition" | "Dead"

type GuardianRig = {
	Model: Model,
	Root: BasePart,
	Humanoid: Humanoid,
	HomePos: Vector3,
	SwordPart: BasePart?,
	EyesPart: BasePart?,
	TattoosPart: BasePart?,
	Joints: { [string]: JointRef },
	State: ShamanState,
	StateStart: number,
	Phase: number,
	Phase1Summoned: boolean,
	Transitioning: boolean,
	Alive: boolean,
	SpinYaw: number,
	Minions: { Model },
	TitleLabel: TextLabel?,
	FillBar: Frame?,
}

local activeGuardian: GuardianRig? = nil

local function findNearestPlayer(origin: Vector3, maxRange: number): (Player?, BasePart?, number)
	local bestP: Player? = nil
	local bestR: BasePart? = nil
	local bestD = maxRange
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

local function broadcastBossHUD(rig: GuardianRig, visible: boolean)
	local ev = Remotes.Get("BossHUDUpdate")
	local hp: number
	local maxHp: number
	local nameStr: string
	if rig.Phase == 1 then
		hp = math.max(0, rig.Humanoid.Health - PHASE2_HP)
		maxHp = PHASE1_HP
		nameStr = "SUPAY CHAMÁN — GUARDIÁN DE LA LLAVE"
	else
		hp = math.max(0, math.min(PHASE2_HP, rig.Humanoid.Health))
		maxHp = PHASE2_HP
		nameStr = "SUPAY CHAMÁN — DESPERTAR DEL UKU PACHA [FASE II]"
	end

	local payload = {
		Visible = visible,
		BossName = nameStr,
		HP = math.floor(hp),
		MaxHP = maxHp,
		Phase = rig.Phase,
	}
	for _, plr in ipairs(Players:GetPlayers()) do
		local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not visible or (r and (r.Position - rig.HomePos).Magnitude <= LEASH_RANGE + 18) then
			ev:FireClient(plr, payload)
		end
	end
end

local function createOverheadBar(adornee: BasePart): (TextLabel, Frame)
	local bb = Instance.new("BillboardGui")
	bb.Name = "GuardianHealthBar"
	bb.Size = UDim2.new(0, 270, 0, 52)
	bb.StudsOffset = Vector3.new(0, 7.4, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 125
	bb.Parent = adornee

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 22)
	title.BackgroundTransparency = 1
	title.Text = "SUPAY CHAMÁN — GUARDIÁN DE LA LLAVE"
	title.Font = Enum.Font.GothamBold
	title.TextSize = 13
	title.TextColor3 = Color3.fromRGB(255, 210, 120)
	title.TextStrokeTransparency = 0.15
	title.Parent = bb

	local bg = Instance.new("Frame")
	bg.Size = UDim2.new(1, 0, 0, 10)
	bg.Position = UDim2.new(0, 0, 0, 26)
	bg.BackgroundColor3 = Color3.fromRGB(24, 14, 16)
	bg.BorderSizePixel = 0
	bg.Parent = bb
	Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 4)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(1, 0, 1, 0)
	fill.BackgroundColor3 = Color3.fromRGB(205, 34, 38)
	fill.BorderSizePixel = 0
	fill.Parent = bg
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 4)

	return title, fill
end

local function styleSupayMeshes(visual: Instance)
	for _, d in ipairs(visual:GetDescendants()) do
		if not d:IsA("BasePart") then
			continue
		end
		local n = d.Name
		if n == "Eyes_Emissive" then
			local sa = d:FindFirstChildOfClass("SurfaceAppearance")
			if sa then sa:Destroy() end
			if d:IsA("MeshPart") then (d :: MeshPart).TextureID = "" end
			d.Color = Color3.fromRGB(255, 95, 20)
			d.Material = Enum.Material.Neon
		elseif n == "Inca_Tattoos_Emissive" then
			local sa = d:FindFirstChildOfClass("SurfaceAppearance")
			if sa then sa:Destroy() end
			if d:IsA("MeshPart") then (d :: MeshPart).TextureID = "" end
			d.Color = Color3.fromRGB(255, 72, 24)
			d.Material = Enum.Material.Neon
		elseif not d:FindFirstChildOfClass("SurfaceAppearance") and (not d:IsA("MeshPart") or (d :: MeshPart).TextureID == "") then
			if n == "Head" then
				d.Color = Color3.fromRGB(195, 184, 158)
				d.Material = Enum.Material.Limestone
			elseif n == "LowerTorso" then
				d.Color = Color3.fromRGB(150, 20, 24)
				d.Material = Enum.Material.Fabric
			elseif n == "Sword_Blade" then
				d.Color = Color3.fromRGB(205, 212, 222)
				d.Material = Enum.Material.Metal
			elseif n == "Sword_Guard" then
				d.Color = Color3.fromRGB(205, 156, 52)
				d.Material = Enum.Material.Metal
			elseif string.find(n, "Tail", 1, true) then
				d.Color = Color3.fromRGB(58, 50, 52)
				d.Material = Enum.Material.Slate
			else
				d.Color = Color3.fromRGB(42, 34, 36)
				d.Material = Enum.Material.Slate
			end
		end
	end
end

local function spawnGroundRing(pos: Vector3, startR: number, endR: number, col: Color3, duration: number)
	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.28, startR * 2, startR * 2)
	ring.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90))
	ring.Color = col
	ring.Material = Enum.Material.Neon
	ring.Transparency = 0.22
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.Parent = Workspace
	TweenService:Create(ring, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.15, endR * 2, endR * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, duration + 0.08)
end

local function playShamanChantSound(root: BasePart, pitch: number, volume: number)
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://9114221580"
	s.PlaybackSpeed = pitch
	s.Volume = volume
	s.RollOffMaxDistance = 95
	s.Parent = root
	s:Play()
	Debris:AddItem(s, 3.2)
end

-- Proyectil de llama ritual (usado en los extras de Fase 2)
local function fireRitualFlame(origin: Vector3, dir: Vector3, bossModel: Model, dmg: number, unblockable: boolean)
	local orb = Instance.new("Part")
	orb.Name = "SupayRitualFlame"
	orb.Shape = Enum.PartType.Ball
	orb.Size = Vector3.new(2.1, 2.1, 2.1)
	orb.CFrame = CFrame.new(origin)
	orb.Color = Color3.fromRGB(255, 55, 18)
	orb.Material = Enum.Material.Neon
	orb.Anchored = true
	orb.CanCollide = false
	orb.CanQuery = false
	orb.Parent = Workspace

	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 95, 25)
	pl.Brightness = 3
	pl.Range = 12
	pl.Parent = orb

	task.spawn(function()
		local speed = 44
		local traveled = 0
		local hitPlayers: { [Player]: boolean } = {}
		while orb.Parent and traveled < 48 do
			local dt = task.wait(0.03)
			local step = dir * (speed * dt)
			orb.Position += step
			traveled += step.Magnitude
			for _, plr in ipairs(Players:GetPlayers()) do
				if not hitPlayers[plr] then
					local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if pr and (pr.Position - orb.Position).Magnitude <= 3.6 then
						hitPlayers[plr] = true
						CombatService.ResolveIncomingEnemyHit(plr, bossModel, dmg, unblockable)
						orb:Destroy()
						return
					end
				end
			end
		end
		if orb.Parent then
			orb:Destroy()
		end
	end)
end

-- Invocación de Acólitos / Esqueletos Rituales del Chamán (máximo 2 activos, colapsan al morir Supay)
local function cleanupMinions(rig: GuardianRig)
	for _, m in ipairs(rig.Minions) do
		if m and m.Parent then
			local r = m:FindFirstChild("HumanoidRootPart") :: BasePart?
			if r then
				spawnGroundRing(r.Position - Vector3.new(0, 2, 0), 1, 6, Color3.fromRGB(255, 80, 30), 0.45)
			end
			m:Destroy()
		end
	end
	table.clear(rig.Minions)
end

local function countAliveMinions(rig: GuardianRig): number
	local alive = 0
	for i = #rig.Minions, 1, -1 do
		local m = rig.Minions[i]
		local h = m and m.Parent and m:FindFirstChildOfClass("Humanoid")
		if h and h.Health > 0 then
			alive += 1
		else
			table.remove(rig.Minions, i)
		end
	end
	return alive
end

local function summonRitualSkeletons(rig: GuardianRig, container: Folder)
	local needed = MAX_MINIONS - countAliveMinions(rig)
	if needed <= 0 then
		return
	end

	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local enemies = assets and assets:FindFirstChild("Enemies")
	local skelTpl = enemies and enemies:FindFirstChild("SummonedSkeleton")

	playShamanChantSound(rig.Root, 0.88, 0.95)
	spawnGroundRing(rig.Root.Position - Vector3.new(0, 2.5, 0), 2, 16, Color3.fromRGB(255, 65, 25), 0.7)

	for i = 1, needed do
		local sideOff = Vector3.new(if i == 1 then -9 else 9, 0, 5)
		local sPos = rig.Root.Position + sideOff
		spawnGroundRing(sPos - Vector3.new(0, 2.4, 0), 1, 6, Color3.fromRGB(255, 110, 35), 0.6)

		local skel = Instance.new("Model")
		skel.Name = "AcolitoDelChaman"
		skel:SetAttribute("IsEnemy", true)
		skel:SetAttribute("CoinReward", 20)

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
		sHum.MaxHealth = 85
		sHum.Health = 85
		sHum.WalkSpeed = 16.5
		sHum.Parent = skel

		if skelTpl and skelTpl:IsA("Model") then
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
		end

		skel.Parent = container
		table.insert(rig.Minions, skel)

		sHum.Died:Connect(function()
			for _, plr in ipairs(Players:GetPlayers()) do
				local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if pr and (pr.Position - sRoot.Position).Magnitude <= 45 then
					ProgressionService.AddXP(plr, 20)
				end
			end
			Debris:AddItem(skel, 1.0)
		end)

		task.spawn(function()
			local nextHit = os.clock() + 1.0
			while skel.Parent and sHum.Health > 0 and rig.Alive do
				local plr, pr, dist = findNearestPlayer(sRoot.Position, 55)
				if plr and pr then
					sHum:MoveTo(pr.Position)
					if dist <= 6.2 and os.clock() >= nextHit then
						nextHit = os.clock() + 1.35
						CombatService.ResolveIncomingEnemyHit(plr, skel, 16, false)
					end
				end
				task.wait(0.25)
			end
		end)
	end
end

local function resolveFloor2SpawnPos(): Vector3?
	local bas = Workspace:FindFirstChild("BasilicaInteriorChamber")
	if not bas then
		return nil
	end
	local choir = bas:FindFirstChild("L2_Galleries_Choir", true) :: BasePart?
	if choir and choir:IsA("BasePart") then
		local topY = choir.Position.Y + choir.Size.Y * 0.5
		return Vector3.new(choir.Position.X, topY, choir.Position.Z)
	end
	local hit = Workspace:Raycast(Vector3.new(3000, 165, -134.8), Vector3.new(0, -25, 0))
	return if hit then hit.Position else Vector3.new(3000, 154, -134.8)
end

local function attachMotor(parentPart: BasePart, childPart: BasePart, jointName: string): JointRef
	local m = Instance.new("Motor6D")
	m.Name = jointName
	m.Part0 = parentPart
	m.Part1 = childPart
	m.C0 = parentPart.CFrame:ToObjectSpace(childPart.CFrame)
	m.C1 = CFrame.identity
	m.Parent = parentPart
	return { Motor = m, BaseC0 = m.C0 }
end

local function weldPart(parentPart: BasePart, childPart: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = parentPart
	w.Part1 = childPart
	w.Parent = childPart
end

local function spawnGuardian(spawnPos: Vector3, container: Folder): GuardianRig?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local enemies = assets and assets:FindFirstChild("Enemies")
	local tpl = enemies and (enemies:FindFirstChild("SupayChaman") or enemies:FindFirstChild("SupayChaman_Guardian"))
	if not tpl or not tpl:IsA("Model") then
		warn("[IncaGuardianService] Prefab ReplicatedStorage.Assets.Enemies.SupayChaman aún no importado.")
		return nil
	end

	local model = Instance.new("Model")
	model.Name = "SupayChaman_Guardian"
	model:SetAttribute("IsEnemy", true)
	model:SetAttribute("IsBoss", true)
	model:SetAttribute("CoinReward", COIN_REWARD)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(3.2, 6.2, 3.2)
	root.Transparency = 1
	root.CanCollide = true
	root.Anchored = false
	root.CFrame = CFrame.new(spawnPos + Vector3.new(0, 3.2, 0))
	root.Parent = model
	model.PrimaryPart = root

	local hum = Instance.new("Humanoid")
	hum.MaxHealth = TOTAL_POOL_HP
	hum.Health = TOTAL_POOL_HP
	hum.WalkSpeed = PHASE1_WALK_SPEED
	hum.HipHeight = 0
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = model

	local visual = tpl:Clone()
	visual.Name = "Visual"
	visual.Parent = model

	local _, rawSize = visual:GetBoundingBox()
	if rawSize.Y > 0.2 then
		visual:ScaleTo(TARGET_HEIGHT_STUDS / rawSize.Y)
	end

	visual:PivotTo(CFrame.new(spawnPos))
	local vCF, vSize = visual:GetBoundingBox()
	local footOffset = spawnPos.Y - (vCF.Position.Y - vSize.Y * 0.5)
	visual:PivotTo(visual:GetPivot() + Vector3.new(0, footOffset, 0))

	styleSupayMeshes(visual)

	for _, d in ipairs(visual:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.Massless = true
		end
	end

	local function findPart(name: string): BasePart?
		local found = visual:FindFirstChild(name, true)
		if found and found:IsA("BasePart") then
			return found
		end
		return if found then found:FindFirstChildWhichIsA("BasePart", true) else nil
	end

	local lowerTorso = findPart("LowerTorso")
	local upperTorso = findPart("UpperTorso")
	local head = findPart("Head")
	local eyes = findPart("Eyes_Emissive")
	local tattoos = findPart("Inca_Tattoos_Emissive")
	local lUpperArm = findPart("LeftUpperArm")
	local lLowerArm = findPart("LeftLowerArm")
	local rUpperArm = findPart("RightUpperArm")
	local rLowerArm = findPart("RightLowerArm")
	local swordGuard = findPart("Sword_Guard")
	local swordBlade = findPart("Sword_Blade")
	local lUpperLeg = findPart("LeftUpperLeg")
	local lLowerLeg = findPart("LeftLowerLeg")
	local rUpperLeg = findPart("RightUpperLeg")
	local rLowerLeg = findPart("RightLowerLeg")
	local tail1 = findPart("Tail_1")
	local tail2 = findPart("Tail_2")
	local tail3 = findPart("Tail_3")

	local joints: { [string]: JointRef } = {}
	local bound: { [BasePart]: boolean } = {}

	local function rig(parent: BasePart?, child: BasePart?, key: string)
		if parent and child and not bound[child] then
			joints[key] = attachMotor(parent, child, key .. "Motor")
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

	local titleLbl, fillBar = createOverheadBar(root)
	model.Parent = container

	local rigObj: GuardianRig = {
		Model = model,
		Root = root,
		Humanoid = hum,
		HomePos = spawnPos,
		SwordPart = swordBlade or swordGuard or rLowerArm,
		EyesPart = eyes,
		TattoosPart = tattoos,
		Joints = joints,
		State = "Dance",
		StateStart = os.clock(),
		Phase = 1,
		Phase1Summoned = false,
		Transitioning = false,
		Alive = true,
		SpinYaw = 0,
		Minions = {},
		TitleLabel = titleLbl,
		FillBar = fillBar,
	}

	-- ========================================================================
	-- CONTROL DE 2 BARRAS DE VIDA + INVOCACIÓN AL 50% + DESPERTAR DE FASE 2
	-- ========================================================================
	local function triggerPhase2Awakening()
		if rigObj.Phase ~= 1 or rigObj.Transitioning then
			return
		end
		rigObj.Transitioning = true
		rigObj.Phase = 2
		rigObj.State = "PhaseTransition"
		rigObj.StateStart = os.clock()
		model:SetAttribute("Invulnerable", true)
		hum.Health = PHASE2_HP
		hum.WalkSpeed = 0

		if rigObj.TitleLabel then
			rigObj.TitleLabel.Text = "SUPAY CHAMÁN — DESPERTAR DEL UKU PACHA (FASE II)"
			rigObj.TitleLabel.TextColor3 = Color3.fromRGB(255, 85, 55)
		end
		if rigObj.FillBar then
			rigObj.FillBar.BackgroundColor3 = Color3.fromRGB(255, 78, 22)
			rigObj.FillBar.Size = UDim2.new(1, 0, 1, 0)
		end

		-- Ojos, tatuajes y aura ardiente de Fase 2
		if rigObj.EyesPart then
			rigObj.EyesPart.Color = Color3.fromRGB(255, 220, 120)
		end
		if rigObj.TattoosPart then
			rigObj.TattoosPart.Color = Color3.fromRGB(255, 35, 18)
		end
		local p2Light = Instance.new("PointLight")
		p2Light.Color = Color3.fromRGB(255, 55, 20)
		p2Light.Brightness = 4.5
		p2Light.Range = 26
		p2Light.Parent = root

		playShamanChantSound(root, 0.62, 1.2)
		for _, plr in ipairs(Players:GetPlayers()) do
			local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if pr and (pr.Position - root.Position).Magnitude <= LEASH_RANGE then
				Remotes.Get("VendorNotify"):FireClient(plr, {
					Text = "¡FASE II — DESPERTAR DEL UKU PACHA! Sus ataques ahora son IMBLOQUEABLES (¡esquiva!)",
					Success = false,
				})
			end
		end

		broadcastBossHUD(rigObj, true)

		task.spawn(function()
			spawnGroundRing(root.Position - Vector3.new(0, 2.5, 0), 2, 24, Color3.fromRGB(255, 45, 20), 1.1)
			task.wait(1.15)
			if not rigObj.Alive then return end

			-- Onda expansiva de transformación que empuja a todos los jugadores cercanos
			spawnGroundRing(root.Position - Vector3.new(0, 2.5, 0), 3, 28, Color3.fromRGB(255, 165, 35), 0.75)
			Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "GroundWave", Position = root.Position - Vector3.new(0, 2.5, 0), Radius = 24, Theme = "MiniBoss" })
			for _, plr in ipairs(Players:GetPlayers()) do
				local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if pr and (pr.Position - root.Position).Magnitude <= 22 then
					local push = (pr.Position - root.Position) * Vector3.new(1, 0, 1)
					local dir = if push.Magnitude > 0.1 then push.Unit else root.CFrame.LookVector
					pr.AssemblyLinearVelocity = dir * 48 + Vector3.new(0, 18, 0)
				end
			end

			-- Invocar refuerzos rituales al despertar Fase 2
			summonRitualSkeletons(rigObj, container)
			task.wait(1.15)
			if not rigObj.Alive then return end

			hum.WalkSpeed = PHASE2_WALK_SPEED
			model:SetAttribute("Invulnerable", false)
			rigObj.Transitioning = false
			rigObj.State = "Dance"
			rigObj.StateStart = os.clock()
			broadcastBossHUD(rigObj, true)
		end)
	end

	hum.HealthChanged:Connect(function(hp: number)
		if not rigObj.Alive then
			return
		end
		if rigObj.Phase == 1 then
			local p1Hp = math.max(0, hp - PHASE2_HP)
			if rigObj.FillBar then
				rigObj.FillBar.Size = UDim2.new(math.clamp(p1Hp / PHASE1_HP, 0, 1), 0, 1, 0)
			end
			-- Al 50% de Fase 1 -> Invoca 2 Esqueletos Rituales del Chamán
			if not rigObj.Phase1Summoned and p1Hp <= PHASE1_HP * 0.50 and p1Hp > 0 then
				rigObj.Phase1Summoned = true
				task.spawn(summonRitualSkeletons, rigObj, container)
			end
			-- Al vaciar la Barra 1 -> Despierta Fase 2 con segunda barra completa
			if hp <= PHASE2_HP then
				triggerPhase2Awakening()
			else
				broadcastBossHUD(rigObj, true)
			end
		else
			local p2Hp = math.clamp(hp, 0, PHASE2_HP)
			if rigObj.FillBar then
				rigObj.FillBar.Size = UDim2.new(p2Hp / PHASE2_HP, 0, 1, 0)
			end
			broadcastBossHUD(rigObj, true)
		end
	end)

	-- ========================================================================
	-- ANIMACIÓN PROCEDURAL 60 FPS — DANZA CHAMÁNICA INCA / ODOLWA
	-- ========================================================================
	local animConn: RBXScriptConnection? = nil
	animConn = RunService.Heartbeat:Connect(function(dt: number)
		if not rigObj.Alive or not model.Parent or not root.Parent then
			if animConn then
				animConn:Disconnect()
				animConn = nil
			end
			return
		end

		local now = os.clock()
		local elapsed = now - rigObj.StateStart
		local stunUntil = model:GetAttribute("StunUntil")
		-- En Fase 2 es inmune al stun de parry (sus ataques son imbloqueables)
		local isStunned = rigObj.Phase == 1 and type(stunUntil) == "number" and now < stunUntil

		local function setJ(key: string, offset: CFrame, alpha: number)
			local j = rigObj.Joints[key]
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

		local st = rigObj.State
		local speedMult = if rigObj.Phase == 2 then 1.32 else 1.0

		if st == "PhaseTransition" then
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
			rigObj.SpinYaw += dt * math.rad(if rigObj.Phase == 2 then 960 else 780)
			setJ("LowerTorso", CFrame.new(0, -0.25, 0) * CFrame.Angles(0, rigObj.SpinYaw, 0), 0.7)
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

	-- Muerte definitiva (al vencer Fase 2) -> Colapsan acólitos + Entrega Llave de la Linterna
	hum.Died:Connect(function()
		if not rigObj.Alive then
			return
		end
		rigObj.Alive = false
		rigObj.State = "Dead"
		if animConn then
			animConn:Disconnect()
			animConn = nil
		end
		cleanupMinions(rigObj)
		broadcastBossHUD(rigObj, false)

		spawnGroundRing(root.Position - Vector3.new(0, 2.6, 0), 2, 26, Color3.fromRGB(255, 195, 65), 1.0)
		playShamanChantSound(root, 0.5, 1.0)

		for _, plr in ipairs(Players:GetPlayers()) do
			local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if pr and (pr.Position - root.Position).Magnitude <= LEASH_RANGE + 18 then
				local hadKey = plr:GetAttribute("HasLanternKey") == true
				plr:SetAttribute("HasLanternKey", true)
				plr:SetAttribute("DefeatedSupayChaman", true)
				ArmorService.GrantUnlock(plr, "Armor_04_ChamanYachak")
				ProgressionService.AddXP(plr, XP_REWARD)
				GameLoop.AddKillReward(plr, COIN_REWARD)
				task.spawn(PlayerDataService.SavePlayer, plr)

				Remotes.Get("VendorNotify"):FireClient(plr, {
					Text = if hadKey
						then string.format("¡Supay Chamán derrotado! +%d XP | +%d Monedas", XP_REWARD, COIN_REWARD)
						else string.format("¡Obtuviste la LLAVE DE LA LINTERNA! Sube al Piso 4 para enfrentar a La Tunda. (+%d XP)", XP_REWARD),
					Success = true,
				})
			end
		end

		Debris:AddItem(model, 2.4)
		activeGuardian = nil

		task.delay(RESPAWN_SECONDS, function()
			if container.Parent then
				activeGuardian = spawnGuardian(spawnPos, container)
			end
		end)
	end)

	-- ========================================================================
	-- IA DE COMBATE DIFÍCIL DE 2 FASES (ODOLWA + CASTIGO IMBLOQUEABLE EN FASE 2)
	-- ========================================================================
	task.spawn(function()
		local nextAttackAt = os.clock() + 1.4
		local attackIdx = 0
		local strafeDir = 1
		local nextHopAt = os.clock() + 1.0

		while rigObj.Alive and model.Parent and root.Parent do
			if rigObj.Transitioning then
				task.wait(0.15)
				continue
			end

			local now = os.clock()
			local isP2 = rigObj.Phase == 2
			local cdScale = if isP2 then 0.70 else 1.0
			local unblockable = isP2 -- Fase 2: sin parry ni bloqueo (solo esquive con i-frames)

			local stunUntil = model:GetAttribute("StunUntil")
			if not isP2 and type(stunUntil) == "number" and now < stunUntil then
				hum:MoveTo(root.Position)
				task.wait(0.2)
				continue
			end

			local targetPlr, targetRoot, dist = findNearestPlayer(root.Position, AGGRO_RANGE)
			if not targetPlr or not targetRoot or (root.Position - rigObj.HomePos).Magnitude > LEASH_RANGE then
				rigObj.State = "Dance"
				if (root.Position - rigObj.HomePos).Magnitude > 6 then
					hum:MoveTo(rigObj.HomePos)
				end
				task.wait(0.35)
				continue
			end

			local flatTarget = Vector3.new(targetRoot.Position.X, root.Position.Y, targetRoot.Position.Z)
			if (flatTarget - root.Position).Magnitude > 0.5 then
				root.CFrame = root.CFrame:Lerp(CFrame.lookAt(root.Position, flatTarget), 0.35)
			end

			if now >= nextAttackAt and dist <= 32 then
				attackIdx = (attackIdx % 3) + 1

				if attackIdx == 1 and dist <= 19 then
					-- ATAQUE 1: Danza de Estocada Colonial (Fase 2: 3 golpes IMBLOQUEABLES + onda cortante)
					local rightVec = root.CFrame.RightVector * strafeDir
					strafeDir = -strafeDir
					root.AssemblyLinearVelocity = rightVec * (if isP2 then 34 else 28) + Vector3.new(0, 15, 0)
					playShamanChantSound(root, if isP2 then 1.38 else 1.25, 0.75)
					if isP2 then
						spawnGroundRing(root.Position - Vector3.new(0, 2.5, 0), 1, 9, Color3.fromRGB(255, 25, 25), 0.35)
					end
					task.wait(if isP2 then 0.20 else 0.24)
					if not rigObj.Alive or rigObj.Transitioning then continue end

					-- Golpe 1: Estocada rápida
					rigObj.State = "Thrust"
					rigObj.StateStart = os.clock()
					if rigObj.SwordPart then
						Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SwingTrail", Part = rigObj.SwordPart, Theme = "MiniBoss", Duration = 0.4 })
					end
					local lungeDir = (Vector3.new(targetRoot.Position.X, root.Position.Y, targetRoot.Position.Z) - root.Position)
					if lungeDir.Magnitude > 0.2 then
						root.CFrame = CFrame.lookAt(root.Position, root.Position + lungeDir.Unit)
						root.AssemblyLinearVelocity = lungeDir.Unit * (if isP2 then 38 else 32)
					end
					task.wait(0.24)
					if rigObj.Alive and not rigObj.Transitioning and targetRoot.Parent then
						if (targetRoot.Position - root.Position).Magnitude <= 14.0 then
							CombatService.ResolveIncomingEnemyHit(targetPlr, model, if isP2 then 34 else 26, unblockable)
						end
					end

					-- Golpe 2: Tajo horizontal
					task.wait(0.16)
					if not rigObj.Alive or rigObj.Transitioning then continue end
					rigObj.State = "Sweep"
					rigObj.StateStart = os.clock()
					if rigObj.SwordPart then
						Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SwingTrail", Part = rigObj.SwordPart, Theme = "MiniBoss", Duration = 0.42 })
					end
					task.wait(0.24)
					if rigObj.Alive and not rigObj.Transitioning and targetRoot.Parent then
						if (targetRoot.Position - root.Position).Magnitude <= 15.0 then
							CombatService.ResolveIncomingEnemyHit(targetPlr, model, if isP2 then 38 else 30, unblockable)
						end
					end

					-- EXTRA FASE 2: 3er Golpe Cruzado Imbloqueable + Onda de Fuego Ritual hacia el jugador
					if isP2 and rigObj.Alive and not rigObj.Transitioning and targetRoot.Parent then
						task.wait(0.16)
						rigObj.State = "CrossSlash"
						rigObj.StateStart = os.clock()
						local aimDir = (Vector3.new(targetRoot.Position.X, root.Position.Y, targetRoot.Position.Z) - root.Position)
						local fDir = if aimDir.Magnitude > 0.1 then aimDir.Unit else root.CFrame.LookVector
						root.CFrame = CFrame.lookAt(root.Position, root.Position + fDir)
						fireRitualFlame(root.Position + fDir * 3 + Vector3.new(0, 1.5, 0), fDir, model, 36, true)
						task.wait(0.24)
						if rigObj.Alive and targetRoot.Parent and (targetRoot.Position - root.Position).Magnitude <= 16.0 then
							CombatService.ResolveIncomingEnemyHit(targetPlr, model, 42, true)
						end
					end

					rigObj.State = "Dance"
					rigObj.StateStart = os.clock()
					nextAttackAt = os.clock() + (2.2 * cdScale)
				elseif attackIdx == 2 then
					-- ATAQUE 2: Salto del Chamán (Fase 2: DOBLE SALTO encadenado IMBLOQUEABLE)
					local leaps = if isP2 then 2 else 1
					for leapNum = 1, leaps do
						if not rigObj.Alive or rigObj.Transitioning or not targetRoot.Parent then break end
						rigObj.State = "LeapCharge"
						rigObj.StateStart = os.clock()
						hum:MoveTo(root.Position)
						playShamanChantSound(root, if leapNum == 2 then 1.15 else 0.92, 0.85)
						local landingSpot = targetRoot.Position
						local warnCol = if isP2 then Color3.fromRGB(255, 22, 22) else Color3.fromRGB(255, 65, 35)
						spawnGroundRing(landingSpot - Vector3.new(0, 2.5, 0), 2, if isP2 then 17 else 14, warnCol, 0.45)
						task.wait(if leapNum == 2 then 0.34 else 0.44)
						if not rigObj.Alive or rigObj.Transitioning then break end

						rigObj.State = "LeapAir"
						rigObj.StateStart = os.clock()
						local toLand = Vector3.new(landingSpot.X - root.Position.X, 0, landingSpot.Z - root.Position.Z)
						local horizDist = math.min(toLand.Magnitude, 34)
						local horizDir = if toLand.Magnitude > 0.2 then toLand.Unit else root.CFrame.LookVector
						root.CFrame = CFrame.lookAt(root.Position, root.Position + horizDir)
						root.AssemblyLinearVelocity = horizDir * (horizDist * 1.72) + Vector3.new(0, 50, 0)

						task.wait(0.55)
						if rigObj.Alive and not rigObj.Transitioning then
							local radius = if isP2 then 18 else 16
							local impactPos = root.Position - Vector3.new(0, 2.6, 0)
							spawnGroundRing(impactPos, 2, radius, Color3.fromRGB(255, 165, 38), 0.55)
							Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "GroundWave", Position = impactPos, Radius = radius, Theme = "MiniBoss" })
							local slamDmg = if isP2 then (if leapNum == 2 then 48 else 42) else 38
							for _, plr in ipairs(Players:GetPlayers()) do
								local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
								if pr and (pr.Position - root.Position).Magnitude <= radius + 0.5 then
									CombatService.ResolveIncomingEnemyHit(plr, model, slamDmg, unblockable)
								end
							end
						end
					end

					rigObj.State = "Dance"
					rigObj.StateStart = os.clock()
					nextAttackAt = os.clock() + (2.8 * cdScale)
				else
					-- ATAQUE 3: Canto + Giro Ritual del Sol (Fase 2: IMBLOQUEABLE + 6 llamas en espiral)
					rigObj.State = "Chant"
					rigObj.StateStart = os.clock()
					hum:MoveTo(root.Position)
					playShamanChantSound(root, if isP2 then 0.72 else 0.78, 0.95)
					spawnGroundRing(root.Position - Vector3.new(0, 2.5, 0), 2, 14, if isP2 then Color3.fromRGB(255, 30, 20) else Color3.fromRGB(255, 200, 60), 0.62)
					task.wait(if isP2 then 0.52 else 0.65)
					if not rigObj.Alive or rigObj.Transitioning then continue end

					rigObj.State = "Spin"
					rigObj.StateStart = os.clock()
					rigObj.SpinYaw = 0
					local spinDur = if isP2 then 1.65 else 1.35
					if rigObj.SwordPart then
						Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SwingTrail", Part = rigObj.SwordPart, Theme = "MiniBoss", Duration = spinDur })
					end

					local spinEnd = os.clock() + spinDur
					local nextTick = os.clock()
					local flameCount = 0
					while rigObj.Alive and not rigObj.Transitioning and os.clock() < spinEnd do
						if not isP2 and type(model:GetAttribute("StunUntil")) == "number" and os.clock() < (model:GetAttribute("StunUntil") :: number) then
							break
						end
						if targetRoot.Parent then
							hum:MoveTo(targetRoot.Position)
						end
						if os.clock() >= nextTick then
							nextTick = os.clock() + (if isP2 then 0.28 else 0.34)
							-- Extra Fase 2: libera llamas rituales en espiral durante el giro
							if isP2 and flameCount < 6 then
								flameCount += 1
								local ang = (flameCount / 6) * math.pi * 2
								local fDir = Vector3.new(math.cos(ang), 0, math.sin(ang))
								fireRitualFlame(root.Position + fDir * 3 + Vector3.new(0, 1.4, 0), fDir, model, 28, true)
							end
							for _, plr in ipairs(Players:GetPlayers()) do
								local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
								if pr and (pr.Position - root.Position).Magnitude <= 14.0 then
									CombatService.ResolveIncomingEnemyHit(plr, model, if isP2 then 24 else 18, unblockable)
								end
							end
						end
						task.wait(0.07)
					end

					-- Breve ventana de castigo tras el giro
					rigObj.State = "Dance"
					rigObj.StateStart = os.clock()
					hum:MoveTo(root.Position)
					task.wait(if isP2 then 0.72 else 0.90)
					nextAttackAt = os.clock() + (2.4 * cdScale)
				end
			else
				-- Danza lateral chamánica (saltos cortos rodeando al jugador)
				if dist > 16 then
					hum:MoveTo(targetRoot.Position)
				elseif now >= nextHopAt then
					nextHopAt = now + (if isP2 then 0.85 else 1.15)
					strafeDir = if math.random() < 0.5 then -strafeDir else strafeDir
					local side = root.CFrame.RightVector * strafeDir
					hum:MoveTo(root.Position + side * 12)
					root.AssemblyLinearVelocity = side * (if isP2 then 24 else 18) + Vector3.new(0, 15, 0)
				end
			end

			task.wait(0.16)
		end
	end)

	return rigObj
end

function IncaGuardianService.Init()
	-- DESACTIVADO TEMPORALMENTE: Supay Chamán NO debe spawnear en ninguna parte del mapa todavía.
	-- Se archiva inactivo en ServerStorage.InactiveNPCs y se limpia cualquier instancia previa en Workspace.
	task.defer(function()
		local old = Workspace:FindFirstChild("IncaGuardianArena")
		if old then
			old:Destroy()
		end
		for _, child in ipairs(Workspace:GetDescendants()) do
			if child:IsA("Model") and (child.Name == "SupayChaman" or child.Name == "SupayChaman_Guardian") then
				child:Destroy()
			end
		end

		-- Mantener Supay Chamán archivado (desactivado en esta versión); todo el código de 2 fases queda preservado arriba
		local assets = ReplicatedStorage:FindFirstChild("Assets")
		local enemies = assets and assets:FindFirstChild("Enemies")
		if enemies then
			local inactiveFolder = ServerStorage:FindFirstChild("InactiveNPCs")
			if not inactiveFolder then
				inactiveFolder = Instance.new("Folder")
				inactiveFolder.Name = "InactiveNPCs"
				inactiveFolder.Parent = ServerStorage
			end
			for _, name in ipairs({ "SupayChaman", "SupayChaman_Guardian" }) do
				local tpl = enemies:FindFirstChild(name)
				if tpl then
					tpl.Parent = inactiveFolder
				end
			end
		end

		activeGuardian = nil
		print("[IncaGuardianService] Supay Chamán DESACTIVADO y archivado en ServerStorage.InactiveNPCs (no spawnea en el mapa).")
	end)
end

return IncaGuardianService
