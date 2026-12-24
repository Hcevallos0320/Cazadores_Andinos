--!strict
-- CombatService.luau — Motor definitivo de combate para las 10 Armas Oficiales de Cazadores Andinos:
--   - Carga 3D desde ReplicatedStorage.Assets.Weapons.<WeaponId> con pintado anti-gris (PartStyles), TrailStart/TrailEnd y VFX idle
--   - Subestadísticas Souls/Bloodborne: Crítico, Sangrado (0..100 + Bloodborne VFX + Tumi Stamina), Postura/GuardBreak (Stun 1.5s),
--     HyperArmor (+15% Def al atacar), Daño a Jefes, Cono Amplio, Quemadura DoT, Robo de Vida, Ceniza del Pacto (-10% Def), Perforación
--   - Modo Celestial Exclusivo de 12 Combos (San Miguel "Ira del Arcángel" y Virgen Apocalíptica "Ascensión Apocalíptica"):
--     0/12 (decay 5s) -> 12s activo (alas 3D + halo + proyectil de fuego / pilar estelar AoE) -> 15s cooldown.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local ProceduralAnimator = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ProceduralAnimator"))
local WeaponConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeaponConfig"))
local CombatBalanceConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("CombatBalanceConfig"))
local ProgressionService = require(script.Parent:WaitForChild("Services"):WaitForChild("ProgressionService"))

type PlayerCombatState = {
	IsBlocking: boolean,
	BlockStartTime: number,
	DodgeIframeEnd: number,
	LastDodgeTime: number,
	HyperArmorEnd: number,
	HyperArmorDef: number,
	ComboCount: number,
	LastHitTime: number,
	CelestialActive: boolean,
	CelestialEndTime: number,
	CelestialCooldownEnd: number,
	CelestialType: ("ArchangelFire" | "ApocalypticStar")?,
	CelestialModeName: string?,
	CelestialSwingHits: number,
	SolarStrikeCounter: number,
	LastLeechTime: number,
}

type EnemyStatus = {
	Bleed: number,
	LastBleedHit: number,
	Poise: number,
	LastPoiseHit: number,
	BurnDPS: number,
	BurnEndTime: number,
	BurnNextTick: number,
	BurnSource: Player?,
	AshDebuffEnd: number,
}

local CombatService = {}
local lastAttackTime: { [Player]: number } = {}
local states: { [Player]: PlayerCombatState } = {}
local enemyStatuses: { [Model]: EnemyStatus } = {}
local celestialSpinners: { [Player]: { Halo: BasePart, Torso: BasePart } } = {}
local onEnemyDamagedCallback: ((Player, Model, number, boolean) -> ())? = nil

local PARRY_WINDOW = 0.28
local DODGE_IFRAMES = 0.25
local DODGE_COOLDOWN = 1.05
local STATUS_DECAY_SEC = 8.0

-- Raycast estricto de línea de visión: impide golpear o detectar a través de paredes sólidas,
-- ignorando por completo al NPC, otros NPCs, jugador objetivo, BossArenaZone, CanCollide=false y Transparency==1.
function CombatService.HasLineOfSight(originPos: Vector3, targetPos: Vector3, ignoreInstances: { Instance }?): (boolean, BasePart?)
	local diff = targetPos - originPos
	if diff.Magnitude <= 0.5 then
		return true, nil
	end

	local filterList: { Instance } = {}
	if ignoreInstances then
		for _, inst in ipairs(ignoreInstances) do
			table.insert(filterList, inst)
		end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then
			table.insert(filterList, plr.Character)
		end
	end
	for _, folderName in ipairs({ "Enemies", "InteriorEnemies", "CatacombsEnemies", "CentroHistoricoEnemies", "EliteEnemies" }) do
		local f = Workspace:FindFirstChild(folderName)
		if f then
			table.insert(filterList, f)
		end
	end
	-- Excluir zonas/triggers invisibles conocidos (BossArenaZone, etc.)
	for _, chamberName in ipairs({ "BasilicaInteriorChamber", "CatacombsChamber" }) do
		local ch = Workspace:FindFirstChild(chamberName)
		if ch then
			local bz = ch:FindFirstChild("BossArenaZone")
			if bz then
				table.insert(filterList, bz)
			end
		end
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true

	for _ = 1, 20 do
		params.FilterDescendantsInstances = filterList
		local res = Workspace:Raycast(originPos, diff, params)
		if not res then
			return true, nil
		end
		local hitPart = res.Instance
		if hitPart:IsA("BasePart") then
			local n = hitPart.Name
			if not hitPart.CanCollide
				or hitPart.Transparency >= 0.99
				or n == "BossArenaZone"
				or string.find(n, "NoCollide", 1, true)
				or string.find(n, "Trigger", 1, true)
				or string.find(n, "Spawn", 1, true)
				or string.find(n, "VFX", 1, true)
				or string.find(n, "Zone", 1, true)
			then
				table.insert(filterList, hitPart)
				continue
			end
			return false, hitPart
		end
		return false, nil
	end
	return true, nil
end

local function getState(player: Player): PlayerCombatState
	local st = states[player]
	if not st then
		st = {
			IsBlocking = false,
			BlockStartTime = 0,
			DodgeIframeEnd = 0,
			LastDodgeTime = 0,
			HyperArmorEnd = 0,
			HyperArmorDef = 0,
			ComboCount = 0,
			LastHitTime = 0,
			CelestialActive = false,
			CelestialEndTime = 0,
			CelestialCooldownEnd = 0,
			CelestialType = nil,
			CelestialModeName = nil,
			CelestialSwingHits = 0,
			SolarStrikeCounter = 0,
			LastLeechTime = 0,
		}
		states[player] = st
	end
	return st
end

local function getEnemyStatus(model: Model): EnemyStatus
	local es = enemyStatuses[model]
	if not es then
		es = {
			Bleed = 0,
			LastBleedHit = 0,
			Poise = 0,
			LastPoiseHit = 0,
			BurnDPS = 0,
			BurnEndTime = 0,
			BurnNextTick = 0,
			BurnSource = nil,
			AshDebuffEnd = 0,
		}
		enemyStatuses[model] = es
	end
	return es
end

local function getEquippedWeaponDef(player: Player): WeaponConfig.WeaponDef
	local wId = player:GetAttribute("EquippedWeapon")
	return WeaponConfig.Get(if type(wId) == "string" then wId else "EstoqueColonial")
end

local function getEffectiveEquippedWeaponStats(player: Player, wDef: WeaponConfig.WeaponDef): CombatBalanceConfig.EffectiveWeaponStats
	local tier = tonumber(player:GetAttribute("EquippedWeaponTier")) or 1
	local sub = tonumber(player:GetAttribute("EquippedWeaponSub")) or 0
	return CombatBalanceConfig.ComputeEffectiveWeaponStats(wDef, tier, sub)
end

function CombatService.SetOnEnemyDamaged(cb: (Player, Model, number, boolean) -> ())
	onEnemyDamagedCallback = cb
end

local function createImpactBurst(position: Vector3, colorA: Color3, colorB: Color3, count: number, sizeScale: number?)
	local fxPart = Instance.new("Part")
	fxPart.Name = "SlashImpactFX"
	fxPart.Size = Vector3.new(0.4, 0.4, 0.4)
	fxPart.CFrame = CFrame.new(position)
	fxPart.Anchored = true
	fxPart.CanCollide = false
	fxPart.CanQuery = false
	fxPart.Transparency = 1
	fxPart.Parent = Workspace

	local sc = sizeScale or 1.0
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(colorA, colorB)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55 * sc),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Lifetime = NumberRange.new(0.18, 0.38)
	emitter.Speed = NumberRange.new(12 * sc, 24 * sc)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = 0
	emitter.LightEmission = 0.85
	emitter.Parent = fxPart
	emitter:Emit(count)

	Debris:AddItem(fxPart, 0.6)
end

