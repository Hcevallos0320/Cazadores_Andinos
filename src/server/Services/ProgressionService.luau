--!strict
-- ProgressionService.luau — Sistema RPG completo validado en servidor:
--   - XP por bajas (Aya Huma +45, Catacumbas +90, Iwia +800) y curva 100 * (Nivel ^ 1.35)
--   - +3 Puntos de Mejora por nivel -> Vitality (+20 HP), Stamina (+15 Max + regen), Defense (+2.5% hasta 55%), SkillPower (+8% daño / -3% CD)
--   - Stamina validada en servidor + Habilidades comprables y mejorables (Nivel 1–5): Q Tajo del Cóndor, E Golpe Sísmico Andino, R Furia del Volcán.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local CombatBalanceConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("CombatBalanceConfig"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))

local ProgressionService = {}

export type SkillKey = "Q" | "E" | "R"
export type StatKey = "Vitality" | "Stamina" | "Defense" | "SkillPower"

type PlayerProg = {
	Level: number,
	XP: number,
	StatPoints: number,
	Stats: {
		Vitality: number,
		Stamina: number,
		Defense: number,
		SkillPower: number,
	},
	Stamina: number,
	MaxStamina: number,
	LastStaminaSpend: number,
	Skills: {
		Q: number, -- 0 = bloqueada, 1..5 = nivel
		E: number,
		R: number,
	},
	SkillCooldownEnd: {
		Q: number,
		E: number,
		R: number,
	},
}

local SKILL_META: { [SkillKey]: { Name: string, BaseCost: number, StaminaCost: number, BaseCooldown: number } } = {
	Q = { Name = "Tajo del Cóndor", BaseCost = 400, StaminaCost = 22, BaseCooldown = 5.5 },
	E = { Name = "Golpe Sísmico Andino", BaseCost = 750, StaminaCost = 28, BaseCooldown = 8.0 },
	R = { Name = "Furia del Volcán", BaseCost = 1200, StaminaCost = 25, BaseCooldown = 16.0 },
}

local dataByPlayer: { [Player]: PlayerProg } = {}

local function xpRequired(level: number): number
	return CombatBalanceConfig.ComputeXPRequired(level)
end

function ProgressionService.GetSkillNextCoinCost(key: SkillKey, curLvl: number): number
	local meta = SKILL_META[key]
	if curLvl <= 0 then
		return meta.BaseCost
	end
	return math.floor(meta.BaseCost * (1 + 0.55 * curLvl))
end

local function computeMaxHP(player: Player, prog: PlayerProg): number
	local shieldBonus = player:GetAttribute("ShieldMaxHPBonus")
	local sBonus = if type(shieldBonus) == "number" and shieldBonus > 0 then shieldBonus else 0
	local armorBonus = player:GetAttribute("ArmorMaxHPBonus") or player:GetAttribute("ArmorBonusHP")
	local aBonus = if type(armorBonus) == "number" and armorBonus > 0 then armorBonus else 0
	return 100 + prog.Stats.Vitality * 20 + sBonus + aBonus
end

local function computeMaxStamina(player: Player, prog: PlayerProg): number
	local armorStam = player:GetAttribute("ArmorBonusStamina")
	local aBonus = if type(armorStam) == "number" and armorStam > 0 then armorStam else 0
	return 100 + prog.Stats.Stamina * 15 + aBonus
end

local function computeStaminaRegen(prog: PlayerProg): number
	return 22 + prog.Stats.Stamina * 2.5
end

local function syncToClient(player: Player, prog: PlayerProg, extra: { [string]: any }?)
	local payload: { [string]: any } = {
		Level = prog.Level,
		XP = prog.XP,
		XPRequired = xpRequired(prog.Level),
		StatPoints = prog.StatPoints,
		Stats = {
			Vitality = prog.Stats.Vitality,
			Stamina = prog.Stats.Stamina,
			Defense = prog.Stats.Defense,
			SkillPower = prog.Stats.SkillPower,
		},
		Stamina = math.floor(prog.Stamina),
		MaxStamina = prog.MaxStamina,
		Skills = {
			Q = prog.Skills.Q,
			E = prog.Skills.E,
			R = prog.Skills.R,
		},
		Cooldowns = {
			Q = math.max(0, prog.SkillCooldownEnd.Q - os.clock()),
			E = math.max(0, prog.SkillCooldownEnd.E - os.clock()),
			R = math.max(0, prog.SkillCooldownEnd.R - os.clock()),
		},
	}
	if extra then
		for k, v in pairs(extra) do
			payload[k] = v
		end
	end
	player:SetAttribute("Stamina", math.floor(prog.Stamina))
	player:SetAttribute("MaxStamina", prog.MaxStamina)
	player:SetAttribute("DefenseReduction", ProgressionService.GetDefenseReduction(player))
	player:SetAttribute("SkillLevel_Q", prog.Skills.Q)
	player:SetAttribute("SkillLevel_E", prog.Skills.E)
	player:SetAttribute("SkillLevel_R", prog.Skills.R)
	Remotes.Get("ProgressionUpdate"):FireClient(player, payload)
