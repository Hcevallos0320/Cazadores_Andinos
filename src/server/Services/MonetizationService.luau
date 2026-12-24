--!strict
-- MonetizationService.luau — Gestión en servidor de Gamepasses, ProcessReceipt (idempotente en DataStore)
-- y Canje de Códigos Promocionales (RedeemPromoCode) de uso único por jugador.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RobuxShopConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("RobuxShopConfig"))
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local CombatService = require(script.Parent.Parent:WaitForChild("CombatService"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))

local MonetizationService = {}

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

local function grantRobuxWeapon(player: Player, rw: RobuxShopConfig.RobuxWeaponDef, autoEquip: boolean, notifyPlayer: boolean): boolean
	if not player or not player.Parent then
		return false
	end
	local alreadyOwned = PlayerDataService.OwnsWeapon(player, rw.WeaponId)
	if not alreadyOwned then
		PlayerDataService.GrantWeapon(player, rw.WeaponId, autoEquip)
	elseif autoEquip then
		PlayerDataService.EquipWeapon(player, rw.WeaponId)
	end
	if autoEquip then
		pcall(function()
			CombatService.ApplyEquippedLoadout(player)
		end)
	end
	PlayerDataService.SyncUI(player)
	task.spawn(PlayerDataService.ForceSave, player)

	if notifyPlayer then
		Remotes.Get("VendorNotify"):FireClient(player, {
			Text = "¡Arma desbloqueada permanentemente: " .. rw.DisplayName .. "! Lista en tu Inventario [B] y Forja.",
			Success = true,
			Golden = true,
		})
	end
	return true
end

local function refreshPlayerGamePasses(player: Player)
	if not player or not player.Parent then
		return
	end
	for _, gp in ipairs(RobuxShopConfig.GAMEPASSES) do
		local owned = false
		if gp.GamePassId > 0 and player.UserId > 0 then
			local ok, res = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, gp.GamePassId)
			end)
			if ok and res == true then
				owned = true
			end
		end
		player:SetAttribute(gp.AttributeKey, owned)
	end

	-- Verificar GamePasses de armas en RobuxWeapons y entregarlas si faltan en DataStore
	for _, rw in ipairs(RobuxShopConfig.RobuxWeapons) do
		if rw.PurchaseType == "GamePass" and rw.AssetId > 0 and player.UserId > 0 then
			local ok, res = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, rw.AssetId)
			end)
			if ok and res == true and not PlayerDataService.OwnsWeapon(player, rw.WeaponId) then
				grantRobuxWeapon(player, rw, false, false)
			end
		end
	end
end

function MonetizationService.RedeemCode(player: Player, rawCode: unknown): { [string]: any }
	if type(rawCode) ~= "string" then
		return { Success = false, Message = "Ingresa un código válido." }
	end
	local cleaned = string.upper(string.gsub(rawCode, "%s+", ""))
	if cleaned == "" then
		return { Success = false, Message = "Escribe un código promocional." }
	end

	local codeDef = RobuxShopConfig.PROMO_CODES[cleaned]
	if not codeDef then
		return { Success = false, Message = "Código inválido o expirado." }
	end

	local data = PlayerDataService.GetData(player)
	if not data then
		return { Success = false, Message = "Cargando tus datos, intenta en un segundo." }
	end

	if type(data.RedeemedCodes) ~= "table" then
		data.RedeemedCodes = {}
	end
	if data.RedeemedCodes[cleaned] == true then
		return { Success = false, Message = "Ya canjeaste el código " .. cleaned .. "." }
	end

	-- Marcar como canjeado y acreditar recompensas atómicamente
	data.RedeemedCodes[cleaned] = true
	local rewardsText: { string } = {}
	if codeDef.Coins > 0 then
		GameLoop.AddCoins(player, codeDef.Coins)
		data.Coins = math.max(0, GameLoop.GetStats(player).Coins)
		table.insert(rewardsText, string.format("+%d Monedas", codeDef.Coins))
	end
	if codeDef.Silver > 0 then
		if type(data.Materials) ~= "table" then
			data.Materials = { Plata = 0, Constelacion = 0 }
		end
		data.Materials.Plata = math.max(0, math.floor(tonumber(data.Materials.Plata) or 0)) + codeDef.Silver
		table.insert(rewardsText, string.format("+%d Plata", codeDef.Silver))
	end
	if codeDef.Constellations > 0 then
		if type(data.Materials) ~= "table" then
			data.Materials = { Plata = 0, Constelacion = 0 }
		end
		data.Materials.Constelacion = math.max(0, math.floor(tonumber(data.Materials.Constelacion) or 0)) + codeDef.Constellations
		table.insert(rewardsText, string.format("+%d Constelaciones", codeDef.Constellations))
	end

	PlayerDataService.CommitData(player, data)
	PlayerDataService.SyncUI(player)
	task.spawn(PlayerDataService.ForceSave, player)

	local summary = "¡Código " .. cleaned .. " canjeado! Recibiste " .. table.concat(rewardsText, " y ") .. "."
	Remotes.Get("VendorNotify"):FireClient(player, {
		Text = summary,
		Success = true,
		Golden = true,
	})
	return {
		Success = true,
		Message = summary,
		Coins = data.Coins,
		Silver = if type(data.Materials) == "table" then (tonumber(data.Materials.Plata) or 0) else 0,
	}
