--!strict
-- SupayTempleBossService.luau — Supay Chamán (Nivel 45) en la Sala Interior del Templo Dorado (Ciudad Oculta)
--   - Estado inicial "Chained": inmovilizado en el centro del círculo ritual con 4 cadenas 3D reales + grilletes + cadena pectoral.
--   - Cinemática sincronizada (~5.8s) vía SupayCutsceneEvent al cruzar BossArenaZone: ruptura explosiva de las 4 cadenas con chispas.
--   - Combate Nvl 45 con telegrafiado Amarillo (Parryable) y Rojo (Sello del Abismo AoE / Embestida Oscura imbloqueable).
--   - Botín garantizado: 2–3 Constelaciones del Abismo + Monedas + Plata + XP. Reseteo limpio con reconstrucción de cadenas.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local CombatBalanceConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("CombatBalanceConfig"))
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local CombatService = require(script.Parent.Parent:WaitForChild("CombatService"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))

local SupayTempleBossService = {}

local BOSS_LEVEL = 45
local TARGET_HEIGHT = 11.5
local RESPAWN_COOLDOWN = 105

type BossState = "Chained" | "Cutscene" | "Combat" | "Dead"

local currentState: BossState = "Dead"
local activeBoss: Model? = nil
local activeRoot: BasePart? = nil
local activeHum: Humanoid? = nil
local activeChainsFolder: Folder? = nil
local bossMaxHP = 1000
local bossDamage = 120
local bossXP = 900
local bossCoins = 600
local homeCF = CFrame.new(-1024, -105.2, 168)
local combatParticipants: { [Player]: boolean } = {}

local function getMainTemple(): Model?
	local hidden = Workspace:FindFirstChild("CiudadOcultaChimborazo")
	local temples = hidden and hidden:FindFirstChild("AndeanTemplesAndRuins")
	local mt = temples and temples:FindFirstChild("MainSunTemple")
	return if mt and mt:IsA("Model") then mt else nil
end

local function isPointInPart(pos: Vector3, zone: BasePart): boolean
	local rel = zone.CFrame:PointToObjectSpace(pos)
	local half = zone.Size * 0.5
	return math.abs(rel.X) <= half.X and math.abs(rel.Y) <= half.Y and math.abs(rel.Z) <= half.Z
end

local function getPlayersInArena(zone: BasePart): { Player }
	local list: { Player } = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		local ch = plr.Character
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hum and r and hum.Health > 0 and isPointInPart(r.Position, zone) then
			table.insert(list, plr)
		end
	end
	return list
end

local function setDoorBarrier(mt: Model, active: boolean)
	local b = mt:FindFirstChild("ArenaDoorBarrier")
	if b and b:IsA("BasePart") then
		b.CanCollide = active
		TweenService:Create(b, TweenInfo.new(0.45), { Transparency = if active then 0.48 else 1 }):Play()
	end
end

local function broadcastBossHUD(zone: BasePart, visible: boolean)
	local ev = Remotes.Get("BossHUDUpdate")
	local curHP = if activeHum then math.max(0, activeHum.Health) else 0
	local payload = {
		Visible = visible,
		Name = "SUPAY CHAMÁN — SEÑOR ENCADENADO",
		Health = curHP,
		MaxHealth = bossMaxHP,
		Phase = if curHP < bossMaxHP * 0.5 then 2 else 1,
		Level = BOSS_LEVEL,
	}
	for _, plr in ipairs(Players:GetPlayers()) do
		local ch = plr.Character
		local r = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if r and (isPointInPart(r.Position, zone) or (not visible and (r.Position - zone.Position).Magnitude < 110)) then
			ev:FireClient(plr, payload)
		end
	end
end

-- ============================================================================
-- FASE 3: CONSTRUCCIÓN DE SUPAY CHAMÁN (NVL 45) Y 4 CADENAS 3D REALES
-- ============================================================================
local function clearChains()
	if activeChainsFolder and activeChainsFolder.Parent then
		activeChainsFolder:Destroy()
	end
	activeChainsFolder = nil
end

