--!strict
-- RobuxShopConfig.luau (ReplicatedStorage/Modules/RobuxShopConfig)
-- Configuración central de Gamepasses, Developer Products y Códigos Promocionales
-- Reemplaza los GamePassId = 0 / ProductId = 0 por tus IDs reales de Roblox Creator Hub al publicar.

local RobuxShopConfig = {}

export type GamePassDef = {
	Id: string,
	Name: string,
	RobuxPrice: number,
	GamePassId: number, -- Reemplazar 0 por el GamePassId real en Creator Hub
	AttributeKey: string,
	Description: string,
	BadgeText: string?,
	AccentColor: { number },
}

export type ProductDef = {
	Id: string,
	Name: string,
	RobuxPrice: number,
	ProductId: number, -- Reemplazar 0 por el Developer ProductId real en Creator Hub
	Description: string,
	RewardType: "Coins" | "Silver" | "Constellation",
	RewardAmount: number,
	BadgeText: string?,
	AccentColor: { number },
}

export type PromoCodeDef = {
	Code: string,
	Coins: number,
	Silver: number,
	Constellations: number,
	Description: string,
}

export type RobuxWeaponDef = {
	WeaponId: string,
	DisplayName: string,
	Rarity: "Rare" | "Epic" | "Legendary",
	PriceRobux: number,
	PurchaseType: "GamePass" | "DevProduct",
	AssetId: number, -- Reemplazar 0 por el GamePassId o ProductId real en Roblox Creator Hub
	BadgeText: string,
	Tagline: string,
	AccentColor: { number },
}

-- ============================================================================
-- 1. GAMEPASSES PERMANENTES (Subir en Roblox Creator Hub -> Monetization -> Passes)
-- ============================================================================
RobuxShopConfig.GAMEPASSES = {
	{
		Id = "pass_double_coins",
		Name = "2x Monedas Permanentes",
		RobuxPrice = 249,
		GamePassId = 2129519959, -- 2x Monedas Permanentes (01_pass_2x_monedas.png)
		AttributeKey = "HasPass_DoubleCoins",
		Description = "Duplica todas las Monedas obtenidas al derrotar enemigos y jefes para siempre.",
		BadgeText = "POPULAR",
		AccentColor = { 245, 192, 56 },
	},
	{
		Id = "pass_double_xp",
		Name = "2x Experiencia (XP)",
		RobuxPrice = 249,
		GamePassId = 2133174346, -- 2x Experiencia (XP) (02_pass_2x_xp.png)
		AttributeKey = "HasPass_DoubleXP",
		Description = "Duplica toda la XP ganada en combate para subir de nivel y atributos el doble de rápido.",
		BadgeText = "PROGRESO",
		AccentColor = { 76, 178, 255 },
	},
	{
		Id = "pass_double_silver",
		Name = "2x Drop de Plata",
		RobuxPrice = 199,
		GamePassId = 2133218538, -- 2x Drop de Plata (03_pass_2x_plata.png)
		AttributeKey = "HasPass_DoubleSilver",
		Description = "Duplica la Plata recolectada de enemigos para forjar armas y armaduras más rápido.",
		BadgeText = "FORJA",
		AccentColor = { 188, 206, 228 },
	},
	{
		Id = "pass_vip_blessing",
		Name = "Bendición VIP de Quito",
		RobuxPrice = 349,
		GamePassId = 2132924710, -- Bendición VIP de Quito (04_pass_vip.png)
		AttributeKey = "HasPass_VIP",
		Description = "Etiqueta dorada [VIP] en el juego + +15% suerte en drops de Plata y Constelaciones del Abismo.",
		BadgeText = "ÉLITE VIP",
		AccentColor = { 228, 82, 112 },
	},
} :: { GamePassDef }

