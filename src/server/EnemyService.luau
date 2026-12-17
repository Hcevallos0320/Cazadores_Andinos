--!strict
-- EnemyService.luau — Spawner y IA real (PathfindingService) para El Penitente del Abismo
-- Incluye red de seguridad anti-invisibilidad, ModelStreamingMode.Persistent y PointLight roja en cabeza.

local Debris = game:GetService("Debris")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local CombatService = require(script.Parent:WaitForChild("CombatService"))
local DemonAnimator = require(script.Parent:WaitForChild("DemonAnimator"))
local GameLoop = require(script.Parent:WaitForChild("GameLoop"))
local ProgressionService = require(script.Parent:WaitForChild("Services"):WaitForChild("ProgressionService"))

local EnemyService = {}
local lastAttackerByEnemy: { [Model]: Player } = {}
local consecutiveHitsByEnemy: { [Model]: { Count: number, LastTime: number } } = {}
local loggedRigOnce = false

function EnemyService.RegisterDamageSource(player: Player, enemyModel: Model)
	lastAttackerByEnemy[enemyModel] = player
	DemonAnimator.TriggerHitReaction(enemyModel)

	-- Reacción defensiva de Aya Huma: tras 3 golpes seguidos sin ser aturdido por Parry, da un backstep para romper el combo
	if enemyModel:GetAttribute("IsBoss") == true then
		return
	end
	local now = os.clock()
	local stunUntil = enemyModel:GetAttribute("StunUntil")
	if type(stunUntil) == "number" and now < stunUntil then
		consecutiveHitsByEnemy[enemyModel] = nil
		return
	end

	local tracker = consecutiveHitsByEnemy[enemyModel]
	if not tracker or (now - tracker.LastTime) > 2.8 then
		tracker = { Count = 1, LastTime = now }
		consecutiveHitsByEnemy[enemyModel] = tracker
	else
		tracker.Count += 1
		tracker.LastTime = now
	end

	if tracker.Count >= 3 then
		tracker.Count = 0
		local enemyRoot = enemyModel:FindFirstChild("HumanoidRootPart") :: BasePart?
		local pRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if enemyRoot and pRoot then
			local away = (enemyRoot.Position - pRoot.Position) * Vector3.new(1, 0, 1)
			away = if away.Magnitude > 0.1 then away.Unit else -enemyRoot.CFrame.LookVector
			enemyRoot.AssemblyLinearVelocity = away * 46 + Vector3.new(0, 10, 0)
			enemyModel:SetAttribute("TriggerCounterAttack", now)
		end
	end
end

local function raycastGroundY(x: number, z: number, fallbackY: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}
	local enemies = Workspace:FindFirstChild("Enemies")
	if enemies then
		table.insert(ignore, enemies)
	end
	local staticWorld = Workspace:FindFirstChild("StaticWorld")
	if staticWorld then
		table.insert(ignore, staticWorld)
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	params.FilterDescendantsInstances = ignore

	local res = Workspace:Raycast(Vector3.new(x, 120, z), Vector3.new(0, -250, 0), params)
	if res then
		return res.Position.Y
	end
	return fallbackY
end

local function createOverheadBar(adornee: BasePart, humanoid: Humanoid, labelText: string)
	local bb = Instance.new("BillboardGui")
	bb.Name = "EnemyHealthBar"
	bb.Size = UDim2.new(0, 185, 0, 44)
	bb.StudsOffset = Vector3.new(0, 6.2, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 120
	bb.Parent = adornee

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 20)
	title.BackgroundTransparency = 1
	title.Text = labelText
	title.Font = Enum.Font.GothamBold
	title.TextSize = 13
	title.TextColor3 = Color3.fromRGB(255, 225, 220)
	title.TextStrokeTransparency = 0.2
	title.Parent = bb

	local bg = Instance.new("Frame")
	bg.Size = UDim2.new(1, 0, 0, 10)
	bg.Position = UDim2.new(0, 0, 0, 24)
	bg.BackgroundColor3 = Color3.fromRGB(22, 18, 22)
	bg.BorderSizePixel = 0
	bg.Parent = bb

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = bg

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(160, 35, 40)
	stroke.Thickness = 1.2
	stroke.Parent = bg

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.new(1, 0, 1, 0)
	fill.BackgroundColor3 = Color3.fromRGB(220, 35, 42)
	fill.BorderSizePixel = 0
	fill.Parent = bg

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 4)
	fillCorner.Parent = fill

	humanoid.HealthChanged:Connect(function(hp)
		local ratio = math.clamp(hp / humanoid.MaxHealth, 0, 1)
		fill.Size = UDim2.new(ratio, 0, 1, 0)
	end)
end

local function resolveBasePart(inst: Instance?): BasePart?
	if not inst then
		return nil
	end
	if inst:IsA("BasePart") then
		return inst
	end
	return inst:FindFirstChildWhichIsA("BasePart", true)
end