end

local function handleProcessReceipt(receiptInfo: { [string]: any }): Enum.ProductPurchaseDecision
	local playerId = tonumber(receiptInfo.PlayerId) or 0
	local productId = tonumber(receiptInfo.ProductId) or 0
	local purchaseId = tostring(receiptInfo.PurchaseId or "")

	local player = Players:GetPlayerByUserId(playerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local data = PlayerDataService.GetData(player)
	if not data then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	-- Idempotencia estricta: evitar acreditar dos veces el mismo PurchaseId
	if type(data.ProcessedPurchaseIds) ~= "table" then
		data.ProcessedPurchaseIds = {}
	end
	if purchaseId ~= "" and data.ProcessedPurchaseIds[purchaseId] == true then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	local prod = RobuxShopConfig.GetProductByAssetId(productId)
	local robuxWeapon = if not prod then RobuxShopConfig.GetRobuxWeaponByAssetId(productId, "DevProduct") else nil
	if not prod and not robuxWeapon then
		warn("[MonetizationService] ProductId no registrado en RobuxShopConfig:", productId)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	if robuxWeapon then
		local okW, errW = pcall(function()
			if purchaseId ~= "" then
				data.ProcessedPurchaseIds[purchaseId] = true
				PlayerDataService.CommitData(player, data)
			end
			grantRobuxWeapon(player, robuxWeapon, true, true)
		end)
		if not okW then
			warn("[MonetizationService] Error entregando arma por DevProduct:", tostring(errW))
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	local ok, err = pcall(function()
		if type(data.Materials) ~= "table" then
			data.Materials = { Plata = 0, Constelacion = 0 }
		end
		if prod.RewardType == "Coins" then
			GameLoop.AddCoins(player, prod.RewardAmount)
			data.Coins = math.max(0, GameLoop.GetStats(player).Coins)
		elseif prod.RewardType == "Silver" then
			data.Materials.Plata = math.max(0, math.floor(tonumber(data.Materials.Plata) or 0)) + prod.RewardAmount
		elseif prod.RewardType == "Constellation" then
			data.Materials.Constelacion = math.max(0, math.floor(tonumber(data.Materials.Constelacion) or 0)) + prod.RewardAmount
		end
		if purchaseId ~= "" then
			data.ProcessedPurchaseIds[purchaseId] = true
		end
		PlayerDataService.CommitData(player, data)
		PlayerDataService.SyncUI(player)
		PlayerDataService.ForceSave(player)
	end)

	if not ok then
		warn("[MonetizationService] Error procesando recibo:", tostring(err))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	Remotes.Get("VendorNotify"):FireClient(player, {
		Text = "¡Gracias por tu compra! Recibiste " .. prod.Name .. ".",
		Success = true,
		Golden = true,
	})
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function MonetizationService.Init()
	local rf = getOrCreateRemoteFn("RedeemPromoCode")
	rf.OnServerInvoke = function(player: Player, rawCode: unknown)
		return MonetizationService.RedeemCode(player, rawCode)
	end

	MarketplaceService.ProcessReceipt = handleProcessReceipt

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, gamePassId: number, wasPurchased: boolean)
		if not wasPurchased or not player or not player.Parent then
			return
		end
		local gp = RobuxShopConfig.GetGamePassByAssetId(gamePassId)
		if gp then
			player:SetAttribute(gp.AttributeKey, true)
			Remotes.Get("VendorNotify"):FireClient(player, {
				Text = "¡Pase activado permanentemente: " .. gp.Name .. "!",
				Success = true,
				Golden = true,
			})
			return
		end

		local rw = RobuxShopConfig.GetRobuxWeaponByAssetId(gamePassId, "GamePass")
		if rw then
			grantRobuxWeapon(player, rw, true, true)
		end
	end)

	Players.PlayerAdded:Connect(function(player: Player)
		task.spawn(refreshPlayerGamePasses, player)
	end)
	for _, p in ipairs(Players:GetPlayers()) do
		task.spawn(refreshPlayerGamePasses, p)
	end

	RobuxShopConfig.LogAuditStatus()
	print("[MonetizationService] Tienda Robux (ProcessReceipt idempotente + Gamepasses + 3 Armas R$ + Códigos Promo) activa.")
end

return MonetizationService