end

local function applyCharacterStats(player: Player, prog: PlayerProg, fullHeal: boolean)
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	local newMax = computeMaxHP(player, prog)
	local delta = newMax - hum.MaxHealth
	hum.MaxHealth = newMax
	if fullHeal then
		hum.Health = newMax
	elseif delta > 0 then
		hum.Health = math.min(newMax, hum.Health + delta)
	end
end

local function playLevelUpFX(player: Player)
	local ch = player.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end

	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.5, 4, 4)
	ring.CFrame = CFrame.new(root.Position - Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Color = Color3.fromRGB(255, 215, 75)
	ring.Material = Enum.Material.Neon
	ring.Transparency = 0.2
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.Parent = Workspace
	TweenService:Create(ring, TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.2, 18, 18),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 0.8)

	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 235, 110), Color3.fromRGB(255, 155, 35))
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(0.6, 1.1)
	pe.Speed = NumberRange.new(8, 16)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.LightEmission = 1
	pe.Rate = 0
	pe.Parent = root
	pe:Emit(32)
	Debris:AddItem(pe, 1.3)

	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://12222253"
	s.Volume = 0.7
	s.PlaybackSpeed = 1.1
	s.Parent = root
	s:Play()
	Debris:AddItem(s, 3.0)
end

-- ============================================================================
-- API PÚBLICA PARA OTROS SERVICIOS
-- ============================================================================

function ProgressionService.InitPlayer(player: Player)
	local prog: PlayerProg = {
		Level = 1,
		XP = 0,
		StatPoints = 0,
		Stats = { Vitality = 0, Stamina = 0, Defense = 0, SkillPower = 0 },
		Stamina = 100,
		MaxStamina = 100,
		LastStaminaSpend = 0,
		Skills = { Q = 0, E = 0, R = 0 },
		SkillCooldownEnd = { Q = 0, E = 0, R = 0 },
	}
	dataByPlayer[player] = prog

	player.CharacterAdded:Connect(function()
		task.wait(0.2)
		if dataByPlayer[player] then
			prog.Stamina = prog.MaxStamina
			applyCharacterStats(player, prog, true)
			syncToClient(player, prog)
		end
	end)

	if player.Character then
		applyCharacterStats(player, prog, true)
	end
	syncToClient(player, prog)
end

function ProgressionService.CleanupPlayer(player: Player)
	dataByPlayer[player] = nil
end

function ProgressionService.RefreshCharacterStats(player: Player, fullHeal: boolean)
	local prog = dataByPlayer[player]
	if not prog then
		return
	end
	prog.MaxStamina = computeMaxStamina(player, prog)
	prog.Stamina = math.min(prog.Stamina, prog.MaxStamina)
	applyCharacterStats(player, prog, fullHeal)
	syncToClient(player, prog)
end

function ProgressionService.GetLevel(player: Player): number
	local prog = dataByPlayer[player]
	return if prog then prog.Level else 1
end

function ProgressionService.RestoreStamina(player: Player, amount: number)
	local prog = dataByPlayer[player]
	if not prog or amount <= 0 then
		return
	end
	prog.Stamina = math.min(prog.MaxStamina, prog.Stamina + amount)
	player:SetAttribute("Stamina", math.floor(prog.Stamina))
	syncToClient(player, prog)
end

export type SavedProgressionData = {
	Level: number,
	XP: number,
	StatPoints: number,
	Stats: {
		Vitality: number,
		Stamina: number,
		Defense: number,
		SkillPower: number,
	},
	Skills: {
		Q: number,
		E: number,
		R: number,
	},
}

