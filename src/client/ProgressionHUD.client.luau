--!strict
-- ProgressionHUD.client.luau — Perfil del Cazador 3D y Estadísticas estilo RPG Comercial (Blox Fruits / Arcane Odyssey)
--   - Columna Izquierda (38%): Avatar 3D en vivo (ViewportFrame + WorldModel) con rotación arrastrable + Nivel/XP + Puntos + Enemigos Derrotados
--   - Columna Derecha (62%): 4 Atributos coloridos con barra de progreso y botones táctiles 3D +1, + 3 Tarjetas temáticas de Habilidades con barras de 5 segmentos
--   - Rotación 3D pausada automáticamente cuando modal.Visible == false (60 FPS garantizados)
--   - Exclusividad mutua con Inventario [B] vía ActiveMenuPanel + tecla [C] / [Esc]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Obtener o crear la capa compartida de modales (DisplayOrder = 10)
local function getModalsGui(): ScreenGui
	local existing = playerGui:FindFirstChild("CazadoresModals")
	if existing and existing:IsA("ScreenGui") then
		return existing
	end
	local waited = playerGui:WaitForChild("CazadoresModals", 2)
	if waited and waited:IsA("ScreenGui") then
		return waited
	end
	local mg = Instance.new("ScreenGui")
	mg.Name = "CazadoresModals"
	mg.ResetOnSpawn = false
	mg.IgnoreGuiInset = false
	pcall(function()
		mg.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	end)
	mg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	mg.DisplayOrder = 10
	mg.Parent = playerGui
	return mg
end

local modalsGui = getModalsGui()

local function addTextStroke(label: GuiObject, thickness: number?): UIStroke
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(10, 10, 14)
	st.Thickness = thickness or 1.5
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	st.Parent = label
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

-- Botón táctil con profundidad 3D física
type TactileBtn = {
	Root: Frame,
	Cap: TextButton,
	Label: TextLabel,
	Grad: UIGradient,
	SetTheme: (topCol: Color3, botCol: Color3, shadowCol: Color3, text: string, enabled: boolean) -> (),
}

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
): TactileBtn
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
	cap.Position = UDim2.new(0, 0, 0, 0)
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

	local isEnabled = true
	cap.MouseButton1Down:Connect(function()
		if not isEnabled then return end
		TweenService:Create(cap, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.new(0, 0, 0, 3),
		}):Play()
	end)
	local function releaseCap()
		TweenService:Create(cap, TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.new(0, 0, 0, 0),
		}):Play()
	end
	cap.MouseButton1Up:Connect(releaseCap)
	cap.MouseLeave:Connect(releaseCap)
	cap.MouseButton1Click:Connect(function()
		if not isEnabled then return end
		onClick()
	end)

	return {
		Root = root,
		Cap = cap,
		Label = lbl,
		Grad = grad,
		SetTheme = function(tCol: Color3, bCol: Color3, sCol: Color3, newText: string, enabled: boolean)
			isEnabled = enabled
			root.BackgroundColor3 = sCol
			grad.Color = ColorSequence.new(tCol, bCol)
			lbl.Text = newText
			cap.Active = enabled
		end,
	}
end

local progState = {
	Level = 1,
	XP = 0,
	XPRequired = 100,
	StatPoints = 0,
	Kills = 0,
	Stats = { Vitality = 0, Stamina = 0, Defense = 0, SkillPower = 0 },
	Skills = { Q = 0, E = 0, R = 0 },
}

-- ============================================================================
-- VENTANA PRINCIPAL — PERFIL DEL CAZADOR 3D
-- ============================================================================
local modal = Instance.new("Frame")
modal.Name = "CharacterStatsModal"
modal.AnchorPoint = Vector2.new(0.5, 0.5)
modal.Size = UDim2.fromScale(0.68, 0.74)
modal.Position = UDim2.new(0.5, 0, 0.53, 0)
modal.Active = true
modal.BackgroundColor3 = Color3.fromRGB(18, 17, 24)
modal.BackgroundTransparency = 0.02
modal.BorderSizePixel = 0
modal.ZIndex = 12
modal.Visible = false
modal.Parent = modalsGui
Instance.new("UICorner", modal).CornerRadius = UDim.new(0, 14)
addBorderStroke(modal, Color3.fromRGB(10, 10, 14), 3.2)

local aspect = Instance.new("UIAspectRatioConstraint")
aspect.AspectRatio = 1.60
aspect.AspectType = Enum.AspectType.FitWithinMaxSize
aspect.DominantAxis = Enum.DominantAxis.Width
aspect.Parent = modal

local sizeLimit = Instance.new("UISizeConstraint")
sizeLimit.MinSize = Vector2.new(680, 425)
sizeLimit.MaxSize = Vector2.new(1020, 640)
sizeLimit.Parent = modal

local modalScale = Instance.new("UIScale")
modalScale.Scale = 1
modalScale.Parent = modal

local innerFrame = Instance.new("Frame")
innerFrame.Size = UDim2.new(1, -6, 1, -6)
innerFrame.Position = UDim2.new(0, 3, 0, 3)
innerFrame.BackgroundColor3 = Color3.fromRGB(22, 20, 29)
innerFrame.BorderSizePixel = 0
innerFrame.ClipsDescendants = true
innerFrame.ZIndex = 12
innerFrame.Parent = modal
Instance.new("UICorner", innerFrame).CornerRadius = UDim.new(0, 11)
addBorderStroke(innerFrame, Color3.fromRGB(178, 132, 46), 1.8, 0.15)

-- BARRA SUPERIOR SÓLIDA BRONCE/ORO + BOTÓN X 3D
local topBar = Instance.new("Frame")
topBar.Name = "HeaderBar"
topBar.Size = UDim2.new(1, 0, 0, 56)
topBar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
topBar.BorderSizePixel = 0
topBar.ZIndex = 14
topBar.Parent = innerFrame

