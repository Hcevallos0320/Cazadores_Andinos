--!strict
-- RobuxShopClient.client.luau — Tienda de Robux (PASES PERMANENTES + PACKS & RELIQUIAS)
-- y Modal de Códigos Promocionales (DisplayOrder = 16, estética colonial/dorada oscura)

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local RobuxShopConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("RobuxShopConfig"))
local ArmorCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArmorCatalog"))
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local WeaponConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeaponConfig"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Estado sincronizado de armas poseídas y rotación 3D de Viewports
local ownedWeaponsMap: { [string]: boolean } = { EstoqueColonial = true }
local equippedWeaponId = tostring(player:GetAttribute("EquippedWeapon") or "EstoqueColonial")

type RotatingPreview = {
	Viewport: ViewportFrame,
	Model: Model,
	BaseCF: CFrame,
	Speed: number,
}
local rotatingPreviews: { RotatingPreview } = {}

local function clearDeadPreviews()
	for i = #rotatingPreviews, 1, -1 do
		local entry = rotatingPreviews[i]
		if not entry.Viewport.Parent or not entry.Model.Parent then
			table.remove(rotatingPreviews, i)
		end
	end
end

local function mountWeapon3DPreview(vp: ViewportFrame, weaponId: string, spinSpeed: number?)
	for _, ch in ipairs(vp:GetChildren()) do
		if ch:IsA("WorldModel") or ch:IsA("Camera") then
			ch:Destroy()
		end
	end
	clearDeadPreviews()

	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local weaponsFolder = assets and assets:FindFirstChild("Weapons")
	local template = weaponsFolder and weaponsFolder:FindFirstChild(weaponId)
	if not template or not template:IsA("Model") then
		return
	end

	local wm = Instance.new("WorldModel")
	wm.Parent = vp

	local clone = template:Clone()
	local wDef = WeaponConfig.WEAPONS[weaponId]
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			if wDef and wDef.PartStyles then
				for styleKey, style in pairs(wDef.PartStyles) do
					if string.find(string.lower(d.Name), string.lower(styleKey), 1, true) then
						local sa = d:FindFirstChildOfClass("SurfaceAppearance")
						if sa then sa:Destroy() end
						if d:IsA("MeshPart") then
							d.TextureID = ""
						end
						d.Color = style.Color
						d.Material = style.Material
						break
					end
				end
			end
		elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") then
			d:Destroy()
		end
	end
	clone.Parent = wm

	local bbCF, bbSize = clone:GetBoundingBox()
	-- Centrar el modelo en el origen con ligera inclinación diagonal para lucir la hoja
	local pivotOffset = clone:GetPivot():ToObjectSpace(bbCF)
	local baseCF = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(14), 0, math.rad(-32)) * pivotOffset:Inverse()
	clone:PivotTo(baseCF)

	local maxDim = math.max(bbSize.X, bbSize.Y, bbSize.Z, 1.5)
	local cam = Instance.new("Camera")
	cam.FieldOfView = 36
	cam.CFrame = CFrame.lookAt(Vector3.new(0, maxDim * 0.12, maxDim * 1.65), Vector3.new(0, 0, 0))
	cam.Parent = vp
	vp.CurrentCamera = cam

	table.insert(rotatingPreviews, {
		Viewport = vp,
		Model = clone,
		BaseCF = baseCF,
		Speed = spinSpeed or 0.85,
	})
end