local function build4Chains(mt: Model, boss: Model)
	clearChains()
	local anchors = mt:FindFirstChild("SupayChainAnchors")
	if not anchors then
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = "SupayChainsFolder"
	folder.Parent = mt
	activeChainsFolder = folder

	local limbPairs = {
		{ LimbName = "LeftLowerArm", AnchorName = "UpperLeft" },
		{ LimbName = "RightLowerArm", AnchorName = "UpperRight" },
		{ LimbName = "LeftLowerLeg", AnchorName = "FloorLeft" },
		{ LimbName = "RightLowerLeg", AnchorName = "FloorRight" },
	}

	for _, pair in ipairs(limbPairs) do
		local limb = boss:FindFirstChild(pair.LimbName, true) :: BasePart?
		local anc = anchors:FindFirstChild(pair.AnchorName) :: BasePart?
		if limb and anc then
			-- Grillete metálico soldado a la extremidad
			local cuff = Instance.new("Part")
			cuff.Name = "Shackle_" .. pair.LimbName
			cuff.Size = Vector3.new(1.15, 0.55, 1.15)
			cuff.CFrame = limb.CFrame
			cuff.Color = Color3.fromRGB(42, 40, 48)
			cuff.Material = Enum.Material.Metal
			cuff.Anchored = false
			cuff.CanCollide = false
			cuff.Massless = true
			cuff.Parent = folder
			local wc = Instance.new("WeldConstraint")
			wc.Part0 = limb
			wc.Part1 = cuff
			wc.Parent = cuff

			-- 10 eslabones 3D metálicos entre la extremidad y el anclaje
			local p0 = limb.Position
			local p1 = anc.Position
			local segs = 10
			for i = 1, segs do
				local u = (i - 0.5) / segs
				local pos = p0:Lerp(p1, u)
				local link = Instance.new("Part")
				link.Name = string.format("ChainLink_%s_%d", pair.AnchorName, i)
				link.Size = Vector3.new(0.42, 0.42, (p1 - p0).Magnitude / segs + 0.35)
				link.CFrame = CFrame.lookAt(pos, p1) * CFrame.Angles(0, 0, if i % 2 == 0 then math.rad(45) else 0)
				link.Color = Color3.fromRGB(48, 46, 54)
				link.Material = Enum.Material.Metal
				link.Anchored = true
				link.CanCollide = false
				link:SetAttribute("IsChainLink", true)
				link:SetAttribute("IsCenterLink", i >= 3 and i <= 8)
				link.Parent = folder
			end

			-- Beam metálico de refuerzo visual
			local a0 = Instance.new("Attachment")
			a0.Parent = cuff
			local a1 = Instance.new("Attachment")
			a1.Parent = anc
			local beam = Instance.new("Beam")
			beam.Name = "ChainBeam_" .. pair.AnchorName
			beam.Attachment0 = a0
			beam.Attachment1 = a1
			beam.Width0 = 0.28
			beam.Width1 = 0.28
			beam.Color = ColorSequence.new(Color3.fromRGB(68, 64, 74))
			beam.FaceCamera = true
			beam.Parent = folder
		end
	end

	-- Cadena pectoral cruzada
	local torso = boss:FindFirstChild("UpperTorso", true) :: BasePart?
	if torso then
		local chestChain = Instance.new("Part")
		chestChain.Name = "ChestChainBand"
		chestChain.Size = Vector3.new(3.2, 0.48, 2.2)
		chestChain.CFrame = torso.CFrame * CFrame.Angles(0, 0, math.rad(16))
		chestChain.Color = Color3.fromRGB(52, 48, 58)
		chestChain.Material = Enum.Material.Metal
		chestChain.Anchored = true
		chestChain.CanCollide = false
		chestChain:SetAttribute("IsChainLink", true)
		chestChain:SetAttribute("IsCenterLink", true)
		chestChain.Parent = folder
	end
end

