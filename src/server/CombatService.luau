--!strict
-- CombatService.luau — HunterSword, combo 3 golpes, i-frames de Dodge, Bloqueo/Parry con Riposte automático,
-- y Modo Celestial a los 20 golpes sin recibir daño (x1.5 daño + aura dorado-celeste).

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local ProceduralAnimator = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ProceduralAnimator"))
local ProgressionService = require(script.Parent:WaitForChild("Services"):WaitForChild("ProgressionService"))

type PlayerCombatState = {
	IsBlocking: boolean,
	BlockStartTime: number,
	DodgeIframeEnd: number,
	LastDodgeTime: number,
	ComboCount: number,
	LastHitTime: number,
	CelestialActive: boolean,
}

local CombatService = {}
local lastAttackTime: { [Player]: number } = {}
local states: { [Player]: PlayerCombatState } = {}
local onEnemyDamagedCallback: ((Player, Model, number, boolean) -> ())? = nil

local PARRY_WINDOW = 0.28
local DODGE_IFRAMES = 0.28
local DODGE_COOLDOWN = 1.05
local COMBO_DECAY_SEC = 8.0
local CELESTIAL_THRESHOLD = 20

local function getState(player: Player): PlayerCombatState
	local st = states[player]
	if not st then
		st = {
			IsBlocking = false,
			BlockStartTime = 0,
			DodgeIframeEnd = 0,
			LastDodgeTime = 0,
			ComboCount = 0,
			LastHitTime = 0,
			CelestialActive = false,
		}
		states[player] = st
	end
	return st
end

function CombatService.SetOnEnemyDamaged(cb: (Player, Model, number, boolean) -> ())
	onEnemyDamagedCallback = cb
end

local function createImpactBurst(position: Vector3, colorA: Color3, colorB: Color3, count: number)
	local fxPart = Instance.new("Part")
	fxPart.Name = "SlashImpactFX"
	fxPart.Size = Vector3.new(0.4, 0.4, 0.4)
	fxPart.CFrame = CFrame.new(position)
	fxPart.Anchored = true
	fxPart.CanCollide = false
	fxPart.CanQuery = false
	fxPart.Transparency = 1
	fxPart.Parent = Workspace

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(colorA, colorB)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Lifetime = NumberRange.new(0.18, 0.36)
	emitter.Speed = NumberRange.new(12, 24)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = 0
	emitter.LightEmission = 0.9
	emitter.Parent = fxPart
	emitter:Emit(count)

	Debris:AddItem(fxPart, 0.55)
end

local function setCelestialVisuals(player: Player, enabled: boolean)
	local char = player.Character
	local backpack = player:FindFirstChildOfClass("Backpack")
	local tool: Instance? = (char and char:FindFirstChild(Config.Sword.ToolName))
		or (backpack and backpack:FindFirstChild(Config.Sword.ToolName))
	if not tool then
		return
	end

	local handle = tool:FindFirstChild("Handle") :: BasePart?
	local oldHL = tool:FindFirstChild("CelestialHighlight")
	local oldPL = handle and handle:FindFirstChild("CelestialLight")
	local oldSparks = handle and handle:FindFirstChild("CelestialSparks")

	if not enabled then
		if oldHL then
			oldHL:Destroy()
		end
		if oldPL then
			oldPL:Destroy()
		end
		if oldSparks then
			oldSparks:Destroy()
		end
		return
	end

	if not oldHL then
		local hl = Instance.new("Highlight")
		hl.Name = "CelestialHighlight"
		hl.FillColor = Color3.fromRGB(255, 225, 115)
		hl.OutlineColor = Color3.fromRGB(130, 225, 255)
		hl.FillTransparency = 0.35
		hl.OutlineTransparency = 0
		hl.Adornee = tool
		hl.Parent = tool
	end
	if handle and not oldPL then
		local pl = Instance.new("PointLight")
		pl.Name = "CelestialLight"
		pl.Color = Color3.fromRGB(255, 220, 120)
		pl.Brightness = 2.2
		pl.Range = 18
		pl.Shadows = false
		pl.Parent = handle
	end
	if handle and not oldSparks then
		local em = Instance.new("ParticleEmitter")
		em.Name = "CelestialSparks"
		em.Color = ColorSequence.new(Color3.fromRGB(255, 235, 130), Color3.fromRGB(135, 225, 255))
		em.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.28), NumberSequenceKeypoint.new(1, 0) })
		em.Lifetime = NumberRange.new(0.4, 0.8)
		em.Rate = 22
		em.Speed = NumberRange.new(2, 5)
		em.SpreadAngle = Vector2.new(180, 180)
		em.LightEmission = 1
		em.Parent = handle
	end
