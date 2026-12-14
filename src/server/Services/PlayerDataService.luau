--!strict
-- PlayerDataService.luau — Persistencia real en DataStoreService con reintentos, UpdateAsync,
-- autoguardado cada 90 s, protección contra sobrescritura en fallos de carga y BindToClose.
-- Guarda: Nivel, XP, StatPoints, Atributos, Habilidades (Q/E/R), Monedas, Bajas,
-- mejoras de armas/escudos, HasLanternKey, DefeatedArchonBoss y Misiones de Cantuña.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))

local PlayerDataService = {}

local DATASTORE_NAME = "CazadoresAndinos_PlayerData_v1"
local SCHEMA_VERSION = 1
local MAX_RETRIES = 3
local AUTOSAVE_INTERVAL = 90

export type SavedPlayerData = {
	SchemaVersion: number,
	Coins: number,
	Kills: number,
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
	WeaponDamageMult: number,
	ShieldMaxHPBonus: number,
	HasLanternKey: boolean,
	DefeatedArchonBoss: boolean,
	Quests: { [string]: string },
	LastSavedAt: number,
}

local playerStore: DataStore? = nil
local dataStoreAvailable = false
local warnedStudioUnavailable = false
local initialized = false

-- Solo guardamos jugadores cuya carga inicial fue exitosa (evita sobrescribir datos reales con ceros).
local loadedPlayers: { [Player]: boolean } = {}
local savingInProgress: { [Player]: boolean } = {}

local function keyFor(player: Player): string
	return "Player_" .. tostring(player.UserId)
end

local function isStudioApiRestriction(err: unknown): boolean
	local msg = string.lower(tostring(err))
	return string.find(msg, "studio access", 1, true) ~= nil
		or string.find(msg, "api services", 1, true) ~= nil
		or string.find(msg, "must be published", 1, true) ~= nil
		or string.find(msg, "publish the game", 1, true) ~= nil
		or string.find(msg, "403", 1, true) ~= nil
end

local function disableForLocalStudio(err: unknown)
	dataStoreAvailable = false
	if not warnedStudioUnavailable then
		warnedStudioUnavailable = true
		warn(
			"[PlayerDataService] DataStoreService no disponible en este entorno local (habilita 'Studio Access to API Services' en un Place publicado para probar guardado en la nube). Operando en memoria. Detalle: "
				.. tostring(err)
		)
	end
end

local function retryCall<T>(label: string, fn: () -> T): (boolean, T?)
	for attempt = 1, MAX_RETRIES do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		if RunService:IsStudio() and isStudioApiRestriction(result) then
			disableForLocalStudio(result)
			return false, nil
		end
		warn(string.format("[PlayerDataService] %s falló (intento %d/%d): %s", label, attempt, MAX_RETRIES, tostring(result)))
		if attempt < MAX_RETRIES then
			task.wait(2 ^ (attempt - 1))
		end
	end
	return false, nil
end

local function buildSnapshot(player: Player): SavedPlayerData
	local loopStats = GameLoop.GetStats(player)
	local prog = ProgressionService.ExportData(player)
	local quests = QuestService.ExportData(player)

	local weaponMultAttr = player:GetAttribute("WeaponDamageMult")
	local weaponMult = if type(weaponMultAttr) == "number" and weaponMultAttr >= 1.0 then weaponMultAttr else 1.0

	local shieldBonusAttr = player:GetAttribute("ShieldMaxHPBonus")
	local shieldBonus = if type(shieldBonusAttr) == "number" and shieldBonusAttr > 0 then math.floor(shieldBonusAttr) else 0

	return {
		SchemaVersion = SCHEMA_VERSION,
		Coins = math.max(0, math.floor(loopStats.Coins or 0)),
		Kills = math.max(0, math.floor(loopStats.Kills or 0)),
		Level = if prog then prog.Level else 1,
		XP = if prog then prog.XP else 0,
		StatPoints = if prog then prog.StatPoints else 0,
		Stats = if prog
			then {
				Vitality = prog.Stats.Vitality,
				Stamina = prog.Stats.Stamina,
				Defense = prog.Stats.Defense,
				SkillPower = prog.Stats.SkillPower,
			}
			else {
				Vitality = 0,
				Stamina = 0,
				Defense = 0,
				SkillPower = 0,
			},
		Skills = if prog
			then {
				Q = prog.Skills.Q,
				E = prog.Skills.E,
				R = prog.Skills.R,
			}
			else {
				Q = 0,
				E = 0,
				R = 0,
			},
		WeaponDamageMult = weaponMult,
		ShieldMaxHPBonus = shieldBonus,
		HasLanternKey = player:GetAttribute("HasLanternKey") == true,
		DefeatedArchonBoss = player:GetAttribute("DefeatedArchonBoss") == true,
		Quests = quests,
		LastSavedAt = os.time(),
	}
end

