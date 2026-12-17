--!strict
-- EliteEnemyService.luau — Verdugo de Espinas (Tanque 420 HP) + Nigromante de los Huesos (260 HP, invoca hasta 5 Esqueletos de 55 HP)
-- Cero memory leaks: al morir la Nigromante, todos sus esqueletos invocados colapsan en cenizas al instante.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local ProceduralAnimator = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ProceduralAnimator"))
local CombatService = require(script.Parent.Parent:WaitForChild("CombatService"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))

local EliteEnemyService = {}

local function createOverheadBar(adornee: BasePart, humanoid: Humanoid, labelText: string, barCol: Color3)
	local bb = Instance.new("BillboardGui")
	bb.Name = "EnemyHealthBar"
	bb.Size = UDim2.new(0, 195, 0, 44)
	bb.StudsOffset = Vector3.new(0, 5.8, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 110
	bb.Parent = adornee

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 20)
	title.BackgroundTransparency = 1
	title.Text = labelText
	title.Font = Enum.Font.GothamBold
	title.TextSize = 13
	title.TextColor3 = Color3.fromRGB(245, 235, 225)
	title.TextStrokeTransparency = 0.2
	title.Parent = bb

	local bg = Instance.new("Frame")
	bg.Size = UDim2.new(1, 0, 0, 9)
	bg.Position = UDim2.new(0, 0, 0, 24)
	bg.BackgroundColor3 = Color3.fromRGB(20, 18, 24)
	bg.BorderSizePixel = 0
	bg.Parent = bb
	Instance.new("UICorner", bg).CornerRadius = UDim.new(0, 4)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(1, 0, 1, 0)
	fill.BackgroundColor3 = barCol
	fill.BorderSizePixel = 0
	fill.Parent = bg
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 4)

	humanoid.HealthChanged:Connect(function(hp)
		fill.Size = UDim2.new(math.clamp(hp / math.max(1, humanoid.MaxHealth), 0, 1), 0, 1, 0)
	end)
end

local function findNearestPlayer(origin: Vector3, maxRange: number): (Player?, BasePart?, number)
	local bestP: Player? = nil
	local bestR: BasePart? = nil
	local bestD = maxRange
	for _, plr in ipairs(Players:GetPlayers()) do
		local ch = plr.Character
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hum and r and hum.Health > 0 and not Config.IsInSafeZone(r.Position) then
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