local topGrad = Instance.new("UIGradient")
topGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(196, 146, 52)),
	ColorSequenceKeypoint.new(0.55, Color3.fromRGB(154, 108, 30)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(102, 68, 16)),
})
topGrad.Rotation = 90
topGrad.Parent = topBar

local topHighlight = Instance.new("Frame")
topHighlight.Size = UDim2.new(1, 0, 0, 2)
topHighlight.BackgroundColor3 = Color3.fromRGB(255, 232, 162)
topHighlight.BackgroundTransparency = 0.45
topHighlight.BorderSizePixel = 0
topHighlight.ZIndex = 15
topHighlight.Parent = topBar

local topBottomBorder = Instance.new("Frame")
topBottomBorder.Size = UDim2.new(1, 0, 0, 3)
topBottomBorder.Position = UDim2.new(0, 0, 1, -3)
topBottomBorder.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
topBottomBorder.BorderSizePixel = 0
topBottomBorder.ZIndex = 15
topBottomBorder.Parent = topBar

local mTitle = Instance.new("TextLabel")
mTitle.Size = UDim2.new(0.75, 0, 1, -4)
mTitle.Position = UDim2.new(0, 18, 0, 1)
mTitle.BackgroundTransparency = 1
mTitle.TextXAlignment = Enum.TextXAlignment.Left
mTitle.Font = Enum.Font.Fondamento
mTitle.TextSize = 26
mTitle.TextColor3 = Color3.fromRGB(255, 245, 212)
mTitle.Text = "PERFIL DEL CAZADOR"
mTitle.ZIndex = 16
mTitle.Parent = topBar
addTextStroke(mTitle, 2.2)

create3DButton(
	topBar,
	"CloseStatsBtn",
	UDim2.new(0, 38, 0, 38),
	UDim2.new(1, -50, 0, 8),
	Color3.fromRGB(235, 58, 68),
	Color3.fromRGB(165, 22, 32),
	Color3.fromRGB(88, 12, 18),
	"X",
	18,
	16,
	function()
		player:SetAttribute("ActiveMenuPanel", "")
	end
)

-- ============================================================================
-- CUERPO DE 2 COLUMNAS: IZQUIERDA (38% AVATAR 3D) + DERECHA (62% STATS & SKILLS)
-- ============================================================================
local bodyArea = Instance.new("Frame")
bodyArea.Size = UDim2.new(1, -24, 1, -72)
bodyArea.Position = UDim2.new(0, 12, 0, 64)
bodyArea.BackgroundTransparency = 1
bodyArea.ZIndex = 13
bodyArea.Parent = innerFrame

-- COLUMNA IZQUIERDA: AVATAR 3D EN VIVO + NIVEL/XP + PUNTOS + DERROTADOS
local leftCol = Instance.new("Frame")
leftCol.Name = "AvatarColumn"
leftCol.Size = UDim2.new(0.38, -6, 1, 0)
leftCol.BackgroundColor3 = Color3.fromRGB(14, 14, 20)
leftCol.BorderSizePixel = 0
leftCol.ZIndex = 13
leftCol.Parent = bodyArea
Instance.new("UICorner", leftCol).CornerRadius = UDim.new(0, 10)
addBorderStroke(leftCol, Color3.fromRGB(148, 112, 46), 2)

local avatarStage = Instance.new("Frame")
avatarStage.Name = "AvatarStage3D"
avatarStage.Size = UDim2.new(1, -16, 0.58, 0)
avatarStage.Position = UDim2.new(0, 8, 0, 8)
avatarStage.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
avatarStage.BorderSizePixel = 0
avatarStage.ClipsDescendants = true
avatarStage.ZIndex = 14
avatarStage.Parent = leftCol
Instance.new("UICorner", avatarStage).CornerRadius = UDim.new(0, 9)
addBorderStroke(avatarStage, Color3.fromRGB(68, 56, 82), 2)

local avGrad = Instance.new("UIGradient")
avGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(48, 42, 68)),
	ColorSequenceKeypoint.new(0.7, Color3.fromRGB(24, 22, 34)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(14, 13, 20)),
})
avGrad.Rotation = 90
avGrad.Parent = avatarStage

local avatarVP = Instance.new("ViewportFrame")
avatarVP.Name = "LiveAvatarViewport"
avatarVP.Size = UDim2.new(1, 0, 1, 0)
avatarVP.BackgroundTransparency = 1
avatarVP.Ambient = Color3.fromRGB(165, 160, 180)
avatarVP.LightColor = Color3.fromRGB(255, 232, 188)
avatarVP.LightDirection = Vector3.new(-0.5, -0.7, -0.9)
avatarVP.ZIndex = 15
avatarVP.Parent = avatarStage

local dragHint = Instance.new("TextLabel")
dragHint.Size = UDim2.new(1, -12, 0, 18)
dragHint.Position = UDim2.new(0, 6, 1, -22)
dragHint.BackgroundTransparency = 1
dragHint.Font = Enum.Font.FredokaOne
dragHint.TextSize = 11
dragHint.TextColor3 = Color3.fromRGB(215, 205, 185)
dragHint.TextTransparency = 0.25
dragHint.Text = "Arrastra para rotar 360°"
dragHint.ZIndex = 16
dragHint.Parent = avatarStage
addTextStroke(dragHint, 1.2)

-- Nombre del cazador arriba del escenario
local avNameBadge = Instance.new("TextLabel")
avNameBadge.Size = UDim2.new(1, -16, 0, 22)
avNameBadge.Position = UDim2.new(0, 8, 0, 6)
avNameBadge.BackgroundTransparency = 1
avNameBadge.Font = Enum.Font.FredokaOne
avNameBadge.TextSize = 15
avNameBadge.TextColor3 = Color3.fromRGB(255, 238, 188)
avNameBadge.Text = player.DisplayName
avNameBadge.ZIndex = 16
avNameBadge.Parent = avatarStage
addTextStroke(avNameBadge, 1.6)

