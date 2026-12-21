--!strict
-- MissionBoardClient.client.luau — Interfaz RPG del Tablero de Misiones (DisplayOrder = 15)
-- + Mini-Rastreador discreto en el borde derecho del HUD (DisplayOrder = 2, ocultable y auto-oculto si no hay misión)

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local function addTextStroke(lbl: GuiObject, thickness: number?): UIStroke
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(10, 10, 14)
	st.Thickness = thickness or 1.5
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	st.Parent = lbl
	return st
end

local function addBorderStroke(frame: GuiObject, color: Color3, thickness: number, transparency: number?): UIStroke
	local st = Instance.new("UIStroke")
	st.Color = color
	st.Thickness = thickness
	st.Transparency = transparency or 0
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = frame
	return st
end

local function create3DButton(
	parent: Instance,
	name: string,
	size: UDim2,
	pos: UDim2,
	topCol: Color3,
	botCol: Color3,
	shadowCol: Color3,
	text: string,
	textSize: number,
	zIndex: number,
	onClick: () -> ()
): Frame
	local root = Instance.new("Frame")
	root.Name = name
	root.Size = size
	root.Position = pos
	root.BackgroundColor3 = shadowCol
	root.BorderSizePixel = 0
	root.ZIndex = zIndex
	root.Parent = parent
	Instance.new("UICorner", root).CornerRadius = UDim.new(0, 8)
	addBorderStroke(root, Color3.fromRGB(10, 10, 14), 2.0)

	local cap = Instance.new("TextButton")
	cap.Name = "Cap"
	cap.Size = UDim2.new(1, 0, 1, -4)
	cap.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	cap.BorderSizePixel = 0
	cap.AutoButtonColor = false
	cap.Text = ""
	cap.ZIndex = zIndex + 1
	cap.Parent = root
	Instance.new("UICorner", cap).CornerRadius = UDim.new(0, 7)

	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(topCol, botCol)
	grad.Rotation = 90
	grad.Parent = cap

	local bevel = Instance.new("Frame")
	bevel.Size = UDim2.new(1, -6, 0, 2)
	bevel.Position = UDim2.new(0, 3, 0, 2)
	bevel.BackgroundColor3 = Color3.fromRGB(255, 248, 224)
	bevel.BackgroundTransparency = 0.65
	bevel.BorderSizePixel = 0
	bevel.ZIndex = zIndex + 2
	bevel.Parent = cap
	Instance.new("UICorner", bevel).CornerRadius = UDim.new(1, 0)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -6, 1, 0)
	lbl.Position = UDim2.new(0, 3, 0, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.FredokaOne
	lbl.TextSize = textSize
	lbl.TextColor3 = Color3.fromRGB(255, 252, 244)
	lbl.Text = text
	lbl.ZIndex = zIndex + 3
	lbl.Parent = cap
	addTextStroke(lbl, 1.5)

	cap.MouseButton1Down:Connect(function()
		TweenService:Create(cap, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.new(0, 0, 0, 3),
		}):Play()
	end)
	local function rel()
		TweenService:Create(cap, TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.new(0, 0, 0, 0),
		}):Play()
	end
	cap.MouseButton1Up:Connect(rel)
	cap.MouseLeave:Connect(rel)
	cap.MouseButton1Click:Connect(onClick)
	return root
end

-- ============================================================================
-- 1. VENTANA ESTILIZADA DEL TABLERO DE MISIONES (DisplayOrder = 15)
-- ============================================================================
local boardGui = Instance.new("ScreenGui")
boardGui.Name = "MissionBoardUI"
boardGui.ResetOnSpawn = false
boardGui.IgnoreGuiInset = true
boardGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
boardGui.DisplayOrder = 15
boardGui.Parent = playerGui

local backdrop = Instance.new("Frame")
backdrop.Name = "Backdrop"
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.fromRGB(6, 6, 10)
backdrop.BackgroundTransparency = 0.42
backdrop.BorderSizePixel = 0
backdrop.Visible = false
backdrop.ZIndex = 10
backdrop.Parent = boardGui

local modal = Instance.new("Frame")
modal.Name = "BoardModal"
modal.AnchorPoint = Vector2.new(0.5, 0.5)
modal.Position = UDim2.fromScale(0.5, 0.5)
modal.Size = UDim2.fromScale(0.68, 0.78)
modal.BackgroundColor3 = Color3.fromRGB(18, 16, 22)
modal.BorderSizePixel = 0
modal.ZIndex = 12
modal.Parent = backdrop
Instance.new("UICorner", modal).CornerRadius = UDim.new(0, 14)
addBorderStroke(modal, Color3.fromRGB(10, 10, 14), 3.4)