-- ============================================================================
-- 2. DEVELOPER PRODUCTS CONSUMIBLES (Subir en Roblox Creator Hub -> Monetization -> Developer Products)
-- ============================================================================
RobuxShopConfig.PRODUCTS = {
	{
		Id = "pack_coins_1000",
		Name = "Bolsa de Monedas (1,000 M)",
		RobuxPrice = 79,
		ProductId = 3751327737, -- Bolsa de Monedas 1,000 M (08_prod_monedas_1000.png)
		Description = "Recibe 1,000 Monedas al instante en tu bolsa.",
		RewardType = "Coins",
		RewardAmount = 1000,
		AccentColor = { 232, 182, 62 },
	},
	{
		Id = "pack_coins_3500",
		Name = "Cofre Colonial (3,500 M)",
		RobuxPrice = 199,
		ProductId = 3751327898, -- Cofre Colonial 3,500 M (09_prod_monedas_3500.png)
		Description = "Recibe 3,500 Monedas al instante para armas y armaduras Raras/Épicas.",
		RewardType = "Coins",
		RewardAmount = 3500,
		BadgeText = "MEJOR VALOR",
		AccentColor = { 246, 196, 58 },
	},
	{
		Id = "pack_coins_8500",
		Name = "Tesoro de la Basílica (8,500 M)",
		RobuxPrice = 399,
		ProductId = 3751328094, -- Tesoro de la Basílica 8,500 M (10_prod_monedas_8500.png)
		Description = "Recibe 8,500 Monedas al instante para forja avanzada y equipo Legendario.",
		RewardType = "Coins",
		RewardAmount = 8500,
		BadgeText = "OFERTA",
		AccentColor = { 255, 214, 78 },
	},
	{
		Id = "pack_silver_30",
		Name = "Saco de Plata (30 Plata)",
		RobuxPrice = 99,
		ProductId = 3751328344, -- Saco de Plata 30 (11_prod_plata_30.png)
		Description = "Recibe 30 unidades de Plata pura para comprar y forjar equipo.",
		RewardType = "Silver",
		RewardAmount = 30,
		AccentColor = { 176, 196, 224 },
	},
	{
		Id = "pack_const_1",
		Name = "Constelación del Abismo (x1)",
		RobuxPrice = 149,
		ProductId = 3751328647, -- Constelación del Abismo x1 (12_prod_constelacion_1.png)
		Description = "1 Constelación del Abismo para desbloquear o ascender reliquias.",
		RewardType = "Constellation",
		RewardAmount = 1,
		AccentColor = { 178, 98, 255 },
	},
	{
		Id = "pack_const_3",
		Name = "Pack 3 Constelaciones",
		RobuxPrice = 349,
		ProductId = 3751328817, -- Pack 3 Constelaciones (13_prod_constelacion_3.png)
		Description = "3 Constelaciones del Abismo con ahorro especial para ascensiones de alto nivel.",
		RewardType = "Constellation",
		RewardAmount = 3,
		BadgeText = "AHORRO",
		AccentColor = { 205, 112, 255 },
	},
} :: { ProductDef }

-- ============================================================================
-- 3. EXACTAMENTE 3 ARMAS POR ROBUX (Subir en Roblox Creator Hub -> Monetization -> Passes)
-- ============================================================================
RobuxShopConfig.RobuxWeapons = {
	{
		WeaponId = "TumiSacrificio",
		DisplayName = "Tumi del Sacrificio",
		Rarity = "Epic",
		PriceRobux = 299,
		PurchaseType = "GamePass",
		AssetId = 2129265795, -- Arma #1 Tumi del Sacrificio (05_pass_arma_1.png)
		BadgeText = "MÁS POPULAR",
		Tagline = "Daño 52 · Sangrado III · +15% Fuego",
		AccentColor = { 184, 92, 255 },
	},
	{
		WeaponId = "EspadaFlamigeraSanMiguel",
		DisplayName = "Espada Flamígera de San Miguel",
		Rarity = "Legendary",
		PriceRobux = 449,
		PurchaseType = "GamePass",
		AssetId = 2129622217, -- Arma #2 Espada Flamígera de San Miguel (06_pass_arma_2.png)
		BadgeText = "LEGENDARIA",
		Tagline = "Daño 54 · Quemadura 10 DPS · Celestial 12",
		AccentColor = { 248, 192, 56 },
	},
	{
		WeaponId = "LanzaVirgenApocaliptica",
		DisplayName = "Lanza de la Virgen Apocalíptica",
		Rarity = "Legendary",
		PriceRobux = 499,
		PurchaseType = "GamePass",
		AssetId = 2132972742, -- Arma #3 Lanza de la Virgen Apocalíptica (07_pass_arma_3.png)
		BadgeText = "CELESTIAL",
		Tagline = "Daño 50 · +15% Perforación · Celestial 12",
		AccentColor = { 112, 224, 255 },
	},
} :: { RobuxWeaponDef }

