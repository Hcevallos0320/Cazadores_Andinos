--!strict
-- PlayerDataService.luau — Fachada tipada sobre ServerStorage/PlayerDataAPI (DataStoreManager)
-- Garantiza una ÚNICA fuente de verdad (CazadoresAndinos_PlayerData_V1) sin guardados duplicados.
-- Centraliza catálogos de Armas, Armaduras, Materiales, Pociones y sincronización con GameLoop/Progression/Quest.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local WeaponConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeaponConfig"))
local CombatBalanceConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("CombatBalanceConfig"))
local ArmorCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArmorCatalog"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))
local ArmorService = require(script.Parent:WaitForChild("ArmorService"))

local PlayerDataService = {}

export type EquipmentDef = {
	Id: string,
	DisplayName: string,
	DamageMult: number?,
	MaxHPBonus: number?,
	DefenseBonus: number?,
	AccentColor: Color3,
}

-- Catálogo de las 10 armas oficiales sincronizado automáticamente desde WeaponConfig
PlayerDataService.WEAPONS = {} :: { [string]: EquipmentDef }
for id, wDef in pairs(WeaponConfig.WEAPONS) do
	PlayerDataService.WEAPONS[id] = {
		Id = wDef.Id,
		DisplayName = wDef.DisplayName,
		DamageMult = 1.0, -- El daño real base viene directo de WeaponConfig.Damage
		AccentColor = wDef.Trail.ColorA,
	}
end

PlayerDataService.ARMORS = {
	PeregrinoParamo = {
		Id = "PeregrinoParamo",
		DisplayName = "Peregrino del Páramo",
		MaxHPBonus = 0,
		DefenseBonus = 0.0,
		AccentColor = Color3.fromRGB(95, 82, 72),
	},
	ArmaduraExplorador = {
		Id = "ArmaduraExplorador",
		DisplayName = "Cota del Explorador Quiteño",
		MaxHPBonus = 22,
		DefenseBonus = 0.03,
		AccentColor = Color3.fromRGB(142, 146, 156),
	},
	ArmaduraBasilica = {
		Id = "ArmaduraBasilica",
		DisplayName = "Armadura de la Basílica",
		MaxHPBonus = 40,
		DefenseBonus = 0.06,
		AccentColor = Color3.fromRGB(140, 134, 124),
	},
	ArmaduraCotopaxi = {
		Id = "ArmaduraCotopaxi",
		DisplayName = "Armadura del Cotopaxi",
		MaxHPBonus = 85,
		DefenseBonus = 0.12,
		AccentColor = Color3.fromRGB(215, 78, 32),
	},
	ArmaduraAbismoIwia = {
		Id = "ArmaduraAbismoIwia",
		DisplayName = "Armadura del Abismo de Iwia",
		MaxHPBonus = 140,
		DefenseBonus = 0.18,
		AccentColor = Color3.fromRGB(240, 185, 58),
	},
} :: { [string]: EquipmentDef }

for _, aDef in ipairs(ArmorCatalog.List) do
	PlayerDataService.ARMORS[aDef.Id] = {
		Id = aDef.Id,
		DisplayName = aDef.Name,
		MaxHPBonus = aDef.Stats.BonusHP,
		DefenseBonus = aDef.Stats.BonusDefense,
		AccentColor = Color3.fromRGB(aDef.AccentColor[1], aDef.AccentColor[2], aDef.AccentColor[3]),
	}
end

local function getApiFolder(): Folder
	return ServerStorage:WaitForChild("PlayerDataAPI", 10) :: Folder
end

function PlayerDataService.GetData(player: Player): { [string]: any }?
	local api = getApiFolder()
	local fn = api and api:FindFirstChild("GetData")
	if fn and fn:IsA("BindableFunction") then
		return fn:Invoke(player)
	end
	return nil
end

function PlayerDataService.CommitData(player: Player, data: { [string]: any }): boolean
	local api = getApiFolder()
	local fn = api and api:FindFirstChild("CommitData")
	if fn and fn:IsA("BindableFunction") then
		return fn:Invoke(player, data) == true
	end
	return false
end

function PlayerDataService.SyncUI(player: Player)
	local api = getApiFolder()
	local fn = api and api:FindFirstChild("SyncUI")
	if fn and fn:IsA("BindableFunction") then
		fn:Invoke(player)
	end
end

