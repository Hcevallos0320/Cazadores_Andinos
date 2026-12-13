--!strict
-- ProgressionHUD.client.luau — Barra inferior RPG (Vida, Resistencia, XP/Nivel, ranuras Q/E/R con cooldown y candado)
-- + Panel de Personaje (tecla TAB o botón "Personaje") para repartir puntos en 4 estadísticas y mejorar habilidades.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local CombatController = require(script.Parent:WaitForChild("Controllers"):WaitForChild("CombatController"))
CombatController.Init()

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local progState = {
	Level = 1,
	XP = 0,
	XPRequired = 100,
	StatPoints = 0,
	Stats = { Vitality = 0, Stamina = 0, Defense = 0, SkillPower = 0 },
	Skills = { Q = 0, E = 0, R = 0 },
	CooldownEnd = { Q = 0, E = 0, R = 0 },
}

local gui = Instance.new("ScreenGui")
gui.Name = "ProgressionRPG_HUD"
gui.ResetOnSpawn = false
gui.Parent = playerGui

-- ============================================================================
-- 1. BARRA INFERIOR: VIDA + RESISTENCIA + XP/NIVEL + RANURAS Q/E/R
-- ============================================================================
local bottomBar = Instance.new("Frame")
bottomBar.Name = "BottomRPGBar"
bottomBar.Size = UDim2.new(0, 520, 0, 86)
bottomBar.Position = UDim2.new(0.5, -260, 1, -104)
bottomBar.BackgroundColor3 = Color3.fromRGB(16, 14, 20)
bottomBar.BackgroundTransparency = 0.18
bottomBar.BorderSizePixel = 0
bottomBar.Parent = gui
Instance.new("UICorner", bottomBar).CornerRadius = UDim.new(0, 10)
local bStroke = Instance.new("UIStroke")
bStroke.Color = Color3.fromRGB(175, 136, 64)
bStroke.Thickness = 1.4
bStroke.Parent = bottomBar

-- Vida roja
local hpBg = Instance.new("Frame")
hpBg.Size = UDim2.new(0, 240, 0, 16)
hpBg.Position = UDim2.new(0, 12, 0, 10)
hpBg.BackgroundColor3 = Color3.fromRGB(38, 20, 24)
hpBg.BorderSizePixel = 0
hpBg.Parent = bottomBar
Instance.new("UICorner", hpBg).CornerRadius = UDim.new(0, 5)
local hpFill = Instance.new("Frame")
hpFill.Size = UDim2.new(1, 0, 1, 0)
hpFill.BackgroundColor3 = Color3.fromRGB(200, 38, 46)
hpFill.BorderSizePixel = 0
hpFill.Parent = hpBg
Instance.new("UICorner", hpFill).CornerRadius = UDim.new(0, 5)
local hpTxt = Instance.new("TextLabel")
hpTxt.Size = UDim2.new(1, 0, 1, 0)
hpTxt.BackgroundTransparency = 1
hpTxt.Font = Enum.Font.GothamBold
hpTxt.TextSize = 11
hpTxt.TextColor3 = Color3.fromRGB(255, 245, 240)
hpTxt.Text = "100 / 100 HP"
hpTxt.Parent = hpBg

-- Resistencia verde/ámbar
local stBg = Instance.new("Frame")
stBg.Size = UDim2.new(0, 240, 0, 13)
stBg.Position = UDim2.new(0, 12, 0, 31)
stBg.BackgroundColor3 = Color3.fromRGB(28, 32, 24)
stBg.BorderSizePixel = 0
stBg.Parent = bottomBar
Instance.new("UICorner", stBg).CornerRadius = UDim.new(0, 4)
local stFill = Instance.new("Frame")
stFill.Size = UDim2.new(1, 0, 1, 0)
stFill.BackgroundColor3 = Color3.fromRGB(125, 205, 78)
stFill.BorderSizePixel = 0
stFill.Parent = stBg
Instance.new("UICorner", stFill).CornerRadius = UDim.new(0, 4)
local stTxt = Instance.new("TextLabel")
stTxt.Size = UDim2.new(1, 0, 1, 0)
stTxt.BackgroundTransparency = 1
stTxt.Font = Enum.Font.GothamBold
stTxt.TextSize = 10
stTxt.TextColor3 = Color3.fromRGB(245, 250, 235)
stTxt.Text = "100 / 100 Resistencia"
stTxt.Parent = stBg