local sizeLim = Instance.new("UISizeConstraint")
sizeLim.MinSize = Vector2.new(660, 460)
sizeLim.MaxSize = Vector2.new(980, 650)
sizeLim.Parent = modal

local modalScale = Instance.new("UIScale")
modalScale.Scale = 1
modalScale.Parent = modal

local inner = Instance.new("Frame")
inner.Size = UDim2.new(1, -6, 1, -6)
inner.Position = UDim2.new(0, 3, 0, 3)
inner.BackgroundColor3 = Color3.fromRGB(22, 19, 27)
inner.BorderSizePixel = 0
inner.ClipsDescendants = true
inner.ZIndex = 12
inner.Parent = modal
Instance.new("UICorner", inner).CornerRadius = UDim.new(0, 11)
addBorderStroke(inner, Color3.fromRGB(186, 138, 48), 1.8, 0.12)

-- Barra superior sólida dorada/bronce estilo RPG comercial
local topBar = Instance.new("Frame")
topBar.Size = UDim2.new(1, 0, 0, 56)
topBar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
topBar.BorderSizePixel = 0
topBar.ZIndex = 14
topBar.Parent = inner

local topGrad = Instance.new("UIGradient")
topGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(198, 148, 52)),
	ColorSequenceKeypoint.new(0.55, Color3.fromRGB(154, 108, 30)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(102, 68, 16)),
})
topGrad.Rotation = 90
topGrad.Parent = topBar

local topBottomBorder = Instance.new("Frame")
topBottomBorder.Size = UDim2.new(1, 0, 0, 3)
topBottomBorder.Position = UDim2.new(0, 0, 1, -3)
topBottomBorder.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
topBottomBorder.BorderSizePixel = 0
topBottomBorder.ZIndex = 15
topBottomBorder.Parent = topBar

local titleLbl = Instance.new("TextLabel")
titleLbl.Size = UDim2.new(0.8, 0, 1, -4)
titleLbl.Position = UDim2.new(0, 20, 0, 1)
titleLbl.BackgroundTransparency = 1
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.Font = Enum.Font.Fondamento
titleLbl.TextSize = 26
titleLbl.TextColor3 = Color3.fromRGB(255, 245, 212)
titleLbl.Text = "TABLERO DE MISIONES — QUITO"
titleLbl.ZIndex = 16
titleLbl.Parent = topBar
addTextStroke(titleLbl, 2.2)

local isBoardOpen = false
local boardBlur = Lighting:FindFirstChild("MissionBoardBlur") :: BlurEffect?
if not boardBlur then
	local b = Instance.new("BlurEffect")
	b.Name = "MissionBoardBlur"
	b.Size = 0
	b.Enabled = true
	b.Parent = Lighting
	boardBlur = b
end

local function closeBoard()
	if not isBoardOpen then
		return
	end
	isBoardOpen = false
	backdrop.Visible = false
	ProximityPromptService.Enabled = true
	player:SetAttribute("HideBottomDock", false)
	if boardBlur then
		TweenService:Create(boardBlur, TweenInfo.new(0.20, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = 0 }):Play()
	end
end

create3DButton(
	topBar,
	"CloseBoardBtn",
	UDim2.new(0, 38, 0, 38),
	UDim2.new(1, -50, 0, 8),
	Color3.fromRGB(235, 58, 68),
	Color3.fromRGB(165, 22, 32),
	Color3.fromRGB(88, 12, 18),
	"X",
	18,
	16,
	closeBoard
)

-- Contenedor principal con scroll seguro para cualquier resolución
local contentScroll = Instance.new("ScrollingFrame")
contentScroll.Size = UDim2.new(1, -28, 1, -72)
contentScroll.Position = UDim2.new(0, 14, 0, 64)
contentScroll.BackgroundTransparency = 1
contentScroll.BorderSizePixel = 0
contentScroll.ScrollBarThickness = 5
contentScroll.ScrollBarImageColor3 = Color3.fromRGB(196, 150, 56)
contentScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
contentScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
contentScroll.ZIndex = 13
contentScroll.Parent = inner

local contentLayout = Instance.new("UIListLayout")
contentLayout.FillDirection = Enum.FillDirection.Vertical
contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
contentLayout.Padding = UDim.new(0, 12)
contentLayout.Parent = contentScroll

local contentPad = Instance.new("UIPadding")
contentPad.PaddingBottom = UDim.new(0, 12)
contentPad.PaddingRight = UDim.new(0, 6)
contentPad.Parent = contentScroll

