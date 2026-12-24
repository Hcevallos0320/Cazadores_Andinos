--!strict
-- DailyRouletteClient.client.luau — UI de Ruleta Diaria de 30 Días (oscura/dorada de Quito, PC + Celular)
--   - Botón discreto RULETA 30D en esquina superior derecha con badge rojo (1) cuando hay giro disponible
--   - Se abre automáticamente 3s después de entrar si el jugador tiene giro disponible (con X / Esc para cerrar)
--   - Rueda animada por TweenService que frena exactamente en la casilla ganadora enviada por el servidor
--   - Cuadrícula compacta Día 1 -> 30 con checkmarks verdes + temporizador HH:MM:SS

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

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

local function formatHMS(sec: number): string
	local s = math.max(0, math.floor(sec))
	local h = math.floor(s / 3600)
	local m = math.floor((s % 3600) / 60)
	local rem = s % 60
	return string.format("%02d:%02d:%02d", h, m, rem)
end

-- ============================================================================
-- 1. BOTÓN DISCRETO "RULETA 30D" EN HUD (Arriba de MISIONES ACTIVAS, esquina sup. derecha)
-- ============================================================================
local hudBtnGui = Instance.new("ScreenGui")
hudBtnGui.Name = "DailyRouletteHUDButton"
hudBtnGui.ResetOnSpawn = false
hudBtnGui.IgnoreGuiInset = true
hudBtnGui.DisplayOrder = 3
hudBtnGui.Parent = playerGui

local openBtn = Instance.new("TextButton")
openBtn.Name = "Roulette30DBtn"
openBtn.AnchorPoint = Vector2.new(1, 0)
openBtn.Position = UDim2.new(1, -18, 0, 82)
openBtn.Size = UDim2.new(0, 148, 0, 36)
openBtn.BackgroundColor3 = Color3.fromRGB(36, 22, 46)
openBtn.BackgroundTransparency = 0.08
openBtn.BorderSizePixel = 0
openBtn.AutoButtonColor = false
openBtn.Font = Enum.Font.FredokaOne
openBtn.TextSize = 13
openBtn.TextColor3 = Color3.fromRGB(255, 236, 168)
openBtn.Text = "✦ RULETA 30D"
openBtn.Parent = hudBtnGui
Instance.new("UICorner", openBtn).CornerRadius = UDim.new(0, 8)
local openStroke = addStroke(openBtn, Color3.fromRGB(238, 186, 56), 1.8)
addTextStroke(openBtn, 1.3)

local badgeFrame = Instance.new("Frame")
badgeFrame.Name = "RouletteBadge"
badgeFrame.AnchorPoint = Vector2.new(0.5, 0.5)
badgeFrame.Position = UDim2.new(0, 4, 0, 4)
badgeFrame.Size = UDim2.new(0, 20, 0, 20)
badgeFrame.BackgroundColor3 = Color3.fromRGB(232, 38, 48)
badgeFrame.BorderSizePixel = 0
badgeFrame.Visible = false
badgeFrame.ZIndex = 5
badgeFrame.Parent = openBtn
Instance.new("UICorner", badgeFrame).CornerRadius = UDim.new(1, 0)
addStroke(badgeFrame, Color3.fromRGB(10, 10, 14), 1.8)

local badgeLbl = Instance.new("TextLabel")
badgeLbl.Size = UDim2.fromScale(1, 1)
badgeLbl.BackgroundTransparency = 1
badgeLbl.Font = Enum.Font.FredokaOne
badgeLbl.TextSize = 11
badgeLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
badgeLbl.Text = "1"
badgeLbl.ZIndex = 6
badgeLbl.Parent = badgeFrame

-- ============================================================================
-- 2. VENTANA MODAL RULETA 30 DÍAS (DisplayOrder = 17)
-- ============================================================================
local modalGui = Instance.new("ScreenGui")
modalGui.Name = "DailyRoulette30UI"
modalGui.ResetOnSpawn = false
modalGui.IgnoreGuiInset = false
pcall(function()
	modalGui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
end)
modalGui.DisplayOrder = 17
modalGui.Enabled = false
modalGui.Parent = playerGui

local backdrop = Instance.new("Frame")
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.fromRGB(6, 6, 12)
backdrop.BackgroundTransparency = 0.32
backdrop.BorderSizePixel = 0
backdrop.Parent = modalGui

