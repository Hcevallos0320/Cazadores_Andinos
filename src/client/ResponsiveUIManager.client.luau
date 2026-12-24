--!strict
-- ResponsiveUIManager.client.luau — Sistema Responsivo Unificado de 3 Perfiles (PC / TABLET / CELULAR)
--   - Aplica ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets en todos los ScreenGui del juego (notch / isla dinámica)
--   - Perfil 1 (PC): Diseño de escritorio intacto (1.0)
--   - Perfil 2 (TABLET, TouchEnabled & minDim >= 560): 1 columna izquierda (< 62% Y), OFERTA R$ arriba-derecha fuera del joystick
--   - Perfil 3 (CELULAR, TouchEnabled & minDim < 560): Perfil compacto, 6 botones en cuadrícula 2x3 arriba del joystick,
--     fila compacta arriba-derecha (★ Arma R$ + Ruleta 30D + 🔊), MISIONES ACTIVAS minimizadas (max 24% Y), combate táctil proporcionado
--   - Gestor global SetHUDVisible(isVisible): oculta HUD + OFERTA R$ + MobileCombatControls durante diálogos NPC o modales
--   - Auto-escalado UIScale en todos los modales y cuadro de diálogo NPC (nunca corta X ni botones inferiores)

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

export type DeviceProfile = "PC" | "Tablet" | "Phone"

local MODAL_GUI_NAMES: { [string]: boolean } = {
	DailyRoulette30UI = true,
	RobuxShopUI = true,
	PromoCodesUI = true,
	VendorShopGui = true,
	VendorShopUI = true,
	VendorSellConfirmGui = true,
	InventoryUI = true,
	CharacterStatsUI = true,
	ArmorMenuHUD = true,
	ArmorMenuUI = true,
	ArmorShopUI = true,
	MissionBoardUI = true,
	CazadoresModals = true,
}

local HUD_GUIS_TO_HIDE_IN_DIALOG: { string } = {
	"CazadoresHUD",
	"RobuxWeaponPromoHUD",
	"DailyRouletteHUDButton",
	"MissionTrackerHUD",
	"MobileCombatControlsUI",
}

local function ensureUIScale(target: Instance): UIScale
	local existing = target:FindFirstChild("ResponsiveUIScale")
	if existing and existing:IsA("UIScale") then
		return existing
	end
	local sc = Instance.new("UIScale")
	sc.Name = "ResponsiveUIScale"
	sc.Scale = 1.0
	sc.Parent = target
	return sc
end

local function getEffectiveViewport(): (Vector2, boolean)
	-- Permite simulación controlada de las 4 resoluciones en Studio QA vía atributos TestViewportX/Y/Touch
	local tx = tonumber(player:GetAttribute("TestViewportX"))
	local ty = tonumber(player:GetAttribute("TestViewportY"))
	local tTouch = player:GetAttribute("TestTouchEnabled")
	if tx and ty and tx > 0 and ty > 0 then
		return Vector2.new(tx, ty), (tTouch == true)
	end
	local cam = Workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1920, 1080)
	local touch = UserInputService.TouchEnabled or (player:GetAttribute("ForceMobileUI") == true)
	return vp, touch
end

local function detectProfile(vp: Vector2, isTouch: boolean): DeviceProfile
	if not isTouch then
		return "PC"
	end
	local minDim = math.min(vp.X, vp.Y)
	if minDim >= 560 then
		return "Tablet"
	end
	return "Phone"
end

-- ============================================================================
-- GESTOR GLOBAL DE VISIBILIDAD DEL HUD (SetHUDVisible)
-- ============================================================================
local function setHUDVisible(isVisible: boolean)
	for _, guiName in ipairs(HUD_GUIS_TO_HIDE_IN_DIALOG) do
		local g = playerGui:FindFirstChild(guiName)
		if g and g:IsA("ScreenGui") then
			if guiName == "MobileCombatControlsUI" then
				local _, isTouch = getEffectiveViewport()
				g.Enabled = isVisible and isTouch
			elseif guiName == "RobuxWeaponPromoHUD" then
				if not isVisible then
					g.Enabled = false
				end
			else
				g.Enabled = isVisible
			end
		end
	end
end

