--!strict
-- ArmorService.luau — Gestión en servidor de las 9 Armaduras (6 Comunes desbloqueables + 3 Premium Robux)
--   - Montaje 3D articulado sobre el personaje R15 (Head, UpperTorso, LowerTorso, LeftUpperArm, RightUpperArm)
--   - Estadísticas reales + pasivas situacionales equilibradas + integración con MarketplaceService (GamePass / Robux)

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ArmorCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArmorCatalog"))
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))

local ArmorService = {}

type PlayerArmorState = {
	Unlocked: { [string]: boolean },
	Equipped: string, -- "" = sin armadura equipada
}

local stateByPlayer: { [Player]: PlayerArmorState } = {}

local function getState(player: Player): PlayerArmorState
	local st = stateByPlayer[player]
	if not st then
		st = {
			Unlocked = {},
			Equipped = "",
		}
		stateByPlayer[player] = st
	end
	return st
end

local function checkAutoUnlocks(player: Player, st: PlayerArmorState)
	local lvl = ProgressionService.GetLevel(player)
	local kills = GameLoop.GetStats(player).Kills

	if lvl >= 2 then
		st.Unlocked["Armor_01_RondadorQuito"] = true
	end
	if player:GetAttribute("Quest_MissingStone") == "Completed" then
		st.Unlocked["Armor_02_GuerreroCaranqui"] = true
	end
	if kills >= 20 then
		st.Unlocked["Armor_03_TercioReal"] = true
	end
	if player:GetAttribute("HasLanternKey") == true or player:GetAttribute("DefeatedSupayChaman") == true then
		st.Unlocked["Armor_04_ChamanYachak"] = true
	end
	if player:GetAttribute("DefeatedLaTunda") == true then
		st.Unlocked["Armor_05_InquisidorVoto"] = true
	end
	if player:GetAttribute("DefeatedArchonBoss") == true then
		st.Unlocked["Armor_06_CaciqueAbismo"] = true
	end

	-- Verificar propiedad de GamePass real para las 3 armaduras Premium si ya tienen GamePassId > 0
	for _, def in ipairs(ArmorCatalog.List) do
		if def.Tier == "Premium" and def.GamePassId and def.GamePassId > 0 and not st.Unlocked[def.Id] and player.UserId > 0 then
			local passId = def.GamePassId
			local ok, owns = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
			end)
			if ok and owns then
				st.Unlocked[def.Id] = true
			end
		end
	end
end

local function syncToClient(player: Player)
	local st = getState(player)
	checkAutoUnlocks(player, st)
	local unlockedList: { string } = {}
	for id, v in pairs(st.Unlocked) do
		if v then
			table.insert(unlockedList, id)
		end
	end
	Remotes.Get("ArmorSync"):FireClient(player, {
		Unlocked = unlockedList,
		Equipped = st.Equipped,
	})
end

local function clearArmorVisuals(char: Model)
	local old = char:FindFirstChild("EquippedArmor3D")
	if old then
		old:Destroy()
	end
end