local function addSectionHeader(order: number, title: string, accent: Color3)
	local bar = Instance.new("Frame")
	bar.LayoutOrder = order
	bar.Size = UDim2.new(1, 0, 0, 28)
	bar.BackgroundColor3 = Color3.fromRGB(28, 24, 34)
	bar.BorderSizePixel = 0
	bar.ZIndex = 14
	bar.Parent = contentScroll
	Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 6)
	addBorderStroke(bar, accent, 1.4, 0.35)

	local strip = Instance.new("Frame")
	strip.Size = UDim2.new(0, 5, 1, -6)
	strip.Position = UDim2.new(0, 4, 0, 3)
	strip.BackgroundColor3 = accent
	strip.BorderSizePixel = 0
	strip.ZIndex = 15
	strip.Parent = bar
	Instance.new("UICorner", strip).CornerRadius = UDim.new(1, 0)

	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(1, -18, 1, 0)
	l.Position = UDim2.new(0, 14, 0, 0)
	l.BackgroundTransparency = 1
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Font = Enum.Font.FredokaOne
	l.TextSize = 14
	l.TextColor3 = Color3.fromRGB(248, 232, 186)
	l.Text = title
	l.ZIndex = 15
	l.Parent = bar
	addTextStroke(l, 1.4)
end

-- SECCIÓN 1: HISTORIA PRINCIPAL (CANTUÑA)
addSectionHeader(1, "HISTORIA PRINCIPAL — CANTUÑA", Color3.fromRGB(235, 182, 56))

local storyCard = Instance.new("Frame")
storyCard.Name = "StoryCard"
storyCard.LayoutOrder = 2
storyCard.Size = UDim2.new(1, 0, 0, 118)
storyCard.BackgroundColor3 = Color3.fromRGB(28, 24, 36)
storyCard.BorderSizePixel = 0
storyCard.ZIndex = 14
storyCard.Parent = contentScroll
Instance.new("UICorner", storyCard).CornerRadius = UDim.new(0, 10)
addBorderStroke(storyCard, Color3.fromRGB(212, 162, 52), 2.0, 0.15)

local storyGrad = Instance.new("UIGradient")
storyGrad.Color = ColorSequence.new(Color3.fromRGB(40, 32, 46), Color3.fromRGB(20, 18, 28))
storyGrad.Rotation = 90
storyGrad.Parent = storyCard

local storyTitleLbl = Instance.new("TextLabel")
storyTitleLbl.Size = UDim2.new(0.68, 0, 0, 26)
storyTitleLbl.Position = UDim2.new(0, 16, 0, 10)
storyTitleLbl.BackgroundTransparency = 1
storyTitleLbl.TextXAlignment = Enum.TextXAlignment.Left
storyTitleLbl.Font = Enum.Font.Fondamento
storyTitleLbl.TextSize = 22
storyTitleLbl.TextColor3 = Color3.fromRGB(255, 224, 116)
storyTitleLbl.Text = "El Bautismo del Cazador"
storyTitleLbl.ZIndex = 15
storyTitleLbl.Parent = storyCard
addTextStroke(storyTitleLbl, 1.8)

local storyBadge = Instance.new("TextLabel")
storyBadge.Size = UDim2.new(0.28, 0, 0, 24)
storyBadge.Position = UDim2.new(0.70, 0, 0, 10)
storyBadge.BackgroundColor3 = Color3.fromRGB(46, 36, 22)
storyBadge.BorderSizePixel = 0
storyBadge.Font = Enum.Font.FredokaOne
storyBadge.TextSize = 12
storyBadge.TextColor3 = Color3.fromRGB(255, 226, 128)
storyBadge.Text = "HABLA CON CANTUÑA"
storyBadge.ZIndex = 15
storyBadge.Parent = storyCard
Instance.new("UICorner", storyBadge).CornerRadius = UDim.new(0, 6)
addBorderStroke(storyBadge, Color3.fromRGB(210, 162, 52), 1.2)
addTextStroke(storyBadge, 1.2)

local storyObjLbl = Instance.new("TextLabel")
storyObjLbl.Size = UDim2.new(1, -32, 0, 22)
storyObjLbl.Position = UDim2.new(0, 16, 0, 38)
storyObjLbl.BackgroundTransparency = 1
storyObjLbl.TextXAlignment = Enum.TextXAlignment.Left
storyObjLbl.Font = Enum.Font.MontserratBold
storyObjLbl.TextSize = 14
storyObjLbl.TextColor3 = Color3.fromRGB(235, 232, 240)
storyObjLbl.Text = "Objetivo: Derrota 6 Aya Humas en la Plaza Principal"
storyObjLbl.ZIndex = 15
storyObjLbl.Parent = storyCard
addTextStroke(storyObjLbl, 1.3)

