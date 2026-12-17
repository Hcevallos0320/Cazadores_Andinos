--!strict
-- ReplicatedStorage/Modules/ProceduralWeaponAnimator.luau
-- Motor de animaciones R15 reales con TweenService (Quad / Back) + anulación de Transform en Stepped
-- para que las pistas por defecto de Roblox (Idle/Walk) NUNCA tapen el movimiento de espada.
-- Incluye generador de Arcos de Corte 3D (SlashVFX) en media luna y cono perforante para Jugadores y NPCs.

local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local ProceduralWeaponAnimator = {}

export type SlashStyle = "HorizontalRL" | "HorizontalLR" | "DiagonalUp" | "ThrustCone" | "VerticalSlam"

type JointKey = "Waist" | "RightShoulder" | "RightElbow" | "LeftShoulder" | "LeftElbow" | "RightGrip"

type JointSet = {
	Waist: Instance?,
	RightShoulder: Instance?,
	RightElbow: Instance?,
	LeftShoulder: Instance?,
	LeftElbow: Instance?,
	RightGrip: Instance?,
}

type CharAnimState = {
	Character: Model,
	Joints: JointSet,
	BaseC0: { [Instance]: CFrame },
	Targets: { [JointKey]: CFrameValue },
	ActiveTweens: { Tween },
	Equipped: boolean,
	WeaponClass: string,
	IsAttacking: boolean,
	IsBlocking: boolean,
	AttackToken: number,
	SteppedConn: RBXScriptConnection?,
	CleanupConn: RBXScriptConnection?,
}

local JOINT_KEYS: { JointKey } = { "Waist", "RightShoulder", "RightElbow", "LeftShoulder", "LeftElbow", "RightGrip" }
local statesByChar: { [Model]: CharAnimState } = {}

local function getJoint(char: Model, partName: string, jointName: string): Instance?
	local part = char:FindFirstChild(partName)
	if not part then
		return nil
	end
	local j = part:FindFirstChild(jointName)
	if j and (j:IsA("AnimationConstraint") or j:IsA("Motor6D") or j:IsA("Weld")) then
		return j
	end
	return nil
end

local function collectR15Joints(char: Model): JointSet
	return {
		Waist = getJoint(char, "UpperTorso", "Waist"),
		RightShoulder = getJoint(char, "RightUpperArm", "RightShoulder"),
		RightElbow = getJoint(char, "RightLowerArm", "RightElbow"),
		LeftShoulder = getJoint(char, "LeftUpperArm", "LeftShoulder"),
		LeftElbow = getJoint(char, "LeftLowerArm", "LeftElbow"),
		RightGrip = getJoint(char, "RightHand", "RightGrip"),
	}
end

local function ensureBaseC0(st: CharAnimState)
	local joints = collectR15Joints(st.Character)
	st.Joints = joints
	for _, key in ipairs(JOINT_KEYS) do
		local j = (joints :: any)[key] :: Instance?
		if j and not st.BaseC0[j] then
			if j:IsA("Motor6D") then
				st.BaseC0[j] = j.C0
			elseif j:IsA("Weld") then
				st.BaseC0[j] = j.C0
			end
		end
	end
end

local function cancelTweens(st: CharAnimState)
	for _, tw in ipairs(st.ActiveTweens) do
		tw:Cancel()
	end
	table.clear(st.ActiveTweens)
end

local function tweenPose(
	st: CharAnimState,
	duration: number,
	style: Enum.EasingStyle,
	dir: Enum.EasingDirection,
	offsets: {
		Waist: CFrame?,
		RSh: CFrame?,
		REl: CFrame?,
		LSh: CFrame?,
		LEl: CFrame?,
		Grip: CFrame?,
	}
)
	ensureBaseC0(st)
	cancelTweens(st)
	local ti = TweenInfo.new(math.max(0.03, duration), style, dir)
	local goalMap: { [JointKey]: CFrame } = {
		Waist = offsets.Waist or CFrame.identity,
		RightShoulder = offsets.RSh or CFrame.identity,
		RightElbow = offsets.REl or CFrame.identity,
		LeftShoulder = offsets.LSh or CFrame.identity,
		LeftElbow = offsets.LEl or CFrame.identity,
		RightGrip = offsets.Grip or CFrame.identity,
	}
	for _, key in ipairs(JOINT_KEYS) do
		local cfVal = st.Targets[key]
		if cfVal then
			local tw = TweenService:Create(cfVal, ti, { Value = goalMap[key] })
			table.insert(st.ActiveTweens, tw)
			tw:Play()
		end
	end
