--!strict
-- VendorService.luau — Detecta globalmente mercaderes vía CollectionService
-- (Tags: PotionVendor, WeaponVendor, ShieldVendor) y Workspace.Vendors,
-- agrega ProximityPrompt, animación procedural de respiración y catálogo conectado a monedas/pociones.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local ProceduralAnimator = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ProceduralAnimator"))
local WeaponConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeaponConfig"))
local ArmorCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArmorCatalog"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))
local CombatService = require(script.Parent.Parent:WaitForChild("CombatService"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local ArmorService = require(script.Parent:WaitForChild("ArmorService"))

export type ShopItem = {
	Id: string,
	Name: string,
	Description: string,
	Substats: string?,
	Rarity: string?,
	IsRobux: boolean?,
	GamepassId: number?,
	Price: number,
	Category: string,
	Color: { number },
	WeaponId: string?,
	ArmorId: string?,
	MaterialCost: { [string]: number }?,
}

type AnimatedVendor = {
	Model: Model,
	Head: Instance?,
	Torso: Instance?,
	HeadBaseCF: CFrame?,
	TorsoBaseCF: CFrame?,
	Phase: number,
}

local VendorService = {}
local animatedVendors: { [Model]: AnimatedVendor } = {}
local registeredVendors: { [Model]: boolean } = {}
local heartbeatConn: RBXScriptConnection? = nil

local VENDOR_TITLES: { [string]: { Title: string, Prompt: string } } = {
	Potions = {
		Title = "LA BOTICA OSCURA — MERCADER DE POCIONES",
		Prompt = "Hablar con Mercader de Pociones",
	},
	Weapons = {
		Title = "LA FORJA DEL CAZADOR — TIENDA DE ARMAS",
		Prompt = "Hablar con Mercader de Armas",
	},
	Shields = {
		Title = "ARMERÍA ANDINA — TIENDA DE ARMADURAS",
		Prompt = "Hablar con Mercader de Armaduras",
	},
}

local CATALOG: { [string]: { ShopItem } } = {
	Potions = {
		{
			Id = "minor_heal",
			Name = "Poción de Curación Menor",
			Description = "Objeto consumible: recupera +45 HP al instante.",
			Price = 85,
			Category = "Potions",
			Color = { 230, 50, 50 },
		},
		{
			Id = "andean_fury",
			Name = "Elixir de Furia Andina",
			Description = "Objeto consumible: +30% daño con espada durante 20 s.",
			Price = 130,
			Category = "Potions",
			Color = { 240, 165, 43 },
		},
		{
			Id = "jungle_antidote",
			Name = "Antídoto Selvático",
			Description = "Objeto consumible: cura el Veneno Selvático de Iwia y recupera +15 HP.",
			Price = 95,
			Category = "Potions",
			Color = { 45, 235, 165 },
		},
	},
	Weapons = {
		{
			Id = "blessed_edge",
			Name = "Filo Consagrado (Mejora)",
			Description = "+15% daño permanente con cualquier arma equipada.",
			Price = 450,
			Category = "Weapons",
			Color = { 210, 180, 95 },
		},
		{
			Id = "holy_water_blessing",
			Name = "Bendición de Agua Bendita",
			Description = "+30% daño contra Aya Huma durante 35 s.",
			Price = 120,
			Category = "Weapons",
			Color = { 75, 195, 240 },
		},
		{
			Id = "skill_Q",
			Name = "[Q] Tajo del Cóndor (Habilidad)",
			Description = "Proyecta media luna dorada perforante. Compra inicial 400 M (escala por nivel).",
			Price = 400,
			Category = "Weapons",
			Color = { 255, 205, 65 },
		},
		{
			Id = "skill_E",
			Name = "[E] Golpe Sísmico Andino (Habilidad)",
			Description = "Onda expansiva AoE + empuje + aturdimiento. Compra inicial 750 M (escala por nivel).",
			Price = 750,
			Category = "Weapons",
			Color = { 255, 155, 45 },
		},
		{
			Id = "skill_R",
			Name = "[R] Furia del Volcán (Habilidad)",
			Description = "Arma en fuego volcánico 8 s (+35% daño). Compra inicial 1,200 M (escala por nivel).",
			Price = 1200,
			Category = "Weapons",
			Color = { 255, 85, 25 },
		},
	},
	Shields = {
		{
			Id = "armor_PeregrinoParamo",
			Name = "Peregrino del Páramo",
			Description = "Atuendo inicial de cuero curtido y poncho oscuro. Se puede forjar hasta Nvl 5.0.",
			Rarity = "Common",
			Price = 0,
			Category = "Shields",
			Color = { 125, 110, 96 },
			ArmorId = "PeregrinoParamo",
		},
		{
			Id = "andean_buckler",
			Name = "Escudo de Bronce Andino",
			Description = "Aumenta tu Vida Máxima en +25 HP permanentemente.",
			Rarity = "Common",
			Price = 540,
			Category = "Shields",
			Color = { 165, 130, 72 },
		},
		{
			Id = "basilica_aegis",
			Name = "Égida de la Basílica",
			Description = "Aumenta tu Vida Máxima en +50 HP permanentemente.",
			Rarity = "Rare",
			Price = 1530,
			Category = "Shields",
			Color = { 140, 65, 95 },
		},
	},
}

-- Requisitos de compra rebalanceados por rareza (Monedas + Plata + Constelaciones del Abismo) preservando 100% stats/substats de ArmorCatalog
local REAL_ARMOR_SHOP_ECONOMY: { [string]: { Rarity: string, Price: number, MaterialCost: { [string]: number } } } = {
	Armor_01_RondadorQuito = { Rarity = "Common", Price = 800, MaterialCost = { Plata = 8 } },
	Armor_02_GuerreroCaranqui = { Rarity = "Common", Price = 1000, MaterialCost = { Plata = 10 } },
	Armor_03_TercioReal = { Rarity = "Rare", Price = 2200, MaterialCost = { Plata = 20, Constelacion = 1 } },
	Armor_04_ChamanYachak = { Rarity = "Rare", Price = 2900, MaterialCost = { Plata = 26, Constelacion = 1 } },
	Armor_05_InquisidorVoto = { Rarity = "Epic", Price = 5200, MaterialCost = { Plata = 42, Constelacion = 2 } },
	Armor_06_CaciqueAbismo = { Rarity = "Epic", Price = 6500, MaterialCost = { Plata = 50, Constelacion = 3 } },
	Armor_07_IntiReySol = { Rarity = "Legendary", Price = 10500, MaterialCost = { Plata = 75, Constelacion = 4 } },
	Armor_08_ConquistadorReal = { Rarity = "Legendary", Price = 12200, MaterialCost = { Plata = 82, Constelacion = 5 } },
	Armor_09_SincretismoDemoniaco = { Rarity = "Legendary", Price = 14000, MaterialCost = { Plata = 90, Constelacion = 6 } },
}

VendorService.ARMOR_SHOP_ECONOMY = REAL_ARMOR_SHOP_ECONOMY

local function formatArmorSubstatsSummary(def: ArmorCatalog.ArmorDef): string
	local parts: { string } = {
		string.format("+%d HP", def.Stats.BonusHP),
		string.format("+%d%% Def", math.floor(def.Stats.BonusDefense * 100 + 0.5)),
	}
	if def.Stats.BonusStamina > 0 then
		table.insert(parts, string.format("+%d Estamina", def.Stats.BonusStamina))
	end
	if def.Stats.BonusSkillDmg > 0 then
		table.insert(parts, string.format("+%d%% Daño Hab.", math.floor(def.Stats.BonusSkillDmg * 100 + 0.5)))
	end
	if def.Stats.SkillCooldownReduction > 0 then
		table.insert(parts, string.format("-%d%% CD Hab.", math.floor(def.Stats.SkillCooldownReduction * 100 + 0.5)))
	end
	if #def.Passives > 0 then
		local pNames: { string } = {}
		for _, p in ipairs(def.Passives) do
			table.insert(pNames, p.Name)
		end
		table.insert(parts, "Pasivas: " .. table.concat(pNames, ", "))
	end
	return table.concat(parts, " | ")
end

-- Inyectar las 9 armaduras reales importadas desde ArmorCatalog en CATALOG.Shields manteniendo Monedas + Plata + Constelaciones
do
	local armorItems: { ShopItem } = {}
	-- Mantener PeregrinoParamo (inicial gratis) al principio
	table.insert(armorItems, CATALOG.Shields[1])
	for _, aDef in ipairs(ArmorCatalog.List) do
		local isPrem = (aDef.Tier == "Premium")
		local eco = REAL_ARMOR_SHOP_ECONOMY[aDef.Id] or { Rarity = "Rare", Price = 1250, MaterialCost = { Plata = 8 } }
		table.insert(armorItems, {
			Id = "armor_" .. aDef.Id,
			Name = aDef.Name,
			Description = aDef.Lore,
			Substats = formatArmorSubstatsSummary(aDef),
			Rarity = eco.Rarity,
			IsRobux = if isPrem then true else nil,
			GamepassId = if isPrem then (aDef.GamePassId or 0) else nil,
			Price = if isPrem then (aDef.RobuxPrice or 399) else eco.Price,
			Category = "Shields",
			Color = aDef.AccentColor,
			ArmorId = aDef.Id,
			MaterialCost = if isPrem then nil else eco.MaterialCost,
		})
	end
	-- Mantener los 2 escudos al final
	for i = 2, #CATALOG.Shields do
		table.insert(armorItems, CATALOG.Shields[i])
	end
	CATALOG.Shields = armorItems
end

local function formatMaterialCost(cost: { [string]: number }?): string
	if not cost then
		return ""
	end
	local labels: { [string]: string } = {
		Plata = "Plata",
		Constelacion = "Constelación del Abismo",
	}
	local parts: { string } = {}
	for k, v in pairs(cost) do
		table.insert(parts, string.format("%d %s", v, labels[k] or k))
	end
	table.sort(parts)
	return " | Materiales: " .. table.concat(parts, ", ")
end

-- Inyectar automáticamente las 10 armas oficiales desde WeaponConfig al inicio del catálogo de Armas
do
	local weaponItems: { ShopItem } = {}
	local testFree = WeaponConfig.TEST_FREE_MODE == true
	for _, wDef in ipairs(WeaponConfig.GetOrderedList()) do
		local c = if wDef.IsRobux then WeaponConfig.RARITY_COLORS.Celestial
			else (WeaponConfig.RARITY_COLORS[wDef.Rarity] or Color3.fromRGB(205, 165, 85))
		local matText = if testFree then "" else formatMaterialCost(wDef.MaterialCost)
		local desc = wDef.Description .. matText
		table.insert(weaponItems, {
			Id = "weapon_" .. wDef.Id,
			Name = wDef.DisplayName,
			Description = desc,
			Substats = wDef.SubstatSummary,
			Rarity = wDef.Rarity,
			IsRobux = wDef.IsRobux,
			GamepassId = if testFree then 0 else wDef.GamepassId,
			Price = if testFree then 0 else wDef.Price,
			Category = "Weapons",
			Color = { math.floor(c.R * 255), math.floor(c.G * 255), math.floor(c.B * 255) },
			WeaponId = wDef.Id,
			MaterialCost = if testFree then nil else wDef.MaterialCost,
		})
	end
	for _, extra in ipairs(CATALOG.Weapons) do
		table.insert(weaponItems, extra)
	end
	CATALOG.Weapons = weaponItems
end

local function findItemById(itemId: string): ShopItem?
	for _, list in pairs(CATALOG) do
		for _, item in ipairs(list) do
			if item.Id == itemId then
				return item
			end
		end
	end
	return nil
end

local function resolveBasePart(inst: Instance?): BasePart?
	if not inst then
		return nil
	end
	if inst:IsA("BasePart") then
		return inst
	end
	return inst:FindFirstChildWhichIsA("BasePart", true)
end

local TAG_TO_TYPE: { [string]: string } = {
	PotionVendor = "Potions",
	WeaponVendor = "Weapons",
	ShieldVendor = "Shields",
}

local TYPE_TO_TAG: { [string]: string } = {
	Potions = "PotionVendor",
	Weapons = "WeaponVendor",
	Shields = "ShieldVendor",
}

local function inferVendorType(model: Model): string?
	-- 1. Prioridad: Tags globales de CollectionService
	for tag, vType in pairs(TAG_TO_TYPE) do
		if CollectionService:HasTag(model, tag) then
			model:SetAttribute("VendorType", vType)
			return vType
		end
	end
	-- 2. Atributo VendorType explícito
	local attr = model:GetAttribute("VendorType")
	if type(attr) == "string" and CATALOG[attr] then
		local tag = TYPE_TO_TAG[attr]
		if tag and not CollectionService:HasTag(model, tag) then
			CollectionService:AddTag(model, tag)
		end
		return attr
	end
	-- 3. Inferencia por nombre
	local lower = string.lower(model.Name)
	local inferred: string? = nil
	if string.find(lower, "potion", 1, true) or string.find(lower, "botica", 1, true) or string.find(lower, "chaman", 1, true) then
		inferred = "Potions"
	elseif string.find(lower, "weapon", 1, true) or string.find(lower, "forja", 1, true) or string.find(lower, "arma", 1, true) or string.find(lower, "espadachin", 1, true) then
		inferred = "Weapons"
	elseif string.find(lower, "shield", 1, true) or string.find(lower, "armor", 1, true) or string.find(lower, "escudo", 1, true) or string.find(lower, "monja", 1, true) then
		inferred = "Shields"
	end
	if inferred then
		model:SetAttribute("VendorType", inferred)
		local tag = TYPE_TO_TAG[inferred]
		if tag and not CollectionService:HasTag(model, tag) then
			CollectionService:AddTag(model, tag)
		end
		return inferred
	end
	return nil
end

local function emitPotionBurst(char: Model, colorA: Color3, colorB: Color3)
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "PotionEffectFX"
	emitter.Color = ColorSequence.new(colorA, colorB)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.7),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Lifetime = NumberRange.new(0.45, 0.85)
	emitter.Speed = NumberRange.new(4, 10)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = 0
	emitter.Parent = root
	emitter:Emit(24)
	Debris:AddItem(emitter, 1.1)
end

-- Entrega una poción consumible como Tool en el inventario del jugador
local function giveConsumablePotion(player: Player, itemId: string, toolName: string, bottleColor: Color3)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return
	end

	local tool = Instance.new("Tool")
	tool.Name = toolName
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	tool.GripPos = Vector3.new(0, -0.35, 0)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Shape = Enum.PartType.Ball
	handle.Size = Vector3.new(0.75, 0.9, 0.75)
	handle.Color = bottleColor
	handle.Material = Enum.Material.Neon
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool

	local used = false
	tool.Activated:Connect(function()
		if used then
			return
		end
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not char or not hum or hum.Health <= 0 then
			return
		end
		used = true

		local notify = Remotes.Get("VendorNotify")
		if itemId == "minor_heal" then
			hum.Health = math.min(hum.MaxHealth, hum.Health + 45)
			emitPotionBurst(char, Color3.fromRGB(85, 240, 120), Color3.fromRGB(235, 65, 65))
			notify:FireClient(player, {
				Text = "+45 HP recuperados (Poción de Curación Menor)",
				Success = true,
			})
		elseif itemId == "andean_fury" then
			player:SetAttribute("FuryBuffEnd", os.clock() + 20)
			emitPotionBurst(char, Color3.fromRGB(255, 175, 45), Color3.fromRGB(235, 45, 35))
			notify:FireClient(player, {
				Text = "¡Furia Andina activa! +30% daño con espada por 20 s",
				Success = true,
			})
		elseif itemId == "jungle_antidote" then
			player:SetAttribute("JunglePoison", false)
			player:SetAttribute("IwiaPoisonEnd", 0)
			local root = char:FindFirstChild("HumanoidRootPart")
			if root then
				local fx = root:FindFirstChild("JunglePoisonFX")
				if fx then
					fx:Destroy()
				end
			end
			hum.Health = math.min(hum.MaxHealth, hum.Health + 15)
			emitPotionBurst(char, Color3.fromRGB(45, 245, 175), Color3.fromRGB(140, 255, 245))
			notify:FireClient(player, {
				Text = "¡Antídoto Selvático consumido! Purificaste el Veneno Selvático (+15 HP)",
				Success = true,
			})
		end

		PlayerDataService.AddPotion(player, itemId, -1)
		tool:Destroy()
	end)

	tool.Parent = backpack
end

function VendorService.RestoreSavedPotions(player: Player)
	local data = PlayerDataService.GetData(player)
	if not data or type(data.Potions) ~= "table" then
		return
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return
	end
	local potionDefs = {
		{ Id = "minor_heal", Name = "Poción de Curación Menor", Color = Color3.fromRGB(230, 50, 50) },
		{ Id = "andean_fury", Name = "Elixir de Furia Andina", Color = Color3.fromRGB(240, 165, 43) },
		{ Id = "jungle_antidote", Name = "Antídoto Selvático", Color = Color3.fromRGB(45, 235, 165) },
	}
	for _, pDef in ipairs(potionDefs) do
		local savedCount = math.clamp(math.floor(tonumber(data.Potions[pDef.Id]) or 0), 0, 10)
		local existingCount = 0
		for _, t in ipairs(backpack:GetChildren()) do
			if t:IsA("Tool") and t.Name == pDef.Name then
				existingCount += 1
			end
		end
		if player.Character then
			for _, t in ipairs(player.Character:GetChildren()) do
				if t:IsA("Tool") and t.Name == pDef.Name then
					existingCount += 1
				end
			end
		end
		for _ = existingCount + 1, savedCount do
			giveConsumablePotion(player, pDef.Id, pDef.Name, pDef.Color)
		end
	end
end

local function buildVendorPayload(player: Player, vendorType: string, refreshOnly: boolean): { [string]: any }
	local info = VENDOR_TITLES[vendorType] or { Title = "MERCADER", Prompt = "Hablar" }
	local stats = GameLoop.GetStats(player)
	local data = PlayerDataService.GetData(player)
	local mats = if data and type(data.Materials) == "table" then data.Materials else {}
	local eqWeapon = tostring(player:GetAttribute("EquippedWeapon") or "EstoqueColonial")
	local eqArmor = tostring(player:GetAttribute("EquippedArmor") or "PeregrinoParamo")
	local enriched: { any } = {}
	for _, it in ipairs(CATALOG[vendorType] or {}) do
		local owned = false
		local equipped = false
		if it.WeaponId then
			owned = PlayerDataService.OwnsWeapon(player, it.WeaponId)
			equipped = (eqWeapon == it.WeaponId)
		elseif it.ArmorId then
			owned = PlayerDataService.OwnsArmor(player, it.ArmorId)
			equipped = (eqArmor == it.ArmorId)
		end
		table.insert(enriched, {
			Id = it.Id,
			Name = it.Name,
			Description = it.Description,
			Substats = it.Substats,
			Rarity = it.Rarity,
			IsRobux = it.IsRobux,
			Owned = owned,
			Equipped = equipped,
			Price = it.Price,
			Color = it.Color,
			WeaponId = it.WeaponId,
			ArmorId = it.ArmorId,
			MaterialCost = it.MaterialCost,
		})
	end
	return {
		VendorType = vendorType,
		Title = info.Title,
		RefreshOnly = refreshOnly,
		Coins = stats.Coins,
		Silver = math.max(0, math.floor(tonumber(mats.Plata) or 0)),
		Constellations = math.max(0, math.floor(tonumber(mats.Constelacion) or 0)),
		EquippedWeapon = eqWeapon,
		EquippedArmor = eqArmor,
		OwnedWeapons = if data and type(data.OwnedWeapons) == "table" then data.OwnedWeapons else { "EstoqueColonial" },
		OwnedArmors = if data and type(data.OwnedArmors) == "table" then data.OwnedArmors else { "PeregrinoParamo" },
		WeaponLevels = if data and type(data.WeaponLevels) == "table" then data.WeaponLevels else {},
		ArmorLevels = if data and type(data.ArmorLevels) == "table" then data.ArmorLevels else {},
		Items = enriched,
	}
end

local function handlePurchase(player: Player, rawItemId: unknown)
	if type(rawItemId) ~= "string" then
		return
	end
	local notify = Remotes.Get("VendorNotify")

	-- Habilidades especiales comprables y mejorables (Nivel 1 al 5) validadas por ProgressionService
	if rawItemId == "skill_Q" or rawItemId == "skill_E" or rawItemId == "skill_R" then
		local skillKey = string.sub(rawItemId, 7, 7)
		local ok, msg = ProgressionService.BuyOrUpgradeSkill(player, skillKey, false)
		if ok then
			task.spawn(PlayerDataService.ForceSave, player)
			Remotes.Get("VendorOpen"):FireClient(player, buildVendorPayload(player, "Weapons", true))
		end
		notify:FireClient(player, { Text = msg, Success = ok })
		return
	end

	local item = findItemById(rawItemId)
	if not item then
		return
	end

	-- Si el jugador ya posee esta arma o armadura, equiparla directo sin cobrar de nuevo
	if item.WeaponId and PlayerDataService.OwnsWeapon(player, item.WeaponId) then
		PlayerDataService.EquipWeapon(player, item.WeaponId)
		CombatService.ApplyEquippedLoadout(player)
		task.spawn(PlayerDataService.ForceSave, player)
		Remotes.Get("VendorOpen"):FireClient(player, buildVendorPayload(player, "Weapons", true))
		notify:FireClient(player, { Text = "Arma equipada: " .. item.Name, Success = true })
		return
	end
	if item.ArmorId and PlayerDataService.OwnsArmor(player, item.ArmorId) then
		PlayerDataService.EquipArmor(player, item.ArmorId)
		CombatService.ApplyEquippedLoadout(player)
		task.spawn(PlayerDataService.ForceSave, player)
		Remotes.Get("VendorOpen"):FireClient(player, buildVendorPayload(player, "Shields", true))
		notify:FireClient(player, { Text = "Armadura equipada: " .. item.Name, Success = true })
		return
	end

	-- Armas y Armaduras Premium ROBUX (nunca se compran con monedas normales)
	if item.IsRobux then
		local gpId = tonumber(item.GamepassId) or 0
		if item.WeaponId then
			if gpId > 0 then
				local okPass, ownsPass = pcall(function()
					return MarketplaceService:UserOwnsGamePassAsync(player.UserId, gpId)
				end)
				if okPass and ownsPass then
					PlayerDataService.GrantWeapon(player, item.WeaponId, true)
					CombatService.ApplyEquippedLoadout(player)
					task.spawn(PlayerDataService.ForceSave, player)
					Remotes.Get("VendorOpen"):FireClient(player, buildVendorPayload(player, "Weapons", true))
					notify:FireClient(player, { Text = "¡Arma Celestial equipada: " .. item.Name .. "!", Success = true })
				else
					MarketplaceService:PromptGamePassPurchase(player, gpId)
				end
			elseif RunService:IsStudio() then
				PlayerDataService.GrantWeapon(player, item.WeaponId, true)
				CombatService.ApplyEquippedLoadout(player)
				task.spawn(PlayerDataService.ForceSave, player)
				Remotes.Get("VendorOpen"):FireClient(player, buildVendorPayload(player, "Weapons", true))
				notify:FireClient(player, { Text = "[Modo Prueba Studio] ¡Arma Celestial equipada: " .. item.Name .. "!", Success = true })
			else
				notify:FireClient(player, { Text = "Próximamente disponible con Robux al publicar el GamePass.", Success = false })
			end
			return
		elseif item.ArmorId then
			if gpId > 0 then
				local okPass, ownsPass = pcall(function()
					return MarketplaceService:UserOwnsGamePassAsync(player.UserId, gpId)
				end)
				if okPass and ownsPass then
					PlayerDataService.GrantArmor(player, item.ArmorId, true)
					ArmorService.GrantUnlock(player, item.ArmorId)
					CombatService.ApplyEquippedLoadout(player)
					task.spawn(PlayerDataService.ForceSave, player)
					Remotes.Get("VendorOpen"):FireClient(player, buildVendorPayload(player, "Shields", true))
					notify:FireClient(player, { Text = "¡Armadura Premium equipada: " .. item.Name .. "!", Success = true })
				else
					MarketplaceService:PromptGamePassPurchase(player, gpId)
				end
			elseif RunService:IsStudio() then
				PlayerDataService.GrantArmor(player, item.ArmorId, true)
				ArmorService.GrantUnlock(player, item.ArmorId)
				CombatService.ApplyEquippedLoadout(player)
				task.spawn(PlayerDataService.ForceSave, player)
				Remotes.Get("VendorOpen"):FireClient(player, buildVendorPayload(player, "Shields", true))
				notify:FireClient(player, { Text = "[Modo Prueba Studio] ¡Armadura Premium equipada: " .. item.Name .. "!", Success = true })
			else
				notify:FireClient(player, { Text = "Configura el GamePassId real en ArmorCatalog.luau al publicar en Roblox.", Success = false })
			end
			return
		end
	end

	-- Verificar Materiales requeridos en SessionData (PlayerDataAPI.GetData) antes de descontar monedas
	if item.MaterialCost and not PlayerDataService.HasMaterials(player, item.MaterialCost) then
		notify:FireClient(player, {
			Text = "Materiales insuficientes para forjar " .. item.Name .. ". Revisa tu Inventario [I].",
			Success = false,
		})
		return
	end

	if not GameLoop.SpendCoins(player, item.Price) then
		notify:FireClient(player, {
			Text = string.format("Monedas insuficientes (%d requeridas).", item.Price),
			Success = false,
		})
		return
	end

	if item.MaterialCost then
		PlayerDataService.ConsumeMaterials(player, item.MaterialCost)
	end

	local char = player.Character

	if item.WeaponId then
		PlayerDataService.GrantWeapon(player, item.WeaponId, true)
		CombatService.ApplyEquippedLoadout(player)
		task.spawn(PlayerDataService.ForceSave, player)
		if char then
			emitPotionBurst(char, Color3.fromRGB(255, 215, 95), Color3.fromRGB(255, 125, 45))
		end
		notify:FireClient(player, {
			Text = "¡Arma forjada y equipada: " .. item.Name .. "! (Guardada en tu cuenta)",
			Success = true,
		})
	elseif item.ArmorId then
		PlayerDataService.GrantArmor(player, item.ArmorId, true)
		if ArmorCatalog.Get(item.ArmorId) then
			ArmorService.GrantUnlock(player, item.ArmorId)
		end
		CombatService.ApplyEquippedLoadout(player)
		task.spawn(PlayerDataService.ForceSave, player)
		if char then
			emitPotionBurst(char, Color3.fromRGB(215, 190, 110), Color3.fromRGB(130, 225, 255))
		end
		notify:FireClient(player, {
			Text = "¡Armadura forjada y equipada: " .. item.Name .. "! (Guardada en tu cuenta)",
			Success = true,
		})
	elseif item.Id == "minor_heal" then
		PlayerDataService.AddPotion(player, item.Id, 1)
		giveConsumablePotion(player, item.Id, item.Name, Color3.fromRGB(230, 50, 50))
		notify:FireClient(player, {
			Text = "Compraste Poción de Curación Menor (guardada en tu inventario).",
			Success = true,
		})
	elseif item.Id == "andean_fury" then
		PlayerDataService.AddPotion(player, item.Id, 1)
		giveConsumablePotion(player, item.Id, item.Name, Color3.fromRGB(240, 165, 43))
		notify:FireClient(player, {
			Text = "Compraste Elixir de Furia Andina (guardado en tu inventario).",
			Success = true,
		})
	elseif item.Id == "jungle_antidote" then
		PlayerDataService.AddPotion(player, item.Id, 1)
		giveConsumablePotion(player, item.Id, item.Name, Color3.fromRGB(45, 235, 165))
		notify:FireClient(player, {
			Text = "Compraste Antídoto Selvático (cura el Veneno Selvático de Iwia).",
			Success = true,
		})
	elseif item.Id == "blessed_edge" then
		local cur = player:GetAttribute("WeaponDamageMult")
		local nextMult = (type(cur) == "number" and cur or 1.0) + 0.15
		player:SetAttribute("WeaponDamageMult", nextMult)
		task.spawn(PlayerDataService.ForceSave, player)
		if char then
			emitPotionBurst(char, Color3.fromRGB(255, 225, 110), Color3.fromRGB(255, 255, 255))
		end
		notify:FireClient(player, {
			Text = string.format("¡Filo Consagrado! Daño de espada ahora x%.2f", nextMult),
			Success = true,
		})
	elseif item.Id == "holy_water_blessing" then
		player:SetAttribute("FuryBuffEnd", os.clock() + 35)
		if char then
			emitPotionBurst(char, Color3.fromRGB(95, 220, 255), Color3.fromRGB(255, 255, 255))
		end
		notify:FireClient(player, {
			Text = "¡Agua Bendita activa! +30% daño por 35 s",
			Success = true,
		})
	elseif item.Id == "andean_buckler" or item.Id == "basilica_aegis" then
		local bonus = (item.Id == "basilica_aegis") and 50 or 25
		local curBonus = player:GetAttribute("ShieldMaxHPBonus")
		local totalBonus = (type(curBonus) == "number" and curBonus or 0) + bonus
		player:SetAttribute("ShieldMaxHPBonus", totalBonus)
		ProgressionService.RefreshCharacterStats(player, false)
		task.spawn(PlayerDataService.ForceSave, player)
		if char then
			emitPotionBurst(char, Color3.fromRGB(220, 185, 95), Color3.fromRGB(120, 240, 150))
		end
		notify:FireClient(player, {
			Text = string.format("¡%s equipado! Vida Máxima +%d HP", item.Name, bonus),
			Success = true,
		})
	end

	-- Refrescar la tienda abierta en tiempo real tras completar la compra
	if item.Category and CATALOG[item.Category] then
		Remotes.Get("VendorOpen"):FireClient(player, buildVendorPayload(player, item.Category, true))
	end
end

local function getPivotOrCFrame(inst: Instance): CFrame?
	if inst:IsA("Model") then
		return inst:GetPivot()
	elseif inst:IsA("BasePart") then
		return inst.CFrame
	end
	return nil
end

local function setPivotOrCFrame(inst: Instance, cf: CFrame)
	if inst:IsA("Model") then
		inst:PivotTo(cf)
	elseif inst:IsA("BasePart") then
		inst.CFrame = cf
	end
end

local function ensureBreathingLoop()
	if heartbeatConn then
		return
	end
	heartbeatConn = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for model, state in pairs(animatedVendors) do
			if not model.Parent then
				animatedVendors[model] = nil
				continue
			end
			local breath = math.sin(now * 2.0 + state.Phase)
			local sway = math.sin(now * 0.9 + state.Phase)

			if state.Torso and state.Torso.Parent and state.TorsoBaseCF then
				setPivotOrCFrame(
					state.Torso,
					state.TorsoBaseCF * CFrame.new(0, breath * 0.045, 0) * CFrame.Angles(math.rad(breath * 1.2), 0, 0)
				)
			end
			if state.Head and state.Head.Parent and state.HeadBaseCF then
				setPivotOrCFrame(
					state.Head,
					state.HeadBaseCF * CFrame.new(0, breath * 0.055, 0) * CFrame.Angles(math.rad(breath * 2.0), math.rad(sway * 5.5), 0)
				)
			end
		end
	end)