local storyProgTrack = Instance.new("Frame")
storyProgTrack.Size = UDim2.new(0.56, 0, 0, 18)
storyProgTrack.Position = UDim2.new(0, 16, 0, 68)
storyProgTrack.BackgroundColor3 = Color3.fromRGB(12, 12, 18)
storyProgTrack.BorderSizePixel = 0
storyProgTrack.ClipsDescendants = true
storyProgTrack.ZIndex = 15
storyProgTrack.Parent = storyCard
Instance.new("UICorner", storyProgTrack).CornerRadius = UDim.new(0, 5)
addBorderStroke(storyProgTrack, Color3.fromRGB(10, 10, 14), 1.4)

local storyProgFill = Instance.new("Frame")
storyProgFill.Size = UDim2.new(0, 0, 1, 0)
storyProgFill.BackgroundColor3 = Color3.fromRGB(245, 192, 56)
storyProgFill.BorderSizePixel = 0
storyProgFill.ZIndex = 16
storyProgFill.Parent = storyProgTrack
Instance.new("UICorner", storyProgFill).CornerRadius = UDim.new(0, 4)

local storyProgLbl = Instance.new("TextLabel")
storyProgLbl.Size = UDim2.new(1, 0, 1, 0)
storyProgLbl.BackgroundTransparency = 1
storyProgLbl.Font = Enum.Font.FredokaOne
storyProgLbl.TextSize = 12
storyProgLbl.TextColor3 = Color3.fromRGB(255, 252, 240)
storyProgLbl.Text = "0 / 6"
storyProgLbl.ZIndex = 17
storyProgLbl.Parent = storyProgTrack
addTextStroke(storyProgLbl, 1.3)

local storyRewardLbl = Instance.new("TextLabel")
storyRewardLbl.Size = UDim2.new(0.40, -16, 0, 26)
storyRewardLbl.Position = UDim2.new(0.60, 0, 0, 64)
storyRewardLbl.BackgroundTransparency = 1
storyRewardLbl.TextXAlignment = Enum.TextXAlignment.Right
storyRewardLbl.Font = Enum.Font.FredokaOne
storyRewardLbl.TextSize = 14
storyRewardLbl.TextColor3 = Color3.fromRGB(255, 214, 78)
storyRewardLbl.Text = "+120 Monedas · +60 XP"
storyRewardLbl.ZIndex = 15
storyRewardLbl.Parent = storyCard
addTextStroke(storyRewardLbl, 1.4)

local storyNoteLbl = Instance.new("TextLabel")
storyNoteLbl.Size = UDim2.new(1, -32, 0, 18)
storyNoteLbl.Position = UDim2.new(0, 16, 1, -24)
storyNoteLbl.BackgroundTransparency = 1
storyNoteLbl.TextXAlignment = Enum.TextXAlignment.Left
storyNoteLbl.Font = Enum.Font.MontserratMedium
storyNoteLbl.TextSize = 12
storyNoteLbl.TextColor3 = Color3.fromRGB(184, 178, 198)
storyNoteLbl.Text = "Habla con Cantuña justo al lado para aceptar o entregar las misiones de la historia."
storyNoteLbl.ZIndex = 15
storyNoteLbl.Parent = storyCard

-- SECCIÓN 2: CONTRATOS REPETIBLES (MONEDAS)
addSectionHeader(3, "CONTRATOS REPETIBLES — MONEDAS (1 ACTIVO A LA VEZ)", Color3.fromRGB(68, 208, 128))

local contractsGrid = Instance.new("Frame")
contractsGrid.Name = "ContractsGrid"
contractsGrid.LayoutOrder = 4
contractsGrid.Size = UDim2.new(1, 0, 0, 276)
contractsGrid.BackgroundTransparency = 1
contractsGrid.ZIndex = 14
contractsGrid.Parent = contentScroll

local gridLayout = Instance.new("UIGridLayout")
gridLayout.CellSize = UDim2.new(0.5, -6, 0, 130)
gridLayout.CellPadding = UDim2.new(0, 12, 0, 12)
gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
gridLayout.Parent = contractsGrid