end

local function getIdleOffsets(weaponClass: string): {
	Waist: CFrame,
	RSh: CFrame,
	REl: CFrame,
	LSh: CFrame,
	LEl: CFrame,
	Grip: CFrame,
}
	if weaponClass == "Heavy" then
		-- Pose Dark Souls: arma pesada descansando sobre el hombro derecho
		return {
			Waist = CFrame.Angles(math.rad(-4), math.rad(22), math.rad(2)),
			RSh = CFrame.Angles(math.rad(128), math.rad(-18), math.rad(-14)),
			REl = CFrame.Angles(math.rad(68), 0, 0),
			LSh = CFrame.Angles(math.rad(34), math.rad(22), math.rad(16)),
			LEl = CFrame.Angles(math.rad(50), 0, 0),
			Grip = CFrame.Angles(math.rad(-25), 0, 0),
		}
	elseif weaponClass == "Rapier" then
		-- Pose de esgrima elegante: perfil ladeado y guardia extendida
		return {
			Waist = CFrame.Angles(math.rad(-3), math.rad(36), 0),
			RSh = CFrame.Angles(math.rad(66), math.rad(-14), math.rad(-8)),
			REl = CFrame.Angles(math.rad(28), 0, 0),
			LSh = CFrame.Angles(math.rad(-16), math.rad(28), math.rad(34)),
			LEl = CFrame.Angles(math.rad(58), 0, 0),
			Grip = CFrame.Angles(math.rad(14), 0, 0),
		}
	elseif weaponClass == "Spear" then
		-- Pose de lanza a dos manos
		return {
			Waist = CFrame.Angles(math.rad(-5), math.rad(28), 0),
			RSh = CFrame.Angles(math.rad(52), math.rad(-20), math.rad(-14)),
			REl = CFrame.Angles(math.rad(46), 0, 0),
			LSh = CFrame.Angles(math.rad(68), math.rad(-24), math.rad(-18)),
			LEl = CFrame.Angles(math.rad(42), 0, 0),
			Grip = CFrame.Angles(math.rad(10), 0, 0),
		}
	else
		-- Espada Media: guardia firme de lado
		return {
			Waist = CFrame.Angles(math.rad(-4), math.rad(22), 0),
			RSh = CFrame.Angles(math.rad(44), math.rad(-16), math.rad(-12)),
			REl = CFrame.Angles(math.rad(42), 0, 0),
			LSh = CFrame.Angles(math.rad(26), math.rad(18), math.rad(14)),
			LEl = CFrame.Angles(math.rad(44), 0, 0),
			Grip = CFrame.identity,
		}
	end
end

local function getOrCreateState(char: Model): CharAnimState
	local st = statesByChar[char]
	if st then
		return st
	end

	local targets: { [JointKey]: CFrameValue } = {}
	for _, key in ipairs(JOINT_KEYS) do
		local v = Instance.new("CFrameValue")
		v.Name = "PWA_" .. key
		v.Value = CFrame.identity
		targets[key] = v
	end

	st = {
		Character = char,
		Joints = collectR15Joints(char),
		BaseC0 = {},
		Targets = targets,
		ActiveTweens = {},
		Equipped = false,
		WeaponClass = "MediumSword",
		IsAttacking = false,
		IsBlocking = false,
		AttackToken = 0,
		SteppedConn = nil,
		CleanupConn = nil,
	}
	ensureBaseC0(st)

	-- CLAVE R15 (compatible con AnimationConstraint 2026 + Motor6D + Weld):
	-- En cada Stepped aplicamos los CFrameValue tweeneados directo sobre Transform / C0,
	-- anulando las pistas por defecto del tren superior sin afectar las piernas.
	st.SteppedConn = RunService.Stepped:Connect(function()
		if not st.Equipped or not char.Parent then
			return
		end
		if not st.Joints.RightGrip or not st.Joints.RightGrip.Parent then
			ensureBaseC0(st)
		end
		for _, key in ipairs(JOINT_KEYS) do
			local j = (st.Joints :: any)[key] :: Instance?
			local off = st.Targets[key].Value
			if j and j.Parent then
				if j:IsA("AnimationConstraint") then
					j.Transform = off
				elseif j:IsA("Motor6D") then
					local base = st.BaseC0[j]
					if base then
						j.C0 = base * off
					end
					j.Transform = CFrame.identity
				elseif j:IsA("Weld") then
					local base = st.BaseC0[j]
					if base then
						j.C0 = base * off
					end
				end
			end
		end
	end)

	st.CleanupConn = char.AncestryChanged:Connect(function(_, parent)
		if not parent then
			ProceduralWeaponAnimator.Cleanup(char)
		end
	end)

	statesByChar[char] = st
	return st
