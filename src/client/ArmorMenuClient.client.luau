--!strict
-- ArmorMenuClient.client.luau — Salón de Armaduras (Tecla [K] o botón en HUD)
-- Muestra las 6 Armaduras Comunes (desbloqueables) y las 3 Armaduras Premium (Robux / Situacionales)
-- con vista previa 3D giratoria en ViewportFrame, estadísticas, requisitos y las 2 pasivas exclusivas.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ArmorCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArmorCatalog"))
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local armorSyncRemote = Remotes.Get("ArmorSync")
local armorActionRemote = Remotes.Get("ArmorAction")

local unlockedSet: { [string]: boolean } = {}
local equippedId = ""
local currentTab: "Common" | "Premium" = "Common"
local selectedId = ArmorCatalog.List[1].Id

local gui = Instance.new("ScreenGui")
gui.Name = "ArmorMenuHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
pcall(function()
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
end)
gui.DisplayOrder = 14
gui.Parent = playerGui

-- Ventana modal principal (sincronizada con ActiveMenuPanel == "Armors" desde HUDClient o tecla [K])
local modal = Instance.new("Frame")
modal.Name = "ArmorModal"
modal.AnchorPoint = Vector2.new(0.5, 0.5)
modal.Size = UDim2.new(0, 790, 0, 480)
modal.Position = UDim2.new(0.5, 0, 0.53, 0)
modal.Active = true
modal.BackgroundColor3 = Color3.fromRGB(15, 13, 18)
modal.BackgroundTransparency = 0.04
modal.BorderSizePixel = 0
modal.Visible = false
modal.Parent = gui
local modalScale = Instance.new("UIScale")
modalScale.Scale = 1
modalScale.Parent = modal
Instance.new("UICorner", modal).CornerRadius = UDim.new(0, 12)
local modalStroke = Instance.new("UIStroke")
modalStroke.Color = Color3.fromRGB(195, 148, 68)
modalStroke.Thickness = 1.8
modalStroke.Parent = modal

local header = Instance.new("TextLabel")
header.Size = UDim2.new(1, -96, 0, 36)
header.Position = UDim2.new(0, 22, 0, 12)
header.BackgroundTransparency = 1
header.TextXAlignment = Enum.TextXAlignment.Left
header.Font = Enum.Font.Antique
header.TextScaled = true
header.TextColor3 = Color3.fromRGB(245, 222, 175)
header.Text = "VESTIDURAS Y RELIQUIAS DEL CAZADOR"
header.Parent = modal
local hdrLim = Instance.new("UITextSizeConstraint")
hdrLim.MinTextSize = 14
hdrLim.MaxTextSize = 26
hdrLim.Parent = header

local closeBtn = Instance.new("TextButton")
closeBtn.Name = "CloseBtn"
closeBtn.Size = UDim2.new(0, 42, 0, 42)
closeBtn.Position = UDim2.new(1, -50, 0, 8)
closeBtn.BackgroundColor3 = Color3.fromRGB(205, 35, 35)
closeBtn.BorderSizePixel = 0
closeBtn.Font = Enum.Font.FredokaOne
closeBtn.TextSize = 22
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.Text = "X"
closeBtn.Active = true
closeBtn.Modal = true
closeBtn.ZIndex = 10
closeBtn.Parent = modal
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 8)
local closeStroke = Instance.new("UIStroke")
closeStroke.Color = Color3.fromRGB(220, 175, 78)
closeStroke.Thickness = 1.6
closeStroke.Parent = closeBtn

-- Pestañas: COMUNES (6) | PREMIUM R$ (3)
local tabCommon = Instance.new("TextButton")
tabCommon.Size = UDim2.new(0, 195, 0, 34)
tabCommon.Position = UDim2.new(0, 22, 0, 54)
tabCommon.Font = Enum.Font.GothamBold
tabCommon.TextSize = 13
tabCommon.Text = "COMUNES • DESBLOQUEO (6)"
tabCommon.Parent = modal
Instance.new("UICorner", tabCommon).CornerRadius = UDim.new(0, 7)

local tabPremium = Instance.new("TextButton")
tabPremium.Size = UDim2.new(0, 195, 0, 34)
tabPremium.Position = UDim2.new(0, 226, 0, 54)
tabPremium.Font = Enum.Font.GothamBold
tabPremium.TextSize = 13
tabPremium.Text = "PREMIUM • ROBUX (3)"
tabPremium.Parent = modal
Instance.new("UICorner", tabPremium).CornerRadius = UDim.new(0, 7)