end

local function paintVendorDirect(model: Model, vendorType: string)
	local function setPart(p: BasePart, col: Color3, mat: Enum.Material)
		for _, c in ipairs(p:GetChildren()) do
			if c:IsA("SurfaceAppearance") then c:Destroy() end
		end
		if p:IsA("MeshPart") then (p :: MeshPart).TextureID = "" end
		p.Color = col
		p.Material = mat
	end

	for _, d in ipairs(model:GetDescendants()) do
		if not d:IsA("BasePart") then continue end
		local n = d.Name
		if vendorType == "Potions" then
			if n == "Hair" or n == "Cloak" or n == "LowerTorso" then
				setPart(d, Color3.fromRGB(28, 22, 20), Enum.Material.Fabric)
			elseif n == "FacePaint" then
				setPart(d, Color3.fromRGB(225, 220, 212), Enum.Material.SmoothPlastic)
			elseif n == "SkullNecklace" then
				setPart(d, Color3.fromRGB(205, 198, 180), Enum.Material.Limestone)
			elseif n == "RedBeads" then
				setPart(d, Color3.fromRGB(180, 28, 32), Enum.Material.SmoothPlastic)
			elseif n == "GoldDetails" then
				setPart(d, Color3.fromRGB(210, 165, 55), Enum.Material.Metal)
			elseif n == "Belt" then
				setPart(d, Color3.fromRGB(88, 48, 30), Enum.Material.Leather)
			else
				setPart(d, Color3.fromRGB(145, 98, 72), Enum.Material.SmoothPlastic)
			end
		elseif vendorType == "Weapons" then
			if n == "Hair" or n == "Hakama" then
				setPart(d, Color3.fromRGB(20, 20, 24), Enum.Material.Fabric)
			elseif n == "RedBandages" then
				setPart(d, Color3.fromRGB(135, 24, 28), Enum.Material.Fabric)
			elseif n == "WhiteSash" then
				setPart(d, Color3.fromRGB(215, 210, 202), Enum.Material.Fabric)
			elseif n == "Chains" then
				setPart(d, Color3.fromRGB(70, 72, 78), Enum.Material.Metal)
			elseif n == "Sword_Scabbard" then
				setPart(d, Color3.fromRGB(58, 38, 32), Enum.Material.Wood)
			elseif n == "Sword_Hilt" then
				setPart(d, Color3.fromRGB(78, 52, 95), Enum.Material.Fabric)
			elseif n == "Sword_Gold" then
				setPart(d, Color3.fromRGB(205, 165, 60), Enum.Material.Metal)
			else
				setPart(d, Color3.fromRGB(205, 202, 198), Enum.Material.SmoothPlastic)
			end
		elseif vendorType == "Shields" then
			if n == "Cloak" then
				setPart(d, Color3.fromRGB(16, 16, 20), Enum.Material.Fabric)
			elseif n == "Hair" then
				setPart(d, Color3.fromRGB(105, 24, 28), Enum.Material.SmoothPlastic)
			elseif n == "Eyes" then
				setPart(d, Color3.fromRGB(255, 185, 45), Enum.Material.Neon)
			elseif n == "Cross" then
				setPart(d, Color3.fromRGB(175, 140, 55), Enum.Material.Metal)
			else
				setPart(d, Color3.fromRGB(185, 192, 198), Enum.Material.SmoothPlastic)
			end
		end
	end