local function applySnapshot(player: Player, raw: { [string]: any })
	-- 1. Atributos permanentes primero (para que ProgressionService calcule MaxHP con ShieldMaxHPBonus incluido)
	if type(raw.WeaponDamageMult) == "number" and raw.WeaponDamageMult >= 1.0 then
		player:SetAttribute("WeaponDamageMult", raw.WeaponDamageMult)
	end
	if type(raw.ShieldMaxHPBonus) == "number" and raw.ShieldMaxHPBonus > 0 then
		player:SetAttribute("ShieldMaxHPBonus", math.floor(raw.ShieldMaxHPBonus))
	end
	if raw.HasLanternKey == true then
		player:SetAttribute("HasLanternKey", true)
	end
	if raw.DefeatedArchonBoss == true then
		player:SetAttribute("DefeatedArchonBoss", true)
	end

	-- 2. Monedas y bajas
	local coins = if type(raw.Coins) == "number" then raw.Coins else 0
	local kills = if type(raw.Kills) == "number" then raw.Kills else 0
	GameLoop.ApplySavedStats(player, coins, kills)

	-- 3. Progresión RPG (Nivel, XP, Puntos, Atributos, Habilidades)
	local rawStats = if type(raw.Stats) == "table" then raw.Stats else {}
	local rawSkills = if type(raw.Skills) == "table" then raw.Skills else {}
	ProgressionService.ApplySavedData(player, {
		Level = if type(raw.Level) == "number" then raw.Level else 1,
		XP = if type(raw.XP) == "number" then raw.XP else 0,
		StatPoints = if type(raw.StatPoints) == "number" then raw.StatPoints else 0,
		Stats = {
			Vitality = if type(rawStats.Vitality) == "number" then rawStats.Vitality else 0,
			Stamina = if type(rawStats.Stamina) == "number" then rawStats.Stamina else 0,
			Defense = if type(rawStats.Defense) == "number" then rawStats.Defense else 0,
			SkillPower = if type(rawStats.SkillPower) == "number" then rawStats.SkillPower else 0,
		},
		Skills = {
			Q = if type(rawSkills.Q) == "number" then rawSkills.Q else 0,
			E = if type(rawSkills.E) == "number" then rawSkills.E else 0,
			R = if type(rawSkills.R) == "number" then rawSkills.R else 0,
		},
	})

	-- 4. Misiones de Cantuña
	if type(raw.Quests) == "table" then
		QuestService.ApplySavedData(player, raw.Quests)
	end
end

function PlayerDataService.LoadPlayer(player: Player)
	if not dataStoreAvailable or not playerStore then
		return
	end
	if player.UserId <= 0 then
		return
	end

	local store = playerStore
	local key = keyFor(player)
	local ok, rawData = retryCall("GetAsync(" .. key .. ")", function()
		return store:GetAsync(key)
	end)

	if not player.Parent then
		return
	end

	if not ok then
		if dataStoreAvailable then
			warn(string.format("[PlayerDataService] No se pudieron cargar los datos de %s (%d). El guardado queda bloqueado para evitar sobrescritura.", player.Name, player.UserId))
		end
		return
	end

	loadedPlayers[player] = true

	if type(rawData) == "table" then
		applySnapshot(player, rawData :: { [string]: any })
		print(string.format("[PlayerDataService] Datos restaurados para %s (Nivel %d, %d monedas).", player.Name, tonumber((rawData :: any).Level) or 1, tonumber((rawData :: any).Coins) or 0))
	else
		print(string.format("[PlayerDataService] Nuevo cazador registrado: %s.", player.Name))
	end
end

function PlayerDataService.SavePlayer(player: Player): boolean
	if not dataStoreAvailable or not playerStore then
		return false
	end
	if not loadedPlayers[player] or player.UserId <= 0 then
		return false
	end
	if savingInProgress[player] then
		return false
	end

	savingInProgress[player] = true
	local snapshot = buildSnapshot(player)
	local store = playerStore
	local key = keyFor(player)

	local ok = retryCall("UpdateAsync(" .. key .. ")", function()
		return store:UpdateAsync(key, function(_oldData: any)
			return snapshot
		end)
	end)

	savingInProgress[player] = nil

	if ok then
		print(string.format("[PlayerDataService] Progreso guardado para %s (Nivel %d, %d monedas).", player.Name, snapshot.Level, snapshot.Coins))
	end
	return ok
end

function PlayerDataService.SaveAndUnload(player: Player)
	if loadedPlayers[player] then
		PlayerDataService.SavePlayer(player)
		loadedPlayers[player] = nil
	end
	savingInProgress[player] = nil
end

function PlayerDataService.Init()
	if initialized then
		return
	end
	initialized = true

	local ok, storeOrErr = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if ok and storeOrErr then
		playerStore = storeOrErr
		dataStoreAvailable = true
		print("[PlayerDataService] DataStoreService inicializado (" .. DATASTORE_NAME .. ").")
	else
		disableForLocalStudio(storeOrErr)
	end

	-- Autoguardado periódico cada 90 s para todos los jugadores cargados
	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL)
			if not dataStoreAvailable then
				continue
			end
			for _, plr in ipairs(Players:GetPlayers()) do
				if loadedPlayers[plr] then
					task.spawn(PlayerDataService.SavePlayer, plr)
					task.wait(0.35)
				end
			end
		end
	end)

	-- Guardado garantizado al apagar el servidor
	game:BindToClose(function()
		if not dataStoreAvailable then
			return
		end
		local pending = 0
		for _, plr in ipairs(Players:GetPlayers()) do
			if loadedPlayers[plr] then
				pending += 1
				task.spawn(function()
					PlayerDataService.SaveAndUnload(plr)
					pending -= 1
				end)
			end
		end

		local maxWait = if RunService:IsStudio() then 4.0 else 25.0
		local started = os.clock()
		while pending > 0 and (os.clock() - started) < maxWait do
			task.wait(0.1)
		end
	end)
end

return PlayerDataService
