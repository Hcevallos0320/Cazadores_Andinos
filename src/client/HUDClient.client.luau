--!strict
-- HUDClient.client.luau — HUD Profesional Dark Fantasy Andino (estilo Deepwoken / Arcane Odyssey / Elden Ring):
--   0. Desactiva mochila y barra de vida nativas de Roblox; separa CazadoresHUD (DisplayOrder=2) y CazadoresModals (DisplayOrder=10) + BlurEffect
--   1. Perfil superior izquierdo sin caja negra: Retrato Avatar HeadShot + Insignia Nivel + HP (con estela de daño retardada + pulso <25%) + Stamina jade + hilo XP
--   2. Barra lateral izquierda: Píldoras de Monedas/Aya Humas + Botones verticales Personaje [C] e Inventario [B] con micro-interacción hover/clic
--   3. Dock inferior unificado pegado al borde: Slots de Armas personalizados [1-9] (reemplaza Backpack) + separador dorado + Cartas Q/E/R sin emojis
--   4. Esquina inferior derecha: [H] Controles (auto-oculta tras 5s) + Botón Música 100%/50%/Mute + Medidor Celestial 12-Combo en esquina superior derecha.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local WeaponConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeaponConfig"))
local SoundController = require(script.Parent:WaitForChild("Controllers"):WaitForChild("SoundController"))
local CombatController = require(script.Parent:WaitForChild("Controllers"):WaitForChild("CombatController"))
CombatController.Init()

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- ============================================================================
-- 0. DESACTIVAR MOCHILA Y VIDA NATIVAS DE ROBLOX + CREAR CAPAS DE PANTALLA Y BLUR
-- ============================================================================
task.spawn(function()
	for _ = 1, 10 do
		local ok1 = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
		end)
		local ok2 = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
		end)
		if ok1 and ok2 then
			break
		end
		task.wait(0.25)
	end
end)

local gui = Instance.new("ScreenGui")
gui.Name = "CazadoresHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 2
gui.Parent = playerGui

local modalsGui = playerGui:FindFirstChild("CazadoresModals") :: ScreenGui?
if not modalsGui then
	local mg = Instance.new("ScreenGui")
	mg.Name = "CazadoresModals"
	mg.ResetOnSpawn = false
	mg.IgnoreGuiInset = true
	mg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	mg.DisplayOrder = 10
	mg.Parent = playerGui
	modalsGui = mg
end

-- Blur suave en Lighting cuando un modal (Personaje / Inventario) está abierto
local menuBlur = Lighting:FindFirstChild("HUDMenuBlur") :: BlurEffect?
if not menuBlur then
	local b = Instance.new("BlurEffect")
	b.Name = "HUDMenuBlur"
	b.Size = 0
	b.Enabled = true
	b.Parent = Lighting
	menuBlur = b
end

local blurTween: Tween? = nil
local function updateMenuBlur()
	local active = tostring(player:GetAttribute("ActiveMenuPanel") or "")
	local targetSize = if (active == "Character" or active == "Inventory" or active == "Armors" or active == "RobuxShop") then 10 else 0
	if menuBlur then
		if blurTween then
			blurTween:Cancel()
		end
		blurTween = TweenService:Create(menuBlur, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = targetSize,
		})
		blurTween:Play()
	end
end
player:GetAttributeChangedSignal("ActiveMenuPanel"):Connect(updateMenuBlur)

-- Helper de UIStroke con UIGradient dorado andino metálico
local function addGoldStroke(parent: Instance, thickness: number, transparency: number?): UIStroke
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(255, 255, 255)
	st.Thickness = thickness
	st.Transparency = transparency or 0.15
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = parent

	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(242, 206, 108)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(212, 175, 55)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(142, 106, 36)),
	})
	grad.Rotation = 35
	grad.Parent = st
	return st
end

-- ============================================================================
-- 1. ZONA SUPERIOR IZQUIERDA — PERFIL DEL CAZADOR Y BARRAS VITALES (SIN CAJA NEGRA)
-- ============================================================================
local profileRoot = Instance.new("Frame")
profileRoot.Name = "HunterProfileBlock"
profileRoot.Position = UDim2.new(0, 20, 0, 56)
profileRoot.Size = UDim2.new(0, 340, 0, 68)
profileRoot.BackgroundTransparency = 1
profileRoot.Parent = gui

-- Retrato cuadrado biselado 56x56 con borde dorado metálico
local portraitFrame = Instance.new("Frame")
portraitFrame.Name = "AvatarPortrait"
portraitFrame.Size = UDim2.new(0, 56, 0, 56)
portraitFrame.Position = UDim2.new(0, 0, 0, 4)
portraitFrame.BackgroundColor3 = Color3.fromRGB(14, 15, 20)
portraitFrame.BackgroundTransparency = 0.12
portraitFrame.BorderSizePixel = 0
portraitFrame.Parent = profileRoot
Instance.new("UICorner", portraitFrame).CornerRadius = UDim.new(0, 10)
addGoldStroke(portraitFrame, 2.0, 0.08)

local avatarImg = Instance.new("ImageLabel")
avatarImg.Name = "HeadShot"
avatarImg.Size = UDim2.new(1, -4, 1, -4)
avatarImg.Position = UDim2.new(0, 2, 0, 2)
avatarImg.BackgroundTransparency = 1
avatarImg.ScaleType = Enum.ScaleType.Crop
avatarImg.Parent = portraitFrame
Instance.new("UICorner", avatarImg).CornerRadius = UDim.new(0, 8)

task.spawn(function()
	local ok, thumb = pcall(function()
		return Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
	end)
	if ok and type(thumb) == "string" and avatarImg.Parent then
		avatarImg.Image = thumb
	end
end)

-- Insignia circular dorada de Nivel en la esquina inferior izquierda del retrato
local lvlBadge = Instance.new("Frame")
lvlBadge.Name = "LevelBadge"
lvlBadge.Size = UDim2.new(0, 22, 0, 22)
lvlBadge.Position = UDim2.new(0, -6, 1, -16)
lvlBadge.BackgroundColor3 = Color3.fromRGB(212, 175, 55)
lvlBadge.BorderSizePixel = 0
lvlBadge.ZIndex = 4
lvlBadge.Parent = portraitFrame
Instance.new("UICorner", lvlBadge).CornerRadius = UDim.new(1, 0)
local lbStroke = Instance.new("UIStroke")
lbStroke.Color = Color3.fromRGB(14, 15, 20)
lbStroke.Thickness = 1.6
lbStroke.Parent = lvlBadge

local lvlText = Instance.new("TextLabel")
lvlText.Size = UDim2.new(1, 0, 1, 0)
lvlText.BackgroundTransparency = 1
lvlText.Font = Enum.Font.GothamBlack
lvlText.TextSize = 11
lvlText.TextColor3 = Color3.fromRGB(18, 14, 10)
lvlText.Text = "1"
lvlText.ZIndex = 5
lvlText.Parent = lvlBadge

-- Franja sutil degradada oscura detrás de Nombre y Zona para máxima legibilidad sobre casas claras
local headerBackdrop = Instance.new("Frame")
headerBackdrop.Name = "HeaderReadabilityStrip"
headerBackdrop.Position = UDim2.new(0, 64, 0, 0)
headerBackdrop.Size = UDim2.new(0, 268, 0, 19)
headerBackdrop.BackgroundColor3 = Color3.fromRGB(10, 10, 16)
headerBackdrop.BackgroundTransparency = 0.35
headerBackdrop.BorderSizePixel = 0
headerBackdrop.ZIndex = 1
headerBackdrop.Parent = profileRoot
Instance.new("UICorner", headerBackdrop).CornerRadius = UDim.new(0, 5)
local hbGrad = Instance.new("UIGradient")
hbGrad.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.10),
	NumberSequenceKeypoint.new(0.75, 0.25),
	NumberSequenceKeypoint.new(1, 0.60),
})
hbGrad.Parent = headerBackdrop

-- Encabezado minimalista (Nombre jugador + Zona actual) con trazo negro nítido
local nameLbl = Instance.new("TextLabel")
nameLbl.Name = "PlayerNameLabel"
nameLbl.Position = UDim2.new(0, 70, 0, 1)
nameLbl.Size = UDim2.new(0, 146, 0, 17)
nameLbl.BackgroundTransparency = 1
nameLbl.TextXAlignment = Enum.TextXAlignment.Left
nameLbl.Font = Enum.Font.FredokaOne
nameLbl.TextSize = 14
nameLbl.TextColor3 = Color3.fromRGB(252, 250, 245)
nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
nameLbl.Text = player.DisplayName
nameLbl.ZIndex = 2
nameLbl.Parent = profileRoot
local nameStroke = Instance.new("UIStroke")
nameStroke.Color = Color3.fromRGB(10, 10, 14)
nameStroke.Thickness = 1.6
nameStroke.Parent = nameLbl

local zoneLbl = Instance.new("TextLabel")
zoneLbl.Name = "ZoneNameLabel"
zoneLbl.Position = UDim2.new(0, 214, 0, 2)
zoneLbl.Size = UDim2.new(0, 114, 0, 16)
zoneLbl.BackgroundTransparency = 1
zoneLbl.TextXAlignment = Enum.TextXAlignment.Right
zoneLbl.Font = Enum.Font.FredokaOne
zoneLbl.TextSize = 12
zoneLbl.TextColor3 = Color3.fromRGB(252, 218, 128)
zoneLbl.Text = "La Basílica"
zoneLbl.ZIndex = 2
zoneLbl.Parent = profileRoot
local zoneStroke = Instance.new("UIStroke")
zoneStroke.Color = Color3.fromRGB(10, 10, 14)
zoneStroke.Thickness = 1.5
zoneStroke.Parent = zoneLbl

-- Barra de Vida (260x18 px) con Estela de Daño Retardada (estilo Elden Ring) + Pulso <25%
local hpBg = Instance.new("Frame")
hpBg.Name = "VitalHPBar"
hpBg.Position = UDim2.new(0, 68, 0, 21)
hpBg.Size = UDim2.new(0, 260, 0, 18)
hpBg.BackgroundColor3 = Color3.fromRGB(22, 18, 20)
hpBg.BackgroundTransparency = 0.2
hpBg.BorderSizePixel = 0
hpBg.ClipsDescendants = true
hpBg.Parent = profileRoot
Instance.new("UICorner", hpBg).CornerRadius = UDim.new(0, 4)

local hpStroke = Instance.new("UIStroke")
hpStroke.Color = Color3.fromRGB(110, 86, 48)
hpStroke.Thickness = 1.5
hpStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
hpStroke.Parent = hpBg

local hpTrail = Instance.new("Frame")
hpTrail.Name = "DelayedDamageTrail"
hpTrail.Size = UDim2.new(1, 0, 1, 0)
hpTrail.BackgroundColor3 = Color3.fromRGB(242, 224, 175)
hpTrail.BorderSizePixel = 0
hpTrail.ZIndex = 2
hpTrail.Parent = hpBg
Instance.new("UICorner", hpTrail).CornerRadius = UDim.new(0, 4)