local function styleDemonVisual(visual: Instance)
	local palette: { [string]: { Color: Color3, Mat: Enum.Material } } = {
		Demon_Head = { Color = Color3.fromRGB(16, 14, 18), Mat = Enum.Material.SmoothPlastic },
		Demon_VeilHood = { Color = Color3.fromRGB(35, 35, 42), Mat = Enum.Material.Fabric },
		Demon_IronHalo = { Color = Color3.fromRGB(54, 56, 62), Mat = Enum.Material.Metal },
		Demon_UpperTorso = { Color = Color3.fromRGB(126, 123, 122), Mat = Enum.Material.Slate },
		Demon_LowerTorso = { Color = Color3.fromRGB(120, 117, 116), Mat = Enum.Material.Slate },
		Demon_Medallion = { Color = Color3.fromRGB(220, 35, 35), Mat = Enum.Material.Neon },
		Demon_BeltAndSkirt = { Color = Color3.fromRGB(28, 28, 34), Mat = Enum.Material.Fabric },
		Demon_LeftUpperArm = { Color = Color3.fromRGB(54, 56, 64), Mat = Enum.Material.Metal },
		Demon_LeftLowerArm = { Color = Color3.fromRGB(52, 54, 62), Mat = Enum.Material.Metal },
		Demon_LeftHand = { Color = Color3.fromRGB(58, 60, 68), Mat = Enum.Material.Metal },
		Demon_RightUpperArm = { Color = Color3.fromRGB(122, 119, 118), Mat = Enum.Material.Slate },
		Demon_RightLowerArm = { Color = Color3.fromRGB(52, 54, 62), Mat = Enum.Material.Metal },
		Demon_RightHand = { Color = Color3.fromRGB(56, 58, 66), Mat = Enum.Material.Metal },
		Demon_LeftUpperLeg = { Color = Color3.fromRGB(48, 50, 56), Mat = Enum.Material.Metal },
		Demon_LeftLowerLeg = { Color = Color3.fromRGB(54, 56, 64), Mat = Enum.Material.Metal },
		Demon_LeftFoot = { Color = Color3.fromRGB(48, 50, 56), Mat = Enum.Material.Metal },
		Demon_RightUpperLeg = { Color = Color3.fromRGB(32, 32, 38), Mat = Enum.Material.Fabric },
		Demon_RightLowerLeg = { Color = Color3.fromRGB(58, 42, 34), Mat = Enum.Material.Leather },
		Demon_RightFoot = { Color = Color3.fromRGB(46, 36, 30), Mat = Enum.Material.Leather },
	}
	for _, desc in ipairs(visual:GetDescendants()) do
		local hasMeshTexture = desc:IsA("MeshPart") and (desc :: MeshPart).TextureID ~= ""
		if desc:IsA("BasePart") and not desc:FindFirstChildOfClass("SurfaceAppearance") and not hasMeshTexture then
			local key = desc.Name
			if not palette[key] and desc.Parent then
				key = desc.Parent.Name
			end
			local style = palette[key]
			if style then
				desc.Color = style.Color
				desc.Material = style.Mat
			else
				desc.Color = Color3.fromRGB(52, 54, 60)
				desc.Material = Enum.Material.Slate
			end
		end
	end
end

local function attachHeadRedGlow(demonModel: Model, root: BasePart)
	local head = resolveBasePart(demonModel:FindFirstChild("Demon_Head", true) or demonModel:FindFirstChild("Head", true))
	local host = head or root
	local glow = Instance.new("PointLight")
	glow.Name = "DemonHeadRedGlow"
	glow.Color = Color3.fromRGB(255, 45, 45)
	glow.Brightness = 1.6
	glow.Range = 18
	glow.Shadows = false
	glow.Parent = host
end

local function attachGreatsword(demonModel: Model, rootPart: BasePart)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local weapons = assets and assets:FindFirstChild("Weapons")
	local swordTemplate = weapons
		and (weapons:FindFirstChild("01_Demon_Greatsword") or weapons:FindFirstChild("Demon_Greatsword"))
	if not swordTemplate then
		return
	end

	local rightHand = resolveBasePart(
		demonModel:FindFirstChild("RightHand_Attachment", true)
			or demonModel:FindFirstChild("Demon_RightHand", true)
			or demonModel:FindFirstChild("RightHand", true)
	)
	local anchorPart = rightHand or rootPart

	local sword = swordTemplate:Clone()
	sword.Name = "EquippedGreatsword"
	sword.Parent = demonModel

	-- Auto-escalar espadón a ~8.5 studs si llegó en metros (2.4 studs)
	if sword:IsA("Model") then
		local _, sSize = sword:GetBoundingBox()
		local maxDim = math.max(sSize.X, sSize.Y, sSize.Z)
		if maxDim > 0.1 and maxDim < 5.0 then
			sword:ScaleTo(8.5 / maxDim)
		end
	end

	local holdCF = anchorPart.CFrame * CFrame.new(0, -0.4, -0.4) * CFrame.Angles(math.rad(-75), 0, math.rad(12))
	if sword:IsA("Model") then
		sword:PivotTo(holdCF)
	elseif sword:IsA("BasePart") then
		sword.CFrame = holdCF
	end

	local parts: { BasePart } = {}
	if sword:IsA("BasePart") then
		table.insert(parts, sword)
	end
	for _, d in ipairs(sword:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	for _, p in ipairs(parts) do
		if not p:FindFirstChildOfClass("SurfaceAppearance") then
			p.Color = Color3.fromRGB(58, 60, 68)
			p.Material = Enum.Material.Metal
		end
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.Massless = true
		local w = Instance.new("WeldConstraint")
		w.Part0 = anchorPart
		w.Part1 = p
		w.Parent = anchorPart
	end
end

-- Red de seguridad anti-invisibilidad si aún no se importó Demon_Penitent en ReplicatedStorage.Assets.Enemies
local function buildFallbackVisibleDemon(groundedPos: Vector3, container: Folder): Model
	local demon = Instance.new("Model")
	demon.Name = "Penitente_Temporal"
	demon:SetAttribute("IsEnemy", true)
	demon.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2.6, 4.2, 1.8)
	root.CFrame = CFrame.new(groundedPos + Vector3.new(0, 5.2, 0))
	root.Color = Color3.fromRGB(48, 44, 52)
	root.Material = Enum.Material.Slate
	root.Anchored = true
	root.CanCollide = true
	root.Parent = demon
	demon.PrimaryPart = root

	local head = Instance.new("Part")
	head.Name = "Demon_Head"
	head.Size = Vector3.new(1.8, 2.2, 1.6)
	head.CFrame = root.CFrame * CFrame.new(0, 3.3, 0)
	head.Color = Color3.fromRGB(20, 18, 22)
	head.Material = Enum.Material.SmoothPlastic
	head.CanCollide = false
	head.Massless = true
	head.Parent = demon
	local wHead = Instance.new("WeldConstraint")
	wHead.Part0 = root
	wHead.Part1 = head
	wHead.Parent = root

	local eyeGlow = Instance.new("Part")
	eyeGlow.Name = "Eyes"
	eyeGlow.Size = Vector3.new(1.1, 0.3, 0.25)
	eyeGlow.CFrame = head.CFrame * CFrame.new(0, 0.25, -0.82)
	eyeGlow.Color = Color3.fromRGB(235, 32, 32)
	eyeGlow.Material = Enum.Material.Neon
	eyeGlow.CanCollide = false
	eyeGlow.Massless = true
	eyeGlow.Parent = demon
	local wEyes = Instance.new("WeldConstraint")
	wEyes.Part0 = head
	wEyes.Part1 = eyeGlow
	wEyes.Parent = head

	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = Config.Demon.MaxHealth
	humanoid.Health = Config.Demon.MaxHealth
	humanoid.WalkSpeed = Config.Demon.WalkSpeed
	humanoid.HipHeight = 3.1
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.Parent = demon

	attachHeadRedGlow(demon, root)
	createOverheadBar(root, humanoid, Config.Demon.DisplayName .. " (Importa .glb)")
	demon.Parent = container

	task.defer(function()
		if root and root.Parent then
			root.Anchored = false
			root:SetNetworkOwner(nil)
		end
	end)

	return demon