-- Empuja el estado en vivo de GameLoop, ProgressionService y QuestService a SessionData antes de ForceSave
function PlayerDataService.PushLiveServicesToSession(player: Player)
	local data = PlayerDataService.GetData(player)
	if not data then
		return
	end
	local loopStats = GameLoop.GetStats(player)
	data.Coins = math.max(0, math.floor(loopStats.Coins or 0))
	data.Kills = math.max(0, math.floor(loopStats.Kills or 0))

	local prog = ProgressionService.ExportData(player)
	if prog then
		data.Level = prog.Level
		data.XP = prog.XP
		data.StatPoints = prog.StatPoints
		data.Stats = {
			Vitality = prog.Stats.Vitality,
			Stamina = prog.Stats.Stamina,
			Defense = prog.Stats.Defense,
			SkillPower = prog.Stats.SkillPower,
		}
		data.Skills = {
			Q = prog.Skills.Q,
			E = prog.Skills.E,
			R = prog.Skills.R,
		}
	end

	local quests = QuestService.ExportData(player)
	data.Quests = quests
	data.QuestProgress = QuestService.ExportProgress(player)
	data.ActiveContract = QuestService.ExportContract(player)
	if type(data.CompletedQuests) ~= "table" then
		data.CompletedQuests = {}
	end
	for qId, state in pairs(quests) do
		if state == "Completed" then
			local exists = false
			for _, v in ipairs(data.CompletedQuests) do
				if v == qId then
					exists = true
					break
				end
			end
			if not exists then
				table.insert(data.CompletedQuests, qId)
			end
		end
	end

	-- Sincronizar llaves, jefes derrotados y armaduras desbloqueadas desde ArmorService
	if player:GetAttribute("HasLanternKey") == true then
		data.HasLanternKey = true
		if type(data.KeyItems) ~= "table" then
			data.KeyItems = {}
		end
		data.KeyItems.LlaveBasilica = true
	end
	if player:GetAttribute("DefeatedSupayChaman") == true then
		data.DefeatedSupayChaman = true
	end
	if player:GetAttribute("DefeatedLaTunda") == true then
		data.DefeatedLaTunda = true
	end
	if player:GetAttribute("DefeatedArchonBoss") == true then
		data.DefeatedArchonBoss = true
	end
	local unlockedArmors, eqFromArmorSvc = ArmorService.ExportData(player)
	if type(data.OwnedArmors) ~= "table" then
		data.OwnedArmors = { "PeregrinoParamo" }
	end
	for _, aid in ipairs(unlockedArmors) do
		local found = false
		for _, existing in ipairs(data.OwnedArmors) do
			if existing == aid then
				found = true
				break
			end
		end
		if not found then
			table.insert(data.OwnedArmors, aid)
		end
	end
	if type(eqFromArmorSvc) == "string" and eqFromArmorSvc ~= "" then
		data.EquippedArmor = eqFromArmorSvc
	end

	PlayerDataService.CommitData(player, data)
end

function PlayerDataService.ForceSave(player: Player): boolean
	PlayerDataService.PushLiveServicesToSession(player)
	local api = getApiFolder()
	local fn = api and api:FindFirstChild("ForceSave")
	if fn and fn:IsA("BindableFunction") then
		return fn:Invoke(player) == true
	end
	return false
end