RobuxShopConfig.PROMO_CODES = {
	QUITO2026 = {
		Code = "QUITO2026",
		Coins = 150,
		Silver = 0,
		Constellations = 0,
		Description = "Código de lanzamiento TikTok (+150 Monedas)",
	},
	CANTUNA = {
		Code = "CANTUNA",
		Coins = 0,
		Silver = 5,
		Constellations = 0,
		Description = "Código del Pacto de Cantuña (+5 Plata)",
	},
	BASILICA = {
		Code = "BASILICA",
		Coins = 200,
		Silver = 2,
		Constellations = 0,
		Description = "Código especial de la Basílica (+200 Monedas y +2 Plata)",
	},
} :: { [string]: PromoCodeDef }

function RobuxShopConfig.GetGamePassByAssetId(assetId: number): GamePassDef?
	if assetId <= 0 then
		return nil
	end
	for _, gp in ipairs(RobuxShopConfig.GAMEPASSES) do
		if gp.GamePassId == assetId then
			return gp
		end
	end
	return nil
end

function RobuxShopConfig.GetProductByAssetId(productId: number): ProductDef?
	if productId <= 0 then
		return nil
	end
	for _, prod in ipairs(RobuxShopConfig.PRODUCTS) do
		if prod.ProductId == productId then
			return prod
		end
	end
	return nil
end

function RobuxShopConfig.GetRobuxWeaponByAssetId(assetId: number, purchaseType: ("GamePass" | "DevProduct")?): RobuxWeaponDef?
	if assetId <= 0 then
		return nil
	end
	for _, rw in ipairs(RobuxShopConfig.RobuxWeapons) do
		if rw.AssetId == assetId and (purchaseType == nil or rw.PurchaseType == purchaseType) then
			return rw
		end
	end
	return nil
end

function RobuxShopConfig.GetRobuxWeaponById(weaponId: string): RobuxWeaponDef?
	for _, rw in ipairs(RobuxShopConfig.RobuxWeapons) do
		if rw.WeaponId == weaponId then
			return rw
		end
	end
	return nil
end

-- Autodiagnóstico de publicación: informa en Output cuántos ítems tienen ID real (>0) y cuáles siguen en 0
function RobuxShopConfig.LogAuditStatus(): (number, number)
	local configured = 0
	local total = 0
	local missing: { string } = {}

	for _, gp in ipairs(RobuxShopConfig.GAMEPASSES) do
		total += 1
		if gp.GamePassId > 0 then
			configured += 1
		else
			table.insert(missing, "[Pass] " .. gp.Name)
		end
	end
	for _, rw in ipairs(RobuxShopConfig.RobuxWeapons) do
		total += 1
		if rw.AssetId > 0 then
			configured += 1
		else
			table.insert(missing, "[Arma-" .. rw.PurchaseType .. "] " .. rw.DisplayName)
		end
	end
	for _, prod in ipairs(RobuxShopConfig.PRODUCTS) do
		total += 1
		if prod.ProductId > 0 then
			configured += 1
		else
			table.insert(missing, "[DevProduct] " .. prod.Name)
		end
	end

	print(string.format("[RobuxShopConfig] Autodiagnóstico Creator Hub: %d/%d ítems con ID real configurado.", configured, total))
	if #missing > 0 then
		print("[RobuxShopConfig] Pendientes de pegar ID (>0): " .. table.concat(missing, " | "))
	end
	return configured, total
end

return table.freeze(RobuxShopConfig)
