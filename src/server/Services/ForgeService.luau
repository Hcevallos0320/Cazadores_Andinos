--!strict
-- ForgeService.luau — Forja y Ascensión EXCLUSIVA en Tiendas (Armas y Armaduras 1.0 -> 5.0)
--   - Economía unificada: Plata + Monedas para subniveles (1.0 -> 1.1 -> ... -> 1.5)
--                         Constelaciones del Abismo (1, 2, 3, 5) + Plata + Monedas para Ascensiones (X.5 -> (X+1).0)
--   - CERO bloqueo/debounce colgado: guarda atómicamente, libera siempre el lock y devuelve snapshot completo al cliente
--     para permitir mejoras consecutivas fluidas hasta 5.0.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatBalanceConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("CombatBalanceConfig"))
local WeaponConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeaponConfig"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))

local ForgeService = {}
local activeLocks: { [number]: boolean } = {}

local function getOrCreateRemoteFn(name: string): RemoteFunction
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	if not folder then
		local f = Instance.new("Folder")
		f.Name = "Remotes"
		f.Parent = ReplicatedStorage
		folder = f
	end
	local existing = folder:FindFirstChild(name)
	if existing and existing:IsA("RemoteFunction") then
		return existing
	end
	local rf = Instance.new("RemoteFunction")
	rf.Name = name
	rf.Parent = folder
	return rf
end

function ForgeService.SyncEquippedEquipmentAttributes(player: Player)
	local data = PlayerDataService.GetData(player)
	if not data then
		return
	end
	local eqW = tostring(data.EquippedWeapon or "EstoqueColonial")
	local wlMap = if type(data.WeaponLevels) == "table" then data.WeaponLevels else {}
	local wNorm = CombatBalanceConfig.NormalizeWeaponLevel(wlMap[eqW])
	player:SetAttribute("EquippedWeaponTier", wNorm.Tier)
	player:SetAttribute("EquippedWeaponSub", wNorm.Sub)

	local eqA = tostring(data.EquippedArmor or "PeregrinoParamo")
	local alMap = if type(data.ArmorLevels) == "table" then data.ArmorLevels else {}
	local aNorm = CombatBalanceConfig.NormalizeEquipmentLevel(alMap[eqA])
	local armorDef = PlayerDataService.ARMORS[eqA] or PlayerDataService.ARMORS.PeregrinoParamo
	local effA = CombatBalanceConfig.ComputeEffectiveArmorStats(armorDef, aNorm.Tier, aNorm.Sub)
	player:SetAttribute("EquippedArmorTier", aNorm.Tier)
	player:SetAttribute("EquippedArmorSub", aNorm.Sub)
	player:SetAttribute("ArmorMaxHPBonus", effA.MaxHPBonus)
	player:SetAttribute("ArmorDefenseBonus", effA.DefenseBonus)
	ProgressionService.RefreshCharacterStats(player, false)
end

ForgeService.SyncEquippedWeaponLevelAttributes = ForgeService.SyncEquippedEquipmentAttributes

export type UpgradeResult = {
	Success: boolean,
	Message: string,
	Category: string?,
	ItemId: string?,
	NewTier: number?,
	NewSub: number?,
	NewLabel: string?,
	Coins: number?,
	Silver: number?,
	Constellations: number?,
	WeaponLevels: { [string]: any }?,
	ArmorLevels: { [string]: any }?,
}