-- Columna izquierda: Lista de armaduras
local listFrame = Instance.new("ScrollingFrame")
listFrame.Size = UDim2.new(0, 275, 1, -116)
listFrame.Position = UDim2.new(0, 22, 0, 98)
listFrame.BackgroundColor3 = Color3.fromRGB(22, 19, 26)
listFrame.BorderSizePixel = 0
listFrame.ScrollBarThickness = 5
listFrame.ScrollingDirection = Enum.ScrollingDirection.Y
listFrame.ScrollingEnabled = true
listFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
listFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
listFrame.Parent = modal
Instance.new("UICorner", listFrame).CornerRadius = UDim.new(0, 9)

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 7)
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Parent = listFrame

local listPad = Instance.new("UIPadding")
listPad.PaddingTop = UDim.new(0, 8)
listPad.PaddingBottom = UDim.new(0, 8)
listPad.PaddingLeft = UDim.new(0, 8)
listPad.PaddingRight = UDim.new(0, 8)
listPad.Parent = listFrame

-- Columna derecha: Detalle + Vista 3D + Stats + Pasivas + Acción
local detailFrame = Instance.new("Frame")
detailFrame.Size = UDim2.new(1, -330, 1, -116)
detailFrame.Position = UDim2.new(0, 308, 0, 98)
detailFrame.BackgroundColor3 = Color3.fromRGB(22, 19, 26)
detailFrame.BorderSizePixel = 0
detailFrame.Parent = modal
Instance.new("UICorner", detailFrame).CornerRadius = UDim.new(0, 9)

local vp = Instance.new("ViewportFrame")
vp.Size = UDim2.new(0, 165, 0, 185)
vp.Position = UDim2.new(0, 14, 0, 14)
vp.BackgroundColor3 = Color3.fromRGB(14, 12, 17)
vp.Ambient = Color3.fromRGB(130, 115, 110)
vp.LightColor = Color3.fromRGB(255, 220, 175)
vp.LightDirection = Vector3.new(-0.5, -0.6, -0.8)
vp.Parent = detailFrame
Instance.new("UICorner", vp).CornerRadius = UDim.new(0, 8)

local vpWorld = Instance.new("WorldModel")
vpWorld.Parent = vp
local vpCam = Instance.new("Camera")
vpCam.FieldOfView = 38
vpCam.Parent = vp
vp.CurrentCamera = vpCam

local detName = Instance.new("TextLabel")
detName.Size = UDim2.new(1, -198, 0, 44)
detName.Position = UDim2.new(0, 190, 0, 14)
detName.BackgroundTransparency = 1
detName.TextXAlignment = Enum.TextXAlignment.Left
detName.TextWrapped = true
detName.TextScaled = true
detName.Font = Enum.Font.Antique
detName.TextColor3 = Color3.fromRGB(250, 232, 195)
detName.Parent = detailFrame
local detNameLim = Instance.new("UITextSizeConstraint")
detNameLim.MinTextSize = 13
detNameLim.MaxTextSize = 22
detNameLim.Parent = detName

local detEra = Instance.new("TextLabel")
detEra.Size = UDim2.new(1, -198, 0, 22)
detEra.Position = UDim2.new(0, 190, 0, 60)
detEra.BackgroundTransparency = 1
detEra.TextXAlignment = Enum.TextXAlignment.Left
detEra.TextWrapped = true
detEra.TextScaled = true
detEra.Font = Enum.Font.GothamBold
detEra.TextColor3 = Color3.fromRGB(215, 165, 78)
detEra.Parent = detailFrame
local detEraLim = Instance.new("UITextSizeConstraint")
detEraLim.MinTextSize = 10
detEraLim.MaxTextSize = 13
detEraLim.Parent = detEra

local detLore = Instance.new("TextLabel")
detLore.Size = UDim2.new(1, -198, 0, 56)
detLore.Position = UDim2.new(0, 190, 0, 82)
detLore.BackgroundTransparency = 1
detLore.TextXAlignment = Enum.TextXAlignment.Left
detLore.TextYAlignment = Enum.TextYAlignment.Top
detLore.TextWrapped = true
detLore.Font = Enum.Font.Gotham
detLore.TextSize = 12
detLore.TextColor3 = Color3.fromRGB(205, 198, 188)
detLore.Parent = detailFrame