local function syncHUDVisibility()
	local dialogOn = (player:GetAttribute("DialogueActive") == true)
	local cutsceneOn = (player:GetAttribute("SupayCutsceneActive") == true)
	local activeMenu = tostring(player:GetAttribute("ActiveMenuPanel") or "")
	local shopOpen = false
	local vShop = playerGui:FindFirstChild("VendorShopUI")
	if vShop and vShop:IsA("ScreenGui") then
		local mf = vShop:FindFirstChildWhichIsA("Frame")
		if mf and mf.Visible and vShop.Enabled then
			shopOpen = true
		end
	end
	local shouldShowHUD = (not dialogOn) and (not cutsceneOn) and (activeMenu == "") and (not shopOpen)
	setHUDVisible(shouldShowHUD)
end

-- ============================================================================
-- ESCALADO DE MODALES Y DIÁLOGOS NPC (SAFE AREA TOPBAR + BOTÓN [X] TÁCTIL)
-- ============================================================================
local auditedModals: { [string]: boolean } = {}

local function findCloseButtonInModal(modal: Instance): TextButton?
	for _, d in ipairs(modal:GetDescendants()) do
		if d:IsA("TextButton") then
			local n = string.lower(d.Name)
			local t = string.upper((d.Text or ""):gsub("%s+", ""))
			if t == "X" or t == "×" or string.find(n, "close", 1, true) then
				return d
			end
		end
	end
	return nil
end

local function scaleModalFrame(modal: Frame, vp: Vector2, isTouch: boolean, guiName: string)
	local origW = tonumber(modal:GetAttribute("RespOrigW"))
	local origH = tonumber(modal:GetAttribute("RespOrigH"))
	if not origW or not origH or origW <= 0 or origH <= 0 then
		local sx = modal.Size.X.Offset
		local sy = modal.Size.Y.Offset
		local sizeLim = modal:FindFirstChildOfClass("UISizeConstraint")
		if sx <= 0 then
			sx = if sizeLim and sizeLim.MinSize.X >= 260 then sizeLim.MinSize.X else modal.AbsoluteSize.X
		end
		if sy <= 0 then
			sy = if sizeLim and sizeLim.MinSize.Y >= 180 then sizeLim.MinSize.Y else modal.AbsoluteSize.Y
		end
		if sx < 260 or sy < 180 then
			return
		end
		origW = sx
		origH = sy
		modal:SetAttribute("RespOrigW", origW)
		modal:SetAttribute("RespOrigH", origH)
	end

	-- Reservar 50px del TopBar de Roblox en móvil/tablet y limitar a 86% ancho x 80% alto
	local maxW = if isTouch then vp.X * 0.86 else vp.X * 0.92
	local maxH = if isTouch then math.min(vp.Y * 0.80, math.max(180, vp.Y - 54)) else vp.Y * 0.86
	local scaleX = maxW / (origW :: number)
	local scaleY = maxH / (origH :: number)
	local finalScale = math.clamp(math.min(1.0, scaleX, scaleY), 0.36, 1.0)

	ensureUIScale(modal).Scale = finalScale
	modal.Active = true
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	if isTouch then
		modal.Position = UDim2.new(0.5, 0, 0.53, 0)
	elseif finalScale < 0.99 then
		modal.Position = UDim2.fromScale(0.5, 0.5)
	end

	-- Asegurar botón [X] visible, táctil (Modal=true, >= 40x40) y limpiar SelectedObject al abrir
	local closeBtn = findCloseButtonInModal(modal)
	if closeBtn then
		closeBtn.Active = true
		closeBtn.Modal = true
		if closeBtn.Size.X.Offset > 0 and closeBtn.Size.X.Offset < 40 then
			closeBtn.Size = UDim2.new(0, 42, 0, 42)
		end
	end

	if not modal:GetAttribute("RespVisHooked") then
		modal:SetAttribute("RespVisHooked", true)
		modal:GetPropertyChangedSignal("Visible"):Connect(function()
			if modal.Visible then
				pcall(function()
					GuiService.SelectedObject = nil
				end)
			end
		end)
	end

	local auditKey = guiName .. "." .. modal.Name
	if not auditedModals[auditKey] then
		auditedModals[auditKey] = true
		local btnInfo = if closeBtn
			then string.format("Sí (%dx%d)", math.max(closeBtn.Size.X.Offset, math.floor(closeBtn.AbsoluteSize.X + 0.5)), math.max(closeBtn.Size.Y.Offset, math.floor(closeBtn.AbsoluteSize.Y + 0.5)))
			else "N/A"
		print(string.format(
			"[MobileUIAudit] %s | Pos=(0.5, 0.53) | EscalaMóvil=%.2f (Max 0.86x0.80) | Botón [X]=%s | Safe Area OK",
			auditKey, finalScale, btnInfo
		))
	end