local function buildEliteModel(
	templateName: string,
	displayName: string,
	spawnPos: Vector3,
	targetStudsH: number,
	maxHP: number,
	walkSpeed: number,
	barCol: Color3,
	container: Folder
): (Model, BasePart, Humanoid)
	local model = Instance.new("Model")
	model.Name = templateName
	model:SetAttribute("IsEnemy", true)
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local enemies = assets and assets:FindFirstChild("Enemies")
	local fallbackAlias = if templateName == "ElChuzalongo"
		then "SpikedExecutioner"
		elseif templateName == "BellaAurora" then "BoneNecromancer"
		else nil
	local tpl = enemies and (enemies:FindFirstChild(templateName) or (fallbackAlias and enemies:FindFirstChild(fallbackAlias)))

	local visual: Model
	if tpl and tpl:IsA("Model") then
		visual = tpl:Clone()
	else
		-- Fallback visible si aún no se importó el .fbx
		visual = Instance.new("Model")
		local body = Instance.new("Part")
		body.Name = "UpperTorso"
		body.Size = Vector3.new(2.6, targetStudsH * 0.6, 1.8)
		body.CFrame = CFrame.new(spawnPos + Vector3.new(0, targetStudsH * 0.5, 0))
		body.Color = barCol
		body.Material = Enum.Material.Slate
		body.Parent = visual
		local head = Instance.new("Part")
		head.Name = "Head"
		head.Size = Vector3.new(1.5, 1.6, 1.5)
		head.CFrame = CFrame.new(spawnPos + Vector3.new(0, targetStudsH * 0.88, 0))
		head.Color = Color3.fromRGB(35, 32, 38)
		head.Material = Enum.Material.Slate
		head.Parent = visual
	end
	visual.Name = "VisualBody"
	visual.Parent = model
	visual.PrimaryPart = nil

	local _, rawSz = visual:GetBoundingBox()
	if rawSz.Y > 0.1 and rawSz.Y < (targetStudsH * 0.85) then
		visual:ScaleTo(targetStudsH / rawSz.Y)
	end

	local vCF, vSz = visual:GetBoundingBox()
	local shift = spawnPos - Vector3.new(vCF.Position.X, vCF.Position.Y - vSz.Y * 0.5, vCF.Position.Z)
	for _, d in ipairs(visual:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CFrame = d.CFrame + shift
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = true
			d.Massless = true

			-- Pintado directo por MeshPart (Regla #8: cero grises ni báculo entero verde neón)
			local function setStyle(col: Color3, mat: Enum.Material)
				local sa = d:FindFirstChildOfClass("SurfaceAppearance")
				if sa then sa:Destroy() end
				if d:IsA("MeshPart") then (d :: MeshPart).TextureID = "" end
				d.Color = col
				d.Material = mat
			end

			if templateName == "BellaAurora" then
				local n = d.Name
				if n == "UpperTorso" or n == "LowerTorso" or n == "Head_Veil" then
					setStyle(Color3.fromRGB(28, 26, 32), Enum.Material.Fabric)
				elseif n == "Head_Horns" then
					setStyle(Color3.fromRGB(70, 62, 58), Enum.Material.Slate)
				elseif n == "Head_Bandages" or n == "RightHand_Scroll" then
					setStyle(Color3.fromRGB(130, 122, 112), Enum.Material.Fabric)
				elseif n == "LeftHand_StaffWood" or n == "LeftHand_StaffAttachment" then
					setStyle(Color3.fromRGB(58, 42, 34), Enum.Material.Wood)
				elseif n == "LeftHand_StaffRibs" or n == "LeftHand_StaffSkull" then
					setStyle(Color3.fromRGB(195, 188, 172), Enum.Material.SmoothPlastic)
				elseif n == "LeftHand_StaffSkull_Sockets" then
					setStyle(Color3.fromRGB(15, 15, 18), Enum.Material.SmoothPlastic)
				elseif n == "LeftHand_StaffSkull_Eyes" then
					setStyle(Color3.fromRGB(70, 255, 140), Enum.Material.Neon)
					if not d:FindFirstChildOfClass("PointLight") then
						local pl = Instance.new("PointLight")
						pl.Color = Color3.fromRGB(70, 255, 140)
						pl.Brightness = 1.8
						pl.Range = 14
						pl.Parent = d
					end
				else
					setStyle(Color3.fromRGB(178, 168, 172), Enum.Material.SmoothPlastic)
				end
			elseif templateName == "SummonedSkeleton" then
				if d.Name == "Head_Sockets" then
					setStyle(Color3.fromRGB(15, 15, 18), Enum.Material.SmoothPlastic)
				elseif d.Name == "Head_Eyes" then
					setStyle(Color3.fromRGB(70, 255, 140), Enum.Material.Neon)
				elseif d.Name == "RightHand_Dagger" then
					setStyle(Color3.fromRGB(72, 62, 58), Enum.Material.Metal)
				else
					setStyle(Color3.fromRGB(205, 198, 180), Enum.Material.SmoothPlastic)
				end
			elseif templateName == "ElChuzalongo" then
				if d.Name == "Head" then
					setStyle(Color3.fromRGB(32, 32, 36), Enum.Material.Metal)
				elseif d.Name == "RightHand_WeaponAttachment" then
					setStyle(Color3.fromRGB(115, 28, 30), Enum.Material.Metal)
				elseif d.Name == "LowerTorso" then
					setStyle(Color3.fromRGB(48, 24, 26), Enum.Material.Fabric)
				else
					setStyle(Color3.fromRGB(82, 28, 30), Enum.Material.Metal)
				end
			elseif templateName == "LaDamaTapada" then
				if d.Name == "Head_Crown" or d.Name == "LeftHand_CenserAttachment" then
					setStyle(Color3.fromRGB(120, 124, 132), Enum.Material.Metal)
				elseif d.Name == "ShadowSpikes" then
					setStyle(Color3.fromRGB(55, 55, 62), Enum.Material.Slate)
				elseif d.Name == "Head_Hair" then
					setStyle(Color3.fromRGB(175, 175, 185), Enum.Material.SmoothPlastic)
				elseif d.Name == "LeftLowerArm" or d.Name == "RightLowerArm" then
					setStyle(Color3.fromRGB(25, 25, 28), Enum.Material.SmoothPlastic)
				else
					setStyle(Color3.fromRGB(18, 18, 22), Enum.Material.Fabric)
				end
			end
		end
	end

	local fCF, fSz = visual:GetBoundingBox()
	local rootH = math.clamp(fSz.Y * 0.42, 2.6, 4.4)
	local rootY = spawnPos.Y + fSz.Y * 0.45
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2.8, rootH, 2.2)
	root.CFrame = CFrame.new(fCF.Position.X, rootY, fCF.Position.Z)
	root.Transparency = 1
	root.Anchored = false
	root.CanCollide = true
	root.CanQuery = true
	root.Parent = model
	model.PrimaryPart = root

	ProceduralAnimator.RigAndRegisterEnemy(model, root, visual)

	local hum = Instance.new("Humanoid")
	hum.MaxHealth = maxHP
	hum.Health = maxHP
	hum.WalkSpeed = walkSpeed
	hum.HipHeight = math.max(1.2, (rootY - spawnPos.Y) - (rootH * 0.5))
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.BreakJointsOnDeath = false
	hum.Parent = model

	createOverheadBar(root, hum, displayName, barCol)
	model.Parent = container
	task.defer(function()
		if root.Parent then root:SetNetworkOwner(nil) end
	end)

	return model, root, hum
end

-- ============================================================================
-- 1. EL CHUZALONGO (TANQUE: 420 HP, WalkSpeed 12, +140 XP)
-- ============================================================================
local function spawnExecutioner(homePos: Vector3, container: Folder)
	local exec, root, hum = buildEliteModel(
		"ElChuzalongo",
		"EL CHUZALONGO",
		homePos,
		8.6, -- 2.40 m (~8.6 studs)
		420,
		12,
		Color3.fromRGB(175, 32, 36),
		container
	)
	local alive = true
	local lastAtk = 0.0
	local weaponPart = exec:FindFirstChild("RightHand_WeaponAttachment", true) :: BasePart?

	hum.Died:Connect(function()
		if not alive then return end
		alive = false
		Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "DeathAshes", Position = root.Position + Vector3.new(0, 3, 0), Theme = "Executioner" })
		local killer = findNearestPlayer(root.Position, 65)
		if killer then
			GameLoop.AddKillReward(killer, 130)
			ProgressionService.AddXP(killer, 140)
			local api = game:GetService("ServerStorage"):FindFirstChild("PlayerDataAPI")
			local getFn = api and api:FindFirstChild("GetData")
			local syncFn = api and api:FindFirstChild("SyncUI")
			if getFn and getFn:IsA("BindableFunction") then
				local data = getFn:Invoke(killer)
				if type(data) == "table" and type(data.Materials) == "table" then
					data.Materials.EsenciaAyaHuma = (tonumber(data.Materials.EsenciaAyaHuma) or 0) + 2
				end
			end
			if syncFn and syncFn:IsA("BindableFunction") then syncFn:Invoke(killer) end
		end
		root.Anchored = true
		Debris:AddItem(exec, 1.6)
		task.delay(24, function()
			if container.Parent then spawnExecutioner(homePos, container) end
		end)
	end)

	task.spawn(function()
		while alive and exec.Parent do
			local stun = exec:GetAttribute("StunUntil")
			if type(stun) == "number" and os.clock() < stun then
				hum:MoveTo(root.Position)
				task.wait(0.2)
				continue
			end

			local plr, pRoot, dist = findNearestPlayer(root.Position, 45)
			if plr and pRoot and (pRoot.Position - homePos).Magnitude <= 52 then
				local now = os.clock()
				if dist <= 11.5 and (now - lastAtk) >= 2.2 then
					lastAtk = now
					hum:MoveTo(root.Position)
					local look = Vector3.new(pRoot.Position.X, root.Position.Y, pRoot.Position.Z)
					root.CFrame = CFrame.lookAt(root.Position, look)

					local roll = math.random(1, 3)
					if roll == 1 then
						-- Tajo de Arrastre (0.55s anticipación con chispas en el suelo + barrido carmesí)
						ProceduralAnimator.TriggerEnemyAttack(exec, "QuickSlash")
						Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "Telegraph", Position = root.Position + Vector3.new(0, 1.5, 0), Theme = "Executioner" })
						task.wait(0.55)
						if alive and exec.Parent and not (type(exec:GetAttribute("StunUntil")) == "number" and os.clock() < (exec:GetAttribute("StunUntil") :: number)) then
							if weaponPart then
								Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SwingTrail", Part = weaponPart, Theme = "Executioner", Duration = 0.4 })
							end
							Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SlashArc", CFrame = root.CFrame, Style = "HorizontalRL", Theme = "Executioner", Scale = 1.5 })
							if pRoot.Parent and (pRoot.Position - root.Position).Magnitude <= 13.5 then
								CombatService.ResolveIncomingEnemyHit(plr, exec, 32)
							end
							task.wait(0.65)
						end
					elseif roll == 2 then
						-- Aplastamiento con Espinas (0.8s destello rojo + anillo expansivo)
						ProceduralAnimator.TriggerEnemyAttack(exec, "OverheadSlam")
						Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "Telegraph", Position = root.Position + Vector3.new(0, 4.5, 0), Theme = "Executioner" })
						task.wait(0.80)
						if alive and exec.Parent and not (type(exec:GetAttribute("StunUntil")) == "number" and os.clock() < (exec:GetAttribute("StunUntil") :: number)) then
							local impact = root.Position + root.CFrame.LookVector * 5.5 - Vector3.new(0, 2.5, 0)
							Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SlashArc", CFrame = root.CFrame, Style = "VerticalSlam", Theme = "Executioner", Scale = 1.6 })
							Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "GroundWave", Position = impact, Radius = 13, Theme = "Executioner" })
							if pRoot.Parent and (pRoot.Position - impact).Magnitude <= 13.0 then
								CombatService.ResolveIncomingEnemyHit(plr, exec, 42)
							end
							task.wait(0.75)
						end
					else
						-- Embestida Blindada (carga con hombro de púas + empuje)
						ProceduralAnimator.TriggerEnemyAttack(exec, "LungeThrust")
						Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "Telegraph", Position = root.Position + Vector3.new(0, 3, 0), Theme = "Executioner" })
						task.wait(0.45)
						if alive and exec.Parent and pRoot.Parent then
							local fwd = (pRoot.Position - root.Position) * Vector3.new(1, 0, 1)
							if fwd.Magnitude > 0.1 then
								root.AssemblyLinearVelocity = fwd.Unit * 54 + Vector3.new(0, 6, 0)
							end
							task.wait(0.28)
							if pRoot.Parent and (pRoot.Position - root.Position).Magnitude <= 10.5 then
								CombatService.ResolveIncomingEnemyHit(plr, exec, 28)
								pRoot.AssemblyLinearVelocity = root.CFrame.LookVector * 55 + Vector3.new(0, 14, 0)
							end
						end
					end
				else
					hum:MoveTo(pRoot.Position)
				end
			else
				hum:MoveTo(homePos)
			end
			task.wait(0.28)
		end
	end)