local function renderMissionBoard(data: any)
	-- 1. Historia Principal
	local st = data.Story
	if type(st) == "table" then
		if st.AllCompleted then
			storyTitleLbl.Text = st.Title or "Historia Completada"
			storyObjLbl.Text = st.Objective or "Todas las pruebas de Cantuña están completas."
			storyBadge.Text = "COMPLETADA"
			storyBadge.BackgroundColor3 = Color3.fromRGB(22, 68, 42)
			storyBadge.TextColor3 = Color3.fromRGB(132, 255, 174)
			storyProgFill.Size = UDim2.new(1, 0, 1, 0)
			storyProgFill.BackgroundColor3 = Color3.fromRGB(52, 208, 118)
			storyProgLbl.Text = "4 / 4"
			storyRewardLbl.Text = "Todas las recompensas obtenidas"
		else
			local orderNum = tonumber(st.Order) or 1
			local totalNum = tonumber(st.TotalQuests) or 4
			storyTitleLbl.Text = string.format("Misión %d/%d — %s", orderNum, totalNum, tostring(st.Title or ""))
			storyObjLbl.Text = "Objetivo: " .. tostring(st.Objective or "")
			local prog = tonumber(st.Progress) or 0
			local goal = math.max(1, tonumber(st.Goal) or 1)
			storyProgFill.Size = UDim2.new(math.clamp(prog / goal, 0, 1), 0, 1, 0)
			storyProgLbl.Text = string.format("%d / %d %s", prog, goal, tostring(st.TargetLabel or ""))

			local rew = string.format("+%d Monedas · +%d XP", tonumber(st.CoinReward) or 0, tonumber(st.XPReward) or 0)
			if st.GrantsKey then
				rew = "Llave Basílica · " .. rew
			end
			storyRewardLbl.Text = rew

			local qState = tostring(st.State or "NotStarted")
			if qState == "ReadyToTurnIn" then
				storyBadge.Text = "LISTA — HABLA CON CANTUÑA"
				storyBadge.BackgroundColor3 = Color3.fromRGB(24, 82, 46)
				storyBadge.TextColor3 = Color3.fromRGB(145, 255, 175)
				storyProgFill.BackgroundColor3 = Color3.fromRGB(56, 214, 120)
			elseif qState == "Active" then
				storyBadge.Text = "EN CURSO"
				storyBadge.BackgroundColor3 = Color3.fromRGB(54, 42, 18)
				storyBadge.TextColor3 = Color3.fromRGB(255, 222, 108)
				storyProgFill.BackgroundColor3 = Color3.fromRGB(245, 192, 56)
			else
				storyBadge.Text = "DISPONIBLE CON CANTUÑA"
				storyBadge.BackgroundColor3 = Color3.fromRGB(36, 32, 48)
				storyBadge.TextColor3 = Color3.fromRGB(210, 206, 226)
				storyProgFill.BackgroundColor3 = Color3.fromRGB(130, 120, 158)
			end
		end
	end

	-- 2. Contratos Repetibles
	for _, ch in ipairs(contractsGrid:GetChildren()) do
		if ch:IsA("Frame") then
			ch:Destroy()
		end
	end

	local activeId = tostring(data.ActiveContractId or "")
	local list = if type(data.Contracts) == "table" then data.Contracts else {}
	for idx, c in ipairs(list) do
		local cId = tostring(c.Id or "")
		local isActive = (c.IsActive == true)
		local isReady = (c.Ready == true)
		local prog = tonumber(c.Progress) or 0
		local goal = math.max(1, tonumber(c.Goal) or 1)
		local reward = tonumber(c.CoinReward) or 100

		local card = Instance.new("Frame")
		card.Name = "Contract_" .. cId
		card.LayoutOrder = idx
		card.BackgroundColor3 = if isReady then Color3.fromRGB(20, 38, 28) elseif isActive then Color3.fromRGB(34, 28, 22) else Color3.fromRGB(24, 22, 32)
		card.BorderSizePixel = 0
		card.ZIndex = 14
		card.Parent = contractsGrid
		Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)
		addBorderStroke(
			card,
			if isReady then Color3.fromRGB(72, 232, 134) elseif isActive then Color3.fromRGB(238, 184, 58) else Color3.fromRGB(76, 68, 94),
			if isActive or isReady then 2.2 else 1.5
		)

		local cTitle = Instance.new("TextLabel")
		cTitle.Size = UDim2.new(0.66, 0, 0, 22)
		cTitle.Position = UDim2.new(0, 12, 0, 8)
		cTitle.BackgroundTransparency = 1
		cTitle.TextXAlignment = Enum.TextXAlignment.Left
		cTitle.Font = Enum.Font.FredokaOne
		cTitle.TextSize = 16
		cTitle.TextColor3 = Color3.fromRGB(255, 240, 200)
		cTitle.Text = tostring(c.Title or "")
		cTitle.TextTruncate = Enum.TextTruncate.AtEnd
		cTitle.ZIndex = 15
		cTitle.Parent = card
		addTextStroke(cTitle, 1.5)

		local cRew = Instance.new("TextLabel")
		cRew.Size = UDim2.new(0.32, -12, 0, 22)
		cRew.Position = UDim2.new(0.68, 0, 0, 8)
		cRew.BackgroundColor3 = Color3.fromRGB(48, 36, 14)
		cRew.BorderSizePixel = 0
		cRew.Font = Enum.Font.FredokaOne
		cRew.TextSize = 13
		cRew.TextColor3 = Color3.fromRGB(255, 214, 72)
		cRew.Text = string.format("+%d M", reward)
		cRew.ZIndex = 15
		cRew.Parent = card
		Instance.new("UICorner", cRew).CornerRadius = UDim.new(0, 6)
		addBorderStroke(cRew, Color3.fromRGB(210, 160, 48), 1.1)
		addTextStroke(cRew, 1.2)

		local cDesc = Instance.new("TextLabel")
		cDesc.Size = UDim2.new(1, -24, 0, 32)
		cDesc.Position = UDim2.new(0, 12, 0, 33)
		cDesc.BackgroundTransparency = 1
		cDesc.TextXAlignment = Enum.TextXAlignment.Left
		cDesc.TextYAlignment = Enum.TextYAlignment.Top
		cDesc.TextWrapped = true
		cDesc.Font = Enum.Font.MontserratMedium
		cDesc.TextSize = 12
		cDesc.TextColor3 = Color3.fromRGB(214, 210, 226)
		cDesc.Text = tostring(c.Description or "")
		cDesc.ZIndex = 15
		cDesc.Parent = card

		-- Barra de progreso del contrato
		local pTrack = Instance.new("Frame")
		pTrack.Size = UDim2.new(1, -138, 0, 16)
		pTrack.Position = UDim2.new(0, 12, 1, -30)
		pTrack.BackgroundColor3 = Color3.fromRGB(12, 12, 18)
		pTrack.BorderSizePixel = 0
		pTrack.ClipsDescendants = true
		pTrack.ZIndex = 15
		pTrack.Parent = card
		Instance.new("UICorner", pTrack).CornerRadius = UDim.new(0, 5)
		addBorderStroke(pTrack, Color3.fromRGB(10, 10, 14), 1.2)

		local pFill = Instance.new("Frame")
		pFill.Size = UDim2.new(if isActive then math.clamp(prog / goal, 0, 1) else 0, 0, 1, 0)
		pFill.BackgroundColor3 = if isReady then Color3.fromRGB(54, 218, 122) else Color3.fromRGB(238, 180, 50)
		pFill.BorderSizePixel = 0
		pFill.ZIndex = 16
		pFill.Parent = pTrack
		Instance.new("UICorner", pFill).CornerRadius = UDim.new(0, 4)

		local pLbl = Instance.new("TextLabel")
		pLbl.Size = UDim2.new(1, 0, 1, 0)
		pLbl.BackgroundTransparency = 1
		pLbl.Font = Enum.Font.FredokaOne
		pLbl.TextSize = 11
		pLbl.TextColor3 = Color3.fromRGB(255, 252, 240)
		pLbl.Text = if isActive then string.format("%d / %d", prog, goal) else string.format("0 / %d", goal)
		pLbl.ZIndex = 17
		pLbl.Parent = pTrack
		addTextStroke(pLbl, 1.2)

		-- Botón táctil 3D: COBRAR / ABANDONAR / ACEPTAR
		if isReady then
			create3DButton(
				card,
				"ClaimBtn",
				UDim2.new(0, 114, 0, 34),
				UDim2.new(1, -124, 1, -42),
				Color3.fromRGB(56, 218, 118),
				Color3.fromRGB(26, 148, 72),
				Color3.fromRGB(12, 78, 36),
				"COBRAR",
				14,
				16,
				function()
					Remotes.Get("MissionBoardAction"):FireServer({ Action = "ClaimContract", ContractId = cId })
				end
			)
		elseif isActive then
			create3DButton(
				card,
				"AbandonBtn",
				UDim2.new(0, 114, 0, 34),
				UDim2.new(1, -124, 1, -42),
				Color3.fromRGB(192, 62, 68),
				Color3.fromRGB(128, 32, 38),
				Color3.fromRGB(68, 16, 20),
				"ABANDONAR",
				12,
				16,
				function()
					Remotes.Get("MissionBoardAction"):FireServer({ Action = "AbandonContract", ContractId = cId })
				end
			)
		else
			local hasOther = (activeId ~= "")
			create3DButton(
				card,
				"AcceptBtn",
				UDim2.new(0, 114, 0, 34),
				UDim2.new(1, -124, 1, -42),
				if hasOther then Color3.fromRGB(82, 80, 96) else Color3.fromRGB(238, 178, 46),
				if hasOther then Color3.fromRGB(52, 50, 66) else Color3.fromRGB(172, 108, 16),
				if hasOther then Color3.fromRGB(26, 24, 34) else Color3.fromRGB(92, 54, 8),
				if hasOther then "OCUPADO" else "ACEPTAR",
				13,
				16,
				function()
					Remotes.Get("MissionBoardAction"):FireServer({ Action = "AcceptContract", ContractId = cId })
				end
			)
		end
	end
