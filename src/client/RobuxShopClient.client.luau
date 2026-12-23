--!strict
-- RobuxShopClient.client.luau — Tienda de Robux (PASES PERMANENTES + PACKS & RELIQUIAS)
-- y Modal de Códigos Promocionales (DisplayOrder = 16, estética colonial/dorada oscura)

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local RobuxShopConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("RobuxShopConfig"))
local ArmorCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArmorCatalog"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local function addStroke(obj: GuiObject, col: Color3, thick: number)
	local st = Instance.new("UIStroke")
	st.Color = col
	st.Thickness = thick
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = obj
	return st
end

local function addTextStroke(obj: GuiObject, thick: number?)
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(10, 10, 14)
	st.Thickness = thick or 1.4
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	st.Parent = obj
end

-- ============================================================================
-- 1. TIENDA DE ROBUX (DisplayOrder = 16)
-- ============================================================================
local shopGui = Instance.new("ScreenGui")
shopGui.Name = "RobuxShopUI"
shopGui.ResetOnSpawn = false
shopGui.IgnoreGuiInset = true
shopGui.DisplayOrder = 16
shopGui.Enabled = false
shopGui.Parent = playerGui

local shopBackdrop = Instance.new("Frame")
shopBackdrop.Size = UDim2.fromScale(1, 1)
shopBackdrop.BackgroundColor3 = Color3.fromRGB(6, 6, 10)
shopBackdrop.BackgroundTransparency = 0.35
shopBackdrop.BorderSizePixel = 0
shopBackdrop.Parent = shopGui

local shopModal = Instance.new("Frame")
shopModal.AnchorPoint = Vector2.new(0.5, 0.5)
shopModal.Position = UDim2.fromScale(0.5, 0.5)
shopModal.Size = UDim2.new(0, 760, 0, 510)
shopModal.BackgroundColor3 = Color3.fromRGB(18, 16, 24)
shopModal.BorderSizePixel = 0
shopModal.Parent = shopBackdrop
Instance.new("UICorner", shopModal).CornerRadius = UDim.new(0, 14)
addStroke(shopModal, Color3.fromRGB(216, 168, 56), 2.4)

local topBar = Instance.new("Frame")
topBar.Size = UDim2.new(1, 0, 0, 54)
topBar.BackgroundColor3 = Color3.fromRGB(132, 92, 26)
topBar.BorderSizePixel = 0
topBar.Parent = shopModal
Instance.new("UICorner", topBar).CornerRadius = UDim.new(0, 12)
local tbGrad = Instance.new("UIGradient")
tbGrad.Color = ColorSequence.new(Color3.fromRGB(186, 134, 42), Color3.fromRGB(88, 52, 16))
tbGrad.Rotation = 90
tbGrad.Parent = topBar

local titleLbl = Instance.new("TextLabel")
titleLbl.Size = UDim2.new(0.7, 0, 1, 0)
titleLbl.Position = UDim2.new(0, 20, 0, 0)
titleLbl.BackgroundTransparency = 1
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.Font = Enum.Font.Fondamento
titleLbl.TextSize = 25
titleLbl.TextColor3 = Color3.fromRGB(255, 244, 210)
titleLbl.Text = "TIENDA DE RELIQUIAS Y PASES — QUITO"
titleLbl.Parent = topBar
addTextStroke(titleLbl, 2.0)

local closeShopBtn = Instance.new("TextButton")
closeShopBtn.Size = UDim2.new(0, 36, 0, 36)
closeShopBtn.Position = UDim2.new(1, -46, 0.5, -18)
closeShopBtn.BackgroundColor3 = Color3.fromRGB(196, 36, 46)
closeShopBtn.BorderSizePixel = 0
closeShopBtn.Font = Enum.Font.FredokaOne
closeShopBtn.TextSize = 18
closeShopBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeShopBtn.Text = "X"
closeShopBtn.Parent = topBar
Instance.new("UICorner", closeShopBtn).CornerRadius = UDim.new(0, 8)
closeShopBtn.MouseButton1Click:Connect(function()
	player:SetAttribute("ActiveMenuPanel", "")
end)