local hpFill = Instance.new("Frame")
hpFill.Name = "HPFill"
hpFill.Size = UDim2.new(1, 0, 1, 0)
hpFill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
hpFill.BorderSizePixel = 0
hpFill.ZIndex = 3
hpFill.Parent = hpBg
Instance.new("UICorner", hpFill).CornerRadius = UDim.new(0, 4)

local hpGrad = Instance.new("UIGradient")
hpGrad.Color = ColorSequence.new(Color3.fromRGB(201, 36, 52), Color3.fromRGB(117, 13, 24))
hpGrad.Rotation = 90
hpGrad.Parent = hpFill

local hpTxt = Instance.new("TextLabel")
hpTxt.Size = UDim2.new(1, -8, 1, 0)
hpTxt.Position = UDim2.new(0, 0, 0, 0)
hpTxt.BackgroundTransparency = 1
hpTxt.TextXAlignment = Enum.TextXAlignment.Right
hpTxt.Font = Enum.Font.GothamBold
hpTxt.TextSize = 11
hpTxt.TextColor3 = Color3.fromRGB(250, 246, 242)
hpTxt.TextStrokeTransparency = 0.45
hpTxt.Text = "100 / 100"
hpTxt.ZIndex = 4
hpTxt.Parent = hpBg

-- Barra de Resistencia (220x10 px) — Verde esmeralda/jade andino con Tween suave
local stamBg = Instance.new("Frame")
stamBg.Name = "VitalStaminaBar"
stamBg.Position = UDim2.new(0, 68, 0, 43)
stamBg.Size = UDim2.new(0, 220, 0, 10)
stamBg.BackgroundColor3 = Color3.fromRGB(16, 22, 20)
stamBg.BackgroundTransparency = 0.22
stamBg.BorderSizePixel = 0
stamBg.ClipsDescendants = true
stamBg.Parent = profileRoot
Instance.new("UICorner", stamBg).CornerRadius = UDim.new(0, 3)

local stamStroke = Instance.new("UIStroke")
stamStroke.Color = Color3.fromRGB(68, 92, 80)
stamStroke.Thickness = 1.0
stamStroke.Parent = stamBg

local stamFill = Instance.new("Frame")
stamFill.Name = "StaminaFill"
stamFill.Size = UDim2.new(1, 0, 1, 0)
stamFill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
stamFill.BorderSizePixel = 0
stamFill.Parent = stamBg
Instance.new("UICorner", stamFill).CornerRadius = UDim.new(0, 3)

local stamGrad = Instance.new("UIGradient")
stamGrad.Color = ColorSequence.new(Color3.fromRGB(29, 185, 138), Color3.fromRGB(15, 107, 80))
stamGrad.Rotation = 90
stamGrad.Parent = stamFill

-- Barra de Experiencia (190x4 px) — Hilo ultra fino dorado + texto sutil
local xpBg = Instance.new("Frame")
xpBg.Name = "VitalXPBar"
xpBg.Position = UDim2.new(0, 68, 0, 57)
xpBg.Size = UDim2.new(0, 190, 0, 4)
xpBg.BackgroundColor3 = Color3.fromRGB(24, 22, 30)
xpBg.BackgroundTransparency = 0.25
xpBg.BorderSizePixel = 0
xpBg.ClipsDescendants = true
xpBg.Parent = profileRoot
Instance.new("UICorner", xpBg).CornerRadius = UDim.new(0, 2)

local xpFill = Instance.new("Frame")
xpFill.Name = "XPFill"
xpFill.Size = UDim2.new(0, 0, 1, 0)
xpFill.BackgroundColor3 = Color3.fromRGB(230, 184, 76)
xpFill.BorderSizePixel = 0
xpFill.Parent = xpBg
Instance.new("UICorner", xpFill).CornerRadius = UDim.new(0, 2)

local xpSubLbl = Instance.new("TextLabel")
xpSubLbl.Position = UDim2.new(0, 264, 0, 52)
xpSubLbl.Size = UDim2.new(0, 82, 0, 13)
xpSubLbl.BackgroundTransparency = 1
xpSubLbl.TextXAlignment = Enum.TextXAlignment.Left
xpSubLbl.Font = Enum.Font.GothamMedium
xpSubLbl.TextSize = 10
xpSubLbl.TextColor3 = Color3.fromRGB(232, 208, 142)
xpSubLbl.TextTransparency = 0.08
xpSubLbl.TextStrokeTransparency = 0.25
xpSubLbl.TextStrokeColor3 = Color3.fromRGB(10, 10, 14)
xpSubLbl.Text = "XP 0/100"
xpSubLbl.Parent = profileRoot

-- ============================================================================
-- 2. BARRA LATERAL IZQUIERDA — SOLO PÍLDORA DE MONEDAS + PERSONAJE [C] E INVENTARIO [B]
-- ============================================================================
local leftRail = Instance.new("Frame")
leftRail.Name = "LeftActionRail"
leftRail.Position = UDim2.new(0, 20, 0.34, 0)
leftRail.Size = UDim2.new(0, 148, 0, 0)
leftRail.AutomaticSize = Enum.AutomaticSize.Y
leftRail.BackgroundTransparency = 1
leftRail.Parent = gui

local leftLayout = Instance.new("UIListLayout")
leftLayout.FillDirection = Enum.FillDirection.Vertical
leftLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
leftLayout.SortOrder = Enum.SortOrder.LayoutOrder
leftLayout.Padding = UDim.new(0, 8)
leftLayout.Parent = leftRail

local coinsPillHolder = Instance.new("Frame")
coinsPillHolder.Name = "CoinsPillHolder"
coinsPillHolder.LayoutOrder = 1
coinsPillHolder.Size = UDim2.new(0, 144, 0, 30)
coinsPillHolder.BackgroundTransparency = 1
coinsPillHolder.Parent = leftRail

local coinsPill = Instance.new("Frame")
coinsPill.Name = "CoinsPill"
coinsPill.AnchorPoint = Vector2.new(0.5, 0.5)
coinsPill.Position = UDim2.new(0.5, -3, 0.5, 0)
coinsPill.Size = UDim2.new(0, 138, 0, 28)
coinsPill.BackgroundColor3 = Color3.fromRGB(14, 15, 20)
coinsPill.BackgroundTransparency = 0.22
coinsPill.BorderSizePixel = 0
coinsPill.Parent = coinsPillHolder
Instance.new("UICorner", coinsPill).CornerRadius = UDim.new(1, 0)
addGoldStroke(coinsPill, 1.2, 0.28)

local coinsPillScale = Instance.new("UIScale")
coinsPillScale.Scale = 1
coinsPillScale.Parent = coinsPill

-- Ícono dorado de moneda nítido con borde oscuro y brillo interior
local coinIcon = Instance.new("Frame")
coinIcon.Size = UDim2.new(0, 15, 0, 15)
coinIcon.Position = UDim2.new(0, 8, 0.5, -7)
coinIcon.BackgroundColor3 = Color3.fromRGB(250, 204, 52)
coinIcon.BorderSizePixel = 0
coinIcon.Parent = coinsPill
Instance.new("UICorner", coinIcon).CornerRadius = UDim.new(1, 0)
local ciStroke = Instance.new("UIStroke")
ciStroke.Color = Color3.fromRGB(115, 72, 12)
ciStroke.Thickness = 1.4
ciStroke.Parent = coinIcon
local coinInner = Instance.new("Frame")
coinInner.AnchorPoint = Vector2.new(0.5, 0.5)
coinInner.Position = UDim2.new(0.5, 0, 0.5, 0)
coinInner.Size = UDim2.new(0, 6, 0, 6)
coinInner.BackgroundColor3 = Color3.fromRGB(255, 246, 198)
coinInner.BorderSizePixel = 0
coinInner.Parent = coinIcon
Instance.new("UICorner", coinInner).CornerRadius = UDim.new(1, 0)

local coinsValLbl = Instance.new("TextLabel")
coinsValLbl.Size = UDim2.new(1, -30, 1, 0)
coinsValLbl.Position = UDim2.new(0, 28, 0, 0)
coinsValLbl.BackgroundTransparency = 1
coinsValLbl.TextXAlignment = Enum.TextXAlignment.Left
coinsValLbl.Font = Enum.Font.FredokaOne
coinsValLbl.TextSize = 14
coinsValLbl.TextColor3 = Color3.fromRGB(255, 226, 118)
coinsValLbl.Text = "Monedas: 0"
coinsValLbl.Parent = coinsPill
local cValStroke = Instance.new("UIStroke")
cValStroke.Color = Color3.fromRGB(10, 10, 14)
cValStroke.Thickness = 1.5
cValStroke.Parent = coinsValLbl

-- Toast flotante al ganar monedas
local gainToast = Instance.new("TextLabel")
gainToast.Name = "CoinGainToast"
gainToast.Position = UDim2.new(0, 166, 0.34, 2)
gainToast.Size = UDim2.new(0, 240, 0, 24)
gainToast.BackgroundTransparency = 1
gainToast.TextXAlignment = Enum.TextXAlignment.Left
gainToast.Font = Enum.Font.GothamBlack
gainToast.TextSize = 13
gainToast.TextColor3 = Color3.fromRGB(255, 225, 110)
gainToast.TextStrokeTransparency = 0.25
gainToast.TextTransparency = 1
gainToast.Text = ""
gainToast.Parent = gui

