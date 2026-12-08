--!strict
-- DemonAnimator.luau — Rigging articulado Motor6D + animaciones procedurales suaves (Idle, Walk/Chase, Attack)

local RunService = game:GetService("RunService")

local DemonAnimator = {}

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

type ActiveDemon = {
	Model: Model,
	Root: BasePart,
	Joints: RigJoints,
	Phase: number,
	AttackStart: number,
	AttackDuration: number,
	IsAttacking: boolean,
	VictoryUntil: number,
}

local activeDemons: { [Model]: ActiveDemon } = {}
local heartbeatConn: RBXScriptConnection? = nil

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

-- Construye el rig articulado Motor6D para 01_Demon_Penitent y registra su animación procedural
function DemonAnimator.RigAndRegister(demonModel: Model, root: BasePart, visual: Instance): { string }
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
		return {
			Motor = m,
			BaseC0 = m.C0,
			CurrentOffset = CFrame.identity,
		}
	end

	local function bindWeld(p0: BasePart?, p1: BasePart?, tag: string)
		if not p0 or not p1 or p0 == p1 or riggedParts[p1] then
			return
		end
		riggedParts[p1] = true
		table.insert(connectedNames, tag .. " (Weld) -> " .. p1.Name)
		weldPart(p0, p1)
	end

	-- 1. Columna vertebral: Root -> LowerTorso -> UpperTorso -> Head / Halo / Veil / Medallion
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
	if veil then
		bindWeld(head or chestAnchor, veil, "VeilAttach")
	end
	if halo then
		joints.IronHalo = bindMotor(head or chestAnchor, halo, halo.Position, "IronHaloSpinJoint")
	end
	if medallion then
		bindWeld(chestAnchor, medallion, "MedallionAttach")
	end
	if beltSkirt then
		bindWeld(torsoAnchor, beltSkirt, "BeltSkirtAttach")
	end

	-- 2. Brazo Izquierdo (hombrera con púas + antebrazo + garra)
	if lUpperArm then
		joints.LeftUpperArm = bindMotor(chestAnchor, lUpperArm, topCenter(lUpperArm), "LeftShoulder")
	end
	if lLowerArm then
		joints.LeftLowerArm = bindMotor(lUpperArm or chestAnchor, lLowerArm, topCenter(lLowerArm), "LeftElbow")
	end
	if lHand then
		bindWeld(lLowerArm or lUpperArm or chestAnchor, lHand, "LeftWrist")
	end

	-- 3. Brazo Derecho (esbelto + guantelete que sostiene el espadón)
	if rUpperArm then
		joints.RightUpperArm = bindMotor(chestAnchor, rUpperArm, topCenter(rUpperArm), "RightShoulder")
	end
	if rLowerArm then
		joints.RightLowerArm = bindMotor(rUpperArm or chestAnchor, rLowerArm, topCenter(rLowerArm), "RightElbow")
	end
	if rHand then
		bindWeld(rLowerArm or rUpperArm or chestAnchor, rHand, "RightWrist")
	end

	-- 4. Pierna Izquierda (blindada con rodillera de púa)
	if lUpperLeg then
		joints.LeftUpperLeg = bindMotor(torsoAnchor, lUpperLeg, topCenter(lUpperLeg), "LeftHip")
	end
	if lLowerLeg then
		joints.LeftLowerLeg = bindMotor(lUpperLeg or torsoAnchor, lLowerLeg, topCenter(lLowerLeg), "LeftKnee")
	end
	if lFoot then
		bindWeld(lLowerLeg or lUpperLeg or torsoAnchor, lFoot, "LeftAnkle")
	end

	-- 5. Pierna Derecha (vendas + bota reforzada)
	if rUpperLeg then
		joints.RightUpperLeg = bindMotor(torsoAnchor, rUpperLeg, topCenter(rUpperLeg), "RightHip")
	end
	if rLowerLeg then
		joints.RightLowerLeg = bindMotor(rUpperLeg or torsoAnchor, rLowerLeg, topCenter(rLowerLeg), "RightKnee")
	end
	if rFoot then
		bindWeld(rLowerLeg or rUpperLeg or torsoAnchor, rFoot, "RightAnkle")
	end

	-- Respaldo seguro: cualquier sub-malla adicional queda soldada sin despegarse jamás
	for _, d in ipairs(visual:GetDescendants()) do
		if d:IsA("BasePart") and not riggedParts[d] then
			riggedParts[d] = true
			weldPart(chestAnchor, d)
			table.insert(connectedNames, "ExtraFallback -> " .. d.Name)
		end
	end

	activeDemons[demonModel] = {
		Model = demonModel,
		Root = root,
		Joints = joints,
		Phase = math.random() * math.pi * 2,
		AttackStart = 0,
		AttackDuration = 0.92,
		IsAttacking = false,
		VictoryUntil = 0,
	}

	demonModel.Destroying:Connect(function()
		activeDemons[demonModel] = nil
	end)

	DemonAnimator._ensureHeartbeat()
	return connectedNames