end

local function findDemonTemplate(preferredName: string?): Instance?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local enemies = assets and assets:FindFirstChild("Enemies")
	if not enemies then
		return nil
	end
	if preferredName then
		local pref = enemies:FindFirstChild(preferredName)
		if pref then
			return pref
		end
	end
	return enemies:FindFirstChild("AyaHuma")
		or enemies:FindFirstChild("Penitent_Stylized")
		or enemies:FindFirstChild("Demon_Penitent")
		or enemies:FindFirstChild("01_Demon_Penitent")
end

local function buildDemonFromTemplate(
	spawnPos: Vector3,
	container: Folder,
	opts: { DisplayName: string?, MaxHealth: number?, CoinReward: number?, SkipGroundRaycast: boolean?, TemplateName: string? }?
): Model
	local groundY = if (opts and opts.SkipGroundRaycast) then spawnPos.Y else raycastGroundY(spawnPos.X, spawnPos.Z, spawnPos.Y)
	local groundedPos = Vector3.new(spawnPos.X, groundY, spawnPos.Z)

	local displayName = (opts and opts.DisplayName) or Config.Demon.DisplayName
	local maxHP = (opts and opts.MaxHealth) or Config.Demon.MaxHealth
	local coinReward = (opts and opts.CoinReward) or Config.Demon.CoinReward

	local template = findDemonTemplate(opts and opts.TemplateName or nil)
	if not template then
		warn("[EnemyService] No se encontró ReplicatedStorage.Assets.Enemies.Demon_Penitent (ni 01_Demon_Penitent). Usando rig temporal visible.")
		local fb = buildFallbackVisibleDemon(groundedPos, container)
		fb:SetAttribute("CoinReward", coinReward)
		return fb
	end

	local demon = Instance.new("Model")
	demon.Name = "AyaHuma"
	demon:SetAttribute("IsEnemy", true)
	demon:SetAttribute("CoinReward", coinReward)
	demon.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local visual = template:Clone()
	visual.Name = "VisualBody"
	visual.Parent = demon

	if visual:IsA("Model") then
		-- Usar WorldPivot en ejes del mundo (evita que PrimaryPart rotado de FBX invierta GetBoundingBox)
		visual.PrimaryPart = nil
		-- Auto-escalar a ~11.2 studs (cuerpo + halo) si Roblox importó 1m = 1 stud (~1.9–3.3 studs)
		local _, rawSize = visual:GetBoundingBox()
		if rawSize.Y > 0.1 and rawSize.Y < 7.0 then
			visual:ScaleTo(11.2 / rawSize.Y)
		end
		visual:PivotTo(CFrame.new(groundedPos))
		local bCF, bSize = visual:GetBoundingBox()
		local minY = bCF.Position.Y - (bSize.Y * 0.5)
		visual:PivotTo(visual:GetPivot() + Vector3.new(0, groundY - minY, 0))
	elseif visual:IsA("BasePart") then
		visual.CFrame = CFrame.new(groundedPos + Vector3.new(0, visual.Size.Y * 0.5, 0))
	end

	styleDemonVisual(visual)

	local bCF, bSize = demon:GetBoundingBox()
	local totalHeight = math.clamp(bSize.Y, 6.0, 14.0)
	local rootHeight = 3.6
	local centerY = groundY + (totalHeight * 0.45)

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2.8, rootHeight, 2.2)
	root.CFrame = CFrame.new(bCF.Position.X, centerY, bCF.Position.Z)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = true
	root.CanQuery = true
	root.Parent = demon
	demon.PrimaryPart = root

	for _, desc in ipairs(visual:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.Anchored = false
			desc.CanCollide = false
			desc.CanQuery = true
			desc.Massless = true
		end
	end
	if visual:IsA("BasePart") then
		visual.Anchored = false
		visual.CanCollide = false
		visual.CanQuery = true
		visual.Massless = true
	end

	local connectedJoints = DemonAnimator.RigAndRegister(demon, root, visual)
	if not loggedRigOnce then
		loggedRigOnce = true
		print("[EnemyService] Motor6D conectados en Demon_Penitent: " .. table.concat(connectedJoints, ", "))
	end

	attachGreatsword(demon, root)

	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = maxHP
	humanoid.Health = maxHP
	humanoid.WalkSpeed = Config.Demon.WalkSpeed
	humanoid.HipHeight = math.max(1.2, (centerY - groundY) - (rootHeight * 0.5))
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.Parent = demon

	attachHeadRedGlow(demon, root)
	createOverheadBar(root, humanoid, displayName)
	demon.Parent = container

	task.defer(function()
		if root and root.Parent then
			root.Anchored = false
			root:SetNetworkOwner(nil)
		end
	end)

	print(string.format("[EnemyService] Penitente real spawneado en (%.1f, %.1f, %.1f) | HipHeight=%.2f", groundedPos.X, groundY, groundedPos.Z, humanoid.HipHeight))
	return demon
end

local function findNearestPlayer(pos: Vector3, maxDist: number): (Player?, BasePart?, number)
	local bestPlayer: Player? = nil
	local bestRoot: BasePart? = nil
	local bestDist = maxDist
	local maxCombatZ = Config.Demon.CombatZoneMaxZ or 74.0

	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		if char then
			local hum = char:FindFirstChildOfClass("Humanoid")
			local r = char:FindFirstChild("HumanoidRootPart") :: BasePart?
			-- Zonas Seguras (Paseo Comercial y Plaza Colonial Redonda): los demonios ignoran al jugador
			if hum and r and hum.Health > 0 and not Config.IsInSafeZone(r.Position) then
				local d = (r.Position - pos).Magnitude
				if d < bestDist then
					bestDist = d
					bestPlayer = player
					bestRoot = r
				end
			end
		end
	end

	return bestPlayer, bestRoot, bestDist
end

type DemonAIOpts = {
	AttackDamage: number?,
	LeashRadius: number?,
	ZoneName: string?,
	RespawnOpts: { DisplayName: string?, MaxHealth: number?, CoinReward: number?, SkipGroundRaycast: boolean?, TemplateName: string? }?,
}

local function runDemonAI(demon: Model, homePos: Vector3, container: Folder, aiOpts: DemonAIOpts?)
	local humanoid = demon:FindFirstChildOfClass("Humanoid")
	local root = demon:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root then
		return
	end

	local alive = true
	local lastAttack = 0.0
	local lastGapCloser = 0.0
	local strafeSign = if math.random() < 0.5 then 1 else -1
	local nextStrafeFlip = 0.0
	local nextPatrol = 0.0
	local attackDmg = (aiOpts and aiOpts.AttackDamage) or Config.Demon.AttackDamage
	local leashRadius = aiOpts and aiOpts.LeashRadius
	local zoneName = (aiOpts and aiOpts.ZoneName) or "Plaza"
	demon:SetAttribute("EnemyZone", zoneName)

	humanoid.Died:Connect(function()
		if not alive then
			return
		end
		alive = false

		local killer = lastAttackerByEnemy[demon]
		if not killer then
			local p, _, _ = findNearestPlayer(root.Position, 80)
			killer = p
		end
		lastAttackerByEnemy[demon] = nil
		consecutiveHitsByEnemy[demon] = nil

		if killer then
			local rewardAttr = demon:GetAttribute("CoinReward")
			local reward = if type(rewardAttr) == "number" then rewardAttr else Config.Demon.CoinReward
			GameLoop.AddKillReward(killer, reward)
			local xpGain = if zoneName == "Catacombs" then 90 else 45
			ProgressionService.AddXP(killer, xpGain)
			-- Drop de material persistente en SessionData (EsenciaAyaHuma)
			local api = game:GetService("ServerStorage"):FindFirstChild("PlayerDataAPI")
			local getFn = api and api:FindFirstChild("GetData")
			local syncFn = api and api:FindFirstChild("SyncUI")
			if getFn and getFn:IsA("BindableFunction") then
				local data = getFn:Invoke(killer)
				if type(data) == "table" and type(data.Materials) == "table" then
					data.Materials.EsenciaAyaHuma = (tonumber(data.Materials.EsenciaAyaHuma) or 0) + 1
				end
			end
			if syncFn and syncFn:IsA("BindableFunction") then
				syncFn:Invoke(killer)
			end
		end

		-- Muerte dramática fluida: cae de rodillas -> colapsa al suelo + cenizas oscuras (cero explosión de piezas)
		humanoid.BreakJointsOnDeath = false
		DemonAnimator.TriggerDeathCollapse(demon)
		Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "DeathAshes", Position = root.Position + Vector3.new(0, 2.5, 0), Theme = "AyaHuma" })

		local deathFX = Instance.new("ParticleEmitter")
		deathFX.Color = ColorSequence.new(Color3.fromRGB(38, 32, 42), Color3.fromRGB(165, 35, 30))
		deathFX.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.8), NumberSequenceKeypoint.new(1, 0) })
		deathFX.Lifetime = NumberRange.new(0.6, 1.2)
		deathFX.Speed = NumberRange.new(2, 8)
		deathFX.SpreadAngle = Vector2.new(180, 90)
		deathFX.Rate = 0
		deathFX.Parent = root
		deathFX:Emit(32)

		for _, d in ipairs(demon:GetDescendants()) do
			if d:IsA("BasePart") then
				d.CanCollide = false
				d.CanQuery = false
			end
		end
		root.Anchored = true
		Debris:AddItem(demon, 1.8)

		task.delay(Config.Demon.RespawnDelay, function()
			if container.Parent then
				local fresh = buildDemonFromTemplate(homePos, container, aiOpts and aiOpts.RespawnOpts or nil)
				runDemonAI(fresh, homePos, container, aiOpts)
			end
		end)
	end)

	task.spawn(function()
		local maxCombatZ = Config.Demon.CombatZoneMaxZ or 74.0
		while alive and demon.Parent do
			-- Si está aturdido por un Parry perfecto del jugador, espera inmóvil
			local stunUntil = demon:GetAttribute("StunUntil")
			if type(stunUntil) == "number" and os.clock() < stunUntil then
				humanoid:MoveTo(root.Position)
				task.wait(0.15)
				continue
			end

			-- Leashing por zona: en Plaza respeta CombatZoneMaxZ; en Catacumbas/zonas cerradas respeta LeashRadius (35 studs)
			if leashRadius then
				local distHome = (root.Position - homePos).Magnitude
				if distHome > leashRadius then
					humanoid.WalkSpeed = Config.Demon.WalkSpeed
					humanoid:MoveTo(homePos)
					task.wait(0.6)
					continue
				end
			elseif zoneName == "Plaza" and (root.Position.Z > (maxCombatZ - 2.0) or Config.IsInSafeZone(root.Position)) then
				humanoid.WalkSpeed = Config.Demon.WalkSpeed
				humanoid:MoveTo(homePos)
				task.wait(0.6)
				continue
			end

			local searchRange = if leashRadius then math.min(Config.Demon.AggroRange, leashRadius) else Config.Demon.AggroRange
			local targetPlayer, targetRoot, dist = findNearestPlayer(root.Position, searchRange)
			if targetRoot and leashRadius and (targetRoot.Position - homePos).Magnitude > (leashRadius + 6) then
				targetPlayer, targetRoot = nil, nil
			end

			if targetPlayer and targetRoot then
				local now = os.clock()
				-- Si acaba de hacer backstep defensivo, reinicia cooldown para contraatacar al instante
				local counterAt = demon:GetAttribute("TriggerCounterAttack")
				if type(counterAt) == "number" and (now - counterAt) < 0.45 then
					lastAttack = 0
					demon:SetAttribute("TriggerCounterAttack", nil)
				end

				-- 4. Salto / Estocada Caza-Fugas si el jugador se aleja entre 16 y 26 studs
				if dist >= 16 and dist <= 26 and (now - lastGapCloser) >= 4.2 and (now - lastAttack) >= 1.1 then
					lastGapCloser = now
					lastAttack = now
					humanoid:MoveTo(root.Position)
					local lookTarget = Vector3.new(targetRoot.Position.X, root.Position.Y, targetRoot.Position.Z)
					root.CFrame = CFrame.lookAt(root.Position, lookTarget)
					DemonAnimator.TriggerAttack(demon, "LungeThrust")

					local hl = Instance.new("Highlight")
					hl.FillColor = Color3.fromRGB(235, 35, 85)
					hl.OutlineColor = Color3.fromRGB(255, 210, 110)
					hl.FillTransparency = 0.35
					hl.Adornee = demon
					hl.Parent = demon
					task.wait(0.35)
					if hl.Parent then hl:Destroy() end

					if alive and demon.Parent and targetRoot.Parent then
						local stunC = demon:GetAttribute("StunUntil")
						if not (type(stunC) == "number" and os.clock() < stunC) then
							local fwd = (targetRoot.Position - root.Position) * Vector3.new(1, 0, 1)
							if fwd.Magnitude > 0.1 then
								root.AssemblyLinearVelocity = fwd.Unit * 58 + Vector3.new(0, 7, 0)
							end
							task.wait(0.22)
							if alive and demon.Parent and targetRoot.Parent and (targetRoot.Position - root.Position).Magnitude <= 12.5 then
								CombatService.ResolveIncomingEnemyHit(targetPlayer, demon, math.round(attackDmg * 1.2))
							end
						end
					end
					task.wait(0.35)
					continue
				end

				if dist <= Config.Demon.AttackRange then
					if now - lastAttack >= Config.Demon.AttackCooldown then
						lastAttack = now
						humanoid:MoveTo(root.Position)

						local lookTarget = Vector3.new(targetRoot.Position.X, root.Position.Y, targetRoot.Position.Z)
						root.CFrame = CFrame.lookAt(root.Position, lookTarget)

						-- Alternar dinámicamente: Combo 2 Golpes (QuickSlash+Revés), Delayed Overhead (0.75s) y LungeThrust
						local roll = math.random(1, 3)
						local atkType: "QuickSlash" | "OverheadSlam" | "LungeThrust" = if roll == 1
							then "QuickSlash"
							elseif roll == 2 then "OverheadSlam"
							else "LungeThrust"
						-- Telegrafiado Souls (mínimo 0.45s) para dar ventana real de esquive o Parry
						local windupSec = if atkType == "QuickSlash" then 0.45 elseif atkType == "OverheadSlam" then 0.72 else 0.48
						local dmgMult = if atkType == "OverheadSlam" then 1.50 elseif atkType == "LungeThrust" then 1.20 else 1.0

						DemonAnimator.TriggerAttack(demon, atkType)
						Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "Telegraph", Position = root.Position + Vector3.new(0, 3.2, 0), Theme = "AyaHuma" })

						local telegraph = Instance.new("Highlight")
						telegraph.FillColor = if atkType == "OverheadSlam"
							then Color3.fromRGB(255, 165, 25)
							elseif atkType == "LungeThrust" then Color3.fromRGB(235, 30, 85)
							else Color3.fromRGB(255, 55, 40)
						telegraph.OutlineColor = Color3.fromRGB(255, 220, 110)
						telegraph.FillTransparency = if atkType == "OverheadSlam" then 0.22 else 0.42
						telegraph.Adornee = demon
						telegraph.Parent = demon

						task.wait(windupSec)
						if telegraph.Parent then
							telegraph:Destroy()
						end

						-- Impulso de embestida en LungeThrust
						if atkType == "LungeThrust" and alive and demon.Parent then
							local fwd = (lookTarget - root.Position) * Vector3.new(1, 0, 1)
							if fwd.Magnitude > 0.1 then
								root.AssemblyLinearVelocity = fwd.Unit * 48 + Vector3.new(0, 4, 0)
							end
						end

						local swordModel = demon:FindFirstChild("EquippedGreatsword")
						if swordModel then
							local bladeP = resolveBasePart(swordModel)
							if bladeP then
								Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SwingTrail", Part = bladeP, Theme = "AyaHuma", Duration = 0.32 })
							end
						end
						-- Arco de Corte 3D oscuro/rojo en el instante real del golpe
						local slashStyle = if atkType == "OverheadSlam" then "VerticalSlam"
							elseif atkType == "LungeThrust" then "ThrustCone"
							else "HorizontalRL"
						Remotes.Get("EnemyVFX"):FireAllClients({
							Kind = "SlashArc",
							CFrame = root.CFrame,
							Style = slashStyle,
							Theme = "AyaHuma",
							Scale = if atkType == "OverheadSlam" then 1.45 else 1.22,
						})
						if atkType == "OverheadSlam" and alive and demon.Parent then
							Remotes.Get("EnemyVFX"):FireAllClients({
								Kind = "GroundWave",
								Position = root.Position + root.CFrame.LookVector * 5.0 - Vector3.new(0, 2.8, 0),
								Radius = 9,
								Theme = "AyaHuma",
							})
						end
						if swordModel then
							local bladeGlow = Instance.new("Highlight")
							bladeGlow.FillColor = if atkType == "OverheadSlam" then Color3.fromRGB(255, 175, 35) else Color3.fromRGB(255, 40, 30)
							bladeGlow.OutlineColor = Color3.fromRGB(255, 225, 130)
							bladeGlow.FillTransparency = 0.15
							bladeGlow.Adornee = swordModel
							bladeGlow.Parent = swordModel
							Debris:AddItem(bladeGlow, 0.24)
						end

						if atkType == "OverheadSlam" and alive and demon.Parent then
							local slamPart = Instance.new("Part")
							slamPart.Size = Vector3.new(4, 0.5, 4)
							slamPart.CFrame = CFrame.new(root.Position + root.CFrame.LookVector * 5.0 - Vector3.new(0, 2.8, 0))
							slamPart.Transparency = 1
							slamPart.Anchored = true
							slamPart.CanCollide = false
							slamPart.CanQuery = false
							slamPart.Parent = Workspace
							local sparks = Instance.new("ParticleEmitter")
							sparks.Color = ColorSequence.new(Color3.fromRGB(255, 185, 65), Color3.fromRGB(140, 110, 95))
							sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
							sparks.Lifetime = NumberRange.new(0.35, 0.7)
							sparks.Speed = NumberRange.new(10, 22)
							sparks.SpreadAngle = Vector2.new(80, 80)
							sparks.Rate = 0
							sparks.Parent = slamPart
							sparks:Emit(26)
							Debris:AddItem(slamPart, 1.0)
						end

						if alive and demon.Parent and targetRoot.Parent then
							local stunCheck = demon:GetAttribute("StunUntil")
							if type(stunCheck) == "number" and os.clock() < stunCheck then
								continue
							end
							local toTarget = (targetRoot.Position - root.Position) * Vector3.new(1, 0, 1)
							local hitDist = toTarget.Magnitude
							local hitReach = if atkType == "LungeThrust" then (Config.Demon.AttackRange + 4.5) else (Config.Demon.AttackRange + 2.8)
							local inFront = (hitDist < 2.2) or (hitDist > 0.01 and toTarget.Unit:Dot(root.CFrame.LookVector) >= 0.15)
							local targetChar = targetRoot.Parent
							local targetHum = targetChar and targetChar:FindFirstChildOfClass("Humanoid")
							if targetHum and targetHum.Health > 0 and hitDist <= hitReach and inFront then
								local finalDmg = math.round(attackDmg * dmgMult)
								local killed = CombatService.ResolveIncomingEnemyHit(targetPlayer, demon, finalDmg)
								if killed then
									DemonAnimator.TriggerVictoryPose(demon, 1.8)
									Remotes.Get("PlayerExecuted"):FireClient(targetPlayer, { Demon = demon })
									task.wait(1.8)
									continue
								end
							end

							-- 2. Combo de 2 Golpes: si fue QuickSlash y no lo parrearon, suelta un revés 0.35s después
							if atkType == "QuickSlash" and alive and demon.Parent and targetRoot.Parent then
								-- Pausa de recuperación Souls (0.68s) para ventana clara de contraataque
						task.wait(0.68)
								local stun2 = demon:GetAttribute("StunUntil")
								if alive and demon.Parent and targetRoot.Parent and not (type(stun2) == "number" and os.clock() < stun2) then
									local look2 = Vector3.new(targetRoot.Position.X, root.Position.Y, targetRoot.Position.Z)
									root.CFrame = CFrame.lookAt(root.Position, look2)
									DemonAnimator.TriggerAttack(demon, "QuickSlash")
									Remotes.Get("EnemyVFX"):FireAllClients({
										Kind = "SlashArc",
										CFrame = root.CFrame,
										Style = "HorizontalLR",
										Theme = "AyaHuma",
										Scale = 1.18,
									})
									if (targetRoot.Position - root.Position).Magnitude <= (Config.Demon.AttackRange + 3.0) then
										local killed2 = CombatService.ResolveIncomingEnemyHit(targetPlayer, demon, math.round(attackDmg * 0.95))
										if killed2 then
											DemonAnimator.TriggerVictoryPose(demon, 1.8)
											Remotes.Get("PlayerExecuted"):FireClient(targetPlayer, { Demon = demon })
											task.wait(1.8)
										end
									end
								end
							end
						end
						-- Pausa de recuperación Souls (0.68s) para ventana clara de contraataque
						task.wait(0.68)
					else
						-- Rodeo lateral táctico mientras recarga entre ataques
						if now >= nextStrafeFlip then
							nextStrafeFlip = now + 1.4
							strafeSign = -strafeSign
						end
						local toP = (targetRoot.Position - root.Position) * Vector3.new(1, 0, 1)
						if toP.Magnitude > 0.1 then
							local rightVec = toP.Unit:Cross(Vector3.new(0, 1, 0))
							humanoid.WalkSpeed = Config.Demon.WalkSpeed * 0.95
							humanoid:MoveTo(root.Position + rightVec * (strafeSign * 7.5))
						end
						task.wait(0.22)
					end
				elseif dist <= 15.5 then
					-- 1. Movimiento táctico (Strafe encorvado rodeando al jugador al acercarse a 14 studs)
					if now >= nextStrafeFlip then
						nextStrafeFlip = now + 1.5
						strafeSign = -strafeSign
					end
					local toP = (targetRoot.Position - root.Position) * Vector3.new(1, 0, 1)
					if toP.Magnitude > 0.1 then
						local dir = toP.Unit
						local rightVec = dir:Cross(Vector3.new(0, 1, 0))
						humanoid.WalkSpeed = Config.Demon.ChaseSpeed * 0.92
						humanoid:MoveTo(root.Position + (dir * 5.0 + rightVec * (strafeSign * 6.5)))
					end
					task.wait(0.24)
				else
					humanoid.WalkSpeed = Config.Demon.ChaseSpeed
					local path = PathfindingService:CreatePath({
						AgentRadius = 2.4,
						AgentHeight = 10.0,
						AgentCanJump = false,
					})
					local ok = pcall(function()
						path:ComputeAsync(root.Position, targetRoot.Position)
					end)
					if ok and path.Status == Enum.PathStatus.Success then
						local waypoints = path:GetWaypoints()
						local nextWp = waypoints[2] or waypoints[1]
						if nextWp then
							humanoid:MoveTo(nextWp.Position)
						else
							humanoid:MoveTo(targetRoot.Position)
						end
					else
						humanoid:MoveTo(targetRoot.Position)
					end
					task.wait(0.30)
				end
			else
				humanoid.WalkSpeed = Config.Demon.WalkSpeed
				local now = os.clock()
				if now >= nextPatrol then
					nextPatrol = now + math.random(3, 5)
					local patrolTarget = homePos + Vector3.new(math.random(-10, 10), 0, math.random(-10, 10))
					humanoid:MoveTo(patrolTarget)
				end
				task.wait(0.45)
			end
		end
	end)
