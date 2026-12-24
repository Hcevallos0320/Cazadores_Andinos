--!strict
-- ServerScriptService/DataStoreManager — Persistencia blindada 100% para Cazadores Andinos
-- DataStore: "CazadoresAndinos_PlayerData_V1"
-- - Carga con GetAsync + pcall + 3 reintentos (si falla en servidor con API activa, expulsa para no sobrescribir)
-- - Reconciliación profunda (reconcileData) sin borrar datos existentes
-- - Guardado exclusivo con UpdateAsync + pcall + 3 reintentos
-- - Autoguardado cada 120 s, PlayerRemoving y game:BindToClose (con margen para Studio)
-- - API interna en ServerStorage/PlayerDataAPI (BindableFunctions: GetData, ForceSave, SyncUI)
-- - Sincronización automática de leaderstats (Coins, Level) + restauración de equipamiento

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local DATASTORE_NAME = "CazadoresAndinos_PlayerData_V1"
local MAX_RETRIES = 3
local AUTOSAVE_INTERVAL = 120

local DEFAULT_DATA: { [string]: any } = {
	SchemaVersion = 3,
	Coins = 100,
	Kills = 0,
	Level = 1,
	XP = 0,
	StatPoints = 0,
	Stats = {
		Vitality = 0,
		Stamina = 0,
		Defense = 0,
		SkillPower = 0,
	},
	Skills = {
		Q = 0,
		E = 0,
		R = 0,
	},
	EquippedWeapon = "EstoqueColonial",
	EquippedArmor = "PeregrinoParamo",
	OwnedWeapons = { "EstoqueColonial" },
	OwnedArmors = { "PeregrinoParamo" },
	WeaponLevels = {
		EstoqueColonial = { Tier = 1, Sub = 0 },
	},
	ArmorLevels = {
		PeregrinoParamo = { Tier = 1, Sub = 0 },
	},
	Materials = {
		Plata = 0,
		Constelacion = 0,
	},
	KeyItems = {
		LlaveBasilica = false,
	},
	Potions = {
		minor_heal = 0,
		andean_fury = 0,
	},
	CompletedQuests = {},
	Quests = {},
	QuestProgress = {},
	ActiveContract = {
		Id = "",
		Progress = 0,
		Ready = false,
	},
	DailyQuestData = {
		DaySeed = 0,
		CompletedIds = {},
		ActiveDailyId = "",
		Progress = 0,
	},
	LoginRoulette = {
		DaysClaimed = 0,
		LastClaimTime = 0,
	},
	RedeemedCodes = {},
	ProcessedPurchaseIds = {},
	OpenedChests = {},
	WeaponDamageMult = 1.0,
	ShieldMaxHPBonus = 0,
	HasLanternKey = false,
	UnlockedTundaChamber = false,
	DefeatedSupayChaman = false,
	DefeatedLaTunda = false,
	DefeatedArchonBoss = false,
	LastSavedAt = 0,
}

local SessionData: { [number]: { [string]: any } } = {}
local LoadedPlayers: { [number]: boolean } = {}
local LoadingPlayers: { [number]: boolean } = {}
local SavingPlayers: { [number]: boolean } = {}

local playerStore: DataStore? = nil
local dataStoreAvailable = false
local warnedStudioLocal = false

local function isStudioApiRestriction(err: unknown): boolean
	local msg = string.lower(tostring(err))
	return string.find(msg, "studio access", 1, true) ~= nil
		or string.find(msg, "api services", 1, true) ~= nil
		or string.find(msg, "must be published", 1, true) ~= nil
		or string.find(msg, "publish the game", 1, true) ~= nil
		or string.find(msg, "403", 1, true) ~= nil
end

local function deepClone(t: any): any
	if type(t) ~= "table" then
		return t
	end
	local copy: { [any]: any } = {}
	for k, v in pairs(t) do
		copy[k] = deepClone(v)
	end
	return copy
end