-- Bloque inferior de Nivel, XP, Puntos Disponibles y Enemigos Derrotados
local infoStack = Instance.new("Frame")
infoStack.Size = UDim2.new(1, -16, 0.42, -16)
infoStack.Position = UDim2.new(0, 8, 0.58, 12)
infoStack.BackgroundTransparency = 1
infoStack.ZIndex = 14
infoStack.Parent = leftCol

local infoLayout = Instance.new("UIListLayout")
infoLayout.FillDirection = Enum.FillDirection.Vertical
infoLayout.SortOrder = Enum.SortOrder.LayoutOrder
infoLayout.Padding = UDim.new(0, 7)
infoLayout.Parent = infoStack

-- Insignia de NIVEL + Barra de XP
local lvlBox = Instance.new("Frame")
lvlBox.LayoutOrder = 1
lvlBox.Size = UDim2.new(1, 0, 0, 50)
lvlBox.BackgroundColor3 = Color3.fromRGB(22, 20, 30)
lvlBox.BorderSizePixel = 0
lvlBox.ZIndex = 15
lvlBox.Parent = infoStack
Instance.new("UICorner", lvlBox).CornerRadius = UDim.new(0, 8)
addBorderStroke(lvlBox, Color3.fromRGB(162, 124, 46), 1.6)

local lvlTitleLbl = Instance.new("TextLabel")
lvlTitleLbl.Size = UDim2.new(1, -16, 0, 22)
lvlTitleLbl.Position = UDim2.new(0, 8, 0, 3)
lvlTitleLbl.BackgroundTransparency = 1
lvlTitleLbl.Font = Enum.Font.Fondamento
lvlTitleLbl.TextSize = 20
lvlTitleLbl.TextColor3 = Color3.fromRGB(255, 224, 112)
lvlTitleLbl.Text = "NIVEL 1"
lvlTitleLbl.ZIndex = 16
lvlTitleLbl.Parent = lvlBox
addTextStroke(lvlTitleLbl, 1.8)

local xpTrack = Instance.new("Frame")
xpTrack.Size = UDim2.new(1, -16, 0, 16)
xpTrack.Position = UDim2.new(0, 8, 0, 27)
xpTrack.BackgroundColor3 = Color3.fromRGB(12, 12, 18)
xpTrack.BorderSizePixel = 0
xpTrack.ClipsDescendants = true
xpTrack.ZIndex = 16
xpTrack.Parent = lvlBox
Instance.new("UICorner", xpTrack).CornerRadius = UDim.new(0, 5)
addBorderStroke(xpTrack, Color3.fromRGB(10, 10, 14), 1.5)

local xpFill = Instance.new("Frame")
xpFill.Size = UDim2.new(0, 0, 1, 0)
xpFill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
xpFill.BorderSizePixel = 0
xpFill.ZIndex = 17
xpFill.Parent = xpTrack
Instance.new("UICorner", xpFill).CornerRadius = UDim.new(0, 4)
local xpGrad = Instance.new("UIGradient")
xpGrad.Color = ColorSequence.new(Color3.fromRGB(250, 204, 52), Color3.fromRGB(196, 130, 18))
xpGrad.Rotation = 90
xpGrad.Parent = xpFill

local xpLbl = Instance.new("TextLabel")
xpLbl.Size = UDim2.new(1, 0, 1, 0)
xpLbl.BackgroundTransparency = 1
xpLbl.Font = Enum.Font.FredokaOne
xpLbl.TextSize = 11
xpLbl.TextColor3 = Color3.fromRGB(255, 252, 240)
xpLbl.Text = "0 / 100 XP"
xpLbl.ZIndex = 18
xpLbl.Parent = xpTrack
addTextStroke(xpLbl, 1.4)

-- Cartel llamativo de PUNTOS DISPONIBLES
local ptsBanner = Instance.new("Frame")
ptsBanner.LayoutOrder = 2
ptsBanner.Size = UDim2.new(1, 0, 0, 34)
ptsBanner.BackgroundColor3 = Color3.fromRGB(34, 32, 46)
ptsBanner.BorderSizePixel = 0
ptsBanner.ZIndex = 15
ptsBanner.Parent = infoStack
Instance.new("UICorner", ptsBanner).CornerRadius = UDim.new(0, 8)
local ptsStroke = addBorderStroke(ptsBanner, Color3.fromRGB(92, 86, 110), 2)

local ptsLbl = Instance.new("TextLabel")
ptsLbl.Size = UDim2.new(1, -12, 1, 0)
ptsLbl.Position = UDim2.new(0, 6, 0, 0)
ptsLbl.BackgroundTransparency = 1
ptsLbl.Font = Enum.Font.FredokaOne
ptsLbl.TextSize = 15
ptsLbl.TextColor3 = Color3.fromRGB(220, 218, 228)
ptsLbl.Text = "PUNTOS DISPONIBLES: 0"
ptsLbl.ZIndex = 16
ptsLbl.Parent = ptsBanner
addTextStroke(ptsLbl, 1.5)

-- Resumen compacto de Enemigos Derrotados (fuera del HUD principal)
local killsBox = Instance.new("Frame")
killsBox.LayoutOrder = 3
killsBox.Size = UDim2.new(1, 0, 0, 30)
killsBox.BackgroundColor3 = Color3.fromRGB(20, 18, 28)
killsBox.BorderSizePixel = 0
killsBox.ZIndex = 15
killsBox.Parent = infoStack
Instance.new("UICorner", killsBox).CornerRadius = UDim.new(0, 7)
addBorderStroke(killsBox, Color3.fromRGB(54, 48, 68), 1.4)