function ProgressionService.ExportData(player: Player): SavedProgressionData?
	local prog = dataByPlayer[player]
	if not prog then
		return nil
	end
	return {
		Level = prog.Level,
		XP = prog.XP,
		StatPoints = prog.StatPoints,
		Stats = {
			Vitality = prog.Stats.Vitality,
			Stamina = prog.Stats.Stamina,
			Defense = prog.Stats.Defense,
			SkillPower = prog.Stats.SkillPower,
		},
		Skills = {
			Q = prog.Skills.Q,
			E = prog.Skills.E,
			R = prog.Skills.R,
		},
	}
end

function ProgressionService.ApplySavedData(player: Player, saved: SavedProgressionData)
	local prog = dataByPlayer[player]
	if not prog then
		ProgressionService.InitPlayer(player)
		prog = dataByPlayer[player]
	end
	if not prog then
		return
	end
	prog.Level = math.max(1, math.floor(saved.Level or 1))
	prog.XP = math.max(0, math.floor(saved.XP or 0))
	prog.StatPoints = math.max(0, math.floor(saved.StatPoints or 0))
	if saved.Stats then
		prog.Stats.Vitality = math.max(0, math.floor(saved.Stats.Vitality or 0))
		prog.Stats.Stamina = math.max(0, math.floor(saved.Stats.Stamina or 0))
		prog.Stats.Defense = math.max(0, math.floor(saved.Stats.Defense or 0))
		prog.Stats.SkillPower = math.max(0, math.floor(saved.Stats.SkillPower or 0))
	end
	if saved.Skills then
		prog.Skills.Q = math.clamp(math.floor(saved.Skills.Q or 0), 0, 5)
		prog.Skills.E = math.clamp(math.floor(saved.Skills.E or 0), 0, 5)
		prog.Skills.R = math.clamp(math.floor(saved.Skills.R or 0), 0, 5)
	end
	prog.MaxStamina = computeMaxStamina(player, prog)
	prog.Stamina = prog.MaxStamina
	applyCharacterStats(player, prog, true)
	syncToClient(player, prog)
end

function ProgressionService.GetDefenseReduction(player: Player): number
	local prog = dataByPlayer[player]
	local statDef = if prog then prog.Stats.Defense * 0.025 else 0
	local armorDefAttr = player:GetAttribute("ArmorDefenseBonus") or player:GetAttribute("ArmorBonusDefense")
	local armorDef = if type(armorDefAttr) == "number" and armorDefAttr > 0 then armorDefAttr else 0
	local lowHpDef = 0
	if player:GetAttribute("EquippedArmor") == "Armor_09_SincretismoDemoniaco" then
		local ch = player.Character
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if hum and hum.MaxHealth > 0 and (hum.Health / hum.MaxHealth) < 0.40 then
			lowHpDef = 0.08
		end
	end
	return math.min(0.63, math.min(0.55, statDef + armorDef) + lowHpDef)
end

function ProgressionService.ConsumeStamina(player: Player, amount: number): boolean
	local prog = dataByPlayer[player]
	if not prog then
		return true
	end
	if prog.Stamina < amount then
		return false
	end
	prog.Stamina = math.max(0, prog.Stamina - amount)
	prog.LastStaminaSpend = os.clock()
	player:SetAttribute("Stamina", math.floor(prog.Stamina))
	return true
end

function ProgressionService.RestoreStaminaFraction(player: Player, fraction: number)
	local prog = dataByPlayer[player]
	if not prog or fraction <= 0 then
		return
	end
	prog.Stamina = math.min(prog.MaxStamina, prog.Stamina + prog.MaxStamina * fraction)
	player:SetAttribute("Stamina", math.floor(prog.Stamina))
end

function ProgressionService.AddXP(player: Player, amount: number)
	local prog = dataByPlayer[player]
	if not prog or amount <= 0 then
		return
	end
	local finalXP = amount
	if player:GetAttribute("EquippedArmor") == "Armor_08_ConquistadorReal" then
		finalXP = math.floor(finalXP * 1.10 + 0.5)
	end
	if player:GetAttribute("HasPass_DoubleXP") == true then
		finalXP *= 2
	end
	prog.XP += finalXP
	local leveledUp = false
	while prog.XP >= xpRequired(prog.Level) do
		prog.XP -= xpRequired(prog.Level)
		prog.Level += 1
		prog.StatPoints += 3
		prog.MaxStamina = computeMaxStamina(player, prog)
		prog.Stamina = prog.MaxStamina
		leveledUp = true
	end
	if leveledUp then
		applyCharacterStats(player, prog, true)
		playLevelUpFX(player)
	end
	-- Mantener SessionData y leaderstats.Level sincronizados con DataStoreManager
	local api = game:GetService("ServerStorage"):FindFirstChild("PlayerDataAPI")
	local getFn = api and api:FindFirstChild("GetData")
	local syncFn = api and api:FindFirstChild("SyncUI")
	if getFn and getFn:IsA("BindableFunction") then
		local data = getFn:Invoke(player)
		if type(data) == "table" then
			data.Level = prog.Level
			data.XP = prog.XP
			data.StatPoints = prog.StatPoints
		end
	end
	if syncFn and syncFn:IsA("BindableFunction") then
		syncFn:Invoke(player)
	end
	syncToClient(player, prog, { LeveledUp = leveledUp, XPGain = amount })
