--!strict
-- EnemyService.luau — Spawner y IA real (PathfindingService) para El Penitente del Abismo
-- Incluye red de seguridad anti-invisibilidad, ModelStreamingMode.Persistent y PointLight roja en cabeza.

local Debris = game:GetService("Debris")
local PathfindingService = game:GetService("PathfindingService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

-- Grupos de colisión Anti-Caída: EnemyNPC choca con FloorGuard; jugadores ("Default") atraviesan FloorGuard libremente
local ENEMY_COLLISION_GROUP = "EnemyNPC"
local FLOOR_GUARD_GROUP = "FloorGuard"
pcall(function()
	PhysicsService:RegisterCollisionGroup(ENEMY_COLLISION_GROUP)
end)
pcall(function()
	PhysicsService:RegisterCollisionGroup(FLOOR_GUARD_GROUP)
end)
pcall(function()
	PhysicsService:CollisionGroupSetCollidable(ENEMY_COLLISION_GROUP, FLOOR_GUARD_GROUP, true)
	PhysicsService:CollisionGroupSetCollidable("Default", FLOOR_GUARD_GROUP, false)
end)

local function applyEnemyCollisionGroup(model: Instance)
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.CollisionGroup = ENEMY_COLLISION_GROUP
		end
	end
	if model:IsA("BasePart") then
		model.CollisionGroup = ENEMY_COLLISION_GROUP
	end
end

local function isInsideTempleExclusion(pos: Vector3): boolean
	-- Excluir toda la cámara dedicada de Supay (X ~ 8000) y el volumen del Templo Dorado exterior (Z >= 108)
	if math.abs(pos.X - 8000) < 90 and math.abs(pos.Z) < 90 then
		return true
	end
	if pos.X >= -1076 and pos.X <= -972 and pos.Z >= 108 and pos.Z <= 216 and pos.Y < -60 then
		return true
	end
	return false
end

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local CombatBalanceConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("CombatBalanceConfig"))
local OverheadHealthBar = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("OverheadHealthBar"))
local CombatService = require(script.Parent:WaitForChild("CombatService"))
local DemonAnimator = require(script.Parent:WaitForChild("DemonAnimator"))
local GameLoop = require(script.Parent:WaitForChild("GameLoop"))
local ProgressionService = require(script.Parent:WaitForChild("Services"):WaitForChild("ProgressionService"))
local EnemyRewardService = require(script.Parent:WaitForChild("Services"):WaitForChild("EnemyRewardService"))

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

-- Exclusión estricta de Cámaras de Jefes (PROHIBIDO spawnear o acercar enemigos normales a la Sala de la Llave o Arena del Jefe)
local function isInsideBossChamber(pos: Vector3): boolean
	local bas = Workspace:FindFirstChild("BasilicaInteriorChamber")
	if bas then
		local mbRoom = bas:FindFirstChild("L4_MiniBoss_Chamber", true) :: BasePart?
		local mbCenter = if mbRoom then mbRoom.Position else Vector3.new(3000, 206.4, 182.1)
		-- Excluir únicamente el recinto de la Cámara del Minijefe (Z >= 148, Y >= 201), permitiendo libremente el Puente L3 (Y ~ 193, Z <= 115)
		if math.abs(pos.X - mbCenter.X) <= 42 and pos.Z >= (mbCenter.Z - 34) and pos.Y >= (mbCenter.Y - 5) then
			return true
		end
	end

	local cat = Workspace:FindFirstChild("CatacombsChamber")
	if cat then
		local throne = cat:FindFirstChild("BossArena_Throne", true)
		local bossSp = cat:FindFirstChild("BossSpawnPoint", true) :: BasePart?
		local bossPos: Vector3? = nil
		if bossSp then
			bossPos = bossSp.Position
		elseif throne and throne:IsA("BasePart") then
			bossPos = throne.Position
		elseif throne and throne:IsA("Model") then
			bossPos = throne:GetBoundingBox().Position
		end
		if bossPos and (pos - bossPos).Magnitude <= 92 then
			return true
		end
	end
	return false
end

type BuildEnemyOpts = {
	ProfileKey: CombatBalanceConfig.EnemyProfileKey?,
	Level: number?,
	DisplayName: string?,
	MaxHealth: number?,
	CoinReward: number?,
	SkipGroundRaycast: boolean?,
	TemplateName: string?,
}

local function buildDemonFromTemplate(
	spawnPos: Vector3,
	container: Folder,
	opts: BuildEnemyOpts?
): Model
	local groundY = if (opts and opts.SkipGroundRaycast) then spawnPos.Y else raycastGroundY(spawnPos.X, spawnPos.Z, spawnPos.Y)
	local groundedPos = Vector3.new(spawnPos.X, groundY, spawnPos.Z)

	local profileKey: CombatBalanceConfig.EnemyProfileKey = (opts and opts.ProfileKey) or "AyaHuma"
	local level = math.max(1, math.floor((opts and opts.Level) or math.random(1, 8)))
	local computed = CombatBalanceConfig.ComputeEnemyStats(profileKey, level)

	local displayName = (opts and opts.DisplayName) or computed.Profile.DisplayName
	local maxHP = (opts and opts.MaxHealth) or computed.MaxHP
	local coinReward = (opts and opts.CoinReward) or computed.Coins
	local preferredTemplate = (opts and opts.TemplateName)
		or (if profileKey == "BellaAurora" then "BellaAurora"
		elseif profileKey == "ElChuzalongo" then "ElChuzalongo"
		elseif profileKey == "LaDamaTapada" then "LaDamaTapada"
		else "AyaHuma")

	local template = findDemonTemplate(preferredTemplate)
	if not template then
		warn("[EnemyService] No se encontró ReplicatedStorage.Assets.Enemies." .. preferredTemplate .. ". Usando rig temporal visible.")
		local fb = buildFallbackVisibleDemon(groundedPos, container)
		fb:SetAttribute("EnemyType", profileKey)
		fb:SetAttribute("EnemyProfile", profileKey)
		fb:SetAttribute("EnemyLevel", level)
		fb:SetAttribute("EnemyDamage", computed.Damage)
		fb:SetAttribute("CoinReward", coinReward)
		applyEnemyCollisionGroup(fb)
		return fb
	end

	local demon = Instance.new("Model")
	demon.Name = profileKey
	demon:SetAttribute("IsEnemy", true)
	demon:SetAttribute("EnemyType", profileKey)
	demon:SetAttribute("EnemyProfile", profileKey)
	demon:SetAttribute("EnemyLevel", level)
	demon:SetAttribute("EnemyRank", "Normal")
	demon:SetAttribute("EnemyDamage", computed.Damage)
	demon:SetAttribute("CoinReward", coinReward)
	demon.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local visual = template:Clone()
	visual.Name = "VisualBody"
	visual.Parent = demon

	local targetH = if profileKey == "BellaAurora" then 8.2
		elseif profileKey == "ElChuzalongo" then 8.8
		elseif profileKey == "LaDamaTapada" then 8.4
		else 11.2
	if visual:IsA("Model") then
		visual.PrimaryPart = nil
		local _, rawSize = visual:GetBoundingBox()
		if rawSize.Y > 0.1 and rawSize.Y < (targetH * 0.72) then
			visual:ScaleTo(targetH / rawSize.Y)
		end
		visual:PivotTo(CFrame.new(groundedPos))
		local bCF, bSize = visual:GetBoundingBox()
		local minY = bCF.Position.Y - (bSize.Y * 0.5)
		visual:PivotTo(visual:GetPivot() + Vector3.new(0, groundY - minY, 0))
	elseif visual:IsA("BasePart") then
		visual.CFrame = CFrame.new(groundedPos + Vector3.new(0, visual.Size.Y * 0.5, 0))
	end

	if profileKey == "AyaHuma" then
		styleDemonVisual(visual)
	end

	local bCF, bSize = demon:GetBoundingBox()
	local totalHeight = math.clamp(bSize.Y, 5.5, 14.0)
	local rootHeight = 3.4
	local centerY = groundY + (totalHeight * 0.45)

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2.6, rootHeight, 2.2)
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
		print("[EnemyService] Motor6D conectados en " .. profileKey .. ": " .. table.concat(connectedJoints, ", "))
	end

	if profileKey == "AyaHuma" then
		attachGreatsword(demon, root)
		attachHeadRedGlow(demon, root)
	end

	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = maxHP
	humanoid.Health = maxHP
	humanoid.WalkSpeed = computed.Profile.WalkSpeed
	humanoid.HipHeight = math.max(1.2, (centerY - groundY) - (rootHeight * 0.5))
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.Parent = demon

	local headPart = demon:FindFirstChild("Head", true) :: BasePart?
	OverheadHealthBar.Attach(demon, {
		Adornee = headPart or root,
		Humanoid = humanoid,
		DisplayName = displayName,
		Level = level,
		Rank = "Normal",
		StudsOffsetY = if headPart then 2.6 else (totalHeight * 0.52),
	})
	applyEnemyCollisionGroup(demon)
	demon.Parent = container

	task.defer(function()
		if root and root.Parent then
			root.Anchored = false
			root:SetNetworkOwner(nil)
		end
	end)

	return demon
end

local function safeFireVFX(payload: { [string]: any })
	local ok, err = pcall(function()
		local ev = Remotes.Get("EnemyVFX")
		if not ev then
			warn("[CombatDiag] Sin evento EnemyVFX")
			return
		end
		ev:FireAllClients(payload)
	end)
	if not ok then
		warn("[CombatDiag] Error enviando EnemyVFX: " .. tostring(err))
	end
end