end

-- ============================================================================
-- 2. ESQUELETO DE AURORA (55 HP, WalkSpeed 18, +10 XP) + BELLA AURORA (260 HP, +160 XP)
-- ============================================================================
local function spawnSummonedSkeleton(pos: Vector3, container: Folder, ownerList: { Model })
	local skel, root, hum = buildEliteModel(
		"SummonedSkeleton",
		"Esqueleto de Aurora",
		pos,
		6.1, -- 1.75 m ultraligero
		55,
		18,
		Color3.fromRGB(95, 235, 130),
		container
	)
	table.insert(ownerList, skel)
	local alive = true
	local lastAtk = 0.0

	local function cleanupFromList()
		for i, m in ipairs(ownerList) do
			if m == skel then
				table.remove(ownerList, i)
				break
			end
		end
	end

	hum.Died:Connect(function()
		if not alive then return end
		alive = false
		cleanupFromList()
		Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "DeathAshes", Position = root.Position + Vector3.new(0, 2, 0), Theme = "Necromancer" })
		local killer = findNearestPlayer(root.Position, 50)
		if killer then
			ProgressionService.AddXP(killer, 10)
		end
		root.Anchored = true
		Debris:AddItem(skel, 0.9)
	end)

	skel.Destroying:Connect(function()
		alive = false
		cleanupFromList()
	end)

	task.spawn(function()
		while alive and skel.Parent do
			local plr, pRoot, dist = findNearestPlayer(root.Position, 48)
			if plr and pRoot then
				if dist <= 7.5 and (os.clock() - lastAtk) >= 1.45 then
					lastAtk = os.clock()
					hum:MoveTo(root.Position)
					root.CFrame = CFrame.lookAt(root.Position, Vector3.new(pRoot.Position.X, root.Position.Y, pRoot.Position.Z))
					ProceduralAnimator.TriggerEnemyAttack(skel, "QuickSlash")
					Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "Telegraph", Position = root.Position + Vector3.new(0, 2.4, 0), Theme = "Necromancer" })
					task.wait(0.45)
					if alive and skel.Parent and pRoot.Parent then
						Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SlashArc", CFrame = root.CFrame, Style = "HorizontalRL", Theme = "Necromancer", Scale = 0.95 })
						if (pRoot.Position - root.Position).Magnitude <= 8.5 then
							CombatService.ResolveIncomingEnemyHit(plr, skel, 12)
						end
						task.wait(0.60)
					end
				else
					hum:MoveTo(pRoot.Position)
				end
			end
			task.wait(0.25)
		end
	end)