local modal = Instance.new("Frame")
modal.Name = "RouletteModal"
modal.AnchorPoint = Vector2.new(0.5, 0.5)
modal.Position = UDim2.fromScale(0.5, 0.5)
modal.Size = UDim2.new(0, 740, 0, 490)
modal.BackgroundColor3 = Color3.fromRGB(16, 14, 24)
modal.BorderSizePixel = 0
modal.Parent = backdrop
Instance.new("UICorner", modal).CornerRadius = UDim.new(0, 14)
addStroke(modal, Color3.fromRGB(224, 174, 56), 2.4)

local sizeConstraint = Instance.new("UISizeConstraint")
sizeConstraint.MaxSize = Vector2.new(760, 520)
sizeConstraint.MinSize = Vector2.new(320, 320)
sizeConstraint.Parent = modal

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 50)
header.BackgroundColor3 = Color3.fromRGB(132, 92, 26)
header.BorderSizePixel = 0
header.Parent = modal
Instance.new("UICorner", header).CornerRadius = UDim.new(0, 12)
local hGrad = Instance.new("UIGradient")
hGrad.Color = ColorSequence.new(Color3.fromRGB(192, 138, 42), Color3.fromRGB(88, 52, 16))
hGrad.Rotation = 90
hGrad.Parent = header

local titleLbl = Instance.new("TextLabel")
titleLbl.Size = UDim2.new(1, -70, 1, 0)
titleLbl.Position = UDim2.new(0, 18, 0, 0)
titleLbl.BackgroundTransparency = 1
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.Font = Enum.Font.Fondamento
titleLbl.TextSize = 24
titleLbl.TextColor3 = Color3.fromRGB(255, 244, 210)
titleLbl.Text = "RULETA DIARIA DE QUITO — 30 DÍAS"
titleLbl.Parent = header
addTextStroke(titleLbl, 2.0)

local closeBtn = Instance.new("TextButton")
closeBtn.Name = "CloseBtn"
closeBtn.Size = UDim2.new(0, 42, 0, 42)
closeBtn.Position = UDim2.new(1, -48, 0.5, -21)
closeBtn.BackgroundColor3 = Color3.fromRGB(205, 35, 35)
closeBtn.BorderSizePixel = 0
closeBtn.Font = Enum.Font.FredokaOne
closeBtn.TextSize = 22
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.Text = "X"
closeBtn.Active = true
closeBtn.Modal = true
closeBtn.Parent = header
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 8)
closeBtn.Activated:Connect(function()
	player:SetAttribute("ActiveMenuPanel", "")
end)

-- Columna izquierda: Rueda animada + puntero + botón GIRAR + resultado
local wheelPane = Instance.new("Frame")
wheelPane.Size = UDim2.new(0, 336, 1, -68)
wheelPane.Position = UDim2.new(0, 16, 0, 58)
wheelPane.BackgroundColor3 = Color3.fromRGB(22, 18, 32)
wheelPane.BorderSizePixel = 0
wheelPane.Parent = modal
Instance.new("UICorner", wheelPane).CornerRadius = UDim.new(0, 10)
addStroke(wheelPane, Color3.fromRGB(168, 128, 48), 1.5)

local pointer = Instance.new("TextLabel")
pointer.AnchorPoint = Vector2.new(0.5, 0)
pointer.Position = UDim2.new(0.5, 0, 0, 4)
pointer.Size = UDim2.new(0, 28, 0, 24)
pointer.BackgroundTransparency = 1
pointer.Font = Enum.Font.FredokaOne
pointer.TextSize = 22
pointer.TextColor3 = Color3.fromRGB(255, 214, 72)
pointer.Text = "▼"
pointer.ZIndex = 8
pointer.Parent = wheelPane
addTextStroke(pointer, 1.8)

local wheelRing = Instance.new("Frame")
wheelRing.Name = "WheelRing"
wheelRing.AnchorPoint = Vector2.new(0.5, 0.5)
wheelRing.Position = UDim2.new(0.5, 0, 0, 166)
wheelRing.Size = UDim2.new(0, 276, 0, 276)
wheelRing.BackgroundColor3 = Color3.fromRGB(14, 12, 22)
wheelRing.BorderSizePixel = 0
wheelRing.Parent = wheelPane
Instance.new("UICorner", wheelRing).CornerRadius = UDim.new(1, 0)
addStroke(wheelRing, Color3.fromRGB(242, 192, 62), 3.0)