local killsLbl = Instance.new("TextLabel")
killsLbl.Size = UDim2.new(1, -12, 1, 0)
killsLbl.Position = UDim2.new(0, 6, 0, 0)
killsLbl.BackgroundTransparency = 1
killsLbl.Font = Enum.Font.FredokaOne
killsLbl.TextSize = 13
killsLbl.TextColor3 = Color3.fromRGB(165, 228, 224)
killsLbl.Text = "Enemigos Derrotados: 0"
killsLbl.ZIndex = 16
killsLbl.Parent = killsBox
addTextStroke(killsLbl, 1.4)

-- ============================================================================
-- COLUMNA DERECHA (62%): ATRIBUTOS ESTILO BLOX FRUITS + TARJETAS DE HABILIDADES
-- ============================================================================
local rightCol = Instance.new("ScrollingFrame")
rightCol.Name = "StatsAndSkillsColumn"
rightCol.Size = UDim2.new(0.62, -6, 1, 0)
rightCol.Position = UDim2.new(0.38, 6, 0, 0)
rightCol.BackgroundTransparency = 1
rightCol.BorderSizePixel = 0
rightCol.ScrollBarThickness = 5
rightCol.ScrollBarImageColor3 = Color3.fromRGB(235, 182, 58)
rightCol.CanvasSize = UDim2.new(0, 0, 0, 0)
rightCol.AutomaticCanvasSize = Enum.AutomaticSize.Y
rightCol.ZIndex = 13
rightCol.Parent = bodyArea

local rightList = Instance.new("UIListLayout")
rightList.FillDirection = Enum.FillDirection.Vertical
rightList.SortOrder = Enum.SortOrder.LayoutOrder
rightList.Padding = UDim.new(0, 7)
rightList.Parent = rightCol

local rightPad = Instance.new("UIPadding")
rightPad.PaddingRight = UDim.new(0, 6)
rightPad.PaddingBottom = UDim.new(0, 6)
rightPad.Parent = rightCol

local function addSectionBanner(order: number, text: string)
	local h = Instance.new("TextLabel")
	h.LayoutOrder = order
	h.Size = UDim2.new(1, 0, 0, 22)
	h.BackgroundTransparency = 1
	h.TextXAlignment = Enum.TextXAlignment.Left
	h.Font = Enum.Font.Fondamento
	h.TextSize = 18
	h.TextColor3 = Color3.fromRGB(255, 218, 112)
	h.Text = text
	h.ZIndex = 14
	h.Parent = rightCol
	addTextStroke(h, 1.8)
end

addSectionBanner(1, "ATRIBUTOS DE COMBATE")

type StatRowUI = {
	LvlLbl: TextLabel,
	Fill: Frame,
	AddBtn: TactileBtn,
}
local statRowsUI: { [string]: StatRowUI } = {}

local STAT_DEFS = {
	{
		Order = 2,
		Key = "Vitality",
		Name = "VIDA",
		Bonus = "+20 HP Máx.",
		Icon = "HP",
		Top = Color3.fromRGB(239, 68, 68),
		Bot = Color3.fromRGB(153, 27, 27),
	},
	{
		Order = 3,
		Key = "Stamina",
		Name = "RESISTENCIA",
		Bonus = "+15 Máx. y Regen",
		Icon = "ST",
		Top = Color3.fromRGB(34, 197, 94),
		Bot = Color3.fromRGB(21, 128, 61),
	},
	{
		Order = 4,
		Key = "Defense",
		Name = "DEFENSA",
		Bonus = "+2.5% Reducción",
		Icon = "DF",
		Top = Color3.fromRGB(59, 130, 246),
		Bot = Color3.fromRGB(30, 64, 175),
	},
	{
		Order = 5,
		Key = "SkillPower",
		Name = "MAESTRÍA",
		Bonus = "+8% Daño Hab. / -3% CD",
		Icon = "MS",
		Top = Color3.fromRGB(168, 85, 247),
		Bot = Color3.fromRGB(107, 33, 168),
	},
}