end

local function spawnNecromancer(homePos: Vector3, container: Folder)
	local necro, root, hum = buildEliteModel(
		"BellaAurora",
		"BELLA AURORA",
		homePos,
		7.2, -- 2.00 m
		260,
		14,
		Color3.fromRGB(135, 65, 220),
		container
	)
	local alive = true
	local mySkeletons: { Model } = {}
	local lastSummon = -30.0
	local lastCast = 0.0
	local lastPulse = 0.0

	-- Al morir la Nigromante, TODOS sus esqueletos colapsan en cenizas al instante (cero memory leaks)
	local function collapseAllSkeletons()
		for _, sk in ipairs(table.clone(mySkeletons)) do
			if sk and sk.Parent then
				local sRoot = sk:FindFirstChild("HumanoidRootPart") :: BasePart?
				if sRoot then
					Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "DeathAshes", Position = sRoot.Position + Vector3.new(0, 2, 0), Theme = "Necromancer" })
				end
				sk:Destroy()
			end
		end
		table.clear(mySkeletons)
	end

	hum.Died:Connect(function()
		if not alive then return end
		alive = false
		collapseAllSkeletons()
		Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "DeathAshes", Position = root.Position + Vector3.new(0, 3, 0), Theme = "Necromancer" })
		local killer = findNearestPlayer(root.Position, 65)
		if killer then
			GameLoop.AddKillReward(killer, 145)
			ProgressionService.AddXP(killer, 160)
			local api = game:GetService("ServerStorage"):FindFirstChild("PlayerDataAPI")
			local getFn = api and api:FindFirstChild("GetData")
			local syncFn = api and api:FindFirstChild("SyncUI")
			if getFn and getFn:IsA("BindableFunction") then
				local data = getFn:Invoke(killer)
				if type(data) == "table" and type(data.Materials) == "table" then
					data.Materials.EsenciaAyaHuma = (tonumber(data.Materials.EsenciaAyaHuma) or 0) + 2
				end
			end
			if syncFn and syncFn:IsA("BindableFunction") then syncFn:Invoke(killer) end
		end
		root.Anchored = true
		Debris:AddItem(necro, 1.5)
		task.delay(26, function()
			if container.Parent then spawnNecromancer(homePos, container) end
		end)
	end)

	necro.Destroying:Connect(function()
		alive = false
		collapseAllSkeletons()
	end)

	task.spawn(function()
		while alive and necro.Parent do
			local plr, pRoot, dist = findNearestPlayer(root.Position, 48)
			if plr and pRoot and (pRoot.Position - homePos).Magnitude <= 52 then
				local now = os.clock()
				local look = Vector3.new(pRoot.Position.X, root.Position.Y, pRoot.Position.Z)

				-- 3. Pulso de Repulsión si el jugador se pega (< 8 studs)
				if dist < 8.0 and (now - lastPulse) >= 5.5 then
					lastPulse = now
					Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "GroundWave", Position = root.Position - Vector3.new(0, 2, 0), Radius = 12, Theme = "Necromancer" })
					local push = (pRoot.Position - root.Position) * Vector3.new(1, 0, 1)
					push = if push.Magnitude > 0.1 then push.Unit else root.CFrame.LookVector
					pRoot.AssemblyLinearVelocity = push * 58 + Vector3.new(0, 14, 0)
					CombatService.ResolveIncomingEnemyHit(plr, necro, 14)
				end

				-- 1. Invocación de hasta 5 Esqueletos (cooldown 22 s, solo repone faltantes)
				local activeCount = 0
				for _, sk in ipairs(mySkeletons) do
					if sk and sk.Parent then activeCount += 1 end
				end
				if activeCount < 5 and (now - lastSummon) >= 22.0 then
					lastSummon = now
					hum:MoveTo(root.Position)
					root.CFrame = CFrame.lookAt(root.Position, look)
					Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "Telegraph", Position = root.Position + Vector3.new(0, 4.5, 0), Theme = "Necromancer" })

					-- Círculo mágico morado/verde brillante en el suelo durante 1.4 s
					local circle = Instance.new("Part")
					circle.Shape = Enum.PartType.Cylinder
					circle.Size = Vector3.new(0.3, 18, 18)
					circle.CFrame = CFrame.new(root.Position - Vector3.new(0, 2.8, 0)) * CFrame.Angles(0, 0, math.rad(90))
					circle.Color = Color3.fromRGB(125, 55, 225)
					circle.Material = Enum.Material.Neon
					circle.Transparency = 0.35
					circle.Anchored = true
					circle.CanCollide = false
					circle.CanQuery = false
					circle.Parent = Workspace

					task.wait(1.4)
					if circle.Parent then circle:Destroy() end
					if alive and necro.Parent then
						local toSpawn = 5 - activeCount
						for k = 1, toSpawn do
							local ang = (k / math.max(1, toSpawn)) * math.pi * 2
							local sPos = Vector3.new(root.Position.X + math.cos(ang) * 7.5, homePos.Y, root.Position.Z + math.sin(ang) * 7.5)
							Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "GroundWave", Position = sPos, Radius = 4, Theme = "Necromancer" })
							spawnSummonedSkeleton(sPos, container, mySkeletons)
						end
					end
				elseif (now - lastCast) >= 2.8 then
					-- 2. Descarga Necrótica: 2–3 proyectiles espectrales verde/morado
					lastCast = now
					root.CFrame = CFrame.lookAt(root.Position, look)
					Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "Telegraph", Position = root.Position + Vector3.new(0, 4, 0), Theme = "Necromancer" })
					local baseDir = (pRoot.Position - root.Position) * Vector3.new(1, 0, 1)
					baseDir = if baseDir.Magnitude > 0.1 then baseDir.Unit else root.CFrame.LookVector
					local count = math.random(2, 3)
					for idx = 1, count do
						local spread = (idx - (count + 1) * 0.5) * 14
						local dir = (CFrame.Angles(0, math.rad(spread), 0):VectorToWorldSpace(baseDir)).Unit
						local bolt = Instance.new("Part")
						bolt.Shape = Enum.PartType.Ball
						bolt.Size = Vector3.new(1.6, 1.6, 1.6)
						bolt.Color = if idx % 2 == 0 then Color3.fromRGB(95, 235, 130) else Color3.fromRGB(135, 55, 230)
						bolt.Material = Enum.Material.Neon
						bolt.Anchored = true
						bolt.CanCollide = false
						bolt.CanQuery = false
						bolt.CFrame = CFrame.new(root.Position + Vector3.new(0, 3.2, 0) + dir * 3)
						bolt.Parent = Workspace
						task.spawn(function()
							local t0 = os.clock()
							while bolt.Parent and (os.clock() - t0) < 2.2 do
								local dt = RunService.Heartbeat:Wait()
								bolt.CFrame = bolt.CFrame + dir * (56 * dt)
								if pRoot.Parent and (pRoot.Position - bolt.Position).Magnitude <= 3.2 then
									CombatService.ResolveIncomingEnemyHit(plr, necro, 18)
									bolt:Destroy()
									break
								end
							end
							if bolt.Parent then bolt:Destroy() end
						end)
					end
				end

				-- Kiting: mantiene distancia entre 18 y 28 studs
				if dist < 18 then
					local away = (root.Position - pRoot.Position) * Vector3.new(1, 0, 1)
					if away.Magnitude > 0.1 then
						hum:MoveTo(root.Position + away.Unit * 10)
					end
				elseif dist > 28 then
					hum:MoveTo(pRoot.Position)
				else
					hum:MoveTo(root.Position)
				end
			else
				hum:MoveTo(homePos)
			end
			task.wait(0.30)
		end
	end)