RunService.RenderStepped:Connect(function()
	local t = os.clock()
	for i = #rotatingPreviews, 1, -1 do
		local entry = rotatingPreviews[i]
		if not entry.Viewport.Parent or not entry.Model.Parent then
			table.remove(rotatingPreviews, i)
		elseif entry.Viewport.Visible then
			local guiAnc = entry.Viewport:FindFirstAncestorOfClass("ScreenGui")
			if guiAnc and guiAnc.Enabled then
				entry.Model:PivotTo(CFrame.Angles(0, t * entry.Speed, 0) * entry.BaseCF)
			end
		end
	end
end)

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
shopGui.IgnoreGuiInset = false
pcall(function()
	shopGui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
end)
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
closeShopBtn.Name = "CloseBtn"
closeShopBtn.Size = UDim2.new(0, 42, 0, 42)
closeShopBtn.Position = UDim2.new(1, -48, 0.5, -21)
closeShopBtn.BackgroundColor3 = Color3.fromRGB(205, 35, 35)
closeShopBtn.BorderSizePixel = 0
closeShopBtn.Font = Enum.Font.FredokaOne
closeShopBtn.TextSize = 22
closeShopBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeShopBtn.Text = "X"
closeShopBtn.Active = true
closeShopBtn.Modal = true
closeShopBtn.Parent = topBar
Instance.new("UICorner", closeShopBtn).CornerRadius = UDim.new(0, 8)
closeShopBtn.Activated:Connect(function()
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

-- Pestañas: PASES PERMANENTES | ARMAS | PACKS & RELIQUIAS | ARMADURAS R$
local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -32, 0, 36)
tabBar.Position = UDim2.new(0, 16, 0, 64)
tabBar.BackgroundTransparency = 1
tabBar.Parent = shopModal

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
tabLayout.Padding = UDim.new(0, 8)
tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
tabLayout.Parent = tabBar

local function makeTabBtn(order: number, label: string, textCol: Color3): TextButton
	local b = Instance.new("TextButton")
	b.LayoutOrder = order
	b.Size = UDim2.new(0.25, -6, 1, 0)
	b.BackgroundColor3 = Color3.fromRGB(34, 30, 44)
	b.BorderSizePixel = 0
	b.Font = Enum.Font.FredokaOne
	b.TextSize = 13
	b.TextColor3 = textCol
	b.Text = label
	b.Parent = tabBar
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	addTextStroke(b, 1.3)
	return b
end

local tabPassesBtn = makeTabBtn(1, "PASES", Color3.fromRGB(255, 252, 240))
local tabWeaponsBtn = makeTabBtn(2, "ARMAS R$", Color3.fromRGB(132, 248, 174))
local tabPacksBtn = makeTabBtn(3, "PACKS & RELIQUIAS", Color3.fromRGB(215, 210, 228))
local tabArmorsBtn = makeTabBtn(4, "ARMADURAS 3D", Color3.fromRGB(255, 225, 148))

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

local activeTab: "Passes" | "Weapons" | "Packs" | "Armors" = "Passes"

local function triggerRobuxWeaponAction(rw: RobuxShopConfig.RobuxWeaponDef, fromHudWidget: boolean)
	if ownedWeaponsMap[rw.WeaponId] then
		Remotes.Get("EquipItem"):FireServer({ Kind = "Weapon", ItemId = rw.WeaponId })
		showShopNotice("Equipaste " .. rw.DisplayName .. ".", Color3.fromRGB(115, 248, 162))
		return
	end
	if rw.AssetId <= 0 then
		if fromHudWidget then
			activeTab = "Weapons"
			player:SetAttribute("ActiveMenuPanel", "RobuxShop")
		end
		showShopNotice("Próximamente disponible al publicar el pase (" .. rw.DisplayName .. ").", Color3.fromRGB(255, 214, 108))
		return
	end
	if rw.PurchaseType == "DevProduct" then
		MarketplaceService:PromptProductPurchase(player, rw.AssetId)
	else
		MarketplaceService:PromptGamePassPurchase(player, rw.AssetId)
	end
end

