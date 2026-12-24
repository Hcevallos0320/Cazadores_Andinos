--!strict
-- QuestDialogClient.client.luau — Sistema de Diálogos Cinematográficos (Dark Fantasy Andino)
--   - DisplayOrder = 15 (siempre sobre el HUD) + oculta ProximityPrompts y el dock inferior mientras habla
--   - Tween suave de Cámara (0.4s) en plano medio-corto sobre el NPC + BlurEffect sutil en el fondo
--   - Texto paginado en páginas cortas (máx. 2 líneas) con efecto máquina de escribir + sonido suave por letra
--   - Franja superior asimétrica (Fondamento/Antique), cuerpo degradado de alto contraste y botones táctiles
--     ([E] Siguiente, Aceptar Misión, [Esc] Cerrar)
--   - Brillo ámbar muy tenue en Cantuña_MissingStone visible únicamente a < 14 studs.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "QuestDialogUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 25
gui.Parent = playerGui

-- Blur suave cinematográfico exclusivo del diálogo
local dialogBlur = Lighting:FindFirstChild("DialogueCinematicBlur") :: BlurEffect?
if not dialogBlur then
	local b = Instance.new("BlurEffect")
	b.Name = "DialogueCinematicBlur"
	b.Size = 0
	b.Enabled = true
	b.Parent = Lighting
	dialogBlur = b
end

-- Sonido suave de voz/tecla por letra (Audio clásico verificado de Roblox)
local tickSound = Instance.new("Sound")
tickSound.Name = "DialogueTypeTick"
tickSound.SoundId = "rbxassetid://12221967"
tickSound.Volume = 0.12
tickSound.Parent = SoundService

-- Contenedor principal en la parte inferior centrada (margen seguro -18 para Tablet/Celular)
local stage = Instance.new("Frame")
stage.Name = "CinematicDialogueRoot"
stage.AnchorPoint = Vector2.new(0.5, 1)
stage.Position = UDim2.new(0.5, 0, 1, -18)
stage.Size = UDim2.new(0, 680, 0, 206)
stage.BackgroundTransparency = 1
stage.Visible = false
stage.Parent = gui

-- Franja superior asimétrica con el nombre y título del NPC (Fondamento / Antique)
local nameBanner = Instance.new("Frame")
nameBanner.Name = "SpeakerBanner"
nameBanner.Position = UDim2.new(0, 16, 0, 0)
nameBanner.Size = UDim2.new(0, 390, 0, 44)
nameBanner.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
nameBanner.BorderSizePixel = 0
nameBanner.ZIndex = 6
nameBanner.Parent = stage
Instance.new("UICorner", nameBanner).CornerRadius = UDim.new(0, 8)

local bannerGrad = Instance.new("UIGradient")
bannerGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(168, 120, 38)),
	ColorSequenceKeypoint.new(0.65, Color3.fromRGB(108, 72, 22)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(48, 32, 16)),
})
bannerGrad.Rotation = 12
bannerGrad.Parent = nameBanner

local bannerStroke = Instance.new("UIStroke")
bannerStroke.Color = Color3.fromRGB(246, 206, 108)
bannerStroke.Thickness = 1.8
bannerStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
bannerStroke.Parent = nameBanner

local speakerLbl = Instance.new("TextLabel")
speakerLbl.Position = UDim2.new(0, 16, 0, 3)
speakerLbl.Size = UDim2.new(1, -28, 0, 22)
speakerLbl.BackgroundTransparency = 1
speakerLbl.TextXAlignment = Enum.TextXAlignment.Left
speakerLbl.Font = Enum.Font.Fondamento
speakerLbl.TextSize = 21
speakerLbl.TextColor3 = Color3.fromRGB(255, 246, 214)
speakerLbl.Text = "CANTUÑA"
speakerLbl.ZIndex = 7
speakerLbl.Parent = nameBanner
local spStroke = Instance.new("UIStroke")
spStroke.Color = Color3.fromRGB(14, 10, 8)
spStroke.Thickness = 1.8
spStroke.Parent = speakerLbl

