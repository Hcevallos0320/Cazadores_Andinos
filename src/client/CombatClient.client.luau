--!strict
-- CombatClient.client.luau — Combate avanzado con Motor6D.C0 puro (CERO AnimationId externos):
--   - Combo 3 golpes [Clic Izq]
--   - Bloqueo/Parry [F o Clic Der] + Riposte automático
--   - Sprint (mantener Shift > 0.22s) + Esquive/Dash (toque rápido Shift <= 0.22s, i-frames en servidor)
--   - Cámara dramática Souls ("HAS CAÍDO EN LA BASÍLICA") cuando te mata un Penitente.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local SoundController = require(script.Parent:WaitForChild("Controllers"):WaitForChild("SoundController"))
local CombatController = require(script.Parent:WaitForChild("Controllers"):WaitForChild("CombatController"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local attackRemote = Remotes.Get("SwordAttack")
local feedbackRemote = Remotes.Get("CombatFeedback")
local combatStateRemote = Remotes.Get("CombatState")
local parryRemote = Remotes.Get("ParrySuccess")
local executedRemote = Remotes.Get("PlayerExecuted")

local COMBO_WINDOW = 0.90
local comboStep = 0
local lastAttackTime = 0.0

-- Animación procedural de espada / bloqueo / esquive
local swingActive = false
local swingStep = 1
local swingStart = 0.0
local swingDuration = 0.30

local isBlocking = false
local dodgeAnimEnd = 0.0
local lastDodgeTime = 0.0
local DODGE_COOLDOWN = 1.10

-- Sprint + Estamina (Shift)
local shiftHeld = false
local shiftPressTime = 0.0
local isSprinting = false
local stamina = 100.0
player:SetAttribute("Stamina", 100)

-- Sacudida sutil de cámara
local shakeEnd = 0.0
local shakeIntensity = 0.0

-- Cache de BaseC0 originales por Motor6D
local baseC0Map: { [Motor6D]: CFrame } = {}
local activeChar: Model? = nil
local wasSwordEquipped = false

type PlayerJoints = {
	IsR15: boolean,
	Waist: Motor6D?,
	RightShoulder: Motor6D?,
	RightElbow: Motor6D?,
	LeftShoulder: Motor6D?,
	LeftElbow: Motor6D?,
}

local function cacheAndGetJoints(char: Model): PlayerJoints
	local function getMotor(partName: string, motorName: string): Motor6D?
		local part = char:FindFirstChild(partName)
		if part then
			local m = part:FindFirstChild(motorName)
			if m and m:IsA("Motor6D") then
				if not baseC0Map[m] then
					baseC0Map[m] = m.C0
				end
				return m
			end
		end
		return nil
	end

	local r15Right = getMotor("RightUpperArm", "RightShoulder")
	if r15Right then
		return {
			IsR15 = true,
			Waist = getMotor("UpperTorso", "Waist"),
			RightShoulder = r15Right,
			RightElbow = getMotor("RightLowerArm", "RightElbow"),
			LeftShoulder = getMotor("LeftUpperArm", "LeftShoulder"),
			LeftElbow = getMotor("LeftLowerArm", "LeftElbow"),
		}
	end

	return {
		IsR15 = false,
		Waist = getMotor("HumanoidRootPart", "RootJoint"),
		RightShoulder = getMotor("Torso", "Right Shoulder"),
		RightElbow = nil,
		LeftShoulder = getMotor("Torso", "Left Shoulder"),
		LeftElbow = nil,
	}
end

local function restoreBaseC0(joints: PlayerJoints)
	for _, m in ipairs({ joints.Waist, joints.RightShoulder, joints.RightElbow, joints.LeftShoulder, joints.LeftElbow }) do
		if m and m.Parent and baseC0Map[m] then
			m.C0 = baseC0Map[m]
		end
	end
end

local function applyOffset(motor: Motor6D?, offsetCF: CFrame, alpha: number)
	if not motor or not motor.Parent then
		return
	end
	local base = baseC0Map[motor]
	if not base then
		base = motor.C0
		baseC0Map[motor] = base
	end
	motor.C0 = motor.C0:Lerp(base * offsetCF, alpha)
end

local function stopToolNoneTrack(char: Model)
	local hum = char:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if not animator then
		return
	end
	for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
		if string.find(string.lower(track.Name), "tool", 1, true) then
			track:Stop(0.05)
		end
	end
end

local function lerpCF(a: CFrame, b: CFrame, t: number): CFrame
	return a:Lerp(b, math.clamp(t, 0, 1))
end

local function clearExistingImpulses(root: BasePart)
	for _, child in ipairs(root:GetChildren()) do
		if child:IsA("LinearVelocity") and child.Name == "CombatDashVel" then
			child:Destroy()
		elseif child:IsA("Attachment") and child.Name == "CombatDashAtt" then
			child:Destroy()
		end
	end
end

local function applyPlaneImpulse(char: Model, dir: Vector3, speed: number, duration: number)
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	clearExistingImpulses(root)

	local flat = Vector3.new(dir.X, 0, dir.Z)
	flat = if flat.Magnitude > 0.01 then flat.Unit else Vector3.new(0, 0, -1)

	local att = Instance.new("Attachment")
	att.Name = "CombatDashAtt"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Name = "CombatDashVel"
	lv.Attachment0 = att
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lv.PrimaryTangentAxis = Vector3.new(1, 0, 0)
	lv.SecondaryTangentAxis = Vector3.new(0, 0, 1)
	lv.MaxForce = 48000
	lv.PlaneVelocity = Vector2.new(flat.X * speed, flat.Z * speed)
	lv.Parent = root

	Debris:AddItem(lv, duration)
	Debris:AddItem(att, duration + 0.03)
end

local function performDodgeDash(char: Model)
	local now = os.clock()
	local curStam = tonumber(player:GetAttribute("Stamina")) or stamina
	if now - lastDodgeTime < DODGE_COOLDOWN or curStam < 20 then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root or hum.Health <= 0 then
		return
	end

	-- PRIORIDAD ABSOLUTA (Animation Cancel): cancela ataque/bloqueo y limpia fuerzas previas al instante
	swingActive = false
	if isBlocking then
		isBlocking = false
		combatStateRemote:FireServer({ Action = "BlockEnd" })
	end
	clearExistingImpulses(root)

	lastDodgeTime = now
	stamina = math.max(0, curStam - 20)
	player:SetAttribute("Stamina", math.floor(stamina))
	dodgeAnimEnd = now + 0.28

	-- Dirección WASD si se mueve, o paso atrás (-LookVector) si no presiona WASD
	local moveDir = hum.MoveDirection
	local dashDir = if moveDir.Magnitude > 0.1 then moveDir else -root.CFrame.LookVector
	applyPlaneImpulse(char, dashDir, 54, 0.22)
	combatStateRemote:FireServer({ Action = "Dodge" })
	SoundController.PlaySFX("DodgeWhoosh", 1.0)

	-- Estela de viento/ceniza visible (Trail en HumanoidRootPart solo durante los 0.28 s del Dash)
	local dashTrail = root:FindFirstChild("DashWindTrail") :: Trail?
	if not dashTrail then
		local aTop = Instance.new("Attachment")
		aTop.Name = "DashTrailTop"
		aTop.Position = Vector3.new(0, 1.8, 0)
		aTop.Parent = root
		local aBot = Instance.new("Attachment")
		aBot.Name = "DashTrailBot"
		aBot.Position = Vector3.new(0, -1.8, 0)
		aBot.Parent = root

		local tr = Instance.new("Trail")
		tr.Name = "DashWindTrail"
		tr.Attachment0 = aTop
		tr.Attachment1 = aBot
		tr.Lifetime = 0.24
		tr.MinLength = 0.08
		tr.LightEmission = 0.45
		tr.Color = ColorSequence.new(Color3.fromRGB(232, 236, 240), Color3.fromRGB(150, 155, 165))
		tr.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.22),
			NumberSequenceKeypoint.new(0.6, 0.55),
			NumberSequenceKeypoint.new(1, 1.0),
		})
		tr.Enabled = false
		tr.Parent = root
		dashTrail = tr
	end
	if dashTrail then
		dashTrail.Enabled = true
		task.delay(0.28, function()
			if dashTrail and dashTrail.Parent then
				dashTrail.Enabled = false
			end
		end)
	end

	-- Ráfaga rápida de partículas de aire/ceniza hacia atrás
	local wind = Instance.new("ParticleEmitter")
	wind.Color = ColorSequence.new(Color3.fromRGB(225, 228, 232), Color3.fromRGB(130, 132, 140))
	wind.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.25), NumberSequenceKeypoint.new(1, 0) })
	wind.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.28), NumberSequenceKeypoint.new(1, 1) })
	wind.Lifetime = NumberRange.new(0.20, 0.34)
	wind.Speed = NumberRange.new(6, 14)
	wind.SpreadAngle = Vector2.new(32, 32)
	wind.Rate = 55
	wind.Parent = root
	wind:Emit(14)
	task.delay(0.26, function()
		if wind and wind.Parent then
			wind.Enabled = false
		end
	end)
	Debris:AddItem(wind, 0.55)