-- Barra de XP + Nivel
local xpBg = Instance.new("Frame")
xpBg.Size = UDim2.new(0, 240, 0, 14)
xpBg.Position = UDim2.new(0, 12, 0, 50)
xpBg.BackgroundColor3 = Color3.fromRGB(26, 22, 34)
xpBg.BorderSizePixel = 0
xpBg.Parent = bottomBar
Instance.new("UICorner", xpBg).CornerRadius = UDim.new(0, 4)
local xpFill = Instance.new("Frame")
xpFill.Size = UDim2.new(0, 0, 1, 0)
xpFill.BackgroundColor3 = Color3.fromRGB(238, 185, 55)
xpFill.BorderSizePixel = 0
xpFill.Parent = xpBg
Instance.new("UICorner", xpFill).CornerRadius = UDim.new(0, 4)
local xpTxt = Instance.new("TextLabel")
xpTxt.Size = UDim2.new(1, 0, 1, 0)
xpTxt.BackgroundTransparency = 1
xpTxt.Font = Enum.Font.GothamBold
xpTxt.TextSize = 10
xpTxt.TextColor3 = Color3.fromRGB(255, 245, 210)
xpTxt.Text = "Nvl 1  —  0 / 100 XP"
xpTxt.Parent = xpBg

-- 3 Ranuras de Habilidades (Q, E, R)
local skillSlots: { [string]: { Lock: TextLabel, Cd: TextLabel, Lvl: TextLabel } } = {}
local skillDefs = {
	{ Key = "Q", Title = "Cóndor", X = 266 },
	{ Key = "E", Title = "Sísmico", X = 348 },
	{ Key = "R", Title = "Volcán", X = 430 },
}
for _, sd in ipairs(skillDefs) do
	local slot = Instance.new("TextButton")
	slot.Name = "SkillSlot_" .. sd.Key
	slot.Size = UDim2.new(0, 74, 0, 64)
	slot.Position = UDim2.new(0, sd.X, 0, 11)
	slot.BackgroundColor3 = Color3.fromRGB(26, 22, 32)
	slot.BorderSizePixel = 0
	slot.Text = ""
	slot.Parent = bottomBar
	Instance.new("UICorner", slot).CornerRadius = UDim.new(0, 7)
	local sStroke = Instance.new("UIStroke")
	sStroke.Color = Color3.fromRGB(165, 130, 62)
	sStroke.Thickness = 1.2
	sStroke.Parent = slot

	local keyLbl = Instance.new("TextLabel")
	keyLbl.Size = UDim2.new(0, 22, 0, 18)
	keyLbl.Position = UDim2.new(0, 4, 0, 3)
	keyLbl.BackgroundTransparency = 1
	keyLbl.Font = Enum.Font.GothamBlack
	keyLbl.TextSize = 12
	keyLbl.TextColor3 = Color3.fromRGB(255, 212, 95)
	keyLbl.Text = sd.Key
	keyLbl.Parent = slot

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, -6, 0, 18)
	nameLbl.Position = UDim2.new(0, 3, 0, 24)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.GothamBold
	nameLbl.TextSize = 11
	nameLbl.TextColor3 = Color3.fromRGB(235, 230, 220)
	nameLbl.Text = sd.Title
	nameLbl.Parent = slot

	local lvlLbl = Instance.new("TextLabel")
	lvlLbl.Size = UDim2.new(1, -6, 0, 16)
	lvlLbl.Position = UDim2.new(0, 3, 1, -18)
	lvlLbl.BackgroundTransparency = 1
	lvlLbl.Font = Enum.Font.GothamMedium
	lvlLbl.TextSize = 10
	lvlLbl.TextColor3 = Color3.fromRGB(185, 180, 170)
	lvlLbl.Text = "Bloq."
	lvlLbl.Parent = slot

	local lockLbl = Instance.new("TextLabel")
	lockLbl.Size = UDim2.new(1, 0, 1, 0)
	lockLbl.BackgroundColor3 = Color3.fromRGB(10, 8, 14)
	lockLbl.BackgroundTransparency = 0.35
	lockLbl.Font = Enum.Font.GothamBold
	lockLbl.TextSize = 18
	lockLbl.TextColor3 = Color3.fromRGB(200, 170, 100)
	lockLbl.Text = "🔒"
	lockLbl.Parent = slot
	Instance.new("UICorner", lockLbl).CornerRadius = UDim.new(0, 7)

	local cdLbl = Instance.new("TextLabel")
	cdLbl.Size = UDim2.new(1, 0, 1, 0)
	cdLbl.BackgroundColor3 = Color3.fromRGB(10, 8, 14)
	cdLbl.BackgroundTransparency = 0.28
	cdLbl.Font = Enum.Font.GothamBlack
	cdLbl.TextSize = 16
	cdLbl.TextColor3 = Color3.fromRGB(255, 225, 130)
	cdLbl.Text = ""
	cdLbl.Visible = false
	cdLbl.Parent = slot
	Instance.new("UICorner", cdLbl).CornerRadius = UDim.new(0, 7)

	slot.MouseButton1Click:Connect(function()
		CombatController.CastSkill(sd.Key :: "Q" | "E" | "R")
	end)

	skillSlots[sd.Key] = { Lock = lockLbl, Cd = cdLbl, Lvl = lvlLbl }
