--!strict
-- ProceduralAnimator.luau — Motor de animaciones procedurales 60 FPS (Motor6D.C0 + curvas ease-in/ease-out)
-- Soporta:
--   - Enemigos (Idle vivo + Head tracking + Walk/Chase con peso + 3 ataques telegráficos + Hit-Reaction + Parry Stun + Muerte fluida)
--   - Vendedores (Respiración sutil + seguimiento de cabeza hacia jugador cercano + gesto de saludo al abrir tienda)
-- Cero AnimationId externos y cero memory leaks (limpieza automática en Destroying y Heartbeat único compartido).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ProceduralAnimator = {}

export type AttackType = "QuickSlash" | "OverheadSlam" | "LungeThrust"

type JointEntry = {
	Motor: Motor6D,
	BaseC0: CFrame,
	CurrentOffset: CFrame,
}

type RigJoints = {
	LowerTorso: JointEntry?,
	UpperTorso: JointEntry?,
	Head: JointEntry?,
	IronHalo: JointEntry?,
	LeftUpperArm: JointEntry?,
	LeftLowerArm: JointEntry?,
	RightUpperArm: JointEntry?,
	RightLowerArm: JointEntry?,
	LeftUpperLeg: JointEntry?,
	LeftLowerLeg: JointEntry?,
	RightUpperLeg: JointEntry?,
	RightLowerLeg: JointEntry?,
}

type ActiveEnemy = {
	Model: Model,
	Root: BasePart,
	Joints: RigJoints,
	Phase: number,
	AttackType: AttackType,
	AttackStart: number,
	AttackDuration: number,
	IsAttacking: boolean,
	HitReactUntil: number,
	ParryStunUntil: number,
	VictoryUntil: number,
	DeathStart: number?,
}

type ActiveVendor = {
	Model: Model,
	RootPos: Vector3,
	RootLook: Vector3,
	Head: Instance?,
	Torso: Instance?,
	HeadBaseCF: CFrame?,
	TorsoBaseCF: CFrame?,
	Phase: number,
	GreetUntil: number,
}

local activeEnemies: { [Model]: ActiveEnemy } = {}
local activeVendors: { [Model]: ActiveVendor } = {}
local heartbeatConn: RBXScriptConnection? = nil

-- Curvas suaves de interpolación (ease-in / ease-out)
local function smoothstep(t: number): number
	local c = math.clamp(t, 0, 1)
	return c * c * (3 - 2 * c)
end

local function easeOutCubic(t: number): number
	local c = math.clamp(t, 0, 1)
	local inv = 1 - c
	return 1 - inv * inv * inv
end

local function resolvePart(visual: Instance, exactName: string, partialFallback: string?): BasePart?
	local found = visual:FindFirstChild(exactName, true)
	if found then
		if found:IsA("BasePart") then
			return found
		end
		local inner = found:FindFirstChildWhichIsA("BasePart", true)
		if inner then
			return inner
		end
	end
	if partialFallback then
		for _, d in ipairs(visual:GetDescendants()) do
			if d:IsA("BasePart") then
				local parentName = d.Parent and d.Parent.Name or ""
				if string.find(d.Name, partialFallback, 1, true) or string.find(parentName, partialFallback, 1, true) then
					return d
				end
			end
		end
	end
	return nil
end

local function makeMotor6D(part0: BasePart, part1: BasePart, jointWorldPos: Vector3, motorName: string): Motor6D
	local jointCF = CFrame.new(jointWorldPos)
	local m = Instance.new("Motor6D")
	m.Name = motorName
	m.Part0 = part0
	m.Part1 = part1
	m.C0 = part0.CFrame:ToObjectSpace(jointCF)
	m.C1 = part1.CFrame:ToObjectSpace(jointCF)
	m.Parent = part0
	return m
end