local subtitleLbl = Instance.new("TextLabel")
subtitleLbl.Position = UDim2.new(0, 16, 0, 25)
subtitleLbl.Size = UDim2.new(1, -28, 0, 15)
subtitleLbl.BackgroundTransparency = 1
subtitleLbl.TextXAlignment = Enum.TextXAlignment.Left
subtitleLbl.Font = Enum.Font.Antique
subtitleLbl.TextSize = 13
subtitleLbl.TextColor3 = Color3.fromRGB(238, 214, 158)
subtitleLbl.Text = "MAESTRO CONSTRUCTOR DE QUITO"
subtitleLbl.ZIndex = 7
subtitleLbl.Parent = nameBanner

-- Insignia de página arriba a la derecha (ej. "1 / 4")
local pagePill = Instance.new("TextLabel")
pagePill.Name = "PageIndicator"
pagePill.AnchorPoint = Vector2.new(1, 0)
pagePill.Position = UDim2.new(1, -18, 0, 12)
pagePill.Size = UDim2.new(0, 68, 0, 24)
pagePill.BackgroundColor3 = Color3.fromRGB(18, 16, 24)
pagePill.BackgroundTransparency = 0.12
pagePill.Font = Enum.Font.FredokaOne
pagePill.TextSize = 12
pagePill.TextColor3 = Color3.fromRGB(242, 206, 112)
pagePill.Text = "1 / 1"
pagePill.ZIndex = 6
pagePill.Parent = stage
Instance.new("UICorner", pagePill).CornerRadius = UDim.new(0, 6)
local ppStroke = Instance.new("UIStroke")
ppStroke.Color = Color3.fromRGB(165, 124, 48)
ppStroke.Thickness = 1.4
ppStroke.Parent = pagePill

-- Cuerpo principal oscuro degradado de alto contraste
local bodyCard = Instance.new("Frame")
bodyCard.Name = "DialogueBody"
bodyCard.Position = UDim2.new(0, 0, 0, 32)
bodyCard.Size = UDim2.new(1, 0, 1, -32)
bodyCard.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
bodyCard.BorderSizePixel = 0
bodyCard.ZIndex = 2
bodyCard.Parent = stage
Instance.new("UICorner", bodyCard).CornerRadius = UDim.new(0, 12)

local bodyGrad = Instance.new("UIGradient")
bodyGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(19, 17, 25)),
	ColorSequenceKeypoint.new(0.6, Color3.fromRGB(13, 12, 18)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(9, 9, 14)),
})
bodyGrad.Rotation = 90
bodyGrad.Parent = bodyCard

local bodyStroke = Instance.new("UIStroke")
bodyStroke.Color = Color3.fromRGB(188, 146, 62)
bodyStroke.Thickness = 2.0
bodyStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
bodyStroke.Parent = bodyCard

-- Línea ornamental sutil superior
local ornamentLine = Instance.new("Frame")
ornamentLine.Position = UDim2.new(0, 20, 0, 18)
ornamentLine.Size = UDim2.new(1, -40, 0, 1)
ornamentLine.BackgroundColor3 = Color3.fromRGB(212, 175, 55)
ornamentLine.BackgroundTransparency = 0.65
ornamentLine.BorderSizePixel = 0
ornamentLine.ZIndex = 3
ornamentLine.Parent = bodyCard

local questTitleLbl = Instance.new("TextLabel")
questTitleLbl.Position = UDim2.new(0, 24, 0, 22)
questTitleLbl.Size = UDim2.new(1, -48, 0, 18)
questTitleLbl.BackgroundTransparency = 1
questTitleLbl.TextXAlignment = Enum.TextXAlignment.Left
questTitleLbl.Font = Enum.Font.GothamBold
questTitleLbl.TextSize = 12
questTitleLbl.TextColor3 = Color3.fromRGB(218, 184, 108)
questTitleLbl.Text = ""
questTitleLbl.ZIndex = 4
questTitleLbl.Parent = bodyCard