-- Helper para botones laterales modernos con micro-interacción (+4px derecha y brillo dorado al hover)
local function createMenuRailButton(order: number, name: string, label: string, keyText: string, panelKey: string): (TextButton, TextLabel)
	local holder = Instance.new("Frame")
	holder.Name = name .. "_Holder"
	holder.LayoutOrder = order
	holder.Size = UDim2.new(0, 144, 0, 42)
	holder.BackgroundTransparency = 1
	holder.Parent = leftRail

	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = UDim2.new(0, 138, 0, 42)
	btn.Position = UDim2.new(0, 0, 0, 0)
	btn.BackgroundColor3 = Color3.fromRGB(18, 18, 26)
	btn.BackgroundTransparency = 0.2
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.Parent = holder
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
	local stroke = addGoldStroke(btn, 1.3, 0.32)

	local txt = Instance.new("TextLabel")
	txt.Size = UDim2.new(1, -40, 1, 0)
	txt.Position = UDim2.new(0, 12, 0, 0)
	txt.BackgroundTransparency = 1
	txt.TextXAlignment = Enum.TextXAlignment.Left
	txt.Font = Enum.Font.GothamBold
	txt.TextSize = 13
	txt.TextColor3 = Color3.fromRGB(242, 236, 222)
	txt.Text = label
	txt.Parent = btn

	local keyBadge = Instance.new("TextLabel")
	keyBadge.Size = UDim2.new(0, 22, 0, 20)
	keyBadge.Position = UDim2.new(1, -28, 0.5, -10)
	keyBadge.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
	keyBadge.BackgroundTransparency = 0.2
	keyBadge.Font = Enum.Font.GothamBlack
	keyBadge.TextSize = 11
	keyBadge.TextColor3 = Color3.fromRGB(235, 198, 92)
	keyBadge.Text = keyText
	keyBadge.Parent = btn
	Instance.new("UICorner", keyBadge).CornerRadius = UDim.new(0, 5)
	local kStroke = Instance.new("UIStroke")
	kStroke.Color = Color3.fromRGB(160, 128, 52)
	kStroke.Thickness = 1
	kStroke.Parent = keyBadge

	btn.MouseEnter:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.new(0, 4, 0, 0),
			BackgroundTransparency = 0.08,
		}):Play()
		TweenService:Create(stroke, TweenInfo.new(0.15), { Transparency = 0, Thickness = 2.0 }):Play()
	end)
	btn.MouseLeave:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.new(0, 0, 0, 0),
			BackgroundTransparency = 0.2,
		}):Play()
		TweenService:Create(stroke, TweenInfo.new(0.15), { Transparency = 0.32, Thickness = 1.3 }):Play()
	end)
	btn.MouseButton1Down:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.08), { BackgroundColor3 = Color3.fromRGB(34, 30, 42) }):Play()
	end)
	btn.MouseButton1Up:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundColor3 = Color3.fromRGB(18, 18, 26) }):Play()
	end)
	btn.MouseButton1Click:Connect(function()
		local cur = tostring(player:GetAttribute("ActiveMenuPanel") or "")
		player:SetAttribute("ActiveMenuPanel", if cur == panelKey then "" else panelKey)
	end)

	return btn, txt
end

local charRailBtn, charBtnLabel = createMenuRailButton(2, "CharacterRailBtn", "Personaje", "C", "Character")
createMenuRailButton(3, "InventoryRailBtn", "Inventario", "B", "Inventory")
createMenuRailButton(4, "ArmorRailBtn", "Armaduras", "K", "Armors")

-- 3 Botones promocionales temáticos dark-fantasy colonial/dorado: TIENDA ROBUX, MISIONES (con badge rojo), CÓDIGOS
local function createPromoRailButton(order: number, name: string, label: string, tagText: string?, borderCol: Color3, bgCol: Color3, onClick: () -> ()): (TextButton, UIStroke)
	local holder = Instance.new("Frame")
	holder.Name = name .. "Holder"
	holder.LayoutOrder = order
	holder.Size = UDim2.new(0, 148, 0, 36)
	holder.BackgroundTransparency = 1
	holder.Parent = leftRail

	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = UDim2.new(1, 0, 1, 0)
	btn.BackgroundColor3 = bgCol
	btn.BackgroundTransparency = 0.12
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.Parent = holder
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 7)

	local st = Instance.new("UIStroke")
	st.Color = borderCol
	st.Thickness = 1.6
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = btn

	local txt = Instance.new("TextLabel")
	txt.Size = UDim2.new(1, -14, 1, 0)
	txt.Position = UDim2.new(0, 10, 0, 0)
	txt.BackgroundTransparency = 1
	txt.TextXAlignment = Enum.TextXAlignment.Left
	txt.Font = Enum.Font.FredokaOne
	txt.TextSize = 13
	txt.TextColor3 = Color3.fromRGB(255, 242, 206)
	txt.Text = label
	txt.Parent = btn
	local tSt = Instance.new("UIStroke")
	tSt.Color = Color3.fromRGB(10, 10, 14)
	tSt.Thickness = 1.4
	tSt.Parent = txt

	if tagText and tagText ~= "" then
		local pill = Instance.new("TextLabel")
		pill.AnchorPoint = Vector2.new(1, 0.5)
		pill.Position = UDim2.new(1, -6, 0.5, 0)
		pill.Size = UDim2.new(0, 48, 0, 16)
		pill.BackgroundColor3 = Color3.fromRGB(196, 36, 46)
		pill.BorderSizePixel = 0
		pill.Font = Enum.Font.GothamBlack
		pill.TextSize = 8
		pill.TextColor3 = Color3.fromRGB(255, 244, 212)
		pill.Text = tagText
		pill.Parent = btn
		Instance.new("UICorner", pill).CornerRadius = UDim.new(0, 4)
	end

	btn.MouseButton1Click:Connect(onClick)
	return btn, st
end

local robuxRailBtn, robuxStroke = createPromoRailButton(
	5,
	"RobuxShopRailBtn",
	"TIENDA R$",
	"OFERTAS",
	Color3.fromRGB(245, 192, 56),
	Color3.fromRGB(48, 16, 24),
	function()
		local cur = tostring(player:GetAttribute("ActiveMenuPanel") or "")
		player:SetAttribute("ActiveMenuPanel", if cur == "RobuxShop" then "" else "RobuxShop")
	end
)

local missionsRailBtn = createPromoRailButton(
	6,
	"MissionsRailBtn",
	"MISIONES",
	nil,
	Color3.fromRGB(218, 170, 56),
	Color3.fromRGB(24, 22, 34),
	function()
		Remotes.Get("MissionBoardAction"):FireServer({ Action = "OpenFromHUD" })
	end
)

local missionsBadge = Instance.new("Frame")
missionsBadge.Name = "MissionsNotifBadge"
missionsBadge.AnchorPoint = Vector2.new(0.5, 0.5)
missionsBadge.Position = UDim2.new(1, -4, 0, 4)
missionsBadge.Size = UDim2.new(0, 22, 0, 22)
missionsBadge.BackgroundColor3 = Color3.fromRGB(235, 42, 52)
missionsBadge.BorderSizePixel = 0
missionsBadge.Visible = false
missionsBadge.ZIndex = 8
missionsBadge.Parent = missionsRailBtn
Instance.new("UICorner", missionsBadge).CornerRadius = UDim.new(1, 0)
local mbSt = Instance.new("UIStroke")
mbSt.Color = Color3.fromRGB(10, 10, 14)
mbSt.Thickness = 2
mbSt.Parent = missionsBadge
local mbLbl = Instance.new("TextLabel")
mbLbl.Size = UDim2.new(1, 0, 1, 0)
mbLbl.BackgroundTransparency = 1
mbLbl.Font = Enum.Font.FredokaOne
mbLbl.TextSize = 11
mbLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
mbLbl.Text = "0"
mbLbl.ZIndex = 9
mbLbl.Parent = missionsBadge

local function syncMissionsBadge()
	local n = math.max(0, math.floor(tonumber(player:GetAttribute("MissionsBadgeCount")) or 0))
	missionsBadge.Visible = (n > 0)
	mbLbl.Text = tostring(n)
end
player:GetAttributeChangedSignal("MissionsBadgeCount"):Connect(syncMissionsBadge)
syncMissionsBadge()

createPromoRailButton(
	7,
	"PromoCodesRailBtn",
	"CÓDIGOS",
	nil,
	Color3.fromRGB(152, 128, 214),
	Color3.fromRGB(24, 20, 36),
	function()
		local cur = tostring(player:GetAttribute("ActiveMenuPanel") or "")
		player:SetAttribute("ActiveMenuPanel", if cur == "PromoCodes" then "" else "PromoCodes")
	end
)

-- Pulso dorado sutil en TIENDA R$
task.spawn(function()
	while robuxStroke.Parent do
		TweenService:Create(robuxStroke, TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Thickness = 2.4 }):Play()
		task.wait(1.1)
		TweenService:Create(robuxStroke, TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Thickness = 1.4 }):Play()
		task.wait(1.1)
	end
end)

-- Globo rojo de notificación estilo Blox Fruits (solo visible cuando PuntosDisponibles > 0)
local statNotifBadge = Instance.new("Frame")
statNotifBadge.Name = "StatPointsNotifBadge"
statNotifBadge.AnchorPoint = Vector2.new(0.5, 0.5)
statNotifBadge.Position = UDim2.new(1, -2, 0, 2)
statNotifBadge.Size = UDim2.new(0, 22, 0, 22)
statNotifBadge.BackgroundColor3 = Color3.fromRGB(239, 48, 56)
statNotifBadge.BorderSizePixel = 0
statNotifBadge.Visible = false
statNotifBadge.ZIndex = 8
statNotifBadge.Parent = charRailBtn
Instance.new("UICorner", statNotifBadge).CornerRadius = UDim.new(1, 0)
local snStroke = Instance.new("UIStroke")
snStroke.Color = Color3.fromRGB(10, 10, 14)
snStroke.Thickness = 2
snStroke.Parent = statNotifBadge

local statNotifLbl = Instance.new("TextLabel")
statNotifLbl.Size = UDim2.new(1, 0, 1, 0)
statNotifLbl.BackgroundTransparency = 1
statNotifLbl.Font = Enum.Font.FredokaOne
statNotifLbl.TextSize = 12
statNotifLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
statNotifLbl.Text = "0"
statNotifLbl.ZIndex = 9
statNotifLbl.Parent = statNotifBadge
local snTxtStroke = Instance.new("UIStroke")
snTxtStroke.Color = Color3.fromRGB(10, 10, 14)
snTxtStroke.Thickness = 1.4
snTxtStroke.Parent = statNotifLbl

-- ============================================================================
-- 3. DOCK INFERIOR UNIFICADO — ARMAS PERSONALIZADAS + SEPARADOR + HABILIDADES (Q/E/R)
-- ============================================================================
local bottomDock = Instance.new("Frame")
bottomDock.Name = "UnifiedBottomDock"
bottomDock.AnchorPoint = Vector2.new(0.5, 1)
bottomDock.Position = UDim2.new(0.5, 0, 1, -16)
bottomDock.Size = UDim2.new(0, 0, 0, 68)
bottomDock.AutomaticSize = Enum.AutomaticSize.X
bottomDock.BackgroundTransparency = 1
bottomDock.Parent = gui

local dockRow = Instance.new("UIListLayout")
dockRow.FillDirection = Enum.FillDirection.Horizontal
dockRow.VerticalAlignment = Enum.VerticalAlignment.Bottom
dockRow.HorizontalAlignment = Enum.HorizontalAlignment.Center
dockRow.SortOrder = Enum.SortOrder.LayoutOrder
dockRow.Padding = UDim.new(0, 10)
dockRow.Parent = bottomDock

-- Grupo Izquierdo: Slots de Armas Personalizados (reemplaza por completo la mochila nativa)
local weaponSlotsFrame = Instance.new("Frame")
weaponSlotsFrame.Name = "CustomWeaponHotbar"
weaponSlotsFrame.LayoutOrder = 1
weaponSlotsFrame.Size = UDim2.new(0, 0, 0, 66)
weaponSlotsFrame.AutomaticSize = Enum.AutomaticSize.X
weaponSlotsFrame.BackgroundTransparency = 1
weaponSlotsFrame.Parent = bottomDock