for _, st in ipairs(STAT_DEFS) do
	local row = Instance.new("Frame")
	row.Name = "StatRow_" .. st.Key
	row.LayoutOrder = st.Order
	row.Size = UDim2.new(1, 0, 0, 50)
	row.BackgroundColor3 = Color3.fromRGB(16, 15, 22)
	row.BorderSizePixel = 0
	row.ZIndex = 14
	row.Parent = rightCol
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 9)
	addBorderStroke(row, st.Top, 1.8, 0.25)

	-- Insignia de color a la izquierda
	local badge = Instance.new("Frame")
	badge.Size = UDim2.new(0, 36, 0, 36)
	badge.Position = UDim2.new(0, 7, 0.5, -18)
	badge.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	badge.BorderSizePixel = 0
	badge.ZIndex = 15
	badge.Parent = row
	Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 8)
	addBorderStroke(badge, Color3.fromRGB(10, 10, 14), 1.8)
	local bGrad = Instance.new("UIGradient")
	bGrad.Color = ColorSequence.new(st.Top, st.Bot)
	bGrad.Rotation = 90
	bGrad.Parent = badge

	local bTxt = Instance.new("TextLabel")
	bTxt.Size = UDim2.new(1, 0, 1, 0)
	bTxt.BackgroundTransparency = 1
	bTxt.Font = Enum.Font.FredokaOne
	bTxt.TextSize = 14
	bTxt.TextColor3 = Color3.fromRGB(255, 252, 246)
	bTxt.Text = st.Icon
	bTxt.ZIndex = 16
	bTxt.Parent = badge
	addTextStroke(bTxt, 1.5)

	-- Nombre + Bonus + Nivel
	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, -180, 0, 20)
	nameLbl.Position = UDim2.new(0, 52, 0, 5)
	nameLbl.BackgroundTransparency = 1
	nameLbl.TextXAlignment = Enum.TextXAlignment.Left
	nameLbl.Font = Enum.Font.FredokaOne
	nameLbl.TextSize = 15
	nameLbl.TextColor3 = st.Top
	nameLbl.Text = st.Name .. "  •  " .. st.Bonus
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl.ZIndex = 15
	nameLbl.Parent = row
	addTextStroke(nameLbl, 1.5)

	local lvlLbl = Instance.new("TextLabel")
	lvlLbl.Size = UDim2.new(0, 62, 0, 20)
	lvlLbl.Position = UDim2.new(1, -124, 0, 5)
	lvlLbl.BackgroundTransparency = 1
	lvlLbl.TextXAlignment = Enum.TextXAlignment.Right
	lvlLbl.Font = Enum.Font.FredokaOne
	lvlLbl.TextSize = 14
	lvlLbl.TextColor3 = Color3.fromRGB(255, 245, 224)
	lvlLbl.Text = "Nvl 0"
	lvlLbl.ZIndex = 15
	lvlLbl.Parent = row
	addTextStroke(lvlLbl, 1.5)

	-- Barra visual de progreso del atributo
	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, -118, 0, 13)
	track.Position = UDim2.new(0, 52, 0, 29)
	track.BackgroundColor3 = Color3.fromRGB(28, 26, 38)
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.ZIndex = 15
	track.Parent = row
	Instance.new("UICorner", track).CornerRadius = UDim.new(0, 5)
	addBorderStroke(track, Color3.fromRGB(10, 10, 14), 1.5)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(0.04, 0, 1, 0)
	fill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	fill.BorderSizePixel = 0
	fill.ZIndex = 16
	fill.Parent = track
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 4)
	local fGrad = Instance.new("UIGradient")
	fGrad.Color = ColorSequence.new(st.Top, st.Bot)
	fGrad.Rotation = 90
	fGrad.Parent = fill

	-- Botón cuadrado táctil +1 con relieve 3D
	local addBtn = create3DButton(
		row,
		"Add_" .. st.Key,
		UDim2.new(0, 50, 0, 36),
		UDim2.new(1, -58, 0.5, -18),
		Color3.fromRGB(48, 212, 106),
		Color3.fromRGB(24, 146, 68),
		Color3.fromRGB(12, 82, 38),
		"+1",
		16,
		16,
		function()
			Remotes.Get("AllocateStat"):FireServer(st.Key)
		end
	)

	statRowsUI[st.Key] = { LvlLbl = lvlLbl, Fill = fill, AddBtn = addBtn }
end

-- ============================================================================
-- BLOQUE DE HABILIDADES ESPECIALES (3 TARJETAS TEMÁTICAS CON 5 SEGMENTOS)
-- ============================================================================
addSectionBanner(6, "HABILIDADES ESPECIALES (NVL 1 – 5)")

type SkillCardModalUI = {
	LvlLbl: TextLabel,
	Segments: { Frame },
	ActiveColor: Color3,
	CoinBtn: TactileBtn?,
	PtBtn: TactileBtn?,
}
local skillCardsUI: { [string]: SkillCardModalUI } = {}

local SKILL_DEFS = {
	{
		Order = 7,
		Key = "Q",
		Title = "Tajo del Cóndor",
		CostHint = "400 Monedas",
		Top = Color3.fromRGB(245, 178, 38),
		Accent = Color3.fromRGB(56, 189, 248),
		Bg = Color3.fromRGB(24, 22, 34),
	},
	{
		Order = 8,
		Key = "E",
		Title = "Golpe Sísmico Andino",
		CostHint = "750 Monedas",
		Top = Color3.fromRGB(217, 119, 6),
		Accent = Color3.fromRGB(251, 191, 36),
		Bg = Color3.fromRGB(28, 21, 24),
	},
	{
		Order = 9,
		Key = "R",
		Title = "Furia del Volcán",
		CostHint = "1200 Monedas",
		Top = Color3.fromRGB(239, 68, 68),
		Accent = Color3.fromRGB(251, 146, 60),
		Bg = Color3.fromRGB(30, 18, 22),
	},
}

