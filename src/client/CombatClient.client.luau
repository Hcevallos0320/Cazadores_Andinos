--!strict
-- CombatClient.client.luau — Combate R15 real con ProceduralWeaponAnimator (TweenService + Stepped Transform override),
-- Estelas (Trail) activadas en cliente sin lag, Arcos de Corte 3D (SlashVFX), replicación de swings,
-- Hitstop (0.04s–0.07s), micro Camera Shake, Bloqueo/Parry y Esquive prioritario con Shift.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local WeaponConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeaponConfig"))
local CombatBalanceConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("CombatBalanceConfig"))
local ProceduralWeaponAnimator = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("ProceduralWeaponAnimator"))
local SoundController = require(script.Parent:WaitForChild("Controllers"):WaitForChild("SoundController"))
local CombatController = require(script.Parent:WaitForChild("Controllers"):WaitForChild("CombatController"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local attackRemote = Remotes.Get("SwordAttack")
local feedbackRemote = Remotes.Get("CombatFeedback")
local combatStateRemote = Remotes.Get("CombatState")
local parryRemote = Remotes.Get("ParrySuccess")
local executedRemote = Remotes.Get("PlayerExecuted")
local weaponSwingRemote = Remotes.Get("WeaponSwing")

local COMBO_WINDOW = 1.10
local comboStep = 0
local lastAttackTime = 0.0

local isBlocking = false
local lastDodgeTime = 0.0
local DODGE_COOLDOWN = 1.05

-- Sprint + Estamina (Shift)
local shiftHeld = false
local shiftPressTime = 0.0
local stamina = 100.0
player:SetAttribute("Stamina", 100)

-- Micro sacudida de cámara + hitstop
local shakeEnd = 0.0
local shakeIntensity = 0.0

local activeChar: Model? = nil
local equippedToolRef: Tool? = nil

local function getEquippedWeaponDef(char: Model?): WeaponConfig.WeaponDef
	local wId = player:GetAttribute("EquippedWeapon")
	if type(wId) == "string" and wId ~= "" then
		return WeaponConfig.Get(wId)
	end
	local tool = char and char:FindFirstChild(Config.Sword.ToolName)
	local toolWId = tool and tool:GetAttribute("WeaponId")
	return WeaponConfig.Get(if type(toolWId) == "string" then toolWId else "EstoqueColonial")
end

local function pulseToolTrail(tool: Instance?, duration: number, isCelestial: boolean)
	if not tool then
		return
	end
	local slashTrail = tool:FindFirstChild("SlashTrail", true)
	if slashTrail and slashTrail:IsA("Trail") then
		slashTrail.Enabled = true
		task.delay(duration, function()
			if slashTrail and slashTrail.Parent then
				slashTrail.Enabled = false
			end
		end)
	end
	if isCelestial then
		local celTrail = tool:FindFirstChild("CelestialTrail", true)
		if celTrail and celTrail:IsA("Trail") then
			celTrail.Enabled = true
			task.delay(duration + 0.05, function()
				if celTrail and celTrail.Parent then
					celTrail.Enabled = false
				end
			end)
		end
	end
end

local function disableToolTrails(tool: Instance?)
	if not tool then
		return
	end
	local slashTrail = tool:FindFirstChild("SlashTrail", true)
	if slashTrail and slashTrail:IsA("Trail") then
		slashTrail.Enabled = false
	end
	local celTrail = tool:FindFirstChild("CelestialTrail", true)
	if celTrail and celTrail:IsA("Trail") then
		celTrail.Enabled = false
	end
end

local function clearExistingImpulses(root: BasePart)
	for _, child in ipairs(root:GetChildren()) do
		if child:IsA("LinearVelocity") and (child.Name == "CombatDashVel" or child.Name == "CombatStepVel") then
			child:Destroy()
		elseif child:IsA("Attachment") and (child.Name == "CombatDashAtt" or child.Name == "CombatStepAtt") then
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
	disableToolTrails(char:FindFirstChild(Config.Sword.ToolName))
	if isBlocking then
		isBlocking = false
		ProceduralWeaponAnimator.SetBlocking(char, false)
		combatStateRemote:FireServer({ Action = "BlockEnd" })
	end
	clearExistingImpulses(root)
	ProceduralWeaponAnimator.PlayDodgePose(char)

	lastDodgeTime = now
	stamina = math.max(0, curStam - 20)
	player:SetAttribute("Stamina", math.floor(stamina))

	local moveDir = hum.MoveDirection
	local dashDir = if moveDir.Magnitude > 0.1 then moveDir else -root.CFrame.LookVector
	applyPlaneImpulse(char, dashDir, 54, 0.22)
	combatStateRemote:FireServer({ Action = "Dodge" })
	SoundController.PlaySFX("DodgeWhoosh", 1.0)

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

local function ensureEquippedSword(char: Model): Tool?
	local tool = char:FindFirstChild(Config.Sword.ToolName)
	if tool and tool:IsA("Tool") then
		return tool
	end
	local bp = player:FindFirstChildOfClass("Backpack")
	local hum = char:FindFirstChildOfClass("Humanoid")
	local bpTool = bp and bp:FindFirstChild(Config.Sword.ToolName)
	if bpTool and bpTool:IsA("Tool") and hum and hum.Health > 0 then
		hum:EquipTool(bpTool)
		return bpTool
	end
	return nil
end

local function executeBasicAttack(char: Model)
	if isBlocking then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	local tool = ensureEquippedSword(char)
	if not tool then
		return
	end

	local wDef = getEquippedWeaponDef(char)
	local effW = CombatBalanceConfig.ComputeEffectiveWeaponStats(
		wDef,
		tonumber(player:GetAttribute("EquippedWeaponTier")) or 1,
		tonumber(player:GetAttribute("EquippedWeaponSub")) or 0
	)
	local isCelestial = (player:GetAttribute("CelestialActive") == true)
	local effectiveSpeed = effW.AttackSpeed
	if isCelestial and player:GetAttribute("CelestialType") == "ApocalypticStar" then
		effectiveSpeed *= 1.25
	end

	local now = os.clock()
	local baseCd = math.max(0.18, 0.36 / effectiveSpeed)
	local cooldown = if comboStep >= 4 then (baseCd * 1.15) else baseCd
	if now - lastAttackTime < cooldown then
		return
	end

	if (now - lastAttackTime) <= COMBO_WINDOW and comboStep < 4 then
		comboStep += 1
	else
		comboStep = 1
	end
	lastAttackTime = now

	local trailDur = math.clamp(0.30 / effectiveSpeed, 0.20, 0.44)
	pulseToolTrail(tool, trailDur, isCelestial)

	local colA = if isCelestial then Color3.fromRGB(255, 228, 95) else wDef.Trail.ColorA
	local colB = if isCelestial then Color3.fromRGB(130, 228, 255) else wDef.Trail.ColorB
	ProceduralWeaponAnimator.PlayComboAttack(char, wDef.WeaponClass, comboStep, effectiveSpeed, colA, colB, true)

	attackRemote:FireServer(comboStep)
	local pitch = if wDef.WeaponClass == "Rapier" then 1.22
		elseif wDef.WeaponClass == "Heavy" then 0.74
		elseif wDef.WeaponClass == "Spear" then 1.08
		else 0.96
	if comboStep == 4 then
		pitch *= 0.88
	end
	SoundController.PlaySFX("SwordSwing", pitch)
end

local function setBlockingState(char: Model, active: boolean)
	if active then
		local tool = ensureEquippedSword(char)
		if not tool or isBlocking then
			return
		end
		isBlocking = true
		disableToolTrails(tool)
		ProceduralWeaponAnimator.SetBlocking(char, true)
		combatStateRemote:FireServer({ Action = "BlockStart" })
	else
		if isBlocking then
			isBlocking = false
			ProceduralWeaponAnimator.SetBlocking(char, false)
			combatStateRemote:FireServer({ Action = "BlockEnd" })
		end
	end
end

-- Bus cliente para controles táctiles (MobileCombatControls) usando exactamente la misma lógica
local combatBus = Instance.new("BindableEvent")
combatBus.Name = "ClientCombatBus"
combatBus.Parent = player
combatBus.Event:Connect(function(action: string)
	local char = player.Character
	if not char then
		return
	end
	if action == "Attack" then
		executeBasicAttack(char)
	elseif action == "BlockStart" then
		setBlockingState(char, true)
	elseif action == "BlockEnd" then
		setBlockingState(char, false)
	elseif action == "Dodge" then
		performDodgeDash(char)
	end
end)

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
	bb.Size = UDim2.new(0, 220, 0, 52)
	bb.AlwaysOnTop = true
	bb.Parent = anchor

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, 0, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.TextSize = textSize
	lbl.Text = text
	lbl.TextColor3 = color
	lbl.TextStrokeTransparency = 0.18
	lbl.Parent = bb

	TweenService:Create(anchor, TweenInfo.new(0.62, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = anchor.CFrame + Vector3.new(0, 3.4, 0),
	}):Play()
	TweenService:Create(lbl, TweenInfo.new(0.62, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	Debris:AddItem(anchor, 0.70)
end

-- Loop principal: detección de arma equipada, sprint/estamina y micro sacudida de cámara
RunService.RenderStepped:Connect(function(dt: number)
	local now = os.clock()
	local char = player.Character

	if char ~= activeChar then
		if activeChar then
			ProceduralWeaponAnimator.Cleanup(activeChar)
		end
		activeChar = char
		equippedToolRef = nil
		isBlocking = false
		local cam = Workspace.CurrentCamera
		if cam then
			cam.CameraType = Enum.CameraType.Custom
		end
	end

	if char then
		local hum = char:FindFirstChildOfClass("Humanoid")
		local speedMultAttr = player:GetAttribute("WeaponWalkSpeedMult")
		local weaponSpeedMult = if type(speedMultAttr) == "number" and speedMultAttr > 0.5 then speedMultAttr else 1.0
		local maxStam = tonumber(player:GetAttribute("MaxStamina")) or 100

		if hum and hum.Health > 0 then
			if shiftHeld and (now - shiftPressTime) > 0.22 and hum.MoveDirection.Magnitude > 0.1 and stamina > 2 and not isBlocking then
				hum.WalkSpeed = 26 * weaponSpeedMult
				stamina = math.max(0, stamina - dt * 24)
			else
				hum.WalkSpeed = (isBlocking and 10 or 16) * weaponSpeedMult
				if not shiftHeld or hum.MoveDirection.Magnitude <= 0.1 then
					stamina = math.min(maxStam, stamina + dt * 20)
				end
			end
			player:SetAttribute("Stamina", math.floor(stamina))
		end

		local tool = char:FindFirstChild(Config.Sword.ToolName)
		local currentTool = if tool and tool:IsA("Tool") then tool else nil
		if currentTool ~= equippedToolRef then
			equippedToolRef = currentTool
			if currentTool then
				local wDef = getEquippedWeaponDef(char)
				ProceduralWeaponAnimator.Equip(char, wDef.WeaponClass)
			else
				if isBlocking then
					isBlocking = false
					combatStateRemote:FireServer({ Action = "BlockEnd" })
				end
				ProceduralWeaponAnimator.Unequip(char)
			end
		end
	end

	if now < shakeEnd then
		local cam = Workspace.CurrentCamera
		if cam and cam.CameraType == Enum.CameraType.Custom then
			local remain = (shakeEnd - now) / 0.14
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

	-- Shift: detección Tap (Esquive) vs Mantener (Sprint)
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
		setBlockingState(char, true)
		return
	end

	-- Clic Izquierdo: Combo R15 de 4 golpes bien marcados + Trail instantáneo en cliente + SlashVFX 3D
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		executeBasicAttack(char)
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		local heldDuration = os.clock() - shiftPressTime
		shiftHeld = false
		if heldDuration <= 0.22 and player.Character then
			performDodgeDash(player.Character)
		end
		return
	end

	if input.KeyCode == Enum.KeyCode.F or input.UserInputType == Enum.UserInputType.MouseButton2 then
		if player.Character then
			setBlockingState(player.Character, false)
		end
	end
end)

-- Replicación de swings de OTROS jugadores en la sala (ven la animación R15 + SlashVFX + Trail)
weaponSwingRemote.OnClientEvent:Connect(function(data: any)
	if type(data) ~= "table" or data.Player == player then
		return
	end
	local otherPlr = data.Player
	if typeof(otherPlr) ~= "Instance" or not otherPlr:IsA("Player") then
		return
	end
	local otherChar = otherPlr.Character
	if not otherChar then
		return
	end
	local wDef = WeaponConfig.Get(tostring(data.WeaponId or "EstoqueColonial"))
	local speed = tonumber(data.AttackSpeed) or wDef.AttackSpeed
	local step = tonumber(data.Step) or 1
	local isCel = data.Celestial == true
	local otherTool = otherChar:FindFirstChild(Config.Sword.ToolName)
	pulseToolTrail(otherTool, math.clamp(0.30 / speed, 0.20, 0.44), isCel)
	ProceduralWeaponAnimator.PlayComboAttack(
		otherChar,
		wDef.WeaponClass,
		step,
		speed,
		if isCel then Color3.fromRGB(255, 228, 95) else wDef.Trail.ColorA,
		if isCel then Color3.fromRGB(130, 228, 255) else wDef.Trail.ColorB,
		false
	)
end)

feedbackRemote.OnClientEvent:Connect(function(data: {
	Position: Vector3,
	Damage: number,
	IsCrit: boolean,
	ComboStep: number?,
	IsFinisher: boolean?,
	Label: string?,
	WeaponId: string?,
})
	if type(data) ~= "table" then
		return
	end
	if data.Label then
		local col = Color3.fromRGB(165, 225, 255)
		if string.find(data.Label, "HEMORRAGIA", 1, true) then
			col = Color3.fromRGB(235, 32, 46)
		elseif string.find(data.Label, "POSTURA", 1, true) then
			col = Color3.fromRGB(255, 212, 72)
		elseif string.find(data.Label, "IRA", 1, true) or string.find(data.Label, "🔥", 1, true) then
			col = Color3.fromRGB(255, 145, 38)
		elseif string.find(data.Label, "PILAR", 1, true) then
			col = Color3.fromRGB(140, 232, 255)
		end
		showFloatingText(data.Position, data.Label, col, 26)
		if (data.Damage or 0) > 0 then
			shakeIntensity = 0.42
			shakeEnd = os.clock() + 0.14
		end
		return
	end

	local wDef = WeaponConfig.Get(data.WeaponId or tostring(player:GetAttribute("EquippedWeapon") or "EstoqueColonial"))
	local isFinisher = (data.IsFinisher == true) or (data.ComboStep == 4)

	if data.IsCrit then
		showFloatingText(data.Position, string.format("CRÍTICO -%d!", data.Damage), Color3.fromRGB(255, 214, 68), 30)
	elseif isFinisher then
		showFloatingText(data.Position, string.format("REMATE -%d!", data.Damage), Color3.fromRGB(255, 198, 92), 27)
	else
		showFloatingText(data.Position, string.format("-%d", data.Damage), Color3.fromRGB(255, 255, 255), 22)
	end

	-- Hitstop ligero (0.04s) + micro camera shake al conectar combos (sin trabar movimiento)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		local prevVel = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(prevVel.X * 0.25, prevVel.Y, prevVel.Z * 0.25)
		task.delay(0.04, function()
			if root and root.Parent then
				root.AssemblyLinearVelocity = Vector3.new(prevVel.X * 0.65, root.AssemblyLinearVelocity.Y, prevVel.Z * 0.65)
			end
		end)
	end
	shakeIntensity = wDef.ShakeIntensity * (if (data.IsCrit or isFinisher) then 1.35 else 0.85)
	shakeEnd = os.clock() + 0.14
end)

parryRemote.OnClientEvent:Connect(function(data: { Position: Vector3, Damage: number })
	if type(data) ~= "table" then
		return
	end
	isBlocking = false
	-- Cancelar endlag en cliente para contraataque instantáneo tras Parry
	lastAttackTime = 0
	SoundController.PlaySFX("ParryClang", 1.05)

	local char = player.Character
	if char then
		local wDef = getEquippedWeaponDef(char)
		ProceduralWeaponAnimator.SetBlocking(char, false)
		ProceduralWeaponAnimator.PlayComboAttack(char, wDef.WeaponClass, 2, 1.45, Color3.fromRGB(115, 232, 255), Color3.fromRGB(255, 235, 95), true)
		-- Hitstop de Parry (0.06s)
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local prevVel = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.zero
			task.delay(0.06, function()
				if root and root.Parent then
					root.AssemblyLinearVelocity = prevVel * 0.45
				end
			end)
		end
	end

	-- Texto flotante celeste brillante para Parry
	showFloatingText(data.Position, string.format("PARRY! -%d", data.Damage), Color3.fromRGB(94, 234, 248), 31)
	shakeIntensity = 0.56
	shakeEnd = os.clock() + 0.16
end)

-- Animación dramática de muerte estilo Souls ("HAS CAÍDO EN LA BASÍLICA")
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