local function createShockwaveRing(position: Vector3, color: Color3, radius: number)
	local ring = Instance.new("Part")
	ring.Name = "CombatShockwave"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.35, 2.5, 2.5)
	ring.CFrame = CFrame.new(position - Vector3.new(0, 2.2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Color = color
	ring.Material = Enum.Material.Neon
	ring.Transparency = 0.25
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.Parent = Workspace

	TweenService:Create(ring, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.15, radius * 2, radius * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 0.52)
end

-- Aplica regla anti-gris estricta a cada MeshPart/BasePart del arma según WeaponConfig.PartStyles
local function styleWeaponParts(weaponModel: Instance, wDef: WeaponConfig.WeaponDef)
	local defaultStyle = wDef.PartStyles.Blade or { Color = Color3.fromRGB(205, 210, 220), Material = Enum.Material.Metal }
	local parts: { BasePart } = {}
	if weaponModel:IsA("BasePart") then
		table.insert(parts, weaponModel)
	end
	for _, d in ipairs(weaponModel:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end

	for _, p in ipairs(parts) do
		for _, child in ipairs(p:GetChildren()) do
			if child:IsA("SurfaceAppearance") then
				child:Destroy()
			end
		end
		if p:IsA("MeshPart") then
			(p :: MeshPart).TextureID = ""
		end

		local matched: WeaponConfig.PartStyle? = wDef.PartStyles[p.Name]
		if not matched then
			local low = string.lower(p.Name)
			for key, style in pairs(wDef.PartStyles) do
				if string.find(low, string.lower(key), 1, true) then
					matched = style
					break
				end
			end
		end

		local finalStyle = matched or defaultStyle
		p.Color = finalStyle.Color
		p.Material = finalStyle.Material
	end
end

-- Agrega partículas idle y PointLight para armas volcánicas o celestiales
local function attachWeaponIdleVFX(handle: BasePart, wDef: WeaponConfig.WeaponDef)
	local vfxType = wDef.IdleVFX
	if not vfxType or vfxType == "None" then
		return
	end

	local att = Instance.new("Attachment")
	att.Name = "IdleVFXAnchor"
	att.Position = Vector3.new(0, 0, -math.min(3.2, wDef.ScaleStuds * 0.52))
	att.Parent = handle

	if vfxType == "LavaEmbers" then
		local em = Instance.new("ParticleEmitter")
		em.Name = "LavaEmbers"
		em.Color = ColorSequence.new(Color3.fromRGB(255, 105, 25), Color3.fromRGB(40, 28, 28))
		em.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) })
		em.Lifetime = NumberRange.new(0.45, 0.9)
		em.Rate = 16
		em.Speed = NumberRange.new(1.5, 4.0)
		em.SpreadAngle = Vector2.new(35, 35)
		em.LightEmission = 0.85
		em.Parent = att

		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 88, 22)
		pl.Brightness = 1.6
		pl.Range = 11
		pl.Shadows = false
		pl.Parent = att
	elseif vfxType == "GoldenFlames" then
		local em = Instance.new("ParticleEmitter")
		em.Name = "GoldenFlames"
		em.Color = ColorSequence.new(Color3.fromRGB(255, 232, 115), Color3.fromRGB(255, 118, 22))
		em.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.38), NumberSequenceKeypoint.new(1, 0) })
		em.Lifetime = NumberRange.new(0.35, 0.72)
		em.Rate = 26
		em.Speed = NumberRange.new(2.0, 5.5)
		em.SpreadAngle = Vector2.new(32, 32)
		em.LightEmission = 1
		em.Parent = att

		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 198, 72)
		pl.Brightness = 2.2
		pl.Range = 14
		pl.Shadows = false
		pl.Parent = att
	elseif vfxType == "StarDust" then
		local em = Instance.new("ParticleEmitter")
		em.Name = "StarDust"
		em.Color = ColorSequence.new(Color3.fromRGB(140, 228, 255), Color3.fromRGB(255, 240, 175))
		em.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.26), NumberSequenceKeypoint.new(1, 0) })
		em.Lifetime = NumberRange.new(0.5, 1.0)
		em.Rate = 24
		em.Speed = NumberRange.new(1.2, 3.8)
		em.SpreadAngle = Vector2.new(180, 180)
		em.LightEmission = 1
		em.Parent = att

		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(150, 226, 255)
		pl.Brightness = 2.0
		pl.Range = 15
		pl.Shadows = false
		pl.Parent = att
	end
end

-- ============================================================================
-- VISUALES 3D DE MODO CELESTIAL (ALAS + HALO EN LA ESPALDA DEL JUGADOR)
-- ============================================================================
local function clearCelestialBackRig(player: Player)
	celestialSpinners[player] = nil
	local char = player.Character
	if char then
		local old = char:FindFirstChild("CelestialBackRig")
		if old then
			old:Destroy()
		end
	end
end

local function attachCelestialBackRig(player: Player, celestialType: "ArchangelFire" | "ApocalypticStar")
	clearCelestialBackRig(player)
	local char = player.Character
	local torso = char and (char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")) :: BasePart?
	if not char or not torso then
		return
	end

	local rig = Instance.new("Model")
	rig.Name = "CelestialBackRig"

	local isFire = (celestialType == "ArchangelFire")
	local colPrimary = if isFire then Color3.fromRGB(255, 205, 65) else Color3.fromRGB(130, 225, 255)
	local colSecondary = if isFire then Color3.fromRGB(255, 96, 22) else Color3.fromRGB(255, 232, 140)

	local function addWeldedPart(name: string, size: Vector3, relCF: CFrame, col: Color3, mat: Enum.Material, transparency: number, shape: Enum.PartType?): BasePart
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = col
		p.Material = mat
		p.Transparency = transparency
		p.CanCollide = false
		p.CanQuery = false
		p.Massless = true
		p.Anchored = false
		if shape then
			p.Shape = shape
		end
		p.CFrame = torso.CFrame * relCF
		p.Parent = rig

		local w = Instance.new("WeldConstraint")
		w.Part0 = torso
		w.Part1 = p
		w.Parent = p
		return p
	end

	-- 2 Alas celestiales estilizadas (5 plumas luminosas por lado)
	for _, side in ipairs({ -1, 1 }) do
		for i = 1, 5 do
			local len = 4.6 - (i - 1) * 0.62
			local spreadX = side * (1.55 + (i - 1) * 0.45)
			local heightY = 1.65 - (i - 1) * 0.62
			local rotZ = side * math.rad(-26 - (i - 1) * 14)
			local rotY = side * math.rad(22)
			local col = if (i % 2 == 1) then colPrimary else colSecondary
			addWeldedPart(
				string.format("Wing_%d_%d", side, i),
				Vector3.new(len, 0.34, 0.14),
				CFrame.new(spreadX, heightY, 1.05) * CFrame.Angles(0, rotY, rotZ),
				col,
				Enum.Material.Neon,
				0.22,
				nil
			)
		end
	end

	-- Halo celestial (anillo ardiente o estrella giratoria trasera)
	local haloCenter = addWeldedPart(
		"CelestialHalo",
		Vector3.new(0.2, 4.4, 4.4),
		CFrame.new(0, 1.4, 1.45) * CFrame.Angles(0, math.rad(90), 0),
		colPrimary,
		Enum.Material.Neon,
		0.35,
		Enum.PartType.Cylinder
	)

	-- Partículas del aura celestial
	local aura = Instance.new("ParticleEmitter")
	aura.Color = ColorSequence.new(colPrimary, colSecondary)
	aura.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0) })
	aura.Lifetime = NumberRange.new(0.4, 0.85)
	aura.Rate = 34
	aura.Speed = NumberRange.new(2, 6)
	aura.SpreadAngle = Vector2.new(180, 180)
	aura.LightEmission = 1
	aura.Parent = haloCenter

	local pl = Instance.new("PointLight")
	pl.Color = colPrimary
	pl.Brightness = 3.2
	pl.Range = 22
	pl.Shadows = false
	pl.Parent = haloCenter

	rig.Parent = char

	if not isFire then
		-- Para Virgen Apocalíptica: añade rayos estelares al halo trasero
		for k = 0, 5 do
			local ang = k * math.rad(60)
			addWeldedPart(
				"StarRay_" .. tostring(k),
				Vector3.new(0.18, 5.4, 0.18),
				CFrame.new(0, 1.4, 1.52) * CFrame.Angles(0, 0, ang),
				colSecondary,
				Enum.Material.Neon,
				0.18,
				nil
			)
		end
	else
		-- Para San Miguel: halo ardiente bajo los pies
		addWeldedPart(
			"FloorFireHalo",
			Vector3.new(0.15, 7.2, 7.2),
			CFrame.new(0, -2.55, 0) * CFrame.Angles(0, 0, math.rad(90)),
			colSecondary,
			Enum.Material.Neon,
			0.45,
			Enum.PartType.Cylinder
		)
	end

	-- Explosión de luz al activar Modo Celestial
	createShockwaveRing(torso.Position, colPrimary, 13)
	createImpactBurst(torso.Position, colPrimary, colSecondary, 36, 1.5)
end

local function setToolCelestialVisuals(player: Player, enabled: boolean, celestialType: ("ArchangelFire" | "ApocalypticStar")?)
	local char = player.Character
	local backpack = player:FindFirstChildOfClass("Backpack")
	local tool: Instance? = (char and char:FindFirstChild(Config.Sword.ToolName))
		or (backpack and backpack:FindFirstChild(Config.Sword.ToolName))
	if not tool then
		return
	end

	local oldHL = tool:FindFirstChild("CelestialHighlight")
	if not enabled then
		if oldHL then
			oldHL:Destroy()
		end
		return
	end

	local isFire = (celestialType ~= "ApocalypticStar")
	if not oldHL then
		local hl = Instance.new("Highlight")
		hl.Name = "CelestialHighlight"
		hl.FillColor = if isFire then Color3.fromRGB(255, 210, 70) else Color3.fromRGB(130, 225, 255)
		hl.OutlineColor = if isFire then Color3.fromRGB(255, 110, 25) else Color3.fromRGB(255, 240, 175)
		hl.FillTransparency = 0.42
		hl.OutlineTransparency = 0
		hl.Adornee = tool
		hl.Parent = tool
	end