for _, sk in ipairs(SKILL_DEFS) do
	local card = Instance.new("Frame")
	card.Name = "SkillRow_" .. sk.Key
	card.LayoutOrder = sk.Order
	card.Size = UDim2.new(1, 0, 0, 56)
	card.BackgroundColor3 = sk.Bg
	card.BorderSizePixel = 0
	card.ZIndex = 14
	card.Parent = rightCol
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 9)
	addBorderStroke(card, sk.Top, 1.8, 0.2)

	-- Píldora de tecla temática
	local keyBox = Instance.new("Frame")
	keyBox.Size = UDim2.new(0, 36, 0, 36)
	keyBox.Position = UDim2.new(0, 8, 0.5, -18)
	keyBox.BackgroundColor3 = sk.Top
	keyBox.BorderSizePixel = 0
	keyBox.ZIndex = 15
	keyBox.Parent = card
	Instance.new("UICorner", keyBox).CornerRadius = UDim.new(0, 8)
	addBorderStroke(keyBox, Color3.fromRGB(10, 10, 14), 1.8)

	local kLbl = Instance.new("TextLabel")
	kLbl.Size = UDim2.new(1, 0, 1, 0)
	kLbl.BackgroundTransparency = 1
	kLbl.Font = Enum.Font.FredokaOne
	kLbl.TextSize = 18
	kLbl.TextColor3 = Color3.fromRGB(255, 252, 242)
	kLbl.Text = sk.Key
	kLbl.ZIndex = 16
	kLbl.Parent = keyBox
	addTextStroke(kLbl, 1.6)

	local skTitle = Instance.new("TextLabel")
	skTitle.Size = UDim2.new(1, -225, 0, 20)
	skTitle.Position = UDim2.new(0, 52, 0, 6)
	skTitle.BackgroundTransparency = 1
	skTitle.TextXAlignment = Enum.TextXAlignment.Left
	skTitle.Font = Enum.Font.FredokaOne
	skTitle.TextSize = 15
	skTitle.TextColor3 = Color3.fromRGB(252, 244, 224)
	skTitle.Text = sk.Title
	skTitle.TextTruncate = Enum.TextTruncate.AtEnd
	skTitle.ZIndex = 15
	skTitle.Parent = card
	addTextStroke(skTitle, 1.5)

	local skLvlLbl = Instance.new("TextLabel")
	skLvlLbl.Size = UDim2.new(0, 44, 0, 18)
	skLvlLbl.Position = UDim2.new(1, -214, 0, 7)
	skLvlLbl.BackgroundTransparency = 1
	skLvlLbl.TextXAlignment = Enum.TextXAlignment.Right
	skLvlLbl.Font = Enum.Font.FredokaOne
	skLvlLbl.TextSize = 13
	skLvlLbl.TextColor3 = sk.Accent
	skLvlLbl.Text = "0/5"
	skLvlLbl.ZIndex = 15
	skLvlLbl.Parent = card
	addTextStroke(skLvlLbl, 1.4)

	-- Barra visual de 5 segmentos
	local segRow = Instance.new("Frame")
	segRow.Size = UDim2.new(1, -222, 0, 12)
	segRow.Position = UDim2.new(0, 52, 0, 32)
	segRow.BackgroundTransparency = 1
	segRow.ZIndex = 15
	segRow.Parent = card

	local segLayout = Instance.new("UIListLayout")
	segLayout.FillDirection = Enum.FillDirection.Horizontal
	segLayout.Padding = UDim.new(0, 4)
	segLayout.Parent = segRow

	local segs: { Frame } = {}
	for i = 1, 5 do
		local seg = Instance.new("Frame")
		seg.LayoutOrder = i
		seg.Size = UDim2.new(0.2, -4, 1, 0)
		seg.BackgroundColor3 = Color3.fromRGB(34, 32, 44)
		seg.BorderSizePixel = 0
		seg.ZIndex = 16
		seg.Parent = segRow
		Instance.new("UICorner", seg).CornerRadius = UDim.new(0, 3)
		addBorderStroke(seg, Color3.fromRGB(10, 10, 14), 1.3)
		table.insert(segs, seg)
	end

	-- Botones táctiles 3D: Monedas y Puntos de estadística
	local coinBtn = create3DButton(
		card,
		"BuyCoins_" .. sk.Key,
		UDim2.new(0, 82, 0, 36),
		UDim2.new(1, -166, 0.5, -18),
		Color3.fromRGB(242, 178, 42),
		Color3.fromRGB(178, 112, 16),
		Color3.fromRGB(96, 56, 8),
		"Monedas",
		12,
		16,
		function()
			Remotes.Get("BuyOrUpgradeSkill"):FireServer({ Skill = sk.Key, UseStatPoint = false })
		end
	)

	local ptBtn = create3DButton(
		card,
		"BuyPoint_" .. sk.Key,
		UDim2.new(0, 74, 0, 36),
		UDim2.new(1, -80, 0.5, -18),
		Color3.fromRGB(152, 92, 246),
		Color3.fromRGB(98, 46, 178),
		Color3.fromRGB(52, 22, 98),
		"2 Pts",
		12,
		16,
		function()
			Remotes.Get("BuyOrUpgradeSkill"):FireServer({ Skill = sk.Key, UseStatPoint = true })
		end
	)

	skillCardsUI[sk.Key] = { LvlLbl = skLvlLbl, Segments = segs, ActiveColor = sk.Top, CoinBtn = coinBtn, PtBtn = ptBtn }
end

-- ============================================================================
-- CLONACIÓN SEGURA DEL AVATAR 3D EN VIVO + ROTACIÓN ARRASTRABLE (PAUSADA AL CERRAR)
-- ============================================================================
local avatarCam: Camera? = nil
local avatarCenterY = 0.0
local avatarCamDist = 7.8
local avatarYaw = 0.0 -- 0 = cámara frente al rostro del personaje
local isDraggingAvatar = false
local lastDragX = 0

local function updateAvatarCamera()
	if not avatarCam then
		return
	end
	local camPos = Vector3.new(
		math.sin(avatarYaw) * avatarCamDist,
		avatarCenterY + 0.35,
		math.cos(avatarYaw) * avatarCamDist
	)
	avatarCam.CFrame = CFrame.lookAt(camPos, Vector3.new(0, avatarCenterY, 0))
end