end

CombatController.SetDodgeHandler(function()
	if player.Character then
		performDodgeDash(player.Character)
	end
end)

local function showFloatingText(worldPos: Vector3, text: string, color: Color3, textSize: number)
	local anchor = Instance.new("Part")
	anchor.Name = "DamagePopupAnchor"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = CFrame.new(worldPos + Vector3.new(math.random(-12, 12) / 10, 0, math.random(-12, 12) / 10))
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Parent = Workspace

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(0, 180, 0, 48)
	bb.AlwaysOnTop = true
	bb.Parent = anchor

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, 0, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.TextSize = textSize
	lbl.Text = text
	lbl.TextColor3 = color
	lbl.TextStrokeTransparency = 0.2
	lbl.Parent = bb

	TweenService:Create(anchor, TweenInfo.new(0.58, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = anchor.CFrame + Vector3.new(0, 3.2, 0),
	}):Play()
	TweenService:Create(lbl, TweenInfo.new(0.58, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	Debris:AddItem(anchor, 0.68)
end

-- Calcula offsets de C0 para Guardia, Bloqueo, Esquive y Combo de 3 golpes
local function evaluateSwordPose(now: number): (CFrame, CFrame, CFrame, CFrame, CFrame)
	local breath = math.sin(now * 2.6)

	local waist = CFrame.Angles(math.rad(-4), math.rad(16 + breath * 1.5), 0)
	local rSh = CFrame.Angles(math.rad(34 + breath * 2.5), math.rad(-16), math.rad(-14))
	local rEl = CFrame.Angles(math.rad(38), 0, 0)
	local lSh = CFrame.Angles(math.rad(20 - breath * 2.0), math.rad(18), math.rad(14))
	local lEl = CFrame.Angles(math.rad(42), 0, 0)

	-- Inclinación rápida de Esquive/Dash
	if now < dodgeAnimEnd then
		return CFrame.Angles(math.rad(-26), math.rad(22), math.rad(-14)),
			CFrame.Angles(math.rad(-20), math.rad(-25), math.rad(-35)),
			CFrame.Angles(math.rad(55), 0, 0),
			CFrame.Angles(math.rad(45), math.rad(20), math.rad(25)),
			CFrame.Angles(math.rad(60), 0, 0)
	end

	-- Guardia diagonal de Bloqueo / Parry frente al pecho
	if isBlocking then
		return CFrame.Angles(math.rad(-8), math.rad(-14), 0),
			CFrame.Angles(math.rad(78), math.rad(42), math.rad(38)),
			CFrame.Angles(math.rad(54), 0, 0),
			CFrame.Angles(math.rad(55), math.rad(-22), math.rad(-18)),
			CFrame.Angles(math.rad(62), 0, 0)
	end

	if not swingActive then
		return waist, rSh, rEl, lSh, lEl
	end

	local elapsed = now - swingStart
	if elapsed >= swingDuration then
		swingActive = false
		return waist, rSh, rEl, lSh, lEl
	end

	local t = math.clamp(elapsed / swingDuration, 0, 1)
	if swingStep == 1 then
		if t < 0.22 then
			local p = t / 0.22
			waist = lerpCF(waist, CFrame.Angles(math.rad(8), math.rad(-34), 0), p)
			rSh = lerpCF(rSh, CFrame.Angles(math.rad(138), math.rad(-26), math.rad(-32)), p)
			rEl = lerpCF(rEl, CFrame.Angles(math.rad(32), 0, 0), p)
		elseif t < 0.68 then
			local s = math.sin(((t - 0.22) / 0.46) * math.pi * 0.5)
			waist = lerpCF(CFrame.Angles(math.rad(8), math.rad(-34), 0), CFrame.Angles(math.rad(-16), math.rad(46), 0), s)
			rSh = lerpCF(CFrame.Angles(math.rad(138), math.rad(-26), math.rad(-32)), CFrame.Angles(math.rad(-28), math.rad(44), math.rad(40)), s)
			rEl = lerpCF(CFrame.Angles(math.rad(32), 0, 0), CFrame.Angles(math.rad(12), 0, 0), s)
		else
			local p = (t - 0.68) / 0.32
			waist = lerpCF(CFrame.Angles(math.rad(-16), math.rad(46), 0), waist, p)
			rSh = lerpCF(CFrame.Angles(math.rad(-28), math.rad(44), math.rad(40)), rSh, p)
		end
	elseif swingStep == 2 then
		if t < 0.20 then
			local p = t / 0.20
			waist = lerpCF(waist, CFrame.Angles(math.rad(-6), math.rad(50), 0), p)
			rSh = lerpCF(rSh, CFrame.Angles(math.rad(58), math.rad(58), math.rad(48)), p)
			rEl = lerpCF(rEl, CFrame.Angles(math.rad(46), 0, 0), p)
		elseif t < 0.68 then
			local s = math.sin(((t - 0.20) / 0.48) * math.pi * 0.5)
			waist = lerpCF(CFrame.Angles(math.rad(-6), math.rad(50), 0), CFrame.Angles(math.rad(-10), math.rad(-48), 0), s)
			rSh = lerpCF(CFrame.Angles(math.rad(58), math.rad(58), math.rad(48)), CFrame.Angles(math.rad(72), math.rad(-44), math.rad(-56)), s)
			rEl = lerpCF(CFrame.Angles(math.rad(46), 0, 0), CFrame.Angles(math.rad(10), 0, 0), s)
		else
			local p = (t - 0.68) / 0.32
			waist = lerpCF(CFrame.Angles(math.rad(-10), math.rad(-48), 0), waist, p)
			rSh = lerpCF(CFrame.Angles(math.rad(72), math.rad(-44), math.rad(-56)), rSh, p)
		end
	else
		if t < 0.34 then
			local p = t / 0.34
			waist = lerpCF(waist, CFrame.Angles(math.rad(20), math.rad(-12), 0), p)
			rSh = lerpCF(rSh, CFrame.Angles(math.rad(172), math.rad(-8), math.rad(-10)), p)
			lSh = lerpCF(lSh, CFrame.Angles(math.rad(145), math.rad(24), math.rad(12)), p)
		elseif t < 0.64 then
			local s = ((t - 0.34) / 0.30) ^ 2
			waist = lerpCF(CFrame.Angles(math.rad(20), math.rad(-12), 0), CFrame.Angles(math.rad(-26), math.rad(20), 0), s)
			rSh = lerpCF(CFrame.Angles(math.rad(172), math.rad(-8), math.rad(-10)), CFrame.Angles(math.rad(-50), math.rad(14), math.rad(10)), s)
			lSh = lerpCF(CFrame.Angles(math.rad(145), math.rad(24), math.rad(12)), CFrame.Angles(math.rad(-28), math.rad(-14), math.rad(16)), s)
		else
			local p = (t - 0.64) / 0.36
			waist = lerpCF(CFrame.Angles(math.rad(-26), math.rad(20), 0), waist, p)
			rSh = lerpCF(CFrame.Angles(math.rad(-50), math.rad(14), math.rad(10)), rSh, p)
			lSh = lerpCF(CFrame.Angles(math.rad(-28), math.rad(-14), math.rad(16)), lSh, p)
		end
	end

	return waist, rSh, rEl, lSh, lEl
end

-- Loop principal: animación de espada, estamina/sprint y sacudida de cámara
RunService.RenderStepped:Connect(function(dt: number)
	local now = os.clock()
	local char = player.Character

	if char ~= activeChar then
		table.clear(baseC0Map)
		activeChar = char
		wasSwordEquipped = false
		isBlocking = false
		isSprinting = false
		-- Restaurar cámara al reaparecer
		local cam = Workspace.CurrentCamera
		if cam then
			cam.CameraType = Enum.CameraType.Custom
		end
	end

	if char then
		local hum = char:FindFirstChildOfClass("Humanoid")
		-- Lógica de Sprint (mantener Shift > 0.22s) + Estamina
		if hum and hum.Health > 0 then
			if shiftHeld and (now - shiftPressTime) > 0.22 and hum.MoveDirection.Magnitude > 0.1 and stamina > 2 and not isBlocking then
				isSprinting = true
				hum.WalkSpeed = 26
				stamina = math.max(0, stamina - dt * 24)
			else
				isSprinting = false
				hum.WalkSpeed = isBlocking and 10 or 16
				if not shiftHeld or hum.MoveDirection.Magnitude <= 0.1 then
					stamina = math.min(100, stamina + dt * 20)
				end
			end
			player:SetAttribute("Stamina", math.floor(stamina))
		end

		local tool = char:FindFirstChild(Config.Sword.ToolName)
		local hasSword = (tool ~= nil and tool:IsA("Tool"))
		local joints = cacheAndGetJoints(char)

		if hasSword then
			wasSwordEquipped = true
			stopToolNoneTrack(char)
			local waist, rSh, rEl, lSh, lEl = evaluateSwordPose(now)
			local alpha = (swingActive or isBlocking or now < dodgeAnimEnd)
				and math.clamp(dt * 32, 0.35, 1.0)
				or math.clamp(dt * 12, 0.12, 0.45)

			if joints.IsR15 then
				applyOffset(joints.Waist, waist, alpha)
				applyOffset(joints.RightShoulder, rSh, alpha)
				applyOffset(joints.RightElbow, rEl, alpha)
				applyOffset(joints.LeftShoulder, lSh, alpha)
				applyOffset(joints.LeftElbow, lEl, alpha)
			else
				applyOffset(joints.RightShoulder, CFrame.Angles(0, 0, select(1, rSh:ToEulerAnglesXYZ())), alpha)
				applyOffset(joints.LeftShoulder, CFrame.Angles(0, 0, -select(1, lSh:ToEulerAnglesXYZ())), alpha)
			end
		elseif wasSwordEquipped then
			wasSwordEquipped = false
			swingActive = false
			if isBlocking then
				isBlocking = false
				combatStateRemote:FireServer({ Action = "BlockEnd" })
			end
			restoreBaseC0(joints)
		end
	end

	if now < shakeEnd then
		local cam = Workspace.CurrentCamera
		if cam and cam.CameraType == Enum.CameraType.Custom then
			local remain = (shakeEnd - now) / 0.12
			local amp = shakeIntensity * math.clamp(remain, 0, 1)
			cam.CFrame = cam.CFrame * CFrame.new((math.random() - 0.5) * 2 * amp, (math.random() - 0.5) * 2 * amp, 0)
		end
	end
end)

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	local char = player.Character
	if not char then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end

	-- Shift: inicia detección de Tap (Esquive) vs Mantener (Sprint)
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		shiftHeld = true
		shiftPressTime = os.clock()
		return
	end

	local tool = char:FindFirstChild(Config.Sword.ToolName)
	if not tool or not tool:IsA("Tool") then
		return
	end

	-- F o Clic Derecho: Bloqueo / Parry
	if input.KeyCode == Enum.KeyCode.F or input.UserInputType == Enum.UserInputType.MouseButton2 then
		if not isBlocking then
			isBlocking = true
			swingActive = false
			combatStateRemote:FireServer({ Action = "BlockStart" })
		end
		return
	end

	-- Clic Izquierdo: Combo de 3 golpes
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		if isBlocking then
			return
		end
		local now = os.clock()
		local cooldown = (comboStep == 3) and (Config.Sword.Cooldown + 0.10) or (Config.Sword.Cooldown * 0.85)
		if now - lastAttackTime < cooldown then
			return
		end
		if (now - lastAttackTime) <= COMBO_WINDOW and comboStep < 3 then
			comboStep += 1
		else
			comboStep = 1
		end
		lastAttackTime = now
		swingStep = comboStep
		swingStart = now
		swingDuration = (comboStep == 3) and 0.40 or ((comboStep == 2) and 0.28 or 0.30)
		swingActive = true

		-- Sin impulso forzado en ataques normales: el jugador mantiene 100% control WASD y prioridad de Shift
		attackRemote:FireServer(comboStep)
		SoundController.PlaySFX("SwordSwing", comboStep == 3 and 0.90 or 1.0)
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		local heldDuration = os.clock() - shiftPressTime
		shiftHeld = false
		isSprinting = false
		if heldDuration <= 0.22 and player.Character then
			performDodgeDash(player.Character)
		end
		return
	end

	if input.KeyCode == Enum.KeyCode.F or input.UserInputType == Enum.UserInputType.MouseButton2 then
		if isBlocking then
			isBlocking = false
			combatStateRemote:FireServer({ Action = "BlockEnd" })
		end
	end
end)

feedbackRemote.OnClientEvent:Connect(function(data: { Position: Vector3, Damage: number, IsCrit: boolean, ComboStep: number?, Label: string? })
	if type(data) ~= "table" then
		return
	end
	if data.Label then
		showFloatingText(data.Position, data.Label, Color3.fromRGB(165, 225, 255), 24)
		return
	end
	local isFinisher = (data.ComboStep == 3)
	if data.IsCrit then
		showFloatingText(data.Position, string.format("CRÍTICO -%d!", data.Damage), Color3.fromRGB(255, 220, 75), 28)
	elseif isFinisher then
		showFloatingText(data.Position, string.format("REMATE -%d!", data.Damage), Color3.fromRGB(255, 165, 85), 28)
	else
		showFloatingText(data.Position, string.format("-%d", data.Damage), Color3.fromRGB(255, 245, 235), 22)
	end
	shakeIntensity = (data.IsCrit or isFinisher) and 0.38 or 0.20
	shakeEnd = os.clock() + 0.12
end)

parryRemote.OnClientEvent:Connect(function(data: { Position: Vector3, Damage: number })
	if type(data) ~= "table" then
		return
	end
	-- Contraataque visual rápido (Riposte)
	isBlocking = false
	swingStep = 2
	swingStart = os.clock()
	swingDuration = 0.26
	swingActive = true

	showFloatingText(data.Position, string.format("✦ PARRY! -%d ✦", data.Damage), Color3.fromRGB(255, 230, 95), 30)
	shakeIntensity = 0.48
	shakeEnd = os.clock() + 0.16
end)

-- Animación dramática de muerte estilo Souls ("HAS CAÍDO EN LA BASÍLICA") + zoom al demonio
executedRemote.OnClientEvent:Connect(function(payload: { Demon: Model? })
	local overlayGui = Instance.new("ScreenGui")
	overlayGui.Name = "DeathSoulsOverlay"
	overlayGui.IgnoreGuiInset = true
	overlayGui.ResetOnSpawn = true
	overlayGui.Parent = playerGui

	local vignette = Instance.new("Frame")
	vignette.Size = UDim2.new(1, 0, 1, 0)
	vignette.BackgroundColor3 = Color3.fromRGB(35, 5, 8)
	vignette.BackgroundTransparency = 1
	vignette.BorderSizePixel = 0
	vignette.Parent = overlayGui

	local banner = Instance.new("TextLabel")
	banner.Size = UDim2.new(1, 0, 0, 72)
	banner.Position = UDim2.new(0, 0, 0.45, -36)
	banner.BackgroundColor3 = Color3.fromRGB(10, 4, 6)
	banner.BackgroundTransparency = 1
	banner.Font = Enum.Font.Antique
	banner.TextSize = 46
	banner.TextColor3 = Color3.fromRGB(220, 42, 42)
	banner.TextStrokeTransparency = 0.3
	banner.TextTransparency = 1
	banner.Text = "HAS CAÍDO EN LA BASÍLICA"
	banner.Parent = overlayGui

	TweenService:Create(vignette, TweenInfo.new(0.7), { BackgroundTransparency = 0.42 }):Play()
	TweenService:Create(banner, TweenInfo.new(0.8), { BackgroundTransparency = 0.35, TextTransparency = 0 }):Play()

	local demon = type(payload) == "table" and payload.Demon or nil
	local cam = Workspace.CurrentCamera
	if demon and demon:IsA("Model") and cam then
		local dRoot = demon:FindFirstChild("HumanoidRootPart") :: BasePart?
		if dRoot then
			cam.CameraType = Enum.CameraType.Scriptable
			local targetCF = CFrame.lookAt(
				dRoot.Position + dRoot.CFrame.LookVector * 14 + Vector3.new(0, 5.5, 0),
				dRoot.Position + Vector3.new(0, 3.0, 0)
			)
			TweenService:Create(cam, TweenInfo.new(1.5, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
				CFrame = targetCF,
			}):Play()
		end
	end

	Debris:AddItem(overlayGui, 4.5)
end)