-- Reconciliación profunda: rellena cualquier campo nuevo del template sin borrar datos viejos del jugador
local function reconcileData(saved: any, template: { [string]: any }): { [string]: any }
	if type(saved) ~= "table" then
		return deepClone(template)
	end
	local result = deepClone(saved) :: { [string]: any }
	for key, defaultVal in pairs(template) do
		local existing = result[key]
		if existing == nil then
			result[key] = deepClone(defaultVal)
		elseif type(defaultVal) == "table" and type(existing) == "table" then
			-- Si es un diccionario (no array), reconciliar claves internas
			if #defaultVal == 0 then
				for subK, subV in pairs(defaultVal) do
					if existing[subK] == nil then
						existing[subK] = deepClone(subV)
					end
				end
			else
				-- Es un array con valor inicial obligatorio (OwnedWeapons / OwnedArmors)
				if #existing == 0 then
					result[key] = deepClone(defaultVal)
				end
			end
		elseif type(defaultVal) ~= type(existing) then
			result[key] = deepClone(defaultVal)
		end
	end

	-- Garantizar que las armas/armaduras iniciales siempre figuren en Owned*
	local function ensureOwned(list: { string }, item: string)
		for _, v in ipairs(list) do
			if v == item then
				return
			end
		end
		table.insert(list, item)
	end
	ensureOwned(result.OwnedWeapons, "EstoqueColonial")
	ensureOwned(result.OwnedArmors, "PeregrinoParamo")
	if type(result.WeaponLevels) ~= "table" then
		result.WeaponLevels = {}
	end
	for _, wId in ipairs(result.OwnedWeapons) do
		local idStr = tostring(wId)
		local wl = result.WeaponLevels[idStr]
		if type(wl) ~= "table" then
			result.WeaponLevels[idStr] = { Tier = 1, Sub = 0 }
		else
			local t = math.clamp(math.floor(tonumber(wl.Tier) or 1), 1, 5)
			local s = if t >= 5 then 0 else math.clamp(math.floor(tonumber(wl.Sub) or 0), 0, 5)
			result.WeaponLevels[idStr] = { Tier = t, Sub = s }
		end
	end

	if type(result.ArmorLevels) ~= "table" then
		result.ArmorLevels = {}
	end
	for _, aId in ipairs(result.OwnedArmors) do
		local idStr = tostring(aId)
		local al = result.ArmorLevels[idStr]
		if type(al) ~= "table" then
			result.ArmorLevels[idStr] = { Tier = 1, Sub = 0 }
		else
			local t = math.clamp(math.floor(tonumber(al.Tier) or 1), 1, 5)
			local s = if t >= 5 then 0 else math.clamp(math.floor(tonumber(al.Sub) or 0), 0, 5)
			result.ArmorLevels[idStr] = { Tier = t, Sub = s }
		end
	end

	-- Migración limpia de materiales viejos (EsenciaAyaHuma + VeloBellaAurora + VeloDama -> Plata unificada)
	if type(result.Materials) ~= "table" then
		result.Materials = { Plata = 0, Constelacion = 0 }
	end
	local legacySilver = math.max(0, math.floor(tonumber(result.Materials.EsenciaAyaHuma) or 0))
		+ math.max(0, math.floor(tonumber(result.Materials.VeloBellaAurora) or 0))
		+ math.max(0, math.floor(tonumber(result.Materials.VeloDama) or 0))
	local curPlata = math.max(0, math.floor(tonumber(result.Materials.Plata) or 0))
	if legacySilver > 0 then
		result.Materials.Plata = curPlata + legacySilver
		result.Materials.EsenciaAyaHuma = 0
		result.Materials.VeloBellaAurora = 0
		result.Materials.VeloDama = 0
	else
		result.Materials.Plata = curPlata
	end
	result.Materials.Constelacion = math.max(0, math.floor(tonumber(result.Materials.Constelacion) or 0))
	result.SchemaVersion = 3

	-- Garantizar Llave de la Basílica si ya completó MissingStone en sesiones previas
	if type(result.KeyItems) ~= "table" then
		result.KeyItems = { LlaveBasilica = false }
	end
	local completedMissingStone = false
	if type(result.Quests) == "table" and result.Quests.MissingStone == "Completed" then
		completedMissingStone = true
	end
	if type(result.CompletedQuests) == "table" then
		for _, qId in ipairs(result.CompletedQuests) do
			if qId == "MissingStone" then
				completedMissingStone = true
				break
			end
		end
	end
	if completedMissingStone or result.HasLanternKey == true or result.KeyItems.LlaveBasilica == true then
		result.HasLanternKey = true
		result.KeyItems.LlaveBasilica = true
	end
	if type(result.EquippedWeapon) ~= "string" or result.EquippedWeapon == "" then
		result.EquippedWeapon = "EstoqueColonial"
	end
	if type(result.EquippedArmor) ~= "string" or result.EquippedArmor == "" then
		result.EquippedArmor = "PeregrinoParamo"
	end

	return result