local detStats = Instance.new("TextLabel")
detStats.Size = UDim2.new(1, -198, 0, 54)
detStats.Position = UDim2.new(0, 190, 0, 142)
detStats.BackgroundTransparency = 1
detStats.TextXAlignment = Enum.TextXAlignment.Left
detStats.TextYAlignment = Enum.TextYAlignment.Top
detStats.TextWrapped = true
detStats.Font = Enum.Font.GothamBold
detStats.TextSize = 12
detStats.TextColor3 = Color3.fromRGB(130, 225, 155)
detStats.Parent = detailFrame

local passiveBox = Instance.new("Frame")
passiveBox.Size = UDim2.new(1, -28, 0, 94)
passiveBox.Position = UDim2.new(0, 14, 0, 208)
passiveBox.BackgroundColor3 = Color3.fromRGB(30, 22, 24)
passiveBox.BorderSizePixel = 0
passiveBox.Parent = detailFrame
Instance.new("UICorner", passiveBox).CornerRadius = UDim.new(0, 8)
local passiveStroke = Instance.new("UIStroke")
passiveStroke.Color = Color3.fromRGB(205, 150, 62)
passiveStroke.Thickness = 1.2
passiveStroke.Parent = passiveBox

local passiveLbl = Instance.new("TextLabel")
passiveLbl.Size = UDim2.new(1, -20, 1, -14)
passiveLbl.Position = UDim2.new(0, 10, 0, 7)
passiveLbl.BackgroundTransparency = 1
passiveLbl.TextXAlignment = Enum.TextXAlignment.Left
passiveLbl.TextYAlignment = Enum.TextYAlignment.Top
passiveLbl.TextWrapped = true
passiveLbl.RichText = true
passiveLbl.Font = Enum.Font.Gotham
passiveLbl.TextSize = 12
passiveLbl.TextColor3 = Color3.fromRGB(240, 226, 202)
passiveLbl.Parent = passiveBox

local actionBtn = Instance.new("TextButton")
actionBtn.Size = UDim2.new(1, -28, 0, 44)
actionBtn.Position = UDim2.new(0, 14, 1, -56)
actionBtn.Font = Enum.Font.GothamBold
actionBtn.TextSize = 15
actionBtn.TextColor3 = Color3.fromRGB(255, 245, 225)
actionBtn.Parent = detailFrame
Instance.new("UICorner", actionBtn).CornerRadius = UDim.new(0, 8)

local activePreviewModel: Model? = nil
local previewBasePivot = CFrame.identity

RunService.RenderStepped:Connect(function()
	if modal.Visible and activePreviewModel and activePreviewModel.Parent then
		local yaw = os.clock() * 0.85
		activePreviewModel:PivotTo(previewBasePivot * CFrame.Angles(0, yaw, 0))
	end
end)

local function updatePreview3D(def: ArmorCatalog.ArmorDef)
	vpWorld:ClearAllChildren()
	activePreviewModel = nil

	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local armorsFolder = assets and assets:FindFirstChild("Armors")
	local tpl = (armorsFolder and armorsFolder:FindFirstChild(def.Id))
		or (assets and assets:FindFirstChild(def.Id))
	if tpl and tpl:IsA("Model") then
		local clone = tpl:Clone()
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				if string.find(d.Name, "Emissive", 1, true) then
					d.Color = Color3.fromRGB(def.AccentColor[1], def.AccentColor[2], def.AccentColor[3])
					d.Material = Enum.Material.Neon
				end
			end
		end
		clone.Parent = vpWorld
		local bCF, bSize = clone:GetBoundingBox()
		clone:PivotTo(CFrame.new(-bCF.Position) * clone:GetPivot())
		previewBasePivot = clone:GetPivot()
		local dist = math.max(bSize.X, bSize.Y, bSize.Z) * 1.45
		vpCam.CFrame = CFrame.lookAt(Vector3.new(0, 0.08, dist), Vector3.new(0, 0.05, 0))
		activePreviewModel = clone
	end
end