-- Aviso interno (sin errores rojos si GamePassId/ProductId == 0)
local shopNotice = Instance.new("TextLabel")
shopNotice.Size = UDim2.new(1, -32, 0, 22)
shopNotice.Position = UDim2.new(0, 16, 1, -30)
shopNotice.BackgroundTransparency = 1
shopNotice.Font = Enum.Font.GothamBold
shopNotice.TextSize = 12
shopNotice.TextColor3 = Color3.fromRGB(255, 224, 118)
shopNotice.Text = ""
shopNotice.Parent = shopModal

local noticeToken = 0
local function showShopNotice(msg: string, col: Color3?)
	noticeToken += 1
	local myT = noticeToken
	shopNotice.Text = msg
	shopNotice.TextColor3 = col or Color3.fromRGB(255, 224, 118)
	task.delay(3.5, function()
		if noticeToken == myT then
			shopNotice.Text = ""
		end
	end)
end

-- Pestañas: PASES PERMANENTES | PACKS & RELIQUIAS | ARMADURAS R$
local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -32, 0, 36)
tabBar.Position = UDim2.new(0, 16, 0, 64)
tabBar.BackgroundTransparency = 1
tabBar.Parent = shopModal

local tabPassesBtn = Instance.new("TextButton")
tabPassesBtn.Size = UDim2.new(0.333, -6, 1, 0)
tabPassesBtn.BackgroundColor3 = Color3.fromRGB(196, 144, 42)
tabPassesBtn.BorderSizePixel = 0
tabPassesBtn.Font = Enum.Font.FredokaOne
tabPassesBtn.TextSize = 13
tabPassesBtn.TextColor3 = Color3.fromRGB(255, 252, 240)
tabPassesBtn.Text = "PASES PERMANENTES"
tabPassesBtn.Parent = tabBar
Instance.new("UICorner", tabPassesBtn).CornerRadius = UDim.new(0, 8)
addTextStroke(tabPassesBtn, 1.3)

local tabPacksBtn = Instance.new("TextButton")
tabPacksBtn.Size = UDim2.new(0.333, -6, 1, 0)
tabPacksBtn.Position = UDim2.new(0.333, 3, 0, 0)
tabPacksBtn.BackgroundColor3 = Color3.fromRGB(34, 30, 44)
tabPacksBtn.BorderSizePixel = 0
tabPacksBtn.Font = Enum.Font.FredokaOne
tabPacksBtn.TextSize = 13
tabPacksBtn.TextColor3 = Color3.fromRGB(215, 210, 228)
tabPacksBtn.Text = "PACKS & RELIQUIAS"
tabPacksBtn.Parent = tabBar
Instance.new("UICorner", tabPacksBtn).CornerRadius = UDim.new(0, 8)
addTextStroke(tabPacksBtn, 1.3)

local tabArmorsBtn = Instance.new("TextButton")
tabArmorsBtn.Size = UDim2.new(0.333, -6, 1, 0)
tabArmorsBtn.Position = UDim2.new(0.666, 6, 0, 0)
tabArmorsBtn.BackgroundColor3 = Color3.fromRGB(34, 30, 44)
tabArmorsBtn.BorderSizePixel = 0
tabArmorsBtn.Font = Enum.Font.FredokaOne
tabArmorsBtn.TextSize = 13
tabArmorsBtn.TextColor3 = Color3.fromRGB(255, 225, 148)
tabArmorsBtn.Text = "ARMADURAS R$ (3D)"
tabArmorsBtn.Parent = tabBar
Instance.new("UICorner", tabArmorsBtn).CornerRadius = UDim.new(0, 8)
addTextStroke(tabArmorsBtn, 1.3)

local gridScroll = Instance.new("ScrollingFrame")
gridScroll.Size = UDim2.new(1, -32, 1, -146)
gridScroll.Position = UDim2.new(0, 16, 0, 110)
gridScroll.BackgroundTransparency = 1
gridScroll.BorderSizePixel = 0
gridScroll.ScrollBarThickness = 5
gridScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
gridScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
gridScroll.Parent = shopModal

local gridLayout = Instance.new("UIGridLayout")
gridLayout.CellSize = UDim2.new(0, 348, 0, 116)
gridLayout.CellPadding = UDim2.new(0, 14, 0, 12)
gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
gridLayout.Parent = gridScroll

local activeTab: "Passes" | "Packs" | "Armors" = "Passes"