local wheelRotor = Instance.new("Frame")
wheelRotor.Name = "WheelRotor"
wheelRotor.AnchorPoint = Vector2.new(0.5, 0.5)
wheelRotor.Position = UDim2.fromScale(0.5, 0.5)
wheelRotor.Size = UDim2.new(1, -8, 1, -8)
wheelRotor.BackgroundTransparency = 1
wheelRotor.Rotation = 0
wheelRotor.Parent = wheelRing

local centerHub = Instance.new("Frame")
centerHub.AnchorPoint = Vector2.new(0.5, 0.5)
centerHub.Position = UDim2.fromScale(0.5, 0.5)
centerHub.Size = UDim2.new(0, 56, 0, 56)
centerHub.BackgroundColor3 = Color3.fromRGB(178, 126, 36)
centerHub.BorderSizePixel = 0
centerHub.ZIndex = 6
centerHub.Parent = wheelRing
Instance.new("UICorner", centerHub).CornerRadius = UDim.new(1, 0)
addStroke(centerHub, Color3.fromRGB(255, 232, 146), 2.2)
local hubLbl = Instance.new("TextLabel")
hubLbl.Size = UDim2.fromScale(1, 1)
hubLbl.BackgroundTransparency = 1
hubLbl.Font = Enum.Font.Fondamento
hubLbl.TextSize = 14
hubLbl.TextColor3 = Color3.fromRGB(255, 248, 224)
hubLbl.Text = "QUITO"
hubLbl.ZIndex = 7
hubLbl.Parent = centerHub
addTextStroke(hubLbl, 1.3)

local resultLbl = Instance.new("TextLabel")
resultLbl.Size = UDim2.new(1, -20, 0, 34)
resultLbl.Position = UDim2.new(0, 10, 1, -92)
resultLbl.BackgroundTransparency = 1
resultLbl.TextWrapped = true
resultLbl.Font = Enum.Font.GothamBold
resultLbl.TextSize = 12
resultLbl.TextColor3 = Color3.fromRGB(255, 226, 120)
resultLbl.Text = "Solo materiales, pociones, XP y oro (sin armas)."
resultLbl.Parent = wheelPane

local spinBtn = Instance.new("TextButton")
spinBtn.Name = "SpinButton"
spinBtn.Size = UDim2.new(1, -24, 0, 42)
spinBtn.Position = UDim2.new(0, 12, 1, -52)
spinBtn.BackgroundColor3 = Color3.fromRGB(36, 154, 84)
spinBtn.BorderSizePixel = 0
spinBtn.Font = Enum.Font.FredokaOne
spinBtn.TextSize = 16
spinBtn.TextColor3 = Color3.fromRGB(255, 254, 246)
spinBtn.Text = "GIRAR (DÍA 1 / 30)"
spinBtn.Parent = wheelPane
Instance.new("UICorner", spinBtn).CornerRadius = UDim.new(0, 9)
addTextStroke(spinBtn, 1.5)

-- Columna derecha: Progreso Día 1 -> 30 + Hitos (7, 15, 21, 30)
local progressPane = Instance.new("Frame")
progressPane.Size = UDim2.new(1, -376, 1, -68)
progressPane.Position = UDim2.new(0, 360, 0, 58)
progressPane.BackgroundColor3 = Color3.fromRGB(22, 18, 32)
progressPane.BorderSizePixel = 0
progressPane.Parent = modal
Instance.new("UICorner", progressPane).CornerRadius = UDim.new(0, 10)
addStroke(progressPane, Color3.fromRGB(168, 128, 48), 1.5)

local progTitle = Instance.new("TextLabel")
progTitle.Size = UDim2.new(1, -20, 0, 26)
progTitle.Position = UDim2.new(0, 10, 0, 8)
progTitle.BackgroundTransparency = 1
progTitle.TextXAlignment = Enum.TextXAlignment.Left
progTitle.Font = Enum.Font.FredokaOne
progTitle.TextSize = 15
progTitle.TextColor3 = Color3.fromRGB(255, 228, 134)
progTitle.Text = "PROGRESO DE 30 DÍAS (0 / 30)"
progTitle.Parent = progressPane
addTextStroke(progTitle, 1.2)

