--!strict
-- MobileCombatControls.client.luau — Controles táctiles ergonómicos para Celular/Tablet (TouchEnabled)
--   - Botones circulares ATACAR, PARRY / BLOQ y DASH en esquina inferior derecha (sin tapar botón nativo de Salto)
--   - Conectados al mismo ClientCombatBus de CombatClient (combo completo, parry/bloqueo y dash con cooldown visual)
--   - Se ocultan automáticamente durante cinemáticas o cuando hay tiendas/menús abiertos
--   - Limpia interferencias táctiles del HUD (oculta [H] Controles y teclas PC, mueve Música arriba a la derecha)

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local function isMobileMode(): boolean
	return UserInputService.TouchEnabled or (player:GetAttribute("ForceMobileUI") == true)
end

local function getCombatBus(): BindableEvent?
	local bus = player:FindFirstChild("ClientCombatBus") or player:WaitForChild("ClientCombatBus", 8)
	return if bus and bus:IsA("BindableEvent") then bus else nil
end

local gui = Instance.new("ScreenGui")
gui.Name = "MobileCombatControlsUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
gui.DisplayOrder = 6
gui.Enabled = false
gui.Parent = playerGui

local padHolder = Instance.new("Frame")
padHolder.Name = "TouchPadHolder"
padHolder.AnchorPoint = Vector2.new(1, 1)
padHolder.Position = UDim2.new(1, -18, 1, -18)
padHolder.Size = UDim2.new(0, 290, 0, 210)
padHolder.BackgroundTransparency = 1
padHolder.Active = false
padHolder.Parent = gui

local function createCircleButton(
	name: string,
	sizePx: number,
	pos: UDim2,
	iconText: string,
	subLabel: string,
	bgCol: Color3,
	borderCol: Color3
): (TextButton, Frame, UIStroke)
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.AnchorPoint = Vector2.new(1, 1)
	btn.Position = pos
	btn.Size = UDim2.new(0, sizePx, 0, sizePx)
	btn.BackgroundColor3 = bgCol
	btn.BackgroundTransparency = 0.14
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.ZIndex = 5
	btn.Parent = padHolder
	Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)

	local stroke = Instance.new("UIStroke")
	stroke.Color = borderCol
	stroke.Thickness = 2.6
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = btn

	local icon = Instance.new("TextLabel")
	icon.Size = UDim2.new(1, 0, 0.56, 0)
	icon.Position = UDim2.new(0, 0, 0.08, 0)
	icon.BackgroundTransparency = 1
	icon.Font = Enum.Font.FredokaOne
	icon.TextSize = math.floor(sizePx * 0.34)
	icon.TextColor3 = Color3.fromRGB(255, 248, 226)
	icon.Text = iconText
	icon.ZIndex = 6
	icon.Parent = btn

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -6, 0.32, 0)
	lbl.Position = UDim2.new(0, 3, 0.62, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.TextSize = math.max(9, math.floor(sizePx * 0.14))
	lbl.TextColor3 = Color3.fromRGB(255, 242, 206)
	lbl.Text = subLabel
	lbl.ZIndex = 6
	lbl.Parent = btn
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(10, 10, 14)
	st.Thickness = 1.4
	st.Parent = lbl

	local cdOverlay = Instance.new("Frame")
	cdOverlay.Name = "CooldownOverlay"
	cdOverlay.Size = UDim2.fromScale(1, 1)
	cdOverlay.BackgroundColor3 = Color3.fromRGB(6, 6, 12)
	cdOverlay.BackgroundTransparency = 0.45
	cdOverlay.BorderSizePixel = 0
	cdOverlay.Visible = false
	cdOverlay.ZIndex = 7
	cdOverlay.Parent = btn
	Instance.new("UICorner", cdOverlay).CornerRadius = UDim.new(1, 0)

	return btn, cdOverlay, stroke
end

-- Dejar libre la esquina inferior derecha extrema (1, 0, 1, 0) para el botón nativo de Salto de Roblox
local attackBtn, _, attackStroke = createCircleButton(
	"TouchAttackBtn",
	86,
	UDim2.new(1, -96, 1, -12),
	"⚔",
	"ATACAR",
	Color3.fromRGB(142, 24, 34),
	Color3.fromRGB(246, 192, 62)
)

local parryBtn, _, parryStroke = createCircleButton(
	"TouchParryBtn",
	68,
	UDim2.new(1, -172, 1, -94),
	"🛡",
	"PARRY",
	Color3.fromRGB(28, 52, 106),
	Color3.fromRGB(118, 196, 255)
)

local dashBtn, dashCD, dashStroke = createCircleButton(
	"TouchDashBtn",
	66,
	UDim2.new(1, -196, 1, -16),
	"💨",
	"DASH",
	Color3.fromRGB(22, 86, 94),
	Color3.fromRGB(112, 238, 224)
)

local function pulseBtn(btn: TextButton, stroke: UIStroke)
	TweenService:Create(stroke, TweenInfo.new(0.08), { Thickness = 4.0 }):Play()
	TweenService:Create(btn, TweenInfo.new(0.08), { BackgroundTransparency = 0.0 }):Play()
	task.delay(0.12, function()
		if btn.Parent then
			TweenService:Create(stroke, TweenInfo.new(0.14), { Thickness = 2.6 }):Play()
			TweenService:Create(btn, TweenInfo.new(0.14), { BackgroundTransparency = 0.14 }):Play()
		end
	end)
end

-- ATACAR (tocar repetidamente para encadenar combo completo)
attackBtn.InputBegan:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		pulseBtn(attackBtn, attackStroke)
		local bus = getCombatBus()
		if bus then
			bus:Fire("Attack")
		end
	end
end)