local function renderRobuxTab()
	for _, ch in ipairs(gridScroll:GetChildren()) do
		if ch:IsA("Frame") then
			ch:Destroy()
		end
	end

	tabPassesBtn.BackgroundColor3 = if activeTab == "Passes" then Color3.fromRGB(196, 144, 42) else Color3.fromRGB(34, 30, 44)
	tabPacksBtn.BackgroundColor3 = if activeTab == "Packs" then Color3.fromRGB(196, 144, 42) else Color3.fromRGB(34, 30, 44)
	tabArmorsBtn.BackgroundColor3 = if activeTab == "Armors" then Color3.fromRGB(196, 144, 42) else Color3.fromRGB(34, 30, 44)

	if activeTab == "Passes" then
		for idx, gp in ipairs(RobuxShopConfig.GAMEPASSES) do
			local acc = Color3.fromRGB(gp.AccentColor[1], gp.AccentColor[2], gp.AccentColor[3])
			local owned = (player:GetAttribute(gp.AttributeKey) == true)
			local card = Instance.new("Frame")
			card.LayoutOrder = idx
			card.BackgroundColor3 = Color3.fromRGB(26, 22, 34)
			card.BorderSizePixel = 0
			card.Parent = gridScroll
			Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)
			addStroke(card, acc, 1.8)

			local t = Instance.new("TextLabel")
			t.Size = UDim2.new(1, -24, 0, 24)
			t.Position = UDim2.new(0, 12, 0, 10)
			t.BackgroundTransparency = 1
			t.TextXAlignment = Enum.TextXAlignment.Left
			t.Font = Enum.Font.FredokaOne
			t.TextSize = 16
			t.TextColor3 = acc
			t.Text = gp.Name
			t.Parent = card
			addTextStroke(t, 1.2)

			local d = Instance.new("TextLabel")
			d.Size = UDim2.new(1, -24, 0, 36)
			d.Position = UDim2.new(0, 12, 0, 34)
			d.BackgroundTransparency = 1
			d.TextXAlignment = Enum.TextXAlignment.Left
			d.TextYAlignment = Enum.TextYAlignment.Top
			d.TextWrapped = true
			d.Font = Enum.Font.GothamMedium
			d.TextSize = 11
			d.TextColor3 = Color3.fromRGB(224, 220, 234)
			d.Text = gp.Description
			d.Parent = card

			local buyBtn = Instance.new("TextButton")
			buyBtn.Size = UDim2.new(1, -24, 0, 30)
			buyBtn.Position = UDim2.new(0, 12, 1, -38)
			buyBtn.BackgroundColor3 = if owned then Color3.fromRGB(36, 118, 72) else Color3.fromRGB(212, 152, 38)
			buyBtn.BorderSizePixel = 0
			buyBtn.Font = Enum.Font.FredokaOne
			buyBtn.TextSize = 13
			buyBtn.TextColor3 = Color3.fromRGB(255, 252, 242)
			buyBtn.Text = if owned then "ACTIVO PERMANENTEMENTE" else string.format("OBTENER — %d R$", gp.RobuxPrice)
			buyBtn.Parent = card
			Instance.new("UICorner", buyBtn).CornerRadius = UDim.new(0, 7)
			addTextStroke(buyBtn, 1.2)
			buyBtn.MouseButton1Click:Connect(function()
				if owned then
					showShopNotice("Ya tienes activo este pase permanente.", Color3.fromRGB(110, 242, 154))
					return
				end
				if gp.GamePassId <= 0 then
					showShopNotice("Próximamente disponible al publicar el pase en Creator Hub.", Color3.fromRGB(255, 214, 108))
					return
				end
				MarketplaceService:PromptGamePassPurchase(player, gp.GamePassId)
			end)
		end
	elseif activeTab == "Packs" then
		for idx, prod in ipairs(RobuxShopConfig.PRODUCTS) do
			local acc = Color3.fromRGB(prod.AccentColor[1], prod.AccentColor[2], prod.AccentColor[3])
			local card = Instance.new("Frame")
			card.LayoutOrder = idx
			card.BackgroundColor3 = Color3.fromRGB(26, 22, 34)
			card.BorderSizePixel = 0
			card.Parent = gridScroll
			Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)
			addStroke(card, acc, 1.8)

			local t = Instance.new("TextLabel")
			t.Size = UDim2.new(1, -24, 0, 24)
			t.Position = UDim2.new(0, 12, 0, 10)
			t.BackgroundTransparency = 1
			t.TextXAlignment = Enum.TextXAlignment.Left
			t.Font = Enum.Font.FredokaOne
			t.TextSize = 15
			t.TextColor3 = acc
			t.Text = prod.Name
			t.Parent = card
			addTextStroke(t, 1.2)

			local d = Instance.new("TextLabel")
			d.Size = UDim2.new(1, -24, 0, 36)
			d.Position = UDim2.new(0, 12, 0, 34)
			d.BackgroundTransparency = 1
			d.TextXAlignment = Enum.TextXAlignment.Left
			d.TextYAlignment = Enum.TextYAlignment.Top
			d.TextWrapped = true
			d.Font = Enum.Font.GothamMedium
			d.TextSize = 11
			d.TextColor3 = Color3.fromRGB(224, 220, 234)
			d.Text = prod.Description
			d.Parent = card

			local buyBtn = Instance.new("TextButton")
			buyBtn.Size = UDim2.new(1, -24, 0, 30)
			buyBtn.Position = UDim2.new(0, 12, 1, -38)
			buyBtn.BackgroundColor3 = Color3.fromRGB(192, 42, 54)
			buyBtn.BorderSizePixel = 0
			buyBtn.Font = Enum.Font.FredokaOne
			buyBtn.TextSize = 13
			buyBtn.TextColor3 = Color3.fromRGB(255, 252, 242)
			buyBtn.Text = string.format("COMPRAR — %d R$", prod.RobuxPrice)
			buyBtn.Parent = card
			Instance.new("UICorner", buyBtn).CornerRadius = UDim.new(0, 7)
			addTextStroke(buyBtn, 1.2)
			buyBtn.MouseButton1Click:Connect(function()
				if prod.ProductId <= 0 then
					showShopNotice("Próximamente disponible al publicar el paquete en Creator Hub.", Color3.fromRGB(255, 214, 108))
					return
				end
				MarketplaceService:PromptProductPurchase(player, prod.ProductId)
			end)
		end
	else
		local orderIdx = 0
		for _, aDef in ipairs(ArmorCatalog.List) do
			if aDef.Tier == "Premium" then
				orderIdx += 1
				local acc = Color3.fromRGB(aDef.AccentColor[1], aDef.AccentColor[2], aDef.AccentColor[3])
				local isEq = (tostring(player:GetAttribute("EquippedArmor") or "") == aDef.Id)
				local card = Instance.new("Frame")
				card.LayoutOrder = orderIdx
				card.BackgroundColor3 = Color3.fromRGB(26, 22, 34)
				card.BorderSizePixel = 0
				card.Parent = gridScroll
				Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)
				addStroke(card, acc, 1.8)

				local t = Instance.new("TextLabel")
				t.Size = UDim2.new(1, -24, 0, 22)
				t.Position = UDim2.new(0, 12, 0, 8)
				t.BackgroundTransparency = 1
				t.TextXAlignment = Enum.TextXAlignment.Left
				t.Font = Enum.Font.FredokaOne
				t.TextSize = 15
				t.TextColor3 = acc
				t.Text = aDef.Name
				t.Parent = card
				addTextStroke(t, 1.2)

				local passivesNames: { string } = {}
				for _, p in ipairs(aDef.Passives) do
					table.insert(passivesNames, p.Name)
				end
				local summary = string.format(
					"+%d HP · +%d%% Def | Pasivas: %s",
					aDef.Stats.BonusHP,
					math.floor(aDef.Stats.BonusDefense * 100 + 0.5),
					table.concat(passivesNames, " + ")
				)

				local d = Instance.new("TextLabel")
				d.Size = UDim2.new(1, -24, 0, 38)
				d.Position = UDim2.new(0, 12, 0, 31)
				d.BackgroundTransparency = 1
				d.TextXAlignment = Enum.TextXAlignment.Left
				d.TextYAlignment = Enum.TextYAlignment.Top
				d.TextWrapped = true
				d.Font = Enum.Font.GothamMedium
				d.TextSize = 11
				d.TextColor3 = Color3.fromRGB(228, 222, 238)
				d.Text = summary
				d.Parent = card

				local viewBtn = Instance.new("TextButton")
				viewBtn.Size = UDim2.new(1, -24, 0, 30)
				viewBtn.Position = UDim2.new(0, 12, 1, -38)
				viewBtn.BackgroundColor3 = if isEq then Color3.fromRGB(36, 118, 72) else Color3.fromRGB(205, 146, 38)
				viewBtn.BorderSizePixel = 0
				viewBtn.Font = Enum.Font.FredokaOne
				viewBtn.TextSize = 12
				viewBtn.TextColor3 = Color3.fromRGB(255, 252, 242)
				viewBtn.Text = if isEq then "EQUIPADA — VER EN 3D [K]" else string.format("VER 3D / OBTENER — %d R$", aDef.RobuxPrice or 399)
				viewBtn.Parent = card
				Instance.new("UICorner", viewBtn).CornerRadius = UDim.new(0, 7)
				addTextStroke(viewBtn, 1.2)
				viewBtn.MouseButton1Click:Connect(function()
					player:SetAttribute("ArmorFocusId", aDef.Id)
					player:SetAttribute("ActiveMenuPanel", "Armors")
				end)
			end
		end
	end