local daysGridHolder = Instance.new("Frame")
daysGridHolder.Size = UDim2.new(1, -20, 0, 290)
daysGridHolder.Position = UDim2.new(0, 10, 0, 40)
daysGridHolder.BackgroundTransparency = 1
daysGridHolder.Parent = progressPane

local daysGrid = Instance.new("UIGridLayout")
daysGrid.CellSize = UDim2.new(0, 50, 0, 50)
daysGrid.CellPadding = UDim2.new(0, 6, 0, 6)
daysGrid.SortOrder = Enum.SortOrder.LayoutOrder
daysGrid.Parent = daysGridHolder

local milestoneDays: { [number]: boolean } = { [7] = true, [15] = true, [21] = true, [30] = true }
local dayCells: { [number]: { Frame: Frame, Status: TextLabel, Stroke: UIStroke } } = {}

for day = 1, 30 do
	local cell = Instance.new("Frame")
	cell.LayoutOrder = day
	cell.BackgroundColor3 = if milestoneDays[day] then Color3.fromRGB(48, 34, 18) else Color3.fromRGB(28, 24, 40)
	cell.BorderSizePixel = 0
	cell.Parent = daysGridHolder
	Instance.new("UICorner", cell).CornerRadius = UDim.new(0, 7)
	local cStroke = addStroke(cell, if milestoneDays[day] then Color3.fromRGB(246, 194, 56) else Color3.fromRGB(78, 72, 104), if milestoneDays[day] then 1.8 else 1.0)

	local dNum = Instance.new("TextLabel")
	dNum.Size = UDim2.new(1, 0, 0, 18)
	dNum.Position = UDim2.new(0, 0, 0, 4)
	dNum.BackgroundTransparency = 1
	dNum.Font = Enum.Font.FredokaOne
	dNum.TextSize = 11
	dNum.TextColor3 = if milestoneDays[day] then Color3.fromRGB(255, 224, 108) else Color3.fromRGB(220, 216, 236)
	dNum.Text = "DÍA " .. tostring(day)
	dNum.Parent = cell

	local stLbl = Instance.new("TextLabel")
	stLbl.Size = UDim2.new(1, 0, 0, 24)
	stLbl.Position = UDim2.new(0, 0, 0, 22)
	stLbl.BackgroundTransparency = 1
	stLbl.Font = Enum.Font.FredokaOne
	stLbl.TextSize = 15
	stLbl.TextColor3 = if milestoneDays[day] then Color3.fromRGB(255, 206, 76) else Color3.fromRGB(130, 124, 152)
	stLbl.Text = if milestoneDays[day] then "★" else "·"
	stLbl.Parent = cell

	dayCells[day] = { Frame = cell, Status = stLbl, Stroke = cStroke }
end

local milestonesInfo = Instance.new("TextLabel")
milestonesInfo.Size = UDim2.new(1, -20, 0, 74)
milestonesInfo.Position = UDim2.new(0, 10, 1, -80)
milestonesInfo.BackgroundColor3 = Color3.fromRGB(16, 14, 24)
milestonesInfo.BorderSizePixel = 0
milestonesInfo.TextWrapped = true
milestonesInfo.Font = Enum.Font.GothamMedium
milestonesInfo.TextSize = 10
milestonesInfo.TextColor3 = Color3.fromRGB(232, 222, 192)
milestonesInfo.Text = "★ HITOS ESPECIALES (SIN ARMAS):\nDía 7: +10 Plata + 15 Oro  |  Día 15: +15 Plata + 1 Constelación\nDía 21: +20 Plata + 20 Oro + 1 Const.  |  Día 30: +25 Plata + 25 Oro + 2 Const."
milestonesInfo.Parent = progressPane
Instance.new("UICorner", milestonesInfo).CornerRadius = UDim.new(0, 7)

-- ============================================================================
-- 3. CONSTRUCCIÓN DE SECTORES + ESTADO Y GIRO ANIMADO
-- ============================================================================
local currentState: { [string]: any }? = nil
local cooldownLeft = 0
local isSpinning = false
local sectorCount = 11