end

function CombatService.AddComboHit(player: Player, amount: number)
	local st = getState(player)
	local wasCelestial = st.CelestialActive
	st.ComboCount += amount
	st.LastHitTime = os.clock()

	local justActivated = false
	if st.ComboCount >= CELESTIAL_THRESHOLD and not wasCelestial then
		st.CelestialActive = true
		justActivated = true
		setCelestialVisuals(player, true)
	end

	Remotes.Get("ComboUpdate"):FireClient(player, {
		Combo = st.ComboCount,
		Celestial = st.CelestialActive,
		JustActivated = justActivated,
	})
end

function CombatService.ResetCombo(player: Player)
	local st = getState(player)
	if st.ComboCount == 0 and not st.CelestialActive then
		return
	end
	st.ComboCount = 0
	st.CelestialActive = false
	setCelestialVisuals(player, false)
	Remotes.Get("ComboUpdate"):FireClient(player, {
		Combo = 0,
		Celestial = false,
		JustActivated = false,
	})
end

-- Resuelve un golpe entrante de un demonio: i-frames de Dodge, Parry Perfecto + Riposte, Bloqueo 70% o daño completo.
-- Devuelve true si el jugador murió con este golpe.
function CombatService.ResolveIncomingEnemyHit(player: Player, demonModel: Model, rawDamage: number): boolean
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not char or not hum or not root or hum.Health <= 0 then
		return false
	end

	local st = getState(player)
	local now = os.clock()

	-- 1. Invulnerabilidad de Esquive (0.35s i-frames)
	if now < st.DodgeIframeEnd then
		Remotes.Get("CombatFeedback"):FireClient(player, {
			Position = root.Position + Vector3.new(0, 3.0, 0),
			Damage = 0,
			IsCrit = false,
			Label = "ESQUIVADO!",
		})
		return false
	end

	-- 2. Bloqueo Perfecto / Parry (ventana de 0.28s) -> 0% daño + Aturde 1.4s con postura abierta + Riposte (1.4x) + 2 Combo
	if st.IsBlocking and (now - st.BlockStartTime) <= PARRY_WINDOW then
		demonModel:SetAttribute("StunUntil", now + 1.4)
		ProceduralAnimator.TriggerParryStun(demonModel, 1.4)
		local demonHum = demonModel:FindFirstChildOfClass("Humanoid")
		local demonRoot = demonModel:FindFirstChild("HumanoidRootPart") :: BasePart?

		local riposteDmg = math.floor(Config.Sword.Damage * 1.4 + 0.5)
		if st.CelestialActive then
			riposteDmg = math.floor(riposteDmg * 1.5 + 0.5)
		end

		if demonHum and demonRoot and demonHum.Health > 0 then
			demonHum:TakeDamage(riposteDmg)
			local pushDir = (demonRoot.Position - root.Position) * Vector3.new(1, 0, 1)
			pushDir = if pushDir.Magnitude > 0.01 then pushDir.Unit else root.CFrame.LookVector
			demonRoot.AssemblyLinearVelocity = pushDir * (Config.Sword.KnockbackSpeed * 1.35) + Vector3.new(0, 12, 0)

			-- Destello dorado de aturdimiento en el demonio
			local hl = Instance.new("Highlight")
			hl.FillColor = Color3.fromRGB(255, 225, 85)
			hl.OutlineColor = Color3.fromRGB(255, 255, 255)
			hl.FillTransparency = 0.25
			hl.Adornee = demonModel
			hl.Parent = demonModel
			Debris:AddItem(hl, 1.0)

			createImpactBurst(demonRoot.Position + Vector3.new(0, 2.0, 0), Color3.fromRGB(255, 235, 110), Color3.fromRGB(255, 255, 255), 24)

			if onEnemyDamagedCallback then
				onEnemyDamagedCallback(player, demonModel, riposteDmg, true)
			end
		end

		CombatService.AddComboHit(player, 2)
		Remotes.Get("ParrySuccess"):FireClient(player, {
			Position = root.Position + Vector3.new(0, 3.2, 0),
			Damage = riposteDmg,
		})
		return false
	end

	-- Aplicar reducción de daño por estadística Defense (hasta 55%)
	local defReduction = ProgressionService.GetDefenseReduction(player)
	local effectiveDamage = math.max(1, math.floor(rawDamage * (1 - defReduction) + 0.5))

	-- 3. Bloqueo normal -> Reduce 70% del daño (recibe solo 30%) sin romper la racha de combo
	if st.IsBlocking then
		local reduced = math.max(1, math.floor(effectiveDamage * 0.30 + 0.5))
		hum:TakeDamage(reduced)
		createImpactBurst(root.Position + root.CFrame.LookVector * 2.0, Color3.fromRGB(180, 220, 255), Color3.fromRGB(255, 255, 255), 10)
		Remotes.Get("CombatFeedback"):FireClient(player, {
			Position = root.Position + Vector3.new(0, 3.0, 0),
			Damage = reduced,
			IsCrit = false,
			Label = string.format("BLOQUEADO -%d", reduced),
		})
		return hum.Health <= 0
	end

	-- 4. Golpe sin bloquear -> Daño mitigado por Defense y reinicia combo / Modo Celestial
	CombatService.ResetCombo(player)
	hum:TakeDamage(effectiveDamage)
	return hum.Health <= 0