end

function DemonAnimator.TriggerAttack(demonModel: Model)
	local state = activeDemons[demonModel]
	if not state then
		return
	end
	state.IsAttacking = true
	state.AttackStart = os.clock()
end

function DemonAnimator.TriggerVictoryPose(demonModel: Model, duration: number?)
	local state = activeDemons[demonModel]
	if not state then
		return
	end
	state.IsAttacking = false
	state.VictoryUntil = os.clock() + (duration or 1.8)
end

-- Actualiza Motor6D.C0 (SÍ replica de Servidor a Cliente, a diferencia de Motor6D.Transform)
local function lerpJoint(entry: JointEntry?, targetCF: CFrame, alpha: number)
	if entry and entry.Motor.Parent then
		entry.CurrentOffset = entry.CurrentOffset:Lerp(targetCF, alpha)
		entry.Motor.C0 = entry.BaseC0 * entry.CurrentOffset
	end
end

function DemonAnimator._ensureHeartbeat()
	if heartbeatConn then
		return
	end
	heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock()
		local lerpAlpha = math.clamp(dt * 12, 0.05, 0.45)

		for model, state in pairs(activeDemons) do
			if not model.Parent or not state.Root.Parent then
				activeDemons[model] = nil
				continue
			end

			local j = state.Joints
			local vel = state.Root.AssemblyLinearVelocity
			local horizSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
			local walkBlend = math.clamp(horizSpeed / 12.0, 0, 1)

			state.Phase += dt * (2.2 + walkBlend * 5.2)
			local t = state.Phase

			-- 1. Halo de hierro: rotación lenta + levitación hipnótica constante (vía C0 para replicación)
			if j.IronHalo and j.IronHalo.Motor.Parent then
				local bobY = math.sin(now * 2.1) * 0.16
				j.IronHalo.Motor.C0 = j.IronHalo.BaseC0 * CFrame.new(0, bobY, 0) * CFrame.Angles(0, 0, now * 0.65)
			end

			-- 2. Base Idle + Walk/Chase
			local breathY = math.sin(now * 2.4) * 0.09
			local stride = math.sin(t) * walkBlend
			local oppStride = math.sin(t + math.pi) * walkBlend

			local lowerCF = CFrame.new(0, breathY + math.abs(stride) * 0.16, 0)
				* CFrame.Angles(walkBlend * math.rad(-5), math.cos(t) * math.rad(4) * walkBlend, 0)
			local upperCF = CFrame.Angles(math.rad(-4 * walkBlend) + math.sin(now * 2.4) * math.rad(2.5), -math.cos(t) * math.rad(7) * walkBlend, 0)
			local headCF = CFrame.Angles(math.rad(-8 * walkBlend) + math.sin(now * 1.8) * math.rad(3), 0, 0)

			-- Piernas: zancada alterna + flexión de rodilla
			local lHipCF = CFrame.Angles(math.rad(28 * stride), 0, 0)
			local rHipCF = CFrame.Angles(math.rad(28 * oppStride), 0, 0)
			local lKneeCF = CFrame.Angles(math.rad(-math.max(0, -stride) * 34), 0, 0)
			local rKneeCF = CFrame.Angles(math.rad(-math.max(0, -oppStride) * 34), 0, 0)

			-- Brazos: contrabalanceo pesado en caminata / amenaza en reposo
			local lShCF = CFrame.Angles(math.rad(18 * oppStride) + math.sin(now * 2.0) * math.rad(4), 0, math.rad(6))
			local lElCF = CFrame.Angles(math.rad(14 + math.abs(oppStride) * 14), 0, 0)
			local rShCF = CFrame.Angles(math.rad(16 * stride - 10) + math.sin(now * 2.0) * math.rad(3), 0, math.rad(-6))
			local rElCF = CFrame.Angles(math.rad(20 + math.abs(stride) * 12), 0, 0)

			-- 3. Pose de remate triunfal cuando mata a un jugador (alza espadón en llamas al cielo 1.8s)
			if now < state.VictoryUntil then
				upperCF = CFrame.Angles(math.rad(14), 0, 0)
				headCF = CFrame.Angles(math.rad(18), 0, 0)
				rShCF = CFrame.Angles(math.rad(165), math.rad(-10), math.rad(-12))
				rElCF = CFrame.Angles(math.rad(14), 0, 0)
				lShCF = CFrame.Angles(math.rad(40), math.rad(12), math.rad(28))
			elseif state.IsAttacking then
				local elapsed = now - state.AttackStart
				if elapsed >= state.AttackDuration then
					state.IsAttacking = false
				elseif elapsed < 0.45 then
					-- Windup telegráfico: alza espadón bien alto hacia atrás
					local p = elapsed / 0.45
					upperCF = CFrame.Angles(math.rad(16 * p), math.rad(-26 * p), 0)
					rShCF = CFrame.Angles(math.rad(135 * p), math.rad(-18 * p), math.rad(-14 * p))
					rElCF = CFrame.Angles(math.rad(38 * p), 0, 0)
					lShCF = CFrame.Angles(math.rad(-25 * p), 0, math.rad(18 * p))
				elseif elapsed < 0.64 then
					-- Tajo descendente rápido con peso
					local p = (elapsed - 0.45) / 0.19
					upperCF = CFrame.Angles(math.rad(16 - 38 * p), math.rad(-26 + 58 * p), 0)
					rShCF = CFrame.Angles(math.rad(135 - 195 * p), math.rad(-18 + 30 * p), math.rad(-14 + 22 * p))
					rElCF = CFrame.Angles(math.rad(38 - 30 * p), 0, 0)
					lShCF = CFrame.Angles(math.rad(-25 + 45 * p), 0, math.rad(18))
				else
					-- Recovery pesado
					local p = (elapsed - 0.64) / (state.AttackDuration - 0.64)
					upperCF = CFrame.Angles(math.rad(-22 * (1 - p)), math.rad(32 * (1 - p)), 0)
					rShCF = CFrame.Angles(math.rad(-60 * (1 - p)), math.rad(12 * (1 - p)), math.rad(8 * (1 - p)))
					rElCF = CFrame.Angles(math.rad(8 + 12 * p), 0, 0)
				end
			end

			local atkAlpha = state.IsAttacking and math.clamp(dt * 24, 0.18, 0.75) or lerpAlpha
			lerpJoint(j.LowerTorso, lowerCF, lerpAlpha)
			lerpJoint(j.UpperTorso, upperCF, atkAlpha)
			lerpJoint(j.Head, headCF, lerpAlpha)
			lerpJoint(j.LeftUpperArm, lShCF, atkAlpha)
			lerpJoint(j.LeftLowerArm, lElCF, atkAlpha)
			lerpJoint(j.RightUpperArm, rShCF, atkAlpha)
			lerpJoint(j.RightLowerArm, rElCF, atkAlpha)
			lerpJoint(j.LeftUpperLeg, lHipCF, lerpAlpha)
			lerpJoint(j.LeftLowerLeg, lKneeCF, lerpAlpha)
			lerpJoint(j.RightUpperLeg, rHipCF, lerpAlpha)
			lerpJoint(j.RightLowerLeg, rKneeCF, lerpAlpha)
		end
	end)
end

return DemonAnimator