end

-- ============================================================================
-- 3. LA DAMA TAPADA (TERROR: 360 HP, WalkSpeed 16, +150 XP, Llanto 3D + Cinemática de Muerte)
-- ============================================================================
local function spawnDamaTapada(homePos: Vector3, container: Folder)
	local dama, root, hum = buildEliteModel(
		"LaDamaTapada",
		"LA DAMA TAPADA",
		homePos,
		8.2, -- 2.30 m alta y espectral
		360,
		16,
		Color3.fromRGB(70, 62, 85),
		container
	)
	local alive = true
	local lastAtk = 0.0
	local lastGlide = 0.0

	-- Hilo fino de humo oscuro saliendo del incensario
	local censer = dama:FindFirstChild("LeftHand_CenserAttachment", true) :: BasePart?
	if censer then
		local smoke = Instance.new("ParticleEmitter")
		smoke.Color = ColorSequence.new(Color3.fromRGB(32, 28, 38), Color3.fromRGB(10, 10, 14))
		smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1.4) })
		smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1.0) })
		smoke.Lifetime = NumberRange.new(1.5, 2.6)
		smoke.Rate = 10
		smoke.Speed = NumberRange.new(1.2, 2.8)
		smoke.Parent = censer
	end

	-- Audio 3D de llanto lejano en su Head (tenue en las Catacumbas, silenciado en combate o al morir)
	local headPart = dama:FindFirstChild("Head", true) :: BasePart? or root
	local crySound = Instance.new("Sound")
	crySound.Name = "DamaTapadaWeeping3D"
	crySound.SoundId = "rbxassetid://9112775175" -- Ambiente/lamento apagado verificado Loaded=true
	crySound.Looped = true
	crySound.Volume = 0.35
	crySound.PlaybackSpeed = 1.25
	crySound.RollOffMode = Enum.RollOffMode.Linear
	crySound.RollOffMinDistance = 12
	crySound.RollOffMaxDistance = 65
	crySound.Parent = headPart
	local cryRev = Instance.new("ReverbSoundEffect")
	cryRev.DecayTime = 3.2
	cryRev.WetLevel = -3
	cryRev.Parent = crySound
	crySound:Play()

	hum.Died:Connect(function()
		if not alive then return end
		alive = false
		if crySound.Parent then crySound:Stop() end
		Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "DeathAshes", Position = root.Position + Vector3.new(0, 3, 0), Theme = "Iwia" })
		local killer = findNearestPlayer(root.Position, 65)
		if killer then
			GameLoop.AddKillReward(killer, 140)
			ProgressionService.AddXP(killer, 150)
			local api = game:GetService("ServerStorage"):FindFirstChild("PlayerDataAPI")
			local getFn = api and api:FindFirstChild("GetData")
			local saveFn = api and api:FindFirstChild("ForceSave")
			if getFn and getFn:IsA("BindableFunction") then
				local data = getFn:Invoke(killer)
				if type(data) == "table" and type(data.Materials) == "table" then
					data.Materials.VeloDama = (tonumber(data.Materials.VeloDama) or 0) + 1
				end
			end
			if saveFn and saveFn:IsA("BindableFunction") then
				task.spawn(function() saveFn:Invoke(killer) end)
			end
			Remotes.Get("VendorNotify"):FireClient(killer, {
				Text = "¡La Dama Tapada vencida! +1 Velo de la Dama | +150 XP",
				Success = true,
			})
		end
		root.Anchored = true
		Debris:AddItem(dama, 1.6)
		task.delay(28, function()
			if container.Parent then spawnDamaTapada(homePos, container) end
		end)
	end)

	local function handleHitAndKillCinematic(plr: Player, dmg: number)
		local killed = CombatService.ResolveIncomingEnemyHit(plr, dama, dmg)
		if killed then
			-- Dispara la cinemática de terror en la cara y retrasa el respawn 2.0 s
			Remotes.Get("DamaTapadaKillCinematic"):FireClient(plr, { Dama = dama })
			task.delay(2.0, function()
				if plr and plr.Parent then
					pcall(function() plr:LoadCharacter() end)
				end
			end)
		end
	end

	task.spawn(function()
		while alive and dama.Parent do
			local stun = dama:GetAttribute("StunUntil")
			if type(stun) == "number" and os.clock() < stun then
				hum:MoveTo(root.Position)
				task.wait(0.2)
				continue
			end

			local plr, pRoot, dist = findNearestPlayer(root.Position, 42)
			if plr and pRoot and (pRoot.Position - homePos).Magnitude <= 50 then
				-- Silenciar llanto al entrar en combate activo
				if crySound.IsPlaying then crySound:Pause() end
				local now = os.clock()
				local look = Vector3.new(pRoot.Position.X, root.Position.Y, pRoot.Position.Z)

				-- 3. Deslizamiento Espectral si el jugador se aleja (15–28 studs)
				if dist >= 15 and dist <= 28 and (now - lastGlide) >= 4.5 then
					lastGlide = now
					root.CFrame = CFrame.lookAt(root.Position, look)
					local fwd = (pRoot.Position - root.Position) * Vector3.new(1, 0, 1)
					if fwd.Magnitude > 0.1 then
						root.AssemblyLinearVelocity = fwd.Unit * 60 + Vector3.new(0, 3, 0)
					end
				elseif dist <= 11.0 and (now - lastAtk) >= 1.85 then
					lastAtk = now
					hum:MoveTo(root.Position)
					root.CFrame = CFrame.lookAt(root.Position, look)

					if math.random() < 0.55 then
						-- 1. Zarpazo del Velo (combo rápido de 2 cortes con estela oscura)
						ProceduralAnimator.TriggerEnemyAttack(dama, "QuickSlash")
						task.wait(0.32)
						if alive and dama.Parent and pRoot.Parent and (pRoot.Position - root.Position).Magnitude <= 12.0 then
							handleHitAndKillCinematic(plr, 22)
						end
						task.wait(0.34)
						if alive and dama.Parent and pRoot.Parent and (pRoot.Position - root.Position).Magnitude <= 12.0 then
							ProceduralAnimator.TriggerEnemyAttack(dama, "QuickSlash")
							handleHitAndKillCinematic(plr, 22)
						end
					else
						-- 2. Golpe de Incensario (arco amplio + nube de ceniza/humo oscuro)
						ProceduralAnimator.TriggerEnemyAttack(dama, "OverheadSlam")
						if censer then
							Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "SwingTrail", Part = censer, Theme = "Iwia", Duration = 0.45 })
						end
						task.wait(0.55)
						if alive and dama.Parent and pRoot.Parent then
							Remotes.Get("EnemyVFX"):FireAllClients({ Kind = "GroundWave", Position = root.Position + root.CFrame.LookVector * 5 - Vector3.new(0, 2.2, 0), Radius = 12, Theme = "Iwia" })
							if (pRoot.Position - root.Position).Magnitude <= 13.5 then
								handleHitAndKillCinematic(plr, 30)
							end
						end
					end
				else
					hum:MoveTo(pRoot.Position)
				end
			else
				if not crySound.IsPlaying then crySound:Resume() end
				hum:MoveTo(homePos)
			end
			task.wait(0.28)
		end
	end)