end

-- Construye el Tool equipable usando el MeshPart/Model real HunterSword importado desde Blender
function CombatService.GiveHunterSword(player: Player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	local char = player.Character
	if not backpack or not char then
		return
	end

	if backpack:FindFirstChild(Config.Sword.ToolName) or char:FindFirstChild(Config.Sword.ToolName) then
		return
	end

	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local weapons = assets and assets:FindFirstChild("Weapons")
	local swordTemplate = weapons and weapons:FindFirstChild("HunterSword")
	if not swordTemplate then
		warn("[CombatService] Falta ReplicatedStorage.Assets.Weapons.HunterSword.")
		return
	end

	local tool = Instance.new("Tool")
	tool.Name = Config.Sword.ToolName
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	tool.GripPos = Vector3.new(0, 0, 0)
	tool.GripForward = Vector3.new(0, 0, -1)
	tool.GripUp = Vector3.new(0, 1, 0)
	tool.GripRight = Vector3.new(1, 0, 0)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.25, 1.0, 0.25)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.Massless = true
	handle.Anchored = false
	handle.Parent = tool

	local swordClone = swordTemplate:Clone()
	swordClone.Name = "HunterSwordMesh"
	swordClone.Parent = tool

	if swordClone:IsA("Model") then
		local _, sSize = swordClone:GetBoundingBox()
		local maxDim = math.max(sSize.X, sSize.Y, sSize.Z)
		if maxDim > 0.1 and maxDim < 3.0 then
			swordClone:ScaleTo(5.2 / maxDim)
		end
	elseif swordClone:IsA("BasePart") then
		local maxDim = math.max(swordClone.Size.X, swordClone.Size.Y, swordClone.Size.Z)
		if maxDim > 0.1 and maxDim < 3.0 then
			swordClone.Size = swordClone.Size * (5.2 / maxDim)
		end
	end

	local alignCF = handle.CFrame * CFrame.Angles(math.rad(-90), 0, 0)
	if swordClone:IsA("Model") then
		swordClone:PivotTo(alignCF)
	elseif swordClone:IsA("BasePart") then
		swordClone.CFrame = alignCF
	end

	local allParts: { BasePart } = {}
	if swordClone:IsA("BasePart") then
		table.insert(allParts, swordClone)
	end
	for _, desc in ipairs(swordClone:GetDescendants()) do
		if desc:IsA("BasePart") then
			table.insert(allParts, desc)
		end
	end

	for _, part in ipairs(allParts) do
		part.Anchored = false
		part.CanCollide = false
		part.CanQuery = false
		part.Massless = true
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = part
		weld.Parent = handle
	end

	local attBase = Instance.new("Attachment")
	attBase.Name = "TrailBase"
	attBase.Position = Vector3.new(0, 0, -1.0)
	attBase.Parent = handle

	local attTip = Instance.new("Attachment")
	attTip.Name = "TrailTip"
	attTip.Position = Vector3.new(0, 0, -4.8)
	attTip.Parent = handle

	local trail = Instance.new("Trail")
	trail.Name = "SlashTrail"
	trail.Attachment0 = attBase
	trail.Attachment1 = attTip
	trail.Lifetime = 0.20
	trail.MinLength = 0.05
	trail.LightEmission = 0.9
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 242, 195), Color3.fromRGB(255, 255, 255))
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	trail.Enabled = false
	trail.Parent = handle

	tool.Parent = backpack

	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum:EquipTool(tool)
	end