end

function EnemyService.SpawnPlazaDemons()
	local existing = Workspace:FindFirstChild("Enemies")
	if existing then
		existing:Destroy()
	end
	local container = Instance.new("Folder")
	container.Name = "Enemies"
	container.Parent = Workspace

	local coordsSummary: { string } = {}
	for _, pt in ipairs(Config.Demon.SpawnPoints) do
		local demon = buildDemonFromTemplate(pt, container)
		local r = demon:FindFirstChild("HumanoidRootPart") :: BasePart?
		if r then
			table.insert(coordsSummary, string.format("(%.1f, %.1f, %.1f)", r.Position.X, r.Position.Y, r.Position.Z))
		end
		runDemonAI(demon, pt, container)
	end
	print(string.format("[EnemyService] Spawneados %d demonios en coordenadas: %s", #coordsSummary, table.concat(coordsSummary, " | ")))
end

-- Horda de 8 Penitentes dentro de la Basílica (spawneados con Raycast sobre L1_Floor)
function EnemyService.SpawnInteriorDemons()
	local zone = Workspace:FindFirstChild("BasilicaInteriorChamber") or Workspace:FindFirstChild("BasilicaInteriorZone")
	local interior = zone and zone:FindFirstChild("Basilica_Interior")
	if not zone or not interior then
		return
	end

	local oldInt = Workspace:FindFirstChild("InteriorEnemies")
	if oldInt then
		oldInt:Destroy()
	end
	local container = Instance.new("Folder")
	container.Name = "InteriorEnemies"
	container.Parent = Workspace

	local originX, originY, originZ = 3000.0, 120.5, 0.0
	local fl = interior:FindFirstChild("L1_Floor_Main", true)
		or interior:FindFirstChild("L1_Floor", true)
		or interior:FindFirstChild("Interior_Floor", true)
	if fl and fl:IsA("BasePart") then
		originX, originY, originZ = fl.Position.X, fl.Position.Y + fl.Size.Y * 0.5, fl.Position.Z
	elseif fl and fl:IsA("Model") then
		local fCF, fSz = fl:GetBoundingBox()
		originX, originY, originZ = fCF.Position.X, fCF.Position.Y + fSz.Y * 0.5, fCF.Position.Z
	end

	-- Raycast vertical directo contra L1_Floor dentro de la nave (sin chocar con bóvedas ni techos)
	local function raycastInteriorFloor(x: number, z: number): number
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		if fl then
			params.FilterDescendantsInstances = { fl }
		else
			params.FilterDescendantsInstances = { interior }
		end
		local res = Workspace:Raycast(Vector3.new(x, originY + 14, z), Vector3.new(0, -32, 0), params)
		return res and res.Position.Y or originY
	end

	local specs = {
		{ X = originX - 9, Z = originZ + 48, Opts = nil },
		{ X = originX + 9, Z = originZ + 48, Opts = nil },
		{ X = originX - 10, Z = originZ - 8, Opts = nil },
		{ X = originX + 10, Z = originZ - 8, Opts = nil },
		{ X = originX - 34, Z = originZ + 12, Opts = nil },
		{ X = originX + 34, Z = originZ - 26, Opts = nil },
		{
			X = originX - 12,
			Z = originZ - 64,
			Opts = { DisplayName = "Guardián del Altar", MaxHealth = 280, CoinReward = 110 },
		},
		{
			X = originX + 12,
			Z = originZ - 64,
			Opts = { DisplayName = "Guardián del Altar", MaxHealth = 280, CoinReward = 110 },
		},
	}

	for _, sp in ipairs(specs) do
		local gy = raycastInteriorFloor(sp.X, sp.Z)
		local pos = Vector3.new(sp.X, gy, sp.Z)
		local mergedOpts = {
			DisplayName = sp.Opts and sp.Opts.DisplayName or nil,
			MaxHealth = sp.Opts and sp.Opts.MaxHealth or nil,
			CoinReward = sp.Opts and sp.Opts.CoinReward or nil,
			SkipGroundRaycast = true,
		}
		local demon = buildDemonFromTemplate(pos, container, mergedOpts)
		runDemonAI(demon, pos, container)
	end
	print(string.format("[EnemyService] Horda interior activa: %d Penitentes (Raycast sobre L1_Floor, incl. 2 Guardianes del Altar).", #specs))
end

-- Zona independiente "Catacombs": 8 Penitentes de las Catacumbas (+40% HP, +25% daño, 2x monedas, leash 35 studs)
function EnemyService.SpawnCatacombsDemons()
	local catChamber = Workspace:FindFirstChild("CatacombsChamber")
	local spawnsFolder = catChamber and catChamber:FindFirstChild("CatacombsEnemySpawns")
	if not catChamber or not spawnsFolder then
		return
	end

	local oldCat = Workspace:FindFirstChild("CatacombsEnemies")
	if oldCat then
		oldCat:Destroy()
	end
	local container = Instance.new("Folder")
	container.Name = "CatacombsEnemies"
	container.Parent = Workspace

	local catHP = math.round(Config.Demon.MaxHealth * 1.40)
	local catDmg = math.round(Config.Demon.AttackDamage * 1.25)
	local catCoins = Config.Demon.CoinReward * 2

	local spawned = 0
	for _, marker in ipairs(spawnsFolder:GetChildren()) do
		if marker:IsA("BasePart") then
			local pos = marker.Position
			local buildOpts = {
				DisplayName = "Aya Huma de las Catacumbas",
				MaxHealth = catHP,
				CoinReward = catCoins,
				SkipGroundRaycast = true,
				TemplateName = "AyaHuma",
			}
			local aiOpts: DemonAIOpts = {
				AttackDamage = catDmg,
				LeashRadius = 35,
				ZoneName = "Catacombs",
				RespawnOpts = buildOpts,
			}
			local demon = buildDemonFromTemplate(pos, container, buildOpts)
			runDemonAI(demon, pos, container, aiOpts)
			spawned += 1
		end
	end

	print(string.format("[EnemyService] Zona Catacombs activa: %d Penitentes de las Catacumbas (HP=%d, Dmg=%d, Coins=%d, Leash=35).", spawned, catHP, catDmg, catCoins))
end

-- Zona Centro Histórico (3 cuadras de combate entre la Basílica y la Gran Plaza Redonda)
function EnemyService.SpawnCityDemons()
	local ch = Workspace:FindFirstChild("CentroHistorico")
	local spawnsFolder = ch and ch:FindFirstChild("CityEnemySpawns")
	if not ch or not spawnsFolder then
		return
	end

	local oldCity = Workspace:FindFirstChild("CentroHistoricoEnemies")
	if oldCity then
		oldCity:Destroy()
	end
	local container = Instance.new("Folder")
	container.Name = "CentroHistoricoEnemies"
	container.Parent = Workspace

	local spawned = 0
	for _, marker in ipairs(spawnsFolder:GetChildren()) do
		if marker:IsA("BasePart") and marker:GetAttribute("EnemyType") == "AyaHuma" then
			local pos = marker.Position
			local buildOpts = {
				DisplayName = "Aya Huma del Centro Histórico",
				MaxHealth = math.round(Config.Demon.MaxHealth * 1.15),
				CoinReward = math.round(Config.Demon.CoinReward * 1.25),
				SkipGroundRaycast = false,
				TemplateName = "AyaHuma",
			}
			local aiOpts: DemonAIOpts = {
				AttackDamage = math.round(Config.Demon.AttackDamage * 1.10),
				LeashRadius = 56,
				ZoneName = "CentroHistorico",
				RespawnOpts = buildOpts,
			}
			local demon = buildDemonFromTemplate(pos, container, buildOpts)
			runDemonAI(demon, pos, container, aiOpts)
			spawned += 1
		end
	end

	print(string.format("[EnemyService] Centro Histórico activo: %d Aya Huma patrullando las 3 cuadras de combate.", spawned))
end

-- Hook listo para conectar al Jefe Gigante de las Catacumbas sobre Workspace.CatacombsChamber.BossSpawnPoint
function EnemyService.SpawnCatacombsBoss(bossTemplateName: string?): Model?
	local catChamber = Workspace:FindFirstChild("CatacombsChamber")
	local bossMarker = catChamber and catChamber:FindFirstChild("BossSpawnPoint") :: BasePart?
	if not bossMarker then
		warn("[EnemyService] No se encontró Workspace.CatacombsChamber.BossSpawnPoint. Ejecuta SetupCatacombs primero.")
		return nil
	end

	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local enemies = assets and assets:FindFirstChild("Enemies")
	local template = enemies and enemies:FindFirstChild(bossTemplateName or "CatacombsBoss")
	if not template or not template:IsA("Model") then
		print("[EnemyService] BossSpawnPoint listo en " .. tostring(bossMarker.Position) .. " — esperando importar modelo del Jefe en ReplicatedStorage.Assets.Enemies.")
		return nil
	end

	local oldBoss = Workspace:FindFirstChild("CatacombsBossInstance")
	if oldBoss then
		oldBoss:Destroy()
	end
	local boss = template:Clone()
	boss.Name = "CatacombsBossInstance"
	boss:SetAttribute("IsEnemy", true)
	boss:SetAttribute("IsBoss", true)
	boss:SetAttribute("EnemyZone", "CatacombsBoss")
	boss:PivotTo(bossMarker.CFrame)
	boss.Parent = Workspace
	print("[EnemyService] Jefe de las Catacumbas spawneado en BossSpawnPoint.")
	return boss
end

return EnemyService