local function shatterAllChains(centerPos: Vector3)
	if not activeChainsFolder then
		return
	end
	local folder = activeChainsFolder
	activeChainsFolder = nil

	-- 1. Destello naranja/rojo de tensión en eslabones centrales
	for _, d in ipairs(folder:GetChildren()) do
		if d:IsA("BasePart") and d:GetAttribute("IsChainLink") then
			d.Color = Color3.fromRGB(255, 118, 32)
			d.Material = Enum.Material.Neon
		end
	end
	task.wait(0.32)

	-- 2. Estallido físico con impulso radial + chispas + fadeout en 2.5s
	for _, d in ipairs(folder:GetChildren()) do
		if d:IsA("Beam") then
			d:Destroy()
		elseif d:IsA("BasePart") and d:GetAttribute("IsChainLink") then
			local dir = (d.Position - centerPos)
			if dir.Magnitude < 0.1 then
				dir = Vector3.new(math.random(-10, 10), 6, math.random(-10, 10))
			end
			d.Anchored = false
			d.CanCollide = false
			d.AssemblyLinearVelocity = dir.Unit * math.random(28, 48) + Vector3.new(0, math.random(12, 24), 0)
			d.AssemblyAngularVelocity = Vector3.new(math.random(-14, 14), math.random(-14, 14), math.random(-14, 14))

			if d:GetAttribute("IsCenterLink") then
				local sparks = Instance.new("ParticleEmitter")
				sparks.Color = ColorSequence.new(Color3.fromRGB(255, 224, 98), Color3.fromRGB(255, 78, 18))
				sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
				sparks.Lifetime = NumberRange.new(0.35, 0.7)
				sparks.Speed = NumberRange.new(10, 22)
				sparks.SpreadAngle = Vector2.new(180, 180)
				sparks.LightEmission = 1
				sparks.Parent = d
				sparks:Emit(14)
			end
			TweenService:Create(d, TweenInfo.new(2.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
		end
	end
	Debris:AddItem(folder, 2.5)
end

local function spawnChainedSupay(mt: Model)
	if activeBoss and activeBoss.Parent then
		activeBoss:Destroy()
	end
	clearChains()

	local src = ServerStorage:FindFirstChild("Bosses") and ServerStorage.Bosses:FindFirstChild("SupayChaman")
	if not src then
		warn("[SupayTempleBossService] Falta ServerStorage.Bosses.SupayChaman.")
		return
	end

	local computed = CombatBalanceConfig.ComputeEnemyStats("SupayChaman", BOSS_LEVEL)
	bossMaxHP = computed.MaxHP
	bossDamage = computed.Damage
	bossXP = computed.XP
	bossCoins = computed.Coins

	local spawnMk = mt:FindFirstChild("MiniBossSpawn_TemploOculto") :: BasePart?
	local groundPos = if spawnMk then spawnMk.Position else Vector3.new(-1024, -110.5, 168)
	local lookTarget = Vector3.new(groundPos.X, groundPos.Y, 130.0)

	local boss = Instance.new("Model")
	boss.Name = "SupayChaman_TempleBoss"
	boss:SetAttribute("IsEnemy", true)
	boss:SetAttribute("IsBoss", true)
	boss:SetAttribute("EnemyProfile", "SupayChaman")
	boss:SetAttribute("EnemyType", "SupayChaman")
	boss:SetAttribute("EnemyLevel", BOSS_LEVEL)
	boss:SetAttribute("EnemyRank", "MiniBoss")
	boss:SetAttribute("EnemyDamage", bossDamage)
	boss:SetAttribute("BossState", "Chained")

	local visual = src:Clone()
	visual.Name = "VisualBody"
	visual.Parent = boss
	local _, rawSz = visual:GetBoundingBox()
	if rawSz.Y > 0.1 then
		visual:ScaleTo(TARGET_HEIGHT / rawSz.Y)
	end

	local vCF, vSz = visual:GetBoundingBox()
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(3.2, 4.0, 2.4)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = true
	homeCF = CFrame.lookAt(Vector3.new(groundPos.X, groundPos.Y + vSz.Y * 0.5, groundPos.Z), Vector3.new(lookTarget.X, groundPos.Y + vSz.Y * 0.5, lookTarget.Z))
	root.CFrame = homeCF
	root.Parent = boss

	-- Alinear malla y soldar todas las piezas al HumanoidRootPart + pintar ojos/runas emisivos
	local offsetY = homeCF.Position.Y - vCF.Position.Y
	visual:PivotTo(CFrame.lookAt(Vector3.new(groundPos.X, vCF.Position.Y + offsetY, groundPos.Z), Vector3.new(lookTarget.X, vCF.Position.Y + offsetY, lookTarget.Z)))

	for _, d in ipairs(visual:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.Massless = true
			if string.find(d.Name, "Emissive", 1, true) then
				local sa = d:FindFirstChildOfClass("SurfaceAppearance")
				if sa then sa:Destroy() end
				if d:IsA("MeshPart") then d.TextureID = "" end
				d.Material = Enum.Material.Neon
				d.Color = Color3.fromRGB(255, 168, 36)
			end
			local w = Instance.new("WeldConstraint")
			w.Part0 = root
			w.Part1 = d
			w.Parent = d
		end
	end

	local hum = Instance.new("Humanoid")
	hum.MaxHealth = bossMaxHP
	hum.Health = bossMaxHP
	hum.WalkSpeed = computed.Profile.WalkSpeed
	hum.HipHeight = vSz.Y * 0.5 - root.Size.Y * 0.5
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = boss

	-- Inmunidad mientras esté en "Chained" o "Cutscene"
	hum.HealthChanged:Connect(function(newHP: number)
		if (currentState == "Chained" or currentState == "Cutscene") and newHP < bossMaxHP then
			hum.Health = bossMaxHP
		end
	end)

	boss.PrimaryPart = root
	boss.Parent = mt

	activeBoss = boss
	activeRoot = root
	activeHum = hum
	currentState = "Chained"
	table.clear(combatParticipants)
	setDoorBarrier(mt, false)

	build4Chains(mt, boss)
	print(string.format("[SupayTempleBossService] Supay Chamán (Nvl %d | %d HP) encadenado en el centro del Templo Dorado.", BOSS_LEVEL, bossMaxHP))
end

-- ============================================================================
-- FASE 4: CINEMÁTICA DE RUPTURA DE CADENAS (5.8s)
-- ============================================================================
local function runChainBreakCutscene(mt: Model, zone: BasePart)
	if currentState ~= "Chained" or not activeBoss or not activeRoot or not activeHum then
		return
	end
	currentState = "Cutscene"
	activeBoss:SetAttribute("BossState", "Cutscene")
	setDoorBarrier(mt, true)

	local playersInside = getPlayersInArena(zone)
	local frozenWalkSpeeds: { [Humanoid]: number } = {}
	local tempFields: { ForceField } = {}

	for _, plr in ipairs(playersInside) do
		combatParticipants[plr] = true
		local ch = plr.Character
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if hum and ch then
			frozenWalkSpeeds[hum] = hum.WalkSpeed
			hum.WalkSpeed = 0
			local ff = Instance.new("ForceField")
			ff.Visible = false
			ff.Parent = ch
			table.insert(tempFields, ff)
		end
		Remotes.Get("SupayCutsceneEvent"):FireClient(plr, {
			Action = "Start",
			BossPos = activeRoot.Position,
			LookPos = Vector3.new(activeRoot.Position.X, activeRoot.Position.Y, 130.0),
			Level = BOSS_LEVEL,
			MaxHP = bossMaxHP,
		})
	end

	-- 0.0s - 1.5s: Tensión + ojos se encienden intensamente
	task.wait(1.5)
	if activeBoss then
		for _, d in ipairs(activeBoss:GetDescendants()) do
			if d:IsA("BasePart") and string.find(d.Name, "Emissive", 1, true) then
				TweenService:Create(d, TweenInfo.new(0.4), { Color = Color3.fromRGB(255, 68, 22) }):Play()
			end
		end
	end

	-- 1.5s - 3.4s: Ruptura explosiva de las 4 cadenas
	if activeRoot then
		shatterAllChains(activeRoot.Position)
	end
	task.wait(1.6)

	-- 3.4s - 5.5s: Onda expansiva en el suelo + Barra de Jefe arriba
	if activeRoot then
		local ring = Instance.new("Part")
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(0.4, 4, 4)
		ring.CFrame = CFrame.new(activeRoot.Position.X, -110.7, activeRoot.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
		ring.Anchored = true
		ring.CanCollide = false
		ring.Material = Enum.Material.Neon
		ring.Color = Color3.fromRGB(255, 168, 42)
		ring.Transparency = 0.25
		ring.Parent = mt
		TweenService:Create(ring, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.2, 42, 42),
			Transparency = 1,
		}):Play()
		Debris:AddItem(ring, 0.95)
	end
	broadcastBossHUD(zone, true)
	task.wait(2.2)

	-- 5.5s - 5.8s: Liberar jugadores y arrancar el combate real
	for hum, origWS in pairs(frozenWalkSpeeds) do
		if hum and hum.Parent then
			hum.WalkSpeed = origWS
		end
	end
	for _, ff in ipairs(tempFields) do
		if ff and ff.Parent then
			ff:Destroy()
		end
	end

	if activeRoot and activeBoss then
		activeRoot.Anchored = false
		activeBoss:SetAttribute("BossState", "Combat")
		currentState = "Combat"
	end
end

-- ============================================================================
-- FASE 5: COMBATE DE SUPAY CHAMÁN (NVL 45), BOTÍN Y RESETEO LIMPIO
-- ============================================================================
local function telegraphFlash(root: BasePart, isRed: boolean)
	local orb = Instance.new("Part")
	orb.Shape = Enum.PartType.Ball
	orb.Size = Vector3.new(1.8, 1.8, 1.8)
	orb.CFrame = root.CFrame * CFrame.new(0, 5.2, -1.2)
	orb.Anchored = true
	orb.CanCollide = false
	orb.Material = Enum.Material.Neon
	orb.Color = if isRed then Color3.fromRGB(255, 38, 38) else Color3.fromRGB(255, 224, 62)
	orb.Parent = Workspace
	TweenService:Create(orb, TweenInfo.new(0.45), { Size = Vector3.new(3.2, 3.2, 3.2), Transparency = 1 }):Play()
	Debris:AddItem(orb, 0.5)
end

local function grantSupayLoot(zone: BasePart)
	local winners: { [Player]: boolean } = {}
	for plr in pairs(combatParticipants) do
		if plr.Parent then winners[plr] = true end
	end
	for _, plr in ipairs(getPlayersInArena(zone)) do
		winners[plr] = true
	end

	for plr in pairs(winners) do
		local constDrop = math.random(2, 3)
		local silverDrop = math.random(8, 12)
		PlayerDataService.AddMaterial(plr, "Constelacion", constDrop)
		PlayerDataService.AddMaterial(plr, "Plata", silverDrop)
		GameLoop.AddKillReward(plr, bossCoins)
		ProgressionService.AddXP(plr, bossXP)
		PlayerDataService.SyncCoinsAndLevel(plr)
		task.spawn(PlayerDataService.ForceSave, plr)
		Remotes.Get("VendorNotify"):FireClient(plr, {
			Text = string.format("¡SUPAY CHAMÁN DERROTADO! +%d Constelaciones, +%d Plata, +%d M, +%d XP", constDrop, silverDrop, bossCoins, bossXP),
			Success = true,
			Golden = true,
		})
	end
end

local function runArenaLoop()
	local mt = getMainTemple()
	if not mt then
		return
	end
	local zone = mt:FindFirstChild("BossArenaZone") :: BasePart?
	if not zone then
		return
	end

	spawnChainedSupay(mt)

	local nextAttackTime = 0
	local attackCycle = 0

	while true do
		task.wait(0.25)
		if currentState == "Chained" then
			local inside = getPlayersInArena(zone)
			if #inside > 0 then
				runChainBreakCutscene(mt, zone)
				nextAttackTime = os.clock() + 1.0
			end
		elseif currentState == "Combat" then
			if not activeBoss or not activeRoot or not activeHum or activeHum.Health <= 0 then
				-- Jefe derrotado!
				currentState = "Dead"
				broadcastBossHUD(zone, false)
				setDoorBarrier(mt, false)
				grantSupayLoot(zone)
				if activeBoss and activeBoss.Parent then
					Debris:AddItem(activeBoss, 2.0)
				end
				task.delay(RESPAWN_COOLDOWN, function()
					local m = getMainTemple()
					if m then
						spawnChainedSupay(m)
					end
				end)
				continue
			end

			local inside = getPlayersInArena(zone)
			if #inside == 0 then
				-- Sala vacía: reseteo limpio + reconstruir 4 cadenas!
				broadcastBossHUD(zone, false)
				spawnChainedSupay(mt)
				continue
			end

			for _, plr in ipairs(inside) do
				combatParticipants[plr] = true
			end
			broadcastBossHUD(zone, true)

			-- Buscar objetivo más cercano dentro de la arena
			local targetPlr: Player? = nil
			local targetRoot: BasePart? = nil
			local bestDist = 999
			for _, plr in ipairs(inside) do
				local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if r then
					local d = (r.Position - activeRoot.Position).Magnitude
					if d < bestDist then
						bestDist = d
						targetPlr = plr
						targetRoot = r
					end
				end
			end

			if targetPlr and targetRoot then
				activeHum:MoveTo(targetRoot.Position)
				local now = os.clock()
				if now >= nextAttackTime then
					attackCycle = (attackCycle % 3) + 1
					if attackCycle == 1 and bestDist <= 13 then
						-- Ataque 1: Golpe de báculo-garra (Amarillo, 0.55s windup -> Parryable)
						nextAttackTime = now + 2.3
						telegraphFlash(activeRoot, false)
						task.delay(0.55, function()
							if currentState ~= "Combat" or not activeRoot or not targetPlr or not targetPlr.Parent then return end
							local tr = targetPlr.Character and targetPlr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
							if tr and (tr.Position - activeRoot.Position).Magnitude <= 14.5 then
								CombatService.ApplyEnemyHitToPlayer(targetPlr, bossDamage, activeBoss, false)
							end
						end)
					elseif attackCycle == 2 then
						-- Ataque 2: Sello del Abismo (Rojo + círculo rúnico 0.9s -> AoE imbloqueable, exige Dash)
						nextAttackTime = now + 3.2
						telegraphFlash(activeRoot, true)
						local aimPos = Vector3.new(targetRoot.Position.X, -110.8, targetRoot.Position.Z)
						local rune = Instance.new("Part")
						rune.Shape = Enum.PartType.Cylinder
						rune.Size = Vector3.new(0.25, 16, 16)
						rune.CFrame = CFrame.new(aimPos) * CFrame.Angles(0, 0, math.rad(90))
						rune.Anchored = true
						rune.CanCollide = false
						rune.Material = Enum.Material.Neon
						rune.Color = Color3.fromRGB(235, 32, 42)
						rune.Transparency = 0.55
						rune.Parent = mt
						task.delay(0.90, function()
							if rune.Parent then
								TweenService:Create(rune, TweenInfo.new(0.25), { Transparency = 1, Size = Vector3.new(0.25, 20, 20) }):Play()
								Debris:AddItem(rune, 0.3)
							end
							if currentState ~= "Combat" then return end
							for _, plr in ipairs(getPlayersInArena(zone)) do
								local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
								if r and (Vector3.new(r.Position.X, aimPos.Y, r.Position.Z) - aimPos).Magnitude <= 9.0 then
									CombatService.ApplyEnemyHitToPlayer(plr, math.floor(bossDamage * 1.3), activeBoss, true)
								end
							end
						end)
					else
						-- Ataque 3: Embestida Oscura (Rojo, 0.65s windup -> impulso hacia el jugador)
						nextAttackTime = now + 2.8
						telegraphFlash(activeRoot, true)
						local dashDir = (targetRoot.Position - activeRoot.Position)
						dashDir = Vector3.new(dashDir.X, 0, dashDir.Z)
						task.delay(0.65, function()
							if currentState ~= "Combat" or not activeRoot then return end
							if dashDir.Magnitude > 0.5 then
								activeRoot.AssemblyLinearVelocity = dashDir.Unit * 62
							end
							task.delay(0.22, function()
								if currentState ~= "Combat" or not activeRoot then return end
								for _, plr in ipairs(getPlayersInArena(zone)) do
									local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
									if r and (r.Position - activeRoot.Position).Magnitude <= 12.0 then
										CombatService.ApplyEnemyHitToPlayer(plr, math.floor(bossDamage * 1.15), activeBoss, true)
									end
								end
							end)
						end)
					end
				end
			end
		end
	end
end

function SupayTempleBossService.GetStatus(): { State: string, Level: number, MaxHP: number, ChainLinks: number }
	local links = 0
	if activeChainsFolder then
		for _, c in ipairs(activeChainsFolder:GetChildren()) do
			if c:IsA("BasePart") and c:GetAttribute("IsChainLink") then
				links += 1
			end
		end
	end
	return {
		State = currentState,
		Level = BOSS_LEVEL,
		MaxHP = bossMaxHP,
		ChainLinks = links,
	}
end

function SupayTempleBossService.Init()
	task.spawn(runArenaLoop)
end

return SupayTempleBossService