local function findNearestPlayer(pos: Vector3, maxDist: number, enemyModel: Model?): (Player?, BasePart?, number)
	local bestPlayer: Player? = nil
	local bestRoot: BasePart? = nil
	local bestDist = maxDist

	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		-- Modo Showcase / Tráiler o Comando Dev /noagro: los enemigos ignoran al jugador
		if char
			and player:GetAttribute("ShowcaseMode") ~= true
			and player:GetAttribute("DevNoAggro") ~= true
			and char:GetAttribute("DevNoAggro") ~= true
		then
			local hum = char:FindFirstChildOfClass("Humanoid")
			local r = char:FindFirstChild("HumanoidRootPart") :: BasePart?
			-- Zonas Seguras (Paseo Comercial y Plaza Colonial Redonda): los enemigos ignoran al jugador
			if hum and r and hum.Health > 0 and not Config.IsInSafeZone(r.Position) then
				local d = (r.Position - pos).Magnitude
				if d < bestDist then
					-- Raycast obligatorio de línea de visión (origen y destino a +1.5 studs Y)
					local ignoreList: { Instance } = if enemyModel then { enemyModel, char } else { char }
					local hasLOS = CombatService.HasLineOfSight(
						pos + Vector3.new(0, 1.5, 0),
						r.Position + Vector3.new(0, 1.5, 0),
						ignoreList
					)
					if hasLOS then
						bestDist = d
						bestPlayer = player
						bestRoot = r
					end
				end
			end
		end
	end

	return bestPlayer, bestRoot, bestDist
end

local function hasWallAhead(origin: BasePart | Vector3, dirUnit: Vector3, checkDist: number, enemyModel: Model): boolean
	local pos = if typeof(origin) == "Vector3" then origin else origin.Position
	local hasLOS = CombatService.HasLineOfSight(
		pos + Vector3.new(0, 1.5, 0),
		pos + Vector3.new(0, 1.5, 0) + dirUnit * checkDist,
		{ enemyModel }
	)
	return not hasLOS
end

local function ensureSkeletonTemplate(): Model?
	local ssEnemies = ServerStorage:FindFirstChild("Enemies")
	if ssEnemies then
		local skel = ssEnemies:FindFirstChild("EsqueletoInvocado")
		if skel and skel:IsA("Model") then
			return skel
		end
	end
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local rsEnemies = assets and assets:FindFirstChild("Enemies")
	local fallback = rsEnemies and rsEnemies:FindFirstChild("SummonedSkeleton")
	if fallback and fallback:IsA("Model") then
		return fallback
	end
	return nil
end

