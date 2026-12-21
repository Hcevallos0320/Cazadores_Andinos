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

RobuxShopConfig.GAMEPASSES = {
	{
		Id = "pass_double_coins",
		Name = "2x Monedas Permanentes",
		RobuxPrice = 249,
		GamePassId = 0, -- TODO: ID real de Creator Hub
		AttributeKey = "HasPass_DoubleCoins",
		Description = "Duplica todas las Monedas obtenidas al derrotar enemigos y jefes para siempre.",
		BadgeText = "POPULAR",
		AccentColor = { 245, 192, 56 },
	},
	{
		Id = "pass_double_xp",
		Name = "2x Experiencia (XP)",
		RobuxPrice = 249,
		GamePassId = 0, -- TODO: ID real de Creator Hub
		AttributeKey = "HasPass_DoubleXP",
		Description = "Duplica toda la XP ganada en combate para subir de nivel y atributos el doble de rápido.",
		BadgeText = "PROGRESO",
		AccentColor = { 76, 178, 255 },
	},
	{
		Id = "pass_double_silver",
		Name = "2x Drop de Plata",
		RobuxPrice = 199,
		GamePassId = 0, -- TODO: ID real de Creator Hub
		AttributeKey = "HasPass_DoubleSilver",
		Description = "Duplica la Plata recolectada de enemigos para forjar armas y armaduras más rápido.",
		BadgeText = "FORJA",
		AccentColor = { 188, 206, 228 },
	},
	{
		Id = "pass_vip_blessing",
		Name = "Bendición VIP de Quito",
		RobuxPrice = 349,
		GamePassId = 0, -- TODO: ID real de Creator Hub
		AttributeKey = "HasPass_VIP",
		Description = "Etiqueta dorada [VIP] en el juego + +15% suerte en drops de Plata y Constelaciones del Abismo.",
		BadgeText = "ÉLITE VIP",
		AccentColor = { 228, 82, 112 },
	},
} :: { GamePassDef }

RobuxShopConfig.PRODUCTS = {
	{
		Id = "pack_coins_1000",
		Name = "Bolsa de Monedas (1,000 M)",
		RobuxPrice = 79,
		ProductId = 0, -- TODO: ID real de Creator Hub
		Description = "Recibe 1,000 Monedas al instante en tu bolsa.",
		RewardType = "Coins",
		RewardAmount = 1000,
		AccentColor = { 232, 182, 62 },
	},
	{
		Id = "pack_coins_3500",
		Name = "Cofre Colonial (3,500 M)",
		RobuxPrice = 199,
		ProductId = 0, -- TODO: ID real de Creator Hub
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
		ProductId = 0, -- TODO: ID real de Creator Hub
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
		ProductId = 0, -- TODO: ID real de Creator Hub
		Description = "Recibe 30 unidades de Plata pura para comprar y forjar equipo.",
		RewardType = "Silver",
		RewardAmount = 30,
		AccentColor = { 176, 196, 224 },
	},
	{
		Id = "pack_const_1",
		Name = "Constelación del Abismo (x1)",
		RobuxPrice = 149,
		ProductId = 0, -- TODO: ID real de Creator Hub
		Description = "1 Constelación del Abismo para desbloquear o ascender reliquias.",
		RewardType = "Constellation",
		RewardAmount = 1,
		AccentColor = { 178, 98, 255 },
	},
	{
		Id = "pack_const_3",
		Name = "Pack 3 Constelaciones",
		RobuxPrice = 349,
		ProductId = 0, -- TODO: ID real de Creator Hub
		Description = "3 Constelaciones del Abismo con ahorro especial para ascensiones de alto nivel.",
		RewardType = "Constellation",
		RewardAmount = 3,
		BadgeText = "AHORRO",
		AccentColor = { 205, 112, 255 },
	},
} :: { ProductDef }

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

return table.freeze(RobuxShopConfig)