-- PARRY / BLOQ (mantener para bloquear, tap preciso para Parry)
parryBtn.InputBegan:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		parryStroke.Thickness = 4.2
		parryBtn.BackgroundTransparency = 0.0
		local bus = getCombatBus()
		if bus then
			bus:Fire("BlockStart")
		end
	end
end)

parryBtn.InputEnded:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		parryStroke.Thickness = 2.6
		parryBtn.BackgroundTransparency = 0.14
		local bus = getCombatBus()
		if bus then
			bus:Fire("BlockEnd")
		end
	end
end)

-- DASH (con enfriamiento visual breve de 1.05s)
local lastTouchDash = 0.0
dashBtn.InputBegan:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		local now = os.clock()
		if (now - lastTouchDash) < 1.05 then
			return
		end
		lastTouchDash = now
		pulseBtn(dashBtn, dashStroke)
		local bus = getCombatBus()
		if bus then
			bus:Fire("Dodge")
		end
		dashCD.Visible = true
		task.delay(1.05, function()
			if dashCD.Parent then
				dashCD.Visible = false
			end
		end)
	end
end)

-- Limpieza de interferencias táctiles en el HUD cuando estamos en celular
local function applyMobileHUDCleanup()
	if not isMobileMode() then
		return
	end
	local hud = playerGui:FindFirstChild("CazadoresHUD")
	if hud then
		for _, d in ipairs(hud:GetDescendants()) do
			-- Ocultar botón [H] Controles en celular
			if d.Name == "ControlsHelpBtn" and d:IsA("GuiObject") then
				d.Visible = false
			-- Ocultar etiquetas de teclas de PC ([C], [B], [K])
			elseif d:IsA("TextLabel") and (d.Text == "C" or d.Text == "B" or d.Text == "K") and d.AbsoluteSize.X <= 28 then
				d.Visible = false
			-- Reubicar botón de Música arriba a la derecha para dejar libre la zona inferior derecha para los dedos
			elseif d:IsA("TextButton") and (string.find(d.Name, "Music", 1, true) or string.find(d.Text, "Música", 1, true)) then
				local p = d.Parent
				if p and p:IsA("Frame") and p.AnchorPoint.X > 0.5 and p.AnchorPoint.Y > 0.5 then
					p.AnchorPoint = Vector2.new(1, 0)
					p.Position = UDim2.new(1, -18, 0, 12)
				end
			-- Evitar que Frames transparentes invisibles bloqueen toques en cámara / ProximityPrompt
			elseif d:IsA("Frame") and d.BackgroundTransparency >= 0.99 and d.Active then
				d.Active = false
			end
		end
	end
end

local function syncTouchVisibility()
	local activeMenu = tostring(player:GetAttribute("ActiveMenuPanel") or "")
	local hideDock = (player:GetAttribute("HideBottomDock") == true)
	local cutscene = (player:GetAttribute("SupayCutsceneActive") == true)
	local dialogOn = (player:GetAttribute("DialogueActive") == true)
	local show = isMobileMode() and (activeMenu == "") and (not hideDock) and (not cutscene) and (not dialogOn)
	gui.Enabled = show
end

player:GetAttributeChangedSignal("ActiveMenuPanel"):Connect(syncTouchVisibility)
player:GetAttributeChangedSignal("HideBottomDock"):Connect(syncTouchVisibility)
player:GetAttributeChangedSignal("SupayCutsceneActive"):Connect(syncTouchVisibility)
player:GetAttributeChangedSignal("DialogueActive"):Connect(syncTouchVisibility)
player:GetAttributeChangedSignal("ForceMobileUI"):Connect(function()
	syncTouchVisibility()
	applyMobileHUDCleanup()
end)

task.delay(1.0, applyMobileHUDCleanup)
syncTouchVisibility()

print(string.format("[MobileCombatControls] Listo (TouchEnabled=%s | Botones: ATACAR, PARRY, DASH).", tostring(UserInputService.TouchEnabled)))