end

local function keyFor(userId: number): string
	return "Player_" .. tostring(userId)
end

local function disableForUnpublishedStudio(err: unknown)
	dataStoreAvailable = false
	if not warnedStudioLocal then
		warnedStudioLocal = true
		warn(
			"[DataStoreManager] DataStoreService no disponible en Place local no publicado (activa 'Enable Studio Access to API Services' en Game Settings > Security para persistencia en la nube). Operando con SessionData en memoria. Detalle: "
				.. tostring(err)
		)
	end
end

local function retryDataStore<T>(label: string, fn: () -> T): (boolean, T?, boolean)
	for attempt = 1, MAX_RETRIES do
		local ok, res = pcall(fn)
		if ok then
			return true, res, false
		end
		if RunService:IsStudio() and isStudioApiRestriction(res) then
			disableForUnpublishedStudio(res)
			return false, nil, true
		end
		warn(string.format("[DataStoreManager] %s falló (intento %d/%d): %s", label, attempt, MAX_RETRIES, tostring(res)))
		if attempt < MAX_RETRIES then
			task.wait(2 ^ (attempt - 1))
		end
	end
	return false, nil, false
end

local function getOrCreateLeaderstats(player: Player): (IntValue, IntValue)
	local ls = player:FindFirstChild("leaderstats")
	if not ls then
		local f = Instance.new("Folder")
		f.Name = "leaderstats"
		f.Parent = player
		ls = f
	end
	local coinsVal = ls:FindFirstChild("Coins") :: IntValue?
	if not coinsVal then
		local iv = Instance.new("IntValue")
		iv.Name = "Coins"
		iv.Value = 100
		iv.Parent = ls
		coinsVal = iv
	end
	local levelVal = ls:FindFirstChild("Level") :: IntValue?
	if not levelVal then
		local iv = Instance.new("IntValue")
		iv.Name = "Level"
		iv.Value = 1
		iv.Parent = ls
		levelVal = iv
	end
	return coinsVal :: IntValue, levelVal :: IntValue
end

local function syncLeaderstatsAndClient(player: Player)
	local data = SessionData[player.UserId]
	if not data then
		return
	end
	local coinsVal, levelVal = getOrCreateLeaderstats(player)
	coinsVal.Value = math.max(0, math.floor(tonumber(data.Coins) or 0))
	levelVal.Value = math.max(1, math.floor(tonumber(data.Level) or 1))

	player:SetAttribute("EquippedWeapon", tostring(data.EquippedWeapon or "EstoqueColonial"))
	player:SetAttribute("EquippedArmor", tostring(data.EquippedArmor or "PeregrinoParamo"))
	player:SetAttribute("WeaponDamageMult", tonumber(data.WeaponDamageMult) or 1.0)
	player:SetAttribute("ShieldMaxHPBonus", math.floor(tonumber(data.ShieldMaxHPBonus) or 0))
	player:SetAttribute("HasLanternKey", data.HasLanternKey == true)
	player:SetAttribute("HasBasilicaKey", data.HasLanternKey == true or (type(data.KeyItems) == "table" and data.KeyItems.LlaveBasilica == true))
	player:SetAttribute("UnlockedTundaChamber", data.UnlockedTundaChamber == true)
	player:SetAttribute("DefeatedArchonBoss", data.DefeatedArchonBoss == true)

	local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
	local invRemote = remotesFolder and remotesFolder:FindFirstChild("InventoryUpdate")
	if invRemote and invRemote:IsA("RemoteEvent") then
		invRemote:FireClient(player, {
			Coins = coinsVal.Value,
			Level = levelVal.Value,
			XP = data.XP,
			EquippedWeapon = data.EquippedWeapon,
			EquippedArmor = data.EquippedArmor,
			OwnedWeapons = data.OwnedWeapons,
			OwnedArmors = data.OwnedArmors,
			WeaponLevels = data.WeaponLevels,
			ArmorLevels = data.ArmorLevels,
			Materials = data.Materials,
			KeyItems = data.KeyItems,
			HasLanternKey = data.HasLanternKey == true,
			Potions = data.Potions,
			CompletedQuests = data.CompletedQuests,
		})
	end