end

local function getCelestialConfig(wDef: WeaponConfig.WeaponDef): { RequiredHits: number, DecaySeconds: number, DurationSeconds: number, CooldownSeconds: number }
	if wDef.HasCelestial12 then
		return WeaponConfig.CELESTIAL_12
	end
	return WeaponConfig.CELESTIAL_30
end

local function broadcastComboState(player: Player, st: PlayerCombatState, justActivated: boolean)
	local wDef = getEquippedWeaponDef(player)
	local celCfg = getCelestialConfig(wDef)
	local now = os.clock()
	Remotes.Get("ComboUpdate"):FireClient(player, {
		Combo = st.ComboCount,
		MaxCombo = celCfg.RequiredHits,
		Show12Counter = true,
		Celestial = st.CelestialActive,
		CelestialModeName = st.CelestialModeName or wDef.CelestialModeName or "MODO CELESTIAL",
		CelestialType = st.CelestialType or wDef.CelestialType or "ArchangelFire",
		CelestialRemaining = if st.CelestialActive then math.max(0, st.CelestialEndTime - now) else 0,
		CooldownRemaining = math.max(0, st.CelestialCooldownEnd - now),
		JustActivated = justActivated,
	})
end

function CombatService.DeactivateCelestial(player: Player, applyCooldown: boolean)
	local st = getState(player)
	if not st.CelestialActive then
		return
	end
	local wDef = getEquippedWeaponDef(player)
	local celCfg = getCelestialConfig(wDef)
	st.CelestialActive = false
	st.CelestialEndTime = 0
	st.CelestialSwingHits = 0
	st.ComboCount = 0
	if applyCooldown then
		st.CelestialCooldownEnd = os.clock() + celCfg.CooldownSeconds
	end
	player:SetAttribute("CelestialActive", false)
	player:SetAttribute("CelestialType", "")
	clearCelestialBackRig(player)
	setToolCelestialVisuals(player, false, nil)
	broadcastComboState(player, st, false)
end

function CombatService.AddComboHit(player: Player, amount: number)
	local st = getState(player)
	local wDef = getEquippedWeaponDef(player)
	local celCfg = getCelestialConfig(wDef)
	local now = os.clock()
	st.LastHitTime = now

	local justActivated = false
	if st.CelestialActive then
		st.ComboCount = celCfg.RequiredHits
	elseif now >= st.CelestialCooldownEnd then
		st.ComboCount = math.min(celCfg.RequiredHits, st.ComboCount + amount)
		if st.ComboCount >= celCfg.RequiredHits then
			st.CelestialActive = true
			st.CelestialEndTime = now + celCfg.DurationSeconds
			st.CelestialType = wDef.CelestialType or "ArchangelFire"
			st.CelestialModeName = wDef.CelestialModeName or "MODO CELESTIAL"
			st.CelestialSwingHits = 0
			justActivated = true
			player:SetAttribute("CelestialActive", true)
			player:SetAttribute("CelestialType", st.CelestialType :: string)
			attachCelestialBackRig(player, st.CelestialType :: ("ArchangelFire" | "ApocalypticStar"))
			setToolCelestialVisuals(player, true, st.CelestialType)
			Remotes.Get("VendorNotify"):FireClient(player, {
				Text = string.format("✦ ¡%s ACTIVADO (%ds)! ✦", tostring(st.CelestialModeName), celCfg.DurationSeconds),
				Success = true,
				Golden = true,
			})
			print(string.format("[CombatService] MODO CELESTIAL ACTIVADO (%d combos) -> %s (%s)", celCfg.RequiredHits, player.Name, tostring(st.CelestialModeName)))
		end
	end

	broadcastComboState(player, st, justActivated)
end

function CombatService.ResetCombo(player: Player)
	local st = getState(player)
	if st.CelestialActive then
		return -- Durante los 12s de Modo Celestial el jugador conserva su transformación
	end
	if st.ComboCount == 0 then
		return
	end
	st.ComboCount = 0
	broadcastComboState(player, st, false)
end

-- ============================================================================
-- PODERES DE MODO CELESTIAL: PROYECTIL DE FUEGO (SAN MIGUEL) Y PILAR ESTELAR (VIRGEN)
-- ============================================================================
local function fireArchangelFireSlash(player: Player, root: BasePart, wDef: WeaponConfig.WeaponDef, baseDamage: number)
	local char = player.Character
	if not char then
		return
	end
	local forward = root.CFrame.LookVector
	local startPos = root.Position + forward * 3.0 + Vector3.new(0, 0.8, 0)

	local wave = Instance.new("Part")
	wave.Name = "ArchangelFireSlash"
	wave.Size = Vector3.new(7.5, 1.4, 1.2)
	wave.CFrame = CFrame.lookAt(startPos, startPos + forward)
	wave.Color = Color3.fromRGB(255, 195, 55)
	wave.Material = Enum.Material.Neon
	wave.Transparency = 0.15
	wave.Anchored = true
	wave.CanCollide = false
	wave.CanQuery = false
	wave.Parent = Workspace

	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 165, 35)
	pl.Brightness = 3
	pl.Range = 18
	pl.Shadows = false
	pl.Parent = wave

	local em = Instance.new("ParticleEmitter")
	em.Color = ColorSequence.new(Color3.fromRGB(255, 225, 95), Color3.fromRGB(255, 78, 18))
	em.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) })
	em.Lifetime = NumberRange.new(0.22, 0.45)
	em.Rate = 55
	em.Speed = NumberRange.new(4, 10)
	em.LightEmission = 1
	em.Parent = wave

	local hitSet: { [Model]: boolean } = {}
	local projDmg = math.max(12, math.floor(baseDamage * 0.65 + 0.5))
	local feedbackRemote = Remotes.Get("CombatFeedback")

	task.spawn(function()
		local speed = 64
		local traveled = 0
		local maxDist = 36
		local lastT = os.clock()
		while wave.Parent and traveled < maxDist do
			local now = os.clock()
			local dt = math.min(0.05, now - lastT)
			lastT = now
			local step = speed * dt
			traveled += step
			wave.CFrame = wave.CFrame + forward * step

			local params = OverlapParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { char, wave }
			local parts = Workspace:GetPartBoundsInBox(wave.CFrame, Vector3.new(8.5, 4.5, 3.0), params)
			for _, p in ipairs(parts) do
				local m = p:FindFirstAncestorOfClass("Model")
				if m and m:GetAttribute("IsEnemy") == true and m:GetAttribute("Invulnerable") ~= true and not hitSet[m] then
					local eh = m:FindFirstChildOfClass("Humanoid")
					local er = m:FindFirstChild("HumanoidRootPart") :: BasePart?
					if eh and er and eh.Health > 0 then
						hitSet[m] = true
						eh:TakeDamage(projDmg)
						createImpactBurst(er.Position + Vector3.new(0, 2, 0), Color3.fromRGB(255, 220, 85), Color3.fromRGB(255, 90, 20), 18, 1.2)
						feedbackRemote:FireClient(player, {
							Position = er.Position + Vector3.new(0, 3.2, 0),
							Damage = projDmg,
							IsCrit = true,
							Label = string.format("🔥 IRA -%d!", projDmg),
							WeaponId = wDef.Id,
						})
						if onEnemyDamagedCallback then
							onEnemyDamagedCallback(player, m, projDmg, true)
						end
					end
				end
			end
			RunService.Heartbeat:Wait()
		end
		if wave.Parent then
			wave:Destroy()
		end
	end)
end

local function summonApocalypticLightPillar(player: Player, centerPos: Vector3, wDef: WeaponConfig.WeaponDef, baseDamage: number)
	local char = player.Character
	if not char then
		return
	end
	local radius = 13.0

	local pillar = Instance.new("Part")
	pillar.Name = "ApocalypticLightPillar"
	pillar.Shape = Enum.PartType.Cylinder
	pillar.Size = Vector3.new(44, radius * 1.15, radius * 1.15)
	pillar.CFrame = CFrame.new(centerPos + Vector3.new(0, 20, 0)) * CFrame.Angles(0, 0, math.rad(90))
	pillar.Color = Color3.fromRGB(145, 232, 255)
	pillar.Material = Enum.Material.Neon
	pillar.Transparency = 0.22
	pillar.Anchored = true
	pillar.CanCollide = false
	pillar.CanQuery = false
	pillar.Parent = Workspace

	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(155, 230, 255)
	pl.Brightness = 4.5
	pl.Range = 28
	pl.Shadows = false
	pl.Parent = pillar

	createShockwaveRing(centerPos, Color3.fromRGB(145, 230, 255), radius)
	createImpactBurst(centerPos + Vector3.new(0, 2, 0), Color3.fromRGB(150, 232, 255), Color3.fromRGB(255, 238, 165), 34, 1.6)

	TweenService:Create(pillar, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(44, radius * 2.1, radius * 2.1),
		Transparency = 1,
	}):Play()
	Debris:AddItem(pillar, 0.72)

	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	local parts = Workspace:GetPartBoundsInRadius(centerPos, radius, params)
	local hitSet: { [Model]: boolean } = {}
	local pillarDmg = math.max(18, math.floor(baseDamage * 0.90 + 0.5))
	local feedbackRemote = Remotes.Get("CombatFeedback")

	for _, p in ipairs(parts) do
		local m = p:FindFirstAncestorOfClass("Model")
		if m and m:GetAttribute("IsEnemy") == true and m:GetAttribute("Invulnerable") ~= true and not hitSet[m] then
			local eh = m:FindFirstChildOfClass("Humanoid")
			local er = m:FindFirstChild("HumanoidRootPart") :: BasePart?
			if eh and er and eh.Health > 0 then
				hitSet[m] = true
				eh:TakeDamage(pillarDmg)
				local away = (er.Position - centerPos) * Vector3.new(1, 0, 1)
				away = if away.Magnitude > 0.05 then away.Unit else Vector3.new(0, 0, 1)
				er.AssemblyLinearVelocity = away * 38 + Vector3.new(0, 16, 0)
				feedbackRemote:FireClient(player, {
					Position = er.Position + Vector3.new(0, 3.6, 0),
					Damage = pillarDmg,
					IsCrit = true,
					Label = string.format("✦ PILAR -%d!", pillarDmg),
					WeaponId = wDef.Id,
				})
				if onEnemyDamagedCallback then
					onEnemyDamagedCallback(player, m, pillarDmg, true)
				end
			end
		end
	end