local function refreshUI()
	tabCommon.BackgroundColor3 = if currentTab == "Common" then Color3.fromRGB(130, 34, 34) else Color3.fromRGB(32, 28, 38)
	tabCommon.TextColor3 = if currentTab == "Common" then Color3.fromRGB(255, 240, 205) else Color3.fromRGB(175, 170, 180)
	tabPremium.BackgroundColor3 = if currentTab == "Premium" then Color3.fromRGB(175, 122, 28) else Color3.fromRGB(32, 28, 38)
	tabPremium.TextColor3 = if currentTab == "Premium" then Color3.fromRGB(255, 248, 220) else Color3.fromRGB(175, 170, 180)

	for _, c in ipairs(listFrame:GetChildren()) do
		if c:IsA("TextButton") then
			c:Destroy()
		end
	end

	local firstInTab: string? = nil
	local selectedStillInTab = false

	for _, def in ipairs(ArmorCatalog.List) do
		if def.Tier == currentTab then
			if not firstInTab then
				firstInTab = def.Id
			end
			if def.Id == selectedId then
				selectedStillInTab = true
			end
		end
	end
	if not selectedStillInTab and firstInTab then
		selectedId = firstInTab
	end

	for _, def in ipairs(ArmorCatalog.List) do
		if def.Tier ~= currentTab then
			continue
		end
		local isOwned = unlockedSet[def.Id] == true
		local isEq = (equippedId == def.Id)
		local isSel = (selectedId == def.Id)

		local row = Instance.new("TextButton")
		row.LayoutOrder = def.Order
		row.Size = UDim2.new(1, 0, 0, 50)
		row.BackgroundColor3 = if isSel then Color3.fromRGB(58, 38, 42) else Color3.fromRGB(30, 26, 36)
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.Font = Enum.Font.GothamBold
		row.TextScaled = true
		row.TextWrapped = true
		row.TextColor3 = if def.Tier == "Premium" then Color3.fromRGB(255, 215, 110) else Color3.fromRGB(235, 226, 210)
		local statusTag = if isEq then " [EQUIPADA]" elseif isOwned then " [LISTA]" else ""
		row.Text = def.Name .. statusTag
		row.Parent = listFrame
		Instance.new("UICorner", row).CornerRadius = UDim.new(0, 7)
		local rowPad = Instance.new("UIPadding")
		rowPad.PaddingLeft = UDim.new(0, 10)
		rowPad.PaddingRight = UDim.new(0, 10)
		rowPad.PaddingTop = UDim.new(0, 4)
		rowPad.PaddingBottom = UDim.new(0, 4)
		rowPad.Parent = row
		local rowTextLim = Instance.new("UITextSizeConstraint")
		rowTextLim.MinTextSize = 11
		rowTextLim.MaxTextSize = 15
		rowTextLim.Parent = row

		if isSel then
			local st = Instance.new("UIStroke")
			st.Color = Color3.fromRGB(def.AccentColor[1], def.AccentColor[2], def.AccentColor[3])
			st.Thickness = 1.5
			st.Parent = row
		end

		row.Activated:Connect(function()
			selectedId = def.Id
			refreshUI()
		end)
	end

	local sel = ArmorCatalog.Get(selectedId)
	if not sel then
		return
	end

	detName.Text = sel.Name
	detEra.Text = sel.EraStyle
	detLore.Text = sel.Lore

	local statParts = {
		string.format("+%d Vida Máx", sel.Stats.BonusHP),
		string.format("+%d Estamina", sel.Stats.BonusStamina),
		string.format("+%d%% Defensa", math.floor(sel.Stats.BonusDefense * 100 + 0.5)),
	}
	if sel.Stats.BonusSkillDmg > 0 then
		table.insert(statParts, string.format("+%d%% Daño Q/E/R", math.floor(sel.Stats.BonusSkillDmg * 100 + 0.5)))
	end
	if sel.Stats.SkillCooldownReduction > 0 then
		table.insert(statParts, string.format("-%d%% CD Q/E/R", math.floor(sel.Stats.SkillCooldownReduction * 100 + 0.5)))
	end
	detStats.Text = table.concat(statParts, "   •   ")

	if #sel.Passives > 0 then
		local lines = { "<b>PASIVAS EXCLUSIVAS (SITUACIONALES):</b>" }
		for _, p in ipairs(sel.Passives) do
			table.insert(lines, string.format("• <b>%s:</b> %s", p.Name, p.Description))
		end
		passiveLbl.Text = table.concat(lines, "\n")
	else
		passiveLbl.Text = string.format("<b>REQUISITO DE DESBLOQUEO:</b>\n• %s", sel.UnlockText)
	end

	updatePreview3D(sel)

	local isOwned = unlockedSet[sel.Id] == true
	local isEq = (equippedId == sel.Id)

	if isEq then
		actionBtn.BackgroundColor3 = Color3.fromRGB(72, 66, 78)
		actionBtn.Text = "EQUIPADA  (CLIC PARA QUITAR)"
	elseif isOwned then
		actionBtn.BackgroundColor3 = Color3.fromRGB(38, 128, 68)
		actionBtn.Text = "E Q U I P A R   A R M A D U R A"
	elseif sel.Tier == "Premium" then
		actionBtn.BackgroundColor3 = Color3.fromRGB(182, 120, 24)
		actionBtn.Text = string.format("DESBLOQUEAR CON ROBUX  (%d R$)", sel.RobuxPrice or 399)
	elseif sel.CoinCost then
		actionBtn.BackgroundColor3 = Color3.fromRGB(135, 78, 28)
		actionBtn.Text = string.format("%s  —  DESBLOQUEAR (%d MONEDAS)", sel.UnlockText, sel.CoinCost)
	else
		actionBtn.BackgroundColor3 = Color3.fromRGB(62, 32, 36)
		actionBtn.Text = "BLOQUEADA: " .. sel.UnlockText
	end
