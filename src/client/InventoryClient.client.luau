--!strict
-- InventoryClient.client.luau — Panel de Inventario, Materiales y Equipamiento (tecla [I] o botón HUD)
-- Sincronizado en tiempo real con DataStoreManager vía RemoteEvent "InventoryUpdate" y "EquipItem",
-- leyendo las 10 armas oficiales directamente desde WeaponConfig.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local WeaponConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeaponConfig"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local ARMOR_NAMES: { [string]: string } = {
	PeregrinoParamo = "Peregrino del Páramo (Base)",
	ArmaduraBasilica = "Armadura Basílica (+40 HP, +6% Def)",
	ArmaduraCotopaxi = "Armadura Cotopaxi (+85 HP, +12% Def)",
	ArmaduraAbismoIwia = "Armadura Abismo Iwia (+140 HP, +18% Def)",
}

local function formatWeaponLabel(weaponId: string): (string, Color3)
	local wDef = WeaponConfig.WEAPONS[weaponId]
	if not wDef then
		return weaponId, Color3.fromRGB(238, 232, 220)
	end
	local tag = if wDef.IsRobux then "[CELESTIAL]"
		elseif wDef.Rarity == "Legendary" then "[LEGENDARIA]"
		elseif wDef.Rarity == "Rare" then "[RARA]"
		else "[COMÚN]"
	local col = if wDef.IsRobux then WeaponConfig.RARITY_COLORS.Celestial
		else (WeaponConfig.RARITY_COLORS[wDef.Rarity] or Color3.fromRGB(238, 232, 220))
	return string.format("%s %s (Daño %d)", tag, wDef.DisplayName, wDef.Damage), col
end

local gui = Instance.new("ScreenGui")
gui.Name = "InventoryPersistenceUI"
gui.ResetOnSpawn = false
gui.Parent = playerGui

local toggleBtn = Instance.new("TextButton")
toggleBtn.Name = "InventoryToggleBtn"
toggleBtn.Size = UDim2.new(0, 132, 0, 32)
toggleBtn.Position = UDim2.new(1, -148, 0, 56)
toggleBtn.BackgroundColor3 = Color3.fromRGB(22, 18, 26)
toggleBtn.BackgroundTransparency = 0.12
toggleBtn.Font = Enum.Font.GothamBold
toggleBtn.TextSize = 12
toggleBtn.TextColor3 = Color3.fromRGB(245, 208, 120)
toggleBtn.Text = "Inventario [I]"
toggleBtn.Parent = gui
Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(0, 7)
local tStroke = Instance.new("UIStroke")
tStroke.Color = Color3.fromRGB(165, 126, 56)
tStroke.Thickness = 1.2
tStroke.Parent = toggleBtn

local panel = Instance.new("Frame")
panel.Name = "InventoryPanel"
panel.Size = UDim2.new(0, 560, 0, 440)
panel.Position = UDim2.new(0.5, -280, 0.5, -220)
panel.BackgroundColor3 = Color3.fromRGB(16, 14, 20)
panel.BackgroundTransparency = 0.06
panel.Visible = false
panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 10)
local pStroke = Instance.new("UIStroke")
pStroke.Color = Color3.fromRGB(185, 142, 65)
pStroke.Thickness = 1.6
pStroke.Parent = panel

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -60, 0, 32)
title.Position = UDim2.new(0, 16, 0, 10)
title.BackgroundTransparency = 1
title.TextXAlignment = Enum.TextXAlignment.Left
title.Font = Enum.Font.GothamBlack
title.TextSize = 16
title.TextColor3 = Color3.fromRGB(245, 205, 110)
title.Text = "INVENTARIO Y ARSENAL DEL CAZADOR"
title.Parent = panel

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 30, 0, 28)
closeBtn.Position = UDim2.new(1, -40, 0, 12)
closeBtn.BackgroundColor3 = Color3.fromRGB(120, 36, 36)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 14
closeBtn.TextColor3 = Color3.fromRGB(255, 245, 235)
closeBtn.Text = "X"
closeBtn.Parent = panel
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

local materialsLbl = Instance.new("TextLabel")
materialsLbl.Size = UDim2.new(1, -32, 0, 42)
materialsLbl.Position = UDim2.new(0, 16, 0, 46)
materialsLbl.BackgroundColor3 = Color3.fromRGB(26, 22, 32)
materialsLbl.Font = Enum.Font.GothamMedium
materialsLbl.TextSize = 12
materialsLbl.TextWrapped = true
materialsLbl.TextColor3 = Color3.fromRGB(225, 218, 205)
materialsLbl.Text = "Materiales: Esencia Aya Huma: 0 | Velo Dama: 0 | Núcleo Tunda: 0 | Núcleo Iwia: 0"
materialsLbl.Parent = panel
Instance.new("UICorner", materialsLbl).CornerRadius = UDim.new(0, 6)

local scroll = Instance.new("ScrollingFrame")
scroll.Size = UDim2.new(1, -32, 1, -108)
scroll.Position = UDim2.new(0, 16, 0, 96)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 6
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.Parent = panel

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 6)
listLayout.Parent = scroll