-- Hidrata GameLoop, ProgressionService, QuestService y atributos del jugador desde DataStoreManager
function PlayerDataService.LoadPlayer(player: Player)
	local data = PlayerDataService.GetData(player)
	if not data or not player.Parent then
		return
	end

	-- 1. Atributos base y bonos de armadura/arma equipada (escalados 1.0 -> 5.0)
	local eqWId = tostring(data.EquippedWeapon or "EstoqueColonial")
	local eqAId = tostring(data.EquippedArmor or "PeregrinoParamo")
	local armorDef = PlayerDataService.ARMORS[eqAId] or PlayerDataService.ARMORS.PeregrinoParamo
	local weaponDef = PlayerDataService.WEAPONS[eqWId]
	local wlMap = if type(data.WeaponLevels) == "table" then data.WeaponLevels else {}
	local alMap = if type(data.ArmorLevels) == "table" then data.ArmorLevels else {}
	local eqWL = CombatBalanceConfig.NormalizeWeaponLevel(wlMap[eqWId])
	local eqAL = CombatBalanceConfig.NormalizeEquipmentLevel(alMap[eqAId])
	local effArmor = CombatBalanceConfig.ComputeEffectiveArmorStats(armorDef, eqAL.Tier, eqAL.Sub)

	player:SetAttribute("EquippedWeapon", eqWId)
	player:SetAttribute("EquippedWeaponTier", eqWL.Tier)
	player:SetAttribute("EquippedWeaponSub", eqWL.Sub)
	player:SetAttribute("EquippedArmor", eqAId)
	player:SetAttribute("EquippedArmorTier", eqAL.Tier)
	player:SetAttribute("EquippedArmorSub", eqAL.Sub)
	player:SetAttribute("EquippedWeaponDamageMult", if weaponDef and weaponDef.DamageMult then weaponDef.DamageMult else 1.0)
	player:SetAttribute("ArmorMaxHPBonus", effArmor.MaxHPBonus)
	player:SetAttribute("ArmorDefenseBonus", effArmor.DefenseBonus)
	player:SetAttribute("WeaponDamageMult", tonumber(data.WeaponDamageMult) or 1.0)
	player:SetAttribute("ShieldMaxHPBonus", math.floor(tonumber(data.ShieldMaxHPBonus) or 0))
	local hasKey = data.HasLanternKey == true or (type(data.KeyItems) == "table" and data.KeyItems.LlaveBasilica == true)
	player:SetAttribute("HasLanternKey", hasKey)
	player:SetAttribute("HasBasilicaKey", hasKey)
	player:SetAttribute("UnlockedTundaChamber", data.UnlockedTundaChamber == true)
	player:SetAttribute("DefeatedSupayChaman", data.DefeatedSupayChaman == true)
	player:SetAttribute("DefeatedLaTunda", data.DefeatedLaTunda == true or (type(data.Quests) == "table" and data.Quests.TowerStalker == "Completed"))
	player:SetAttribute("DefeatedArchonBoss", data.DefeatedArchonBoss == true)

	-- 2. Monedas y bajas
	GameLoop.ApplySavedStats(player, tonumber(data.Coins) or 100, tonumber(data.Kills) or 0)

	-- 3. Progresión RPG
	local st = if type(data.Stats) == "table" then data.Stats else {}
	local sk = if type(data.Skills) == "table" then data.Skills else {}
	ProgressionService.ApplySavedData(player, {
		Level = tonumber(data.Level) or 1,
		XP = tonumber(data.XP) or 0,
		StatPoints = tonumber(data.StatPoints) or 0,
		Stats = {
			Vitality = tonumber(st.Vitality) or 0,
			Stamina = tonumber(st.Stamina) or 0,
			Defense = tonumber(st.Defense) or 0,
			SkillPower = tonumber(st.SkillPower) or 0,
		},
		Skills = {
			Q = tonumber(sk.Q) or 0,
			E = tonumber(sk.E) or 0,
			R = tonumber(sk.R) or 0,
		},
	})

	-- 4. Misiones (incluyendo CompletedQuests)
	local questsMap: { [string]: string } = {}
	if type(data.Quests) == "table" then
		for k, v in pairs(data.Quests) do
			if type(k) == "string" and type(v) == "string" then
				questsMap[k] = v
			end
		end
	end
	if type(data.CompletedQuests) == "table" then
		for _, qId in ipairs(data.CompletedQuests) do
			if type(qId) == "string" then
				questsMap[qId] = "Completed"
			end
		end
	end
	QuestService.ApplySavedData(
		player,
		questsMap,
		if type(data.QuestProgress) == "table" then data.QuestProgress else nil,
		if type(data.ActiveContract) == "table" then data.ActiveContract else nil,
		if type(data.DailyQuestData) == "table" then data.DailyQuestData else nil
	)

	local ownedArmorsList: { string }? = if type(data.OwnedArmors) == "table" then data.OwnedArmors else nil
	local eqArmorStr = tostring(data.EquippedArmor or "PeregrinoParamo")
	ArmorService.ApplySavedData(player, ownedArmorsList, eqArmorStr)

	PlayerDataService.SyncUI(player)
end

-- Helpers de economía, materiales, inventario y equipamiento conectados directo a SessionData
function PlayerDataService.SyncCoinsAndLevel(player: Player)
	PlayerDataService.PushLiveServicesToSession(player)
	PlayerDataService.SyncUI(player)
end