local wLayout = Instance.new("UIListLayout")
wLayout.FillDirection = Enum.FillDirection.Horizontal
wLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
wLayout.SortOrder = Enum.SortOrder.LayoutOrder
wLayout.Padding = UDim.new(0, 8)
wLayout.Parent = weaponSlotsFrame

-- Separador ornamental dorado delgado (2x38 px) — Oculto si hay 0 habilidades desbloqueadas
local sepHolder = Instance.new("Frame")
sepHolder.Name = "OrnamentalDivider"
sepHolder.LayoutOrder = 2
sepHolder.Size = UDim2.new(0, 8, 0, 58)
sepHolder.BackgroundTransparency = 1
sepHolder.Visible = false
sepHolder.Parent = bottomDock

local sepLine = Instance.new("Frame")
sepLine.AnchorPoint = Vector2.new(0.5, 0.5)
sepLine.Position = UDim2.new(0.5, 0, 0.5, 0)
sepLine.Size = UDim2.new(0, 2, 0, 38)
sepLine.BackgroundColor3 = Color3.fromRGB(212, 175, 55)
sepLine.BackgroundTransparency = 0.4
sepLine.BorderSizePixel = 0
sepLine.Parent = sepHolder

-- Grupo Derecho: Cartas de Habilidades (Q Cóndor, E Sísmico, R Volcán — Visibles SOLO al comprar Nvl >= 1)
local skillsFrame = Instance.new("Frame")
skillsFrame.Name = "SkillCardsGroup"
skillsFrame.LayoutOrder = 3
skillsFrame.Size = UDim2.new(0, 0, 0, 62)
skillsFrame.AutomaticSize = Enum.AutomaticSize.X
skillsFrame.BackgroundTransparency = 1
skillsFrame.Visible = false
skillsFrame.Parent = bottomDock

local sLayout = Instance.new("UIListLayout")
sLayout.FillDirection = Enum.FillDirection.Horizontal
sLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
sLayout.SortOrder = Enum.SortOrder.LayoutOrder
sLayout.Padding = UDim.new(0, 8)
sLayout.Parent = skillsFrame

type SkillCardUI = {
	Card: TextButton,
	Scale: UIScale,
	Stroke: UIStroke,
	NameLbl: TextLabel,
	ReqBadge: TextLabel,
	CdFill: Frame,
	CdText: TextLabel,
	WasOnCooldown: boolean,
}

local skillCards: { [string]: SkillCardUI } = {}
local skillDefs = {
	{ Key = "Q", Title = "Cóndor", Order = 1 },
	{ Key = "E", Title = "Sísmico", Order = 2 },
	{ Key = "R", Title = "Volcán", Order = 3 },
}

for _, sd in ipairs(skillDefs) do
	local card = Instance.new("TextButton")
	card.Name = "SkillCard_" .. sd.Key
	card.LayoutOrder = sd.Order
	card.Size = UDim2.new(0, 58, 0, 58)
	card.BackgroundColor3 = Color3.fromRGB(20, 21, 29)
	card.BackgroundTransparency = 0.14
	card.BorderSizePixel = 0
	card.AutoButtonColor = false
	card.ClipsDescendants = true
	card.Visible = false -- Oculta completamente en Nivel 0
	card.Text = ""
	card.Parent = skillsFrame
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)

	local cScale = Instance.new("UIScale")
	cScale.Scale = 1
	cScale.Parent = card

	local cGrad = Instance.new("UIGradient")
	cGrad.Color = ColorSequence.new(Color3.fromRGB(34, 34, 46), Color3.fromRGB(16, 16, 22))
	cGrad.Rotation = 90
	cGrad.Parent = card

	local cStroke = addGoldStroke(card, 1.5, 0.14)

	-- Píldora limpia de tecla en esquina superior izquierda
	local keyPill = Instance.new("TextLabel")
	keyPill.Size = UDim2.new(0, 18, 0, 16)
	keyPill.Position = UDim2.new(0, 4, 0, 4)
	keyPill.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
	keyPill.BackgroundTransparency = 0.15
	keyPill.Font = Enum.Font.GothamBlack
	keyPill.TextSize = 10
	keyPill.TextColor3 = Color3.fromRGB(235, 198, 88)
	keyPill.Text = sd.Key
	keyPill.ZIndex = 4
	keyPill.Parent = card
	Instance.new("UICorner", keyPill).CornerRadius = UDim.new(0, 4)

	-- Indicador sutil del nivel actual en esquina superior derecha (ej. "Nvl 1")
	local reqBadge = Instance.new("TextLabel")
	reqBadge.Name = "ReqBadge"
	reqBadge.Size = UDim2.new(0, 32, 0, 14)
	reqBadge.Position = UDim2.new(1, -35, 0, 5)
	reqBadge.BackgroundTransparency = 1
	reqBadge.TextXAlignment = Enum.TextXAlignment.Right
	reqBadge.Font = Enum.Font.GothamBold
	reqBadge.TextSize = 9
	reqBadge.TextColor3 = Color3.fromRGB(240, 202, 88)
	reqBadge.Text = "Nvl 1"
	reqBadge.ZIndex = 4
	reqBadge.Parent = card

	-- Nombre de habilidad siempre legible en la parte inferior
	local nm = Instance.new("TextLabel")
	nm.Size = UDim2.new(1, -4, 0, 16)
	nm.Position = UDim2.new(0, 2, 1, -18)
	nm.BackgroundTransparency = 1
	nm.Font = Enum.Font.GothamBold
	nm.TextSize = 11
	nm.TextColor3 = Color3.fromRGB(244, 238, 224)
	nm.Text = sd.Title
	nm.ZIndex = 4
	nm.Parent = card

	-- Overlay de cooldown que baja verticalmente + segundos centrados
	local cdFill = Instance.new("Frame")
	cdFill.Name = "CooldownSweep"
	cdFill.AnchorPoint = Vector2.new(0, 1)
	cdFill.Position = UDim2.new(0, 0, 1, 0)
	cdFill.Size = UDim2.new(1, 0, 0, 0)
	cdFill.BackgroundColor3 = Color3.fromRGB(8, 8, 12)
	cdFill.BackgroundTransparency = 0.25
	cdFill.BorderSizePixel = 0
	cdFill.Visible = false
	cdFill.ZIndex = 5
	cdFill.Parent = card

	local cdText = Instance.new("TextLabel")
	cdText.Size = UDim2.new(1, 0, 1, 0)
	cdText.BackgroundTransparency = 1
	cdText.Font = Enum.Font.GothamBlack
	cdText.TextSize = 15
	cdText.TextColor3 = Color3.fromRGB(255, 224, 118)
	cdText.TextStrokeTransparency = 0.25
	cdText.Text = ""
	cdText.Visible = false
	cdText.ZIndex = 6
	cdText.Parent = card

	card.MouseButton1Click:Connect(function()
		CombatController.CastSkill(sd.Key :: "Q" | "E" | "R")
	end)

	skillCards[sd.Key] = {
		Card = card,
		Scale = cScale,
		Stroke = cStroke,
		NameLbl = nm,
		ReqBadge = reqBadge,
		CdFill = cdFill,
		CdText = cdText,
		WasOnCooldown = false,
	}
end

-- Lógica reactiva de la Hotbar Personalizada (Armas + Pociones APILADAS por tipo con contador xN e ícono de frasco)
type HotbarStack = {
	Key: string,
	Tools: { Tool },
	IsSword: boolean,
	PotionKind: ("Heal" | "Fury")?,
	ShortLabel: string,
}

local hotbarStacks: { HotbarStack } = {}
local hotbarSlotUI: { { Holder: Frame, Btn: TextButton, Stroke: UIStroke, Stack: HotbarStack } } = {}

local function getToolDisplayShort(tool: Tool): string
	if tool.Name == Config.Sword.ToolName then
		local wId = tostring(player:GetAttribute("EquippedWeapon") or tool:GetAttribute("WeaponId") or "EstoqueColonial")
		local def = WeaponConfig.WEAPONS[wId]
		if def then
			if wId == "EstoqueColonial" then return "Estoque"
			elseif wId == "FiloEspinasCarmesi" then return "Espinas"
			elseif wId == "EspadaCondorCarmesi" then return "Cóndor"
			elseif wId == "AceroCatacumbas" then return "Catac."
			elseif wId == "MacanaSolCaido" then return "Macana"
			elseif wId == "EspadonInquisidorAndino" then return "Espadón"
			elseif wId == "TumiSacrificio" then return "Tumi"
			elseif wId == "FiloPactoCantuna" then return "Cantuña"
			elseif wId == "EspadaFlamigeraSanMiguel" then return "S. Miguel"
			elseif wId == "LanzaVirgenApocaliptica" then return "Lanza"
			end
			return def.DisplayName
		end
		return "Espada"
	end
	local low = string.lower(tool.Name)
	if string.find(low, "curaci", 1, true) then
		return "Curación"
	elseif string.find(low, "furia", 1, true) then
		return "Furia"
	end
	return string.sub(tool.Name, 1, 9)
end

local function toggleEquipStack(stack: HotbarStack)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hum or hum.Health <= 0 then
		return
	end
	-- Si alguna herramienta de este grupo ya está equipada, desequiparla
	for _, t in ipairs(stack.Tools) do
		if t.Parent == char then
			hum:UnequipTools()
			return
		end
	end
	-- Si no, equipar la primera disponible del Backpack
	local bp = player:FindFirstChildOfClass("Backpack")
	for _, t in ipairs(stack.Tools) do
		if t.Parent == bp then
			hum:EquipTool(t)
			return
		end
	end
end

local function updateHotbarHighlights()
	local char = player.Character
	for _, entry in ipairs(hotbarSlotUI) do
		local isEq = false
		if char then
			for _, t in ipairs(entry.Stack.Tools) do
				if t.Parent == char then
					isEq = true
					break
				end
			end
		end
		TweenService:Create(entry.Btn, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Position = if isEq then UDim2.new(0, 0, 0, -6) else UDim2.new(0, 0, 0, 0),
			BackgroundTransparency = if isEq then 0.08 else 0.25,
		}):Play()
		TweenService:Create(entry.Stroke, TweenInfo.new(0.15), {
			Thickness = if isEq then 2.5 else 1.2,
			Transparency = if isEq then 0 else 0.45,
		}):Play()
	end
end