-- Texto principal de diálogo (máx. 2 líneas limpias con typewriter)
local bodyLbl = Instance.new("TextLabel")
bodyLbl.Name = "DialogueText"
bodyLbl.Position = UDim2.new(0, 24, 0, 44)
bodyLbl.Size = UDim2.new(1, -48, 0, 62)
bodyLbl.BackgroundTransparency = 1
bodyLbl.TextXAlignment = Enum.TextXAlignment.Left
bodyLbl.TextYAlignment = Enum.TextYAlignment.Top
bodyLbl.TextWrapped = true
bodyLbl.Font = Enum.Font.GothamMedium
bodyLbl.TextSize = 16
bodyLbl.LineHeight = 1.24
bodyLbl.TextColor3 = Color3.fromRGB(246, 242, 232)
bodyLbl.Text = ""
bodyLbl.ZIndex = 4
bodyLbl.Parent = bodyCard
local bTxtStroke = Instance.new("UIStroke")
bTxtStroke.Color = Color3.fromRGB(8, 8, 12)
bTxtStroke.Thickness = 1.2
bTxtStroke.Parent = bodyLbl

local rewardLbl = Instance.new("TextLabel")
rewardLbl.Position = UDim2.new(0, 24, 1, -44)
rewardLbl.Size = UDim2.new(1, -330, 0, 30)
rewardLbl.BackgroundTransparency = 1
rewardLbl.TextXAlignment = Enum.TextXAlignment.Left
rewardLbl.TextWrapped = true
rewardLbl.Font = Enum.Font.FredokaOne
rewardLbl.TextSize = 12
rewardLbl.TextColor3 = Color3.fromRGB(255, 218, 88)
rewardLbl.Text = ""
rewardLbl.ZIndex = 4
rewardLbl.Parent = bodyCard
local rStroke = Instance.new("UIStroke")
rStroke.Color = Color3.fromRGB(10, 10, 14)
rStroke.Thickness = 1.4
rStroke.Parent = rewardLbl