end

-- ============================================================================
-- 2. BOTÓN "PERSONAJE [TAB]" + PANEL DE 4 ESTADÍSTICAS Y MEJORA DE HABILIDADES
-- ============================================================================
local charBtn = Instance.new("TextButton")
charBtn.Name = "CharacterPanelButton"
charBtn.Size = UDim2.new(0, 146, 0, 30)
charBtn.Position = UDim2.new(0, 18, 0, 140)
charBtn.BackgroundColor3 = Color3.fromRGB(22, 18, 28)
charBtn.BackgroundTransparency = 0.16
charBtn.Font = Enum.Font.GothamBold
charBtn.TextSize = 12
charBtn.TextColor3 = Color3.fromRGB(245, 215, 135)
charBtn.Text = "Personaje [TAB]"
charBtn.Parent = gui
Instance.new("UICorner", charBtn).CornerRadius = UDim.new(0, 7)
local cbStroke = Instance.new("UIStroke")
cbStroke.Color = Color3.fromRGB(185, 145, 70)
cbStroke.Thickness = 1.2
cbStroke.Parent = charBtn

local modal = Instance.new("Frame")
modal.Name = "CharacterStatsModal"
modal.Size = UDim2.new(0, 420, 0, 385)
modal.Position = UDim2.new(0.5, -210, 0.5, -192)
modal.BackgroundColor3 = Color3.fromRGB(16, 14, 22)
modal.BackgroundTransparency = 0.06
modal.Visible = false
modal.Parent = gui
Instance.new("UICorner", modal).CornerRadius = UDim.new(0, 12)
local mStroke = Instance.new("UIStroke")
mStroke.Color = Color3.fromRGB(205, 160, 75)
mStroke.Thickness = 1.6
mStroke.Parent = modal

local mTitle = Instance.new("TextLabel")
mTitle.Size = UDim2.new(1, -24, 0, 32)
mTitle.Position = UDim2.new(0, 14, 0, 10)
mTitle.BackgroundTransparency = 1
mTitle.TextXAlignment = Enum.TextXAlignment.Left
mTitle.Font = Enum.Font.GothamBlack
mTitle.TextSize = 15
mTitle.TextColor3 = Color3.fromRGB(255, 220, 125)
mTitle.Text = "CAZADOR — PUNTOS DISPONIBLES: 0"
mTitle.Parent = modal