-- Ícono limpio de frasco de poción para el dock inferior (reemplaza el punto rojo)
local function buildPotionVialIcon(parent: Instance, liquidColor: Color3)
	local icon = Instance.new("Frame")
	icon.Name = "PotionVialIcon"
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.new(0.5, 0, 0.43, 0)
	icon.Size = UDim2.new(0, 22, 0, 24)
	icon.BackgroundTransparency = 1
	icon.Parent = parent

	local cork = Instance.new("Frame")
	cork.AnchorPoint = Vector2.new(0.5, 0)
	cork.Position = UDim2.new(0.5, 0, 0, 1)
	cork.Size = UDim2.new(0, 6, 0, 4)
	cork.BackgroundColor3 = Color3.fromRGB(162, 108, 56)
	cork.BorderSizePixel = 0
	cork.Parent = icon
	Instance.new("UICorner", cork).CornerRadius = UDim.new(0, 2)

	local neck = Instance.new("Frame")
	neck.AnchorPoint = Vector2.new(0.5, 0)
	neck.Position = UDim2.new(0.5, 0, 0, 4)
	neck.Size = UDim2.new(0, 8, 0, 5)
	neck.BackgroundColor3 = Color3.fromRGB(195, 220, 240)
	neck.BackgroundTransparency = 0.25
	neck.BorderSizePixel = 0
	neck.Parent = icon
	Instance.new("UICorner", neck).CornerRadius = UDim.new(0, 2)

	local bulb = Instance.new("Frame")
	bulb.AnchorPoint = Vector2.new(0.5, 0)
	bulb.Position = UDim2.new(0.5, 0, 0, 8)
	bulb.Size = UDim2.new(0, 16, 0, 15)
	bulb.BackgroundColor3 = Color3.fromRGB(36, 40, 52)
	bulb.BorderSizePixel = 0
	bulb.ClipsDescendants = true
	bulb.Parent = icon
	Instance.new("UICorner", bulb).CornerRadius = UDim.new(1, 0)
	local bSt = Instance.new("UIStroke")
	bSt.Color = Color3.fromRGB(220, 232, 246)
	bSt.Thickness = 1.2
	bSt.Parent = bulb

	local liq = Instance.new("Frame")
	liq.AnchorPoint = Vector2.new(0.5, 1)
	liq.Position = UDim2.new(0.5, 0, 1, -1)
	liq.Size = UDim2.new(1, -2, 0.72, 0)
	liq.BackgroundColor3 = liquidColor
	liq.BorderSizePixel = 0
	liq.Parent = bulb
	Instance.new("UICorner", liq).CornerRadius = UDim.new(1, 0)

	local shine = Instance.new("Frame")
	shine.Position = UDim2.new(0, 3, 0, 3)
	shine.Size = UDim2.new(0, 3, 0, 6)
	shine.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	shine.BackgroundTransparency = 0.45
	shine.BorderSizePixel = 0
	shine.Parent = bulb
	Instance.new("UICorner", shine).CornerRadius = UDim.new(1, 0)
end

local function rebuildWeaponHotbar()
	for _, child in ipairs(weaponSlotsFrame:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	table.clear(hotbarStacks)
	table.clear(hotbarSlotUI)

	local char = player.Character
	local backpack = player:FindFirstChildOfClass("Backpack")
	local seen: { [Tool]: boolean } = {}
	local rawTools: { Tool } = {}

	local function collect(container: Instance?)
		if not container then return end
		for _, c in ipairs(container:GetChildren()) do
			if c:IsA("Tool") and not seen[c] then
				seen[c] = true
				table.insert(rawTools, c)
			end
		end
	end
	collect(char)
	collect(backpack)

	-- Agrupar pociones iguales en un solo slot apilado (Curación xN, Furia xN)
	local byKey: { [string]: HotbarStack } = {}
	for _, tool in ipairs(rawTools) do
		local isSword = (tool.Name == Config.Sword.ToolName)
		local low = string.lower(tool.Name)
		local key: string
		local pKind: ("Heal" | "Fury")? = nil
		if isSword then
			key = "__SWORD__"
		elseif string.find(low, "curaci", 1, true) then
			key = "__POTION_HEAL__"
			pKind = "Heal"
		elseif string.find(low, "furia", 1, true) then
			key = "__POTION_FURY__"
			pKind = "Fury"
		else
			key = "TOOL_" .. tool.Name
		end

		local stack = byKey[key]
		if not stack then
			stack = {
				Key = key,
				Tools = { tool },
				IsSword = isSword,
				PotionKind = pKind,
				ShortLabel = getToolDisplayShort(tool),
			}
			byKey[key] = stack
			table.insert(hotbarStacks, stack)
		else
			table.insert(stack.Tools, tool)
		end
	end

	-- Orden fijo: [1] Espada, [2] Curación, [3] Furia, resto alfabético
	local function stackOrder(s: HotbarStack): number
		if s.IsSword then return 1
		elseif s.PotionKind == "Heal" then return 2
		elseif s.PotionKind == "Fury" then return 3
		end
		return 10
	end
	table.sort(hotbarStacks, function(a, b)
		local oa, ob = stackOrder(a), stackOrder(b)
		if oa ~= ob then return oa < ob end
		return a.ShortLabel < b.ShortLabel
	end)

	for idx, stack in ipairs(hotbarStacks) do
		if idx > 9 then break end
		local holder = Instance.new("Frame")
		holder.Name = "WeaponSlotHolder_" .. idx
		holder.LayoutOrder = idx
		holder.Size = UDim2.new(0, 58, 0, 58)
		holder.BackgroundTransparency = 1
		holder.Parent = weaponSlotsFrame

		local btn = Instance.new("TextButton")
		btn.Name = "WeaponSlot_" .. idx
		btn.Size = UDim2.new(0, 58, 0, 58)
		btn.Position = UDim2.new(0, 0, 0, 0)
		btn.BackgroundColor3 = Color3.fromRGB(16, 17, 24)
		btn.BackgroundTransparency = 0.25
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Text = ""
		btn.Parent = holder
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)

		local stroke = addGoldStroke(btn, 1.2, 0.45)

		local numPill = Instance.new("TextLabel")
		numPill.Size = UDim2.new(0, 16, 0, 15)
		numPill.Position = UDim2.new(0, 4, 0, 4)
		numPill.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
		numPill.BackgroundTransparency = 0.2
		numPill.Font = Enum.Font.GothamBlack
		numPill.TextSize = 10
		numPill.TextColor3 = Color3.fromRGB(235, 198, 88)
		numPill.Text = tostring(idx)
		numPill.ZIndex = 4
		numPill.Parent = btn
		Instance.new("UICorner", numPill).CornerRadius = UDim.new(0, 4)

		if stack.PotionKind then
			local vCol = if stack.PotionKind == "Heal" then Color3.fromRGB(235, 42, 56) else Color3.fromRGB(245, 148, 28)
			buildPotionVialIcon(btn, vCol)
		else
			local accentBar = Instance.new("Frame")
			accentBar.AnchorPoint = Vector2.new(0.5, 0.5)
			accentBar.Position = UDim2.new(0.5, 0, 0.43, 0)
			accentBar.Size = UDim2.new(0, 4, 0, 19)
			accentBar.Rotation = 38
			accentBar.BackgroundColor3 = WeaponConfig.Get(tostring(player:GetAttribute("EquippedWeapon") or "EstoqueColonial")).Trail.ColorA
			accentBar.BorderSizePixel = 0
			accentBar.Parent = btn
			Instance.new("UICorner", accentBar).CornerRadius = UDim.new(0, 2)
		end

		-- Contador de pila xN arriba a la derecha cuando hay 2+ pociones
		local count = #stack.Tools
		if not stack.IsSword and count >= 1 then
			local qtyBadge = Instance.new("TextLabel")
			qtyBadge.Name = "StackCountBadge"
			qtyBadge.AnchorPoint = Vector2.new(1, 0)
			qtyBadge.Size = UDim2.new(0, 22, 0, 15)
			qtyBadge.Position = UDim2.new(1, -3, 0, 4)
			qtyBadge.BackgroundColor3 = Color3.fromRGB(18, 16, 26)
			qtyBadge.BackgroundTransparency = 0.12
			qtyBadge.Font = Enum.Font.FredokaOne
			qtyBadge.TextSize = 10
			qtyBadge.TextColor3 = Color3.fromRGB(255, 226, 112)
			qtyBadge.Text = "x" .. tostring(count)
			qtyBadge.ZIndex = 5
			qtyBadge.Parent = btn
			Instance.new("UICorner", qtyBadge).CornerRadius = UDim.new(0, 4)
		end

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -4, 0, 15)
		lbl.Position = UDim2.new(0, 2, 1, -17)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = 10
		lbl.TextColor3 = Color3.fromRGB(240, 234, 222)
		lbl.TextTruncate = Enum.TextTruncate.AtEnd
		lbl.Text = if (not stack.IsSword and count > 1) then (stack.ShortLabel .. " x" .. tostring(count)) else stack.ShortLabel
		lbl.Parent = btn

		btn.MouseButton1Click:Connect(function()
			toggleEquipStack(stack)
		end)

		table.insert(hotbarSlotUI, { Holder = holder, Btn = btn, Stroke = stroke, Stack = stack })
	end
	updateHotbarHighlights()
end

-- Ocultar el dock inferior cuando hay una tienda, diálogo o menú abierto (para que 1 Estoque nunca se encime)
local function syncBottomDockVisibility()
	local hideAttr = player:GetAttribute("HideBottomDock") == true
	local activeMenu = tostring(player:GetAttribute("ActiveMenuPanel") or "")
	bottomDock.Visible = not hideAttr and (activeMenu == "")
end
player:GetAttributeChangedSignal("HideBottomDock"):Connect(syncBottomDockVisibility)
player:GetAttributeChangedSignal("ActiveMenuPanel"):Connect(syncBottomDockVisibility)
syncBottomDockVisibility()

local function bindToolContainers(char: Model)
	char.ChildAdded:Connect(function(c)
		if c:IsA("Tool") then
			task.defer(rebuildWeaponHotbar)
		end
	end)
	char.ChildRemoved:Connect(function(c)
		if c:IsA("Tool") then
			task.defer(rebuildWeaponHotbar)
		end
	end)
	local bp = player:FindFirstChildOfClass("Backpack")
	if bp then
		bp.ChildAdded:Connect(function(c)
			if c:IsA("Tool") then task.defer(rebuildWeaponHotbar) end
		end)
		bp.ChildRemoved:Connect(function(c)
			if c:IsA("Tool") then task.defer(rebuildWeaponHotbar) end
		end)
	end
	task.defer(rebuildWeaponHotbar)
end

player:GetAttributeChangedSignal("EquippedWeapon"):Connect(function()
	task.defer(rebuildWeaponHotbar)
end)

-- ============================================================================
-- 4. ESQUINA INFERIOR DERECHA — [H] CONTROLES (TARJETA FLOTANTE) + MÚSICA
-- ============================================================================
local utilBar = Instance.new("Frame")
utilBar.Name = "BottomRightUtilities"
utilBar.AnchorPoint = Vector2.new(1, 1)
utilBar.Position = UDim2.new(1, -18, 1, -16)
utilBar.Size = UDim2.new(0, 0, 0, 32)
utilBar.AutomaticSize = Enum.AutomaticSize.X
utilBar.BackgroundTransparency = 1
utilBar.Parent = gui