end

local function registerVendorModel(model: Model)
	if registeredVendors[model] then
		return
	end
	local vendorType = inferVendorType(model)
	if not vendorType then
		return
	end
	registeredVendors[model] = true
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local isR15NPC = model:GetAttribute("IsR15NPC") == true
	if not isR15NPC then
		paintVendorDirect(model, vendorType)
		-- Auto-escalar si Roblox importó 1m = 1 stud (~1.7 studs) -> ~6.1 studs (1.72 m)
		local _, rawSize = model:GetBoundingBox()
		if rawSize.Y > 0.5 and rawSize.Y < 3.5 then
			local prevBottom = model:GetBoundingBox().Position.Y - rawSize.Y * 0.5
			model:ScaleTo(6.1 / rawSize.Y)
			local newCF, newSize = model:GetBoundingBox()
			local newBottom = newCF.Position.Y - newSize.Y * 0.5
			model:PivotTo(model:GetPivot() + Vector3.new(0, prevBottom - newBottom, 0))
		end
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
			end
		end
	else
		-- Avatar R15 nativo: solo HumanoidRootPart anclado para conservar Motor6D de respiración
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = (d.Name == "HumanoidRootPart")
			end
		end
		-- Animación idle suave usando Motor6D Waist y Neck nativos del R15
		local waist = model:FindFirstChild("Waist", true)
		local neck = model:FindFirstChild("Neck", true)
		if waist and waist:IsA("Motor6D") then
			local baseWaist = waist.C0
			local baseNeck = if neck and neck:IsA("Motor6D") then neck.C0 else nil
			local phase = math.random() * math.pi * 2
			RunService.Heartbeat:Connect(function()
				if not model.Parent or not waist.Parent then return end
				local t = os.clock()
				local b = math.sin(t * 2.0 + phase)
				waist.C0 = baseWaist * CFrame.new(0, b * 0.03, 0) * CFrame.Angles(math.rad(b * 1.4), 0, 0)
				if neck and neck:IsA("Motor6D") and baseNeck then
					neck.C0 = baseNeck * CFrame.Angles(math.rad(b * 1.5), math.rad(math.sin(t * 0.8 + phase) * 5), 0)
				end
			end)
		end
	end

	-- Anclar ProximityPrompt en UpperTorso/Head/HumanoidRootPart
	local anchorPart = resolveBasePart(model:FindFirstChild("UpperTorso", true))
		or resolveBasePart(model:FindFirstChild("Torso", true))
		or resolveBasePart(model:FindFirstChild("Head", true))
		or model.PrimaryPart
		or model:FindFirstChildWhichIsA("BasePart", true)

	if anchorPart then
		local existingPrompt = anchorPart:FindFirstChildOfClass("ProximityPrompt")
		if existingPrompt then
			existingPrompt:Destroy()
		end
		local info = VENDOR_TITLES[vendorType]
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "VendorPrompt"
		prompt.ActionText = "Hablar / Abrir Tienda"
		prompt.ObjectText = info.Title
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 11
		prompt.RequiresLineOfSight = false
		prompt.ClickablePrompt = true
		prompt.Enabled = true
		prompt.Parent = anchorPart

		prompt.Triggered:Connect(function(player: Player)
			ProceduralAnimator.TriggerVendorGreet(model)
			Remotes.Get("VendorOpen"):FireClient(player, buildVendorPayload(player, vendorType, false))
		end)
	end

	-- Animación procedural viva 60 FPS (respiración + seguimiento de cabeza + saludo al hablar)
	ProceduralAnimator.RegisterVendor(model)

	print(string.format("[VendorService] Mercader registrado con ProceduralAnimator: %s (VendorType = %s)", model.Name, vendorType))
