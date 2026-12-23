--!strict
-- SupayTempleBossService.luau — Supay Chamán (Nivel 45) en Cámara Dedicada Monumental (Workspace.SupayTempleChamber)
--   - Máquina de estados estricta: "Chained" | "Cutscene" | "Active" | "Dead"
--   - Detección por Workspace:GetPartsInPart(BossArenaZone) cada 0.5s (100% pared a pared, suelo a techo).
--   - Cinemática UNA sola vez por pelea; jugadores que entren en "Active" se unen sin cortes ni reinicios.
--   - Reseteo a "Chained" ÚNICAMENTE si 0 jugadores vivos permanecen dentro durante 6 segundos continuos.
--   - Pies 100% apoyados en floorY por Raycast + BoundingBox (CERO flotación).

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
local EMPTY_RESET_GRACE_SEC = 6.0

export type BossState = "Chained" | "Cutscene" | "Active" | "Dead"

local currentState: BossState = "Dead"
local activeBoss: Model? = nil
local activeRoot: BasePart? = nil
local activeHum: Humanoid? = nil
local activeChainsFolder: Folder? = nil
local bossMaxHP = 7213
local bossDamage = 135
local bossXP = 900
local bossCoins = 600
local floorYExact = 200.0
local combatParticipants: { [Player]: boolean } = {}
local knownPlayersInArena: { [Player]: boolean } = {}
local emptySince: number? = nil

local function getChamber(): Model?
	local c = Workspace:FindFirstChild("SupayTempleChamber")
	return if c and c:IsA("Model") then c else nil
end

-- Detección estricta usando Workspace:GetPartsInPart(BossArenaZone) (cubre 100% de la sala, sin TouchEnded ni radio corto)
local function getAlivePlayersInZone(zone: BasePart): { Player }
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Include
	local charList: { Instance } = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then
			table.insert(charList, plr.Character)
		end
	end
	if #charList == 0 then
		return {}
	end
	op.FilterDescendantsInstances = charList

	local parts = Workspace:GetPartsInPart(zone, op)
	local foundMap: { [Player]: boolean } = {}
	local out: { Player } = {}
	for _, p in ipairs(parts) do
		local model = p:FindFirstAncestorOfClass("Model")
		if model then
			local plr = Players:GetPlayerFromCharacter(model)
			if plr and not foundMap[plr] then
				local hum = model:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 then
					foundMap[plr] = true
					table.insert(out, plr)
				end
			end
		end
	end
	return out
end

local function setDoorBarrier(chamber: Model, active: boolean)
	local b = chamber:FindFirstChild("ArenaDoorBarrier")
	if b and b:IsA("BasePart") then
		b.CanCollide = active
		TweenService:Create(b, TweenInfo.new(0.45), { Transparency = if active then 0.45 else 1 }):Play()
	end
	local exitPrompt = chamber:FindFirstChild("TempleExitPrompt", true)
	if exitPrompt and exitPrompt:IsA("ProximityPrompt") then
		exitPrompt.Enabled = not active
	end
end

local function sendBossHUDToPlayer(plr: Player, visible: boolean)
	local curHP = if activeHum then math.max(0, activeHum.Health) else 0
	Remotes.Get("BossHUDUpdate"):FireClient(plr, {
		Visible = visible,
		Name = "SUPAY CHAMÁN — SEÑOR ENCADENADO",
		Health = curHP,
		MaxHealth = bossMaxHP,
		Phase = if curHP < bossMaxHP * 0.5 then 2 else 1,
		Level = BOSS_LEVEL,
	})
end

local function broadcastBossHUD(playersInside: { Player }, visible: boolean)
	local insideSet: { [Player]: boolean } = {}
	for _, plr in ipairs(playersInside) do
		insideSet[plr] = true
		sendBossHUDToPlayer(plr, visible)
	end
	-- Ocultar barra a quien salió de la sala
	for prevPlr in pairs(knownPlayersInArena) do
		if not insideSet[prevPlr] and prevPlr.Parent then
			sendBossHUDToPlayer(prevPlr, false)
		end
	end
	knownPlayersInArena = if visible then insideSet else {}
end

-- ============================================================================
-- CADENAS 3D REALES (4 EXTREMIDADES + GRILLETES + CADENA PECTORAL)
-- ============================================================================
local function clearChains()
	if activeChainsFolder and activeChainsFolder.Parent then
		activeChainsFolder:Destroy()
	end
	activeChainsFolder = nil