end

actionBtn.MouseButton1Click:Connect(function()
	local sel = ArmorCatalog.Get(selectedId)
	if not sel then
		return
	end
	local isOwned = unlockedSet[sel.Id] == true
	local isEq = (equippedId == sel.Id)

	if isEq then
		armorActionRemote:FireServer({ Action = "Unequip" })
	elseif isOwned then
		armorActionRemote:FireServer({ Action = "Equip", ArmorId = sel.Id })
	elseif sel.Tier == "Premium" then
		armorActionRemote:FireServer({ Action = "BuyPremium", ArmorId = sel.Id })
	elseif sel.CoinCost then
		armorActionRemote:FireServer({ Action = "UnlockCoins", ArmorId = sel.Id })
	end
end)

tabCommon.MouseButton1Click:Connect(function()
	currentTab = "Common"
	refreshUI()
end)

tabPremium.MouseButton1Click:Connect(function()
	currentTab = "Premium"
	refreshUI()
end)

local openTween: Tween? = nil
local function applyModalVisibility(show: boolean)
	if show then
		if playerGui:FindFirstChild("TitleScreenUI") or player:GetAttribute("TitleScreenActive") == true then
			player:SetAttribute("ActiveMenuPanel", "")
			return
		end
		local focusId = tostring(player:GetAttribute("ArmorFocusId") or "")
		if focusId ~= "" then
			local fDef = ArmorCatalog.Get(focusId)
			if fDef then
				currentTab = fDef.Tier
				selectedId = fDef.Id
			end
			player:SetAttribute("ArmorFocusId", "")
		end
		modal.Visible = true
		armorActionRemote:FireServer({ Action = "RequestSync" })
		refreshUI()
		if openTween then
			openTween:Cancel()
		end
		modalScale.Scale = 0.92
		openTween = TweenService:Create(modalScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1,
		})
		openTween:Play()
	else
		modal.Visible = false
	end
end

local function syncFromAttribute()
	local isArmors = (tostring(player:GetAttribute("ActiveMenuPanel") or "") == "Armors")
	if modal.Visible ~= isArmors then
		applyModalVisibility(isArmors)
	end
end

player:GetAttributeChangedSignal("ActiveMenuPanel"):Connect(syncFromAttribute)
syncFromAttribute()

closeBtn.Activated:Connect(function()
	player:SetAttribute("ActiveMenuPanel", "")
end)

UserInputService.InputBegan:Connect(function(input: InputObject)
	if UserInputService:GetFocusedTextBox() then
		return
	end
	if playerGui:FindFirstChild("TitleScreenUI") or player:GetAttribute("TitleScreenActive") == true then
		return
	end
	if input.KeyCode == Enum.KeyCode.K then
		local active = tostring(player:GetAttribute("ActiveMenuPanel") or "")
		player:SetAttribute("ActiveMenuPanel", if active == "Armors" then "" else "Armors")
	elseif input.KeyCode == Enum.KeyCode.Escape and modal.Visible then
		player:SetAttribute("ActiveMenuPanel", "")
	end
end)

armorSyncRemote.OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" then
		return
	end
	table.clear(unlockedSet)
	if type(payload.Unlocked) == "table" then
		for _, id in ipairs(payload.Unlocked) do
			if type(id) == "string" then
				unlockedSet[id] = true
			end
		end
	end
	equippedId = if type(payload.Equipped) == "string" then payload.Equipped else ""
	if modal.Visible then
		refreshUI()
	end
end)