end

-- ============================================================================
-- RESOLUCIÓN DE GOLPE ENTRANTE (LOS ANTI-PAREDES, I-FRAMES, PARRY, IMBLOQUEABLE, BLOQUEO, DEFENSA)
-- ============================================================================
function CombatService.ResolveIncomingEnemyHit(player: Player, demonModel: Model, rawDamage: number, isUnblockable: boolean?): boolean
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not char or not hum or not root or hum.Health <= 0 then
		return false
	end

	-- Inmunidad total a daño enemigo dentro de Zonas Seguras (incluyendo SafeZone_Anciano)
	if Config.IsInSafeZone(root.Position) then
		return false
	end

	-- Comandos de desarrollador (/dios o /noagro): inmunidad total al daño de enemigos y jefes
	if player:GetAttribute("DevGodMode") == true or char:GetAttribute("DevGodMode") == true then
		hum.Health = hum.MaxHealth
		return false
	end
	if player:GetAttribute("DevNoAggro") == true or char:GetAttribute("DevNoAggro") == true then
		if player:GetAttribute("DevForceBossAggro") ~= true then
			return false
		end
	end

	-- 0. Verificación obligatoria de línea de visión (PROHIBIDO pegar a través de muros o rejas cerradas)
	local dRoot = demonModel and demonModel:FindFirstChild("HumanoidRootPart") :: BasePart?
	if dRoot then
		local losOrigin = dRoot.Position + Vector3.new(0, 1.5, 0)
		local losTarget = root.Position + Vector3.new(0, 1.5, 0)
		local hasLOS, blocker = CombatService.HasLineOfSight(losOrigin, losTarget, { demonModel, char })
		if not hasLOS then
			warn(string.format("[CombatDiag] Ataque de %s cancelado — Bloqueado por: %s", demonModel.Name, blocker and blocker:GetFullName() or "Obstáculo"))
			return false
		end
	end

	local st = getState(player)
	local now = os.clock()

	-- 1. Invulnerabilidad de Esquive (0.25s i-frames — esquiva incluso ataques rojos imbloqueables)
	if now < st.DodgeIframeEnd then
		Remotes.Get("CombatFeedback"):FireClient(player, {
			Position = root.Position + Vector3.new(0, 3.0, 0),
			Damage = 0,
			IsCrit = false,
			Label = "ESQUIVADO!",
		})
		return false
	end

	local eqArmor = player:GetAttribute("EquippedArmor")
	local eqShield = player:GetAttribute("EquippedShield")
	local parryWindow = PARRY_WINDOW
	local blockReduction = 0.70
	if eqShield == "EgidaBasilica" then
		parryWindow = 0.35
		blockReduction = 0.85
	elseif eqShield == "EscudoBronceAndino" then
		parryWindow = 0.30
		blockReduction = 0.78
	end
	if eqArmor == "Armor_08_ConquistadorReal" then
		parryWindow += 0.05
	end

	-- 2. Bloqueo Perfecto / Parry (ventana en ataques bloqueables) -> 0% daño + 1.2s Stun (o postura en Jefes) + cancela endlag
	if not isUnblockable and st.IsBlocking and (now - st.BlockStartTime) <= parryWindow then
		local isBossLike = (demonModel:GetAttribute("StunImmuneBasic") == true or demonModel:GetAttribute("IsBoss") == true or demonModel:GetAttribute("IsMiniBoss") == true)
		if isBossLike then
			-- IA Adaptativa anti-cheese: contabilizar Parrys consecutivos e inmunidad a stun-lock (6s)
			local consec = (tonumber(demonModel:GetAttribute("ConsecutiveParries")) or 0) + 1
			demonModel:SetAttribute("ConsecutiveParries", consec)
			local immuneUntil = tonumber(demonModel:GetAttribute("StunImmuneUntil")) or 0
			local curPosture = tonumber(demonModel:GetAttribute("BossPosture")) or 100
			local nextPosture = curPosture - 35
			if nextPosture <= 0 then
				demonModel:SetAttribute("BossPosture", 100)
				if now >= immuneUntil then
					demonModel:SetAttribute("StunUntil", now + 0.85)
					demonModel:SetAttribute("StunImmuneUntil", now + 6.0)
					ProceduralAnimator.TriggerParryStun(demonModel, 0.85)
				end
			else
				demonModel:SetAttribute("BossPosture", nextPosture)
			end
		else
			demonModel:SetAttribute("StunUntil", now + 1.2)
			ProceduralAnimator.TriggerParryStun(demonModel, 1.2)
		end

		-- Cancelar endlag del jugador en servidor para contraataque instantáneo
		lastAttackTime[player] = 0
		local demonHum = demonModel:FindFirstChildOfClass("Humanoid")
		local demonRoot = demonModel:FindFirstChild("HumanoidRootPart") :: BasePart?

		local wDef = getEquippedWeaponDef(player)
		local effW = getEffectiveEquippedWeaponStats(player, wDef)
		local riposteDmg = math.floor(effW.Damage * 1.45 + 0.5)
		if eqArmor == "Armor_08_ConquistadorReal" then
			riposteDmg = math.floor(riposteDmg * 1.15 + 0.5)
			if ProgressionService.RestoreStamina then
				ProgressionService.RestoreStamina(player, 18)
			end
		end
		if st.CelestialActive then
			riposteDmg = math.floor(riposteDmg * 1.25 + 0.5)
		end

		if demonHum and demonRoot and demonHum.Health > 0 then
			demonHum:TakeDamage(riposteDmg)
			CombatService.AddComboHit(player, 2) -- Parry perfecto otorga +2 carga hacia Modo Celestial
			if not isBossLike then
				local pushDir = (demonRoot.Position - root.Position) * Vector3.new(1, 0, 1)
				pushDir = if pushDir.Magnitude > 0.01 then pushDir.Unit else root.CFrame.LookVector
				demonRoot.AssemblyLinearVelocity = pushDir * (Config.Sword.KnockbackSpeed * 1.25) + Vector3.new(0, 10, 0)
			end

			local hl = Instance.new("Highlight")
			hl.FillColor = Color3.fromRGB(255, 225, 85)
			hl.OutlineColor = Color3.fromRGB(255, 255, 255)
			hl.FillTransparency = 0.25
			hl.Adornee = demonModel
			hl.Parent = demonModel
			Debris:AddItem(hl, 0.9)

			createImpactBurst(demonRoot.Position + Vector3.new(0, 2.0, 0), Color3.fromRGB(255, 235, 110), Color3.fromRGB(115, 232, 255), 26, 1.15)

			if onEnemyDamagedCallback then
				onEnemyDamagedCallback(player, demonModel, riposteDmg, true)
			end
		end

		CombatService.AddComboHit(player, 2)
		task.spawn(function()
			local okQ, QuestService = pcall(function()
				return require(script.Parent:WaitForChild("Services"):WaitForChild("QuestService"))
			end)
			if okQ and QuestService and QuestService.OnParrySuccess then
				QuestService.OnParrySuccess(player)
			end
		end)
		Remotes.Get("ParrySuccess"):FireClient(player, {
			Position = root.Position + Vector3.new(0, 3.2, 0),
			Damage = riposteDmg,
		})
		return false
	end

	-- Pipeline centralizado de daño entrante: varianza 0.92..1.08 + defensa tope 55% + HyperArmor + Maldición del Abismo
	local defReduction = ProgressionService.GetDefenseReduction(player)
	local hasHyperArmor = (now < st.HyperArmorEnd and st.HyperArmorDef > 0)
	local extraHA = if hasHyperArmor then st.HyperArmorDef else 0
	local effectiveDamage = CombatBalanceConfig.ComputeIncomingPlayerDamage(rawDamage, defReduction, extraHA)
	local curseStacks = math.max(0, math.floor(tonumber(player:GetAttribute("AbyssCurseStacks")) or 0))
	if curseStacks > 0 then
		effectiveDamage = math.floor(effectiveDamage * (1.0 + 0.10 * curseStacks) + 0.5)
	end
	local spearDebuffEnd = tonumber(player:GetAttribute("IwiaSpearDebuffEnd")) or 0
	if now < spearDebuffEnd then
		effectiveDamage = math.floor(effectiveDamage * 1.15 + 0.5)
	end

	-- 3. Bloqueo normal (solo funciona contra ataques bloqueables; los rojos pesados rompen guardia)
	if st.IsBlocking and not isUnblockable then
		local reduced = math.max(1, math.floor(effectiveDamage * (1 - blockReduction) + 0.5))
		hum:TakeDamage(reduced)
		createImpactBurst(root.Position + root.CFrame.LookVector * 2.0, Color3.fromRGB(180, 220, 255), Color3.fromRGB(255, 255, 255), 10, 0.8)
		Remotes.Get("CombatFeedback"):FireClient(player, {
			Position = root.Position + Vector3.new(0, 3.0, 0),
			Damage = reduced,
			IsCrit = false,
			Label = string.format("BLOQUEADO -%d", reduced),
		})
		return hum.Health <= 0
	elseif st.IsBlocking and isUnblockable then
		st.IsBlocking = false
		Remotes.Get("CombatFeedback"):FireClient(player, {
			Position = root.Position + Vector3.new(0, 3.2, 0),
			Damage = effectiveDamage,
			IsCrit = false,
			Label = string.format("¡IMBLOQUEABLE! -%d", effectiveDamage),
		})
	end

	-- 4. Golpe recibido (HyperArmor no rompe el combo; Imbloqueable rompe guardia)
	if unblockable == true and st.IsBlocking then
		st.IsBlocking = false
		createImpactBurst(root.Position + Vector3.new(0, 1.5, 0), Color3.fromRGB(255, 45, 35), Color3.fromRGB(255, 165, 45), 20, 1.0)
		Remotes.Get("CombatFeedback"):FireClient(player, {
			Position = root.Position + Vector3.new(0, 3.2, 0),
			Damage = effectiveDamage,
			IsCrit = true,
			Label = string.format("¡GUARDIA ROTA! -%d", effectiveDamage),
		})
	elseif unblockable == true then
		Remotes.Get("CombatFeedback"):FireClient(player, {
			Position = root.Position + Vector3.new(0, 3.0, 0),
			Damage = effectiveDamage,
			IsCrit = true,
			Label = string.format("¡IMBLOQUEABLE! -%d", effectiveDamage),
		})
	end
	if not hasHyperArmor then
		-- No borrar toda la barra a 0 por 1 roce: solo penalizar -2 golpes mientras carga Modo Celestial
		if not st.CelestialActive and st.ComboCount > 0 then
			st.ComboCount = math.max(0, st.ComboCount - 2)
			broadcastComboState(player, st, false)
		end
	elseif not unblockable then
		Remotes.Get("CombatFeedback"):FireClient(player, {
			Position = root.Position + Vector3.new(0, 3.0, 0),
			Damage = effectiveDamage,
			IsCrit = false,
			Label = string.format("HYPERARMOR -%d", effectiveDamage),
		})
	end
	hum:TakeDamage(effectiveDamage)
	return hum.Health <= 0