local statValueLabels: { [string]: TextLabel } = {}
local statDefs = {
	{ Key = "Vitality", Label = "Vida (+20 HP)", Y = 52 },
	{ Key = "Stamina", Label = "Resistencia (+15 Max + Regen)", Y = 94 },
	{ Key = "Defense", Label = "Defensa (+2.5% Reducción, max 55%)", Y = 136 },
	{ Key = "SkillPower", Label = "Maestría (+8% Daño Hab / -3% CD)", Y = 178 },
}
for _, st in ipairs(statDefs) do
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -28, 0, 34)
	row.Position = UDim2.new(0, 14, 0, st.Y)
	row.BackgroundColor3 = Color3.fromRGB(26, 22, 34)
	row.Parent = modal
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -90, 1, 0)
	lbl.Position = UDim2.new(0, 10, 0, 0)
	lbl.BackgroundTransparency = 1
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 12
	lbl.TextColor3 = Color3.fromRGB(235, 230, 220)
	lbl.Text = st.Label .. ": 0"
	lbl.Parent = row
	statValueLabels[st.Key] = lbl

	local addBtn = Instance.new("TextButton")
	addBtn.Size = UDim2.new(0, 62, 0, 24)
	addBtn.Position = UDim2.new(1, -70, 0.5, -12)
	addBtn.BackgroundColor3 = Color3.fromRGB(165, 118, 38)
	addBtn.Font = Enum.Font.GothamBlack
	addBtn.TextSize = 12
	addBtn.TextColor3 = Color3.fromRGB(255, 250, 235)
	addBtn.Text = "+1"
	addBtn.Parent = row
	Instance.new("UICorner", addBtn).CornerRadius = UDim.new(0, 5)
	addBtn.MouseButton1Click:Connect(function()
		Remotes.Get("AllocateStat"):FireServer(st.Key)
	end)
end

-- Sección de Habilidades (Q, E, R) mejorables con monedas o 1 Punto
local skHeader = Instance.new("TextLabel")
skHeader.Size = UDim2.new(1, -28, 0, 22)
skHeader.Position = UDim2.new(0, 14, 0, 222)
skHeader.BackgroundTransparency = 1
skHeader.TextXAlignment = Enum.TextXAlignment.Left
skHeader.Font = Enum.Font.GothamBlack
skHeader.TextSize = 12
skHeader.TextColor3 = Color3.fromRGB(255, 198, 85)
skHeader.Text = "HABILIDADES ESPECIALES (COMPRAR / SUBIR NVL 1–5)"
skHeader.Parent = modal

local skillModalLabels: { [string]: TextLabel } = {}
local skRows = {
	{ Key = "Q", Name = "[Q] Tajo del Cóndor", Y = 248 },
	{ Key = "E", Name = "[E] Golpe Sísmico Andino", Y = 290 },
	{ Key = "R", Name = "[R] Furia del Volcán", Y = 332 },
}
for _, sr in ipairs(skRows) do
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -28, 0, 34)
	row.Position = UDim2.new(0, 14, 0, sr.Y)
	row.BackgroundColor3 = Color3.fromRGB(26, 22, 34)
	row.Parent = modal
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -150, 1, 0)
	lbl.Position = UDim2.new(0, 10, 0, 0)
	lbl.BackgroundTransparency = 1
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 11
	lbl.TextColor3 = Color3.fromRGB(235, 225, 210)
	lbl.Text = sr.Name .. " (Nvl 0)"
	lbl.Parent = row
	skillModalLabels[sr.Key] = lbl

	local buyCoins = Instance.new("TextButton")
	buyCoins.Size = UDim2.new(0, 68, 0, 24)
	buyCoins.Position = UDim2.new(1, -142, 0.5, -12)
	buyCoins.BackgroundColor3 = Color3.fromRGB(155, 110, 35)
	buyCoins.Font = Enum.Font.GothamBold
	buyCoins.TextSize = 11
	buyCoins.TextColor3 = Color3.fromRGB(255, 248, 230)
	buyCoins.Text = "Monedas"
	buyCoins.Parent = row
	Instance.new("UICorner", buyCoins).CornerRadius = UDim.new(0, 5)
	buyCoins.MouseButton1Click:Connect(function()
		Remotes.Get("BuyOrUpgradeSkill"):FireServer({ Skill = sr.Key, UseStatPoint = false })
	end)

	local buyPt = Instance.new("TextButton")
	buyPt.Size = UDim2.new(0, 64, 0, 24)
	buyPt.Position = UDim2.new(1, -68, 0.5, -12)
	buyPt.BackgroundColor3 = Color3.fromRGB(85, 65, 130)
	buyPt.Font = Enum.Font.GothamBold
	buyPt.TextSize = 11
	buyPt.TextColor3 = Color3.fromRGB(245, 240, 255)
	buyPt.Text = "1 Punto"
	buyPt.Parent = row
	Instance.new("UICorner", buyPt).CornerRadius = UDim.new(0, 5)
	buyPt.MouseButton1Click:Connect(function()
		Remotes.Get("BuyOrUpgradeSkill"):FireServer({ Skill = sr.Key, UseStatPoint = true })
	end)