-- Helper para botones táctiles 3D del diálogo
local function makeDialogBtn(name: string, pos: UDim2, size: UDim2, topCol: Color3, botCol: Color3, shadowCol: Color3, label: string): (Frame, TextButton, TextLabel, UIGradient)
	local root = Instance.new("Frame")
	root.Name = name
	root.Position = pos
	root.Size = size
	root.BackgroundColor3 = shadowCol
	root.BorderSizePixel = 0
	root.ZIndex = 5
	root.Parent = bodyCard
	Instance.new("UICorner", root).CornerRadius = UDim.new(0, 7)
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(10, 10, 14)
	st.Thickness = 1.8
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = root

	local cap = Instance.new("TextButton")
	cap.Size = UDim2.new(1, 0, 1, -3)
	cap.Position = UDim2.new(0, 0, 0, 0)
	cap.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	cap.BorderSizePixel = 0
	cap.AutoButtonColor = false
	cap.Text = ""
	cap.ZIndex = 6
	cap.Parent = root
	Instance.new("UICorner", cap).CornerRadius = UDim.new(0, 6)

	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(topCol, botCol)
	grad.Rotation = 90
	grad.Parent = cap

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -10, 1, 0)
	lbl.Position = UDim2.new(0, 5, 0, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.FredokaOne
	lbl.TextSize = 13
	lbl.TextColor3 = Color3.fromRGB(255, 250, 236)
	lbl.Text = label
	lbl.ZIndex = 7
	lbl.Parent = cap
	local ls = Instance.new("UIStroke")
	ls.Color = Color3.fromRGB(10, 10, 14)
	ls.Thickness = 1.5
	ls.Parent = lbl

	cap.MouseButton1Down:Connect(function()
		TweenService:Create(cap, TweenInfo.new(0.06), { Position = UDim2.new(0, 0, 0, 2) }):Play()
	end)
	local function up()
		TweenService:Create(cap, TweenInfo.new(0.08), { Position = UDim2.new(0, 0, 0, 0) }):Play()
	end
	cap.MouseButton1Up:Connect(up)
	cap.MouseLeave:Connect(up)

	return root, cap, lbl, grad
end

local guideRoot, guideCap = makeDialogBtn(
	"ControlsGuideBtn",
	UDim2.new(0, 18, 1, -46),
	UDim2.new(0, 148, 0, 36),
	Color3.fromRGB(48, 92, 168),
	Color3.fromRGB(28, 54, 112),
	Color3.fromRGB(14, 26, 58),
	"¿Cómo se juega?"
)
guideRoot.Visible = false

local closeRoot, closeCap = makeDialogBtn(
	"CloseDialogBtn",
	UDim2.new(1, -304, 1, -46),
	UDim2.new(0, 118, 0, 36),
	Color3.fromRGB(72, 58, 66),
	Color3.fromRGB(44, 34, 42),
	Color3.fromRGB(24, 18, 24),
	if UserInputService.TouchEnabled then "Cerrar" else "[Esc] Cerrar"
)

local primaryRoot, primaryCap, primaryLbl, primaryGrad = makeDialogBtn(
	"PrimaryDialogBtn",
	UDim2.new(1, -176, 1, -46),
	UDim2.new(0, 158, 0, 36),
	Color3.fromRGB(238, 178, 52),
	Color3.fromRGB(168, 106, 18),
	Color3.fromRGB(92, 54, 10),
	if UserInputService.TouchEnabled then "Siguiente ▶" else "[E] Siguiente ▶"
)

-- Área táctil sobre el texto del diálogo para avanzar página con 1 toque en celular/tablet
local tapAdvanceBtn = Instance.new("TextButton")
tapAdvanceBtn.Name = "TapAdvanceArea"
tapAdvanceBtn.Position = UDim2.new(0, 12, 0, 16)
tapAdvanceBtn.Size = UDim2.new(1, -24, 1, -68)
tapAdvanceBtn.BackgroundTransparency = 1
tapAdvanceBtn.Text = ""
tapAdvanceBtn.ZIndex = 5
tapAdvanceBtn.Parent = bodyCard

-- ============================================================================
-- ESTADO DE CONVERSACIÓN, CÁMARA CINEMATOGRÁFICA Y MÁQUINA DE ESCRIBIR
-- ============================================================================
local isOpen = false
local pages: { string } = {}
local pageIdx = 1
local isTyping = false
local skipTypingRequested = false
local typingToken = 0
local currentQuestId: string? = nil
local currentActionKind: string? = nil
local finalButtonText = "Cerrar"
local savedCameraType: Enum.CameraType? = nil
local savedCameraSubject: Instance? = nil
local savedCameraCF: CFrame? = nil
local camTween: Tween? = nil
local blurTween: Tween? = nil

local function setBlur(targetSize: number, duration: number)
	if not dialogBlur then return end
	if blurTween then blurTween:Cancel() end
	blurTween = TweenService:Create(dialogBlur, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = targetSize,
	})
	blurTween:Play()
end