end

function ProgressionService.BuyOrUpgradeSkill(player: Player, rawKey: unknown, useStatPoint: boolean?): (boolean, string)
	local prog = dataByPlayer[player]
	if not prog then
		return false, "Jugador no inicializado."
	end
	if rawKey ~= "Q" and rawKey ~= "E" and rawKey ~= "R" then
		return false, "Habilidad inválida."
	end
	local key = rawKey :: SkillKey
	local meta = SKILL_META[key]
	local curLvl = prog.Skills[key]
	if curLvl >= 5 then
		return false, meta.Name .. " ya está al Nivel Máximo (5)."
	end

	local nextLvl = curLvl + 1
	local coinCost = ProgressionService.GetSkillNextCoinCost(key, curLvl)

	if useStatPoint then
		local ptsNeeded = if curLvl == 0 then 2 else 1
		if prog.StatPoints < ptsNeeded then
			return false, string.format("Necesitas %d %s.", ptsNeeded, if ptsNeeded == 1 then "Punto de Mejora" else "Puntos de Mejora")
		end
		prog.StatPoints -= ptsNeeded
	else
		if not GameLoop.SpendCoins(player, coinCost) then
			return false, string.format("Necesitas %d monedas para %s (Nvl %d).", coinCost, meta.Name, nextLvl)
		end
	end

	prog.Skills[key] = nextLvl
	-- Sincronizar también en SessionData de DataStoreManager para persistencia inmediata
	local api = game:GetService("ServerStorage"):FindFirstChild("PlayerDataAPI")
	local getFn = api and api:FindFirstChild("GetData")
	if getFn and getFn:IsA("BindableFunction") then
		local data = getFn:Invoke(player)
		if type(data) == "table" then
			if type(data.Skills) ~= "table" then
				data.Skills = { Q = 0, E = 0, R = 0 }
			end
			data.Skills[key] = nextLvl
			data.StatPoints = prog.StatPoints
		end
	end
	syncToClient(player, prog)
	local msg = if curLvl == 0
		then string.format("¡Desbloqueaste [%s] %s (Nvl 1)!", key, meta.Name)
		else string.format("¡%s mejorada a Nivel %d!", meta.Name, nextLvl)
	return true, msg
end

-- ============================================================================
-- EJECUCIÓN DE HABILIDADES ESPECIALES (Q, E, R) VALIDADAS EN SERVIDOR
-- ============================================================================

local function damageEnemiesInRadius(player: Player, center: Vector3, radius: number, dmg: number, stunSec: number?, pushSpeed: number?)
	local hitAny = false
	for _, folderName in ipairs({ "Enemies", "InteriorEnemies", "CatacombsEnemies", "CatacombsChamber" }) do
		local container = Workspace:FindFirstChild(folderName)
		if not container then continue end
		for _, child in ipairs(container:GetChildren()) do
			if child:IsA("Model") and child:GetAttribute("IsEnemy") == true and child:GetAttribute("Invulnerable") ~= true then
				local eHum = child:FindFirstChildOfClass("Humanoid")
				local eRoot = child:FindFirstChild("HumanoidRootPart") :: BasePart?
				if eHum and eRoot and eHum.Health > 0 and (eRoot.Position - center).Magnitude <= radius then
					eHum:TakeDamage(dmg)
					hitAny = true
					if stunSec and stunSec > 0 then
						child:SetAttribute("StunUntil", os.clock() + stunSec)
					end
					if pushSpeed and pushSpeed > 0 and child:GetAttribute("IsBoss") ~= true then
						local away = (eRoot.Position - center) * Vector3.new(1, 0, 1)
						away = if away.Magnitude > 0.1 then away.Unit else Vector3.new(0, 0, 1)
						eRoot.AssemblyLinearVelocity = away * pushSpeed + Vector3.new(0, 12, 0)
					end
					Remotes.Get("CombatFeedback"):FireClient(player, {
						Position = eRoot.Position + Vector3.new(0, 3.2, 0),
						Damage = dmg,
						IsCrit = true,
					})
				end
			end
		end
	end
	return hitAny