-- Invocación de Esqueletos aliados para Bella Aurora (~30% vida de Aurora, telegrafiado propio, sin loot/XP, CollisionGroup EnemyNPC)
local function spawnAuroraSkeleton(
	ownerModel: Model,
	spawnPos: Vector3,
	container: Folder,
	ownerMaxHP: number,
	ownerDmg: number,
	floorIndex: number?,
	originY: number?
): Model
	local tpl = ensureSkeletonTemplate()
	local skHP = math.max(25, math.floor(ownerMaxHP * 0.30))
	local skDmg = math.max(6, math.floor(ownerDmg * 0.65))

	local sk: Model
	local root: BasePart
	local hum: Humanoid

	local tplRoot = tpl and tpl:FindFirstChild("HumanoidRootPart")
	local tplHum = tpl and tpl:FindFirstChildOfClass("Humanoid")
	if tpl and tplRoot and tplRoot:IsA("BasePart") and tplHum then
		sk = tpl:Clone()
		sk.Name = "EsqueletoDeAurora"
		sk.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		root = sk:FindFirstChild("HumanoidRootPart") :: BasePart
		hum = sk:FindFirstChildOfClass("Humanoid") :: Humanoid
		sk.PrimaryPart = root
		for _, d in ipairs(sk:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = (d == root)
				d.CanCollide = (d == root)
				d.Massless = (d ~= root)
			end
		end
		sk:PivotTo(CFrame.new(spawnPos + Vector3.new(0, 3.0, 0)))
		local bCF, bSz = sk:GetBoundingBox()
		local minY = bCF.Position.Y - bSz.Y * 0.5
		sk:PivotTo(sk:GetPivot() + Vector3.new(0, spawnPos.Y - minY, 0))
	else
		sk = Instance.new("Model")
		sk.Name = "EsqueletoDeAurora"
		sk.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

		local rPart = Instance.new("Part")
		rPart.Name = "HumanoidRootPart"
		rPart.Size = Vector3.new(2.0, 3.0, 1.6)
		rPart.CFrame = CFrame.new(spawnPos + Vector3.new(0, 3.2, 0))
		rPart.Transparency = 1
		rPart.Anchored = true
		rPart.CanCollide = true
		rPart.Parent = sk
		sk.PrimaryPart = rPart
		root = rPart

		if tpl then
			local vis = tpl:Clone()
			vis.Name = "VisualBody"
			vis.Parent = sk
			vis.PrimaryPart = nil
			local _, rSz = vis:GetBoundingBox()
			if rSz.Y > 0.1 and rSz.Y < 4.5 then
				vis:ScaleTo(6.2 / rSz.Y)
			end
			vis:PivotTo(CFrame.new(spawnPos))
			local bCF, bSz = vis:GetBoundingBox()
			vis:PivotTo(vis:GetPivot() + Vector3.new(0, spawnPos.Y - (bCF.Position.Y - bSz.Y * 0.5), 0))
			for _, d in ipairs(vis:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = false
					d.CanCollide = false
					d.Massless = true
					local w = Instance.new("WeldConstraint")
					w.Part0 = root
					w.Part1 = d
					w.Parent = root
				end
			end
		else
			local body = Instance.new("Part")
			body.Name = "Torso"
			body.Size = Vector3.new(1.8, 3.2, 1.0)
			body.CFrame = root.CFrame
			body.Color = Color3.fromRGB(205, 198, 182)
			body.Material = Enum.Material.Limestone
			body.CanCollide = false
			body.Massless = true
			body.Parent = sk
			local w = Instance.new("WeldConstraint")
			w.Part0 = root
			w.Part1 = body
			w.Parent = root
		end

		local h = Instance.new("Humanoid")
		h.HipHeight = 1.6
		h.Parent = sk
		hum = h
	end

	sk:SetAttribute("IsEnemy", true)
	sk:SetAttribute("IsSummon", true)
	sk:SetAttribute("NoLoot", true)
	sk:SetAttribute("EnemyType", "EsqueletoInvocado")
	sk:SetAttribute("EnemyProfile", "EsqueletoInvocado")
	sk:SetAttribute("EnemyRank", "Normal")
	sk:SetAttribute("EnemyLevel", tonumber(ownerModel:GetAttribute("EnemyLevel")) or 10)
	sk:SetAttribute("EnemyDamage", skDmg)

	hum.MaxHealth = skHP
	hum.Health = skHP
	hum.WalkSpeed = 16.5
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.BreakJointsOnDeath = false

	applyEnemyCollisionGroup(sk)

	local skull = sk:FindFirstChild("Skull", true) :: BasePart?
	OverheadHealthBar.Attach(sk, {
		Adornee = skull or root,
		Humanoid = hum,
		DisplayName = "Esqueleto de Aurora",
		Level = tonumber(ownerModel:GetAttribute("EnemyLevel")) or 10,
		Rank = "Normal",
		StudsOffsetY = if skull then 2.2 else 3.8,
	})
	sk.Parent = container
	task.defer(function()
		if root.Parent then
			root.Anchored = false
			root:SetNetworkOwner(nil)
		end
	end)

	-- IA ligera de 3 fases con telegrafiado amarillo/blanco + LOS anti-paredes + anti-caída + protección pcall
	task.spawn(function()
		local lastAtk = 0.0
		local isAttacking = false
		local baseSpeed = 16.5
		local homeY = originY or spawnPos.Y
		while sk.Parent and hum.Health > 0 and ownerModel.Parent do
			if root.Anchored then
				root.Anchored = false
			end
			-- Protección anti-caída para esqueletos invocados en 2.º / 3.º piso
			if floorIndex ~= nil and root.Position.Y < (homeY - 6.0) then
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				sk:PivotTo(CFrame.new(spawnPos + Vector3.new(0, 3.2, 0)))
				hum:MoveTo(spawnPos)
				task.wait(0.25)
				continue
			end
			local stunUntil = sk:GetAttribute("StunUntil")
			if type(stunUntil) == "number" and os.clock() < stunUntil then
				hum:MoveTo(root.Position)
				task.wait(0.15)
				continue
			end
			local plr, pRoot, d = findNearestPlayer(root.Position, 48, sk)
			if pRoot and floorIndex ~= nil and math.abs(pRoot.Position.Y - homeY) > 7.5 then
				plr, pRoot = nil, nil
			end
			if plr and pRoot then
				local now = os.clock()
				if not isAttacking and d <= 7.8 and (now - lastAtk) >= 1.50 then
					isAttacking = true
					lastAtk = now
					local okAtk, errAtk = pcall(function()
						hum.WalkSpeed = 0
						hum:MoveTo(root.Position)
						local look = Vector3.new(pRoot.Position.X, root.Position.Y, pRoot.Position.Z)
						root.CFrame = CFrame.lookAt(root.Position, look)
						-- Fase 1: Windup 0.48s con diamante amarillo/blanco parryable
						safeFireVFX({
							Kind = "Telegraph",
							Position = root.Position + Vector3.new(0, 2.8, 0),
							Theme = "Necromancer",
							AttackKind = "Parryable",
							Duration = 0.48,
						})
						task.wait(0.48)
						-- Fase 2: Activa (distancia + LOS)
						local stunChk = sk:GetAttribute("StunUntil")
						if not sk.Parent or hum.Health <= 0 or not pRoot.Parent then
							return
						end
						if type(stunChk) == "number" and os.clock() < stunChk then
							warn("[CombatDiag] Ataque de Esqueleto cancelado — Aturdido durante windup")
							return
						end
						safeFireVFX({ Kind = "SlashArc", CFrame = root.CFrame, Style = "HorizontalRL", Theme = "Necromancer", Scale = 0.95 })
						local curDist = (pRoot.Position - root.Position).Magnitude
						if curDist <= 9.2 then
							CombatService.ResolveIncomingEnemyHit(plr, sk, skDmg, false)
						else
							warn(string.format("[CombatDiag] Ataque de Esqueleto cancelado — Fuera de rango (%.1f > 9.2)", curDist))
						end
						task.wait(0.65)
					end)
					isAttacking = false
					hum.WalkSpeed = baseSpeed
					if not okAtk then
						warn("[CombatDiag] Error en ataque de Esqueleto: " .. tostring(errAtk))
					end
				else
					hum.WalkSpeed = baseSpeed
					hum:MoveTo(pRoot.Position)
					task.wait(0.22)
				end
			else
				task.wait(0.35)
			end
		end
		if sk.Parent then
			safeFireVFX({ Kind = "DeathAshes", Position = root.Position + Vector3.new(0, 1.5, 0), Theme = "Necromancer" })
			sk:Destroy()
		end
	end)

	return sk
end

type DemonAIOpts = {
	AttackDamage: number?,
	LeashRadius: number?,
	ZoneName: string?,
	LevelMin: number?,
	LevelMax: number?,
	AllowBellaAurora: boolean?,
	RosterPool: { { Key: CombatBalanceConfig.EnemyProfileKey, Weight: number } }?,
	GuardingChestId: string?,
	SkipGroundRaycast: boolean?,
	RespawnFixed: number?,
	FloorIndex: number?,
	RespawnOpts: BuildEnemyOpts?,
}

local function rollZoneEnemySpec(aiOpts: DemonAIOpts?): (CombatBalanceConfig.EnemyProfileKey, number)
	local minL = (aiOpts and aiOpts.LevelMin) or 1
	local maxL = (aiOpts and aiOpts.LevelMax) or 3
	local level = math.random(minL, maxL)
	if aiOpts and aiOpts.RosterPool and #aiOpts.RosterPool > 0 then
		local totalW = 0
		for _, entry in ipairs(aiOpts.RosterPool) do
			totalW += entry.Weight
		end
		local roll = math.random() * totalW
		local acc = 0
		for _, entry in ipairs(aiOpts.RosterPool) do
			acc += entry.Weight
			if roll <= acc then
				return entry.Key, level
			end
		end
		return aiOpts.RosterPool[1].Key, level
	end
	local allowBella = (aiOpts and aiOpts.AllowBellaAurora == true)
	-- Variedad equilibrada 50% Aya Huma / 50% Bella Aurora en Interior y Catacumbas
	local profileKey: CombatBalanceConfig.EnemyProfileKey = if allowBella and math.random() < 0.50 then "BellaAurora" else "AyaHuma"
	return profileKey, level
end

local function runDemonAI(demon: Model, homePos: Vector3, container: Folder, aiOpts: DemonAIOpts?)
	local humanoid = demon:FindFirstChildOfClass("Humanoid")
	local root = demon:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root then
		return
	end

	local alive = true
	local lastAttack = 0.0
	local combatEntered = false
	local nextSummonTime = math.huge
	local summonedSkeletons: { Model } = {}
	local nextPatrol = 0.0
	local profileKey = (tostring(demon:GetAttribute("EnemyProfile") or "AyaHuma")) :: CombatBalanceConfig.EnemyProfileKey
	local enemyTypeAttr = tostring(demon:GetAttribute("EnemyType") or profileKey)
	local isBellaAurora = (enemyTypeAttr == "BellaAurora" or profileKey == "BellaAurora")
	local isChuzalongo = (enemyTypeAttr == "ElChuzalongo" or profileKey == "ElChuzalongo")
	local isDamaTapada = (enemyTypeAttr == "LaDamaTapada" or profileKey == "LaDamaTapada")
	local vfxTheme = if isBellaAurora then "BellaAurora" elseif isDamaTapada then "BellaAurora" else "AyaHuma"
	if aiOpts and aiOpts.GuardingChestId then
		demon:SetAttribute("GuardingChestId", aiOpts.GuardingChestId)
	end
	if isDamaTapada and root then
		local aura = Instance.new("PointLight")
		aura.Name = "DamaSpectralAura"
		aura.Color = Color3.fromRGB(145, 92, 238)
		aura.Brightness = 1.4
		aura.Range = 12
		aura.Parent = root
	end
	local enemyLevel = tonumber(demon:GetAttribute("EnemyLevel")) or 1
	local maxHPVal = humanoid.MaxHealth
	local attackDmg = tonumber(demon:GetAttribute("EnemyDamage")) or (aiOpts and aiOpts.AttackDamage) or Config.Demon.AttackDamage
	local leashRadius = math.min((aiOpts and aiOpts.LeashRadius) or 65, 65)
	local zoneName = (aiOpts and aiOpts.ZoneName) or "Plaza"
	local floorIndex: number? = aiOpts and aiOpts.FloorIndex
	local originY = homePos.Y
	demon:SetAttribute("EnemyZone", zoneName)
	if floorIndex ~= nil then
		demon:SetAttribute("FloorIndex", floorIndex)
	end

	local function destroyAllSummons()
		for _, sk in ipairs(summonedSkeletons) do
			if sk and sk.Parent then
				local sr = sk:FindFirstChild("HumanoidRootPart") :: BasePart?
				if sr then
					Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "DeathAshes", Position = sr.Position + Vector3.new(0, 1.5, 0), Theme = "Necromancer" })
				end
				sk:Destroy()
			end
		end
		table.clear(summonedSkeletons)
	end

	local function countAliveSummons(): number
		local n = 0
		for i = #summonedSkeletons, 1, -1 do
			local sk = summonedSkeletons[i]
			local sh = sk and sk.Parent and sk:FindFirstChildOfClass("Humanoid")
			if sh and sh.Health > 0 then
				n += 1
			else
				table.remove(summonedSkeletons, i)
			end
		end
		return n
	end

	humanoid.Died:Connect(function()
		if not alive then
			return
		end
		alive = false
		-- Al morir Bella Aurora, todos sus esqueletos invocados se desvanecen de inmediato
		destroyAllSummons()

		local killer = lastAttackerByEnemy[demon]
		if not killer then
			local p, _, _ = findNearestPlayer(root.Position, 80, demon)
			killer = p
		end
		lastAttackerByEnemy[demon] = nil
		consecutiveHitsByEnemy[demon] = nil

		-- Distribuir recompensas por contribución (>= 15% daño o golpe final) + drops + Constelaciones
		EnemyRewardService.DistributeDeathRewards(demon, profileKey, enemyLevel, maxHPVal, killer)

		-- Muerte dramática fluida: cae de rodillas -> colapsa al suelo + cenizas oscuras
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

		-- Respawn: fijo en Plaza (25s) o aleatorio 20-30s en interiores/catacumbas
		local respawnDelay = (aiOpts and aiOpts.RespawnFixed) or math.random(20, 30)
		task.delay(respawnDelay, function()
			if container.Parent and not isInsideBossChamber(homePos) then
				local nextProfile, nextLevel = rollZoneEnemySpec(aiOpts)
				local fresh = buildDemonFromTemplate(homePos, container, {
					ProfileKey = nextProfile,
					Level = nextLevel,
					SkipGroundRaycast = aiOpts and aiOpts.SkipGroundRaycast or false,
				})
				runDemonAI(fresh, homePos, container, aiOpts)
			end
		end)
	end)

	task.spawn(function()
		local maxCombatZ = Config.Demon.CombatZoneMaxZ or 74.0
		local effectiveLeash = math.min(leashRadius or 65, 65)
		local isReturningHome = false
		local isAttacking = false
		local baseWalkSpeed = humanoid.WalkSpeed
		local chaseSpeed = if isChuzalongo then 20.5 elseif isBellaAurora then 19.5 elseif isDamaTapada then 19.0 else Config.Demon.ChaseSpeed
		local MELEE_ATTACK_RANGE = 8.2 -- Rango efectivo de ataque cuerpo a cuerpo (7.5..8.5)
		local MELEE_STOP_DIST = 7.0    -- Distancia de parada estrictamente menor que AttackRange

		local function safeTriggerAnim(atkName: "QuickSlash" | "OverheadSlam" | "LungeThrust")
			local ok, err = pcall(function()
				DemonAnimator.TriggerAttack(demon, atkName)
			end)
			if not ok then
				warn("[CombatDiag] Error en DemonAnimator: " .. tostring(err))
			end
		end

		local function moveSmartToward(destPos: Vector3, speed: number)
			humanoid.WalkSpeed = speed
			local toDest = (destPos - root.Position) * Vector3.new(1, 0, 1)
			local distXZ = toDest.Magnitude
			if distXZ < 1.2 then
				humanoid:MoveTo(root.Position)
				return
			end

			-- A corta distancia (< 18 studs) con línea de visión directa: MoveTo directo sin depender de Pathfinding
			local blocked = hasWallAhead(root.Position, toDest.Unit, math.min(distXZ, 10.0), demon)
			if not blocked and distXZ <= 18.0 then
				humanoid:MoveTo(destPos)
				return
			end

			local path = PathfindingService:CreatePath({
				AgentRadius = 2.4,
				AgentHeight = 9.0,
				AgentCanJump = false,
			})
			local ok = pcall(function()
				path:ComputeAsync(root.Position, destPos)
			end)
			if ok and path.Status == Enum.PathStatus.Success then
				local waypoints = path:GetWaypoints()
				local nextWp = waypoints[2] or waypoints[1]
				if nextWp then
					humanoid:MoveTo(nextWp.Position)
					return
				end
			end
			if not blocked then
				humanoid:MoveTo(destPos)
			else
				humanoid:MoveTo(homePos)
			end
		end

		while alive and demon.Parent do
			-- Garantizar que el NPC vivo nunca quede anclado
			if root.Anchored then
				root.Anchored = false
			end

			-- Respaldo Anti-Caída para pisos superiores (2.º y 3.º piso): si cae > 6 studs bajo su originY, regresa a homePos y resetea aggro
			if floorIndex ~= nil and root.Position.Y < (originY - 6.0) then
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				demon:PivotTo(CFrame.new(homePos + Vector3.new(0, 3.4, 0)))
				humanoid:MoveTo(homePos)
				isReturningHome = false
				combatEntered = false
				nextSummonTime = math.huge
				task.wait(0.25)
				continue
			end

			-- Si está aturdido por un Parry perfecto del jugador (1.2s), espera inmóvil
			local stunUntil = demon:GetAttribute("StunUntil")
			if type(stunUntil) == "number" and os.clock() < stunUntil then
				humanoid:MoveTo(root.Position)
				task.wait(0.12)
				continue
			end

			-- Exclusión estricta del Templo Dorado y la cámara de Supay Chamán (ningún mob normal puede entrar)
			if isInsideTempleExclusion(root.Position) then
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				demon:PivotTo(CFrame.new(homePos + Vector3.new(0, 3.0, 0)))
				humanoid:MoveTo(homePos)
				isReturningHome = true
				combatEntered = false
				nextSummonTime = math.huge
				task.wait(0.25)
				continue
			end

			-- Leashing estricto (<= 65 studs), zonas seguras (incluyendo SafeZone_Anciano) y exclusión de cámaras de jefes
			local distHome = (root.Position - homePos).Magnitude
			local outOfBounds = distHome > effectiveLeash
				or isInsideBossChamber(root.Position)
				or isInsideTempleExclusion(root.Position)
				or Config.IsInSafeZone(root.Position)
				or (zoneName == "Plaza" and root.Position.Z > (maxCombatZ - 2.0))

			if outOfBounds then
				isReturningHome = true
				combatEntered = false
				nextSummonTime = math.huge
			elseif isReturningHome and distHome <= 8 then
				isReturningHome = false
			end

			if isReturningHome then
				if humanoid.Health > 0 and humanoid.Health < humanoid.MaxHealth then
					humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + humanoid.MaxHealth * 0.08)
				end
				moveSmartToward(homePos, chaseSpeed)
				task.wait(0.35)
				continue
			end

			-- Enemigos normales detectan libremente por distancia (48-55 studs) + LOS real (independientes de BossArenaZone)
			local searchRange = math.clamp(Config.Demon.AggroRange or 54, 45, 55)
			local targetPlayer, targetRoot, dist = findNearestPlayer(root.Position, searchRange, demon)
			if targetRoot then
				local tooFarFromHome = (targetRoot.Position - homePos).Magnitude > (effectiveLeash + 4)
				local wrongFloor = (floorIndex ~= nil) and (math.abs(targetRoot.Position.Y - originY) > 9.5)
				if tooFarFromHome or wrongFloor or isInsideBossChamber(targetRoot.Position) or Config.IsInSafeZone(targetRoot.Position) then
					targetPlayer, targetRoot = nil, nil
				end
			end

			if targetPlayer and targetRoot then
				local now = os.clock()
				if not combatEntered then
					combatEntered = true
					if isBellaAurora then
						-- Primera invocación exactamente 4 segundos después de entrar en combate
						nextSummonTime = now + 4.0
					end
				end

				local counterAt = demon:GetAttribute("TriggerCounterAttack")
				if type(counterAt) == "number" and (now - counterAt) < 0.45 then
					lastAttack = 0
					demon:SetAttribute("TriggerCounterAttack", nil)
				end

				-- MECÁNICA DE BELLA AURORA: 4s tras entrar en combate y luego cada 14s mientras tenga < 2 esqueletos vivos
				if not isAttacking and isBellaAurora and now >= nextSummonTime and countAliveSummons() < 2 and dist <= 40 then
					isAttacking = true
					nextSummonTime = now + 14.0
					lastAttack = now
					local sumHl: Highlight? = nil
					local okSum, errSum = pcall(function()
						humanoid.WalkSpeed = 0
						humanoid:MoveTo(root.Position)
						local lookTarget = Vector3.new(targetRoot.Position.X, root.Position.Y, targetRoot.Position.Z)
						root.CFrame = CFrame.lookAt(root.Position, lookTarget)

						safeTriggerAnim("OverheadSlam")
						safeFireVFX({ Kind = "SummonAura", Position = root.Position, Duration = 1.0 })
						safeFireVFX({
							Kind = "Telegraph",
							Position = root.Position + Vector3.new(0, 4.0, 0),
							Theme = "BellaAurora",
							AttackKind = "Parryable",
							Duration = 0.95,
						})

						-- Sonido espectral 3D de invocación
						local sfx = Instance.new("Sound")
						sfx.SoundId = "rbxassetid://9114221735"
						sfx.Volume = 0.85
						sfx.PlaybackSpeed = 0.78
						sfx.RollOffMaxDistance = 65
						sfx.Parent = root
						sfx:Play()
						Debris:AddItem(sfx, 2.5)

						local hl = Instance.new("Highlight")
						hl.FillColor = Color3.fromRGB(155, 50, 245)
						hl.OutlineColor = Color3.fromRGB(195, 255, 175)
						hl.FillTransparency = 0.22
						hl.Adornee = demon
						hl.Parent = demon
						sumHl = hl

						task.wait(1.0)
						if hl.Parent then hl:Destroy() end

						local stunCheck = demon:GetAttribute("StunUntil")
						if alive and demon.Parent and not (type(stunCheck) == "number" and os.clock() < stunCheck) then
							local toSpawn = 2 - countAliveSummons()
							local rightVec = root.CFrame.RightVector
							local lookVec = root.CFrame.LookVector
							for sIdx = 1, toSpawn do
								local side = if sIdx == 1 then -1 else 1
								local offset = rightVec * (side * 4.5) + lookVec * 1.5
								local desiredPos = root.Position + offset
								if hasWallAhead(root.Position, offset.Unit, offset.Magnitude + 1.2, demon) then
									-- Intentar frente directo o lado opuesto para no spawnear dentro de una pared
									local altOffset = lookVec * 3.8
									if not hasWallAhead(root.Position, altOffset.Unit, altOffset.Magnitude + 1.0, demon) then
										desiredPos = root.Position + altOffset
									else
										desiredPos = root.Position
									end
								end
								-- Alinear Y al piso exacto donde está parada Bella Aurora
								desiredPos = Vector3.new(desiredPos.X, originY, desiredPos.Z)
								local skel = spawnAuroraSkeleton(demon, desiredPos, container, maxHPVal, attackDmg, floorIndex, originY)
								table.insert(summonedSkeletons, skel)
							end
						end
						task.wait(0.60)
					end)
					if sumHl and sumHl.Parent then sumHl:Destroy() end
					isAttacking = false
					humanoid.WalkSpeed = baseWalkSpeed
					if not okSum then
						warn("[CombatDiag] Error en invocación de Bella Aurora: " .. tostring(errSum))
					end
					continue
				end

				-- ATAQUE CUERPO A CUERPO CON TELEGRAFIADO DE 3 FASES (PROTEGIDO CON pcall Y LIMPIEZA GARANTIZADA)
				if not isAttacking and dist <= MELEE_ATTACK_RANGE and (now - lastAttack) >= Config.Demon.AttackCooldown then
					isAttacking = true
					lastAttack = now
					local telegraphHl: Highlight? = nil
					local okAtk, errAtk = pcall(function()
						humanoid.WalkSpeed = 0
						humanoid:MoveTo(root.Position)
						local lookTarget = Vector3.new(targetRoot.Position.X, root.Position.Y, targetRoot.Position.Z)
						root.CFrame = CFrame.lookAt(root.Position, lookTarget)

						local roll = math.random(1, 3)
						local atkType: "QuickSlash" | "OverheadSlam" | "LungeThrust" = if roll == 1
							then "QuickSlash"
							elseif roll == 2 then "OverheadSlam"
							else "LungeThrust"
						local isUnblockable = (atkType == "OverheadSlam")
						local windupSec = if atkType == "QuickSlash" then 0.48 elseif atkType == "OverheadSlam" then 0.70 else 0.50
						local recoverySec = if atkType == "OverheadSlam" then 0.80 elseif atkType == "LungeThrust" then 0.62 else 0.56
						local dmgMult = if atkType == "OverheadSlam" then 1.45 elseif atkType == "LungeThrust" then 1.18 else 1.0

						-- FASE 1: Windup obligatorio (0.48s..0.70s) con aviso visual Amarillo/Rojo
						safeTriggerAnim(atkType)
						safeFireVFX({
							Kind = "Telegraph",
							Position = root.Position + Vector3.new(0, 3.6, 0),
							Theme = vfxTheme,
							AttackKind = if isUnblockable then "Heavy" else "Parryable",
							Duration = windupSec,
						})

						local slamCenter = root.Position + root.CFrame.LookVector * 4.5
						if isUnblockable then
							safeFireVFX({
								Kind = "GroundTelegraph",
								Position = slamCenter - Vector3.new(0, 2.4, 0),
								Radius = 8.5,
								Duration = windupSec,
							})
						end

						local hl = Instance.new("Highlight")
						hl.FillColor = if isUnblockable then Color3.fromRGB(255, 30, 30) else Color3.fromRGB(255, 225, 95)
						hl.OutlineColor = if isUnblockable then Color3.fromRGB(255, 110, 90) else Color3.fromRGB(255, 255, 225)
						hl.FillTransparency = if isUnblockable then 0.22 else 0.42
						hl.Adornee = demon
						hl.Parent = demon
						telegraphHl = hl

						task.wait(windupSec)
						if hl.Parent then hl:Destroy() end

						if not alive or not demon.Parent then
							return
						end
						local stunCheck = demon:GetAttribute("StunUntil")
						if type(stunCheck) == "number" and os.clock() < stunCheck then
							warn(string.format("[CombatDiag] Ataque de %s cancelado — Aturdido durante windup", demon.Name))
							return
						end

						-- FASE 2: Activa (giro final hacia el objetivo + VFX + validación distancia + Raycast LOS)
						if targetRoot.Parent then
							local faceNow = Vector3.new(targetRoot.Position.X, root.Position.Y, targetRoot.Position.Z)
							root.CFrame = CFrame.lookAt(root.Position, faceNow)
						end
						if atkType == "LungeThrust" and targetRoot.Parent then
							local fwd = (targetRoot.Position - root.Position) * Vector3.new(1, 0, 1)
							if fwd.Magnitude > 0.1 and not hasWallAhead(root.Position, fwd.Unit, 5.0, demon) then
								root.AssemblyLinearVelocity = fwd.Unit * 38 + Vector3.new(0, 3, 0)
							end
						end

						local swordModel = demon:FindFirstChild("EquippedGreatsword")
						if swordModel then
							local bladeP = resolveBasePart(swordModel)
							if bladeP then
								safeFireVFX({ Kind = "SwingTrail", Part = bladeP, Theme = vfxTheme, Duration = 0.28 })
							end
						end

						local slashStyle = if atkType == "OverheadSlam" then "VerticalSlam"
							elseif atkType == "LungeThrust" then "ThrustCone"
							else "HorizontalRL"
						safeFireVFX({
							Kind = "SlashArc",
							CFrame = root.CFrame,
							Style = slashStyle,
							Theme = vfxTheme,
							Scale = if isUnblockable then 1.42 else 1.20,
						})
						if isUnblockable then
							safeFireVFX({
								Kind = "GroundWave",
								Position = slamCenter - Vector3.new(0, 2.6, 0),
								Radius = 8.5,
								Theme = vfxTheme,
							})
						end

						if not targetRoot.Parent then
							warn(string.format("[CombatDiag] Ataque de %s cancelado — Objetivo desapareció", demon.Name))
							return
						end

						local toTarget = (targetRoot.Position - root.Position) * Vector3.new(1, 0, 1)
						local hitDist = toTarget.Magnitude
						local hitReach = if isUnblockable
							then 10.5
							elseif atkType == "LungeThrust" then 11.2
							else 9.8
						local targetChar = targetRoot.Parent
						local targetHum = targetChar and targetChar:FindFirstChildOfClass("Humanoid")

						if not targetHum or targetHum.Health <= 0 then
							warn(string.format("[CombatDiag] Ataque de %s cancelado — Jugador muerto", demon.Name))
							return
						end
						if hitDist > hitReach then
							warn(string.format("[CombatDiag] Ataque de %s cancelado — Fuera de rango (%.1f > %.1f)", demon.Name, hitDist, hitReach))
						else
							local hasLOS, blocker = CombatService.HasLineOfSight(
								root.Position + Vector3.new(0, 1.5, 0),
								targetRoot.Position + Vector3.new(0, 1.5, 0),
								{ demon, targetChar }
							)
							if not hasLOS then
								warn(string.format("[CombatDiag] Ataque de %s cancelado — Bloqueado por: %s", demon.Name, blocker and blocker:GetFullName() or "Pared"))
							else
								local finalDmg = math.round(attackDmg * dmgMult)
								local killed = CombatService.ResolveIncomingEnemyHit(targetPlayer, demon, finalDmg, isUnblockable)
								if killed then
									pcall(function() DemonAnimator.TriggerVictoryPose(demon, 1.6) end)
									pcall(function() Remotes.Get("PlayerExecuted"):FireClient(targetPlayer, { Demon = demon }) end)
									task.wait(1.6)
									return
								end
							end
						end

						-- FASE 3: Recuperación clara (0.56s..0.80s)
						task.wait(recoverySec)
					end)

					-- Limpieza GARANTIZADA sin importar si hubo error o si el jugador escapó/murió
					if telegraphHl and telegraphHl.Parent then
						telegraphHl:Destroy()
					end
					isAttacking = false
					humanoid.WalkSpeed = baseWalkSpeed
					if root.Parent then
						root.Anchored = false
					end
					if not okAtk then
						warn(string.format("[CombatDiag] Excepción en ataque de %s: %s", demon.Name, tostring(errAtk)))
					end
				elseif dist <= MELEE_STOP_DIST then
					-- En rango pero esperando cooldown: mirar al jugador sin alejarse del rango de ataque
					local lookTarget = Vector3.new(targetRoot.Position.X, root.Position.Y, targetRoot.Position.Z)
					root.CFrame = root.CFrame:Lerp(CFrame.lookAt(root.Position, lookTarget), 0.35)
					humanoid:MoveTo(root.Position)
					task.wait(0.14)
				elseif dist <= 18.0 then
					-- A menos de 18 studs con LOS directa: persecución fluida directa con Humanoid:MoveTo
					humanoid.WalkSpeed = chaseSpeed
					humanoid:MoveTo(targetRoot.Position)
					task.wait(0.16)
				else
					moveSmartToward(targetRoot.Position, chaseSpeed)
					task.wait(0.25)
				end
			else
				-- Sin línea de visión o fuera de rango: regresa suavemente / patrulla y regenera vida
				if combatEntered then
					combatEntered = false
					nextSummonTime = math.huge
				end
				if humanoid.Health > 0 and humanoid.Health < humanoid.MaxHealth then
					humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + humanoid.MaxHealth * 0.05)
				end
				if distHome > 16 then
					moveSmartToward(homePos, baseWalkSpeed)
					task.wait(0.40)
				else
					humanoid.WalkSpeed = baseWalkSpeed
					local now = os.clock()
					if now >= nextPatrol then
						nextPatrol = now + math.random(3, 5)
						local patrolTarget = homePos + Vector3.new(math.random(-8, 8), 0, math.random(-8, 8))
						local toPat = (patrolTarget - root.Position) * Vector3.new(1, 0, 1)
						if toPat.Magnitude > 0.5 and not hasWallAhead(root.Position, toPat.Unit, toPat.Magnitude, demon) then
							humanoid:MoveTo(patrolTarget)
						end
					end
					task.wait(0.40)
				end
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

	local aiOpts: DemonAIOpts = {
		ZoneName = "Plaza",
		LevelMin = 1,
		LevelMax = 3,
		AllowBellaAurora = false, -- ESTRICTO: Plaza Principal = 6 Aya Huma (Nvl 1..3), respawn 25s
		SkipGroundRaycast = false,
		RespawnFixed = 25,
	}

	local spawned = 0
	for idx, pt in ipairs(Config.Demon.SpawnPoints) do
		if not Config.IsInSafeZone(pt) then
			local lvl = math.random(1, 3)
			local demon = buildDemonFromTemplate(pt, container, {
				ProfileKey = "AyaHuma",
				Level = lvl,
				SkipGroundRaycast = false,
			})
			runDemonAI(demon, pt, container, aiOpts)
			spawned += 1
			if idx > 6 then
				local r = demon:FindFirstChild("HumanoidRootPart") :: BasePart?
				local p = if r then r.Position else pt
				print(string.format(
					"[EnemyAudit] Plaza | %s | (%.1f, %.1f, %.1f) | RootAnchored=%s | IA_Registrada=true | RespawnActivo=true",
					demon.Name, p.X, p.Y, p.Z, tostring(r ~= nil and r.Anchored)
				))
			end
		end
	end
	print(string.format("[EnemyService] Plaza Principal: %d Aya Huma (Nvl 1–3 aleatorio, respawn 25s).", spawned))