local utilLayout = Instance.new("UIListLayout")
utilLayout.FillDirection = Enum.FillDirection.Horizontal
utilLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
utilLayout.SortOrder = Enum.SortOrder.LayoutOrder
utilLayout.Padding = UDim.new(0, 8)
utilLayout.Parent = utilBar

local function makeUtilityBtn(order: number, name: string, text: string, width: number): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.LayoutOrder = order
	b.Size = UDim2.new(0, width, 0, 32)
	b.BackgroundColor3 = Color3.fromRGB(16, 16, 24)
	b.BackgroundTransparency = 0.22
	b.BorderSizePixel = 0
	b.Font = Enum.Font.GothamBold
	b.TextSize = 11
	b.TextColor3 = Color3.fromRGB(238, 214, 152)
	b.Text = text
	b.Parent = utilBar
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 7)
	addGoldStroke(b, 1.1, 0.35)
	return b
end

local controlsBtn = makeUtilityBtn(1, "ControlsHelpBtn", "[H] Controles", 104)
local musicBtn = makeUtilityBtn(2, "MusicVolBtn", SoundController.GetMusicLabel(), 106)
musicBtn.MouseButton1Click:Connect(function()
	musicBtn.Text = SoundController.CycleMusicVolume()
end)

-- Tarjeta flotante de Controles en CazadoresModals (DisplayOrder = 10)
local controlsCard = Instance.new("Frame")
controlsCard.Name = "ControlsHelpCard"
controlsCard.AnchorPoint = Vector2.new(1, 1)
controlsCard.Position = UDim2.new(1, -18, 1, -56)
controlsCard.Size = UDim2.new(0, 268, 0, 174)
controlsCard.BackgroundColor3 = Color3.fromRGB(14, 15, 20)
controlsCard.BackgroundTransparency = 0.10
controlsCard.Visible = false -- Inicia siempre cerrado; se alterna con [H] o clic
controlsCard.Parent = modalsGui
Instance.new("UICorner", controlsCard).CornerRadius = UDim.new(0, 10)
addGoldStroke(controlsCard, 1.4, 0.2)

local cHeader = Instance.new("TextLabel")
cHeader.Size = UDim2.new(1, -20, 0, 24)
cHeader.Position = UDim2.new(0, 12, 0, 8)
cHeader.BackgroundTransparency = 1
cHeader.TextXAlignment = Enum.TextXAlignment.Left
cHeader.Font = Enum.Font.GothamBlack
cHeader.TextSize = 12
cHeader.TextColor3 = Color3.fromRGB(236, 200, 102)
cHeader.Text = "CONTROLES DEL CAZADOR  [H]"
cHeader.Parent = controlsCard

local cList = Instance.new("TextLabel")
cList.Size = UDim2.new(1, -24, 1, -40)
cList.Position = UDim2.new(0, 12, 0, 34)
cList.BackgroundTransparency = 1
cList.TextXAlignment = Enum.TextXAlignment.Left
cList.TextYAlignment = Enum.TextYAlignment.Top
cList.Font = Enum.Font.GothamMedium
cList.TextSize = 12
cList.LineHeight = 1.32
cList.TextColor3 = Color3.fromRGB(230, 226, 218)
cList.Text = "Clic Izq  —  Combo de 4 golpes\nF / Clic Der  —  Bloquear / Parry\nShift  —  Correr (Mantener) / Esquivar (Tap)\n1 – 3  —  Equipar Armas y Pociones\nQ / E / R  —  Habilidades Especiales\nC  —  Personaje y Estadísticas\nB  —  Inventario y Equipamiento"
cList.Parent = controlsCard

local function toggleControlsCard()
	controlsCard.Visible = not controlsCard.Visible
end
controlsBtn.MouseButton1Click:Connect(toggleControlsCard)

-- Atajos de teclado: 1-9 (Hotbar personalizada) y H (Controles)
local DIGIT_KEYS: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.Eight] = 8,
	[Enum.KeyCode.Nine] = 9,
}

UserInputService.InputBegan:Connect(function(input: InputObject)
	if UserInputService:GetFocusedTextBox() then
		return
	end
	if input.KeyCode == Enum.KeyCode.H then
		toggleControlsCard()
		return
	end
	local slotIdx = DIGIT_KEYS[input.KeyCode]
	if slotIdx and hotbarStacks[slotIdx] then
		toggleEquipStack(hotbarStacks[slotIdx])
	end
end)

-- ============================================================================
-- 5. ESQUINA SUPERIOR DERECHA — COMBO, MEDIDOR CELESTIAL LIMPIO Y TARJETA DE RECOMPENSA (2.5s)
-- ============================================================================
local comboLabel = Instance.new("TextLabel")
comboLabel.Name = "ComboCounter"
comboLabel.AnchorPoint = Vector2.new(1, 0)
comboLabel.Size = UDim2.new(0, 220, 0, 34)
comboLabel.Position = UDim2.new(1, -20, 0, 58)
comboLabel.BackgroundTransparency = 1
comboLabel.TextXAlignment = Enum.TextXAlignment.Right
comboLabel.Font = Enum.Font.GothamBlack
comboLabel.TextSize = 24
comboLabel.TextColor3 = Color3.fromRGB(255, 235, 190)
comboLabel.TextStrokeTransparency = 0.2
comboLabel.Text = ""
comboLabel.Parent = gui

local celFrame = Instance.new("Frame")
celFrame.Name = "Celestial12Panel"
celFrame.AnchorPoint = Vector2.new(1, 0)
celFrame.Size = UDim2.new(0, 242, 0, 56)
celFrame.Position = UDim2.new(1, -20, 0, 58)
celFrame.BackgroundColor3 = Color3.fromRGB(14, 15, 22)
celFrame.BackgroundTransparency = 0.14
celFrame.Visible = false
celFrame.Parent = gui
Instance.new("UICorner", celFrame).CornerRadius = UDim.new(0, 9)

local celGrad = Instance.new("UIGradient")
celGrad.Color = ColorSequence.new(Color3.fromRGB(26, 24, 38), Color3.fromRGB(12, 12, 20))
celGrad.Rotation = 90
celGrad.Parent = celFrame

local celStroke = Instance.new("UIStroke")
celStroke.Color = Color3.fromRGB(212, 175, 55)
celStroke.Thickness = 1.6
celStroke.Parent = celFrame

-- Emblema geométrico limpio de diamante estelar (reemplaza el carácter Unicode roto "[]")
local celGem = Instance.new("Frame")
celGem.Name = "CelestialGemBadge"
celGem.Position = UDim2.new(0, 12, 0, 10)
celGem.Size = UDim2.new(0, 12, 0, 12)
celGem.Rotation = 45
celGem.BackgroundColor3 = Color3.fromRGB(255, 214, 68)
celGem.BorderSizePixel = 0
celGem.Parent = celFrame
Instance.new("UICorner", celGem).CornerRadius = UDim.new(0, 2)
local celGemStroke = Instance.new("UIStroke")
celGemStroke.Color = Color3.fromRGB(10, 10, 14)
celGemStroke.Thickness = 1.4
celGemStroke.Parent = celGem

local celTitle = Instance.new("TextLabel")
celTitle.Size = UDim2.new(1, -36, 0, 20)
celTitle.Position = UDim2.new(0, 30, 0, 6)
celTitle.BackgroundTransparency = 1
celTitle.TextXAlignment = Enum.TextXAlignment.Left
celTitle.Font = Enum.Font.FredokaOne
celTitle.TextSize = 13
celTitle.TextColor3 = Color3.fromRGB(255, 232, 130)
celTitle.Text = "CELESTIAL: 0 / 12"
celTitle.Parent = celFrame
local celTitleStroke = Instance.new("UIStroke")
celTitleStroke.Color = Color3.fromRGB(10, 10, 14)
celTitleStroke.Thickness = 1.4
celTitleStroke.Parent = celTitle

local celBarBg = Instance.new("Frame")
celBarBg.Size = UDim2.new(1, -18, 0, 12)
celBarBg.Position = UDim2.new(0, 9, 0, 34)
celBarBg.BackgroundColor3 = Color3.fromRGB(22, 20, 32)
celBarBg.BorderSizePixel = 0
celBarBg.Parent = celFrame
Instance.new("UICorner", celBarBg).CornerRadius = UDim.new(0, 4)

local celBarFill = Instance.new("Frame")
celBarFill.Size = UDim2.new(0, 0, 1, 0)
celBarFill.BackgroundColor3 = Color3.fromRGB(255, 205, 65)
celBarFill.BorderSizePixel = 0
celBarFill.Parent = celBarBg
Instance.new("UICorner", celBarFill).CornerRadius = UDim.new(0, 4)

-- Tarjeta discreta y elegante de Recompensa al derrotar enemigo (2.5s a la derecha, estilo Sword Art Eternity)
local rewardCard = Instance.new("Frame")
rewardCard.Name = "EnemyRewardSummaryCard"
rewardCard.AnchorPoint = Vector2.new(1, 0.5)
rewardCard.Position = UDim2.new(1, 280, 0.44, 0)
rewardCard.Size = UDim2.new(0, 238, 0, 0)
rewardCard.AutomaticSize = Enum.AutomaticSize.Y
rewardCard.BackgroundColor3 = Color3.fromRGB(14, 15, 22)
rewardCard.BackgroundTransparency = 0.12
rewardCard.BorderSizePixel = 0
rewardCard.Visible = false
rewardCard.Parent = gui
Instance.new("UICorner", rewardCard).CornerRadius = UDim.new(0, 10)
local rcStroke = addGoldStroke(rewardCard, 1.5, 0.14)

local rcPad = Instance.new("UIPadding")
rcPad.PaddingTop = UDim.new(0, 8)
rcPad.PaddingBottom = UDim.new(0, 8)
rcPad.PaddingLeft = UDim.new(0, 12)
rcPad.PaddingRight = UDim.new(0, 12)
rcPad.Parent = rewardCard

local rcList = Instance.new("UIListLayout")
rcList.FillDirection = Enum.FillDirection.Vertical
rcList.Padding = UDim.new(0, 3)
rcList.Parent = rewardCard

local rcHeader = Instance.new("TextLabel")
rcHeader.LayoutOrder = 1
rcHeader.Size = UDim2.new(1, 0, 0, 18)
rcHeader.BackgroundTransparency = 1
rcHeader.TextXAlignment = Enum.TextXAlignment.Left
rcHeader.Font = Enum.Font.Fondamento
rcHeader.TextSize = 15
rcHeader.TextColor3 = Color3.fromRGB(255, 226, 128)
rcHeader.Text = "ENEMIGO DERROTADO"
rcHeader.Parent = rewardCard