end

local function toggleModal()
	modal.Visible = not modal.Visible
end

charBtn.MouseButton1Click:Connect(toggleModal)
UserInputService.InputBegan:Connect(function(input: InputObject, gp: boolean)
	if not gp and input.KeyCode == Enum.KeyCode.Tab then
		toggleModal()
	end
end)

-- ============================================================================
-- 3. ACTUALIZACIÓN EN TIEMPO REAL
-- ============================================================================
local function refreshUI()
	local ratioXP = math.clamp(progState.XP / math.max(1, progState.XPRequired), 0, 1)
	xpFill.Size = UDim2.new(ratioXP, 0, 1, 0)
	xpTxt.Text = string.format("Nvl %d  —  %d / %d XP", progState.Level, progState.XP, progState.XPRequired)

	mTitle.Text = string.format("CAZADOR NVL %d — PUNTOS: %d", progState.Level, progState.StatPoints)
	charBtn.Text = if progState.StatPoints > 0
		then string.format("Personaje [TAB] (+%d)", progState.StatPoints)
		else "Personaje [TAB]"

	for _, st in ipairs(statDefs) do
		local v = (progState.Stats :: any)[st.Key] or 0
		statValueLabels[st.Key].Text = string.format("%s: %d", st.Label, v)
	end
	for _, sr in ipairs(skRows) do
		local lvl = (progState.Skills :: any)[sr.Key] or 0
		skillModalLabels[sr.Key].Text = string.format("%s (Nvl %d/5)", sr.Name, lvl)
		local slot = skillSlots[sr.Key]
		slot.Lock.Visible = (lvl <= 0)
		slot.Lvl.Text = if lvl <= 0 then "Bloq." else ("Nvl " .. tostring(lvl))
	end
end

Remotes.Get("ProgressionUpdate").OnClientEvent:Connect(function(data: any)
	if type(data) ~= "table" then return end
	progState.Level = tonumber(data.Level) or progState.Level
	progState.XP = tonumber(data.XP) or progState.XP
	progState.XPRequired = tonumber(data.XPRequired) or progState.XPRequired
	progState.StatPoints = tonumber(data.StatPoints) or progState.StatPoints
	if type(data.Stats) == "table" then progState.Stats = data.Stats end
	if type(data.Skills) == "table" then progState.Skills = data.Skills end
	if type(data.Cooldowns) == "table" then
		local now = os.clock()
		for _, k in ipairs({ "Q", "E", "R" }) do
			local rem = tonumber(data.Cooldowns[k]) or 0
			if rem > 0 then
				(progState.CooldownEnd :: any)[k] = now + rem
			end
		end
	end
	refreshUI()
end)

RunService.RenderStepped:Connect(function()
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if hum then
		local r = math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1)
		hpFill.Size = UDim2.new(r, 0, 1, 0)
		hpTxt.Text = string.format("%d / %d HP", math.floor(hum.Health), math.floor(hum.MaxHealth))
	end

	local stam = tonumber(player:GetAttribute("Stamina")) or 100
	local maxStam = math.max(1, tonumber(player:GetAttribute("MaxStamina")) or 100)
	local sRatio = math.clamp(stam / maxStam, 0, 1)
	stFill.Size = UDim2.new(sRatio, 0, 1, 0)
	stFill.BackgroundColor3 = if sRatio < 0.30 then Color3.fromRGB(235, 165, 45) else Color3.fromRGB(125, 205, 78)
	stTxt.Text = string.format("%d / %d Resistencia", math.floor(stam), math.floor(maxStam))

	local now = os.clock()
	for _, k in ipairs({ "Q", "E", "R" }) do
		local rem = ((progState.CooldownEnd :: any)[k] or 0) - now
		local slot = skillSlots[k]
		if rem > 0.05 then
			slot.Cd.Visible = true
			slot.Cd.Text = string.format("%.1fs", rem)
		else
			slot.Cd.Visible = false
		end
	end
end)