end

tabPassesBtn.MouseButton1Click:Connect(function()
	activeTab = "Passes"
	renderRobuxTab()
end)
tabPacksBtn.MouseButton1Click:Connect(function()
	activeTab = "Packs"
	renderRobuxTab()
end)
tabArmorsBtn.MouseButton1Click:Connect(function()
	activeTab = "Armors"
	renderRobuxTab()
end)

-- ============================================================================
-- 2. MODAL DE CÓDIGOS PROMOCIONALES (DisplayOrder = 16)
-- ============================================================================
local codeGui = Instance.new("ScreenGui")
codeGui.Name = "PromoCodesUI"
codeGui.ResetOnSpawn = false
codeGui.IgnoreGuiInset = true
codeGui.DisplayOrder = 16
codeGui.Enabled = false
codeGui.Parent = playerGui

local codeBackdrop = Instance.new("Frame")
codeBackdrop.Size = UDim2.fromScale(1, 1)
codeBackdrop.BackgroundColor3 = Color3.fromRGB(6, 6, 10)
codeBackdrop.BackgroundTransparency = 0.35
codeBackdrop.BorderSizePixel = 0
codeBackdrop.Parent = codeGui

local codeModal = Instance.new("Frame")
codeModal.AnchorPoint = Vector2.new(0.5, 0.5)
codeModal.Position = UDim2.fromScale(0.5, 0.5)
codeModal.Size = UDim2.new(0, 440, 0, 240)
codeModal.BackgroundColor3 = Color3.fromRGB(18, 16, 26)
codeModal.BorderSizePixel = 0
codeModal.Parent = codeBackdrop
Instance.new("UICorner", codeModal).CornerRadius = UDim.new(0, 14)
addStroke(codeModal, Color3.fromRGB(186, 142, 52), 2.2)

