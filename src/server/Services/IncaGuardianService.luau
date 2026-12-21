--!strict
-- IncaGuardianService.luau — "Supay Chamán — Guardián de la Llave" (Piso 2 de la Basílica)
-- Demonio con cráneo astado, tatuajes incas emisivos, vestimenta roja andina y espada colonial española (s. XVIII-XIX).
-- Movimientos y combate inspirados en Odolwa (Majora's Mask) / chamán inca:
--   - Danza chamánica rítmica (rebotes en cuclillas, balanceo ritual, saltos laterales)
--   - Ataque 1: Danza de Estocada Colonial (finta lateral + estocada + tajo amplio parryable)
--   - Ataque 2: Salto del Chamán (salto aéreo sobre el jugador + onda sísmica rojo-dorada)
--   - Ataque 3: Giro Ritual del Sol (canto chamánico + torbellino giratorio 360° con espada)
-- Recompensa: Llave de la Linterna (HasLanternKey = true) + 260 XP + 240 monedas.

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
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))

local IncaGuardianService = {}

local MAX_HP = 780
local WALK_SPEED = 18
local XP_REWARD = 260
local COIN_REWARD = 240
local TARGET_HEIGHT_STUDS = 11.2 -- ~3.15 m
local AGGRO_RANGE = 56
local LEASH_RANGE = 75
local RESPAWN_SECONDS = 75

type JointRef = {
	Motor: Motor6D,
	BaseC0: CFrame,
}

type ShamanState = "Dance" | "Thrust" | "Sweep" | "LeapCharge" | "LeapAir" | "Chant" | "Spin" | "Stun" | "Dead"