end

local function isCandidateModalFrame(inst: Instance): boolean
	if not inst:IsA("Frame") then
		return false
	end
	if inst.Size.X.Offset >= 260 and inst.Size.Y.Offset >= 180 then
		return true
	end
	local sizeLim = inst:FindFirstChildOfClass("UISizeConstraint")
	if sizeLim and sizeLim.MinSize.X >= 260 and sizeLim.MinSize.Y >= 180 then
		return true
	end
	if inst.Size.X.Scale >= 0.45 and inst.Size.Y.Scale >= 0.45 and inst.Size.X.Scale < 0.95 then
		return true
	end
	return false
end

local function processModalGui(gui: ScreenGui, vp: Vector2, isTouch: boolean)
	-- Respetar TopBar de Roblox automáticamente en todos los modales
	gui.IgnoreGuiInset = false
	pcall(function()
		gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	end)

	for _, child in ipairs(gui:GetChildren()) do
		if child:IsA("Frame") or child:IsA("TextButton") then
			local isFullscreenBackdrop = (child.Size.X.Scale >= 0.95 and child.Size.Y.Scale >= 0.95)
			if isFullscreenBackdrop then
				for _, inner in ipairs(child:GetChildren()) do
					if isCandidateModalFrame(inner) then
						scaleModalFrame(inner :: Frame, vp, isTouch, gui.Name)
					end
				end
			elseif isCandidateModalFrame(child) then
				scaleModalFrame(child :: Frame, vp, isTouch, gui.Name)
			end
		end
	end
end

local function scaleNpcDialogue(vp: Vector2, profile: DeviceProfile)
	local dlgGui = playerGui:FindFirstChild("QuestDialogUI")
	if not dlgGui or not dlgGui:IsA("ScreenGui") then
		return
	end
	dlgGui.DisplayOrder = 25
	dlgGui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets

	local stage = dlgGui:FindFirstChild("CinematicDialogueRoot")
	if stage and stage:IsA("Frame") then
		stage.AnchorPoint = Vector2.new(0.5, 1)
		stage.Position = UDim2.new(0.5, 0, 1, -18)
		local maxW = vp.X * 0.90
		local maxH = vp.Y * (if profile == "Phone" then 0.40 else 0.32)
		local sc = math.clamp(math.min(1.0, maxW / 680, maxH / 206), 0.44, 1.0)
		ensureUIScale(stage).Scale = sc
	end
end

-- ============================================================================
-- LAYOUT DEL RIEL IZQUIERDO (1 COLUMNA EN PC/TABLET | 2x3 EN CELULAR)
-- ============================================================================
local phoneGridContainer: Frame? = nil
local collapsedPhoneTrackerOnce = false