end

-- Inicializar DataStoreService una sola vez
do
	local ok, storeOrErr = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if ok and storeOrErr then
		playerStore = storeOrErr
		dataStoreAvailable = true
		print("[DataStoreManager] DataStore blindado inicializado: " .. DATASTORE_NAME)
	else
		disableForUnpublishedStudio(storeOrErr)
	end
end

local function savePlayerData(player: Player): boolean
	local userId = player.UserId
	if userId <= 0 then
		return false
	end
	if not LoadedPlayers[userId] then
		return false
	end
	local data = SessionData[userId]
	if not data then
		return false
	end

	-- Sincronizar atributos en vivo hacia SessionData antes de escribir
	data.HasLanternKey = player:GetAttribute("HasLanternKey") == true
	data.UnlockedTundaChamber = player:GetAttribute("UnlockedTundaChamber") == true
	data.DefeatedArchonBoss = player:GetAttribute("DefeatedArchonBoss") == true
	local wMult = player:GetAttribute("WeaponDamageMult")
	if type(wMult) == "number" and wMult >= 1.0 then
		data.WeaponDamageMult = wMult
	end
	local sBonus = player:GetAttribute("ShieldMaxHPBonus")
	if type(sBonus) == "number" and sBonus >= 0 then
		data.ShieldMaxHPBonus = math.floor(sBonus)
	end
	data.LastSavedAt = os.time()

	syncLeaderstatsAndClient(player)

	if not dataStoreAvailable or not playerStore then
		return false
	end
	if SavingPlayers[userId] then
		return false
	end
	SavingPlayers[userId] = true

	local snapshot = deepClone(data)
	local store = playerStore
	local key = keyFor(userId)

	local ok = retryDataStore("UpdateAsync(" .. key .. ")", function()
		return store:UpdateAsync(key, function(_oldValue: any)
			return snapshot
		end)
	end)

	SavingPlayers[userId] = nil

	if ok then
		print(string.format(
			"[DataStoreManager] Guardado OK -> %s | Coins=%d | Lvl=%d | Arma=%s | Armadura=%s",
			player.Name,
			tonumber(snapshot.Coins) or 0,
			tonumber(snapshot.Level) or 1,
			tostring(snapshot.EquippedWeapon),
			tostring(snapshot.EquippedArmor)
		))
	end
	return ok
end

local function loadPlayerData(player: Player)
	local userId = player.UserId
	if userId <= 0 then
		SessionData[userId] = deepClone(DEFAULT_DATA)
		LoadedPlayers[userId] = true
		syncLeaderstatsAndClient(player)
		return
	end

	if LoadingPlayers[userId] or LoadedPlayers[userId] then
		return
	end
	LoadingPlayers[userId] = true

	local rawSaved: any = nil
	if dataStoreAvailable and playerStore then
		local store = playerStore
		local key = keyFor(userId)
		local ok, res, wasStudioDisabled = retryDataStore("GetAsync(" .. key .. ")", function()
			return store:GetAsync(key)
		end)
		if not player.Parent then
			LoadingPlayers[userId] = nil
			return
		end
		if not ok and not wasStudioDisabled then
			-- Protección anti-pérdida: nunca sobrescribir datos reales con una partida vacía
			LoadingPlayers[userId] = nil
			LoadedPlayers[userId] = nil
			warn(string.format("[DataStoreManager] Falló la carga tras %d intentos para %s (%d). Expulsando para proteger datos.", MAX_RETRIES, player.Name, userId))
			player:Kick("No pudimos cargar tus datos de Cazadores Andinos tras varios intentos. Vuelve a unirte en unos segundos para proteger tu progreso.")
			return
		end
		rawSaved = res
	end

	local data = reconcileData(rawSaved, DEFAULT_DATA)
	SessionData[userId] = data
	LoadedPlayers[userId] = true
	LoadingPlayers[userId] = nil

	syncLeaderstatsAndClient(player)

	-- Señalizar al resto de servicios de servidor que los datos del jugador están listos
	player:SetAttribute("PlayerDataLoaded", true)

	print(string.format(
		"[DataStoreManager] Datos cargados -> %s | Coins=%d | Lvl=%d | Arma=%s | Armadura=%s",
		player.Name,
		tonumber(data.Coins) or 0,
		tonumber(data.Level) or 1,
		tostring(data.EquippedWeapon),
		tostring(data.EquippedArmor)
	))