end

local function build4Chains(chamber: Model, boss: Model)
	clearChains()
	local anchors = chamber:FindFirstChild("SupayChainAnchors")
	if not anchors then
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = "SupayChainsFolder"
	folder.Parent = chamber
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

			local p0 = limb.Position
			local p1 = anc.Position
			local segs = 12
			for i = 1, segs do
				local u = (i - 0.5) / segs
				local pos = p0:Lerp(p1, u)
				local link = Instance.new("Part")
				link.Name = string.format("ChainLink_%s_%d", pair.AnchorName, i)
				link.Size = Vector3.new(0.45, 0.45, (p1 - p0).Magnitude / segs + 0.38)
				link.CFrame = CFrame.lookAt(pos, p1) * CFrame.Angles(0, 0, if i % 2 == 0 then math.rad(45) else 0)
				link.Color = Color3.fromRGB(48, 46, 54)
				link.Material = Enum.Material.Metal
				link.Anchored = true
				link.CanCollide = false
				link:SetAttribute("IsChainLink", true)
				link:SetAttribute("IsCenterLink", i >= 3 and i <= 10)
				link.Parent = folder
			end

			local a0 = Instance.new("Attachment")
			a0.Parent = cuff
			local a1 = Instance.new("Attachment")
			a1.Parent = anc
			local beam = Instance.new("Beam")
			beam.Name = "ChainBeam_" .. pair.AnchorName
			beam.Attachment0 = a0
			beam.Attachment1 = a1
			beam.Width0 = 0.30
			beam.Width1 = 0.30
			beam.Color = ColorSequence.new(Color3.fromRGB(68, 64, 74))
			beam.FaceCamera = true
			beam.Parent = folder
		end
	end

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

	for _, d in ipairs(folder:GetChildren()) do
		if d:IsA("BasePart") and d:GetAttribute("IsChainLink") then
			d.Color = Color3.fromRGB(255, 118, 32)
			d.Material = Enum.Material.Neon
		end
	end
	task.wait(0.32)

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
			d.AssemblyLinearVelocity = dir.Unit * math.random(30, 52) + Vector3.new(0, math.random(12, 24), 0)
			d.AssemblyAngularVelocity = Vector3.new(math.random(-14, 14), math.random(-14, 14), math.random(-14, 14))
			if d:GetAttribute("IsCenterLink") then
				local sparks = Instance.new("ParticleEmitter")
				sparks.Color = ColorSequence.new(Color3.fromRGB(255, 224, 98), Color3.fromRGB(255, 78, 18))
				sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.38), NumberSequenceKeypoint.new(1, 0) })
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