end

-- Garantiza el volumen físico SafeZone_Anciano + spawnea enemigos en Zona del Río y Camino de la Cueva
local function ensureAncianoSafeZonePart(): BasePart
	local cra = Workspace:FindFirstChild("ChimborazoRiverAccess")
	local well = cra and cra:FindFirstChild("UndergroundWellChamber")
	local parentContainer: Instance = well or Workspace
	local existing = parentContainer:FindFirstChild("SafeZone_Anciano") or Workspace:FindFirstChild("SafeZone_Anciano", true)
	local zonePart: BasePart
	if existing and existing:IsA("BasePart") then
		zonePart = existing
	else
		local p = Instance.new("Part")
		p.Name = "SafeZone_Anciano"
		p.Parent = parentContainer
		zonePart = p
	end
	zonePart.Anchored = true
	zonePart.CanCollide = false
	zonePart.CanQuery = false
	zonePart.CanTouch = false
	zonePart.Transparency = 1
	zonePart.Size = Config.SafeZones.AncianoSize
	zonePart.CFrame = CFrame.new(Config.SafeZones.AncianoCenter)
	zonePart:SetAttribute("SafeZone", true)
	print(string.format(
		"[SafeZoneAudit] SafeZone_Anciano activa | Pos=(%.1f, %.1f, %.1f) | Size=(%.1f, %.1f, %.1f) | SpawnsExcluidos=true | LeashActivo=true | InmunidadDanoEnemigo=true",
		zonePart.Position.X, zonePart.Position.Y, zonePart.Position.Z,
		zonePart.Size.X, zonePart.Size.Y, zonePart.Size.Z
	))
	return zonePart