local cTitle = Instance.new("TextLabel")
cTitle.Size = UDim2.new(1, -60, 0, 36)
cTitle.Position = UDim2.new(0, 18, 0, 12)
cTitle.BackgroundTransparency = 1
cTitle.TextXAlignment = Enum.TextXAlignment.Left
cTitle.Font = Enum.Font.Fondamento
cTitle.TextSize = 23
cTitle.TextColor3 = Color3.fromRGB(255, 232, 146)
cTitle.Text = "CÓDIGOS PROMOCIONALES"
cTitle.Parent = codeModal

local cClose = Instance.new("TextButton")
cClose.Size = UDim2.new(0, 32, 0, 32)
cClose.Position = UDim2.new(1, -42, 0, 12)
cClose.BackgroundColor3 = Color3.fromRGB(186, 36, 46)
cClose.BorderSizePixel = 0
cClose.Font = Enum.Font.FredokaOne
cClose.TextSize = 16
cClose.TextColor3 = Color3.fromRGB(255, 255, 255)
cClose.Text = "X"
cClose.Parent = codeModal
Instance.new("UICorner", cClose).CornerRadius = UDim.new(0, 7)
cClose.MouseButton1Click:Connect(function()
	player:SetAttribute("ActiveMenuPanel", "")
end)

local cSub = Instance.new("TextLabel")
cSub.Size = UDim2.new(1, -36, 0, 28)
cSub.Position = UDim2.new(0, 18, 0, 50)
cSub.BackgroundTransparency = 1
cSub.TextXAlignment = Enum.TextXAlignment.Left
cSub.Font = Enum.Font.GothamMedium
cSub.TextSize = 12
cSub.TextColor3 = Color3.fromRGB(205, 200, 220)
cSub.Text = "Ingresa un código de TikTok o lanzamiento (ej. QUITO2026):"
cSub.Parent = codeModal