local function addSectionHeader(text: string)
	local h = Instance.new("TextLabel")
	h.Size = UDim2.new(1, -8, 0, 22)
	h.BackgroundTransparency = 1
	h.TextXAlignment = Enum.TextXAlignment.Left
	h.Font = Enum.Font.GothamBlack
	h.TextSize = 13
	h.TextColor3 = Color3.fromRGB(235, 190, 95)
	h.Text = text
	h.Parent = scroll
end

local function addEquipRow(kind: string, itemId: string, labelText: string, subtitle: string?, textColor: Color3, isEquipped: boolean)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, if subtitle then 48 else 36)
	row.BackgroundColor3 = if isEquipped then Color3.fromRGB(48, 38, 26) else Color3.fromRGB(26, 23, 32)
	row.Parent = scroll
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -120, 0, 22)
	lbl.Position = UDim2.new(0, 12, 0, if subtitle then 4 else 7)
	lbl.BackgroundTransparency = 1
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 12
	lbl.TextColor3 = textColor
	lbl.Text = labelText
	lbl.Parent = row

	if subtitle then
		local sub = Instance.new("TextLabel")
		sub.Size = UDim2.new(1, -120, 0, 18)
		sub.Position = UDim2.new(0, 12, 0, 25)
		sub.BackgroundTransparency = 1
		sub.TextXAlignment = Enum.TextXAlignment.Left
		sub.Font = Enum.Font.Gotham
		sub.TextSize = 11
		sub.TextColor3 = Color3.fromRGB(188, 184, 195)
		sub.Text = subtitle
		sub.Parent = row
	end

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0, 96, 0, 26)
	btn.Position = UDim2.new(1, -104, 0.5, -13)
	btn.BackgroundColor3 = if isEquipped then Color3.fromRGB(68, 120, 68) else Color3.fromRGB(135, 92, 34)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 11
	btn.TextColor3 = Color3.fromRGB(255, 248, 235)
	btn.Text = if isEquipped then "EQUIPADO" else "Equipar"
	btn.AutoButtonColor = not isEquipped
	btn.Parent = row
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 5)

	if not isEquipped then
		btn.MouseButton1Click:Connect(function()
			Remotes.Get("EquipItem"):FireServer({ Kind = kind, ItemId = itemId })
		end)
	end
end

local function renderInventory(payload: { [string]: any })
	for _, c in ipairs(scroll:GetChildren()) do
		if not c:IsA("UIListLayout") then
			c:Destroy()
		end
	end

	local mats = if type(payload.Materials) == "table" then payload.Materials else {}
	local pots = if type(payload.Potions) == "table" then payload.Potions else {}
	materialsLbl.Text = string.format(
		"Monedas: %d | Nivel: %d | Pociones: Curación(%d) Furia(%d)\nEsencia Aya Huma: %d | Velo Dama: %d | Núcleo Tunda: %d | Núcleo Iwia: %d",
		tonumber(payload.Coins) or 0,
		tonumber(payload.Level) or 1,
		tonumber(pots.minor_heal) or 0,
		tonumber(pots.andean_fury) or 0,
		tonumber(mats.EsenciaAyaHuma) or 0,
		tonumber(mats.VeloDama) or 0,
		tonumber(mats.NucleoTunda) or 0,
		tonumber(mats.NucleoIwia) or 0
	)

	addSectionHeader("ARMAS DESBLOQUEADAS (ARSENAL OFICIAL)")
	local eqW = tostring(payload.EquippedWeapon or "EstoqueColonial")
	local ownedW = if type(payload.OwnedWeapons) == "table" then payload.OwnedWeapons else { "EstoqueColonial" }
	for _, wId in ipairs(ownedW) do
		local idStr = tostring(wId)
		local label, col = formatWeaponLabel(idStr)
		local wDef = WeaponConfig.WEAPONS[idStr]
		addEquipRow("Weapon", idStr, label, wDef and wDef.SubstatSummary or nil, col, idStr == eqW)
	end

	addSectionHeader("ARMADURAS DESBLOQUEADAS")
	local eqA = tostring(payload.EquippedArmor or "PeregrinoParamo")
	local ownedA = if type(payload.OwnedArmors) == "table" then payload.OwnedArmors else { "PeregrinoParamo" }
	for _, aId in ipairs(ownedA) do
		local idStr = tostring(aId)
		addEquipRow("Armor", idStr, ARMOR_NAMES[idStr] or idStr, nil, Color3.fromRGB(238, 232, 220), idStr == eqA)
	end
end

Remotes.Get("InventoryUpdate").OnClientEvent:Connect(function(payload: any)
	if type(payload) == "table" then
		renderInventory(payload)
	end
end)

local function togglePanel()
	panel.Visible = not panel.Visible
end

toggleBtn.MouseButton1Click:Connect(togglePanel)
closeBtn.MouseButton1Click:Connect(function()
	panel.Visible = false
end)

UserInputService.InputBegan:Connect(function(input: InputObject, gp: boolean)
	if gp then return end
	if input.KeyCode == Enum.KeyCode.I then
		togglePanel()
	end
end)