-- ============================================================================
-- SPAWN ENCADENADO CON PIES 100% APOYADOS EN EL SUELO (RAYCAST + BOUNDINGBOX)
-- ============================================================================
local function spawnChainedSupay(chamber: Model)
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

	local spawnMk = chamber:FindFirstChild("MiniBossSpawn_TemploOculto") :: BasePart?
	local baseXZ = if spawnMk then spawnMk.Position else Vector3.new(8000, 200, 0)

	-- Raycast hacia abajo para medir la altura exacta del suelo del círculo dorado (CERO offsets arbitrarios)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	local arch = chamber:FindFirstChild("TempleArchitecture")
	rp.FilterDescendantsInstances = if arch then { arch } else { chamber }
	local downHit = Workspace:Raycast(Vector3.new(baseXZ.X, baseXZ.Y + 10, baseXZ.Z), Vector3.new(0, -24, 0), rp)
	floorYExact = if downHit then downHit.Position.Y else 200.0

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

	-- Orientar mirando hacia la puerta interior (Z - 40) y apoyar planta de los pies EXACTAMENTE en floorYExact
	local vCF0, vSz = visual:GetBoundingBox()
	local targetFacing = CFrame.lookAt(Vector3.new(baseXZ.X, vCF0.Position.Y, baseXZ.Z), Vector3.new(baseXZ.X, vCF0.Position.Y, baseXZ.Z - 40))
	visual:PivotTo(targetFacing)
	local vCF1, vSz1 = visual:GetBoundingBox()
	local bottomY = vCF1.Position.Y - (vSz1.Y * 0.5)
	local deltaY = floorYExact - bottomY
	visual:PivotTo(visual:GetPivot() + Vector3.new(0, deltaY, 0))

	local finalCF, finalSz = visual:GetBoundingBox()
	local finalBottomY = finalCF.Position.Y - (finalSz.Y * 0.5)

	-- Calibrar HumanoidRootPart a la altura exacta del cuerpo + HipHeight = 0 para que al soltarse (Anchored=false) sus pies queden EXACTAMENTE en el piso (gap 0.00)
	local rootHeight = math.max(4.0, (finalCF.Position.Y - floorYExact) * 2.0)
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(3.2, rootHeight, 2.4)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = true
	local rootY = floorYExact + (rootHeight * 0.5)
	root.CFrame = CFrame.lookAt(Vector3.new(baseXZ.X, rootY, baseXZ.Z), Vector3.new(baseXZ.X, rootY, baseXZ.Z - 40))
	root.Parent = boss

	local calibratedHipHeight = 0.0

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
	hum.RigType = Enum.HumanoidRigType.R15
	hum.AutomaticScalingEnabled = false
	hum.MaxHealth = bossMaxHP
	hum.Health = bossMaxHP
	hum.WalkSpeed = computed.Profile.WalkSpeed
	hum.HipHeight = calibratedHipHeight
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = boss

	hum.HealthChanged:Connect(function(newHP: number)
		if (currentState == "Chained" or currentState == "Cutscene") and newHP < bossMaxHP then
			hum.Health = bossMaxHP
		end
	end)

	boss.PrimaryPart = root
	boss.Parent = chamber

	activeBoss = boss
	activeRoot = root
	activeHum = hum
	currentState = "Chained"
	emptySince = nil
	table.clear(combatParticipants)
	setDoorBarrier(chamber, false)

	build4Chains(chamber, boss)
	print(string.format(
		"[SupayTempleBossService] Supay Chamán Nvl %d (%d HP) encadenado | floorY=%.2f | bottomY=%.2f (gap=%.3f) | HipHeight=%.2f",
		BOSS_LEVEL, bossMaxHP, floorYExact, finalBottomY, math.abs(finalBottomY - floorYExact), calibratedHipHeight
	))
end

-- ============================================================================
-- CINEMÁTICA DE RUPTURA (SE EJECUTA UNA SOLA VEZ DESDE "Chained")
-- ============================================================================
local function runChainBreakCutscene(chamber: Model, zone: BasePart)
	-- Guardia atómica: SOLO desde "Chained"
	if currentState ~= "Chained" or not activeBoss or not activeRoot or not activeHum then
		return
	end
	currentState = "Cutscene"
	activeBoss:SetAttribute("BossState", "Cutscene")
	emptySince = nil
	setDoorBarrier(chamber, true)

	local playersInside = getAlivePlayersInZone(zone)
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
			LookPos = Vector3.new(activeRoot.Position.X, activeRoot.Position.Y, activeRoot.Position.Z - 40),
			Level = BOSS_LEVEL,
			MaxHP = bossMaxHP,
		})
	end

	task.wait(1.5)
	if activeBoss then
		for _, d in ipairs(activeBoss:GetDescendants()) do
			if d:IsA("BasePart") and string.find(d.Name, "Emissive", 1, true) then
				TweenService:Create(d, TweenInfo.new(0.4), { Color = Color3.fromRGB(255, 68, 22) }):Play()
			end
		end
	end

	if activeRoot then
		shatterAllChains(activeRoot.Position)
	end
	task.wait(1.6)

	if activeRoot then
		local ring = Instance.new("Part")
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(0.4, 4, 4)
		ring.CFrame = CFrame.new(activeRoot.Position.X, floorYExact + 0.25, activeRoot.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
		ring.Anchored = true
		ring.CanCollide = false
		ring.Material = Enum.Material.Neon
		ring.Color = Color3.fromRGB(255, 168, 42)
		ring.Transparency = 0.25
		ring.Parent = chamber
		TweenService:Create(ring, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.2, 48, 48),
			Transparency = 1,
		}):Play()
		Debris:AddItem(ring, 0.95)
	end
	broadcastBossHUD(getAlivePlayersInZone(zone), true)
	task.wait(2.2)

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
		activeBoss:SetAttribute("BossState", "Active")
		currentState = "Active"
	end
end