type GuardianRig = {
	Model: Model,
	Root: BasePart,
	Humanoid: Humanoid,
	HomePos: Vector3,
	SwordPart: BasePart?,
	Joints: { [string]: JointRef },
	State: ShamanState,
	StateStart: number,
	Alive: boolean,
	SpinYaw: number,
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

local function createOverheadBar(adornee: BasePart, humanoid: Humanoid)
	local bb = Instance.new("BillboardGui")
	bb.Name = "GuardianHealthBar"
	bb.Size = UDim2.new(0, 240, 0, 50)
	bb.StudsOffset = Vector3.new(0, 7.2, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 120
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

	humanoid.HealthChanged:Connect(function(hp)
		fill.Size = UDim2.new(math.clamp(hp / math.max(1, humanoid.MaxHealth), 0, 1), 0, 1, 0)
	end)
end

-- Regla 8: Pintado directo por MeshPart y emisivos separados si el modelo llega gris/sin textura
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
	ring.Transparency = 0.25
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
	s.RollOffMaxDistance = 85
	s.Parent = root
	s:Play()
	Debris:AddItem(s, 3.0)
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
	-- Fallback sobre Piso 2 si el nombre varía
	local rayOrigin = Vector3.new(3000, 165, -134.8)
	local hit = Workspace:Raycast(rayOrigin, Vector3.new(0, -25, 0))
	if hit then
		return hit.Position
	end
	return Vector3.new(3000, 154, -134.8)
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
		warn("[IncaGuardianService] Prefab ReplicatedStorage.Assets.Enemies.SupayChaman aún no importado. Importa assets/exports/SupayChaman.fbx en Studio para activar al Guardián.")
		return nil
	end

	local model = Instance.new("Model")
	model.Name = "SupayChaman_Guardian"
	model:SetAttribute("IsEnemy", true)
	model:SetAttribute("IsMiniBoss", true)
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
	hum.MaxHealth = MAX_HP
	hum.Health = MAX_HP
	hum.WalkSpeed = WALK_SPEED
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

	-- Alinear pies exactamente al suelo y mirar hacia +Z (hacia la entrada de la galería)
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

	-- Emisivos y espada soldados a sus partes padre para que sigan el Motor6D exacto
	if eyes and head then
		weldPart(head, eyes)
		bound[eyes] = true
	end
	if tattoos and upperTorso then
		weldPart(upperTorso, tattoos)
		bound[tattoos] = true
	end
	if swordGuard and rLowerArm then
		weldPart(rLowerArm, swordGuard)
		bound[swordGuard] = true
	end
	if swordBlade and (swordGuard or rLowerArm) then
		weldPart((swordGuard or rLowerArm) :: BasePart, swordBlade)
		bound[swordBlade] = true
	end

	-- Cualquier pieza extra se suelda al root para que nada se caiga
	for _, d in ipairs(visual:GetDescendants()) do
		if d:IsA("BasePart") and not bound[d] then
			weldPart(root, d)
			bound[d] = true
		end
	end

	createOverheadBar(root, hum)
	model.Parent = container

	local rigObj: GuardianRig = {
		Model = model,
		Root = root,
		Humanoid = hum,
		HomePos = spawnPos,
		SwordPart = swordBlade or swordGuard or rLowerArm,
		Joints = joints,
		State = "Dance",
		StateStart = os.clock(),
		Alive = true,
		SpinYaw = 0,
	}

	-- ========================================================================
	-- ANIMACIÓN PROCEDURAL 60 FPS — DANZA CHAMÁNICA INCA / ODOLWA (MAJORA'S MASK)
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
		local isStunned = type(stunUntil) == "number" and now < stunUntil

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
		if st == "Dance" then
			-- Cadencia tribal tipo Odolwa: rebotes en cuclillas rítmicos + balanceo de chamán
			local beat = now * 7.2
			local stomp = math.abs(math.sin(beat))
			local sway = math.sin(beat * 0.5)
			local crouchY = -0.55 + stomp * 0.65

			setJ("LowerTorso", CFrame.new(sway * 0.35, crouchY, 0) * CFrame.Angles(math.rad(10), math.rad(sway * 18), math.rad(sway * 6)), 0.24)
			setJ("UpperTorso", CFrame.Angles(math.rad(12 + stomp * 6), math.rad(-sway * 22), math.rad(-sway * 8)), 0.24)
			setJ("Head", CFrame.Angles(math.rad(-14 + math.sin(beat) * 10), math.rad(sway * 26), math.rad(math.sin(beat * 0.5) * 12)), 0.26)

			-- Brazo izquierdo: gesto chamánico rítmico hacia arriba/abajo
			setJ("LeftUpperArm", CFrame.Angles(math.rad(-55 - stomp * 35), math.rad(20), math.rad(-28 - sway * 16)), 0.24)
			setJ("LeftLowerArm", CFrame.Angles(math.rad(-48 - math.sin(beat) * 20), 0, 0), 0.24)

			-- Brazo derecho: espada colonial española en guardia alta lista para estocada/danza
			setJ("RightUpperArm", CFrame.Angles(math.rad(-68 - stomp * 22), math.rad(-18), math.rad(32 + sway * 14)), 0.24)
			setJ("RightLowerArm", CFrame.Angles(math.rad(-32 + math.sin(beat) * 14), 0, 0), 0.24)

			-- Piernas pisoteando al ritmo chamánico
			local lLift = math.max(0, math.sin(beat))
			local rLift = math.max(0, -math.sin(beat))
			setJ("LeftUpperLeg", CFrame.Angles(math.rad(-22 - lLift * 36), 0, math.rad(-8)), 0.26)
			setJ("LeftLowerLeg", CFrame.Angles(math.rad(28 + lLift * 42), 0, 0), 0.26)
			setJ("RightUpperLeg", CFrame.Angles(math.rad(-22 - rLift * 36), 0, math.rad(8)), 0.26)
			setJ("RightLowerLeg", CFrame.Angles(math.rad(28 + rLift * 42), 0, 0), 0.26)
		elseif st == "Thrust" then
			-- Estocada colonial española rápida hacia adelante
			local p = math.clamp(elapsed / 0.38, 0, 1)
			local thrust = if p < 0.4 then (p / 0.4) else (1 - (p - 0.4) / 0.6)
			setJ("LowerTorso", CFrame.new(0, -0.35, -thrust * 0.8) * CFrame.Angles(math.rad(18), math.rad(-28 * thrust), 0), 0.35)
			setJ("UpperTorso", CFrame.Angles(math.rad(22 * thrust), math.rad(42 * thrust), 0), 0.35)
			setJ("RightUpperArm", CFrame.Angles(math.rad(-95 * thrust - 25), math.rad(-10), math.rad(12)), 0.4)
			setJ("RightLowerArm", CFrame.Angles(math.rad(-8), 0, 0), 0.4)
			setJ("LeftUpperArm", CFrame.Angles(math.rad(25), 0, math.rad(-42)), 0.3)
		elseif st == "Sweep" then
			-- Tajo amplio horizontal con espada española
			local p = math.clamp(elapsed / 0.42, 0, 1)
			local swing = -75 + p * 165
			setJ("UpperTorso", CFrame.Angles(math.rad(16), math.rad(swing * 0.55), 0), 0.38)
			setJ("RightUpperArm", CFrame.Angles(math.rad(-82), math.rad(swing * 0.7), math.rad(48)), 0.42)
			setJ("RightLowerArm", CFrame.Angles(math.rad(-14), 0, 0), 0.42)
		elseif st == "LeapCharge" then
			-- Agachado profundo antes del Salto del Chamán (Odolwa)
			setJ("LowerTorso", CFrame.new(0, -1.25, 0.25) * CFrame.Angles(math.rad(28), 0, 0), 0.28)
			setJ("UpperTorso", CFrame.Angles(math.rad(32), 0, 0), 0.28)
			setJ("RightUpperArm", CFrame.Angles(math.rad(-145), 0, math.rad(24)), 0.28)
			setJ("LeftUpperArm", CFrame.Angles(math.rad(-135), 0, math.rad(-24)), 0.28)
			setJ("LeftUpperLeg", CFrame.Angles(math.rad(-58), 0, 0), 0.28)
			setJ("LeftLowerLeg", CFrame.Angles(math.rad(78), 0, 0), 0.28)
			setJ("RightUpperLeg", CFrame.Angles(math.rad(-58), 0, 0), 0.28)
			setJ("RightLowerLeg", CFrame.Angles(math.rad(78), 0, 0), 0.28)
		elseif st == "LeapAir" then
			-- En el aire bajando la espada con toda fuerza
			local p = math.clamp(elapsed / 0.55, 0, 1)
			setJ("LowerTorso", CFrame.new(0, 0.2, 0) * CFrame.Angles(math.rad(12 + p * 24), 0, 0), 0.3)
			setJ("UpperTorso", CFrame.Angles(math.rad(-20 + p * 70), 0, 0), 0.32)
			setJ("RightUpperArm", CFrame.Angles(math.rad(-160 + p * 140), 0, math.rad(15)), 0.35)
			setJ("LeftUpperArm", CFrame.Angles(math.rad(-120 + p * 95), 0, math.rad(-28)), 0.32)
		elseif st == "Chant" then
			-- Canto ritual chamánico con brazos alzados y cabeza vibrante
			local vib = math.sin(now * 28)
			setJ("LowerTorso", CFrame.new(0, -0.35, 0) * CFrame.Angles(math.rad(-8), 0, 0), 0.22)
			setJ("UpperTorso", CFrame.Angles(math.rad(-18), 0, math.rad(vib * 6)), 0.24)
			setJ("Head", CFrame.Angles(math.rad(-28), math.rad(vib * 12), 0), 0.28)
			setJ("RightUpperArm", CFrame.Angles(math.rad(-155), 0, math.rad(35 + vib * 10)), 0.25)
			setJ("LeftUpperArm", CFrame.Angles(math.rad(-155), 0, math.rad(-35 - vib * 10)), 0.25)
		elseif st == "Spin" then
			-- Giro Ritual del Sol (360° veloz estilo Odolwa con espada extendida)
			rigObj.SpinYaw += dt * math.rad(780)
			setJ("LowerTorso", CFrame.new(0, -0.25, 0) * CFrame.Angles(0, rigObj.SpinYaw, 0), 0.65)
			setJ("UpperTorso", CFrame.Angles(math.rad(14), 0, 0), 0.35)
			setJ("RightUpperArm", CFrame.Angles(math.rad(-88), 0, math.rad(78)), 0.45)
			setJ("RightLowerArm", CFrame.Angles(math.rad(-6), 0, 0), 0.45)
			setJ("LeftUpperArm", CFrame.Angles(math.rad(-75), 0, math.rad(-72)), 0.45)
		end

		-- Cola demoníaca articulada latiendo con el ritmo
		local tw = math.sin(now * 6.5)
		setJ("Tail_1", CFrame.Angles(math.rad(8), math.rad(tw * 24), 0), 0.22)
		setJ("Tail_2", CFrame.Angles(math.rad(10), math.rad(math.sin(now * 6.5 - 0.7) * 30), 0), 0.22)
		setJ("Tail_3", CFrame.Angles(math.rad(12), math.rad(math.sin(now * 6.5 - 1.4) * 36), 0), 0.22)
	end)

	-- Muerte del Guardián -> Entrega HasLanternKey a todos los jugadores en la arena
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

		spawnGroundRing(root.Position - Vector3.new(0, 2.6, 0), 2, 22, Color3.fromRGB(255, 195, 65), 0.9)
		playShamanChantSound(root, 0.55, 0.9)

		for _, plr in ipairs(Players:GetPlayers()) do
			local ch = plr.Character
			local pr = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
			if pr and (pr.Position - root.Position).Magnitude <= LEASH_RANGE + 15 then
				local hadKey = plr:GetAttribute("HasLanternKey") == true
				plr:SetAttribute("HasLanternKey", true)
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

		Debris:AddItem(model, 2.2)
		activeGuardian = nil

		-- Respawn para futuras rondas / otros jugadores
		task.delay(RESPAWN_SECONDS, function()
			if container.Parent then
				activeGuardian = spawnGuardian(spawnPos, container)
			end
		end)
	end)

	-- ========================================================================
	-- IA DE COMBATE TIPO ODOLWA / CHAMÁN INCA
	-- ========================================================================
	task.spawn(function()
		local nextAttackAt = os.clock() + 1.5
		local attackIdx = 0
		local strafeDir = 1
		local nextHopAt = os.clock() + 1.2

		while rigObj.Alive and model.Parent and root.Parent do
			local now = os.clock()
			local stunUntil = model:GetAttribute("StunUntil")
			if type(stunUntil) == "number" and now < stunUntil then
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

			-- Encarar suavemente al jugador durante la danza
			local flatTarget = Vector3.new(targetRoot.Position.X, root.Position.Y, targetRoot.Position.Z)
			if (flatTarget - root.Position).Magnitude > 0.5 then
				root.CFrame = root.CFrame:Lerp(CFrame.lookAt(root.Position, flatTarget), 0.32)
			end

			if now >= nextAttackAt and dist <= 28 then
				attackIdx = (attackIdx % 3) + 1

				if attackIdx == 1 and dist <= 17 then
					-- ATAQUE 1: Danza de Estocada Colonial (finta lateral + estocada + tajo amplio)
					local rightVec = root.CFrame.RightVector * strafeDir
					strafeDir = -strafeDir
					root.AssemblyLinearVelocity = rightVec * 28 + Vector3.new(0, 14, 0)
					playShamanChantSound(root, 1.25, 0.65)
					task.wait(0.24)
					if not rigObj.Alive then break end

					-- Golpe 1: Estocada rápida
					rigObj.State = "Thrust"
					rigObj.StateStart = os.clock()
					if rigObj.SwordPart then
						Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SwingTrail", Part = rigObj.SwordPart, Theme = "MiniBoss", Duration = 0.4 })
					end
					local lungeDir = (Vector3.new(targetRoot.Position.X, root.Position.Y, targetRoot.Position.Z) - root.Position)
					if lungeDir.Magnitude > 0.2 then
						root.CFrame = CFrame.lookAt(root.Position, root.Position + lungeDir.Unit)
						root.AssemblyLinearVelocity = lungeDir.Unit * 32
					end
					task.wait(0.26)
					if rigObj.Alive and targetRoot.Parent and not (type(model:GetAttribute("StunUntil")) == "number" and os.clock() < (model:GetAttribute("StunUntil") :: number)) then
						if (targetRoot.Position - root.Position).Magnitude <= 13.5 then
							CombatService.ResolveIncomingEnemyHit(targetPlr, model, 26)
						end
					end

					-- Golpe 2: Tajo horizontal colonial
					task.wait(0.18)
					if not rigObj.Alive then break end
					rigObj.State = "Sweep"
					rigObj.StateStart = os.clock()
					if rigObj.SwordPart then
						Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SwingTrail", Part = rigObj.SwordPart, Theme = "MiniBoss", Duration = 0.45 })
					end
					task.wait(0.26)
					if rigObj.Alive and targetRoot.Parent and not (type(model:GetAttribute("StunUntil")) == "number" and os.clock() < (model:GetAttribute("StunUntil") :: number)) then
						if (targetRoot.Position - root.Position).Magnitude <= 14.5 then
							CombatService.ResolveIncomingEnemyHit(targetPlr, model, 30)
						end
					end

					rigObj.State = "Dance"
					rigObj.StateStart = os.clock()
					nextAttackAt = os.clock() + 2.3
				elseif attackIdx == 2 then
					-- ATAQUE 2: Salto del Chamán (salto Odolwa aéreo + onda sísmica rojo-dorada)
					rigObj.State = "LeapCharge"
					rigObj.StateStart = os.clock()
					hum:MoveTo(root.Position)
					playShamanChantSound(root, 0.95, 0.8)
					local landingSpot = targetRoot.Position
					spawnGroundRing(landingSpot - Vector3.new(0, 2.5, 0), 2, 14, Color3.fromRGB(255, 65, 35), 0.55)
					task.wait(0.45)
					if not rigObj.Alive then break end

					rigObj.State = "LeapAir"
					rigObj.StateStart = os.clock()
					local toLand = Vector3.new(landingSpot.X - root.Position.X, 0, landingSpot.Z - root.Position.Z)
					local horizDist = math.min(toLand.Magnitude, 30)
					local horizDir = if toLand.Magnitude > 0.2 then toLand.Unit else root.CFrame.LookVector
					root.CFrame = CFrame.lookAt(root.Position, root.Position + horizDir)
					root.AssemblyLinearVelocity = horizDir * (horizDist * 1.65) + Vector3.new(0, 48, 0)

					task.wait(0.58)
					if rigObj.Alive then
						local impactPos = root.Position - Vector3.new(0, 2.6, 0)
						spawnGroundRing(impactPos, 2, 16, Color3.fromRGB(255, 170, 45), 0.55)
						Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "GroundWave", Position = impactPos, Radius = 16, Theme = "MiniBoss" })
						for _, plr in ipairs(Players:GetPlayers()) do
							local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
							if pr and (pr.Position - root.Position).Magnitude <= 16.5 then
								CombatService.ResolveIncomingEnemyHit(plr, model, 38)
							end
						end
					end

					rigObj.State = "Dance"
					rigObj.StateStart = os.clock()
					nextAttackAt = os.clock() + 3.0
				else
					-- ATAQUE 3: Canto Ritual + Giro del Sol (torbellino 360° estilo Odolwa)
					rigObj.State = "Chant"
					rigObj.StateStart = os.clock()
					hum:MoveTo(root.Position)
					playShamanChantSound(root, 0.78, 0.9)
					spawnGroundRing(root.Position - Vector3.new(0, 2.5, 0), 2, 13, Color3.fromRGB(255, 200, 60), 0.65)
					task.wait(0.65)
					if not rigObj.Alive then break end

					rigObj.State = "Spin"
					rigObj.StateStart = os.clock()
					rigObj.SpinYaw = 0
					if rigObj.SwordPart then
						Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SwingTrail", Part = rigObj.SwordPart, Theme = "MiniBoss", Duration = 1.35 })
					end

					local spinEnd = os.clock() + 1.35
					local nextTick = os.clock()
					while rigObj.Alive and os.clock() < spinEnd do
						if type(model:GetAttribute("StunUntil")) == "number" and os.clock() < (model:GetAttribute("StunUntil") :: number) then
							break
						end
						if targetRoot.Parent then
							hum:MoveTo(targetRoot.Position)
						end
						if os.clock() >= nextTick then
							nextTick = os.clock() + 0.34
							for _, plr in ipairs(Players:GetPlayers()) do
								local pr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
								if pr and (pr.Position - root.Position).Magnitude <= 13.5 then
									CombatService.ResolveIncomingEnemyHit(plr, model, 18)
								end
							end
						end
						task.wait(0.08)
					end

					-- Ventana de castigo breve tras el giro
					rigObj.State = "Dance"
					rigObj.StateStart = os.clock()
					hum:MoveTo(root.Position)
					task.wait(0.9)
					nextAttackAt = os.clock() + 2.6
				end
			else
				-- Danza lateral chamánica (saltos cortos rodeando al jugador estilo Odolwa)
				if dist > 16 then
					hum:MoveTo(targetRoot.Position)
				elseif now >= nextHopAt then
					nextHopAt = now + 1.15
					strafeDir = if math.random() < 0.5 then -strafeDir else strafeDir
					local side = root.CFrame.RightVector * strafeDir
					local dest = root.Position + side * 11
					hum:MoveTo(dest)
					root.AssemblyLinearVelocity = side * 18 + Vector3.new(0, 14, 0)
				end
			end

			task.wait(0.18)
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