end

local function executeSkill(player: Player, rawKey: unknown)
	local prog = dataByPlayer[player]
	if not prog or (rawKey ~= "Q" and rawKey ~= "E" and rawKey ~= "R") then
		return
	end
	local key = rawKey :: SkillKey
	local lvl = prog.Skills[key]
	if lvl <= 0 then
		return
	end

	local now = os.clock()
	if now < prog.SkillCooldownEnd[key] then
		return
	end

	local meta = SKILL_META[key]
	if not ProgressionService.ConsumeStamina(player, meta.StaminaCost) then
		return
	end

	local ch = player.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not ch or not root then
		return
	end

	local armorSkillAttr = player:GetAttribute("ArmorBonusSkillDmg")
	local armorSkillBonus = if type(armorSkillAttr) == "number" and armorSkillAttr > 0 then armorSkillAttr else 0
	local armorCdrAttr = player:GetAttribute("ArmorSkillCDR")
	local armorCdr = if type(armorCdrAttr) == "number" and armorCdrAttr > 0 then armorCdrAttr else 0

	local skillMult = (1 + prog.Stats.SkillPower * 0.08) * (1 + armorSkillBonus)
	local cdMult = math.max(0.58, (1 - prog.Stats.SkillPower * 0.03) * (1 - armorCdr))
	local cd = meta.BaseCooldown * cdMult
	prog.SkillCooldownEnd[key] = now + cd

	if key == "Q" then
		-- Q — TAJO DEL CÓNDOR: Media luna dorada perforante hacia adelante
		local dmg = math.floor((52 + (lvl - 1) * 16) * skillMult + 0.5)
		local dir = root.CFrame.LookVector
		local slash = Instance.new("Part")
		slash.Name = "CondorSlashFX"
		slash.Size = Vector3.new(9.5, 1.2, 2.2)
		slash.Color = Color3.fromRGB(255, 205, 65)
		slash.Material = Enum.Material.Neon
		slash.Anchored = true
		slash.CanCollide = false
		slash.CanQuery = false
		slash.CFrame = CFrame.lookAt(root.Position + dir * 4.5, root.Position + dir * 20)
		slash.Parent = Workspace

		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 195, 60)
		pl.Brightness = 3.5
		pl.Range = 20
		pl.Parent = slash

		local damaged: { [Model]: boolean } = {}
		task.spawn(function()
			local t0 = os.clock()
			while slash.Parent and (os.clock() - t0) < 1.05 do
				local dt = RunService.Heartbeat:Wait()
				slash.CFrame = slash.CFrame + dir * (68 * dt)
				for _, folderName in ipairs({ "Enemies", "InteriorEnemies", "CatacombsEnemies", "CatacombsChamber" }) do
					local container = Workspace:FindFirstChild(folderName)
					if not container then continue end
					for _, child in ipairs(container:GetChildren()) do
						if child:IsA("Model") and child:GetAttribute("IsEnemy") == true and child:GetAttribute("Invulnerable") ~= true and not damaged[child] then
							local eHum = child:FindFirstChildOfClass("Humanoid")
							local eRoot = child:FindFirstChild("HumanoidRootPart") :: BasePart?
							if eHum and eRoot and eHum.Health > 0 and (eRoot.Position - slash.Position).Magnitude <= 7.5 then
								damaged[child] = true
								eHum:TakeDamage(dmg)
								Remotes.Get("CombatFeedback"):FireClient(player, {
									Position = eRoot.Position + Vector3.new(0, 3.5, 0),
									Damage = dmg,
									IsCrit = true,
									Label = "TAJO DEL CÓNDOR!",
								})
							end
						end
					end
				end
			end
			if slash.Parent then slash:Destroy() end
		end)
		Debris:AddItem(slash, 1.15)
	elseif key == "E" then
		-- E — GOLPE SÍSMICO ANDINO: Onda expansiva AoE + empuje + aturdimiento 1.1s
		local dmg = math.floor((68 + (lvl - 1) * 20) * skillMult + 0.5)
		local origin = root.Position - Vector3.new(0, 2.5, 0)
		local wave = Instance.new("Part")
		wave.Name = "SeismicAndeanWave"
		wave.Shape = Enum.PartType.Cylinder
		wave.Size = Vector3.new(0.8, 5, 5)
		wave.CFrame = CFrame.new(origin) * CFrame.Angles(0, 0, math.rad(90))
		wave.Color = Color3.fromRGB(255, 165, 45)
		wave.Material = Enum.Material.Neon
		wave.Transparency = 0.15
		wave.Anchored = true
		wave.CanCollide = false
		wave.CanQuery = false
		wave.Parent = Workspace

		TweenService:Create(wave, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.3, 36, 36),
			Transparency = 1,
		}):Play()
		Debris:AddItem(wave, 0.5)

		damageEnemiesInRadius(player, root.Position, 18.0, dmg, 1.1, 44)
	elseif key == "R" then
		-- R — FURIA DEL VOLCÁN: 8 s (+1s/lvl) de fuego volcánico en espada y +35% (+5%/lvl) daño
		local dur = 8.0 + (lvl - 1) * 1.0
		local mult = 1.35 + (lvl - 1) * 0.05
		player:SetAttribute("VolcanoFuryEnd", now + dur)
		player:SetAttribute("VolcanoFuryMult", mult)

		local tool = ch:FindFirstChild(Config.Sword.ToolName)
		local handle = tool and tool:FindFirstChild("Handle") :: BasePart?
		if handle then
			local fire = Instance.new("Fire")
			fire.Name = "VolcanoFuryFire"
			fire.Color = Color3.fromRGB(255, 95, 20)
			fire.SecondaryColor = Color3.fromRGB(255, 215, 65)
			fire.Size = 4.5
			fire.Heat = 12
			fire.Parent = handle
			Debris:AddItem(fire, dur)

			local pl = Instance.new("PointLight")
			pl.Color = Color3.fromRGB(255, 110, 25)
			pl.Brightness = 3.2
			pl.Range = 16
			pl.Parent = handle
			Debris:AddItem(pl, dur)
		end
	end

	syncToClient(player, prog)