-- ============================================================================
-- COMBATE NIVEL 45, BOTÍN Y RESETEO ÚNICAMENTE TRAS 6s VACÍO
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
	for _, plr in ipairs(getAlivePlayersInZone(zone)) do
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
	local chamber = getChamber()
	if not chamber then
		return
	end
	local zone = chamber:FindFirstChild("BossArenaZone") :: BasePart?
	if not zone then
		return
	end

	spawnChainedSupay(chamber)

	local nextAttackTime = 0
	local attackCycle = 0

	while true do
		task.wait(0.5)
		local inside = getAlivePlayersInZone(zone)

		if currentState == "Chained" then
			if #inside > 0 then
				runChainBreakCutscene(chamber, zone)
				nextAttackTime = os.clock() + 1.0
			end
		elseif currentState == "Active" then
			if not activeBoss or not activeRoot or not activeHum or activeHum.Health <= 0 then
				currentState = "Dead"
				broadcastBossHUD({}, false)
				setDoorBarrier(chamber, false)
				grantSupayLoot(zone)
				if activeBoss and activeBoss.Parent then
					Debris:AddItem(activeBoss, 2.0)
				end
				task.delay(RESPAWN_COOLDOWN, function()
					local c = getChamber()
					if c then
						spawnChainedSupay(c)
					end
				end)
				continue
			end

			if #inside == 0 then
				-- Temporizador de gracia estricto: 6 segundos continuos con 0 jugadores vivos antes de resetear
				if not emptySince then
					emptySince = os.clock()
				elseif (os.clock() - emptySince) >= EMPTY_RESET_GRACE_SEC then
					broadcastBossHUD({}, false)
					spawnChainedSupay(chamber)
				end
				continue
			else
				emptySince = nil
			end

			-- Sincronizar barra de vida actual a todos los jugadores dentro (incluyendo nuevos que entren a mitad de pelea)
			for _, plr in ipairs(inside) do
				combatParticipants[plr] = true
			end
			broadcastBossHUD(inside, true)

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
					if attackCycle == 1 and bestDist <= 14 then
						nextAttackTime = now + 2.3
						telegraphFlash(activeRoot, false)
						task.delay(0.55, function()
							if currentState ~= "Active" or not activeRoot or not targetPlr or not targetPlr.Parent then return end
							local tr = targetPlr.Character and targetPlr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
							if tr and (tr.Position - activeRoot.Position).Magnitude <= 15.0 then
								CombatService.ApplyEnemyHitToPlayer(targetPlr, bossDamage, activeBoss, false)
							end
						end)
					elseif attackCycle == 2 then
						nextAttackTime = now + 3.2
						telegraphFlash(activeRoot, true)
						local aimPos = Vector3.new(targetRoot.Position.X, floorYExact + 0.18, targetRoot.Position.Z)
						local rune = Instance.new("Part")
						rune.Shape = Enum.PartType.Cylinder
						rune.Size = Vector3.new(0.25, 16, 16)
						rune.CFrame = CFrame.new(aimPos) * CFrame.Angles(0, 0, math.rad(90))
						rune.Anchored = true
						rune.CanCollide = false
						rune.Material = Enum.Material.Neon
						rune.Color = Color3.fromRGB(235, 32, 42)
						rune.Transparency = 0.55
						rune.Parent = chamber
						task.delay(0.90, function()
							if rune.Parent then
								TweenService:Create(rune, TweenInfo.new(0.25), { Transparency = 1, Size = Vector3.new(0.25, 20, 20) }):Play()
								Debris:AddItem(rune, 0.3)
							end
							if currentState ~= "Active" then return end
							for _, plr in ipairs(getAlivePlayersInZone(zone)) do
								local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
								if r and (Vector3.new(r.Position.X, aimPos.Y, r.Position.Z) - aimPos).Magnitude <= 9.0 then
									CombatService.ApplyEnemyHitToPlayer(plr, math.floor(bossDamage * 1.3), activeBoss, true)
								end
							end
						end)
					else
						nextAttackTime = now + 2.8
						telegraphFlash(activeRoot, true)
						local dashDir = (targetRoot.Position - activeRoot.Position)
						dashDir = Vector3.new(dashDir.X, 0, dashDir.Z)
						task.delay(0.65, function()
							if currentState ~= "Active" or not activeRoot then return end
							if dashDir.Magnitude > 0.5 then
								activeRoot.AssemblyLinearVelocity = dashDir.Unit * 62
							end
							task.delay(0.22, function()
								if currentState ~= "Active" or not activeRoot then return end
								for _, plr in ipairs(getAlivePlayersInZone(zone)) do
									local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
									if r and (r.Position - activeRoot.Position).Magnitude <= 12.5 then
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

function SupayTempleBossService.Init()
	task.spawn(runArenaLoop)
end

return SupayTempleBossService