local rcLine1 = Instance.new("TextLabel")
rcLine1.LayoutOrder = 2
rcLine1.Size = UDim2.new(1, 0, 0, 16)
rcLine1.BackgroundTransparency = 1
rcLine1.TextXAlignment = Enum.TextXAlignment.Left
rcLine1.Font = Enum.Font.FredokaOne
rcLine1.TextSize = 12
rcLine1.TextColor3 = Color3.fromRGB(248, 228, 122)
rcLine1.Text = ""
rcLine1.Parent = rewardCard

local rcLine2 = Instance.new("TextLabel")
rcLine2.LayoutOrder = 3
rcLine2.Size = UDim2.new(1, 0, 0, 16)
rcLine2.BackgroundTransparency = 1
rcLine2.TextXAlignment = Enum.TextXAlignment.Left
rcLine2.Font = Enum.Font.FredokaOne
rcLine2.TextSize = 12
rcLine2.TextColor3 = Color3.fromRGB(218, 232, 252)
rcLine2.Text = ""
rcLine2.Visible = false
rcLine2.Parent = rewardCard

local rewardCardToken = 0
Remotes.Get("EnemyRewardCard").OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" then return end
	rewardCardToken += 1
	local myTok = rewardCardToken

	local eName = tostring(payload.EnemyName or "Enemigo")
	local eLvl = tonumber(payload.Level) or 1
	local xp = math.floor(tonumber(payload.XP) or 0)
	local coins = math.floor(tonumber(payload.Coins) or 0)
	local silver = math.floor(tonumber(payload.Silver) or 0)
	local consts = math.floor(tonumber(payload.Constellations) or 0)

	rcHeader.Text = string.format("%s  [Nvl %d]", eName, eLvl)
	rcLine1.Text = string.format("+%d XP   ·   +%d Monedas", xp, coins)

	local matParts: { string } = {}
	if silver > 0 then
		table.insert(matParts, string.format("+%d Plata", silver))
	end
	if consts > 0 then
		table.insert(matParts, string.format("+%d Constelación del Abismo", consts))
	end
	if #matParts > 0 then
		rcLine2.Visible = true
		rcLine2.Text = table.concat(matParts, "   ·   ")
		rcLine2.TextColor3 = if consts > 0 then Color3.fromRGB(218, 178, 255) else Color3.fromRGB(218, 234, 255)
	else
		rcLine2.Visible = false
	end

	rewardCard.Visible = true
	rewardCard.Position = UDim2.new(1, 260, 0.44, 0)
	TweenService:Create(rewardCard, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = UDim2.new(1, -20, 0.44, 0),
	}):Play()

	task.delay(2.5, function()
		if rewardCardToken ~= myTok then return end
		local outTween = TweenService:Create(rewardCard, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.new(1, 280, 0.44, 0),
		})
		outTween:Play()
		outTween.Completed:Connect(function()
			if rewardCardToken == myTok then
				rewardCard.Visible = false
			end
		end)
	end)
end)

local celestialBanner = Instance.new("TextLabel")
celestialBanner.Name = "CelestialBanner"
celestialBanner.AnchorPoint = Vector2.new(0.5, 0)
celestialBanner.Size = UDim2.new(0, 560, 0, 44)
celestialBanner.Position = UDim2.new(0.5, 0, 0, 64)
celestialBanner.BackgroundColor3 = Color3.fromRGB(24, 18, 12)
celestialBanner.BackgroundTransparency = 1
celestialBanner.Font = Enum.Font.GothamBlack
celestialBanner.TextSize = 19
celestialBanner.TextColor3 = Color3.fromRGB(255, 228, 105)
celestialBanner.TextStrokeTransparency = 0.2
celestialBanner.TextTransparency = 1
celestialBanner.Text = ""
celestialBanner.Parent = gui
Instance.new("UICorner", celestialBanner).CornerRadius = UDim.new(0, 8)

-- ============================================================================
-- 6. SINCRONIZACIÓN DE DATOS EN TIEMPO REAL (HP, TRAIL, STAMINA, XP, SKILLS, ZONA)
-- ============================================================================
local lastHPRatio = 1.0
local hpTween: Tween? = nil
local trailTween: Tween? = nil
local stamTween: Tween? = nil
local lastStamRatio = 1.0
local lowHPActive = false

local function bindCharacter(char: Model)
	bindToolContainers(char)
	local hum = char:WaitForChild("Humanoid") :: Humanoid

	local function onHealthChange()
		local ratio = math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1)
		hpTxt.Text = string.format("%d / %d", math.floor(hum.Health), math.floor(hum.MaxHealth))
		lowHPActive = (ratio > 0 and ratio < 0.25)

		if hpTween then hpTween:Cancel() end
		hpTween = TweenService:Create(hpFill, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = UDim2.new(ratio, 0, 1, 0),
		})
		hpTween:Play()

		if ratio < lastHPRatio then
			-- Estela de daño retardada (0.6s Quad) estilo Elden Ring
			if trailTween then trailTween:Cancel() end
			trailTween = TweenService:Create(hpTrail, TweenInfo.new(0.60, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = UDim2.new(ratio, 0, 1, 0),
			})
			trailTween:Play()
		else
			if trailTween then trailTween:Cancel() end
			hpTrail.Size = UDim2.new(ratio, 0, 1, 0)
		end
		lastHPRatio = ratio
	end

	lastHPRatio = math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1)
	hpFill.Size = UDim2.new(lastHPRatio, 0, 1, 0)
	hpTrail.Size = UDim2.new(lastHPRatio, 0, 1, 0)
	onHealthChange()
	hum.HealthChanged:Connect(onHealthChange)
	hum:GetPropertyChangedSignal("MaxHealth"):Connect(onHealthChange)
end

player.CharacterAdded:Connect(bindCharacter)
if player.Character then
	bindCharacter(player.Character)
end

-- Monedas (formato con separador de miles + animación sutil de escala al ganar o gastar)
local lastDisplayedCoins: number? = nil
local coinBounceUp: Tween? = nil
local coinBounceDown: Tween? = nil

local function formatCoins(amount: number): string
	local rounded = math.floor(amount)
	local s = tostring(math.abs(rounded))
	local formatted = s
	while true do
		local nextStr, k = string.gsub(formatted, "^(%d+)(%d%d%d)", "%1,%2")
		formatted = nextStr
		if k == 0 then
			break
		end
	end
	return if rounded < 0 then ("-" .. formatted) else formatted
end

local function updateCoinsDisplay(amount: number, animateIfChanged: boolean)
	local n = math.floor(amount)
	local changed = (lastDisplayedCoins ~= nil and lastDisplayedCoins ~= n)
	lastDisplayedCoins = n
	coinsValLbl.Text = "Monedas: " .. formatCoins(n)
	if animateIfChanged and changed then
		if coinBounceUp then coinBounceUp:Cancel() end
		if coinBounceDown then coinBounceDown:Cancel() end
		coinBounceUp = TweenService:Create(coinsPillScale, TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Scale = 1.08,
		})
		coinBounceDown = TweenService:Create(coinsPillScale, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), {
			Scale = 1.0,
		})
		coinBounceUp.Completed:Connect(function()
			if coinBounceDown then
				coinBounceDown:Play()
			end
		end)
		coinBounceUp:Play()
	end
end

local function bindLeaderstatsCoins()
	local ls = player:FindFirstChild("leaderstats") or player:WaitForChild("leaderstats", 10)
	if not ls then return end
	local cVal = ls:FindFirstChild("Coins") or ls:WaitForChild("Coins", 5)
	if cVal and cVal:IsA("IntValue") then
		updateCoinsDisplay(cVal.Value, false)
		cVal.Changed:Connect(function(newVal: number)
			updateCoinsDisplay(newVal, true)
		end)
	end
end
task.spawn(bindLeaderstatsCoins)

Remotes.Get("HUDUpdate").OnClientEvent:Connect(function(payload: { Coins: number?, Kills: number?, LastGain: number? })
	if type(payload) ~= "table" then return end
	if payload.Coins ~= nil then
		updateCoinsDisplay(payload.Coins, true)
	end

	if payload.LastGain and payload.LastGain > 0 then
		gainToast.Text = string.format("+%s Monedas", formatCoins(payload.LastGain))
		gainToast.TextTransparency = 0
		gainToast.TextStrokeTransparency = 0.25
		task.delay(1.3, function()
			TweenService:Create(gainToast, TweenInfo.new(0.45), {
				TextTransparency = 1,
				TextStrokeTransparency = 1,
			}):Play()
		end)
	end
end)

-- Progresión RPG (Nivel, XP, StatPoints y Habilidades Q/E/R dinámicas + Cooldowns)
local skillCooldownEnd: { [string]: number } = { Q = 0, E = 0, R = 0 }
local skillCooldownMax: { [string]: number } = { Q = 5.5, E = 8.0, R = 16.0 }
local prevSkillLevels: { [string]: number } = { Q = 0, E = 0, R = 0 }
local initialSkillSyncDone = false

local function applyDynamicSkills(skillsMap: { [string]: any }, allowUnlockAnim: boolean)
	local unlockedCount = 0
	for _, sd in ipairs(skillDefs) do
		local skLvl = tonumber(skillsMap[sd.Key]) or 0
		local prevLvl = prevSkillLevels[sd.Key] or 0
		local ui = skillCards[sd.Key]
		if ui then
			local unlocked = skLvl >= 1
			ui.Card.Visible = unlocked
			if unlocked then
				unlockedCount += 1
				ui.ReqBadge.Text = "Nvl " .. tostring(skLvl)
				-- Animación suave de entrada + destello dorado al comprar/desbloquear (0 -> >= 1)
				if allowUnlockAnim and prevLvl <= 0 then
					ui.Scale.Scale = 0.55
					TweenService:Create(ui.Scale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
						Scale = 1.0,
					}):Play()
					ui.Stroke.Thickness = 3.4
					ui.Stroke.Transparency = 0
					TweenService:Create(ui.Stroke, TweenInfo.new(0.50, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
						Thickness = 1.5,
						Transparency = 0.14,
					}):Play()
				end
			end
		end
		prevSkillLevels[sd.Key] = skLvl
	end

	-- Mostrar separador dorado y contenedor de habilidades SOLO si hay al menos 1 habilidad comprada
	local hasAnySkill = (unlockedCount > 0)
	sepHolder.Visible = hasAnySkill
	skillsFrame.Visible = hasAnySkill
end

-- Sincronización inicial desde atributos replicados (por si ProgressionUpdate llegó antes de conectar)
applyDynamicSkills({
	Q = tonumber(player:GetAttribute("SkillLevel_Q")) or 0,
	E = tonumber(player:GetAttribute("SkillLevel_E")) or 0,
	R = tonumber(player:GetAttribute("SkillLevel_R")) or 0,
}, false)