function PlayerDataService.AddMaterial(player: Player, materialName: string, amount: number): number
	local data = PlayerDataService.GetData(player)
	if not data then
		return 0
	end
	if type(data.Materials) ~= "table" then
		data.Materials = {}
	end
	local addAmount = math.floor(amount)
	if materialName == "Plata" and addAmount > 0 and player:GetAttribute("HasPass_DoubleSilver") == true then
		addAmount *= 2
	end
	local cur = tonumber(data.Materials[materialName]) or 0
	local nextVal = math.max(0, cur + addAmount)
	data.Materials[materialName] = nextVal
	PlayerDataService.CommitData(player, data)
	if materialName == "Plata" and addAmount > 0 and QuestService.OnSilverCollected then
		QuestService.OnSilverCollected(player, addAmount)
	end
	return nextVal
end

function PlayerDataService.HasMaterials(player: Player, cost: { [string]: number }?): boolean
	if not cost then
		return true
	end
	local data = PlayerDataService.GetData(player)
	if not data or type(data.Materials) ~= "table" then
		return false
	end
	for matName, req in pairs(cost) do
		if (tonumber(data.Materials[matName]) or 0) < req then
			return false
		end
	end
	return true
end

function PlayerDataService.ConsumeMaterials(player: Player, cost: { [string]: number }?): boolean
	if not cost then
		return true
	end
	if not PlayerDataService.HasMaterials(player, cost) then
		return false
	end
	local data = PlayerDataService.GetData(player)
	if not data then
		return false
	end
	for matName, req in pairs(cost) do
		data.Materials[matName] = math.max(0, (tonumber(data.Materials[matName]) or 0) - req)
	end
	PlayerDataService.CommitData(player, data)
	return true
end

function PlayerDataService.OwnsWeapon(player: Player, weaponId: string): boolean
	local data = PlayerDataService.GetData(player)
	if not data or type(data.OwnedWeapons) ~= "table" then
		return false
	end
	for _, id in ipairs(data.OwnedWeapons) do
		if id == weaponId then
			return true
		end
	end
	return false
end

function PlayerDataService.OwnsArmor(player: Player, armorId: string): boolean
	local data = PlayerDataService.GetData(player)
	if not data or type(data.OwnedArmors) ~= "table" then
		return false
	end
	for _, id in ipairs(data.OwnedArmors) do
		if id == armorId then
			return true
		end
	end
	return false
end

function PlayerDataService.GrantWeapon(player: Player, weaponId: string, autoEquip: boolean)
	local data = PlayerDataService.GetData(player)
	if not data then
		return
	end
	if type(data.OwnedWeapons) ~= "table" then
		data.OwnedWeapons = { "EstoqueColonial" }
	end
	local owned = false
	for _, id in ipairs(data.OwnedWeapons) do
		if id == weaponId then
			owned = true
			break
		end
	end
	if not owned then
		table.insert(data.OwnedWeapons, weaponId)
	end
	if autoEquip and PlayerDataService.WEAPONS[weaponId] then
		local def = PlayerDataService.WEAPONS[weaponId]
		data.EquippedWeapon = weaponId
		player:SetAttribute("EquippedWeapon", weaponId)
		player:SetAttribute("EquippedWeaponDamageMult", def.DamageMult or 1.0)
	end
	PlayerDataService.CommitData(player, data)
end

function PlayerDataService.GrantArmor(player: Player, armorId: string, autoEquip: boolean)
	local data = PlayerDataService.GetData(player)
	if not data then
		return
	end
	if type(data.OwnedArmors) ~= "table" then
		data.OwnedArmors = { "PeregrinoParamo" }
	end
	local owned = false
	for _, id in ipairs(data.OwnedArmors) do
		if id == armorId then
			owned = true
			break
		end
	end
	if not owned then
		table.insert(data.OwnedArmors, armorId)
	end
	if type(data.ArmorLevels) ~= "table" then
		data.ArmorLevels = {}
	end
	if type(data.ArmorLevels[armorId]) ~= "table" then
		data.ArmorLevels[armorId] = { Tier = 1, Sub = 0 }
	end
	if autoEquip and PlayerDataService.ARMORS[armorId] then
		local def = PlayerDataService.ARMORS[armorId]
		local al = CombatBalanceConfig.NormalizeEquipmentLevel(data.ArmorLevels[armorId])
		local effA = CombatBalanceConfig.ComputeEffectiveArmorStats(def, al.Tier, al.Sub)
		data.EquippedArmor = armorId
		player:SetAttribute("EquippedArmor", armorId)
		player:SetAttribute("EquippedArmorTier", al.Tier)
		player:SetAttribute("EquippedArmorSub", al.Sub)
		player:SetAttribute("ArmorMaxHPBonus", effA.MaxHPBonus)
		player:SetAttribute("ArmorDefenseBonus", effA.DefenseBonus)
		PlayerDataService.CommitData(player, data)
		ArmorService.RefreshEquippedVisualAndStats(player, armorId, effA.MaxHPBonus, effA.DefenseBonus)
		return
	end
	PlayerDataService.CommitData(player, data)