local function focusCameraOnNpc(npcModel: Instance?)
	local cam = Workspace.CurrentCamera
	if not cam then return end
	if not savedCameraType then
		savedCameraType = cam.CameraType
		savedCameraSubject = cam.CameraSubject
		savedCameraCF = cam.CFrame
	end

	local head: BasePart? = nil
	if npcModel then
		local h = npcModel:FindFirstChild("Head", true) or npcModel:FindFirstChild("UpperTorso", true) or npcModel:FindFirstChild("HumanoidRootPart", true)
		if h and h:IsA("BasePart") then
			head = h
		end
	end
	if not head then
		return
	end

	-- Plano medio-corto enfocado ligeramente de 3/4 frente al NPC
	local lookFocus = head.Position + Vector3.new(0, -0.35, 0)
	local fwd = head.CFrame.LookVector
	local right = head.CFrame.RightVector
	local camPos = head.Position + fwd * 5.8 + right * 1.45 + Vector3.new(0, 0.55, 0)
	local targetCF = CFrame.lookAt(camPos, lookFocus)

	cam.CameraType = Enum.CameraType.Scriptable
	if camTween then camTween:Cancel() end
	camTween = TweenService:Create(cam, TweenInfo.new(0.40, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = targetCF,
	})
	camTween:Play()
end

local function restoreCamera()
	local cam = Workspace.CurrentCamera
	if cam and savedCameraType then
		if camTween then camTween:Cancel() end
		if savedCameraCF then
			local backTween = TweenService:Create(cam, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				CFrame = savedCameraCF,
			})
			backTween:Play()
			task.delay(0.32, function()
				if not isOpen and cam then
					cam.CameraType = savedCameraType or Enum.CameraType.Custom
					if savedCameraSubject then
						cam.CameraSubject = savedCameraSubject
					end
				end
			end)
		else
			cam.CameraType = savedCameraType
			if savedCameraSubject then
				cam.CameraSubject = savedCameraSubject
			end
		end
	end
	savedCameraType = nil
	savedCameraSubject = nil
	savedCameraCF = nil
end

local function isTouchDevice(): boolean
	return UserInputService.TouchEnabled or (player:GetAttribute("ForceMobileUI") == true) or (player:GetAttribute("TestTouchEnabled") == true)
end

local function getControlsGuidePages(): { string }
	if isTouchDevice() then
		return {
			"COMBATE EN MÓVIL/TABLET: Toca el botón rojo ATACAR para golpear. Cuando un enemigo brille en AMARILLO, toca el botón azul PARRY justo a tiempo para bloquearlo y aturdirlo. Si brilla en ROJO, es imbloqueable: usa el botón turquesa DASH para esquivar.",
			"EQUIPO Y TIENDAS (MÓVIL): Toca el menú izquierdo (Personaje, Inventario, Armaduras y Misiones) para equiparte. Acércate a los vendedores o al Tablero y toca el botón en pantalla para abrir tiendas y mejorar armas en la Forja. (En PC: Clic Izq, F/Clic Der, Shift, C, B, K y E).",
		}
	else
		return {
			"COMBATE EN PC: Usa [Clic Izquierdo] para atacar y encadenar tu combo. Cuando un enemigo brille en AMARILLO, pulsa [F] o [Clic Derecho] justo a tiempo para hacer Parry y aturdirlo. Si brilla en ROJO, esquiva con [Shift].",
			"EQUIPO Y TIENDAS (PC): Usa [C] Personaje, [B] Inventario y [K] Armaduras para equiparte. Presiona [E] frente a los vendedores de la Plaza y el Tablero de Misiones para comprar, vender o mejorar tu equipo en la Forja. (En Móvil: botones ATACAR, PARRY y DASH).",
		}
	end
end

local function adaptTutorialPlaceholders(rawPages: { string }): { string }
	local guide = getControlsGuidePages()
	local out: { string } = {}
	for _, p in ipairs(rawPages) do
		if p == "__CONTROLS_COMBAT__" then
			table.insert(out, guide[1])
		elseif p == "__CONTROLS_MENUS__" then
			table.insert(out, guide[2])
		else
			table.insert(out, p)
		end
	end
	return out
end