local function attachArmorVisuals(player: Player, armorId: string)
	local char = player.Character
	if not char then
		return
	end
	clearArmorVisuals(char)

	if armorId == "" then
		return
	end
	local def = ArmorCatalog.Get(armorId)
	if not def then
		return
	end

	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local armorsFolder = assets and assets:FindFirstChild("Armors")
	local tpl = (armorsFolder and armorsFolder:FindFirstChild(armorId))
		or (assets and assets:FindFirstChild(armorId))

	local container = Instance.new("Model")
	container.Name = "EquippedArmor3D"
	container.Parent = char

	local upperTorso = (char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")) :: BasePart?
	if def.Tier == "Premium" and upperTorso then
		local aura = Instance.new("PointLight")
		aura.Name = "PremiumArmorAura"
		aura.Color = Color3.fromRGB(def.AccentColor[1], def.AccentColor[2], def.AccentColor[3])
		aura.Brightness = 1.6
		aura.Range = 11
		aura.Parent = upperTorso
		container.Destroying:Connect(function()
			if aura.Parent then
				aura:Destroy()
			end
		end)
	end

	if not tpl then
		return
	end

	local clone = tpl:Clone()
	local scaleFactor = 1.0
	if upperTorso then
		-- En Blender el peto mide ~0.42 m de alto; en R15 UpperTorso.Size.Y suele ser ~1.6–2.0 studs
		local chestSample = clone:FindFirstChild("Chest_UpperTorso", true) :: BasePart?
		if chestSample and chestSample:IsA("BasePart") and chestSample.Size.Y > 0.05 then
			local rawH = math.max(chestSample.Size.Y, chestSample.Size.Z)
			if rawH < 1.2 then
				scaleFactor = (upperTorso.Size.Y * 1.08) / 0.42
			end
		end
	end
	if clone:IsA("Model") and math.abs(scaleFactor - 1.0) > 0.05 then
		clone:ScaleTo(scaleFactor)
	end

	local limbMap: { [string]: BasePart? } = {
		Helmet_Head = char:FindFirstChild("Head") :: BasePart?,
		HelmetRunes_Emissive = char:FindFirstChild("Head") :: BasePart?,
		Chest_UpperTorso = upperTorso,
		ArmorRunes_Emissive = upperTorso,
		Belt_LowerTorso = (char:FindFirstChild("LowerTorso") or upperTorso) :: BasePart?,
		Pauldron_LeftUpperArm = (char:FindFirstChild("LeftUpperArm") or char:FindFirstChild("Left Arm")) :: BasePart?,
		Pauldron_RightUpperArm = (char:FindFirstChild("RightUpperArm") or char:FindFirstChild("Right Arm")) :: BasePart?,
	}

	-- Alinear piezas emisivas relativas a su pieza padre antes de soldar
	local chestPart = clone:FindFirstChild("Chest_UpperTorso", true) :: BasePart?
	local headPart = clone:FindFirstChild("Helmet_Head", true) :: BasePart?
	local chestRel: CFrame? = nil
	local headRel: CFrame? = nil
	local chestEmit = clone:FindFirstChild("ArmorRunes_Emissive", true) :: BasePart?
	local headEmit = clone:FindFirstChild("HelmetRunes_Emissive", true) :: BasePart?
	if chestPart and chestEmit then
		chestRel = chestPart.CFrame:ToObjectSpace(chestEmit.CFrame)
	end
	if headPart and headEmit then
		headRel = headPart.CFrame:ToObjectSpace(headEmit.CFrame)
	end

	for partName, targetLimb in pairs(limbMap) do
		local piece = clone:FindFirstChild(partName, true)
		if piece and piece:IsA("BasePart") and targetLimb then
			piece.Anchored = false
			piece.CanCollide = false
			piece.CanQuery = false
			piece.Massless = true

			if string.find(partName, "Emissive", 1, true) then
				local sa = piece:FindFirstChildOfClass("SurfaceAppearance")
				if sa then sa:Destroy() end
				if piece:IsA("MeshPart") then piece.TextureID = "" end
				piece.Color = Color3.fromRGB(def.AccentColor[1], def.AccentColor[2], def.AccentColor[3])
				piece.Material = Enum.Material.Neon
			end

			if partName == "ArmorRunes_Emissive" and chestRel then
				piece.CFrame = targetLimb.CFrame * chestRel
			elseif partName == "HelmetRunes_Emissive" and headRel then
				piece.CFrame = targetLimb.CFrame * headRel
			elseif partName == "Helmet_Head" then
				piece.CFrame = targetLimb.CFrame * CFrame.new(0, 0.25, 0)
			else
				piece.CFrame = targetLimb.CFrame
			end

			piece.Parent = container
			local w = Instance.new("WeldConstraint")
			w.Part0 = targetLimb
			w.Part1 = piece
			w.Parent = piece
		end
	end

	clone:Destroy()
end

local function applyArmorAttributes(player: Player, armorId: string)
	local def = if armorId ~= "" then ArmorCatalog.Get(armorId) else nil
	local hpBonus = if def then def.Stats.BonusHP else 0
	local defBonus = if def then def.Stats.BonusDefense else 0
	player:SetAttribute("EquippedArmor", armorId)
	player:SetAttribute("ArmorBonusHP", hpBonus)
	player:SetAttribute("ArmorMaxHPBonus", hpBonus)
	player:SetAttribute("ArmorBonusStamina", if def then def.Stats.BonusStamina else 0)
	player:SetAttribute("ArmorBonusDefense", defBonus)
	player:SetAttribute("ArmorDefenseBonus", defBonus)
	player:SetAttribute("ArmorBonusSkillDmg", if def then def.Stats.BonusSkillDmg else 0)
	player:SetAttribute("ArmorSkillCDR", if def then def.Stats.SkillCooldownReduction else 0)
	ProgressionService.RefreshCharacterStats(player, false)
	attachArmorVisuals(player, armorId)

	-- Sincronizar también con ServerStorage.PlayerDataAPI (DataStoreManager)
	local api = game:GetService("ServerStorage"):FindFirstChild("PlayerDataAPI")
	local getFn = api and api:FindFirstChild("GetData")
	local commitFn = api and api:FindFirstChild("CommitData")
	if getFn and getFn:IsA("BindableFunction") and commitFn and commitFn:IsA("BindableFunction") then
		local data = getFn:Invoke(player)
		if type(data) == "table" then
			data.EquippedArmor = if armorId ~= "" then armorId else "PeregrinoParamo"
			if type(data.OwnedArmors) ~= "table" then
				data.OwnedArmors = { "PeregrinoParamo" }
			end
			local st = stateByPlayer[player]
			if st then
				for unlockedId, isOwned in pairs(st.Unlocked) do
					if isOwned then
						local found = false
						for _, existing in ipairs(data.OwnedArmors) do
							if existing == unlockedId then
								found = true
								break
							end
						end
						if not found then
							table.insert(data.OwnedArmors, unlockedId)
						end
					end
				end
			end
			commitFn:Invoke(player, data)
		end
	end
end

-- ============================================================================
-- API PÚBLICA
-- ============================================================================

function ArmorService.InitPlayer(player: Player)
	local st = getState(player)
	checkAutoUnlocks(player, st)

	player.CharacterAdded:Connect(function()
		task.wait(0.25)
		local cur = stateByPlayer[player]
		if cur and cur.Equipped ~= "" then
			attachArmorVisuals(player, cur.Equipped)
		end
	end)

	syncToClient(player)
end

function ArmorService.CleanupPlayer(player: Player)
	stateByPlayer[player] = nil
end

function ArmorService.ExportData(player: Player): ({ string }, string)
	local st = getState(player)
	checkAutoUnlocks(player, st)
	local list: { string } = {}
	for id, v in pairs(st.Unlocked) do
		if v then
			table.insert(list, id)
		end
	end
	return list, st.Equipped
end

function ArmorService.ApplySavedData(player: Player, unlockedList: { string }?, equippedId: string?)
	local st = getState(player)
	if type(unlockedList) == "table" then
		for _, id in ipairs(unlockedList) do
			if type(id) == "string" and ArmorCatalog.Get(id) then
				st.Unlocked[id] = true
			end
		end
	end
	checkAutoUnlocks(player, st)
	if type(equippedId) == "string" and equippedId ~= "" and st.Unlocked[equippedId] and ArmorCatalog.Get(equippedId) then
		st.Equipped = equippedId
		applyArmorAttributes(player, equippedId)
	else
		applyArmorAttributes(player, "")
	end
	syncToClient(player)
end

function ArmorService.GrantUnlock(player: Player, armorId: string)
	local def = ArmorCatalog.Get(armorId)
	if not def then
		return
	end
	local st = getState(player)
	if st.Unlocked[armorId] then
		return
	end
	st.Unlocked[armorId] = true
	syncToClient(player)
	Remotes.Get("VendorNotify"):FireClient(player, {
		Text = string.format("¡Armadura Desbloqueada: %s! (Ábrela con [K])", def.Name),
		Success = true,
	})
end

function ArmorService.Init()
	Remotes.Get("ArmorAction").OnServerEvent:Connect(function(player: Player, payload: unknown)
		if type(payload) ~= "table" then
			return
		end
		local req = payload :: { Action: unknown, ArmorId: unknown }
		local action = req.Action
		local armorId = req.ArmorId
		local st = getState(player)
		checkAutoUnlocks(player, st)
		local notify = Remotes.Get("VendorNotify")

		if action == "RequestSync" then
			syncToClient(player)
			return
		end

		if action == "Unequip" then
			st.Equipped = ""
			applyArmorAttributes(player, "")
			syncToClient(player)
			notify:FireClient(player, { Text = "Armadura desequipada.", Success = true })
			return
		end

		if type(armorId) ~= "string" then
			return
		end
		local def = ArmorCatalog.Get(armorId)
		if not def then
			return
		end

		if action == "Equip" then
			if not st.Unlocked[armorId] then
				notify:FireClient(player, { Text = "Aún no has desbloqueado esta armadura.", Success = false })
				return
			end
			st.Equipped = armorId
			applyArmorAttributes(player, armorId)
			syncToClient(player)
			notify:FireClient(player, {
				Text = string.format("¡Equipaste %s!", def.Name),
				Success = true,
			})
		elseif action == "UnlockCoins" and def.Tier == "Common" and def.CoinCost then
			if st.Unlocked[armorId] then
				return
			end
			if not GameLoop.SpendCoins(player, def.CoinCost) then
				notify:FireClient(player, {
					Text = string.format("Necesitas %d monedas para desbloquear %s.", def.CoinCost, def.Name),
					Success = false,
				})
				return
			end
			st.Unlocked[armorId] = true
			st.Equipped = armorId
			applyArmorAttributes(player, armorId)
			syncToClient(player)
			notify:FireClient(player, {
				Text = string.format("¡Desbloqueaste y equipaste %s!", def.Name),
				Success = true,
			})
		elseif action == "BuyPremium" and def.Tier == "Premium" then
			if st.Unlocked[armorId] then
				st.Equipped = armorId
				applyArmorAttributes(player, armorId)
				syncToClient(player)
				return
			end
			if def.GamePassId and def.GamePassId > 0 then
				MarketplaceService:PromptGamePassPurchase(player, def.GamePassId)
			elseif RunService:IsStudio() then
				-- Modo Prueba en Roblox Studio cuando GamePassId aún es 0
				st.Unlocked[armorId] = true
				st.Equipped = armorId
				applyArmorAttributes(player, armorId)
				syncToClient(player)
				notify:FireClient(player, {
					Text = string.format("[Modo Prueba Studio] ¡%s desbloqueada y equipada!", def.Name),
					Success = true,
				})
			else
				notify:FireClient(player, {
					Text = "Configura el GamePassId real en ArmorCatalog.luau al publicar en Roblox.",
					Success = false,
				})
			end
		end
	end)

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, gamePassId: number, wasPurchased: boolean)
		if not wasPurchased or not player or not player.Parent then
			return
		end
		for _, def in ipairs(ArmorCatalog.List) do
			if def.Tier == "Premium" and def.GamePassId == gamePassId then
				local st = getState(player)
				st.Unlocked[def.Id] = true
				st.Equipped = def.Id
				applyArmorAttributes(player, def.Id)
				syncToClient(player)
				Remotes.Get("VendorNotify"):FireClient(player, {
					Text = string.format("¡Compra completada! %s equipada.", def.Name),
					Success = true,
				})
				break
			end
		end
	end)
end

return ArmorService