end

function ProceduralWeaponAnimator.Equip(char: Model, weaponClass: string)
	local st = getOrCreateState(char)
	st.WeaponClass = weaponClass
	st.Equipped = true
	st.IsAttacking = false
	st.IsBlocking = false
	task.defer(function()
		if not st.Equipped or not char.Parent then
			return
		end
		ensureBaseC0(st)
		tweenPose(st, 0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, getIdleOffsets(st.WeaponClass))
	end)
end

function ProceduralWeaponAnimator.Unequip(char: Model)
	local st = statesByChar[char]
	if not st then
		return
	end
	st.Equipped = false
	st.IsAttacking = false
	st.IsBlocking = false
	st.AttackToken += 1
	cancelTweens(st)
	for _, key in ipairs(JOINT_KEYS) do
		st.Targets[key].Value = CFrame.identity
		local j = (st.Joints :: any)[key] :: Instance?
		if j and j.Parent then
			if j:IsA("AnimationConstraint") then
				j.Transform = CFrame.identity
			elseif j:IsA("Motor6D") and st.BaseC0[j] then
				j.C0 = st.BaseC0[j]
			elseif j:IsA("Weld") and st.BaseC0[j] then
				j.C0 = st.BaseC0[j]
			end
		end
	end
end

function ProceduralWeaponAnimator.SetBlocking(char: Model, blocking: boolean)
	local st = statesByChar[char]
	if not st or not st.Equipped then
		return
	end
	st.IsBlocking = blocking
	st.AttackToken += 1
	st.IsAttacking = false
	if blocking then
		tweenPose(st, 0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, {
			Waist = CFrame.Angles(math.rad(-8), math.rad(-16), 0),
			RSh = CFrame.Angles(math.rad(82), math.rad(46), math.rad(38)),
			REl = CFrame.Angles(math.rad(58), 0, 0),
			LSh = CFrame.Angles(math.rad(56), math.rad(-22), math.rad(-18)),
			LEl = CFrame.Angles(math.rad(62), 0, 0),
			Grip = CFrame.Angles(0, 0, math.rad(45)),
		})
	else
		tweenPose(st, 0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, getIdleOffsets(st.WeaponClass))
	end
end

function ProceduralWeaponAnimator.PlayDodgePose(char: Model)
	local st = statesByChar[char]
	if not st or not st.Equipped then
		return
	end
	st.AttackToken += 1
	st.IsAttacking = false
	local token = st.AttackToken
	tweenPose(st, 0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, {
		Waist = CFrame.Angles(math.rad(-28), math.rad(24), math.rad(-12)),
		RSh = CFrame.Angles(math.rad(-24), math.rad(-28), math.rad(-32)),
		REl = CFrame.Angles(math.rad(55), 0, 0),
		LSh = CFrame.Angles(math.rad(48), math.rad(22), math.rad(22)),
		LEl = CFrame.Angles(math.rad(60), 0, 0),
		Grip = CFrame.identity,
	})
	task.delay(0.26, function()
		if st.Equipped and st.AttackToken == token and not st.IsBlocking then
			tweenPose(st, 0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, getIdleOffsets(st.WeaponClass))
		end
	end)
end