Remotes.Get("ProgressionUpdate").OnClientEvent:Connect(function(data: any)
	if type(data) ~= "table" then return end
	local lvl = tonumber(data.Level) or 1
	local xp = tonumber(data.XP) or 0
	local xpReq = math.max(1, tonumber(data.XPRequired) or 100)
	local pts = tonumber(data.StatPoints) or 0

	lvlText.Text = tostring(lvl)
	xpSubLbl.Text = string.format("XP %d/%d", xp, xpReq)
	TweenService:Create(xpFill, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.new(math.clamp(xp / xpReq, 0, 1), 0, 1, 0),
	}):Play()

	charBtnLabel.Text = "Personaje"
	statNotifBadge.Visible = (pts > 0)
	if pts > 0 then
		statNotifLbl.Text = if pts > 99 then "99+" else tostring(pts)
	end

	if type(data.Skills) == "table" then
		applyDynamicSkills(data.Skills, initialSkillSyncDone)
		initialSkillSyncDone = true
	end

	if type(data.Cooldowns) == "table" then
		local now = os.clock()
		for _, k in ipairs({ "Q", "E", "R" }) do
			local rem = tonumber(data.Cooldowns[k]) or 0
			if rem > 0.05 then
				skillCooldownEnd[k] = now + rem
				if rem > skillCooldownMax[k] then
					skillCooldownMax[k] = rem
				end
			end
		end
	end
end)

-- Detección limpia de nombre de zona actual
Remotes.Get("BasilicaTransition").OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" then return end
	local raw = string.lower(tostring(payload.Zone or payload.Destination or payload.Label or ""))
	if string.find(raw, "catacumb", 1, true) then
		zoneLbl.Text = "Las Catacumbas"
	elseif string.find(raw, "basil", 1, true) or string.find(raw, "interior", 1, true) then
		zoneLbl.Text = "Interior Basílica"
	elseif string.find(raw, "plaza", 1, true) then
		zoneLbl.Text = "La Basílica"
	end
end)
Remotes.Get("ZoneBanner").OnClientEvent:Connect(function(payload: any)
	if type(payload) == "table" and type(payload.Title) == "string" then
		if string.find(string.lower(payload.Title), "chimborazo", 1, true) then
			zoneLbl.Text = "Ciudad Oculta"
		end
	end
end)

-- Modo Celestial 12-Combo
local celEndClock, celCooldownEndClock = 0.0, 0.0
local celActive, celShow12 = false, false
local celModeName, celType = "MODO CELESTIAL", "ArchangelFire"
local celCombo, celMaxCombo = 0, 12

Remotes.Get("ComboUpdate").OnClientEvent:Connect(function(data: any)
	if type(data) ~= "table" then return end
	local now = os.clock()
	celShow12 = (data.Show12Counter == true)
	celActive = (data.Celestial == true)
	celCombo = data.Combo or 0
	celMaxCombo = data.MaxCombo or 12
	celModeName = data.CelestialModeName or "MODO CELESTIAL"
	celType = data.CelestialType or "ArchangelFire"

	celEndClock = if celActive and (data.CelestialRemaining or 0) > 0 then (now + (data.CelestialRemaining or 12)) else 0
	celCooldownEndClock = if (data.CooldownRemaining or 0) > 0 then (now + (data.CooldownRemaining or 0)) else 0

	if celShow12 or celCombo <= 0 then
		comboLabel.Text = ""
	else
		comboLabel.Text = string.format("Combo: %dx", celCombo)
	end

	if data.JustActivated then
		local isStar = (celType == "ApocalypticStar")
		celestialBanner.Text = string.format("%s ACTIVADO (12s)", celModeName)
		celestialBanner.TextColor3 = if isStar then Color3.fromRGB(145, 232, 255) else Color3.fromRGB(255, 220, 80)
		celestialBanner.BackgroundTransparency = 0.18
		celestialBanner.TextTransparency = 0
		SoundController.PlaySFX("ParryClang", isStar and 1.15 or 0.78)
		task.delay(3.0, function()
			TweenService:Create(celestialBanner, TweenInfo.new(0.6), {
				BackgroundTransparency = 1,
				TextTransparency = 1,
			}):Play()
		end)
	end
end)

-- Loop suave: Stamina tween, Pulso rojo HP < 25%, Cooldowns Q/E/R con destello al terminar, Celestial 12-Combo
RunService.RenderStepped:Connect(function()
	local now = os.clock()

	-- 1. Pulso sutil rojo cuando HP < 25%
	if lowHPActive then
		local pulse = 0.5 + 0.5 * math.sin(now * 7.5)
		hpStroke.Color = Color3.fromRGB(190 + math.floor(65 * pulse), 30, 38)
		hpStroke.Thickness = 1.5 + pulse * 1.2
	else
		hpStroke.Color = Color3.fromRGB(110, 86, 48)
		hpStroke.Thickness = 1.5
	end

	-- 2. Stamina interpolada suavemente (cancela tween previo si cambió)
	local stam = tonumber(player:GetAttribute("Stamina")) or 100
	local maxStam = math.max(1, tonumber(player:GetAttribute("MaxStamina")) or 100)
	local sRatio = math.clamp(stam / maxStam, 0, 1)
	if math.abs(sRatio - lastStamRatio) > 0.004 then
		lastStamRatio = sRatio
		if stamTween then stamTween:Cancel() end
		stamTween = TweenService:Create(stamFill, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = UDim2.new(sRatio, 0, 1, 0),
		})
		stamTween:Play()
	end

	-- 3. Cooldowns verticales Q / E / R + destello dorado al quedar listos
	for _, k in ipairs({ "Q", "E", "R" }) do
		local ui = skillCards[k]
		if ui then
			local rem = (skillCooldownEnd[k] or 0) - now
			if rem > 0.05 then
				ui.WasOnCooldown = true
				local frac = math.clamp(rem / math.max(0.5, skillCooldownMax[k]), 0, 1)
				ui.CdFill.Visible = true
				ui.CdFill.Size = UDim2.new(1, 0, frac, 0)
				ui.CdText.Visible = true
				ui.CdText.Text = string.format("%.1f", rem)
			else
				ui.CdFill.Visible = false
				ui.CdText.Visible = false
				if ui.WasOnCooldown then
					ui.WasOnCooldown = false
					-- Destello dorado al volver a estar lista
					ui.Stroke.Thickness = 3.0
					TweenService:Create(ui.Stroke, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
						Thickness = 1.4,
					}):Play()
				end
			end
		end
	end

	-- 4. Medidor Celestial (12 combos en las 2 Celestiales premium | 30 combos en todas las demás armas)
	local eqWAttr = tostring(player:GetAttribute("EquippedWeapon") or "")
	local isEquippedCelestial12 = (eqWAttr == "EspadaFlamigeraSanMiguel" or eqWAttr == "LanzaVirgenApocaliptica")
	celShow12 = true
	if not celActive then
		celMaxCombo = if isEquippedCelestial12 then 12 else 30
		celType = if eqWAttr == "LanzaVirgenApocaliptica" then "ApocalypticStar" else "ArchangelFire"
		celModeName = if eqWAttr == "LanzaVirgenApocaliptica"
			then "ASCENSIÓN APOCALÍPTICA"
			elseif eqWAttr == "EspadaFlamigeraSanMiguel" then "IRA DEL ARCÁNGEL"
			else "MODO CELESTIAL"
	end

	if not celShow12 then
		celFrame.Visible = false
	else
		celFrame.Visible = true
		local isStar = (celType == "ApocalypticStar")
		local accent = if isStar then Color3.fromRGB(130, 228, 255) else Color3.fromRGB(255, 205, 65)
		if celActive and now < celEndClock then
			local rem = math.max(0, celEndClock - now)
			celTitle.Text = string.format("%s — %.1fs", celModeName, rem)
			celTitle.TextColor3 = accent
			celGem.BackgroundColor3 = accent
			celBarFill.BackgroundColor3 = accent
			celBarFill.Size = UDim2.new(math.clamp(rem / 12.0, 0, 1), 0, 1, 0)
			celStroke.Color = accent
		elseif now < celCooldownEndClock then
			local rem = math.max(0, celCooldownEndClock - now)
			celTitle.Text = string.format("Recarga Celestial: %.0fs", math.ceil(rem))
			celTitle.TextColor3 = Color3.fromRGB(165, 165, 185)
			celGem.BackgroundColor3 = Color3.fromRGB(100, 105, 128)
			celBarFill.BackgroundColor3 = Color3.fromRGB(100, 105, 128)
			celBarFill.Size = UDim2.new(1 - math.clamp(rem / 15.0, 0, 1), 0, 1, 0)
			celStroke.Color = Color3.fromRGB(95, 95, 115)
		else
			celActive = false
			celTitle.Text = string.format("CELESTIAL: %d / %d", celCombo, celMaxCombo)
			celTitle.TextColor3 = Color3.fromRGB(245, 228, 175)
			celGem.BackgroundColor3 = accent
			celBarFill.BackgroundColor3 = accent
			celBarFill.Size = UDim2.new(math.clamp(celCombo / math.max(1, celMaxCombo), 0, 1), 0, 1, 0)
			celStroke.Color = accent
		end
	end
end)

-- Color dinámico de [Nvl X] sobre enemigos normales según diferencia de nivel con el jugador
-- (Verde/Gris si es menor, Dorado si es similar, Rojo si supera al jugador por +4 niveles)
task.spawn(function()
	while true do
		task.wait(0.8)
		local ls = player:FindFirstChild("leaderstats")
		local lvlObj = ls and ls:FindFirstChild("Level")
		local pLvl = if lvlObj and lvlObj:IsA("IntValue") then lvlObj.Value else 1

		for _, folderName in ipairs({ "Enemies", "InteriorEnemies", "CatacombsEnemies", "CentroHistoricoEnemies" }) do
			local folder = workspace:FindFirstChild(folderName)
			if not folder then continue end
			for _, model in ipairs(folder:GetChildren()) do
				if model:IsA("Model") then
					local bb = model:FindFirstChild("EnemyOverheadHUD", true)
					if bb and bb:IsA("BillboardGui") then
						local eLvl = tonumber(bb:GetAttribute("EnemyLevel")) or tonumber(model:GetAttribute("EnemyLevel")) or 1
						local badge = bb:FindFirstChild("LevelBadge", true)
						if badge and badge:IsA("TextLabel") then
							if eLvl >= pLvl + 4 then
								badge.TextColor3 = Color3.fromRGB(239, 68, 68) -- Rojo peligro (+4 niveles)
							elseif eLvl < pLvl - 1 then
								badge.TextColor3 = Color3.fromRGB(134, 239, 172) -- Verde/suave (menor)
							else
								badge.TextColor3 = Color3.fromRGB(253, 224, 71) -- Dorado (similar)
							end
						end
					end
				end
			end
		end
	end
end)