end

-- ============================================================================
-- API INTERNA EN ServerStorage/PlayerDataAPI (GetData, ForceSave, SyncUI)
-- ============================================================================
local oldApi = ServerStorage:FindFirstChild("PlayerDataAPI")
if oldApi then
	oldApi:Destroy()
end

local apiFolder = Instance.new("Folder")
apiFolder.Name = "PlayerDataAPI"
apiFolder.Parent = ServerStorage

local getDataFn = Instance.new("BindableFunction")
getDataFn.Name = "GetData"
getDataFn.OnInvoke = function(player: Player): { [string]: any }?
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return nil
	end
	local userId = player.UserId
	if not LoadedPlayers[userId] and player.Parent then
		-- Si todavía está cargando, espera brevemente (máx 6 s)
		if not LoadingPlayers[userId] then
			task.spawn(loadPlayerData, player)
		end
		local started = os.clock()
		while not LoadedPlayers[userId] and player.Parent and (os.clock() - started) < 6.0 do
			task.wait(0.05)
		end
	end
	return SessionData[userId]
end
getDataFn.Parent = apiFolder

local forceSaveFn = Instance.new("BindableFunction")
forceSaveFn.Name = "ForceSave"
forceSaveFn.OnInvoke = function(player: Player): boolean
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return false
	end
	return savePlayerData(player)
end
forceSaveFn.Parent = apiFolder

local commitDataFn = Instance.new("BindableFunction")
commitDataFn.Name = "CommitData"
commitDataFn.OnInvoke = function(player: Player, updatedData: any): boolean
	if typeof(player) ~= "Instance" or not player:IsA("Player") or type(updatedData) ~= "table" then
		return false
	end
	local userId = player.UserId
	if not LoadedPlayers[userId] then
		return false
	end
	SessionData[userId] = reconcileData(updatedData, DEFAULT_DATA)
	syncLeaderstatsAndClient(player)
	return true
end
commitDataFn.Parent = apiFolder

local syncUiFn = Instance.new("BindableFunction")
syncUiFn.Name = "SyncUI"
syncUiFn.OnInvoke = function(player: Player): boolean
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return false
	end
	syncLeaderstatsAndClient(player)
	return true
end
syncUiFn.Parent = apiFolder

-- ============================================================================
-- CICLO DE VIDA: PlayerAdded, PlayerRemoving, Autoguardado 120s y BindToClose
-- ============================================================================
Players.PlayerAdded:Connect(function(player: Player)
	task.spawn(loadPlayerData, player)
end)

for _, existingPlayer in ipairs(Players:GetPlayers()) do
	task.spawn(loadPlayerData, existingPlayer)
end

Players.PlayerRemoving:Connect(function(player: Player)
	local userId = player.UserId
	if LoadedPlayers[userId] then
		savePlayerData(player)
	end
	LoadedPlayers[userId] = nil
	LoadingPlayers[userId] = nil
	SavingPlayers[userId] = nil
	SessionData[userId] = nil
end)

-- Autoguardado periódico cada 120 segundos
task.spawn(function()
	while true do
		task.wait(AUTOSAVE_INTERVAL)
		for _, plr in ipairs(Players:GetPlayers()) do
			if LoadedPlayers[plr.UserId] then
				task.spawn(savePlayerData, plr)
				task.wait(0.35)
			end
		end
	end
end)

-- Protección total en game:BindToClose (con margen de espera seguro en Studio)
game:BindToClose(function()
	local pending = 0
	for _, plr in ipairs(Players:GetPlayers()) do
		if LoadedPlayers[plr.UserId] then
			pending += 1
			task.spawn(function()
				savePlayerData(plr)
				LoadedPlayers[plr.UserId] = nil
				pending -= 1
			end)
		end
	end

	local maxWait = if RunService:IsStudio() then 4.5 else 25.0
	local started = os.clock()
	while pending > 0 and (os.clock() - started) < maxWait do
		task.wait(0.1)
	end
end)