local function weldPart(part0: BasePart, part1: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = part0
	w.Part1 = part1
	w.Parent = part0
end

local function topCenter(part: BasePart): Vector3
	return part.Position + Vector3.new(0, part.Size.Y * 0.42, 0)
end

local function bottomCenter(part: BasePart): Vector3
	return part.Position - Vector3.new(0, part.Size.Y * 0.42, 0)
end

local function findNearestPlayerPos(origin: Vector3, maxRange: number): Vector3?
	local bestPos: Vector3? = nil
	local bestDist = maxRange
	for _, plr in ipairs(Players:GetPlayers()) do
		local ch = plr.Character
		local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if r then
			local d = (r.Position - origin).Magnitude
			if d < bestDist then
				bestDist = d
				bestPos = r.Position
			end
		end
	end
	return bestPos
end

local function lerpJoint(entry: JointEntry?, targetCF: CFrame, alpha: number)
	if entry and entry.Motor.Parent then
		entry.CurrentOffset = entry.CurrentOffset:Lerp(targetCF, alpha)
		entry.Motor.C0 = entry.BaseC0 * entry.CurrentOffset
	end
end

-- ============================================================================
-- REGISTRO DE ENEMIGOS (Rig Motor6D + Animación Viva)
-- ============================================================================
function ProceduralAnimator.RigAndRegisterEnemy(demonModel: Model, root: BasePart, visual: Instance): { string }
	local connectedNames: { string } = {}
	local riggedParts: { [BasePart]: boolean } = { [root] = true }

	local lowerTorso = resolvePart(visual, "Demon_LowerTorso", "LowerTorso")
	local upperTorso = resolvePart(visual, "Demon_UpperTorso", "UpperTorso")
	local head = resolvePart(visual, "Demon_Head", "Head")
	local veil = resolvePart(visual, "Demon_VeilHood", "Veil")
	local halo = resolvePart(visual, "Demon_IronHalo", "Halo")
	local medallion = resolvePart(visual, "Demon_Medallion", "Medallion")
	local beltSkirt = resolvePart(visual, "Demon_BeltAndSkirt", "Belt")

	local lUpperArm = resolvePart(visual, "Demon_LeftUpperArm", "LeftUpperArm")
	local lLowerArm = resolvePart(visual, "Demon_LeftLowerArm", "LeftLowerArm")
	local lHand = resolvePart(visual, "Demon_LeftHand", "LeftHand")
	local rUpperArm = resolvePart(visual, "Demon_RightUpperArm", "RightUpperArm")
	local rLowerArm = resolvePart(visual, "Demon_RightLowerArm", "RightLowerArm")
	local rHand = resolvePart(visual, "Demon_RightHand", "RightHand")
	local lUpperLeg = resolvePart(visual, "Demon_LeftUpperLeg", "LeftUpperLeg")
	local lLowerLeg = resolvePart(visual, "Demon_LeftLowerLeg", "LeftLowerLeg")
	local lFoot = resolvePart(visual, "Demon_LeftFoot", "LeftFoot")
	local rUpperLeg = resolvePart(visual, "Demon_RightUpperLeg", "RightUpperLeg")
	local rLowerLeg = resolvePart(visual, "Demon_RightLowerLeg", "RightLowerLeg")
	local rFoot = resolvePart(visual, "Demon_RightFoot", "RightFoot")

	local joints: RigJoints = {}

	local function bindMotor(p0: BasePart?, p1: BasePart?, pivot: Vector3, jName: string): JointEntry?
		if not p0 or not p1 or p0 == p1 or riggedParts[p1] then
			return nil
		end
		riggedParts[p1] = true
		table.insert(connectedNames, jName .. " -> " .. p1.Name)
		local m = makeMotor6D(p0, p1, pivot, jName)
		return { Motor = m, BaseC0 = m.C0, CurrentOffset = CFrame.identity }
	end

	local function bindWeld(p0: BasePart?, p1: BasePart?, tag: string)
		if not p0 or not p1 or p0 == p1 or riggedParts[p1] then
			return
		end
		riggedParts[p1] = true
		table.insert(connectedNames, tag .. " (Weld) -> " .. p1.Name)
		weldPart(p0, p1)
	end

	local torsoAnchor = lowerTorso or root
	if lowerTorso then
		joints.LowerTorso = bindMotor(root, lowerTorso, lowerTorso.Position, "RootToLowerTorso")
	end
	local chestAnchor = upperTorso or torsoAnchor
	if upperTorso then
		joints.UpperTorso = bindMotor(torsoAnchor, upperTorso, bottomCenter(upperTorso), "WaistJoint")
	end
	if head then
		joints.Head = bindMotor(chestAnchor, head, bottomCenter(head), "NeckJoint")
	end
	if veil then bindWeld(head or chestAnchor, veil, "VeilAttach") end
	if halo then
		joints.IronHalo = bindMotor(head or chestAnchor, halo, halo.Position, "IronHaloSpinJoint")
	end
	if medallion then bindWeld(chestAnchor, medallion, "MedallionAttach") end
	if beltSkirt then bindWeld(torsoAnchor, beltSkirt, "BeltSkirtAttach") end

	if lUpperArm then joints.LeftUpperArm = bindMotor(chestAnchor, lUpperArm, topCenter(lUpperArm), "LeftShoulder") end
	if lLowerArm then joints.LeftLowerArm = bindMotor(lUpperArm or chestAnchor, lLowerArm, topCenter(lLowerArm), "LeftElbow") end
	if lHand then bindWeld(lLowerArm or lUpperArm or chestAnchor, lHand, "LeftWrist") end

	if rUpperArm then joints.RightUpperArm = bindMotor(chestAnchor, rUpperArm, topCenter(rUpperArm), "RightShoulder") end
	if rLowerArm then joints.RightLowerArm = bindMotor(rUpperArm or chestAnchor, rLowerArm, topCenter(rLowerArm), "RightElbow") end
	if rHand then bindWeld(rLowerArm or rUpperArm or chestAnchor, rHand, "RightWrist") end

	if lUpperLeg then joints.LeftUpperLeg = bindMotor(torsoAnchor, lUpperLeg, topCenter(lUpperLeg), "LeftHip") end
	if lLowerLeg then joints.LeftLowerLeg = bindMotor(lUpperLeg or torsoAnchor, lLowerLeg, topCenter(lLowerLeg), "LeftKnee") end
	if lFoot then bindWeld(lLowerLeg or lUpperLeg or torsoAnchor, lFoot, "LeftAnkle") end

	if rUpperLeg then joints.RightUpperLeg = bindMotor(torsoAnchor, rUpperLeg, topCenter(rUpperLeg), "RightHip") end
	if rLowerLeg then joints.RightLowerLeg = bindMotor(rUpperLeg or torsoAnchor, rLowerLeg, topCenter(rLowerLeg), "RightKnee") end
	if rFoot then bindWeld(rLowerLeg or rUpperLeg or torsoAnchor, rFoot, "RightAnkle") end

	for _, d in ipairs(visual:GetDescendants()) do
		if d:IsA("BasePart") and not riggedParts[d] then
			riggedParts[d] = true
			weldPart(chestAnchor, d)
		end
	end

	activeEnemies[demonModel] = {
		Model = demonModel,
		Root = root,
		Joints = joints,
		Phase = math.random() * math.pi * 2,
		AttackType = "QuickSlash",
		AttackStart = 0,
		AttackDuration = 0.80,
		IsAttacking = false,
		HitReactUntil = 0,
		ParryStunUntil = 0,
		VictoryUntil = 0,
		DeathStart = nil,
	}

	demonModel.Destroying:Connect(function()
		activeEnemies[demonModel] = nil
	end)

	ProceduralAnimator._ensureHeartbeat()
	return connectedNames
end

function ProceduralAnimator.TriggerAttack(demonModel: Model, attackType: AttackType?)
	local state = activeEnemies[demonModel]
	if not state or state.DeathStart then
		return
	end
	local kind: AttackType = attackType or "QuickSlash"
	state.AttackType = kind
	state.IsAttacking = true
	state.AttackStart = os.clock()
	if kind == "QuickSlash" then
		state.AttackDuration = 0.80
	elseif kind == "OverheadSlam" then
		state.AttackDuration = 1.25
	else
		state.AttackDuration = 1.00
	end
end

function ProceduralAnimator.TriggerHitReaction(demonModel: Model)
	local state = activeEnemies[demonModel]
	if not state or state.DeathStart then
		return
	end
	state.HitReactUntil = os.clock() + 0.24
end

function ProceduralAnimator.TriggerParryStun(demonModel: Model, duration: number?)
	local state = activeEnemies[demonModel]
	if not state or state.DeathStart then
		return
	end
	state.IsAttacking = false
	state.ParryStunUntil = os.clock() + (duration or 1.4)
end

function ProceduralAnimator.TriggerVictoryPose(demonModel: Model, duration: number?)
	local state = activeEnemies[demonModel]
	if not state or state.DeathStart then
		return
	end
	state.IsAttacking = false
	state.VictoryUntil = os.clock() + (duration or 1.8)
end

function ProceduralAnimator.TriggerDeathCollapse(demonModel: Model)
	local state = activeEnemies[demonModel]
	if not state then
		return
	end
	state.IsAttacking = false
	state.DeathStart = os.clock()
end

-- ============================================================================
-- REGISTRO DE VENDEDORES (Respiración viva + Head tracking + Saludo al abrir tienda)
-- ============================================================================
function ProceduralAnimator.RegisterVendor(npcModel: Model)
	if activeVendors[npcModel] then
		return
	end
	local headInst = npcModel:FindFirstChild("Head", true)
	local torsoInst = npcModel:FindFirstChild("Torso", true) or npcModel:FindFirstChild("UpperTorso", true)
	local rootCF, _ = npcModel:GetBoundingBox()

	activeVendors[npcModel] = {
		Model = npcModel,
		RootPos = rootCF.Position,
		RootLook = rootCF.LookVector,
		Head = headInst,
		Torso = torsoInst,
		HeadBaseCF = if headInst and headInst:IsA("BasePart")
			then headInst.CFrame
			elseif headInst and headInst:IsA("Model") then headInst:GetPivot()
			else nil,
		TorsoBaseCF = if torsoInst and torsoInst:IsA("BasePart")
			then torsoInst.CFrame
			elseif torsoInst and torsoInst:IsA("Model") then torsoInst:GetPivot()
			else nil,
		Phase = math.random() * math.pi * 2,
		GreetUntil = 0,
	}

	npcModel.Destroying:Connect(function()
		activeVendors[npcModel] = nil
	end)

	ProceduralAnimator._ensureHeartbeat()
end

function ProceduralAnimator.TriggerVendorGreet(npcModel: Model)
	local v = activeVendors[npcModel]
	if v then
		v.GreetUntil = os.clock() + 0.90
	end
end

-- ============================================================================
-- LOOP ÚNICO 60 FPS (RunService.Heartbeat)
-- ============================================================================
function ProceduralAnimator._ensureHeartbeat()
	if heartbeatConn then
		return
	end
	heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock()
		local lerpAlpha = math.clamp(dt * 13, 0.06, 0.45)

		-- 1. ENEMIGOS
		for model, state in pairs(activeEnemies) do
			if not model.Parent or not state.Root.Parent then
				activeEnemies[model] = nil
				continue
			end

			local j = state.Joints
			local root = state.Root

			-- Halo de hierro giratorio
			if j.IronHalo and j.IronHalo.Motor.Parent then
				local bobY = math.sin(now * 2.1 + state.Phase) * 0.16
				j.IronHalo.Motor.C0 = j.IronHalo.BaseC0 * CFrame.new(0, bobY, 0) * CFrame.Angles(0, 0, now * 0.65)
			end

			-- A. MUERTE DRAMÁTICA FLUIDA (cae de rodillas y colapsa al suelo en 0.95s)
			if state.DeathStart then
				local p = smoothstep((now - state.DeathStart) / 0.95)
				lerpJoint(j.LowerTorso, CFrame.new(0, -2.6 * p, -0.6 * p) * CFrame.Angles(math.rad(-75 * p), 0, math.rad(12 * p)), math.clamp(dt * 10, 0.1, 0.4))
				lerpJoint(j.UpperTorso, CFrame.Angles(math.rad(-25 * p), math.rad(10 * p), 0), math.clamp(dt * 10, 0.1, 0.4))
				lerpJoint(j.Head, CFrame.Angles(math.rad(-35 * p), 0, math.rad(15 * p)), math.clamp(dt * 10, 0.1, 0.4))
				lerpJoint(j.LeftUpperArm, CFrame.Angles(math.rad(-20 * p), 0, math.rad(55 * p)), math.clamp(dt * 10, 0.1, 0.4))
				lerpJoint(j.RightUpperArm, CFrame.Angles(math.rad(15 * p), 0, math.rad(-50 * p)), math.clamp(dt * 10, 0.1, 0.4))
				lerpJoint(j.LeftUpperLeg, CFrame.Angles(math.rad(50 * p), 0, 0), math.clamp(dt * 10, 0.1, 0.4))
				lerpJoint(j.RightUpperLeg, CFrame.Angles(math.rad(40 * p), 0, 0), math.clamp(dt * 10, 0.1, 0.4))
				lerpJoint(j.LeftLowerLeg, CFrame.Angles(math.rad(-85 * p), 0, 0), math.clamp(dt * 10, 0.1, 0.4))
				lerpJoint(j.RightLowerLeg, CFrame.Angles(math.rad(-75 * p), 0, 0), math.clamp(dt * 10, 0.1, 0.4))
				continue
			end

			local vel = root.AssemblyLinearVelocity
			local horizSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
			local walkBlend = math.clamp(horizSpeed / 12.0, 0, 1)

			state.Phase += dt * (2.2 + walkBlend * 5.6)
			local t = state.Phase

			-- Base Idle vivo + Walk/Chase con inclinación de peso y seguimiento de cabeza (Neck)
			local breathY = math.sin(now * 2.4 + state.Phase * 0.2) * 0.10
			local stride = math.sin(t) * walkBlend
			local oppStride = math.sin(t + math.pi) * walkBlend

			-- Head tracking hacia jugador cercano (máximo ±38°)
			local headYaw = 0.0
			local nearPlrPos = findNearestPlayerPos(root.Position, 38)
			if nearPlrPos then
				local localTarget = root.CFrame:PointToObjectSpace(nearPlrPos)
				headYaw = math.clamp(math.atan2(-localTarget.X, -localTarget.Z), math.rad(-38), math.rad(38))
			end

			local lowerCF = CFrame.new(0, breathY + math.abs(stride) * 0.18, 0)
				* CFrame.Angles(walkBlend * math.rad(-8), math.cos(t) * math.rad(5) * walkBlend, 0)
			local upperCF = CFrame.Angles(math.rad(-6 * walkBlend) + math.sin(now * 2.4) * math.rad(3.0), -math.cos(t) * math.rad(8) * walkBlend, 0)
			local headCF = CFrame.Angles(math.rad(-6 * walkBlend) + math.sin(now * 1.9) * math.rad(3.0), headYaw, 0)

			local lHipCF = CFrame.Angles(math.rad(30 * stride), 0, 0)
			local rHipCF = CFrame.Angles(math.rad(30 * oppStride), 0, 0)
			local lKneeCF = CFrame.Angles(math.rad(-math.max(0, -stride) * 38), 0, 0)
			local rKneeCF = CFrame.Angles(math.rad(-math.max(0, -oppStride) * 38), 0, 0)

			-- Balanceo asimétrico (brazo derecho más pesado por el espadón)
			local lShCF = CFrame.Angles(math.rad(22 * oppStride) + math.sin(now * 2.0) * math.rad(4), 0, math.rad(8))
			local lElCF = CFrame.Angles(math.rad(16 + math.abs(oppStride) * 16), 0, 0)
			local rShCF = CFrame.Angles(math.rad(14 * stride - 14) + math.sin(now * 2.0) * math.rad(3), 0, math.rad(-8))
			local rElCF = CFrame.Angles(math.rad(24 + math.abs(stride) * 10), 0, 0)

			local activeAlpha = lerpAlpha

			-- B. PARRY STUN (1.4s brazos abiertos hacia atrás perdiendo equilibrio)
			if now < state.ParryStunUntil then
				local wobble = math.sin(now * 14) * math.rad(6)
				upperCF = CFrame.Angles(math.rad(24), wobble, 0)
				headCF = CFrame.Angles(math.rad(22), -wobble * 1.5, math.rad(10))
				lShCF = CFrame.Angles(math.rad(-35), math.rad(-20), math.rad(58))
				rShCF = CFrame.Angles(math.rad(-30), math.rad(25), math.rad(-58))
				rElCF = CFrame.Angles(math.rad(18), 0, 0)
				activeAlpha = math.clamp(dt * 18, 0.14, 0.6)

			-- C. POSE DE VICTORIA
			elseif now < state.VictoryUntil then
				upperCF = CFrame.Angles(math.rad(16), 0, 0)
				headCF = CFrame.Angles(math.rad(20), 0, 0)
				rShCF = CFrame.Angles(math.rad(165), math.rad(-10), math.rad(-12))
				rElCF = CFrame.Angles(math.rad(14), 0, 0)
				lShCF = CFrame.Angles(math.rad(42), math.rad(12), math.rad(30))

			-- D. 3 ATAQUES DISTINTOS CON ANTICIPACIÓN SUAVE
			elseif state.IsAttacking then
				local elapsed = now - state.AttackStart
				activeAlpha = math.clamp(dt * 26, 0.22, 0.78)
				if elapsed >= state.AttackDuration then
					state.IsAttacking = false
				elseif state.AttackType == "QuickSlash" then
					-- 1. Tajo Horizontal Rápido (0.35s giro torso atrás -> 0.18s cruce horizontal + cadera -> 0.27s recovery)
					if elapsed < 0.35 then
						local p = smoothstep(elapsed / 0.35)
						upperCF = CFrame.Angles(math.rad(6 * p), math.rad(-48 * p), 0)
						rShCF = CFrame.Angles(math.rad(55 * p), math.rad(-50 * p), math.rad(-42 * p))
						rElCF = CFrame.Angles(math.rad(34 * p), 0, 0)
						lShCF = CFrame.Angles(math.rad(-20 * p), 0, math.rad(22 * p))
					elseif elapsed < 0.53 then
						local p = easeOutCubic((elapsed - 0.35) / 0.18)
						lowerCF = lowerCF * CFrame.Angles(0, math.rad(-18 + 38 * p), 0)
						upperCF = CFrame.Angles(math.rad(-10 * p), math.rad(-48 + 105 * p), 0)
						rShCF = CFrame.Angles(math.rad(55 + 15 * p), math.rad(-50 + 115 * p), math.rad(-42 + 60 * p))
						rElCF = CFrame.Angles(math.rad(34 - 22 * p), 0, 0)
					else
						local p = smoothstep((elapsed - 0.53) / 0.27)
						upperCF = CFrame.Angles(math.rad(-10 * (1 - p)), math.rad(57 * (1 - p)), 0)
						rShCF = CFrame.Angles(math.rad(70 * (1 - p)), math.rad(65 * (1 - p)), math.rad(18 * (1 - p)))
					end

				elseif state.AttackType == "OverheadSlam" then
					-- 2. Golpe Vertical Pesado (0.65s alza bien alto -> 0.18s impacto aplastante -> 0.42s recovery)
					if elapsed < 0.65 then
						local p = smoothstep(elapsed / 0.65)
						upperCF = CFrame.Angles(math.rad(24 * p), math.rad(-18 * p), 0)
						headCF = CFrame.Angles(math.rad(16 * p), headYaw * 0.5, 0)
						rShCF = CFrame.Angles(math.rad(165 * p), math.rad(-15 * p), math.rad(-16 * p))
						lShCF = CFrame.Angles(math.rad(130 * p), math.rad(22 * p), math.rad(16 * p))
						rElCF = CFrame.Angles(math.rad(32 * p), 0, 0)
					elseif elapsed < 0.83 then
						local p = easeOutCubic((elapsed - 0.65) / 0.18)
						lowerCF = CFrame.new(0, -0.55 * p, 0) * CFrame.Angles(math.rad(-16 * p), 0, 0)
						upperCF = CFrame.Angles(math.rad(24 - 62 * p), math.rad(-18 + 34 * p), 0)
						rShCF = CFrame.Angles(math.rad(165 - 235 * p), math.rad(-15 + 24 * p), math.rad(-16 + 20 * p))
						lShCF = CFrame.Angles(math.rad(130 - 155 * p), 0, math.rad(22))
						rElCF = CFrame.Angles(math.rad(32 - 24 * p), 0, 0)
					else
						local p = smoothstep((elapsed - 0.83) / 0.42)
						lowerCF = CFrame.new(0, -0.55 * (1 - p), 0) * CFrame.Angles(math.rad(-16 * (1 - p)), 0, 0)
						upperCF = CFrame.Angles(math.rad(-38 * (1 - p)), math.rad(16 * (1 - p)), 0)
						rShCF = CFrame.Angles(math.rad(-70 * (1 - p)), 0, 0)
					end

				else
					-- 3. Estocada / Embestida (0.45s agachado preparando impulso -> 0.22s estocada al frente -> 0.33s recovery)
					if elapsed < 0.45 then
						local p = smoothstep(elapsed / 0.45)
						lowerCF = CFrame.new(0, -0.65 * p, 0.35 * p) * CFrame.Angles(math.rad(-18 * p), math.rad(-25 * p), 0)
						upperCF = CFrame.Angles(math.rad(-14 * p), math.rad(-32 * p), 0)
						rShCF = CFrame.Angles(math.rad(-28 * p), math.rad(-15 * p), math.rad(-24 * p))
						rElCF = CFrame.Angles(math.rad(68 * p), 0, 0)
						lShCF = CFrame.Angles(math.rad(48 * p), 0, math.rad(18 * p))
					elseif elapsed < 0.67 then
						local p = easeOutCubic((elapsed - 0.45) / 0.22)
						lowerCF = CFrame.new(0, -0.25, -0.85 * p) * CFrame.Angles(math.rad(-22 * p), math.rad(22 * p), 0)
						upperCF = CFrame.Angles(math.rad(-24 * p), math.rad(32 * p), 0)
						rShCF = CFrame.Angles(math.rad(92 * p), math.rad(8 * p), math.rad(-6 * p))
						rElCF = CFrame.Angles(math.rad(68 - 64 * p), 0, 0)
						lShCF = CFrame.Angles(math.rad(-35 * p), 0, math.rad(26))
					else
						local p = smoothstep((elapsed - 0.67) / 0.33)
						lowerCF = CFrame.new(0, -0.25 * (1 - p), -0.85 * (1 - p))
						upperCF = CFrame.Angles(math.rad(-24 * (1 - p)), math.rad(32 * (1 - p)), 0)
						rShCF = CFrame.Angles(math.rad(92 * (1 - p)), 0, 0)
					end
				end
			end

			-- E. HIT-REACTION (Stagger breve superpuesto sin romper ataques pesados)
			if now < state.HitReactUntil then
				upperCF = upperCF * CFrame.Angles(math.rad(18), math.rad(-10), 0)
				headCF = headCF * CFrame.Angles(math.rad(22), 0, math.rad(10))
				activeAlpha = math.clamp(dt * 28, 0.25, 0.8)
			end

			lerpJoint(j.LowerTorso, lowerCF, lerpAlpha)
			lerpJoint(j.UpperTorso, upperCF, activeAlpha)
			lerpJoint(j.Head, headCF, lerpAlpha)
			lerpJoint(j.LeftUpperArm, lShCF, activeAlpha)
			lerpJoint(j.LeftLowerArm, lElCF, activeAlpha)
			lerpJoint(j.RightUpperArm, rShCF, activeAlpha)
			lerpJoint(j.RightLowerArm, rElCF, activeAlpha)
			lerpJoint(j.LeftUpperLeg, lHipCF, lerpAlpha)
			lerpJoint(j.LeftLowerLeg, lKneeCF, lerpAlpha)
			lerpJoint(j.RightUpperLeg, rHipCF, lerpAlpha)
			lerpJoint(j.RightLowerLeg, rKneeCF, lerpAlpha)
		end

		-- 2. VENDEDORES (Respiración viva + seguimiento de cabeza + gesto de saludo)
		for npc, v in pairs(activeVendors) do
			if not npc.Parent then
				activeVendors[npc] = nil
				continue
			end
			local breath = math.sin(now * 2.1 + v.Phase) * 0.06
			local greetPitch = 0.0
			if now < v.GreetUntil then
				local gp = 1 - ((v.GreetUntil - now) / 0.90)
				greetPitch = math.sin(gp * math.pi) * math.rad(-14)
			end

			local targetYaw = math.sin(now * 0.9 + v.Phase) * math.rad(5)
			local nearPlr = findNearestPlayerPos(v.RootPos, 24)
			if nearPlr then
				local toP = Vector3.new(nearPlr.X - v.RootPos.X, 0, nearPlr.Z - v.RootPos.Z)
				if toP.Magnitude > 0.5 then
					local flatLook = Vector3.new(v.RootLook.X, 0, v.RootLook.Z).Unit
					local crossY = flatLook:Cross(toP.Unit).Y
					local dot = math.clamp(flatLook:Dot(toP.Unit), -1, 1)
					local ang = math.atan2(crossY, dot)
					targetYaw = math.clamp(ang, math.rad(-42), math.rad(42))
				end
			end

			if v.Torso and v.TorsoBaseCF and v.Torso.Parent then
				local tCF = v.TorsoBaseCF * CFrame.new(0, breath, 0) * CFrame.Angles(greetPitch * 0.45, 0, 0)
				if v.Torso:IsA("BasePart") then
					v.Torso.CFrame = v.Torso.CFrame:Lerp(tCF, lerpAlpha)
				elseif v.Torso:IsA("Model") then
					v.Torso:PivotTo(tCF)
				end
			end

			if v.Head and v.HeadBaseCF and v.Head.Parent then
				local hCF = v.HeadBaseCF * CFrame.new(0, breath * 0.9, 0) * CFrame.Angles(greetPitch + math.sin(now * 1.4 + v.Phase) * math.rad(2.5), targetYaw, 0)
				if v.Head:IsA("BasePart") then
					v.Head.CFrame = v.Head.CFrame:Lerp(hCF, lerpAlpha)
				elseif v.Head:IsA("Model") then
					v.Head:PivotTo(hCF)
				end
			end
		end
	end)
end

return ProceduralAnimator