end

function CombatService.PerformAttack(player: Player, rawComboStep: unknown)
	local char = player.Character
	if not char then
		return
	end
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root or humanoid.Health <= 0 then
		return
	end

	local tool = char:FindFirstChild(Config.Sword.ToolName)
	if not tool or not tool:IsA("Tool") then
		return
	end

	local st = getState(player)
	if st.IsBlocking then
		return
	end

	local comboStep = 1
	if type(rawComboStep) == "number" then
		comboStep = math.clamp(math.floor(rawComboStep), 1, 3)
	end

	local now = os.clock()
	if now - (lastAttackTime[player] or 0) < (Config.Sword.Cooldown * 0.72) then
		return
	end
	if not ProgressionService.ConsumeStamina(player, 8) then
		return
	end
	lastAttackTime[player] = now

	local isFinisher = (comboStep == 3)

	-- Trail dorado brillante en Modo Celestial, blanco-plateado/dorado normal
	local trail = tool:FindFirstChild("SlashTrail", true) :: Trail?
	if trail then
		if st.CelestialActive then
			trail.Color = ColorSequence.new(Color3.fromRGB(255, 215, 70), Color3.fromRGB(135, 230, 255))
		elseif isFinisher then
			trail.Color = ColorSequence.new(Color3.fromRGB(255, 215, 110), Color3.fromRGB(255, 255, 255))
		else
			trail.Color = ColorSequence.new(Color3.fromRGB(245, 240, 225), Color3.fromRGB(255, 255, 255))
		end
		trail.Enabled = true
		task.delay(isFinisher and 0.30 or 0.22, function()
			if trail and trail.Parent then
				trail.Enabled = false
			end
		end)
	end

	local boxCF = root.CFrame * CFrame.new(0, 0, -Config.Sword.HitboxForwardOffset)
	local boxSize = isFinisher and (Config.Sword.HitboxSize + Vector3.new(1.2, 1.0, 1.4)) or Config.Sword.HitboxSize
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }

	local hits = Workspace:GetPartBoundsInBox(boxCF, boxSize, params)
	local damagedModels: { [Model]: boolean } = {}
	local feedbackRemote = Remotes.Get("CombatFeedback")

	for _, part in ipairs(hits) do
		local enemyModel = part:FindFirstAncestorOfClass("Model")
		if enemyModel and enemyModel:GetAttribute("IsEnemy") == true and enemyModel:GetAttribute("Invulnerable") ~= true and not damagedModels[enemyModel] then
			local enemyHum = enemyModel:FindFirstChildOfClass("Humanoid")
			local enemyRoot = enemyModel:FindFirstChild("HumanoidRootPart") :: BasePart?
			if enemyHum and enemyRoot and enemyHum.Health > 0 then
				damagedModels[enemyModel] = true

				local isCrit = math.random() <= Config.Sword.CritChance
				local baseDmg = isCrit and Config.Sword.CritDamage or Config.Sword.Damage
				local dmg = isFinisher and math.floor(baseDmg * 1.35 + 0.5) or baseDmg

				-- Buff Modo Celestial (+50% daño adicional -> x1.5)
				if st.CelestialActive then
					dmg = math.floor(dmg * 1.5 + 0.5)
				end

				-- Buff Elixir de Furia Andina (+30%), Furia del Volcán (+35%+) y mejoras de tienda
				local furyEnd = player:GetAttribute("FuryBuffEnd")
				if type(furyEnd) == "number" and now < furyEnd then
					dmg = math.floor(dmg * 1.30 + 0.5)
				end
				local volcEnd = player:GetAttribute("VolcanoFuryEnd")
				if type(volcEnd) == "number" and now < volcEnd then
					local vMult = tonumber(player:GetAttribute("VolcanoFuryMult")) or 1.35
					dmg = math.floor(dmg * vMult + 0.5)
					createImpactBurst(enemyRoot.Position + Vector3.new(0, 2.0, 0), Color3.fromRGB(255, 115, 25), Color3.fromRGB(255, 215, 70), 14)
				end
				local permBonus = player:GetAttribute("WeaponDamageMult")
				if type(permBonus) == "number" and permBonus > 1.0 then
					dmg = math.floor(dmg * permBonus + 0.5)
				end

				enemyHum:TakeDamage(dmg)
				CombatService.AddComboHit(player, 1)

				local pushDir = (enemyRoot.Position - root.Position) * Vector3.new(1, 0, 1)
				pushDir = if pushDir.Magnitude > 0.01 then pushDir.Unit else root.CFrame.LookVector
				local kbSpeed = isFinisher and (Config.Sword.KnockbackSpeed * 1.45) or Config.Sword.KnockbackSpeed
				local kbUp = isFinisher and 14 or 9
				enemyRoot.AssemblyLinearVelocity = pushDir * kbSpeed + Vector3.new(0, kbUp, 0)

				local hl = Instance.new("Highlight")
				hl.FillColor = st.CelestialActive and Color3.fromRGB(255, 225, 95)
					or (isCrit and Color3.fromRGB(255, 220, 80) or Color3.fromRGB(255, 40, 40))
				hl.OutlineColor = Color3.fromRGB(255, 255, 255)
				hl.FillTransparency = 0.4
				hl.Adornee = enemyModel
				hl.Parent = enemyModel
				Debris:AddItem(hl, 0.1)

				createImpactBurst(
					part.Position,
					st.CelestialActive and Color3.fromRGB(255, 235, 120) or Color3.fromRGB(255, 225, 175),
					st.CelestialActive and Color3.fromRGB(120, 225, 255) or Color3.fromRGB(220, 38, 32),
					(isCrit or isFinisher) and 20 or 14
				)

				feedbackRemote:FireClient(player, {
					Position = enemyRoot.Position + Vector3.new(0, 3.0, 0),
					Damage = dmg,
					IsCrit = isCrit,
					ComboStep = comboStep,
				})

				if onEnemyDamagedCallback then
					onEnemyDamagedCallback(player, enemyModel, dmg, isCrit)
				end
			end
		end
	end