end

local curseTokens: { [Player]: number } = {}

-- Maldición del Abismo acumulable (hasta 5 cargas, 12 s):
--   Cada carga: +10% daño recibido, -7% WalkSpeed y -10% regeneración de Stamina.
--   Al llegar a 5 cargas detona "¡JUICIO DEL ABISMO!" (daño extra + rompe guardia).
function CombatService.ApplyAbyssCurse(player: Player, addStacks: number, burstDamage: number?)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not char or not hum or not root or hum.Health <= 0 then
		return
	end
	if Config.IsInSafeZone(root.Position) or player:GetAttribute("DevGodMode") == true or char:GetAttribute("DevGodMode") == true then
		return
	end

	local st = getState(player)
	if os.clock() < st.DodgeIframeEnd then
		return
	end

	local prev = math.max(0, math.floor(tonumber(player:GetAttribute("AbyssCurseStacks")) or 0))
	local nextStacks = math.clamp(prev + math.max(1, math.floor(addStacks)), 1, 5)
	local triggeredJudgment = (nextStacks >= 5)

	if triggeredJudgment then
		st.IsBlocking = false
		local jDmg = math.max(25, math.floor(burstDamage or 48))
		hum:TakeDamage(jDmg)
		createImpactBurst(root.Position + Vector3.new(0, 1.5, 0), Color3.fromRGB(165, 18, 28), Color3.fromRGB(25, 12, 18), 26, 1.25)
		Remotes.Get("CombatFeedback"):FireClient(player, {
			Position = root.Position + Vector3.new(0, 3.6, 0),
			Damage = jDmg,
			IsCrit = true,
			Label = string.format("¡JUICIO DEL ABISMO! -%d", jDmg),
		})
		nextStacks = 2
	else
		Remotes.Get("CombatFeedback"):FireClient(player, {
			Position = root.Position + Vector3.new(0, 3.4, 0),
			Damage = 0,
			IsCrit = true,
			Label = string.format("MALDICIÓN ×%d (+%d%% Daño)", nextStacks, nextStacks * 10),
		})
	end

	local speedMult = math.max(0.60, 1.0 - 0.07 * nextStacks)
	player:SetAttribute("AbyssCurseStacks", nextStacks)
	player:SetAttribute("AbyssCurseSpeedMult", speedMult)

	-- Aplicar ralentización inmediata manteniendo la velocidad base del arma
	local baseMult = tonumber(player:GetAttribute("WeaponWalkSpeedMult")) or 1.0
	if hum.WalkSpeed > 0 then
		hum.WalkSpeed = math.max(8, 16 * baseMult * speedMult)
	end

	-- Aura oscura de ceniza en el jugador afectado
	local ash = root:FindFirstChild("AbyssCurseAsh") :: ParticleEmitter?
	if not ash then
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "AbyssCurseAsh"
		pe.Color = ColorSequence.new(Color3.fromRGB(48, 14, 18), Color3.fromRGB(190, 36, 28))
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) })
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		pe.Lifetime = NumberRange.new(0.45, 0.85)
		pe.Speed = NumberRange.new(1.5, 3.5)
		pe.Parent = root
		ash = pe
	end
	if ash then
		ash.Rate = 8 + nextStacks * 7
		ash.Enabled = true
	end

	local token = (curseTokens[player] or 0) + 1
	curseTokens[player] = token
	task.delay(12.0, function()
		if curseTokens[player] ~= token then
			return
		end
		player:SetAttribute("AbyssCurseStacks", 0)
		player:SetAttribute("AbyssCurseSpeedMult", 1.0)
		if ash and ash.Parent then
			ash.Enabled = false
		end
		local curChar = player.Character
		local curHum = curChar and curChar:FindFirstChildOfClass("Humanoid")
		if curHum and curHum.Health > 0 then
			local wMult = tonumber(player:GetAttribute("WeaponWalkSpeedMult")) or 1.0
			curHum.WalkSpeed = 16 * wMult
		end
	end)
end