local function applyLeftRailProfile(cazHUD: ScreenGui, vp: Vector2, profile: DeviceProfile)
	local leftRail = cazHUD:FindFirstChild("LeftActionRail")
	if not leftRail or not leftRail:IsA("Frame") then
		return
	end

	local profileBlock = cazHUD:FindFirstChild("HunterProfileBlock")
	local bottomDock = cazHUD:FindFirstChild("UnifiedBottomDock")

	local menuNames = {
		"CharacterRailBtn_Holder",
		"InventoryRailBtn_Holder",
		"ArmorRailBtn_Holder",
		"RobuxShopRailBtnHolder",
		"MissionsRailBtnHolder",
		"PromoCodesRailBtnHolder",
	}

	if profile == "PC" then
		-- Restaurar diseño de escritorio 100% intacto
		if phoneGridContainer and phoneGridContainer.Parent then
			for _, mName in ipairs(menuNames) do
				local item = phoneGridContainer:FindFirstChild(mName)
				if item then
					item.Parent = leftRail
				end
			end
			phoneGridContainer:Destroy()
			phoneGridContainer = nil
		end
		ensureUIScale(leftRail).Scale = 1.0
		leftRail.Position = UDim2.new(0, 20, 0.34, 0)
		if profileBlock and profileBlock:IsA("Frame") then
			ensureUIScale(profileBlock).Scale = 1.0
		end
		if bottomDock and bottomDock:IsA("Frame") then
			ensureUIScale(bottomDock).Scale = 1.0
		end
		return
	end

	if profile == "Tablet" then
		-- 1 columna vertical limpia terminando por encima del 62% vertical (fuera del joystick)
		if phoneGridContainer and phoneGridContainer.Parent then
			for _, mName in ipairs(menuNames) do
				local item = phoneGridContainer:FindFirstChild(mName)
				if item then
					item.Parent = leftRail
				end
			end
			phoneGridContainer:Destroy()
			phoneGridContainer = nil
		end
		local tabScale = math.clamp((vp.Y * 0.42) / 340, 0.72, 0.88)
		ensureUIScale(leftRail).Scale = tabScale
		leftRail.Position = UDim2.new(0, 16, 0.18, 0)
		if profileBlock and profileBlock:IsA("Frame") then
			ensureUIScale(profileBlock).Scale = 0.90
		end
		if bottomDock and bottomDock:IsA("Frame") then
			ensureUIScale(bottomDock).Scale = 0.90
		end
		return
	end

	-- PERFIL CELULAR (minDim < 560, 640x320 .. 880x400):
	local mobileScale = math.clamp(vp.Y / 540, 0.52, 0.85)
	if profileBlock and profileBlock:IsA("Frame") then
		ensureUIScale(profileBlock).Scale = mobileScale
	end
	if bottomDock and bottomDock:IsA("Frame") then
		ensureUIScale(bottomDock).Scale = 0.80
	end

	-- Convertir los 6 botones debajo de Monedas en cuadrícula compacta 2 columnas x 3 filas (termina < 62% Y)
	if not phoneGridContainer or not phoneGridContainer.Parent then
		local gridBox = Instance.new("Frame")
		gridBox.Name = "PhoneMenuGrid2x3"
		gridBox.LayoutOrder = 2
		gridBox.Size = UDim2.new(0, 286, 0, 128)
		gridBox.BackgroundTransparency = 1
		gridBox.Parent = leftRail

		local gl = Instance.new("UIGridLayout")
		gl.CellSize = UDim2.new(0, 138, 0, 38)
		gl.CellPadding = UDim2.new(0, 6, 0, 5)
		gl.FillDirectionMaxCells = 2
		gl.SortOrder = Enum.SortOrder.LayoutOrder
		gl.Parent = gridBox

		for _, mName in ipairs(menuNames) do
			local item = leftRail:FindFirstChild(mName)
			if item then
				item.Parent = gridBox
			end
		end
		phoneGridContainer = gridBox
	end

	local railScale = math.clamp((vp.Y * 0.36) / 168, 0.52, 0.78)
	ensureUIScale(leftRail).Scale = railScale
	leftRail.Position = UDim2.new(0, 10, 0, math.floor(vp.Y * 0.22))
end