local function rebuildAvatarPreview()
	avatarVP:ClearAllChildren()
	avatarCam = nil

	local realChar = player.Character
	if not realChar then
		return
	end
	local realRoot = realChar:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not realRoot then
		return
	end

	local prevArch = realChar.Archivable
	realChar.Archivable = true
	local ok, cloned = pcall(function()
		return realChar:Clone()
	end)
	realChar.Archivable = prevArch
	if not ok or not cloned then
		return
	end

	local root = cloned:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		cloned:Destroy()
		return
	end

	-- 1. Capturar CFrame relativo exacto de TODAS las piezas (cuerpo, armadura, accesorios y arma) antes de tocar joints
	local baseRootCF = root.CFrame
	local relCFs: { [BasePart]: CFrame } = {}
	for _, desc in ipairs(cloned:GetDescendants()) do
		if desc:IsA("BasePart") then
			relCFs[desc] = baseRootCF:ToObjectSpace(desc.CFrame)
		end
	end

	-- 2. Limpiar scripts, sonidos, ForceFields, UI flotante y joints físicos (mantener Humanoid para Shirt/Pants R15)
	for _, desc in ipairs(cloned:GetDescendants()) do
		if desc:IsA("BaseScript")
			or desc:IsA("Sound")
			or desc:IsA("ForceField")
			or desc:IsA("BillboardGui")
			or desc:IsA("ProximityPrompt")
			or desc:IsA("Animator")
			or desc:IsA("JointInstance")
			or desc:IsA("Constraint")
		then
			desc:Destroy()
		elseif desc:IsA("Humanoid") then
			desc.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			desc.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end
	end

	local wm = Instance.new("WorldModel")
	wm.Parent = avatarVP
	cloned.Parent = wm
	cloned.PrimaryPart = root

	-- 3. Colocar cada pieza en su pose exacta mirando hacia +Z (frente a la cámara)
	local targetOrigin = CFrame.new(0, 0, 0) * CFrame.Angles(0, math.rad(180), 0)
	for part, rel in pairs(relCFs) do
		if part.Parent then
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.CFrame = targetOrigin * rel
		end
	end

	-- 4. Medir altura exacta del cuerpo (pies a cabeza, sin que el arma descuadre el encuadre)
	local minY = 999
	local maxY = -999
	local bodyNames = {
		Head = true, UpperTorso = true, LowerTorso = true, Torso = true,
		LeftFoot = true, RightFoot = true, LeftLeg = true, RightLeg = true,
		LeftLowerLeg = true, RightLowerLeg = true,
	}
	for part in pairs(relCFs) do
		if part.Parent and bodyNames[part.Name] then
			minY = math.min(minY, part.Position.Y - part.Size.Y * 0.5)
			maxY = math.max(maxY, part.Position.Y + part.Size.Y * 0.5)
		end
	end
	if minY > maxY then
		minY = -2.8
		maxY = 2.6
	end

	-- 5. Peana oscura de piedra andina justo debajo de los pies del cazador
	local pedestal = Instance.new("Part")
	pedestal.Shape = Enum.PartType.Cylinder
	pedestal.Size = Vector3.new(0.45, 4.4, 4.4)
	pedestal.CFrame = CFrame.new(0, minY - 0.23, 0) * CFrame.Angles(0, 0, math.rad(90))
	pedestal.Color = Color3.fromRGB(48, 44, 58)
	pedestal.Material = Enum.Material.Slate
	pedestal.Anchored = true
	pedestal.Parent = wm

	local rim = Instance.new("Part")
	rim.Shape = Enum.PartType.Cylinder
	rim.Size = Vector3.new(0.14, 4.55, 4.55)
	rim.CFrame = CFrame.new(0, minY - 0.01, 0) * CFrame.Angles(0, 0, math.rad(90))
	rim.Color = Color3.fromRGB(218, 172, 54)
	rim.Material = Enum.Material.Metal
	rim.Anchored = true
	rim.Parent = wm

	avatarCenterY = (minY + maxY) * 0.5 + 0.12
	avatarCamDist = math.max((maxY - minY) * 1.85, 9.4)
	avatarYaw = 0.0

	local cam = Instance.new("Camera")
	cam.FieldOfView = 38
	cam.Parent = avatarVP
	avatarVP.CurrentCamera = cam
	avatarCam = cam
	updateAvatarCamera()
end

-- Arrastrar con el mouse sobre el Viewport para orbitar 360°
avatarVP.InputBegan:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		isDraggingAvatar = true
		lastDragX = input.Position.X
	end
end)

UserInputService.InputChanged:Connect(function(input: InputObject)
	if isDraggingAvatar and modal.Visible and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local dx = input.Position.X - lastDragX
		lastDragX = input.Position.X
		avatarYaw -= dx * 0.015
		updateAvatarCamera()
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		isDraggingAvatar = false
	end
end)

-- Rotación suave automática de cámara (PAUSADA completamente cuando modal.Visible == false)
RunService.RenderStepped:Connect(function(dt: number)
	if not modal.Visible or not avatarCam then
		return
	end
	if not isDraggingAvatar then
		avatarYaw += dt * 0.42
		updateAvatarCamera()
	end
end)

-- Refrescar avatar 3D si cambia arma, armadura o llega EquippedArmorVisual del servidor
local function hookCharArmorSync(char: Model)
	char.ChildAdded:Connect(function(child: Instance)
		if (child.Name == "EquippedArmorVisual" or child.Name == "EquippedArmor3D" or child:GetAttribute("IsCustomArmor") == true) and modal.Visible then
			task.delay(0.1, rebuildAvatarPreview)
		end
	end)
	char.ChildRemoved:Connect(function(child: Instance)
		if (child.Name == "EquippedArmorVisual" or child.Name == "EquippedArmor3D" or child:GetAttribute("IsCustomArmor") == true) and modal.Visible then
			task.delay(0.1, rebuildAvatarPreview)
		end
	end)
end
if player.Character then
	hookCharArmorSync(player.Character)
end
player.CharacterAdded:Connect(hookCharArmorSync)

player:GetAttributeChangedSignal("EquippedWeapon"):Connect(function()
	if modal.Visible then
		task.delay(0.2, rebuildAvatarPreview)
	end
end)
player:GetAttributeChangedSignal("EquippedArmor"):Connect(function()
	if modal.Visible then
		task.delay(0.35, rebuildAvatarPreview)
	end
end)

-- ============================================================================
-- SINCRONIZACIÓN BIDIRECCIONAL CON ActiveMenuPanel + TECLA [C]
-- ============================================================================
local openTween: Tween? = nil
local function applyModalVisibility(show: boolean)
	if show then
		rebuildAvatarPreview()
		modal.Visible = true
		if openTween then openTween:Cancel() end
		modalScale.Scale = 0.92
		openTween = TweenService:Create(modalScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1,
		})
		openTween:Play()
	else
		modal.Visible = false
		isDraggingAvatar = false
	end
end