local function renderRobuxTab()
	for _, ch in ipairs(gridScroll:GetChildren()) do
		if ch:IsA("Frame") then
			ch:Destroy()
		end
	end
	clearDeadPreviews()

	tabPassesBtn.BackgroundColor3 = if activeTab == "Passes" then Color3.fromRGB(196, 144, 42) else Color3.fromRGB(34, 30, 44)
	tabWeaponsBtn.BackgroundColor3 = if activeTab == "Weapons" then Color3.fromRGB(38, 146, 86) else Color3.fromRGB(34, 30, 44)
	tabPacksBtn.BackgroundColor3 = if activeTab == "Packs" then Color3.fromRGB(196, 144, 42) else Color3.fromRGB(34, 30, 44)
	tabArmorsBtn.BackgroundColor3 = if activeTab == "Armors" then Color3.fromRGB(196, 144, 42) else Color3.fromRGB(34, 30, 44)

	gridLayout.CellSize = if activeTab == "Weapons" then UDim2.new(0, 348, 0, 148) else UDim2.new(0, 348, 0, 116)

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
	elseif activeTab == "Weapons" then
		for idx, rw in ipairs(RobuxShopConfig.RobuxWeapons) do
			local acc = Color3.fromRGB(rw.AccentColor[1], rw.AccentColor[2], rw.AccentColor[3])
			local wDef = WeaponConfig.WEAPONS[rw.WeaponId]
			local isOwned = (ownedWeaponsMap[rw.WeaponId] == true)
			local isEquipped = (equippedWeaponId == rw.WeaponId)

			local card = Instance.new("Frame")
			card.Name = "WeaponCard_" .. rw.WeaponId
			card.LayoutOrder = idx
			card.BackgroundColor3 = Color3.fromRGB(22, 20, 32)
			card.BorderSizePixel = 0
			card.Parent = gridScroll
			Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)
			addStroke(card, acc, 2.0)

			-- ViewportFrame 3D real a la izquierda
			local vpBox = Instance.new("Frame")
			vpBox.Size = UDim2.new(0, 106, 1, -16)
			vpBox.Position = UDim2.new(0, 8, 0, 8)
			vpBox.BackgroundColor3 = Color3.fromRGB(12, 11, 18)
			vpBox.BorderSizePixel = 0
			vpBox.Parent = card
			Instance.new("UICorner", vpBox).CornerRadius = UDim.new(0, 8)
			addStroke(vpBox, acc, 1.2)

			local vp = Instance.new("ViewportFrame")
			vp.Size = UDim2.fromScale(1, 1)
			vp.BackgroundTransparency = 1
			vp.LightColor = Color3.fromRGB(255, 248, 232)
			vp.Ambient = Color3.fromRGB(168, 164, 182)
			vp.Parent = vpBox
			mountWeapon3DPreview(vp, rw.WeaponId, 0.9)

			-- Badge de rareza / destacado
			local badge = Instance.new("TextLabel")
			badge.Size = UDim2.new(0, 110, 0, 16)
			badge.Position = UDim2.new(0, 122, 0, 8)
			badge.BackgroundColor3 = acc
			badge.BackgroundTransparency = 0.2
			badge.BorderSizePixel = 0
			badge.Font = Enum.Font.GothamBlack
			badge.TextSize = 9
			badge.TextColor3 = Color3.fromRGB(255, 252, 240)
			badge.Text = string.upper(rw.Rarity) .. " · " .. rw.BadgeText
			badge.Parent = card
			Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 4)
			addTextStroke(badge, 1.0)

			-- Precio R$ en esquina superior derecha
			local priceTag = Instance.new("TextLabel")
			priceTag.Size = UDim2.new(0, 88, 0, 18)
			priceTag.Position = UDim2.new(1, -96, 0, 7)
			priceTag.BackgroundTransparency = 1
			priceTag.TextXAlignment = Enum.TextXAlignment.Right
			priceTag.Font = Enum.Font.FredokaOne
			priceTag.TextSize = 14
			priceTag.TextColor3 = if isOwned then Color3.fromRGB(120, 246, 162) else Color3.fromRGB(110, 242, 148)
			priceTag.Text = if isOwned then "EN PROPIEDAD" else string.format("%d R$", rw.PriceRobux)
			priceTag.Parent = card
			addTextStroke(priceTag, 1.2)

			local nameLbl = Instance.new("TextLabel")
			nameLbl.Size = UDim2.new(1, -130, 0, 22)
			nameLbl.Position = UDim2.new(0, 122, 0, 28)
			nameLbl.BackgroundTransparency = 1
			nameLbl.TextXAlignment = Enum.TextXAlignment.Left
			nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
			nameLbl.Font = Enum.Font.FredokaOne
			nameLbl.TextSize = 14
			nameLbl.TextColor3 = Color3.fromRGB(255, 246, 218)
			nameLbl.Text = rw.DisplayName
			nameLbl.Parent = card
			addTextStroke(nameLbl, 1.2)

			local statsLbl = Instance.new("TextLabel")
			statsLbl.Size = UDim2.new(1, -130, 0, 40)
			statsLbl.Position = UDim2.new(0, 122, 0, 50)
			statsLbl.BackgroundTransparency = 1
			statsLbl.TextXAlignment = Enum.TextXAlignment.Left
			statsLbl.TextYAlignment = Enum.TextYAlignment.Top
			statsLbl.TextWrapped = true
			statsLbl.Font = Enum.Font.GothamMedium
			statsLbl.TextSize = 11
			statsLbl.TextColor3 = Color3.fromRGB(218, 214, 232)
			local baseDmg = if wDef then wDef.Damage else 0
			statsLbl.Text = string.format("Daño Base: %d | %s", baseDmg, rw.Tagline)
			statsLbl.Parent = card

			local buyBtn = Instance.new("TextButton")
			buyBtn.Size = UDim2.new(1, -130, 0, 32)
			buyBtn.Position = UDim2.new(0, 122, 1, -40)
			buyBtn.BackgroundColor3 = if isEquipped
				then Color3.fromRGB(36, 118, 72)
				elseif isOwned then Color3.fromRGB(212, 154, 42)
				else Color3.fromRGB(38, 162, 86)
			buyBtn.BorderSizePixel = 0
			buyBtn.Font = Enum.Font.FredokaOne
			buyBtn.TextSize = 13
			buyBtn.TextColor3 = Color3.fromRGB(255, 252, 242)
			buyBtn.Text = if isEquipped
				then "YA LA TIENES (EQUIPADA)"
				elseif isOwned then "EQUIPAR AHORA"
				else string.format("COMPRAR R$ — %d R$", rw.PriceRobux)
			buyBtn.Parent = card
			Instance.new("UICorner", buyBtn).CornerRadius = UDim.new(0, 7)
			addTextStroke(buyBtn, 1.2)

			buyBtn.MouseButton1Click:Connect(function()
				triggerRobuxWeaponAction(rw, false)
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
tabWeaponsBtn.MouseButton1Click:Connect(function()
	activeTab = "Weapons"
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

-- ============================================================================
-- 3. WIDGET PROMOCIONAL 3D DE ARMAS POR ROBUX EN HUD (Esquina Inferior Izquierda)
-- ============================================================================
local promoGui = Instance.new("ScreenGui")
promoGui.Name = "RobuxWeaponPromoHUD"
promoGui.ResetOnSpawn = false
promoGui.IgnoreGuiInset = true
promoGui.DisplayOrder = 3
promoGui.Enabled = true
promoGui.Parent = playerGui

local promoCard = Instance.new("Frame")
promoCard.Name = "PromoWeaponCard"
promoCard.AnchorPoint = Vector2.new(0, 1)
promoCard.Position = UDim2.new(0, 20, 1, -18)
promoCard.Size = UDim2.new(0, 160, 0, 168)
promoCard.BackgroundColor3 = Color3.fromRGB(16, 14, 24)
promoCard.BackgroundTransparency = 0.08
promoCard.BorderSizePixel = 0
promoCard.Parent = promoGui
Instance.new("UICorner", promoCard).CornerRadius = UDim.new(0, 11)
local promoStroke = addStroke(promoCard, Color3.fromRGB(238, 186, 56), 2.0)

local promoGrad = Instance.new("UIGradient")
promoGrad.Color = ColorSequence.new(Color3.fromRGB(34, 24, 44), Color3.fromRGB(14, 12, 20))
promoGrad.Rotation = 90
promoGrad.Parent = promoCard

-- Encabezado brillante: OFERTA R$ + botón minimizar (-)
local promoHeader = Instance.new("Frame")
promoHeader.Size = UDim2.new(1, 0, 0, 24)
promoHeader.BackgroundColor3 = Color3.fromRGB(154, 104, 26)
promoHeader.BackgroundTransparency = 0.15
promoHeader.BorderSizePixel = 0
promoHeader.Parent = promoCard
Instance.new("UICorner", promoHeader).CornerRadius = UDim.new(0, 10)

local promoBadgeLbl = Instance.new("TextLabel")
promoBadgeLbl.Size = UDim2.new(1, -28, 1, 0)
promoBadgeLbl.Position = UDim2.new(0, 8, 0, 0)
promoBadgeLbl.BackgroundTransparency = 1
promoBadgeLbl.TextXAlignment = Enum.TextXAlignment.Left
promoBadgeLbl.Font = Enum.Font.GothamBlack
promoBadgeLbl.TextSize = 10
promoBadgeLbl.TextColor3 = Color3.fromRGB(255, 240, 182)
promoBadgeLbl.Text = "★ OFERTA R$"
promoBadgeLbl.Parent = promoHeader
addTextStroke(promoBadgeLbl, 1.1)

local minimizeBtn = Instance.new("TextButton")
minimizeBtn.Name = "MinimizeBtn"
minimizeBtn.Size = UDim2.new(0, 20, 0, 18)
minimizeBtn.Position = UDim2.new(1, -24, 0.5, -9)
minimizeBtn.BackgroundColor3 = Color3.fromRGB(28, 24, 38)
minimizeBtn.BorderSizePixel = 0
minimizeBtn.Font = Enum.Font.FredokaOne
minimizeBtn.TextSize = 14
minimizeBtn.TextColor3 = Color3.fromRGB(240, 232, 210)
minimizeBtn.Text = "−"
minimizeBtn.ZIndex = 4
minimizeBtn.Parent = promoHeader
Instance.new("UICorner", minimizeBtn).CornerRadius = UDim.new(0, 5)

-- Botón clicable sobre el cuerpo de la tarjeta
local promoClickBtn = Instance.new("TextButton")
promoClickBtn.Name = "PromoClickArea"
promoClickBtn.Size = UDim2.new(1, 0, 1, -24)
promoClickBtn.Position = UDim2.new(0, 0, 0, 24)
promoClickBtn.BackgroundTransparency = 1
promoClickBtn.Text = ""
promoClickBtn.ZIndex = 3
promoClickBtn.Parent = promoCard

local promoVP = Instance.new("ViewportFrame")
promoVP.Name = "WeaponViewport3D"
promoVP.Size = UDim2.new(1, -14, 0, 82)
promoVP.Position = UDim2.new(0, 7, 0, 28)
promoVP.BackgroundColor3 = Color3.fromRGB(10, 9, 16)
promoVP.BackgroundTransparency = 0.25
promoVP.BorderSizePixel = 0
promoVP.LightColor = Color3.fromRGB(255, 248, 232)
promoVP.Ambient = Color3.fromRGB(168, 164, 182)
promoVP.Parent = promoCard
Instance.new("UICorner", promoVP).CornerRadius = UDim.new(0, 8)

local promoNameLbl = Instance.new("TextLabel")
promoNameLbl.Size = UDim2.new(1, -12, 0, 26)
promoNameLbl.Position = UDim2.new(0, 6, 0, 112)
promoNameLbl.BackgroundTransparency = 1
promoNameLbl.TextWrapped = true
promoNameLbl.Font = Enum.Font.FredokaOne
promoNameLbl.TextSize = 11
promoNameLbl.TextColor3 = Color3.fromRGB(255, 246, 222)
promoNameLbl.Text = ""
promoNameLbl.Parent = promoCard
addTextStroke(promoNameLbl, 1.1)

local promoPricePill = Instance.new("TextLabel")
promoPricePill.Size = UDim2.new(1, -16, 0, 22)
promoPricePill.Position = UDim2.new(0, 8, 1, -28)
promoPricePill.BackgroundColor3 = Color3.fromRGB(34, 148, 82)
promoPricePill.BorderSizePixel = 0
promoPricePill.Font = Enum.Font.FredokaOne
promoPricePill.TextSize = 12
promoPricePill.TextColor3 = Color3.fromRGB(255, 254, 244)
promoPricePill.Text = "299 R$"
promoPricePill.Parent = promoCard
Instance.new("UICorner", promoPricePill).CornerRadius = UDim.new(0, 6)
addTextStroke(promoPricePill, 1.2)

-- Mini-botón discreto cuando el jugador minimiza el widget
local promoMiniBtn = Instance.new("TextButton")
promoMiniBtn.Name = "PromoMiniToggle"
promoMiniBtn.AnchorPoint = Vector2.new(0, 1)
promoMiniBtn.Position = UDim2.new(0, 20, 1, -18)
promoMiniBtn.Size = UDim2.new(0, 148, 0, 30)
promoMiniBtn.BackgroundColor3 = Color3.fromRGB(26, 20, 36)
promoMiniBtn.BackgroundTransparency = 0.1
promoMiniBtn.BorderSizePixel = 0
promoMiniBtn.Font = Enum.Font.FredokaOne
promoMiniBtn.TextSize = 12
promoMiniBtn.TextColor3 = Color3.fromRGB(255, 224, 112)
promoMiniBtn.Text = "★ ARMA R$  [+]"
promoMiniBtn.Visible = false
promoMiniBtn.Parent = promoGui
Instance.new("UICorner", promoMiniBtn).CornerRadius = UDim.new(0, 8)
addStroke(promoMiniBtn, Color3.fromRGB(224, 174, 52), 1.6)
addTextStroke(promoMiniBtn, 1.1)

local isPromoMinimized = false
local promoIndex = 1
local currentPromoWeapon: RobuxShopConfig.RobuxWeaponDef? = nil

local function getUnownedRobuxWeapons(): { RobuxShopConfig.RobuxWeaponDef }
	local list: { RobuxShopConfig.RobuxWeaponDef } = {}
	for _, rw in ipairs(RobuxShopConfig.RobuxWeapons) do
		if not ownedWeaponsMap[rw.WeaponId] then
			table.insert(list, rw)
		end
	end
	return list
end

local function updatePromoVisibility()
	local unowned = getUnownedRobuxWeapons()
	local activeMenu = tostring(player:GetAttribute("ActiveMenuPanel") or "")
	local hideDock = (player:GetAttribute("HideBottomDock") == true)
	local cutsceneOn = (player:GetAttribute("SupayCutsceneActive") == true)
	local dialogOn = (player:GetAttribute("DialogueActive") == true)
	local forceCompact = (player:GetAttribute("ForceCompactPromo") == true)
	local shouldShow = (#unowned > 0) and (activeMenu == "") and (not hideDock) and (not cutsceneOn) and (not dialogOn)

	promoGui.Enabled = shouldShow
	promoCard.Visible = shouldShow and (not isPromoMinimized) and (not forceCompact)
	promoMiniBtn.Visible = shouldShow and (isPromoMinimized or forceCompact)
end

local function refreshPromoCard(advance: boolean)
	local unowned = getUnownedRobuxWeapons()
	if #unowned == 0 then
		currentPromoWeapon = nil
		updatePromoVisibility()
		return
	end
	if advance then
		promoIndex = (promoIndex % #unowned) + 1
	elseif promoIndex > #unowned then
		promoIndex = 1
	end
	local rw = unowned[promoIndex]
	currentPromoWeapon = rw
	local acc = Color3.fromRGB(rw.AccentColor[1], rw.AccentColor[2], rw.AccentColor[3])
	promoStroke.Color = acc
	promoHeader.BackgroundColor3 = acc
	promoBadgeLbl.Text = "★ " .. rw.BadgeText
	promoNameLbl.Text = rw.DisplayName
	promoPricePill.Text = string.format("◆ %d R$ — COMPRAR", rw.PriceRobux)
	mountWeapon3DPreview(promoVP, rw.WeaponId, 1.05)
	updatePromoVisibility()
end

minimizeBtn.MouseButton1Click:Connect(function()
	isPromoMinimized = true
	updatePromoVisibility()
end)

promoMiniBtn.MouseButton1Click:Connect(function()
	isPromoMinimized = false
	updatePromoVisibility()
end)

promoClickBtn.MouseButton1Click:Connect(function()
	if currentPromoWeapon then
		triggerRobuxWeaponAction(currentPromoWeapon, true)
	end
end)

-- Pulso sutil del borde dorado + rotación automática cada 20s
task.spawn(function()
	while promoStroke.Parent do
		TweenService:Create(promoStroke, TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Thickness = 2.6 }):Play()
		task.wait(1.2)
		TweenService:Create(promoStroke, TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Thickness = 1.6 }):Play()
		task.wait(1.2)
	end
end)

task.spawn(function()
	refreshPromoCard(false)
	while true do
		task.wait(20)
		if promoGui.Enabled and not isPromoMinimized then
			refreshPromoCard(true)
		end
	end
end)

-- Sincronización en tiempo real de armas poseídas y equipada
local invRemote = Remotes.Get("InventoryUpdate")
invRemote.OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" then
		return
	end
	if type(payload.OwnedWeapons) == "table" then
		table.clear(ownedWeaponsMap)
		for _, wid in ipairs(payload.OwnedWeapons) do
			if type(wid) == "string" then
				ownedWeaponsMap[wid] = true
			end
		end
	end
	if type(payload.EquippedWeapon) == "string" then
		equippedWeaponId = payload.EquippedWeapon
	end
	if shopGui.Enabled and activeTab == "Weapons" then
		renderRobuxTab()
	end
	refreshPromoCard(false)
end)

player:GetAttributeChangedSignal("EquippedWeapon"):Connect(function()
	equippedWeaponId = tostring(player:GetAttribute("EquippedWeapon") or "EstoqueColonial")
	if shopGui.Enabled and activeTab == "Weapons" then
		renderRobuxTab()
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
	updatePromoVisibility()
end

player:GetAttributeChangedSignal("ActiveMenuPanel"):Connect(syncPanels)
player:GetAttributeChangedSignal("HideBottomDock"):Connect(updatePromoVisibility)
player:GetAttributeChangedSignal("SupayCutsceneActive"):Connect(updatePromoVisibility)
syncPanels()

UserInputService.InputBegan:Connect(function(input: InputObject)
	if input.KeyCode == Enum.KeyCode.Escape and (shopGui.Enabled or codeGui.Enabled) then
		player:SetAttribute("ActiveMenuPanel", "")
	end
end)

-- ============================================================================
-- 4. BANNER DISCRETO DE MODO DESARROLLADOR (/noagro y /dios)
-- ============================================================================
local devBannerGui = Instance.new("ScreenGui")
devBannerGui.Name = "DevStatusBannerHUD"
devBannerGui.ResetOnSpawn = false
devBannerGui.IgnoreGuiInset = true
devBannerGui.DisplayOrder = 20
devBannerGui.Enabled = false
devBannerGui.Parent = playerGui

local devPill = Instance.new("Frame")
devPill.Name = "DevBannerPill"
devPill.AnchorPoint = Vector2.new(0.5, 0)
devPill.Position = UDim2.new(0.5, 0, 0, 12)
devPill.Size = UDim2.new(0, 460, 0, 28)
devPill.BackgroundColor3 = Color3.fromRGB(16, 18, 28)
devPill.BackgroundTransparency = 0.14
devPill.BorderSizePixel = 0
devPill.Parent = devBannerGui
Instance.new("UICorner", devPill).CornerRadius = UDim.new(0, 8)
addStroke(devPill, Color3.fromRGB(92, 224, 152), 1.6)

local devLbl = Instance.new("TextLabel")
devLbl.Size = UDim2.new(1, -16, 1, 0)
devLbl.Position = UDim2.new(0, 8, 0, 0)
devLbl.BackgroundTransparency = 1
devLbl.Font = Enum.Font.GothamBold
devLbl.TextSize = 12
devLbl.TextColor3 = Color3.fromRGB(142, 250, 184)
devLbl.Text = "[DEV] MODO SIN AGRO ACTIVO — Los enemigos te ignoran"
devLbl.Parent = devPill
addTextStroke(devLbl, 1.1)

local function syncDevBanner()
	local noAggro = (player:GetAttribute("DevNoAggro") == true)
	local godMode = (player:GetAttribute("DevGodMode") == true)
	if noAggro and godMode then
		devLbl.Text = "[DEV] SIN AGRO + MODO DIOS ACTIVOS — Inmune e invisible a enemigos"
		devBannerGui.Enabled = true
	elseif noAggro then
		devLbl.Text = "[DEV] MODO SIN AGRO ACTIVO — Los enemigos te ignoran"
		devBannerGui.Enabled = true
	elseif godMode then
		devLbl.Text = "[DEV] MODO DIOS ACTIVO — Inmune a todo daño"
		devBannerGui.Enabled = true
	else
		devBannerGui.Enabled = false
	end
end

player:GetAttributeChangedSignal("DevNoAggro"):Connect(syncDevBanner)
player:GetAttributeChangedSignal("DevGodMode"):Connect(syncDevBanner)
syncDevBanner()