-- ============================================================================
-- CONSTRUCCIÓN Y EQUIPADO DEL TOOL DE ARMA (10 ARMAS REALES + ANTI-GRIS + TRAIL)
-- ============================================================================
function CombatService.GiveHunterSword(player: Player, forceRebuild: boolean?)
	local backpack = player:FindFirstChildOfClass("Backpack")
	local char = player.Character
	if not backpack or not char then
		return
	end

	local existingInChar = char:FindFirstChild(Config.Sword.ToolName)
	local existingInPack = backpack:FindFirstChild(Config.Sword.ToolName)
	local wasEquipped = (existingInChar ~= nil)

	if not forceRebuild and (existingInChar or existingInPack) then
		return
	end
	if existingInChar then
		existingInChar:Destroy()
	end
	if existingInPack then
		existingInPack:Destroy()
	end

	local wDef = getEquippedWeaponDef(player)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local weaponsFolder = assets and assets:FindFirstChild("Weapons")
	local weaponTemplate = (weaponsFolder and weaponsFolder:FindFirstChild(wDef.Id))
		or (weaponsFolder and weaponsFolder:FindFirstChild("HunterSword"))

	local tool = Instance.new("Tool")
	tool.Name = Config.Sword.ToolName
	tool.ToolTip = wDef.DisplayName
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	tool.GripPos = Vector3.new(0, 0, 0)
	tool.GripForward = Vector3.new(0, 0, -1)
	tool.GripUp = Vector3.new(0, 1, 0)
	tool.GripRight = Vector3.new(1, 0, 0)
	tool:SetAttribute("WeaponId", wDef.Id)
	tool:SetAttribute("WeaponClass", wDef.WeaponClass)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.25, 1.0, 0.25)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.Massless = true
	handle.Anchored = false
	handle.Parent = tool

	local bladeLength = wDef.ScaleStuds
	if weaponTemplate then
		local weaponClone = weaponTemplate:Clone()
		weaponClone.Name = wDef.Id .. "_Mesh"
		weaponClone.Parent = tool

		styleWeaponParts(weaponClone, wDef)

		if weaponClone:IsA("Model") then
			local _, sSize = weaponClone:GetBoundingBox()
			local maxDim = math.max(sSize.X, sSize.Y, sSize.Z)
			if maxDim > 0.05 then
				weaponClone:ScaleTo(bladeLength / maxDim)
			end
		elseif weaponClone:IsA("BasePart") then
			local maxDim = math.max(weaponClone.Size.X, weaponClone.Size.Y, weaponClone.Size.Z)
			if maxDim > 0.05 then
				weaponClone.Size = weaponClone.Size * (bladeLength / maxDim)
			end
		end

		-- Alineación R15: nuestras armas en Blender apuntan hacia +Y/+Z; rotamos -90° en X para proyectar la hoja hacia adelante (-Z del Handle)
		local offsetZ = if wDef.WeaponClass == "Spear" then -1.1 else -0.35
		local alignCF = handle.CFrame * CFrame.new(0, 0, offsetZ) * CFrame.Angles(math.rad(-90), 0, 0)
		if weaponClone:IsA("Model") then
			weaponClone:PivotTo(alignCF)
		elseif weaponClone:IsA("BasePart") then
			weaponClone.CFrame = alignCF
		end

		local allParts: { BasePart } = {}
		if weaponClone:IsA("BasePart") then
			table.insert(allParts, weaponClone)
		end
		for _, desc in ipairs(weaponClone:GetDescendants()) do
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
	else
		-- Respaldo procedural estilizado en caso de probar antes de importar el FBX
		local blade = Instance.new("Part")
		blade.Name = "Blade"
		blade.Size = Vector3.new(0.18, 0.35, bladeLength * 0.78)
		blade.Color = wDef.PartStyles.Blade.Color
		blade.Material = wDef.PartStyles.Blade.Material
		blade.CanCollide = false
		blade.CanQuery = false
		blade.Massless = true
		blade.CFrame = handle.CFrame * CFrame.new(0, 0, -bladeLength * 0.44)
		blade.Parent = tool
		local wb = Instance.new("WeldConstraint")
		wb.Part0 = handle
		wb.Part1 = blade
		wb.Parent = handle
	end

	-- Attachments TrailStart (base real de la hoja) y TrailEnd (punta real de la hoja, 3.8 a 5.2 studs)
	local trailParent: BasePart = handle
	local startPos = Vector3.new(0, 0, -0.8)
	local endPos = Vector3.new(0, 0, -math.clamp(bladeLength * 0.85, 3.8, 5.2))

	local bladePart = tool:FindFirstChild("Blade", true)
	if bladePart and bladePart:IsA("BasePart") then
		trailParent = bladePart
		local sz = bladePart.Size
		local span = math.clamp(math.max(sz.X, sz.Y, sz.Z), 3.6, 5.4)
		local half = span * 0.5
		if sz.Y >= sz.X and sz.Y >= sz.Z then
			startPos = Vector3.new(0, -half, 0)
			endPos = Vector3.new(0, half, 0)
		elseif sz.Z >= sz.X and sz.Z >= sz.Y then
			startPos = Vector3.new(0, 0, half)
			endPos = Vector3.new(0, 0, -half)
		else
			startPos = Vector3.new(-half, 0, 0)
			endPos = Vector3.new(half, 0, 0)
		end
	end

	local attStart = Instance.new("Attachment")
	attStart.Name = "TrailStart"
	attStart.Position = startPos
	attStart.Parent = trailParent

	local attEnd = Instance.new("Attachment")
	attEnd.Name = "TrailEnd"
	attEnd.Position = endPos
	attEnd.Parent = trailParent

	-- Estela principal personalizada por arma (MinLength 0.05, Lifetime 0.28, FaceCamera true, LightEmission >= 0.6)
	local trail = Instance.new("Trail")
	trail.Name = "SlashTrail"
	trail.Attachment0 = attStart
	trail.Attachment1 = attEnd
	trail.Lifetime = math.max(0.28, wDef.Trail.Lifetime)
	trail.MinLength = 0.05
	trail.FaceCamera = true
	trail.LightEmission = math.max(0.6, wDef.Trail.LightEmission)
	trail.Color = ColorSequence.new(wDef.Trail.ColorA, wDef.Trail.ColorB)
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.0),
		NumberSequenceKeypoint.new(1, 0.0),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(0.65, 0.50),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	trail.Enabled = false
	trail.Parent = trailParent

	-- Segunda capa de estela para Modo Celestial (doble capa luminosa)
	local celTrail = Instance.new("Trail")
	celTrail.Name = "CelestialTrail"
	celTrail.Attachment0 = attStart
	celTrail.Attachment1 = attEnd
	celTrail.Lifetime = 0.36
	celTrail.MinLength = 0.05
	celTrail.FaceCamera = true
	celTrail.LightEmission = 1.0
	celTrail.Color = ColorSequence.new(
		if wDef.CelestialType == "ApocalypticStar" then Color3.fromRGB(130, 228, 255) else Color3.fromRGB(255, 225, 85),
		Color3.fromRGB(255, 255, 255)
	)
	celTrail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.35),
		NumberSequenceKeypoint.new(1, 0.0),
	})
	celTrail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	celTrail.Enabled = false
	celTrail.Parent = trailParent

	attachWeaponIdleVFX(handle, wDef)

	-- Brillo/partículas sutiles doradas en la hoja al alcanzar Maestría 5.0
	local wTier = tonumber(player:GetAttribute("EquippedWeaponTier")) or 1
	if wTier >= 5 then
		local mPe = Instance.new("ParticleEmitter")
		mPe.Name = "Mastery50GoldVFX"
		mPe.Color = ColorSequence.new(Color3.fromRGB(255, 232, 128), Color3.fromRGB(245, 178, 42))
		mPe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.14), NumberSequenceKeypoint.new(1, 0) })
		mPe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
		mPe.Lifetime = NumberRange.new(0.45, 0.85)
		mPe.Rate = 7
		mPe.Speed = NumberRange.new(0.4, 1.1)
		mPe.SpreadAngle = Vector2.new(35, 35)
		mPe.LightEmission = 0.85
		mPe.Parent = trailParent
	end

	tool.Parent = backpack
	if wasEquipped or forceRebuild ~= false then
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			hum:EquipTool(tool)
		end
	end
end

function CombatService.ApplyEquippedLoadout(player: Player)
	local wDef = getEquippedWeaponDef(player)
	local armorIdAttr = player:GetAttribute("EquippedArmor")
	local armorId = if type(armorIdAttr) == "string" and armorIdAttr ~= "" then armorIdAttr else "PeregrinoParamo"

	-- Sincronizar atributos de combate al cliente
	player:SetAttribute("EquippedWeapon", wDef.Id)
	player:SetAttribute("WeaponClass", wDef.WeaponClass)
	player:SetAttribute("WeaponWalkSpeedMult", 1 + (wDef.CombatWalkSpeedBonus or 0))

	-- Refrescar barra de combo (12 para las 2 Celestiales, 30 para todas las demás armas)
	local st = getState(player)
	broadcastComboState(player, st, false)

	-- Reconstruir el Tool 3D con el modelo, colores anti-gris, trail y VFX exactos del arma equipada
	CombatService.GiveHunterSword(player, true)

	-- Aplicar armadura real 3D articulada en R15 + todas sus subestadísticas de ArmorCatalog (preservando bonus de Forja 1.0 -> 5.0)
	local okArm, ArmorService = pcall(function()
		return require(script.Parent:WaitForChild("Services"):WaitForChild("ArmorService"))
	end)
	local hpBonusAttr = player:GetAttribute("ArmorMaxHPBonus")
	local defBonusAttr = player:GetAttribute("ArmorDefenseBonus")
	local hpOverride = if type(hpBonusAttr) == "number" then hpBonusAttr else nil
	local defOverride = if type(defBonusAttr) == "number" then defBonusAttr else nil
	if okArm and ArmorService and ArmorService.RefreshEquippedVisualAndStats then
		ArmorService.RefreshEquippedVisualAndStats(player, armorId, hpOverride, defOverride)
	else
		ProgressionService.RefreshCharacterStats(player, false)
	end
end