end

Remotes.Get("MissionBoardOpen").OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" then
		return
	end
	renderMissionBoard(payload)
	if not isBoardOpen then
		isBoardOpen = true
		ProximityPromptService.Enabled = false
		player:SetAttribute("ActiveMenuPanel", "")
		player:SetAttribute("HideBottomDock", true)
		backdrop.Visible = true
		modalScale.Scale = 0.92
		TweenService:Create(modalScale, TweenInfo.new(0.20, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		if boardBlur then
			TweenService:Create(boardBlur, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = 9 }):Play()
		end
	end
end)

UserInputService.InputBegan:Connect(function(input: InputObject)
	if isBoardOpen and input.KeyCode == Enum.KeyCode.Escape then
		closeBoard()
	end
end)

-- ============================================================================
-- 2. MINI-RASTREADOR DISCRETO EN EL BORDE DERECHO DEL HUD (DisplayOrder = 2)
-- ============================================================================
local trackerGui = Instance.new("ScreenGui")
trackerGui.Name = "MissionTrackerHUD"
trackerGui.ResetOnSpawn = false
trackerGui.IgnoreGuiInset = true
trackerGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
trackerGui.DisplayOrder = 2
trackerGui.Parent = playerGui

local trackerBox = Instance.new("Frame")
trackerBox.Name = "TrackerContainer"
trackerBox.AnchorPoint = Vector2.new(1, 0)
trackerBox.Position = UDim2.new(1, -18, 0, 128)
trackerBox.Size = UDim2.new(0, 250, 0, 0)
trackerBox.AutomaticSize = Enum.AutomaticSize.Y
trackerBox.BackgroundColor3 = Color3.fromRGB(14, 13, 20)
trackerBox.BackgroundTransparency = 0.16
trackerBox.BorderSizePixel = 0
trackerBox.Visible = false
trackerBox.Parent = trackerGui
Instance.new("UICorner", trackerBox).CornerRadius = UDim.new(0, 9)
addBorderStroke(trackerBox, Color3.fromRGB(196, 152, 54), 1.5, 0.25)