local function executeUpgradeInternal(player: Player, rawItemId: unknown, rawCategory: unknown): UpgradeResult
	if type(rawItemId) ~= "string" then
		return { Success = false, Message = "Objeto inválido." }
	end
	local itemId = rawItemId
	local category = if rawCategory == "Armor" then "Armor" else "Weapon"

	local displayName = itemId
	if category == "Weapon" then
		local wDef = WeaponConfig.WEAPONS[itemId]
		if not wDef then
			return { Success = false, Message = "Arma inválida." }
		end
		if not PlayerDataService.OwnsWeapon(player, itemId) then
			return { Success = false, Message = "Primero debes comprar esta arma." }
		end
		displayName = wDef.DisplayName
	else
		local aDef = PlayerDataService.ARMORS[itemId]
		if not aDef then
			return { Success = false, Message = "Armadura inválida." }
		end
		if not PlayerDataService.OwnsArmor(player, itemId) then
			return { Success = false, Message = "Primero debes comprar esta armadura." }
		end
		displayName = aDef.DisplayName
	end

	local data = PlayerDataService.GetData(player)
	if not data then
		return { Success = false, Message = "Datos del jugador no disponibles." }
	end

	if type(data.WeaponLevels) ~= "table" then
		data.WeaponLevels = {}
	end
	if type(data.ArmorLevels) ~= "table" then
		data.ArmorLevels = {}
	end
	if type(data.Materials) ~= "table" then
		data.Materials = { Plata = 0, Constelacion = 0 }
	end

	local levelsMap = if category == "Armor" then data.ArmorLevels else data.WeaponLevels
	local cur = CombatBalanceConfig.NormalizeEquipmentLevel(levelsMap[itemId])
	local cost = CombatBalanceConfig.GetNextEquipmentUpgrade(cur.Tier, cur.Sub)
	if not cost then
		return {
			Success = false,
			Message = string.format("%s ya alcanzó el Nivel Máximo (5.0).", displayName),
			Category = category,
			ItemId = itemId,
			NewTier = cur.Tier,
			NewSub = cur.Sub,
			NewLabel = "5.0",
			Coins = GameLoop.GetStats(player).Coins,
			Silver = math.max(0, math.floor(tonumber(data.Materials.Plata) or 0)),
			Constellations = math.max(0, math.floor(tonumber(data.Materials.Constelacion) or 0)),
			WeaponLevels = data.WeaponLevels,
			ArmorLevels = data.ArmorLevels,
		}
	end

	-- 1. Validar Constelaciones del Abismo (solo en Ascensiones X.5 -> (X+1).0)
	local curConst = math.max(0, math.floor(tonumber(data.Materials.Constelacion) or 0))
	if cost.Constellations > 0 and curConst < cost.Constellations then
		return {
			Success = false,
			Message = string.format("Necesitas %d Constelación(es) del Abismo (tienes %d).", cost.Constellations, curConst),
			Category = category,
			ItemId = itemId,
		}
	end

	-- 2. Validar Plata (material normal unificado)
	local curSilver = math.max(0, math.floor(tonumber(data.Materials.Plata) or 0))
	if curSilver < cost.Silver then
		return {
			Success = false,
			Message = string.format("Necesitas %d de Plata (tienes %d).", cost.Silver, curSilver),
			Category = category,
			ItemId = itemId,
		}
	end

	-- 3. Validar y descontar Monedas
	local loopCoins = GameLoop.GetStats(player).Coins
	local dataCoins = math.max(0, math.floor(tonumber(data.Coins) or 0))
	local availableCoins = math.max(loopCoins, dataCoins)
	if availableCoins < cost.Coins then
		return {
			Success = false,
			Message = string.format("Necesitas %d Monedas (tienes %d).", cost.Coins, availableCoins),
			Category = category,
			ItemId = itemId,
		}
	end

	if loopCoins < availableCoins then
		GameLoop.ApplySavedStats(player, availableCoins, GameLoop.GetStats(player).Kills)
	end
	if not GameLoop.SpendCoins(player, cost.Coins) then
		return { Success = false, Message = "Monedas insuficientes.", Category = category, ItemId = itemId }
	end

	-- 4. Descontar Plata y Constelaciones del Abismo atómicamente
	data.Materials.Plata = curSilver - cost.Silver
	if cost.Constellations > 0 then
		data.Materials.Constelacion = curConst - cost.Constellations
	end

	-- 5. Incrementar Sub (0..5) y al pasar de 5 subir Tier += 1 con Sub = 0 hasta 5.0
	local nextLevel = { Tier = cost.NextTier, Sub = cost.NextSub }
	levelsMap[itemId] = nextLevel
	data.Coins = math.max(0, GameLoop.GetStats(player).Coins)
	PlayerDataService.CommitData(player, data)
	PlayerDataService.SyncUI(player)

	-- Actualizar atributos de combate/vida en tiempo real
	ForgeService.SyncEquippedEquipmentAttributes(player)
	task.spawn(PlayerDataService.ForceSave, player)

	local actionWord = if cost.IsAscension then "¡ASCENDIDO" else "¡FORJADO"
	return {
		Success = true,
		Category = category,
		ItemId = itemId,
		NewTier = nextLevel.Tier,
		NewSub = nextLevel.Sub,
		NewLabel = cost.NextLabel,
		Coins = data.Coins,
		Silver = data.Materials.Plata,
		Constellations = data.Materials.Constelacion,
		WeaponLevels = data.WeaponLevels,
		ArmorLevels = data.ArmorLevels,
		Message = string.format("%s %s → Nvl %s!", actionWord, displayName, cost.NextLabel),
	}
end

function ForgeService.TryUpgradeEquipment(player: Player, rawItemId: unknown, rawCategory: unknown): UpgradeResult
	local uid = player.UserId
	if activeLocks[uid] then
		return { Success = false, Message = "Procesando mejora anterior..." }
	end
	activeLocks[uid] = true
	local ok, result = pcall(executeUpgradeInternal, player, rawItemId, rawCategory)
	-- SIEMPRE liberar lock para que jamás quede bloqueada una segunda mejora
	activeLocks[uid] = nil
	if ok and type(result) == "table" then
		return result :: UpgradeResult
	end
	warn("[ForgeService] Error al forjar:", tostring(result))
	return { Success = false, Message = "Error interno al forjar. Intenta de nuevo." }
end

function ForgeService.TryUpgradeWeapon(player: Player, rawWeaponId: unknown): UpgradeResult
	return ForgeService.TryUpgradeEquipment(player, rawWeaponId, "Weapon")
end

function ForgeService.Init()
	local rf = getOrCreateRemoteFn("UpgradeWeapon")
	rf.OnServerInvoke = function(player: Player, rawItemId: unknown, rawCategory: unknown)
		return ForgeService.TryUpgradeEquipment(player, rawItemId, rawCategory)
	end
	local rfAlias = getOrCreateRemoteFn("UpgradeEquipment")
	rfAlias.OnServerInvoke = function(player: Player, rawItemId: unknown, rawCategory: unknown)
		return ForgeService.TryUpgradeEquipment(player, rawItemId, rawCategory)
	end
	print("[ForgeService] Forja & Ascensión (Armas y Armaduras 1.0 -> 5.0 con Plata + Constelaciones del Abismo) activa.")
end

return ForgeService