-- ============================================================================
-- GENERADOR DE ARCOS DE CORTE 3D (SlashVFX) — MEDIA LUNA / CONO PERFORANTE
-- ============================================================================
function ProceduralWeaponAnimator.SpawnSlashVFX(
	originCF: CFrame,
	style: SlashStyle,
	colorA: Color3,
	colorB: Color3,
	scale: number?
)
	local sc = scale or 1.0
	local vfxModel = Instance.new("Model")
	vfxModel.Name = "SlashVFX_Arc"
	vfxModel.Parent = Workspace

	local dur = 0.22

	if style == "ThrustCone" then
		-- Estocada cónica perforante con anillos de aire para Estoque / Lanza
		local core = Instance.new("Part")
		core.Name = "ThrustSpike"
		core.Size = Vector3.new(0.55 * sc, 0.55 * sc, 5.2 * sc)
		core.CFrame = originCF * CFrame.new(0, 0.4, -3.4 * sc)
		core.Color = colorA
		core.Material = Enum.Material.Neon
		core.Transparency = 0.15
		core.Anchored = true
		core.CanCollide = false
		core.CanQuery = false
		core.CastShadow = false
		core.Parent = vfxModel

		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = core

		TweenService:Create(core, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(1.35 * sc, 1.35 * sc, 8.8 * sc),
			CFrame = originCF * CFrame.new(0, 0.4, -5.8 * sc),
			Transparency = 1,
		}):Play()

		-- 2 anillos expansivos de choque alrededor de la estocada
		for i = 1, 2 do
			local ring = Instance.new("Part")
			ring.Shape = Enum.PartType.Cylinder
			ring.Size = Vector3.new(0.18, 1.4 * sc, 1.4 * sc)
			ring.CFrame = originCF * CFrame.new(0, 0.4, -(2.4 + i * 2.1) * sc) * CFrame.Angles(0, math.rad(90), 0)
			ring.Color = if i == 1 then colorA else colorB
			ring.Material = Enum.Material.Neon
			ring.Transparency = 0.22
			ring.Anchored = true
			ring.CanCollide = false
			ring.CanQuery = false
			ring.CastShadow = false
			ring.Parent = vfxModel

			TweenService:Create(ring, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = Vector3.new(0.08, (3.2 + i * 0.9) * sc, (3.2 + i * 0.9) * sc),
				Transparency = 1,
			}):Play()
		end

		Debris:AddItem(vfxModel, dur + 0.08)
		return
	end

	-- Arco en media luna compuesto por 7 segmentos curvos luminosos (se ve nítido desde cualquier ángulo)
	local rollAngle = 0
	local sweepDir = 1
	local arcHeight = 0.35
	if style == "HorizontalRL" then
		rollAngle = math.rad(-10)
		sweepDir = 1
	elseif style == "HorizontalLR" then
		rollAngle = math.rad(12)
		sweepDir = -1
	elseif style == "DiagonalUp" then
		rollAngle = math.rad(-42)
		sweepDir = 1
	elseif style == "VerticalSlam" then
		rollAngle = math.rad(90)
		sweepDir = 1
		arcHeight = 0.8
	end

	local centerCF = originCF * CFrame.new(0, arcHeight, -1.6 * sc) * CFrame.Angles(0, 0, rollAngle)
	local radius = 3.8 * sc
	local segCount = 7
	local arcSpanDeg = if style == "VerticalSlam" then 145 else 132

	for i = 1, segCount do
		local u = (i - 1) / (segCount - 1) -- 0..1
		local taper = math.sin(u * math.pi) -- fino en las puntas, ancho en el centro
		local angDeg = (-arcSpanDeg * 0.5 + u * arcSpanDeg) * sweepDir
		local angRad = math.rad(angDeg)

		-- Posición inicial ligeramente rotada hacia atrás y final barrida hacia adelante
		local startRad = angRad - math.rad(28 * sweepDir)
		local endRad = angRad + math.rad(22 * sweepDir)

		local segLen = (radius * math.rad(arcSpanDeg / segCount)) * 1.28
		local segThick = (0.35 + 1.05 * taper) * sc
		local segH = (0.14 + 0.22 * taper) * sc

		local seg = Instance.new("Part")
		seg.Name = "ArcSeg_" .. tostring(i)
		seg.Size = Vector3.new(segLen, segH, segThick)
		seg.Color = colorA:Lerp(colorB, math.abs(u - 0.5) * 1.6)
		seg.Material = Enum.Material.Neon
		seg.Transparency = 0.16 + (1 - taper) * 0.22
		seg.Anchored = true
		seg.CanCollide = false
		seg.CanQuery = false
		seg.CastShadow = false

		local p0 = centerCF * CFrame.Angles(0, startRad, 0) * CFrame.new(0, 0, -radius * 0.85)
		local p1 = centerCF * CFrame.Angles(0, endRad, 0) * CFrame.new(0, 0, -radius * 1.32)
		seg.CFrame = p0
		seg.Parent = vfxModel

		TweenService:Create(seg, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = p1,
			Size = Vector3.new(segLen * 1.32, segH * 0.45, segThick * 1.45),
			Transparency = 1,
		}):Play()
	end

	-- Si es Remate Vertical, añadir anillo de impacto en el suelo
	if style == "VerticalSlam" then
		local ring = Instance.new("Part")
		ring.Name = "SlamGroundRing"
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(0.28, 2.2 * sc, 2.2 * sc)
		ring.CFrame = originCF * CFrame.new(0, -2.5, -4.6 * sc) * CFrame.Angles(0, 0, math.rad(90))
		ring.Color = colorA
		ring.Material = Enum.Material.Neon
		ring.Transparency = 0.18
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CastShadow = false
		ring.Parent = vfxModel

		TweenService:Create(ring, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.12, 11.5 * sc, 11.5 * sc),
			Transparency = 1,
		}):Play()
	end

	Debris:AddItem(vfxModel, 0.38)