end

function EliteEnemyService.Init()
	task.defer(function()
		local old = Workspace:FindFirstChild("EliteEnemies")
		if old then old:Destroy() end
		local container = Instance.new("Folder")
		container.Name = "EliteEnemies"
		container.Parent = Workspace

		-- 1. Interior de la Basílica (Nave / Salas): 1 El Chuzalongo + 1 Bella Aurora
		local bas = Workspace:FindFirstChild("BasilicaInteriorChamber")
		if bas then
			local fl = bas:FindFirstChild("L1_Floor_Main", true) :: BasePart?
			local fy = if fl then (fl.Position.Y + fl.Size.Y * 0.5) else 120.5
			local fx = if fl then fl.Position.X else 3000
			local fz = if fl then fl.Position.Z else 0
			spawnExecutioner(Vector3.new(fx, fy, fz - 32), container)
			spawnNecromancer(Vector3.new(fx + 22, fy, fz - 12), container)
		end

		-- 2. Catacumbas: El Chuzalongo, Bella Aurora y La Dama Tapada
		local cat = Workspace:FindFirstChild("CatacombsChamber")
		local spawns = cat and cat:FindFirstChild("CatacombsEnemySpawns")
		if spawns then
			local pts: { Vector3 } = {}
			for _, c in ipairs(spawns:GetChildren()) do
				if c:IsA("BasePart") then table.insert(pts, c.Position) end
			end
			if pts[1] then spawnExecutioner(pts[1], container) end
			if pts[2] then spawnNecromancer(pts[2], container) end
			if pts[3] then spawnDamaTapada(pts[3], container) end
		end

		-- 3. Centro Histórico (calles y callejones de combate): El Chuzalongo, Bella Aurora y La Dama Tapada
		local ch = Workspace:FindFirstChild("CentroHistorico")
		local citySpawns = ch and ch:FindFirstChild("CityEnemySpawns")
		if citySpawns then
			for _, marker in ipairs(citySpawns:GetChildren()) do
				if marker:IsA("BasePart") then
					local eType = marker:GetAttribute("EnemyType")
					if eType == "ElChuzalongo" then
						spawnExecutioner(marker.Position, container)
					elseif eType == "BellaAurora" then
						spawnNecromancer(marker.Position, container)
					elseif eType == "LaDamaTapada" then
						spawnDamaTapada(marker.Position, container)
					end
				end
			end
		end

		print("[EliteEnemyService] El Chuzalongo, Bella Aurora y La Dama Tapada activos.")
	end)
end

return EliteEnemyService