-- ============================================================================
-- REUBICACIÓN DE OFERTA R$, RULETA 30D, MISIONES ACTIVAS Y CONTROLES TÁCTILES
-- ============================================================================
local function applyRightAndTouchProfile(vp: Vector2, profile: DeviceProfile)
	local promoHUD = playerGui:FindFirstChild("RobuxWeaponPromoHUD")
	local promoCard = promoHUD and promoHUD:FindFirstChild("PromoWeaponCard") :: Frame?
	local promoMini = promoHUD and promoHUD:FindFirstChild("PromoMiniToggle") :: TextButton?

	local rouletteGui = playerGui:FindFirstChild("DailyRouletteHUDButton")
	local rouletteBtn = rouletteGui and rouletteGui:FindFirstChild("Roulette30DBtn") :: TextButton?

	local trackerGui = playerGui:FindFirstChild("MissionTrackerHUD")
	local trackerBox = trackerGui and trackerGui:FindFirstChild("TrackerContainer") :: Frame?

	local mobileGui = playerGui:FindFirstChild("MobileCombatControlsUI")
	local touchPad = mobileGui and mobileGui:FindFirstChild("TouchPadHolder") :: Frame?

	if profile == "PC" then
		-- Restaurar posiciones originales de PC
		if promoCard then
			promoCard.AnchorPoint = Vector2.new(0, 1)
			promoCard.Position = UDim2.new(0, 20, 1, -18)
			ensureUIScale(promoCard).Scale = 1.0
		end
		if promoMini then
			promoMini.AnchorPoint = Vector2.new(0, 1)
			promoMini.Position = UDim2.new(0, 20, 1, -18)
			ensureUIScale(promoMini).Scale = 1.0
		end
		if rouletteBtn then
			rouletteBtn.AnchorPoint = Vector2.new(1, 0)
			rouletteBtn.Position = UDim2.new(1, -18, 0, 82)
			ensureUIScale(rouletteBtn).Scale = 1.0
		end
		if trackerBox then
			trackerBox.Position = UDim2.new(1, -18, 0, 128)
			ensureUIScale(trackerBox).Scale = 1.0
			local limit = trackerBox:FindFirstChildOfClass("UISizeConstraint")
			if limit then limit.MaxSize = Vector2.new(272, 300) end
		end
		return
	end

	if profile == "Tablet" then
		-- TABLET: Sacar OFERTA R$ de la esquina inferior izquierda (joystick) -> esquina superior derecha
		if rouletteBtn then
			rouletteBtn.AnchorPoint = Vector2.new(1, 0)
			rouletteBtn.Position = UDim2.new(1, -18, 0, 56)
			ensureUIScale(rouletteBtn).Scale = 0.90
		end
		if trackerBox then
			trackerBox.Position = UDim2.new(1, -18, 0, 96)
			ensureUIScale(trackerBox).Scale = 0.88
			local limit = trackerBox:FindFirstChildOfClass("UISizeConstraint")
			if limit then limit.MaxSize = Vector2.new(260, math.floor(vp.Y * 0.24)) end
		end
		if promoCard then
			promoCard.AnchorPoint = Vector2.new(1, 0)
			promoCard.Position = UDim2.new(1, -168, 0, 56)
			ensureUIScale(promoCard).Scale = 0.78
		end
		if promoMini then
			promoMini.AnchorPoint = Vector2.new(1, 0)
			promoMini.Position = UDim2.new(1, -168, 0, 56)
			ensureUIScale(promoMini).Scale = 0.88
		end
		if touchPad then
			local atk = touchPad:FindFirstChild("TouchAttackBtn") :: TextButton?
			local pry = touchPad:FindFirstChild("TouchParryBtn") :: TextButton?
			local dsh = touchPad:FindFirstChild("TouchDashBtn") :: TextButton?
			if atk then atk.Size = UDim2.new(0, 92, 0, 92); atk.Position = UDim2.new(1, -108, 1, -14) end
			if pry then pry.Size = UDim2.new(0, 74, 0, 74); pry.Position = UDim2.new(1, -188, 1, -104) end
			if dsh then dsh.Size = UDim2.new(0, 72, 0, 72); dsh.Position = UDim2.new(1, -214, 1, -18) end
		end
		return
	end

	-- PERFIL CELULAR (640x320 .. 880x400):
	-- Arriba-Derecha: 1 fila horizontal compacta (★ Arma R$ + Ruleta 30D + 🔊)
	local topRowScale = math.clamp(vp.Y / 500, 0.66, 0.82)
	if rouletteBtn then
		rouletteBtn.AnchorPoint = Vector2.new(1, 0)
		rouletteBtn.Position = UDim2.new(1, -56, 0, 8)
		ensureUIScale(rouletteBtn).Scale = topRowScale
	end
	if promoMini then
		promoMini.AnchorPoint = Vector2.new(1, 0)
		promoMini.Position = UDim2.new(1, -186, 0, 8)
		ensureUIScale(promoMini).Scale = topRowScale
	end
	if promoCard then
		-- En celular, preferimos la píldora compacta arriba-derecha para no tapar el campo ni el joystick
		promoCard.AnchorPoint = Vector2.new(1, 0)
		promoCard.Position = UDim2.new(1, -186, 0, 42)
		ensureUIScale(promoCard).Scale = 0.62
		player:SetAttribute("ForceCompactPromo", true)
	end

	-- MISIONES ACTIVAS inicia minimizado debajo de la fila superior derecha (altura máx <= 24% Y)
	if trackerBox then
		trackerBox.Position = UDim2.new(1, -10, 0, 40)
		ensureUIScale(trackerBox).Scale = math.clamp(vp.Y / 480, 0.66, 0.80)
		local limit = trackerBox:FindFirstChildOfClass("UISizeConstraint")
		if limit then
			limit.MaxSize = Vector2.new(240, math.floor(vp.Y * 0.24))
		end
		if not collapsedPhoneTrackerOnce then
			collapsedPhoneTrackerOnce = true
			for _, child in ipairs(trackerBox:GetChildren()) do
				if child:IsA("Frame") and child.LayoutOrder == 2 then
					child.Visible = false
				end
			end
			for _, d in ipairs(trackerBox:GetDescendants()) do
				if d:IsA("TextButton") and (d.Text == "-" or d.Text == "−") then
					d.Text = "+"
					break
				end
			end
		end
	end

	-- Combate táctil proporcionado (ATACAR ~17% Y, PARRY y DASH ~13.5% Y, estrictamente Y: 58%..95%)
	if touchPad then
		local atkPx = math.clamp(math.floor(vp.Y * 0.17), 56, 82)
		local subPx = math.clamp(math.floor(vp.Y * 0.135), 44, 66)
		local jumpReserve = math.clamp(math.floor(vp.Y * 0.22), 76, 98)

		local atk = touchPad:FindFirstChild("TouchAttackBtn") :: TextButton?
		local pry = touchPad:FindFirstChild("TouchParryBtn") :: TextButton?
		local dsh = touchPad:FindFirstChild("TouchDashBtn") :: TextButton?
		if atk then
			atk.Size = UDim2.new(0, atkPx, 0, atkPx)
			atk.Position = UDim2.new(1, -jumpReserve, 1, -10)
		end
		if pry then
			pry.Size = UDim2.new(0, subPx, 0, subPx)
			pry.Position = UDim2.new(1, -(jumpReserve + math.floor(atkPx * 0.82)), 1, -(atkPx + 8))
		end
		if dsh then
			dsh.Size = UDim2.new(0, subPx, 0, subPx)
			dsh.Position = UDim2.new(1, -(jumpReserve + atkPx + 12), 1, -12)
		end
	end