end

function VendorService.Init()
	local function tryRegister(inst: Instance)
		if inst:IsA("Model") and inst:IsDescendantOf(Workspace) then
			registerVendorModel(inst)
		end
	end

	-- 1. Registro global por CollectionService (funciona en Inicio, Plaza Redonda y futuras iglesias/zonas)
	for tag in pairs(TAG_TO_TYPE) do
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do
			tryRegister(inst)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst: Instance)
			task.defer(function()
				if inst.Parent then
					tryRegister(inst)
				end
			end)
		end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst: Instance)
			if inst:IsA("Model") then
				registeredVendors[inst] = nil
			end
		end)
	end

	-- 2. Respaldo para carpetas de vendedores existentes (Workspace.Vendors y ColonialRoundPlaza.PlazaVendors)
	local vendorsFolder = Workspace:FindFirstChild("Vendors")
	if not vendorsFolder then
		local f = Instance.new("Folder")
		f.Name = "Vendors"
		f.Parent = Workspace
		vendorsFolder = f
	end
	for _, child in ipairs(vendorsFolder:GetChildren()) do
		tryRegister(child)
	end
	vendorsFolder.ChildAdded:Connect(function(child: Instance)
		task.defer(function()
			if child.Parent then
				tryRegister(child)
			end
		end)
	end)

	local plaza = Workspace:FindFirstChild("ColonialRoundPlaza")
	local plazaVendors = plaza and plaza:FindFirstChild("PlazaVendors")
	if plazaVendors then
		for _, child in ipairs(plazaVendors:GetChildren()) do
			tryRegister(child)
		end
	end

	-- 3. Conexión explícita de los 3 vendedores de la Plaza Grande (Workspace.CentroHistorico.GrandRoundPlaza.PlazaVendors)
	local centro = Workspace:FindFirstChild("CentroHistorico")
	local grandPlaza = centro and centro:FindFirstChild("GrandRoundPlaza")
	local grandVendors = grandPlaza and grandPlaza:FindFirstChild("PlazaVendors")
	if grandVendors then
		for _, child in ipairs(grandVendors:GetChildren()) do
			tryRegister(child)
			if child:IsA("Model") then
				local vType = tostring(child:GetAttribute("VendorType") or "Desconocido")
				local vInfo = VENDOR_TITLES[vType]
				print(string.format(
					"[VendorService][PlazaGrande] Conectado NPC '%s' -> Menú: %s (VendorType=%s, E, MaxDist=10, LOS=false)",
					child.Name,
					if vInfo then vInfo.Title else vType,
					vType
				))
			end
		end
	end

	Remotes.Get("VendorPurchase").OnServerEvent:Connect(function(player: Player, itemId: unknown)
		handlePurchase(player, itemId)
	end)

	-- (Las compras de GamePass de Armas Robux ahora las gestiona exclusivamente MonetizationService para evitar doble notificación)

	-- Equipar armas/armaduras guardadas desde el panel de Inventario [I]
	Remotes.Get("EquipItem").OnServerEvent:Connect(function(player: Player, payload: unknown)
		if type(payload) ~= "table" then
			return
		end
		local kind = (payload :: any).Kind
		local itemId = (payload :: any).ItemId
		if type(kind) ~= "string" or type(itemId) ~= "string" then
			return
		end
		local ok = false
		if kind == "Weapon" then
			ok = PlayerDataService.EquipWeapon(player, itemId)
		elseif kind == "Armor" then
			ok = PlayerDataService.EquipArmor(player, itemId)
		elseif kind == "Potion" then
			local data = PlayerDataService.GetData(player)
			if data and type(data.Potions) == "table" and (tonumber(data.Potions[itemId]) or 0) > 0 then
				data.Potions[itemId] = (tonumber(data.Potions[itemId]) or 1) - 1
				local char = player.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if itemId == "minor_heal" and hum and hum.Health > 0 then
					hum.Health = math.min(hum.MaxHealth, hum.Health + 45)
					Remotes.Get("VendorNotify"):FireClient(player, {
						Text = "Poción de Curación usada (+45 HP)",
						Success = true,
					})
				elseif itemId == "andean_fury" then
					player:SetAttribute("AndeanFuryEnd", os.clock() + 20)
					Remotes.Get("VendorNotify"):FireClient(player, {
						Text = "Furia Andina activada (+25% Daño por 20s)",
						Success = true,
					})
				end
				PlayerDataService.SyncUI(player)
				task.spawn(PlayerDataService.ForceSave, player)
			end
			return
		end
		if ok then
			CombatService.ApplyEquippedLoadout(player)
			task.spawn(PlayerDataService.ForceSave, player)
			Remotes.Get("VendorNotify"):FireClient(player, {
				Text = "Equipado y guardado: " .. itemId,
				Success = true,
			})
		end
	end)
end

return VendorService