local codeInput = Instance.new("TextBox")
codeInput.Size = UDim2.new(1, -36, 0, 40)
codeInput.Position = UDim2.new(0, 18, 0, 86)
codeInput.BackgroundColor3 = Color3.fromRGB(10, 10, 16)
codeInput.BorderSizePixel = 0
codeInput.Font = Enum.Font.FredokaOne
codeInput.TextSize = 16
codeInput.TextColor3 = Color3.fromRGB(255, 245, 212)
codeInput.PlaceholderText = "ESCRIBE TU CÓDIGO AQUÍ..."
codeInput.PlaceholderColor3 = Color3.fromRGB(122, 118, 138)
codeInput.Text = ""
codeInput.ClearTextOnFocus = false
codeInput.Parent = codeModal
Instance.new("UICorner", codeInput).CornerRadius = UDim.new(0, 8)
addStroke(codeInput, Color3.fromRGB(168, 132, 52), 1.5)

local codeFeedback = Instance.new("TextLabel")
codeFeedback.Size = UDim2.new(1, -36, 0, 24)
codeFeedback.Position = UDim2.new(0, 18, 0, 134)
codeFeedback.BackgroundTransparency = 1
codeFeedback.Font = Enum.Font.GothamBold
codeFeedback.TextSize = 12
codeFeedback.TextColor3 = Color3.fromRGB(130, 248, 165)
codeFeedback.Text = ""
codeFeedback.Parent = codeModal

local redeemBusy = false
local redeemBtn = Instance.new("TextButton")
redeemBtn.Size = UDim2.new(1, -36, 0, 42)
redeemBtn.Position = UDim2.new(0, 18, 1, -56)
redeemBtn.BackgroundColor3 = Color3.fromRGB(214, 156, 38)
redeemBtn.BorderSizePixel = 0
redeemBtn.Font = Enum.Font.FredokaOne
redeemBtn.TextSize = 16
redeemBtn.TextColor3 = Color3.fromRGB(255, 252, 242)
redeemBtn.Text = "CANJEAR CÓDIGO"
redeemBtn.Parent = codeModal
Instance.new("UICorner", redeemBtn).CornerRadius = UDim.new(0, 8)
addTextStroke(redeemBtn, 1.4)

redeemBtn.MouseButton1Click:Connect(function()
	if redeemBusy then return end
	redeemBusy = true
	codeFeedback.Text = "Verificando código..."
	codeFeedback.TextColor3 = Color3.fromRGB(255, 226, 120)

	local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
	local fn = remotesFolder and remotesFolder:FindFirstChild("RedeemPromoCode")
	local ok, res = pcall(function()
		if fn and fn:IsA("RemoteFunction") then
			return fn:InvokeServer(codeInput.Text)
		end
		return { Success = false, Message = "Servicio de códigos no disponible." }
	end)
	redeemBusy = false

	if ok and type(res) == "table" then
		codeFeedback.Text = tostring(res.Message or "")
		codeFeedback.TextColor3 = if res.Success then Color3.fromRGB(115, 245, 155) else Color3.fromRGB(255, 118, 118)
		if res.Success then
			codeInput.Text = ""
		end
	else
		codeFeedback.Text = "Error al canjear código."
		codeFeedback.TextColor3 = Color3.fromRGB(255, 118, 118)
	end
end)

-- Sincronización con ActiveMenuPanel + HideBottomDock + Escape
local function syncPanels()
	local active = tostring(player:GetAttribute("ActiveMenuPanel") or "")
	local showShop = (active == "RobuxShop")
	local showCodes = (active == "PromoCodes")
	if showShop then
		renderRobuxTab()
	end
	shopGui.Enabled = showShop
	codeGui.Enabled = showCodes
	if showShop or showCodes then
		player:SetAttribute("HideBottomDock", true)
	elseif active == "" then
		player:SetAttribute("HideBottomDock", false)
	end
end

player:GetAttributeChangedSignal("ActiveMenuPanel"):Connect(syncPanels)
syncPanels()

UserInputService.InputBegan:Connect(function(input: InputObject)
	if input.KeyCode == Enum.KeyCode.Escape and (shopGui.Enabled or codeGui.Enabled) then
		player:SetAttribute("ActiveMenuPanel", "")
	end
end)