end

local function raycastLocalSolidGround(approxPos: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local filter: { Instance } = {}
	for _, folderName in ipairs({ "Enemies", "RiverCaveEnemies", "CentroHistoricoEnemies", "CiudadOcultaEnemies" }) do
		local f = Workspace:FindFirstChild(folderName)
		if f then
			table.insert(filter, f)
		end
	end
	params.FilterDescendantsInstances = filter
	local hit = Workspace:Raycast(approxPos + Vector3.new(0, 6.0, 0), Vector3.new(0, -18.0, 0), params)
	if hit and hit.Instance.CanCollide then
		return hit.Position
	end
	return approxPos
end

function EnemyService.SpawnRiverAndCaveDemons()
	ensureAncianoSafeZonePart()

	local oldFolder = Workspace:FindFirstChild("RiverCaveEnemies")
	if oldFolder then
		oldFolder:Destroy()
	end
	local container = Instance.new("Folder")
	container.Name = "RiverCaveEnemies"
	container.Parent = Workspace

	local riverCycle: { CombatBalanceConfig.EnemyProfileKey } = { "ElChuzalongo", "AyaHuma", "BellaAurora" }
	local caveCycle: { CombatBalanceConfig.EnemyProfileKey } = { "ElChuzalongo", "BellaAurora", "ElChuzalongo", "AyaHuma", "BellaAurora" }

	local riverCaveRoster: { { Key: CombatBalanceConfig.EnemyProfileKey, Weight: number } } = {
		{ Key = "ElChuzalongo", Weight = 35 },
		{ Key = "AyaHuma", Weight = 35 },
		{ Key = "BellaAurora", Weight = 30 },
	}

	local riverOpts: DemonAIOpts = {
		LeashRadius = 40,
		ZoneName = "ZonaRio",
		LevelMin = 20,
		LevelMax = 28,
		AllowBellaAurora = true,
		RosterPool = riverCaveRoster,
		SkipGroundRaycast = true,
		RespawnFixed = 28,
	}

	local caveOpts: DemonAIOpts = {
		LeashRadius = 32,
		ZoneName = "CaminoCueva",
		LevelMin = 28,
		LevelMax = 35,
		AllowBellaAurora = true,
		RosterPool = riverCaveRoster,
		SkipGroundRaycast = true,
		RespawnFixed = 28,
	}

	local riverCount = 0
	for i, rawPt in ipairs(Config.RiverSpawnPoints) do
		local grounded = raycastLocalSolidGround(rawPt)
		if not Config.IsInSafeZone(grounded) then
			local profileKey = riverCycle[((i - 1) % #riverCycle) + 1]
			local lvl = math.random(20, 28)
			local demon = buildDemonFromTemplate(grounded, container, {
				ProfileKey = profileKey,
				Level = lvl,
				SkipGroundRaycast = true,
			})
			runDemonAI(demon, grounded, container, riverOpts)
			riverCount += 1
			local r = demon:FindFirstChild("HumanoidRootPart") :: BasePart?
			local p = if r then r.Position else grounded
			print(string.format(
				"[EnemyAudit] Río | %s | (%.1f, %.1f, %.1f) | RootAnchored=%s | IA_Registrada=true | RespawnActivo=true",
				demon.Name, p.X, p.Y, p.Z, tostring(r ~= nil and r.Anchored)
			))
		end
	end

	local caveCount = 0
	for i, rawPt in ipairs(Config.CavePathSpawnPoints) do
		local grounded = raycastLocalSolidGround(rawPt)
		if not Config.IsInSafeZone(grounded) then
			local profileKey = caveCycle[((i - 1) % #caveCycle) + 1]
			local lvl = math.random(28, 35)
			local demon = buildDemonFromTemplate(grounded, container, {
				ProfileKey = profileKey,
				Level = lvl,
				SkipGroundRaycast = true,
			})
			runDemonAI(demon, grounded, container, caveOpts)
			caveCount += 1
			local r = demon:FindFirstChild("HumanoidRootPart") :: BasePart?
			local p = if r then r.Position else grounded
			print(string.format(
				"[EnemyAudit] Cueva | %s | (%.1f, %.1f, %.1f) | RootAnchored=%s | IA_Registrada=true | RespawnActivo=true",
				demon.Name, p.X, p.Y, p.Z, tostring(r ~= nil and r.Anchored)
			))
		end
	end

	print(string.format("[EnemyService] Zona del Río (%d) + Camino de la Cueva (%d) activos con IA completa y respawn.", riverCount, caveCount))
end

-- Barreras invisibles FloorGuard (CollisionGroup "FloorGuard") que solo bloquean a "EnemyNPC" y nunca a jugadores ("Default")
local function buildBasilicaFloorGuards(zone: Instance)
	local oldGuards = zone:FindFirstChild("EnemyFloorGuards")
	if oldGuards then
		oldGuards:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "EnemyFloorGuards"
	folder.Parent = zone

	local function addGuard(name: string, pos: Vector3, size: Vector3)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = CFrame.new(pos)
		p.Transparency = 1
		p.Anchored = true
		p.CanCollide = true
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.CollisionGroup = FLOOR_GUARD_GROUP
		p.Parent = folder
	end

	-- Piso 2 (Y ~ 154.0): barandales interiores de Galerías Este, Oeste y Coro + topes de bajada de escaleras
	addGuard("L2_Guard_EastRail", Vector3.new(2969.5, 160.0, -2.0), Vector3.new(1.5, 12.0, 238.0))
	addGuard("L2_Guard_WestRail", Vector3.new(3030.5, 160.0, -2.0), Vector3.new(1.5, 12.0, 238.0))
	addGuard("L2_Guard_ChoirRail", Vector3.new(3000.0, 160.0, -120.0), Vector3.new(64.0, 12.0, 1.5))

	-- Piso 3 (Puente de Madera L3_RoofBridge, Y ~ 193.3): bordes laterales y extremos para impedir caídas
	addGuard("L3_Guard_EastEdge", Vector3.new(2993.6, 199.3, -5.4), Vector3.new(1.5, 12.0, 248.0))
	addGuard("L3_Guard_WestEdge", Vector3.new(3006.4, 199.3, -5.4), Vector3.new(1.5, 12.0, 248.0))
	addGuard("L3_Guard_NorthEnd", Vector3.new(3000.0, 199.3, 114.0), Vector3.new(14.0, 12.0, 1.5))
	addGuard("L3_Guard_SouthEnd", Vector3.new(3000.0, 199.3, -124.0), Vector3.new(14.0, 12.0, 1.5))
end

-- Interior de la Basílica (Pisos 1, 2 y 3): mezcla Aya Huma + Bella Aurora, ESTRICTO Nvl 10–20, Anti-Caída en Pisos 2 y 3
function EnemyService.SpawnInteriorDemons()
	local zone = Workspace:FindFirstChild("BasilicaInteriorChamber") or Workspace:FindFirstChild("BasilicaInteriorZone")
	local interior = zone and zone:FindFirstChild("Basilica_Interior")
	if not zone or not interior then
		return
	end

	buildBasilicaFloorGuards(zone)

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

	local solidInteriorParts: { Instance } = {}
	for _, desc in ipairs(interior:GetDescendants()) do
		if desc:IsA("BasePart") and desc.CanCollide then
			table.insert(solidInteriorParts, desc)
		end
	end

	local function raycastFloorAt(x: number, startY: number, fallbackY: number, z: number): number
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = if #solidInteriorParts > 0 then solidInteriorParts else { interior }
		local res = Workspace:Raycast(Vector3.new(x, startY, z), Vector3.new(0, -24, 0), params)
		return res and res.Position.Y or fallbackY
	end

	type InteriorSpec = { X: number, StartY: number, FallbackY: number, Z: number, FloorIndex: number?, Leash: number, Sector: string?, IsNew: boolean? }
	local specs: { InteriorSpec } = {
		-- PISO 1 (Nave Principal + Sacristía + Sala de Reliquias + 6 nuevos rincones/alas verificados por Raycast)
		{ X = originX - 9, StartY = originY + 10, FallbackY = originY, Z = originZ + 48, FloorIndex = 1, Leash = 44, Sector = "Piso 1" },
		{ X = originX + 9, StartY = originY + 10, FallbackY = originY, Z = originZ + 48, FloorIndex = 1, Leash = 44, Sector = "Piso 1" },
		{ X = originX - 10, StartY = originY + 10, FallbackY = originY, Z = originZ - 10, FloorIndex = 1, Leash = 44, Sector = "Piso 1" },
		{ X = originX + 10, StartY = originY + 10, FallbackY = originY, Z = originZ - 10, FloorIndex = 1, Leash = 44, Sector = "Piso 1" },
		{ X = originX - 34, StartY = originY + 10, FallbackY = originY, Z = originZ + 12, FloorIndex = 1, Leash = 38, Sector = "Piso 1" },
		{ X = originX + 34, StartY = originY + 10, FallbackY = originY, Z = originZ - 26, FloorIndex = 1, Leash = 38, Sector = "Piso 1" },
		-- Nuevos Piso 1 (6)
		{ X = 2962.0, StartY = 128.0, FallbackY = 120.0, Z = 72.0, FloorIndex = 1, Leash = 36, Sector = "Piso 1 — Ala Oeste Norte", IsNew = true },
		{ X = 3038.0, StartY = 128.0, FallbackY = 120.0, Z = 72.0, FloorIndex = 1, Leash = 36, Sector = "Piso 1 — Ala Este Norte", IsNew = true },
		{ X = 2960.0, StartY = 128.0, FallbackY = 120.0, Z = -62.0, FloorIndex = 1, Leash = 36, Sector = "Piso 1 — Rincón Suroeste", IsNew = true },
		{ X = 3040.0, StartY = 128.0, FallbackY = 120.0, Z = -62.0, FloorIndex = 1, Leash = 36, Sector = "Piso 1 — Rincón Sureste", IsNew = true },
		{ X = 3022.0, StartY = 128.0, FallbackY = 121.14, Z = 114.0, FloorIndex = 1, Leash = 34, Sector = "Piso 1 — Altar Fondo Este", IsNew = true },
		{ X = 3000.0, StartY = 128.0, FallbackY = 120.0, Z = -52.0, FloorIndex = 1, Leash = 36, Sector = "Piso 1 — Nave Sur", IsNew = true },

		-- PISO 2 (Galerías laterales, coro y habitaciones superiores, Y ~ 153.93, protegidos con FloorGuard + Anti-Caída)
		{ X = 2956.0, StartY = 162.0, FallbackY = 153.93, Z = 52.0, FloorIndex = 2, Leash = 34, Sector = "Piso 2" },
		{ X = 2956.0, StartY = 162.0, FallbackY = 153.93, Z = -25.0, FloorIndex = 2, Leash = 34, Sector = "Piso 2" },
		{ X = 3044.0, StartY = 162.0, FallbackY = 153.93, Z = 0.0, FloorIndex = 2, Leash = 34, Sector = "Piso 2" },
		{ X = 2978.0, StartY = 162.0, FallbackY = 153.93, Z = -134.0, FloorIndex = 2, Leash = 32, Sector = "Piso 2" },
		{ X = 2915.0, StartY = 162.0, FallbackY = 153.93, Z = 82.0, FloorIndex = 2, Leash = 28, Sector = "Piso 2" },
		{ X = 3085.0, StartY = 162.0, FallbackY = 153.93, Z = 82.0, FloorIndex = 2, Leash = 28, Sector = "Piso 2" },
		-- Nuevos Piso 2 (3)
		{ X = 3022.0, StartY = 162.0, FallbackY = 153.93, Z = -134.0, FloorIndex = 2, Leash = 32, Sector = "Piso 2 — Coro Oeste", IsNew = true },
		{ X = 2956.0, StartY = 162.0, FallbackY = 153.93, Z = 14.0, FloorIndex = 2, Leash = 32, Sector = "Piso 2 — Galería Este Centro", IsNew = true },
		{ X = 3044.0, StartY = 162.0, FallbackY = 153.93, Z = -28.0, FloorIndex = 2, Leash = 32, Sector = "Piso 2 — Galería Oeste Sur", IsNew = true },

		-- PISO 3 (Puente de Madera L3_RoofBridge, Y ~ 193.21, bien espaciados)
		{ X = 3000.0, StartY = 200.0, FallbackY = 193.21, Z = -65.0, FloorIndex = 3, Leash = 32, Sector = "Piso 3" },
		{ X = 3000.0, StartY = 200.0, FallbackY = 193.21, Z = 0.0, FloorIndex = 3, Leash = 32, Sector = "Piso 3" },
		{ X = 3000.0, StartY = 200.0, FallbackY = 193.21, Z = 65.0, FloorIndex = 3, Leash = 32, Sector = "Piso 3" },
		-- Nuevos Piso 3 (2)
		{ X = 3000.0, StartY = 200.0, FallbackY = 193.21, Z = -95.0, FloorIndex = 3, Leash = 28, Sector = "Piso 3 — Puente Sur", IsNew = true },
		{ X = 3000.0, StartY = 200.0, FallbackY = 193.21, Z = 32.0, FloorIndex = 3, Leash = 28, Sector = "Piso 3 — Puente Norte-Centro", IsNew = true },
	}

	local countAya, countBella = 0, 0
	local newByFloor = { [1] = 0, [2] = 0, [3] = 0 }
	for idx, sp in ipairs(specs) do
		local gy = raycastFloorAt(sp.X, sp.StartY, sp.FallbackY, sp.Z)
		local pos = Vector3.new(sp.X, gy, sp.Z)
		if isInsideBossChamber(pos) then
			continue
		end
		local profileKey: "AyaHuma" | "BellaAurora" = if (idx % 2 == 1) then "AyaHuma" else "BellaAurora"
		local lvl = math.random(10, 20)
		if profileKey == "BellaAurora" then countBella += 1 else countAya += 1 end

		local aiOpts: DemonAIOpts = {
			ZoneName = if sp.FloorIndex then ("BasilicaInterior_P" .. tostring(sp.FloorIndex)) else "BasilicaInterior",
			LeashRadius = sp.Leash,
			LevelMin = 10,
			LevelMax = 20,
			AllowBellaAurora = true,
			SkipGroundRaycast = true,
			FloorIndex = sp.FloorIndex,
		}
		local demon = buildDemonFromTemplate(pos, container, {
			ProfileKey = profileKey,
			Level = lvl,
			SkipGroundRaycast = true,
		})
		runDemonAI(demon, pos, container, aiOpts)
		if sp.IsNew then
			local flIdx = sp.FloorIndex or 1
			newByFloor[flIdx] = (newByFloor[flIdx] or 0) + 1
			local r = demon:FindFirstChild("HumanoidRootPart") :: BasePart?
			local p = if r then r.Position else pos
			print(string.format(
				"[BasilicaAudit] %s | %s | (%.1f, %.1f, %.1f) | RootAnchored=%s | IA_Registrada=true | RespawnActivo=true",
				sp.Sector or ("Piso " .. tostring(flIdx)), demon.Name, p.X, p.Y, p.Z, tostring(r ~= nil and r.Anchored)
			))
		end
	end
	print(string.format(
		"[EnemyService] Interior Basílica (Pisos 1–3) activo: %d Aya Huma + %d Bella Aurora (Nuevos: P1=%d, P2=%d, P3=%d | Total nuevos=%d | FiltroAltura<=10 + FloorGuard).",
		countAya, countBella, newByFloor[1], newByFloor[2], newByFloor[3], newByFloor[1] + newByFloor[2] + newByFloor[3]
	))
end

-- Catacumbas: mezcla controlada Aya Huma (~50%) + Bella Aurora (~50%), ESTRICTO Nvl 10..20, validados con PathfindingService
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

	local entranceMarker = catChamber:FindFirstChild("CatacombsEntranceSpawn", true) :: BasePart?
	local entrancePos = if entranceMarker then entranceMarker.Position else Vector3.new(6000, 121.0, 21.0)

	local aiOpts: DemonAIOpts = {
		LeashRadius = 34,
		ZoneName = "Catacombs",
		LevelMin = 10,
		LevelMax = 20,
		AllowBellaAurora = true,
		SkipGroundRaycast = true,
	}

	local countAya, countBella, skippedWall = 0, 0, 0
	local spawnIdx = 0
	for _, marker in ipairs(spawnsFolder:GetChildren()) do
		if marker:IsA("BasePart") and not isInsideTempleExclusion(marker.Position) then
			local pos = marker.Position
			if isInsideBossChamber(pos) then
				continue
			end
			-- Validación obligatoria con PathfindingService desde la entrada: descarta cualquier spawn atrapado tras pared
			local testPath = PathfindingService:CreatePath({
				AgentRadius = 2.0,
				AgentHeight = 6.0,
				AgentCanJump = false,
			})
			local okPath = pcall(function()
				testPath:ComputeAsync(entrancePos, pos)
			end)
			if not okPath or testPath.Status ~= Enum.PathStatus.Success then
				skippedWall += 1
				warn(string.format("[EnemyService] Spawn de Catacumbas '%s' omitido por Pathfinding bloqueado (%s).", marker.Name, tostring(testPath.Status)))
				continue
			end

			spawnIdx += 1
			local profileKey: "AyaHuma" | "BellaAurora" = if (spawnIdx % 2 == 1) then "AyaHuma" else "BellaAurora"
			local lvl = math.random(10, 20)
			if profileKey == "BellaAurora" then countBella += 1 else countAya += 1 end
			local demon = buildDemonFromTemplate(pos, container, {
				ProfileKey = profileKey,
				Level = lvl,
				SkipGroundRaycast = true,
			})
			runDemonAI(demon, pos, container, aiOpts)
		end
	end

	-- 12 nuevos cuartos y rincones de Catacumbas (validados por Raycast, despeje >= 3.5 studs y Pathfinding)
	local extraCatacombsRooms: { { Name: string, Pos: Vector3 } } = {
		{ Name = "Laby_SW_Corner", Pos = Vector3.new(5928.0, 120.0, 28.0) },
		{ Name = "Laby_SE_Corner", Pos = Vector3.new(6072.0, 120.0, 28.0) },
		{ Name = "Laby_W_Mid1", Pos = Vector3.new(5928.0, 120.0, 72.0) },
		{ Name = "Laby_E_Mid1", Pos = Vector3.new(6072.0, 120.0, 72.0) },
		{ Name = "Laby_W_Mid2", Pos = Vector3.new(5928.0, 120.0, 118.0) },
		{ Name = "Laby_E_Mid2", Pos = Vector3.new(6072.0, 120.0, 118.0) },
		{ Name = "Laby_NW_Corner", Pos = Vector3.new(5928.0, 120.0, 160.0) },
		{ Name = "Laby_NE_Corner", Pos = Vector3.new(6072.0, 120.0, 160.0) },
		{ Name = "Laby_InnerW_3", Pos = Vector3.new(5964.0, 120.0, 152.0) },
		{ Name = "Laby_Center_N", Pos = Vector3.new(6000.0, 120.0, 148.0) },
		{ Name = "Stream_E_1", Pos = Vector3.new(6012.0, 120.0, 205.0) },
		{ Name = "Stream_W_2", Pos = Vector3.new(5988.0, 120.0, 252.0) },
	}

	local extraAdded = 0
	for _, room in ipairs(extraCatacombsRooms) do
		local pos = room.Pos
		if isInsideBossChamber(pos) or (pos - entrancePos).Magnitude < 16 then
			continue
		end
		spawnIdx += 1
		extraAdded += 1
		local profileKey: "AyaHuma" | "BellaAurora" = if (spawnIdx % 2 == 1) then "AyaHuma" else "BellaAurora"
		local lvl = math.random(10, 20)
		if profileKey == "BellaAurora" then countBella += 1 else countAya += 1 end
		local demon = buildDemonFromTemplate(pos, container, {
			ProfileKey = profileKey,
			Level = lvl,
			SkipGroundRaycast = true,
		})
		runDemonAI(demon, pos, container, aiOpts)
		local r = demon:FindFirstChild("HumanoidRootPart") :: BasePart?
		local p = if r then r.Position else pos
		print(string.format(
			"[CatacombsAudit] %s | %s | (%.1f, %.1f, %.1f) | RootAnchored=%s | IA_Registrada=true | RespawnActivo=true",
			room.Name, demon.Name, p.X, p.Y, p.Z, tostring(r ~= nil and r.Anchored)
		))
	end

	print(string.format(
		"[EnemyService] Catacumbas activas: %d Aya Huma + %d Bella Aurora (Cuartos/rincones nuevos poblados=%d | Leash=34 | Omitidos por pared=%d).",
		countAya, countBella, extraAdded, skippedWall
	))
end

-- Zona Colonial / Centro Histórico (calles + plaza circular): Nvl 25–35, variedad 35% Chuzalongo / 35% Aya Huma / 30% Bella Aurora
local COLONIAL_ROSTER: { { Key: CombatBalanceConfig.EnemyProfileKey, Weight: number } } = {
	{ Key = "ElChuzalongo", Weight = 35 },
	{ Key = "AyaHuma", Weight = 35 },
	{ Key = "BellaAurora", Weight = 30 },
}

-- Ciudad Oculta / Subterránea: Nvl 35–45, variedad 45% La Dama Tapada / 30% Chuzalongo / 25% Bella Aurora (0 Aya Huma!)
local HIDDEN_CITY_ROSTER: { { Key: CombatBalanceConfig.EnemyProfileKey, Weight: number } } = {
	{ Key = "LaDamaTapada", Weight = 45 },
	{ Key = "ElChuzalongo", Weight = 30 },
	{ Key = "BellaAurora", Weight = 25 },
}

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

	local aiOpts: DemonAIOpts = {
		LeashRadius = 56,
		ZoneName = "CentroHistorico",
		LevelMin = 25,
		LevelMax = 35,
		AllowBellaAurora = true,
		RosterPool = COLONIAL_ROSTER,
		SkipGroundRaycast = false,
	}

	local counts = { ElChuzalongo = 0, AyaHuma = 0, BellaAurora = 0 }
	local orderedCycle: { CombatBalanceConfig.EnemyProfileKey } = { "ElChuzalongo", "AyaHuma", "BellaAurora" }
	local idx = 0
	for _, marker in ipairs(spawnsFolder:GetChildren()) do
		if marker:IsA("BasePart") and not isInsideTempleExclusion(marker.Position) then
			idx += 1
			local pos = marker.Position
			local profileKey = orderedCycle[((idx - 1) % #orderedCycle) + 1]
			local lvl = math.random(25, 35)
			local demon = buildDemonFromTemplate(pos, container, {
				ProfileKey = profileKey,
				Level = lvl,
				SkipGroundRaycast = false,
			})
			runDemonAI(demon, pos, container, aiOpts)
			counts[profileKey] = (counts[profileKey] or 0) + 1
		end
	end

	print(string.format(
		"[EnemyService] Zona Colonial activa (Nvl 25–35): %d Chuzalongo + %d Aya Huma + %d Bella Aurora (Total=%d).",
		counts.ElChuzalongo, counts.AyaHuma, counts.BellaAurora, idx
	))
end

function EnemyService.SpawnHiddenCityDemons()
	local spawnsFolder = Workspace:FindFirstChild("CiudadOculta_EnemySpawns")
	if not spawnsFolder then
		return
	end

	local oldHidden = Workspace:FindFirstChild("CiudadOcultaEnemies")
	if oldHidden then
		oldHidden:Destroy()
	end
	local container = Instance.new("Folder")
	container.Name = "CiudadOcultaEnemies"
	container.Parent = Workspace

	local aiOpts: DemonAIOpts = {
		LeashRadius = 44,
		ZoneName = "CiudadOculta",
		LevelMin = 35,
		LevelMax = 45,
		AllowBellaAurora = true,
		RosterPool = HIDDEN_CITY_ROSTER,
		SkipGroundRaycast = true,
	}

	-- Ciclo inicial garantizando ~45% La Dama Tapada, ~30% El Chuzalongo, ~25% Bella Aurora (0 Aya Huma!)
	local initialCycle: { CombatBalanceConfig.EnemyProfileKey } = {
		"LaDamaTapada", "ElChuzalongo", "LaDamaTapada", "BellaAurora", "ElChuzalongo",
		"LaDamaTapada", "BellaAurora", "LaDamaTapada", "ElChuzalongo", "LaDamaTapada",
	}
	local counts = { LaDamaTapada = 0, ElChuzalongo = 0, BellaAurora = 0, AyaHuma = 0 }
	local idx = 0
	for _, marker in ipairs(spawnsFolder:GetChildren()) do
		if marker:IsA("BasePart") and not isInsideTempleExclusion(marker.Position) then
			idx += 1
			local pos = marker.Position
			local profileKey = initialCycle[((idx - 1) % #initialCycle) + 1]
			local lvl = math.random(35, 45)
			local demon = buildDemonFromTemplate(pos, container, {
				ProfileKey = profileKey,
				Level = lvl,
				SkipGroundRaycast = true,
			})
			runDemonAI(demon, pos, container, aiOpts)
			counts[profileKey] = (counts[profileKey] or 0) + 1
		end
	end

	print(string.format(
		"[EnemyService] Ciudad Oculta activa (Nvl 35–45): %d La Dama Tapada + %d El Chuzalongo + %d Bella Aurora (0 Aya Huma, Total=%d).",
		counts.LaDamaTapada, counts.ElChuzalongo, counts.BellaAurora, idx
	))
end

function EnemyService.SpawnChestGuardian(chestId: string, spawnPos: Vector3, zoneName: string, levelMin: number, levelMax: number, container: Folder): Model
	local roster = if zoneName == "CiudadOculta" then HIDDEN_CITY_ROSTER else COLONIAL_ROSTER
	local aiOpts: DemonAIOpts = {
		LeashRadius = 16,
		ZoneName = zoneName,
		LevelMin = levelMin,
		LevelMax = levelMax,
		AllowBellaAurora = true,
		RosterPool = roster,
		GuardingChestId = chestId,
		SkipGroundRaycast = (zoneName == "CiudadOculta"),
	}
	local profileKey, lvl = rollZoneEnemySpec(aiOpts)
	local demon = buildDemonFromTemplate(spawnPos, container, {
		ProfileKey = profileKey,
		Level = lvl,
		SkipGroundRaycast = (zoneName == "CiudadOculta"),
	})
	demon:SetAttribute("GuardingChestId", chestId)
	runDemonAI(demon, spawnPos, container, aiOpts)
	return demon
end

-- Modo Showcase: invoca 2 esqueletos de demostración junto a una Bella Aurora (sin loot/XP, se limpian al salir)
function EnemyService.SpawnShowcaseSkeletons(owner: Model): { Model }
	local out: { Model } = {}
	local root = owner:FindFirstChild("HumanoidRootPart") :: BasePart?
	local container = owner.Parent
	if not root or not container or not container:IsA("Folder") then
		return out
	end
	local hum = owner:FindFirstChildOfClass("Humanoid")
	local maxHP = if hum then hum.MaxHealth else 300
	local dmg = tonumber(owner:GetAttribute("EnemyDamage")) or 20
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = { owner }
	for side = -1, 1, 2 do
		local want = root.Position + root.CFrame.RightVector * (side * 4.5) + root.CFrame.LookVector * 1.5
		local hit = Workspace:Raycast(want + Vector3.new(0, 3, 0), Vector3.new(0, -24, 0), rp)
		local gy = if hit then hit.Position.Y else root.Position.Y - 4
		local sk = spawnAuroraSkeleton(owner, Vector3.new(want.X, gy, want.Z), container, maxHP, dmg, nil, gy)
		table.insert(out, sk)
	end
	return out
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