local function updatePrimaryButton()
	local isLast = (pageIdx >= #pages)
	if not isLast then
		primaryLbl.Text = if isTouchDevice() then "Siguiente ▶" else "[E] Siguiente ▶"
		primaryGrad.Color = ColorSequence.new(Color3.fromRGB(238, 178, 52), Color3.fromRGB(168, 106, 18))
		primaryRoot.BackgroundColor3 = Color3.fromRGB(92, 54, 10)
	elseif currentActionKind == "AcceptQuest" then
		primaryLbl.Text = "Aceptar Misión"
		primaryGrad.Color = ColorSequence.new(Color3.fromRGB(48, 198, 102), Color3.fromRGB(24, 126, 62))
		primaryRoot.BackgroundColor3 = Color3.fromRGB(14, 72, 34)
	else
		primaryLbl.Text = finalButtonText
		primaryGrad.Color = ColorSequence.new(Color3.fromRGB(238, 178, 52), Color3.fromRGB(168, 106, 18))
		primaryRoot.BackgroundColor3 = Color3.fromRGB(92, 54, 10)
	end
	pagePill.Text = string.format("%d / %d", pageIdx, math.max(1, #pages))
end

local function showPage(idx: number)
	pageIdx = math.clamp(idx, 1, math.max(1, #pages))
	updatePrimaryButton()
	local fullText = pages[pageIdx] or ""
	typingToken += 1
	local myToken = typingToken
	isTyping = true
	skipTypingRequested = false
	bodyLbl.Text = ""

	task.spawn(function()
		local len = utf8.len(fullText) or #fullText
		local charIndex = 0
		for _, codepoint in utf8.codes(fullText) do
			if typingToken ~= myToken or not isOpen then
				return
			end
			if skipTypingRequested then
				bodyLbl.Text = fullText
				isTyping = false
				return
			end
			charIndex += 1
			-- Construir prefijo seguro en UTF-8 (tildes/ñ)
			local byteEnd = utf8.offset(fullText, charIndex + 1)
			bodyLbl.Text = if byteEnd then string.sub(fullText, 1, byteEnd - 1) else fullText

			if codepoint ~= 32 and (charIndex % 2 == 1) then
				tickSound.PlaybackSpeed = 0.94 + math.random() * 0.16
				tickSound:Play()
			end
			local delayStep = if (codepoint == 46 or codepoint == 44 or codepoint == 33 or codepoint == 63) then 0.055 else 0.020
			task.wait(delayStep)
			if charIndex >= len then
				break
			end
		end
		if typingToken == myToken then
			bodyLbl.Text = fullText
			isTyping = false
		end
	end)
end

local function closeDialog()
	if not isOpen then return end
	isOpen = false
	typingToken += 1
	isTyping = false
	stage.Visible = false
	setBlur(0, 0.28)
	restoreCamera()
	-- Restaurar ProximityPrompts, HUD y controles táctiles
	ProximityPromptService.Enabled = true
	player:SetAttribute("DialogueActive", false)
	player:SetAttribute("HideBottomDock", false)
end

local function onPrimaryPressed()
	if not isOpen then return end
	if isTyping then
		skipTypingRequested = true
		return
	end
	if pageIdx < #pages then
		showPage(pageIdx + 1)
		return
	end
	-- Última página
	if currentActionKind == "AcceptQuest" and currentQuestId then
		Remotes.Get("QuestAction"):FireServer({
			Action = "Accept",
			QuestId = currentQuestId,
		})
	end
	closeDialog()
end

primaryCap.MouseButton1Click:Connect(onPrimaryPressed)
closeCap.MouseButton1Click:Connect(closeDialog)
tapAdvanceBtn.MouseButton1Click:Connect(function()
	if isOpen and isTouchDevice() then
		onPrimaryPressed()
	end
end)
guideCap.MouseButton1Click:Connect(function()
	if not isOpen then return end
	questTitleLbl.Text = "GUÍA DE CONTROLES (PC Y MÓVIL)"
	rewardLbl.Text = ""
	currentActionKind = nil
	finalButtonText = "Entendido"
	pages = getControlsGuidePages()
	showPage(1)
end)

UserInputService.InputBegan:Connect(function(input: InputObject, gp: boolean)
	if not isOpen then return end
	if input.KeyCode == Enum.KeyCode.Escape then
		closeDialog()
	elseif input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.Space then
		if not gp or input.KeyCode == Enum.KeyCode.E then
			onPrimaryPressed()
		end
	end
end)

local function splitTextIntoShortPages(text: string): { string }
	local out: { string } = {}
	local clean = string.gsub(text, "%s+", " ")
	local current = ""
	for sentence in string.gmatch(clean, "[^%.%!%?]+[%.%!%?]*%s*") do
		local trimmed = string.gsub(sentence, "^%s*(.-)%s*$", "%1")
		if trimmed ~= "" then
			if current == "" then
				current = trimmed
			elseif (#current + #trimmed + 1) <= 135 then
				current = current .. " " .. trimmed
			else
				table.insert(out, current)
				current = trimmed
			end
		end
	end
	if current ~= "" then
		table.insert(out, current)
	end
	if #out == 0 then
		table.insert(out, text)
	end
	return out
end

Remotes.Get("QuestDialog").OnClientEvent:Connect(function(data: any)
	if type(data) ~= "table" then return end

	speakerLbl.Text = tostring(data.Speaker or "CANTUÑA")
	subtitleLbl.Text = tostring(data.SpeakerTitle or "HABITANTE DE QUITO")
	questTitleLbl.Text = tostring(data.Title or "")
	rewardLbl.Text = tostring(data.RewardText or "")
	finalButtonText = tostring(data.ButtonText or "Cerrar")
	currentQuestId = if type(data.QuestId) == "string" then data.QuestId else nil
	currentActionKind = if type(data.ActionKind) == "string" then data.ActionKind else nil

	if type(data.Pages) == "table" and #data.Pages > 0 then
		local rawList: { string } = {}
		for _, p in ipairs(data.Pages) do
			table.insert(rawList, tostring(p))
		end
		pages = adaptTutorialPlaceholders(rawList)
	else
		pages = splitTextIntoShortPages(tostring(data.Text or ""))
	end

	-- Mostrar botón rápido "¿Cómo se juega?" siempre que hables con Cantuña
	guideRoot.Visible = (string.upper(speakerLbl.Text) == "CANTUÑA")

	-- Ocultar ProximityPrompts, HUD principal y controles táctiles + enfocar cámara al NPC con Blur suave
	isOpen = true
	ProximityPromptService.Enabled = false
	player:SetAttribute("DialogueActive", true)
	player:SetAttribute("HideBottomDock", true)
	player:SetAttribute("ActiveMenuPanel", "")
	setBlur(8, 0.35)
	focusCameraOnNpc(data.NpcModel)

	stage.Position = UDim2.new(0.5, 0, 1, 20)
	stage.Visible = true
	TweenService:Create(stage, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, 0, 1, -18),
	}):Play()

	showPage(1)
end)

-- Brillo dorado muy tenue (Range = 6) en Cantuña_MissingStone visible ÚNICAMENTE al acercarse (< 12 studs)
RunService.Heartbeat:Connect(function()
	local cc = Workspace:FindFirstChild("CatacombsChamber")
	local stone = cc and (cc:FindFirstChild("Cantuña_MissingStone") or cc:FindFirstChild("Cantuna_MissingStone"))
	if not stone or not stone:IsA("BasePart") then return end
	local rune = stone:FindFirstChild("AncientEngraving") :: BasePart?
	local light = (rune and rune:FindFirstChildOfClass("PointLight")) or stone:FindFirstChildOfClass("PointLight")
	if not light then return end

	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local dist = if root then (root.Position - stone.Position).Magnitude else 999
	light.Range = 6
	if dist < 12 then
		local t = math.clamp(1 - dist / 12, 0, 1)
		if rune then
			rune.Transparency = 0.85 - 0.50 * t
		end
		light.Brightness = 0.75 * t
	else
		if rune then
			rune.Transparency = 0.92
		end
		light.Brightness = 0.15
	end
end)