local trLayout = Instance.new("UIListLayout")
trLayout.FillDirection = Enum.FillDirection.Vertical
trLayout.SortOrder = Enum.SortOrder.LayoutOrder
trLayout.Padding = UDim.new(0, 6)
trLayout.Parent = trackerBox

local trPad = Instance.new("UIPadding")
trPad.PaddingTop = UDim.new(0, 7)
trPad.PaddingBottom = UDim.new(0, 8)
trPad.PaddingLeft = UDim.new(0, 10)
trPad.PaddingRight = UDim.new(0, 10)
trPad.Parent = trackerBox

-- Cabecera compacta con botón minimizar (− / +)
local trHeader = Instance.new("Frame")
trHeader.LayoutOrder = 1
trHeader.Size = UDim2.new(1, 0, 0, 20)
trHeader.BackgroundTransparency = 1
trHeader.Parent = trackerBox

local trHeadLbl = Instance.new("TextLabel")
trHeadLbl.Size = UDim2.new(1, -26, 1, 0)
trHeadLbl.BackgroundTransparency = 1
trHeadLbl.TextXAlignment = Enum.TextXAlignment.Left
trHeadLbl.Font = Enum.Font.Fondamento
trHeadLbl.TextSize = 15
trHeadLbl.TextColor3 = Color3.fromRGB(248, 212, 108)
trHeadLbl.Text = "MISIONES ACTIVAS"
trHeadLbl.Parent = trHeader
addTextStroke(trHeadLbl, 1.3)

local isCollapsed = false
local toggleBtn = Instance.new("TextButton")
toggleBtn.Size = UDim2.new(0, 20, 0, 20)
toggleBtn.Position = UDim2.new(1, -20, 0, 0)
toggleBtn.BackgroundColor3 = Color3.fromRGB(34, 30, 44)
toggleBtn.BorderSizePixel = 0
toggleBtn.Font = Enum.Font.FredokaOne
toggleBtn.TextSize = 14
toggleBtn.TextColor3 = Color3.fromRGB(240, 224, 178)
toggleBtn.Text = "-"
toggleBtn.Parent = trHeader
Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(0, 5)
addBorderStroke(toggleBtn, Color3.fromRGB(168, 130, 48), 1.0, 0.35)