end

-- ============================================================================
-- COMBO DE 4 GOLPES R15 BIEN MARCADOS CON TWEENSERVICE (QUAD / BACK)
-- ============================================================================
function ProceduralWeaponAnimator.PlayComboAttack(
	char: Model,
	weaponClass: string,
	step: number,
	attackSpeed: number,
	colorA: Color3,
	colorB: Color3,
	isLocalPlayer: boolean
)
	local st = getOrCreateState(char)
	st.WeaponClass = weaponClass
	st.Equipped = true
	st.IsBlocking = false
	st.IsAttacking = true
	st.AttackToken += 1
	local token = st.AttackToken

	local spd = math.clamp(attackSpeed, 0.65, 1.75)
	local windupT = 0.08 / spd
	local strikeT = 0.14 / spd
	local recoverT = 0.16 / spd

	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local slashScale = if weaponClass == "Heavy" then 1.38 elseif weaponClass == "Spear" then 1.22 elseif weaponClass == "Rapier" then 0.92 else 1.12

	-- Pequeño impulso táctico hacia adelante solo en el cliente local (fácil de cancelar con Shift)
	local function doSmallStep(speed: number, dur: number)
		if not isLocalPlayer or not root then
			return
		end
		local fwd = root.CFrame.LookVector * Vector3.new(1, 0, 1)
		if fwd.Magnitude < 0.05 then
			return
		end
		fwd = fwd.Unit
		local att = Instance.new("Attachment")
		att.Name = "CombatStepAtt"
		att.Parent = root
		local lv = Instance.new("LinearVelocity")
		lv.Name = "CombatStepVel"
		lv.Attachment0 = att
		lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
		lv.PrimaryTangentAxis = Vector3.new(1, 0, 0)
		lv.SecondaryTangentAxis = Vector3.new(0, 0, 1)
		lv.MaxForce = 22000
		lv.PlaneVelocity = Vector2.new(fwd.X * speed, fwd.Z * speed)
		lv.Parent = root
		Debris:AddItem(lv, dur)
		Debris:AddItem(att, dur + 0.02)
	end

	local clampedStep = ((step - 1) % 4) + 1

	if clampedStep == 1 then
		-- GOLPE 1: Anticipación atrás (0.08s) -> Tajo amplio derecha a izquierda rotando cintura + hombro + muñeca
		tweenPose(st, windupT, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, {
			Waist = CFrame.Angles(math.rad(6), math.rad(-48), 0),
			RSh = CFrame.Angles(math.rad(118), math.rad(-48), math.rad(-42)),
			REl = CFrame.Angles(math.rad(36), 0, 0),
			LSh = CFrame.Angles(math.rad(42), math.rad(-14), math.rad(-10)),
			LEl = CFrame.Angles(math.rad(48), 0, 0),
			Grip = CFrame.Angles(math.rad(-25), 0, math.rad(-22)),
		})
		task.delay(windupT, function()
			if st.AttackToken ~= token or not st.Equipped then
				return
			end
			doSmallStep(15, 0.09)
			if root then
				ProceduralWeaponAnimator.SpawnSlashVFX(root.CFrame, "HorizontalRL", colorA, colorB, slashScale)
			end
			tweenPose(st, strikeT, Enum.EasingStyle.Back, Enum.EasingDirection.Out, {
				Waist = CFrame.Angles(math.rad(-14), math.rad(56), 0),
				RSh = CFrame.Angles(math.rad(34), math.rad(56), math.rad(48)),
				REl = CFrame.Angles(math.rad(10), 0, 0),
				LSh = CFrame.Angles(math.rad(-14), math.rad(32), math.rad(28)),
				LEl = CFrame.Angles(math.rad(52), 0, 0),
				Grip = CFrame.Angles(math.rad(32), 0, math.rad(36)),
			})
		end)
	elseif clampedStep == 2 then
		-- GOLPE 2: Tajo inverso izquierda a derecha con giro de torso
		tweenPose(st, windupT, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, {
			Waist = CFrame.Angles(math.rad(-8), math.rad(58), 0),
			RSh = CFrame.Angles(math.rad(54), math.rad(62), math.rad(52)),
			REl = CFrame.Angles(math.rad(48), 0, 0),
			LSh = CFrame.Angles(math.rad(20), math.rad(34), math.rad(24)),
			LEl = CFrame.Angles(math.rad(45), 0, 0),
			Grip = CFrame.Angles(math.rad(18), 0, math.rad(44)),
		})
		task.delay(windupT, function()
			if st.AttackToken ~= token or not st.Equipped then
				return
			end
			doSmallStep(15, 0.09)
			if root then
				ProceduralWeaponAnimator.SpawnSlashVFX(root.CFrame, "HorizontalLR", colorA, colorB, slashScale)
			end
			tweenPose(st, strikeT, Enum.EasingStyle.Back, Enum.EasingDirection.Out, {
				Waist = CFrame.Angles(math.rad(-10), math.rad(-54), 0),
				RSh = CFrame.Angles(math.rad(78), math.rad(-52), math.rad(-56)),
				REl = CFrame.Angles(math.rad(10), 0, 0),
				LSh = CFrame.Angles(math.rad(36), math.rad(-22), math.rad(-18)),
				LEl = CFrame.Angles(math.rad(44), 0, 0),
				Grip = CFrame.Angles(math.rad(28), 0, math.rad(-38)),
			})
		end)
	elseif clampedStep == 3 then
		-- GOLPE 3: Estocada recta perforante (Rapier/Spear) O Corte diagonal ascendente (Espadas/Pesadas)
		local isThrust = (weaponClass == "Rapier" or weaponClass == "Spear")
		if isThrust then
			tweenPose(st, windupT, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, {
				Waist = CFrame.Angles(math.rad(6), math.rad(58), 0),
				RSh = CFrame.Angles(math.rad(36), math.rad(-28), math.rad(-14)),
				REl = CFrame.Angles(math.rad(92), 0, 0),
				LSh = CFrame.Angles(math.rad(-18), math.rad(36), math.rad(38)),
				LEl = CFrame.Angles(math.rad(56), 0, 0),
				Grip = CFrame.Angles(math.rad(22), 0, 0),
			})
			task.delay(windupT, function()
				if st.AttackToken ~= token or not st.Equipped then
					return
				end
				doSmallStep(20, 0.11)
				if root then
					ProceduralWeaponAnimator.SpawnSlashVFX(root.CFrame, "ThrustCone", colorA, colorB, slashScale)
				end
				tweenPose(st, strikeT, Enum.EasingStyle.Back, Enum.EasingDirection.Out, {
					Waist = CFrame.Angles(math.rad(-22), math.rad(-22), 0),
					RSh = CFrame.Angles(math.rad(102), math.rad(12), math.rad(4)),
					REl = CFrame.Angles(math.rad(4), 0, 0),
					LSh = CFrame.Angles(math.rad(-38), math.rad(36), math.rad(44)),
					LEl = CFrame.Angles(math.rad(36), 0, 0),
					Grip = CFrame.Angles(math.rad(48), 0, 0),
				})
			end)
		else
			tweenPose(st, windupT, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, {
				Waist = CFrame.Angles(math.rad(-20), math.rad(46), 0),
				RSh = CFrame.Angles(math.rad(-22), math.rad(46), math.rad(36)),
				REl = CFrame.Angles(math.rad(42), 0, 0),
				LSh = CFrame.Angles(math.rad(22), math.rad(24), math.rad(18)),
				LEl = CFrame.Angles(math.rad(50), 0, 0),
				Grip = CFrame.Angles(math.rad(-18), 0, math.rad(24)),
			})
			task.delay(windupT, function()
				if st.AttackToken ~= token or not st.Equipped then
					return
				end
				doSmallStep(17, 0.10)
				if root then
					ProceduralWeaponAnimator.SpawnSlashVFX(root.CFrame, "DiagonalUp", colorA, colorB, slashScale)
				end
				tweenPose(st, strikeT, Enum.EasingStyle.Back, Enum.EasingDirection.Out, {
					Waist = CFrame.Angles(math.rad(16), math.rad(-48), 0),
					RSh = CFrame.Angles(math.rad(152), math.rad(-32), math.rad(-42)),
					REl = CFrame.Angles(math.rad(12), 0, 0),
					LSh = CFrame.Angles(math.rad(42), math.rad(-20), math.rad(-14)),
					LEl = CFrame.Angles(math.rad(38), 0, 0),
					Grip = CFrame.Angles(math.rad(36), 0, math.rad(-26)),
				})
			end)
		end
	else
		-- GOLPE 4 (REMATE): Elevación alta del brazo + golpe descendente pesado con impacto al suelo
		local heavyWind = windupT * 1.45
		tweenPose(st, heavyWind, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, {
			Waist = CFrame.Angles(math.rad(24), math.rad(-10), 0),
			RSh = CFrame.Angles(math.rad(174), math.rad(-8), math.rad(-12)),
			REl = CFrame.Angles(math.rad(24), 0, 0),
			LSh = CFrame.Angles(math.rad(158), math.rad(20), math.rad(14)),
			LEl = CFrame.Angles(math.rad(28), 0, 0),
			Grip = CFrame.Angles(math.rad(-32), 0, 0),
		})
		task.delay(heavyWind, function()
			if st.AttackToken ~= token or not st.Equipped then
				return
			end
			doSmallStep(20, 0.11)
			if root then
				ProceduralWeaponAnimator.SpawnSlashVFX(root.CFrame, "VerticalSlam", colorA, colorB, slashScale * 1.15)
			end
			tweenPose(st, strikeT * 1.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out, {
				Waist = CFrame.Angles(math.rad(-32), math.rad(18), 0),
				RSh = CFrame.Angles(math.rad(-42), math.rad(14), math.rad(10)),
				REl = CFrame.Angles(math.rad(8), 0, 0),
				LSh = CFrame.Angles(math.rad(-26), math.rad(-12), math.rad(14)),
				LEl = CFrame.Angles(math.rad(16), 0, 0),
				Grip = CFrame.Angles(math.rad(48), 0, 0),
			})
		end)
		windupT = heavyWind
		strikeT *= 1.15
	end

	-- Retorno suave a la pose Idle de combate
	task.delay(windupT + strikeT + 0.04, function()
		if st.AttackToken == token and st.Equipped and not st.IsBlocking then
			st.IsAttacking = false
			tweenPose(st, recoverT, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, getIdleOffsets(st.WeaponClass))
		end
	end)
end

function ProceduralWeaponAnimator.Cleanup(char: Model)
	local st = statesByChar[char]
	if not st then
		return
	end
	cancelTweens(st)
	for _, cfVal in pairs(st.Targets) do
		cfVal:Destroy()
	end
	if st.SteppedConn then
		st.SteppedConn:Disconnect()
	end
	if st.CleanupConn then
		st.CleanupConn:Disconnect()
	end
	statesByChar[char] = nil
end

return ProceduralWeaponAnimator