end

function PlayerDataService.EquipWeapon(player: Player, weaponId: string): boolean
	if not PlayerDataService.WEAPONS[weaponId] or not PlayerDataService.OwnsWeapon(player, weaponId) then
		return false
	end
	local data = PlayerDataService.GetData(player)
	if not data then
		return false
	end
	local def = PlayerDataService.WEAPONS[weaponId]
	data.EquippedWeapon = weaponId
	if type(data.WeaponLevels) ~= "table" then
		data.WeaponLevels = {}
	end
	local wl = CombatBalanceConfig.NormalizeWeaponLevel(data.WeaponLevels[weaponId])
	data.WeaponLevels[weaponId] = wl
	player:SetAttribute("EquippedWeapon", weaponId)
	player:SetAttribute("EquippedWeaponTier", wl.Tier)
	player:SetAttribute("EquippedWeaponSub", wl.Sub)
	player:SetAttribute("EquippedWeaponDamageMult", def.DamageMult or 1.0)
	PlayerDataService.CommitData(player, data)
	return true
end

function PlayerDataService.EquipArmor(player: Player, armorId: string): boolean
	if not PlayerDataService.ARMORS[armorId] or not PlayerDataService.OwnsArmor(player, armorId) then
		return false
	end
	local data = PlayerDataService.GetData(player)
	if not data then
		return false
	end
	local def = PlayerDataService.ARMORS[armorId]
	data.EquippedArmor = armorId
	if type(data.ArmorLevels) ~= "table" then
		data.ArmorLevels = {}
	end
	local al = CombatBalanceConfig.NormalizeEquipmentLevel(data.ArmorLevels[armorId])
	data.ArmorLevels[armorId] = al
	local effA = CombatBalanceConfig.ComputeEffectiveArmorStats(def, al.Tier, al.Sub)
	player:SetAttribute("EquippedArmor", armorId)
	player:SetAttribute("EquippedArmorTier", al.Tier)
	player:SetAttribute("EquippedArmorSub", al.Sub)
	player:SetAttribute("ArmorMaxHPBonus", effA.MaxHPBonus)
	player:SetAttribute("ArmorDefenseBonus", effA.DefenseBonus)
	PlayerDataService.CommitData(player, data)
	ArmorService.RefreshEquippedVisualAndStats(player, armorId, effA.MaxHPBonus, effA.DefenseBonus)
	return true
end

function PlayerDataService.AddPotion(player: Player, potionId: string, delta: number): number
	local data = PlayerDataService.GetData(player)
	if not data then
		return 0
	end
	if type(data.Potions) ~= "table" then
		data.Potions = {}
	end
	local cur = tonumber(data.Potions[potionId]) or 0
	local nextCount = math.max(0, cur + math.floor(delta))
	data.Potions[potionId] = nextCount
	PlayerDataService.CommitData(player, data)
	return nextCount
end

function PlayerDataService.MarkQuestCompleted(player: Player, questId: string)
	local data = PlayerDataService.GetData(player)
	if not data then
		return
	end
	if type(data.CompletedQuests) ~= "table" then
		data.CompletedQuests = {}
	end
	local exists = false
	for _, id in ipairs(data.CompletedQuests) do
		if id == questId then
			exists = true
			break
		end
	end
	if not exists then
		table.insert(data.CompletedQuests, questId)
		PlayerDataService.CommitData(player, data)
	end
	PlayerDataService.PushLiveServicesToSession(player)
end

-- Compatibilidad con llamadas existentes (IncaGuardianService, Main.server)
function PlayerDataService.Init()
	-- DataStoreManager.server.luau ya inicializó el DataStore y ServerStorage/PlayerDataAPI
	getApiFolder()
end

function PlayerDataService.SavePlayer(player: Player): boolean
	return PlayerDataService.ForceSave(player)
end

function PlayerDataService.SaveAndUnload(player: Player)
	-- Push final de servicios antes de que DataStoreManager guarde en PlayerRemoving
	PlayerDataService.PushLiveServicesToSession(player)
	PlayerDataService.ForceSave(player)
end

return PlayerDataService