local trBody = Instance.new("Frame")
trBody.LayoutOrder = 2
trBody.Size = UDim2.new(1, 0, 0, 0)
trBody.AutomaticSize = Enum.AutomaticSize.Y
trBody.BackgroundTransparency = 1
trBody.Parent = trackerBox

local trBodyLayout = Instance.new("UIListLayout")
trBodyLayout.FillDirection = Enum.FillDirection.Vertical
trBodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
trBodyLayout.Padding = UDim.new(0, 6)
trBodyLayout.Parent = trBody

toggleBtn.MouseButton1Click:Connect(function()
	isCollapsed = not isCollapsed
	trBody.Visible = not isCollapsed
	toggleBtn.Text = if isCollapsed then "+" else "-"
end)

local function addTrackerRow(order: number, accent: Color3, line1: string, line2: string)
	local row = Instance.new("Frame")
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0, 0)
	row.AutomaticSize = Enum.AutomaticSize.Y
	row.BackgroundColor3 = Color3.fromRGB(24, 22, 32)
	row.BackgroundTransparency = 0.25
	row.BorderSizePixel = 0
	row.Parent = trBody
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

	local strip = Instance.new("Frame")
	strip.Size = UDim2.new(0, 3, 1, -8)
	strip.Position = UDim2.new(0, 4, 0, 4)
	strip.BackgroundColor3 = accent
	strip.BorderSizePixel = 0
	strip.Parent = row
	Instance.new("UICorner", strip).CornerRadius = UDim.new(1, 0)

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 5)
	pad.PaddingBottom = UDim.new(0, 5)
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 6)
	pad.Parent = row

	local rl = Instance.new("UIListLayout")
	rl.FillDirection = Enum.FillDirection.Vertical
	rl.Padding = UDim.new(0, 2)
	rl.Parent = row

	local l1 = Instance.new("TextLabel")
	l1.Size = UDim2.new(1, 0, 0, 16)
	l1.BackgroundTransparency = 1
	l1.TextXAlignment = Enum.TextXAlignment.Left
	l1.Font = Enum.Font.FredokaOne
	l1.TextSize = 13
	l1.TextColor3 = accent
	l1.Text = line1
	l1.TextTruncate = Enum.TextTruncate.AtEnd
	l1.Parent = row
	addTextStroke(l1, 1.3)

	local l2 = Instance.new("TextLabel")
	l2.Size = UDim2.new(1, 0, 0, 0)
	l2.AutomaticSize = Enum.AutomaticSize.Y
	l2.BackgroundTransparency = 1
	l2.TextXAlignment = Enum.TextXAlignment.Left
	l2.TextWrapped = true
	l2.Font = Enum.Font.MontserratBold
	l2.TextSize = 12
	l2.TextColor3 = Color3.fromRGB(238, 236, 244)
	l2.Text = line2
	l2.Parent = row
	addTextStroke(l2, 1.2)
end

Remotes.Get("MissionTrackerUpdate").OnClientEvent:Connect(function(data: any)
	for _, ch in ipairs(trBody:GetChildren()) do
		if ch:IsA("Frame") then
			ch:Destroy()
		end
	end
	if type(data) ~= "table" then
		trackerBox.Visible = false
		return
	end

	local count = 0
	local story = data.Story
	if type(story) == "table" then
		count += 1
		local ready = (story.Ready == true)
		local accent = if ready then Color3.fromRGB(84, 242, 142) else Color3.fromRGB(252, 206, 76)
		local sub = if ready
			then tostring(story.TurnInHint or "Vuelve con Cantuña")
			else string.format("%d/%d %s", tonumber(story.Progress) or 0, tonumber(story.Goal) or 1, tostring(story.TargetLabel or ""))
		addTrackerRow(1, accent, tostring(story.Title or "Historia"), sub)
	end

	local contract = data.Contract
	if type(contract) == "table" then
		count += 1
		local ready = (contract.Ready == true)
		local accent = if ready then Color3.fromRGB(84, 242, 142) else Color3.fromRGB(108, 206, 255)
		local sub = if ready
			then string.format("%s (+%d M)", tostring(contract.TurnInHint or "Cobra en el Tablero"), tonumber(contract.CoinReward) or 0)
			else string.format("%d/%d %s", tonumber(contract.Progress) or 0, tonumber(contract.Goal) or 1, tostring(contract.TargetLabel or ""))
		addTrackerRow(2, accent, tostring(contract.Title or "Contrato"), sub)
	end

	trackerBox.Visible = (count > 0)
end)