local function syncFromAttribute()
	local isChar = (tostring(player:GetAttribute("ActiveMenuPanel") or "") == "Character")
	if modal.Visible ~= isChar then
		applyModalVisibility(isChar)
	end
end

player:GetAttributeChangedSignal("ActiveMenuPanel"):Connect(syncFromAttribute)
syncFromAttribute()

UserInputService.InputBegan:Connect(function(input: InputObject)
	if UserInputService:GetFocusedTextBox() or player:GetAttribute("TitleScreenActive") == true then
		return
	end
	if input.KeyCode == Enum.KeyCode.C then
		local active = tostring(player:GetAttribute("ActiveMenuPanel") or "")
		player:SetAttribute("ActiveMenuPanel", if active == "Character" then "" else "Character")
	elseif input.KeyCode == Enum.KeyCode.Escape and modal.Visible then
		player:SetAttribute("ActiveMenuPanel", "")
	end
end)

-- ============================================================================
-- ACTUALIZACIÓN EN TIEMPO REAL DESDE SERVIDOR (ProgressionUpdate + HUDUpdate)
-- ============================================================================
local function refreshModal()
	lvlTitleLbl.Text = "NIVEL " .. tostring(progState.Level)
	xpLbl.Text = string.format("%d / %d XP", progState.XP, progState.XPRequired)
	local xpRatio = math.clamp(progState.XP / math.max(1, progState.XPRequired), 0, 1)
	TweenService:Create(xpFill, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.new(xpRatio, 0, 1, 0),
	}):Play()

	ptsLbl.Text = "PUNTOS DISPONIBLES: " .. tostring(progState.StatPoints)
	if progState.StatPoints > 0 then
		ptsBanner.BackgroundColor3 = Color3.fromRGB(24, 68, 42)
		ptsStroke.Color = Color3.fromRGB(74, 222, 128)
		ptsLbl.TextColor3 = Color3.fromRGB(255, 240, 138)
	else
		ptsBanner.BackgroundColor3 = Color3.fromRGB(32, 30, 44)
		ptsStroke.Color = Color3.fromRGB(82, 76, 102)
		ptsLbl.TextColor3 = Color3.fromRGB(205, 202, 218)
	end

	killsLbl.Text = "Enemigos Derrotados: " .. tostring(progState.Kills)

	local hasPts = (progState.StatPoints > 0)
	for _, st in ipairs(STAT_DEFS) do
		local v = tonumber((progState.Stats :: any)[st.Key]) or 0
		local ui = statRowsUI[st.Key]
		if ui then
			ui.LvlLbl.Text = "Nvl " .. tostring(v)
			TweenService:Create(ui.Fill, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = UDim2.new(math.clamp(math.max(0.04, v / 25), 0.04, 1), 0, 1, 0),
			}):Play()
			if hasPts then
				ui.AddBtn.SetTheme(Color3.fromRGB(48, 212, 106), Color3.fromRGB(24, 146, 68), Color3.fromRGB(12, 82, 38), "+1", true)
			else
				ui.AddBtn.SetTheme(Color3.fromRGB(78, 76, 92), Color3.fromRGB(52, 50, 64), Color3.fromRGB(28, 26, 36), "+1", true)
			end
		end
	end

	local baseSkillCosts: { [string]: number } = { Q = 400, E = 750, R = 1200 }
	for _, sk in ipairs(SKILL_DEFS) do
		local lvl = tonumber((progState.Skills :: any)[sk.Key]) or 0
		local ui = skillCardsUI[sk.Key]
		if ui then
			ui.LvlLbl.Text = string.format("%d/5", lvl)
			for i, seg in ipairs(ui.Segments) do
				seg.BackgroundColor3 = if i <= lvl then ui.ActiveColor else Color3.fromRGB(34, 32, 44)
			end
			local baseC = baseSkillCosts[sk.Key] or 400
			if ui.CoinBtn then
				if lvl >= 5 then
					ui.CoinBtn.SetTheme(Color3.fromRGB(72, 74, 86), Color3.fromRGB(48, 50, 62), Color3.fromRGB(26, 28, 36), "MÁX", false)
				else
					local cost = if lvl <= 0 then baseC else math.floor(baseC * (1 + 0.55 * lvl))
					ui.CoinBtn.SetTheme(Color3.fromRGB(242, 178, 42), Color3.fromRGB(178, 112, 16), Color3.fromRGB(96, 56, 8), tostring(cost) .. " M", true)
				end
			end
			if ui.PtBtn then
				if lvl >= 5 then
					ui.PtBtn.SetTheme(Color3.fromRGB(72, 74, 86), Color3.fromRGB(48, 50, 62), Color3.fromRGB(26, 28, 36), "MÁX", false)
				else
					local pTxt = if lvl <= 0 then "2 Pts" else "1 Pt"
					ui.PtBtn.SetTheme(Color3.fromRGB(152, 92, 246), Color3.fromRGB(98, 46, 178), Color3.fromRGB(52, 22, 98), pTxt, true)
				end
			end
		end
	end
end

Remotes.Get("ProgressionUpdate").OnClientEvent:Connect(function(data: any)
	if type(data) ~= "table" then
		return
	end
	progState.Level = tonumber(data.Level) or progState.Level
	progState.XP = tonumber(data.XP) or progState.XP
	progState.XPRequired = tonumber(data.XPRequired) or progState.XPRequired
	progState.StatPoints = tonumber(data.StatPoints) or progState.StatPoints
	if type(data.Stats) == "table" then
		progState.Stats = data.Stats
	end
	if type(data.Skills) == "table" then
		progState.Skills = data.Skills
	end
	refreshModal()
end)

Remotes.Get("HUDUpdate").OnClientEvent:Connect(function(payload: any)
	if type(payload) == "table" and payload.Kills ~= nil then
		progState.Kills = tonumber(payload.Kills) or progState.Kills
		refreshModal()
	end
end)

refreshModal()