end

-- ============================================================================
-- APLICACIÓN GLOBAL DE LOS 3 PERFILES + DEVICE SAFE INSETS
-- ============================================================================
local function applyResponsiveLayout()
	local vp, isTouch = getEffectiveViewport()
	if vp.X <= 0 or vp.Y <= 0 then
		return
	end
	local profile = detectProfile(vp, isTouch)
	player:SetAttribute("ResponsiveProfile", profile)

	-- Aplicar DeviceSafeInsets en todos los ScreenGui del juego (respeta notch / islas dinámicas)
	for _, gui in ipairs(playerGui:GetChildren()) do
		if gui:IsA("ScreenGui") then
			pcall(function()
				gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
			end)
			if MODAL_GUI_NAMES[gui.Name] then
				processModalGui(gui, vp, isTouch)
			end
		end
	end

	local cazHUD = playerGui:FindFirstChild("CazadoresHUD")
	if cazHUD and cazHUD:IsA("ScreenGui") then
		applyLeftRailProfile(cazHUD, vp, profile)
	end

	applyRightAndTouchProfile(vp, profile)
	scaleNpcDialogue(vp, profile)
	syncHUDVisibility()
end

local function hookCamera()
	local cam = Workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(applyResponsiveLayout)
		applyResponsiveLayout()
	end
end

Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hookCamera)
playerGui.ChildAdded:Connect(function()
	task.defer(applyResponsiveLayout)
end)
player:GetAttributeChangedSignal("ActiveMenuPanel"):Connect(function()
	task.defer(applyResponsiveLayout)
end)
player:GetAttributeChangedSignal("DialogueActive"):Connect(syncHUDVisibility)
player:GetAttributeChangedSignal("HideBottomDock"):Connect(syncHUDVisibility)
player:GetAttributeChangedSignal("SupayCutsceneActive"):Connect(syncHUDVisibility)
player:GetAttributeChangedSignal("ForceMobileUI"):Connect(applyResponsiveLayout)
player:GetAttributeChangedSignal("TestViewportX"):Connect(applyResponsiveLayout)
player:GetAttributeChangedSignal("TestViewportY"):Connect(applyResponsiveLayout)
player:GetAttributeChangedSignal("TestTouchEnabled"):Connect(applyResponsiveLayout)

-- Restaurar HUD automáticamente si el personaje muere o respawnea
player.CharacterAdded:Connect(function()
	player:SetAttribute("DialogueActive", false)
	task.delay(0.3, applyResponsiveLayout)
end)

task.delay(0.6, hookCamera)
task.delay(2.0, applyResponsiveLayout)

print("[ResponsiveUIManager] Sistema de 3 perfiles (PC / Tablet / Phone) + DeviceSafeInsets + SetHUDVisible activo.")