end

function ProgressionService.Init()
	Remotes.Get("AllocateStat").OnServerEvent:Connect(function(player: Player, rawStat: unknown)
		local prog = dataByPlayer[player]
		if not prog or prog.StatPoints < 1 then
			return
		end
		if rawStat ~= "Vitality" and rawStat ~= "Stamina" and rawStat ~= "Defense" and rawStat ~= "SkillPower" then
			return
		end
		local stat = rawStat :: StatKey
		prog.StatPoints -= 1
		prog.Stats[stat] += 1
		if stat == "Vitality" then
			applyCharacterStats(player, prog, false)
		elseif stat == "Stamina" then
			prog.MaxStamina = computeMaxStamina(player, prog)
			prog.Stamina = math.min(prog.MaxStamina, prog.Stamina + 15)
		end
		syncToClient(player, prog)
	end)

	Remotes.Get("BuyOrUpgradeSkill").OnServerEvent:Connect(function(player: Player, payload: unknown)
		if type(payload) ~= "table" then
			return
		end
		local t = payload :: { Skill: unknown, UseStatPoint: boolean? }
		local ok, msg = ProgressionService.BuyOrUpgradeSkill(player, t.Skill, t.UseStatPoint)
		Remotes.Get("VendorNotify"):FireClient(player, { Success = ok, Message = msg })
	end)

	Remotes.Get("CastSkill").OnServerEvent:Connect(function(player: Player, rawKey: unknown)
		executeSkill(player, rawKey)
	end)

	-- Regeneración continua de Stamina en servidor
	RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock()
		for plr, prog in pairs(dataByPlayer) do
			if prog.Stamina < prog.MaxStamina and (now - prog.LastStaminaSpend) >= 0.65 then
				local curseStacks = math.max(0, math.floor(tonumber(plr:GetAttribute("AbyssCurseStacks")) or 0))
				local curseRegenMult = math.max(0.45, 1.0 - 0.10 * curseStacks)
				prog.Stamina = math.min(prog.MaxStamina, prog.Stamina + computeStaminaRegen(prog) * curseRegenMult * dt)
				plr:SetAttribute("Stamina", math.floor(prog.Stamina))
			end
		end
	end)

	print("[ProgressionService] Sistema RPG activo (XP, 4 Atributos, Stamina server-side y Habilidades Q/E/R).")
end

return ProgressionService