end

function CombatService.Init()
	Remotes.Get("SwordAttack").OnServerEvent:Connect(function(player: Player, comboStep: unknown)
		CombatService.PerformAttack(player, comboStep)
	end)

	Remotes.Get("CombatState").OnServerEvent:Connect(function(player: Player, payload: unknown)
		if type(payload) ~= "table" then
			return
		end
		local action = (payload :: { Action: unknown }).Action
		local st = getState(player)
		local now = os.clock()

		if action == "Dodge" then
			if now - st.LastDodgeTime >= DODGE_COOLDOWN and ProgressionService.ConsumeStamina(player, 20) then
				st.LastDodgeTime = now
				st.DodgeIframeEnd = now + DODGE_IFRAMES
			end
		elseif action == "SprintTick" then
			ProgressionService.ConsumeStamina(player, 4)
		elseif action == "BlockStart" then
			st.IsBlocking = true
			st.BlockStartTime = now
		elseif action == "BlockEnd" then
			st.IsBlocking = false
		end
	end)

	-- Expiración automática del combo tras 8 segundos sin golpear
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for player, st in pairs(states) do
			if st.ComboCount > 0 and (now - st.LastHitTime) >= COMBO_DECAY_SEC then
				CombatService.ResetCombo(player)
			end
		end
	end)
end

function CombatService.CleanupPlayer(player: Player)
	lastAttackTime[player] = nil
	states[player] = nil
end

return CombatService