local function buildWheelSectors(sectors: { any })
	for _, ch in ipairs(wheelRotor:GetChildren()) do
		ch:Destroy()
	end
	sectorCount = math.max(1, #sectors)
	local stepDeg = 360 / sectorCount
	local radius = 94

	for i, s in ipairs(sectors) do
		local deg = (i - 1) * stepDeg
		local rad = math.rad(deg - 90)
		local cx = math.cos(rad) * radius
		local cy = math.sin(rad) * radius

		local pill = Instance.new("TextLabel")
		pill.AnchorPoint = Vector2.new(0.5, 0.5)
		pill.Position = UDim2.new(0.5, math.floor(cx + 0.5), 0.5, math.floor(cy + 0.5))
		pill.Size = UDim2.new(0, 70, 0, 26)
		pill.Rotation = deg
		pill.BackgroundColor3 = Color3.fromRGB(s.Color[1], s.Color[2], s.Color[3])
		pill.BackgroundTransparency = 0.14
		pill.BorderSizePixel = 0
		pill.Font = Enum.Font.FredokaOne
		pill.TextSize = 10
		pill.TextColor3 = Color3.fromRGB(255, 254, 248)
		pill.Text = tostring(s.ShortLabel or s.Label)
		pill.ZIndex = 3
		pill.Parent = wheelRotor
		Instance.new("UICorner", pill).CornerRadius = UDim.new(0, 6)
		addStroke(pill, Color3.fromRGB(14, 12, 20), 1.4)
		addTextStroke(pill, 1.1)
	end
end

local function applyStateUI(st: { [string]: any })
	currentState = st
	local daysClaimed = tonumber(st.DaysClaimed) or 0
	local nextDay = tonumber(st.NextDay) or 1
	local canSpin = (st.CanSpin == true)
	cooldownLeft = math.max(0, math.floor(tonumber(st.CooldownRemaining) or 0))

	if type(st.Sectors) == "table" and #wheelRotor:GetChildren() == 0 then
		buildWheelSectors(st.Sectors)
	end

	badgeFrame.Visible = canSpin
	progTitle.Text = string.format("PROGRESO DE 30 DÍAS (%d / 30)", daysClaimed)

	for day = 1, 30 do
		local cell = dayCells[day]
		if day <= daysClaimed then
			cell.Frame.BackgroundColor3 = Color3.fromRGB(24, 72, 46)
			cell.Stroke.Color = Color3.fromRGB(76, 224, 134)
			cell.Status.Text = "✓"
			cell.Status.TextColor3 = Color3.fromRGB(110, 250, 158)
		elseif day == nextDay and canSpin then
			cell.Frame.BackgroundColor3 = Color3.fromRGB(74, 52, 22)
			cell.Stroke.Color = Color3.fromRGB(255, 214, 78)
			cell.Status.Text = if milestoneDays[day] then "★" else "!"
			cell.Status.TextColor3 = Color3.fromRGB(255, 232, 128)
		else
			cell.Frame.BackgroundColor3 = if milestoneDays[day] then Color3.fromRGB(48, 34, 18) else Color3.fromRGB(28, 24, 40)
			cell.Stroke.Color = if milestoneDays[day] then Color3.fromRGB(246, 194, 56) else Color3.fromRGB(78, 72, 104)
			cell.Status.Text = if milestoneDays[day] then "★" else "·"
			cell.Status.TextColor3 = if milestoneDays[day] then Color3.fromRGB(255, 206, 76) else Color3.fromRGB(130, 124, 152)
		end
	end

	if not isSpinning then
		if canSpin then
			spinBtn.BackgroundColor3 = Color3.fromRGB(36, 154, 84)
			spinBtn.Text = string.format("GIRAR (DÍA %d / 30)", nextDay)
		else
			spinBtn.BackgroundColor3 = Color3.fromRGB(62, 58, 78)
			spinBtn.Text = "Próximo giro en: " .. formatHMS(cooldownLeft)
		end
	end
end

local function fetchState(): { [string]: any }?
	local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
	local rf = remotesFolder and remotesFolder:FindFirstChild("DailyRouletteAction")
	if rf and rf:IsA("RemoteFunction") then
		local ok, res = pcall(function()
			return rf:InvokeServer("GetState")
		end)
		if ok and type(res) == "table" then
			applyStateUI(res)
			return res
		end
	end
	return nil
end

spinBtn.MouseButton1Click:Connect(function()
	if isSpinning then
		return
	end
	if currentState and currentState.CanSpin ~= true then
		resultLbl.Text = "Aún en espera. Próximo giro en " .. formatHMS(cooldownLeft)
		return
	end
	local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
	local rf = remotesFolder and remotesFolder:FindFirstChild("DailyRouletteAction")
	if not rf or not rf:IsA("RemoteFunction") then
		return
	end

	isSpinning = true
	spinBtn.BackgroundColor3 = Color3.fromRGB(168, 122, 34)
	spinBtn.Text = "GIRANDO..."
	resultLbl.Text = "Girando la Ruleta de Quito..."

	local ok, res = pcall(function()
		return rf:InvokeServer("Spin")
	end)
	if not ok or type(res) ~= "table" or res.Success ~= true then
		isSpinning = false
		resultLbl.Text = if ok and type(res) == "table" and res.Message then tostring(res.Message) else "Error al girar."
		fetchState()
		return
	end

	local winIdx = tonumber(res.WinningIndex) or 1
	local stepDeg = 360 / math.max(1, sectorCount)
	-- Frenar exactamente con el sector ganador bajo el puntero superior (0°)
	local targetAngle = (360 - ((winIdx - 1) * stepDeg)) % 360
	local curBase = wheelRotor.Rotation % 360
	wheelRotor.Rotation = curBase
	local finalRot = curBase + (360 * 5) + ((targetAngle - curBase) % 360)

	local tw = TweenService:Create(wheelRotor, TweenInfo.new(4.1, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Rotation = finalRot,
	})
	tw:Play()
	tw.Completed:Wait()

	isSpinning = false
	local rewardTxt = string.format("¡DÍA %d/30! Ganaste: %s", tonumber(res.DayClaimed) or 1, tostring(res.RewardLabel or ""))
	if type(res.MilestoneText) == "string" and res.MilestoneText ~= "" then
		rewardTxt = rewardTxt .. "\n★ " .. res.MilestoneText
	end
	resultLbl.Text = rewardTxt
	if type(res.State) == "table" then
		applyStateUI(res.State)
	else
		fetchState()
	end
end)

openBtn.MouseButton1Click:Connect(function()
	local cur = tostring(player:GetAttribute("ActiveMenuPanel") or "")
	player:SetAttribute("ActiveMenuPanel", if cur == "DailyRoulette" then "" else "DailyRoulette")
end)

local function syncVisibility()
	local active = tostring(player:GetAttribute("ActiveMenuPanel") or "")
	local hideDock = (player:GetAttribute("HideBottomDock") == true)
	local showModal = (active == "DailyRoulette")
	modalGui.Enabled = showModal
	hudBtnGui.Enabled = (not hideDock) and (active == "")
	if showModal then
		player:SetAttribute("HideBottomDock", true)
		task.spawn(fetchState)
	elseif active == "" then
		player:SetAttribute("HideBottomDock", false)
	end
end

player:GetAttributeChangedSignal("ActiveMenuPanel"):Connect(syncVisibility)
player:GetAttributeChangedSignal("HideBottomDock"):Connect(syncVisibility)
player:GetAttributeChangedSignal("RouletteCanSpin"):Connect(function()
	badgeFrame.Visible = (player:GetAttribute("RouletteCanSpin") == true)
end)

UserInputService.InputBegan:Connect(function(input: InputObject)
	if input.KeyCode == Enum.KeyCode.Escape and modalGui.Enabled then
		player:SetAttribute("ActiveMenuPanel", "")
	end
end)

-- Contador regresivo en vivo (1s) + pulso sutil en botón cuando hay giro disponible
task.spawn(function()
	while true do
		task.wait(1)
		if cooldownLeft > 0 then
			cooldownLeft -= 1
			if not isSpinning then
				if cooldownLeft <= 0 then
					fetchState()
				else
					spinBtn.Text = "Próximo giro en: " .. formatHMS(cooldownLeft)
				end
			end
		end
	end
end)

task.spawn(function()
	while openStroke.Parent do
		if badgeFrame.Visible then
			TweenService:Create(openStroke, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Thickness = 2.6 }):Play()
			task.wait(0.9)
			TweenService:Create(openStroke, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Thickness = 1.5 }):Play()
			task.wait(0.9)
		else
			task.wait(1.5)
		end
	end
end)

-- Apertura automática 3 segundos después de entrar si hay giro pendiente
task.delay(3.0, function()
	local st = fetchState()
	if st and st.CanSpin == true then
		local cur = tostring(player:GetAttribute("ActiveMenuPanel") or "")
		if cur == "" and player:GetAttribute("HideBottomDock") ~= true then
			player:SetAttribute("ActiveMenuPanel", "DailyRoulette")
		end
	end
end)

syncVisibility()