-- ============================================================================
-- EJECUCIÓN DE ATAQUE CON TODAS LAS SUBESTADÍSTICAS SOULS/BLOODBORNE
-- ============================================================================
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

	local wDef = getEquippedWeaponDef(player)
	local effW = getEffectiveEquippedWeaponStats(player, wDef)
	local maxSteps = 4
	local comboStep = 1
	if type(rawComboStep) == "number" then
		comboStep = math.clamp(math.floor(rawComboStep), 1, maxSteps)
	end

	local effectiveSpeed = effW.AttackSpeed
	if st.CelestialActive and st.CelestialType == "ApocalypticStar" then
		effectiveSpeed *= 1.25 -- +25% velocidad de ataque en Ascensión Apocalíptica
	end

	local minCooldown = math.max(0.18, 0.36 / effectiveSpeed)
	local now = os.clock()
	if now - (lastAttackTime[player] or 0) < (minCooldown * 0.78) then
		return
	end

	local staminaCost = math.max(3, math.floor(8 * (wDef.StaminaCostMult or 1.0) + 0.5))
	if not ProgressionService.ConsumeStamina(player, staminaCost) then
		return
	end
	lastAttackTime[player] = now

	-- Replicar swing a todos los clientes (otros jugadores ven la animación R15 + SlashVFX + Trail)
	Remotes.Get("WeaponSwing"):FireAllClients({
		Player = player,
		WeaponId = wDef.Id,
		WeaponClass = wDef.WeaponClass,
		Step = comboStep,
		AttackSpeed = effectiveSpeed,
		Celestial = st.CelestialActive,
	})

	local isFinisher = (comboStep >= maxSteps)

	-- HyperArmor durante el swing de armas colosales (Espadón del Inquisidor +15% Def)
	if wDef.HyperArmorDef and wDef.HyperArmorDef > 0 then
		st.HyperArmorDef = wDef.HyperArmorDef
		st.HyperArmorEnd = now + (0.48 / effectiveSpeed)
	end

	-- Activar estela durante la ventana real de ataque (doble capa en Modo Celestial)
	local trail = tool:FindFirstChild("SlashTrail", true) :: Trail?
	local celTrail = tool:FindFirstChild("CelestialTrail", true) :: Trail?
	local trailDuration = math.clamp((isFinisher and 0.34 or 0.24) / effectiveSpeed, 0.16, 0.44)
	if trail then
		trail.Enabled = true
		task.delay(trailDuration, function()
			if trail and trail.Parent then
				trail.Enabled = false
			end
		end)
	end
	if celTrail and st.CelestialActive then
		celTrail.Enabled = true
		task.delay(trailDuration + 0.04, function()
			if celTrail and celTrail.Parent then
				celTrail.Enabled = false
			end
		end)
	end

	-- Proyectil de San Miguel cada 3er golpe en Modo Celestial ("Ira del Arcángel")
	if st.CelestialActive and st.CelestialType == "ArchangelFire" then
		st.CelestialSwingHits += 1
		if st.CelestialSwingHits % 3 == 0 then
			fireArchangelFireSlash(player, root, wDef, wDef.Damage * 1.25)
		end
	end

	-- Pilar de Luz AoE de Virgen Apocalíptica en el último golpe del combo en Modo Celestial
	if st.CelestialActive and st.CelestialType == "ApocalypticStar" and isFinisher then
		local pillarPos = root.Position + root.CFrame.LookVector * 8.5
		summonApocalypticLightPillar(player, pillarPos, wDef, wDef.Damage)
	end

	-- Hitbox adaptada por Alcance (+10% Lanza) y Cono Amplio (Espadón Inquisidor)
	local rangeMult = 1.0 + (wDef.RangeBonus or 0)
	local baseReach = if wDef.WeaponClass == "Spear" then 7.2 elseif wDef.WeaponClass == "Heavy" then 6.2 else 5.2
	local forwardOffset = (baseReach * 0.56) * rangeMult
	local width = if wDef.WideConeHitbox then 10.5 elseif wDef.WeaponClass == "Heavy" then 8.2 elseif wDef.WeaponClass == "Rapier" then 4.8 else 6.6
	local depth = baseReach * rangeMult
	if isFinisher then
		width += 1.4
		depth += 1.2
	end

	local boxCF = root.CFrame * CFrame.new(0, 0, -forwardOffset)
	local boxSize = Vector3.new(width, 6.2, depth)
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

				-- Postura de Parry del Mímico Oscuro (Réquiem del Ocaso)
				local mimicParry = enemyModel:GetAttribute("MimicParryUntil")
				if type(mimicParry) == "number" and now < mimicParry then
					enemyModel:SetAttribute("MimicParryUntil", 0)
					local counterDmg = math.max(24, math.floor((tonumber(enemyModel:GetAttribute("MimicDamage")) or 45) * 1.15))
					feedbackRemote:FireClient(player, { Kind = "GuardBreak", Message = "¡PARRY DEL MÍMICO!" })
					Remotes.Get("EnemyVFX"):FireAllClients({
						Kind = "ParryFlash",
						Position = enemyRoot.Position + Vector3.new(0, 1.5, 0),
						Theme = "MiniBoss",
					})
					CombatService.ResolveIncomingEnemyHit(player, enemyModel, counterDmg, true)
					local push = (root.Position - enemyRoot.Position) * Vector3.new(1, 0, 1)
					local pDir = if push.Magnitude > 0.1 then push.Unit else -root.CFrame.LookVector
					root.AssemblyLinearVelocity = pDir * 30 + Vector3.new(0, 10, 0)
					continue
				end

				local eStatus = getEnemyStatus(enemyModel)

				local critChance = effW.CritChance
				local isCrit = math.random() <= critChance
				local dmgFloat = effW.Damage * (if isCrit then effW.CritMultiplier else 1.0)
				if isFinisher then
					dmgFloat *= 1.30
				end

				-- Modo Celestial San Miguel (+25% daño)
				if st.CelestialActive and st.CelestialType == "ArchangelFire" then
					dmgFloat *= 1.25
				end

				-- Substat: Perforación de armadura (+15% Virgen Apocalíptica)
				if wDef.ArmorPenetration and wDef.ArmorPenetration > 0 then
					dmgFloat *= (1 + wDef.ArmorPenetration)
				end

				-- Substat: +15% Daño a Jefes y Minijefes (Acero de las Catacumbas)
				local isBossTarget = (enemyModel:GetAttribute("IsBoss") == true or enemyModel:GetAttribute("IsMiniBoss") == true)
				if isBossTarget and wDef.BossDamageMult and wDef.BossDamageMult > 1.0 then
					dmgFloat *= wDef.BossDamageMult
				end

				-- Substat: Daño elemental de fuego (Tumi +15%)
				if wDef.FireDamageBonus and wDef.FireDamageBonus > 0 then
					dmgFloat *= (1 + wDef.FireDamageBonus)
				end

				-- Pasiva "Ceniza del Pacto" (-10% Def en enemigo durante 4s -> +10% daño recibido)
				if now < eStatus.AshDebuffEnd then
					dmgFloat *= 1.10
				end

				-- Modo Protección de la Anaconda de Iwia (-22% daño recibido mientras la protege)
				if enemyModel:GetAttribute("IwiaGuardActive") == true then
					dmgFloat *= 0.78
				end
				if wDef.AshDebuffDef and wDef.AshDebuffDef > 0 then
					eStatus.AshDebuffEnd = now + 4.0
					createImpactBurst(enemyRoot.Position + Vector3.new(0, 1.8, 0), Color3.fromRGB(45, 38, 42), Color3.fromRGB(255, 85, 22), 10, 0.95)
				end

				-- Buffs de pociones, habilidad R y mejoras de herrero
				local furyEnd = player:GetAttribute("FuryBuffEnd")
				local andeanEnd = player:GetAttribute("AndeanFuryEnd")
				if (type(furyEnd) == "number" and now < furyEnd) or (type(andeanEnd) == "number" and now < andeanEnd) then
					dmgFloat *= 1.25
				end
				local volcEnd = player:GetAttribute("VolcanoFuryEnd")
				if type(volcEnd) == "number" and now < volcEnd then
					local vMult = tonumber(player:GetAttribute("VolcanoFuryMult")) or 1.35
					dmgFloat *= vMult
					createImpactBurst(enemyRoot.Position + Vector3.new(0, 2.0, 0), Color3.fromRGB(255, 115, 25), Color3.fromRGB(255, 215, 70), 12, 1.0)
				end
				local permBonus = player:GetAttribute("WeaponDamageMult")
				if type(permBonus) == "number" and permBonus > 1.0 then
					dmgFloat *= permBonus
				end

				local eqArmor = player:GetAttribute("EquippedArmor")
				if eqArmor == "Armor_09_SincretismoDemoniaco" and humanoid.MaxHealth > 0 and (humanoid.Health / humanoid.MaxHealth) < 0.40 then
					dmgFloat *= 1.14
				end

				local dmg = math.max(1, math.floor(dmgFloat + 0.5))
				enemyHum:TakeDamage(dmg)
				CombatService.AddComboHit(player, 1)

				if eqArmor == "Armor_09_SincretismoDemoniaco" and (now - st.LastLeechTime) >= 0.45 then
					st.LastLeechTime = now
					humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + 2)
				end
				if eqArmor == "Armor_07_IntiReySol" then
					st.SolarStrikeCounter += 1
					if st.SolarStrikeCounter >= 5 then
						st.SolarStrikeCounter = 0
						createImpactBurst(enemyRoot.Position + Vector3.new(0, 2.2, 0), Color3.fromRGB(255, 225, 70), Color3.fromRGB(255, 135, 25), 24, 1.15)
						if enemyHum.Health > 0 then
							enemyHum:TakeDamage(10)
						end
					end
				end

				-- Substat: Robo de Vida (Filo del Pacto de Cantuña +5%)
				if wDef.Lifesteal and wDef.Lifesteal > 0 and humanoid.Health < humanoid.MaxHealth then
					local heal = math.max(1, math.floor(dmg * wDef.Lifesteal + 0.5))
					humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + heal)
				end

				-- Substat: Quemadura DoT (Cantuña 8 DPS / San Miguel 10 DPS por 3s)
				if wDef.BurnDPS and wDef.BurnDPS > 0 then
					eStatus.BurnDPS = wDef.BurnDPS
					eStatus.BurnEndTime = now + (wDef.BurnDuration or 3.0)
					if eStatus.BurnNextTick <= now then
						eStatus.BurnNextTick = now + 0.9
					end
					eStatus.BurnSource = player
				end

				-- Substat: Sangrado estilo Bloodborne (acumula 0..100 -> -10% HP actual + explosión sangre)
				if wDef.BleedBuildUp and wDef.BleedBuildUp > 0 and enemyHum.Health > 0 then
					eStatus.Bleed += wDef.BleedBuildUp
					eStatus.LastBleedHit = now
					if eStatus.Bleed >= 100 then
						eStatus.Bleed = 0
						local bleedBurst = math.clamp(math.floor(enemyHum.Health * 0.10 + 0.5), 18, 350)
						enemyHum:TakeDamage(bleedBurst)
						createImpactBurst(enemyRoot.Position + Vector3.new(0, 2.2, 0), Color3.fromRGB(190, 12, 24), Color3.fromRGB(70, 5, 12), 28, 1.35)
						feedbackRemote:FireClient(player, {
							Position = enemyRoot.Position + Vector3.new(0, 4.0, 0),
							Damage = bleedBurst,
							IsCrit = true,
							Label = string.format("🩸 HEMORRAGIA -%d!", bleedBurst),
							WeaponId = wDef.Id,
						})
						if wDef.BleedStaminaRestore and wDef.BleedStaminaRestore > 0 then
							ProgressionService.RestoreStaminaFraction(player, wDef.BleedStaminaRestore)
						end
						if onEnemyDamagedCallback then
							onEnemyDamagedCallback(player, enemyModel, bleedBurst, true)
						end
					end
				end

				-- Substat: Ruptura de Postura / GuardBreak (respetando inmunidad al aturdimiento básico en Jefes/Minijefes)
				if wDef.PoiseDamage and wDef.PoiseDamage > 0 and enemyHum.Health > 0 and enemyModel:GetAttribute("StunImmuneBasic") ~= true then
					local poiseGain = wDef.PoiseDamage * (if isFinisher then 1.3 else 1.0)
					eStatus.Poise += poiseGain
					eStatus.LastPoiseHit = now
					if eStatus.Poise >= 100 or (wDef.GuardBreak and enemyModel:GetAttribute("IsBlocking") == true) then
						eStatus.Poise = 0
						enemyModel:SetAttribute("StunUntil", now + 1.5)
						ProceduralAnimator.TriggerParryStun(enemyModel, 1.5)
						createShockwaveRing(enemyRoot.Position, Color3.fromRGB(245, 200, 82), 7.5)
						feedbackRemote:FireClient(player, {
							Position = enemyRoot.Position + Vector3.new(0, 4.2, 0),
							Damage = 0,
							IsCrit = true,
							Label = "⚡ ¡POSTURA ROTA!",
							WeaponId = wDef.Id,
						})
					end
				end

				-- Empuje proporcional al peso del arma
				local pushDir = (enemyRoot.Position - root.Position) * Vector3.new(1, 0, 1)
				pushDir = if pushDir.Magnitude > 0.01 then pushDir.Unit else root.CFrame.LookVector
				local weightKB = if wDef.WeaponClass == "Heavy" then 1.45 elseif wDef.WeaponClass == "Rapier" then 0.72 else 1.0
				local kbSpeed = Config.Sword.KnockbackSpeed * weightKB * (if isFinisher then 1.35 else 1.0)
				local kbUp = if isFinisher then 13 else 8
				enemyRoot.AssemblyLinearVelocity = pushDir * kbSpeed + Vector3.new(0, kbUp, 0)

				-- Hit Flash visible de 0.12s (blanco en golpe normal, rojo/dorado en crítico o celestial)
				local hl = Instance.new("Highlight")
				hl.FillColor = if st.CelestialActive then Color3.fromRGB(255, 225, 95)
					elseif isCrit then Color3.fromRGB(255, 45, 45)
					else Color3.fromRGB(255, 255, 255)
				hl.OutlineColor = if isCrit then Color3.fromRGB(255, 210, 80) else Color3.fromRGB(255, 70, 70)
				hl.FillTransparency = 0.25
				hl.Adornee = enemyModel
				hl.Parent = enemyModel
				Debris:AddItem(hl, 0.12)

				createImpactBurst(
					part.Position,
					if st.CelestialActive then Color3.fromRGB(255, 235, 120) else wDef.ImpactColorA,
					if st.CelestialActive then Color3.fromRGB(130, 225, 255) else wDef.ImpactColorB,
					if (isCrit or isFinisher) then 22 else 14,
					if wDef.WeaponClass == "Heavy" then 1.25 else 1.0
				)
				if isFinisher and wDef.WeaponClass == "Heavy" then
					createShockwaveRing(enemyRoot.Position, wDef.ImpactColorA, 8.5)
				end

				feedbackRemote:FireClient(player, {
					Position = enemyRoot.Position + Vector3.new(0, 3.0, 0),
					Damage = dmg,
					IsCrit = isCrit,
					ComboStep = comboStep,
					IsFinisher = isFinisher,
					WeaponId = wDef.Id,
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
			local dodgeCost = if player:GetAttribute("EquippedArmor") == "Armor_08_ConquistadorReal" then 17 else 20
			if now - st.LastDodgeTime >= DODGE_COOLDOWN and ProgressionService.ConsumeStamina(player, dodgeCost) then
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

	-- Loop de Heartbeat: expiración de combos (5s para Celestial 12), fin de Modo Celestial (12s), Burn DoT y decay de estados
	RunService.Heartbeat:Connect(function()
		local now = os.clock()

		for player, st in pairs(states) do
			if not player.Parent then
				states[player] = nil
				continue
			end

			if st.CelestialActive then
				if now >= st.CelestialEndTime then
					CombatService.DeactivateCelestial(player, true)
				end
			elseif st.ComboCount > 0 then
				local wDef = getEquippedWeaponDef(player)
				local decaySec = getCelestialConfig(wDef).DecaySeconds
				if (now - st.LastHitTime) >= decaySec then
					CombatService.ResetCombo(player)
				end
			end
		end

		-- Quemadura DoT y limpieza de estados de enemigos
		local feedbackRemote = Remotes.Get("CombatFeedback")
		for enemyModel, es in pairs(enemyStatuses) do
			if not enemyModel.Parent then
				enemyStatuses[enemyModel] = nil
				continue
			end
			local eHum = enemyModel:FindFirstChildOfClass("Humanoid")
			local eRoot = enemyModel:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not eHum or not eRoot or eHum.Health <= 0 then
				enemyStatuses[enemyModel] = nil
				continue
			end

			-- Ticks de Quemadura
			if es.BurnDPS > 0 and now < es.BurnEndTime and now >= es.BurnNextTick then
				es.BurnNextTick = now + 1.0
				local burnDmg = math.max(1, math.floor(es.BurnDPS + 0.5))
				eHum:TakeDamage(burnDmg)
				createImpactBurst(eRoot.Position + Vector3.new(0, 2.2, 0), Color3.fromRGB(255, 130, 28), Color3.fromRGB(255, 225, 85), 8, 0.75)
				if es.BurnSource and es.BurnSource.Parent then
					feedbackRemote:FireClient(es.BurnSource, {
						Position = eRoot.Position + Vector3.new(0, 3.3, 0),
						Damage = burnDmg,
						IsCrit = false,
						Label = string.format("🔥 -%d", burnDmg),
					})
					if onEnemyDamagedCallback then
						onEnemyDamagedCallback(es.BurnSource, enemyModel, burnDmg, false)
					end
				end
			elseif es.BurnDPS > 0 and now >= es.BurnEndTime then
				es.BurnDPS = 0
			end

			-- Decay natural de Bleed y Poise tras 8s sin recibir golpes
			if es.Bleed > 0 and (now - es.LastBleedHit) > STATUS_DECAY_SEC then
				es.Bleed = 0
			end
			if es.Poise > 0 and (now - es.LastPoiseHit) > STATUS_DECAY_SEC then
				es.Poise = 0
			end
		end
	end)
end

function CombatService.CleanupPlayer(player: Player)
	clearCelestialBackRig(player)
	lastAttackTime[player] = nil
	states[player] = nil
end

return CombatService
