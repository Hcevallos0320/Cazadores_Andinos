--!strict
-- TitleAndDeathUI.client.luau — Pantalla de Título Cinematográfica (Mano Demoníaca aplastando
-- el ladrillo con runas incas/españolas en cámara lenta) + Pantalla de Muerte en Quechua
-- ("WAÑURQANKI") con tapiz inca quemándose sobre un infierno discreto (Uku Pacha).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- ============================================================================
-- UTILIDADES
-- ============================================================================

local HUD_GUI_NAMES = {
	"CazadoresHUD",
	"CazadoresModals",
	"ProgressionHUD",
	"ArmorMenuHUD",
	"MissionTrackerHUD",
}

local function setHUDVisible(visible: boolean)
	player:SetAttribute("TitleScreenActive", not visible)
	player:SetAttribute("HideBottomDock", not visible)
	if not visible then
		player:SetAttribute("ActiveMenuPanel", "")
	end
	for _, name in ipairs(HUD_GUI_NAMES) do
		local g = playerGui:FindFirstChild(name)
		if g and g:IsA("ScreenGui") then
			g.Enabled = visible
		end
	end
end

local function setPlayerFrozen(frozen: boolean)
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.Anchored = frozen
	end
	if hum then
		local wsMult = tonumber(player:GetAttribute("WeaponWalkSpeedMult")) or 1
		hum.WalkSpeed = if frozen then 0 else (16 * wsMult)
		hum.JumpPower = if frozen then 0 else 50
	end
end

local function playOneShot2D(soundId: string, volume: number, speed: number, lifetime: number)
	local s = Instance.new("Sound")
	s.SoundId = soundId
	s.Volume = volume
	s.PlaybackSpeed = speed
	s.Parent = SoundService
	s:Play()
	task.delay(lifetime, function()
		if s.Parent then
			s:Destroy()
		end
	end)
end

local function styleTitleHandModel(model: Model)
	for _, d in ipairs(model:GetDescendants()) do
		if not d:IsA("BasePart") then
			continue
		end
		d.Anchored = true
		d.CanCollide = false
		local n = d.Name
		if n == "BrickRunes_Emissive" then
			local sa = d:FindFirstChildOfClass("SurfaceAppearance")
			if sa then sa:Destroy() end
			if d:IsA("MeshPart") then (d :: MeshPart).TextureID = "" end
			d.Color = Color3.fromRGB(255, 110, 28)
			d.Material = Enum.Material.Neon
		elseif not d:FindFirstChildOfClass("SurfaceAppearance") and (not d:IsA("MeshPart") or (d :: MeshPart).TextureID == "") then
			if n == "CantunaBrick" or string.sub(n, 1, 11) == "BrickShard_" then
				d.Color = Color3.fromRGB(122, 102, 86)
				d.Material = Enum.Material.Cobblestone
			elseif n == "Wrist_Cuff_Gold" then
				d.Color = Color3.fromRGB(205, 156, 48)
				d.Material = Enum.Material.Metal
			else
				d.Color = Color3.fromRGB(48, 30, 34)
				d.Material = Enum.Material.Slate
			end
		end
	end
end

-- Construye una banda geométrica andina (patrón tokapu / chakana) en UI
local function buildIncaTapestryBand(parent: Instance, isTop: boolean)
	local band = Instance.new("Frame")
	band.Name = if isTop then "TopTapestryBand" else "BottomTapestryBand"
	band.Size = UDim2.new(1, 0, 0, 56)
	band.Position = if isTop then UDim2.new(0, 0, 0, 0) else UDim2.new(0, 0, 1, -56)
	band.BackgroundColor3 = Color3.fromRGB(58, 12, 16)
	band.BackgroundTransparency = 0.08
	band.BorderSizePixel = 0
	band.Parent = parent

	-- Borde dorado tejido
	local trim = Instance.new("Frame")
	trim.Size = UDim2.new(1, 0, 0, 4)
	trim.Position = if isTop then UDim2.new(0, 0, 1, -4) else UDim2.new(0, 0, 0, 0)
	trim.BackgroundColor3 = Color3.fromRGB(195, 142, 48)
	trim.BorderSizePixel = 0
	trim.Parent = band

	-- Motivos geométricos incas (grecas escalonadas + chakanas)
	local motifCount = 16
	for i = 0, motifCount - 1 do
		local xFrac = (i + 0.5) / motifCount
		local outer = Instance.new("Frame")
		outer.AnchorPoint = Vector2.new(0.5, 0.5)
		outer.Size = UDim2.new(0, 26, 0, 26)
		outer.Position = UDim2.new(xFrac, 0, 0.5, 0)
		outer.Rotation = 45
		outer.BackgroundColor3 = if i % 2 == 0 then Color3.fromRGB(142, 34, 24) else Color3.fromRGB(178, 124, 38)
		outer.BorderSizePixel = 0
		outer.Parent = band

		local inner = Instance.new("Frame")
		inner.AnchorPoint = Vector2.new(0.5, 0.5)
		inner.Size = UDim2.new(0, 12, 0, 12)
		inner.Position = UDim2.new(0.5, 0, 0.5, 0)
		inner.BackgroundColor3 = Color3.fromRGB(28, 10, 12)
		inner.BorderSizePixel = 0
		inner.Parent = outer
	end

	return band
end

-- ============================================================================
-- 1. PANTALLA DE TÍTULO (MANO DEMONÍACA + LADRILLO RÚNICO EN CÁMARA LENTA)
-- ============================================================================

local function runTitleScreen()
	local titleGui = Instance.new("ScreenGui")
	titleGui.Name = "TitleScreenUI"
	titleGui.IgnoreGuiInset = true
	titleGui.ResetOnSpawn = false
	titleGui.DisplayOrder = 80
	titleGui.Parent = playerGui

	-- Viñeta oscura cinematográfica sobre la Basílica en vivo
	local backdrop = Instance.new("Frame")
	backdrop.Size = UDim2.new(1, 0, 1, 0)
	backdrop.BackgroundColor3 = Color3.fromRGB(8, 5, 10)
	backdrop.BackgroundTransparency = 0.42
	backdrop.BorderSizePixel = 0
	backdrop.Parent = titleGui

	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.45, 0.55),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	grad.Parent = backdrop

	-- ViewportFrame 3D transparente para la Mano Demoníaca sosteniendo el Ladrillo Rúnico
	local vp = Instance.new("ViewportFrame")
	vp.Name = "DemonHandViewport"
	vp.Size = UDim2.new(0.56, 0, 0.86, 0)
	vp.Position = UDim2.new(0.44, 0, 0.14, 0)
	vp.BackgroundTransparency = 1
	vp.Ambient = Color3.fromRGB(95, 65, 60)
	vp.LightColor = Color3.fromRGB(255, 175, 115)
	vp.LightDirection = Vector3.new(-0.6, -0.5, -0.8)
	vp.Parent = titleGui

	local vpWorld = Instance.new("WorldModel")
	vpWorld.Parent = vp

	local vpCam = Instance.new("Camera")
	vpCam.FieldOfView = 40
	vpCam.Parent = vp
	vp.CurrentCamera = vpCam

	-- Buscar el prefab 3D exportado de Blender en ReplicatedStorage.Assets
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local props = assets and assets:FindFirstChild("Props")
	local handTpl = (props and props:FindFirstChild("TitleDemonHand"))
		or (assets and assets:FindFirstChild("TitleDemonHand"))

	local handModel: Model? = nil
	local brickPart: BasePart? = nil
	local runesPart: BasePart? = nil
	local shards: { BasePart } = {}
	local fingerParts: { { Part: BasePart, BaseCF: CFrame, Dir: Vector3, RotAxis: Vector3 } } = {}
	local handBasePivot = CFrame.identity

	if handTpl and handTpl:IsA("Model") then
		local clone = handTpl:Clone()
		clone.Name = "TitleDemonHand_Active"
		styleTitleHandModel(clone)
		clone.Parent = vpWorld
		handModel = clone

		-- Centrar frente a la cámara del ViewportFrame
		local bCF, bSize = clone:GetBoundingBox()
		clone:PivotTo(CFrame.new(-bCF.Position) * clone:GetPivot())
		handBasePivot = clone:GetPivot()
		local dist = math.max(bSize.X, bSize.Y, bSize.Z) * 1.55
		vpCam.CFrame = CFrame.lookAt(Vector3.new(dist * 0.18, dist * 0.12, dist), Vector3.new(0, 0.1, 0))

		for _, d in ipairs(clone:GetDescendants()) do
			if not d:IsA("BasePart") then
				continue
			end
			if d.Name == "CantunaBrick" then
				brickPart = d
			elseif d.Name == "BrickRunes_Emissive" then
				runesPart = d
			elseif string.sub(d.Name, 1, 11) == "BrickShard_" then
				d.Transparency = 1
				table.insert(shards, d)
			elseif string.find(d.Name, "Index", 1, true)
				or string.find(d.Name, "Middle", 1, true)
				or string.find(d.Name, "Ring", 1, true)
				or string.find(d.Name, "Pinky", 1, true)
				or string.find(d.Name, "Thumb", 1, true)
			then
				local toCenter = (Vector3.new(0, 0.25, 0) - d.Position)
				local dir = if toCenter.Magnitude > 0.05 then toCenter.Unit else Vector3.new(0, -1, 0)
				local isThumb = string.find(d.Name, "Thumb", 1, true) ~= nil
				table.insert(fingerParts, {
					Part = d,
					BaseCF = d.CFrame,
					Dir = dir,
					RotAxis = if isThumb then Vector3.new(0, 0.5, -0.8) else Vector3.new(1, 0, 0),
				})
			end
		end
	end

	-- Fallback 2D estilizado si TitleDemonHand.fbx aún no se importó en Studio
	local fallbackBrick: Frame? = nil
	if not handModel then
		local card = Instance.new("Frame")
		card.Name = "FallbackRunicBrick"
		card.AnchorPoint = Vector2.new(0.5, 0.5)
		card.Size = UDim2.new(0, 290, 0, 148)
		card.Position = UDim2.new(0.72, 0, 0.54, 0)
		card.Rotation = -4
		card.BackgroundColor3 = Color3.fromRGB(82, 66, 56)
		card.BorderSizePixel = 0
		card.Parent = titleGui
		Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)
		local st = Instance.new("UIStroke")
		st.Color = Color3.fromRGB(235, 118, 38)
		st.Thickness = 2.5
		st.Parent = card

		local runeLbl = Instance.new("TextLabel")
		runeLbl.Size = UDim2.new(1, 0, 1, 0)
		runeLbl.BackgroundTransparency = 1
		runeLbl.Font = Enum.Font.Antique
		runeLbl.TextSize = 54
		runeLbl.TextColor3 = Color3.fromRGB(255, 145, 55)
		runeLbl.Text = "❖  |  ✟"
		runeLbl.Parent = card

		fallbackBrick = card
	end

	-- Panel izquierdo: Título épico + Subtítulo + Botón JUGAR
	local leftCol = Instance.new("Frame")
	leftCol.Name = "TitleMenuColumn"
	leftCol.Size = UDim2.new(0.46, 0, 0.65, 0)
	leftCol.Position = UDim2.new(0.06, 0, 0.18, 0)
	leftCol.BackgroundTransparency = 1
	leftCol.Parent = titleGui

	local subtitleTop = Instance.new("TextLabel")
	subtitleTop.Size = UDim2.new(1, 0, 0, 24)
	subtitleTop.Position = UDim2.new(0, 0, 0, 18)
	subtitleTop.BackgroundTransparency = 1
	subtitleTop.TextXAlignment = Enum.TextXAlignment.Left
	subtitleTop.Font = Enum.Font.GothamBold
	subtitleTop.TextSize = 14
	subtitleTop.TextColor3 = Color3.fromRGB(220, 165, 78)
	subtitleTop.Text = "QUITO  •  LEYENDAS DE LAS SOMBRAS"
	subtitleTop.Parent = leftCol

	local mainTitle = Instance.new("TextLabel")
	mainTitle.Size = UDim2.new(1, 0, 0, 118)
	mainTitle.Position = UDim2.new(0, 0, 0, 46)
	mainTitle.BackgroundTransparency = 1
	mainTitle.TextXAlignment = Enum.TextXAlignment.Left
	mainTitle.TextYAlignment = Enum.TextYAlignment.Top
	mainTitle.TextWrapped = true
	mainTitle.Font = Enum.Font.Antique
	mainTitle.TextSize = 56
	mainTitle.TextColor3 = Color3.fromRGB(246, 232, 206)
	mainTitle.TextStrokeColor3 = Color3.fromRGB(95, 18, 18)
	mainTitle.TextStrokeTransparency = 0.2
	mainTitle.Text = "CAZADORES ANDINOS"
	mainTitle.Parent = leftCol

	local subBasilica = Instance.new("TextLabel")
	subBasilica.Size = UDim2.new(1, 0, 0, 32)
	subBasilica.Position = UDim2.new(0, 0, 0, 168)
	subBasilica.BackgroundTransparency = 1
	subBasilica.TextXAlignment = Enum.TextXAlignment.Left
	subBasilica.Font = Enum.Font.Antique
	subBasilica.TextSize = 26
	subBasilica.TextColor3 = Color3.fromRGB(215, 62, 54)
	subBasilica.Text = "LA BASÍLICA"
	subBasilica.Parent = leftCol

	local playBtn = Instance.new("TextButton")
	playBtn.Name = "PlayButton"
	playBtn.Size = UDim2.new(0, 260, 0, 58)
	playBtn.Position = UDim2.new(0, 0, 0, 240)
	playBtn.BackgroundColor3 = Color3.fromRGB(132, 22, 26)
	playBtn.AutoButtonColor = false
	playBtn.Font = Enum.Font.GothamBold
	playBtn.TextSize = 22
	playBtn.TextColor3 = Color3.fromRGB(255, 236, 198)
	playBtn.Text = "J U G A R"
	playBtn.Parent = leftCol
	Instance.new("UICorner", playBtn).CornerRadius = UDim.new(0, 8)
	local btnStroke = Instance.new("UIStroke")
	btnStroke.Color = Color3.fromRGB(225, 172, 74)
	btnStroke.Thickness = 2
	btnStroke.Parent = playBtn

	playBtn.MouseEnter:Connect(function()
		TweenService:Create(playBtn, TweenInfo.new(0.18), {
			BackgroundColor3 = Color3.fromRGB(168, 30, 34),
		}):Play()
	end)
	playBtn.MouseLeave:Connect(function()
		TweenService:Create(playBtn, TweenInfo.new(0.18), {
			BackgroundColor3 = Color3.fromRGB(132, 22, 26),
		}):Play()
	end)

	local flashOverlay = Instance.new("Frame")
	flashOverlay.Size = UDim2.new(1, 0, 1, 0)
	flashOverlay.BackgroundColor3 = Color3.fromRGB(255, 120, 40)
	flashOverlay.BackgroundTransparency = 1
	flashOverlay.BorderSizePixel = 0
	flashOverlay.ZIndex = 20
	flashOverlay.Parent = titleGui

	local fadeBlack = Instance.new("Frame")
	fadeBlack.Size = UDim2.new(1, 0, 1, 0)
	fadeBlack.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	fadeBlack.BackgroundTransparency = 1
	fadeBlack.BorderSizePixel = 0
	fadeBlack.ZIndex = 25
	fadeBlack.Parent = titleGui

	-- Ocultar HUD y congelar personaje mientras está el título
	setHUDVisible(false)
	task.defer(function()
		setPlayerFrozen(true)
	end)
	local charConn = player.CharacterAdded:Connect(function()
		task.wait(0.1)
		if titleGui.Parent then
			setPlayerFrozen(true)
		end
	end)

	-- Cámara cinemática apuntando a la Basílica + Volcán de fondo
	local cam = Workspace.CurrentCamera
	local basilicaLook = Vector3.new(0, 72, -135)
	local staticWorld = Workspace:FindFirstChild("StaticWorld")
	local bas = staticWorld and staticWorld:FindFirstChild("01_Basilica")
	if bas and bas:IsA("Model") then
		local bCF = bas:GetBoundingBox()
		basilicaLook = bCF.Position + Vector3.new(0, 28, 0)
	end

	local inTitle = true
	local crushing = false
	local t0 = os.clock()

	local renderConn: RBXScriptConnection? = nil
	renderConn = RunService.RenderStepped:Connect(function()
		if not inTitle then
			return
		end
		local now = os.clock() - t0
		if cam then
			cam.CameraType = Enum.CameraType.Scriptable
			local orbitX = math.sin(now * 0.22) * 18
			local orbitY = 24 + math.sin(now * 0.35) * 3.5
			local camPos = Vector3.new(orbitX, orbitY, 138)
			cam.CFrame = CFrame.lookAt(camPos, basilicaLook)
		end

		if not crushing and handModel then
			local bob = math.sin(now * 1.6) * 0.045
			local sway = math.sin(now * 0.9) * math.rad(3.5)
			handModel:PivotTo(handBasePivot * CFrame.new(0, bob, 0) * CFrame.Angles(0, sway, math.sin(now * 1.1) * math.rad(1.5)))
			if runesPart then
				local pulse = 0.5 + 0.5 * math.sin(now * 3.2)
				runesPart.Color = Color3.fromRGB(255, math.floor(85 + pulse * 80), math.floor(20 + pulse * 30))
			end
		end
	end)

	-- Al presionar JUGAR -> La mano demoníaca aplasta el ladrillo rúnico en ligera cámara lenta
	playBtn.MouseButton1Click:Connect(function()
		if crushing then
			return
		end
		crushing = true
		playBtn.Active = false

		-- Ocultar menú izquierdo suavemente para dar protagonismo a la mano aplastando el ladrillo
		TweenService:Create(leftCol, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.new(-0.35, 0, 0.18, 0),
		}):Play()

		-- Sonido grave de presión de piedra
		playOneShot2D("rbxassetid://9114221580", 0.85, 0.65, 2.5)

		-- FASE 1 (0.58 s): Los dedos se cierran con fuerza sobre el ladrillo + temblor + brillo rúnico
		local squeezeStart = os.clock()
		local squeezeDur = 0.58
		while os.clock() - squeezeStart < squeezeDur do
			local p = math.clamp((os.clock() - squeezeStart) / squeezeDur, 0, 1)
			local ease = p * p
			local shake = Vector3.new((math.random() - 0.5) * 0.08 * ease, (math.random() - 0.5) * 0.08 * ease, 0)

			if handModel then
				for _, f in ipairs(fingerParts) do
					local inward = f.Dir * (0.24 * ease)
					local curl = CFrame.fromAxisAngle(f.RotAxis, math.rad(28 * ease))
					f.Part.CFrame = f.BaseCF * curl + inward
				end
				if brickPart then
					brickPart.CFrame = brickPart.CFrame + shake * 0.35
				end
				if runesPart then
					runesPart.Color = Color3.fromRGB(255, math.floor(170 + 85 * ease), math.floor(60 + 120 * ease))
				end
			elseif fallbackBrick then
				fallbackBrick.Rotation = -4 + (math.random() - 0.5) * 8 * ease
				fallbackBrick.Size = UDim2.new(0, math.floor(290 - 26 * ease), 0, math.floor(148 - 14 * ease))
			end
			RunService.RenderStepped:Wait()
		end

		-- IMPACTO Y FRACTURA EN LIGERA CÁMARA LENTA (0.55x)
		playOneShot2D("rbxassetid://12222253", 0.9, 0.52, 2.5)
		flashOverlay.BackgroundTransparency = 0.45
		TweenService:Create(flashOverlay, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 1,
		}):Play()

		-- Preparar explosión en cámara lenta de los 8 fragmentos 3D
		type ShardMotion = { Part: BasePart, Vel: Vector3, Spin: Vector3 }
		local shardMotions: { ShardMotion } = {}

		if handModel then
			if brickPart then brickPart.Transparency = 1 end
			if runesPart then runesPart.Transparency = 1 end
			for i, sh in ipairs(shards) do
				sh.Transparency = 0
				local angle = (i / math.max(1, #shards)) * math.pi * 2
				local vel = Vector3.new(
					math.cos(angle) * (1.8 + math.random() * 1.4),
					0.9 + math.random() * 1.6,
					1.6 + math.random() * 1.5
				)
				local spin = Vector3.new(math.random(-5, 5), math.random(-5, 5), math.random(-5, 5))
				table.insert(shardMotions, { Part = sh, Vel = vel, Spin = spin })
			end
		elseif fallbackBrick then
			fallbackBrick.Visible = false
		end

		-- Chispas de runas 2D en cámara lenta
		for i = 1, 16 do
			local sp = Instance.new("Frame")
			sp.AnchorPoint = Vector2.new(0.5, 0.5)
			sp.Size = UDim2.new(0, math.random(5, 11), 0, math.random(5, 11))
			sp.Position = UDim2.new(0.72, 0, 0.54, 0)
			sp.Rotation = math.random(0, 90)
			sp.BackgroundColor3 = if i % 2 == 0 then Color3.fromRGB(255, 130, 42) else Color3.fromRGB(165, 135, 110)
			sp.BorderSizePixel = 0
			sp.ZIndex = 18
			sp.Parent = titleGui
			local ang = math.rad(math.random(0, 360))
			local rad = math.random(120, 320)
			TweenService:Create(sp, TweenInfo.new(1.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Position = UDim2.new(0.72, math.floor(math.cos(ang) * rad), 0.54, math.floor(math.sin(ang) * rad) + 45),
				Rotation = sp.Rotation + math.random(-180, 180),
				BackgroundTransparency = 1,
			}):Play()
		end

		-- Simular 1.05 s de dispersión de fragmentos en cámara lenta (escala de tiempo 0.48x)
		local slowStart = os.clock()
		local slowDur = 1.05
		local lastT = slowStart
		while os.clock() - slowStart < slowDur do
			local nowT = os.clock()
			local dt = (nowT - lastT) * 0.48 -- ligera cámara lenta cinematográfica
			lastT = nowT
			for _, m in ipairs(shardMotions) do
				m.Vel += Vector3.new(0, -3.2 * dt, 0)
				m.Part.CFrame = m.Part.CFrame * CFrame.Angles(m.Spin.X * dt, m.Spin.Y * dt, m.Spin.Z * dt) + (m.Vel * dt)
			end
			RunService.RenderStepped:Wait()
		end

		-- Fade negro suave y entrega de control al jugador en la Zona Segura
		local fadeIn = TweenService:Create(fadeBlack, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			BackgroundTransparency = 0,
		})
		fadeIn:Play()
		fadeIn.Completed:Wait()

		inTitle = false
		if renderConn then
			renderConn:Disconnect()
			renderConn = nil
		end
		charConn:Disconnect()

		if cam then
			cam.CameraType = Enum.CameraType.Custom
			cam.FieldOfView = 70
			local ch = player.Character
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			if hum then
				cam.CameraSubject = hum
			end
		end

		setPlayerFrozen(false)
		setHUDVisible(true)
		backdrop.Visible = false
		vp.Visible = false
		leftCol.Visible = false

		local fadeOut = TweenService:Create(fadeBlack, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 1,
		})
		fadeOut:Play()
		fadeOut.Completed:Wait()
		titleGui:Destroy()
	end)
end

-- ============================================================================
-- 2. PANTALLA DE MUERTE QUECHUA ("WAÑURQANKI") — TAPIZ INCA QUEMÁNDOSE
-- ============================================================================

local function setupDeathScreen()
	local deathGui = Instance.new("ScreenGui")
	deathGui.Name = "DeathScreenQuechuaUI"
	deathGui.IgnoreGuiInset = true
	deathGui.ResetOnSpawn = false
	deathGui.DisplayOrder = 90
	deathGui.Enabled = false
	deathGui.Parent = playerGui

	-- Capa 1: Infierno discreto (Uku Pacha) — carbón oscuro con resplandor de brasa sutil abajo
	local infernoBg = Instance.new("Frame")
	infernoBg.Name = "DiscreetInfernoBG"
	infernoBg.Size = UDim2.new(1, 0, 1, 0)
	infernoBg.BackgroundColor3 = Color3.fromRGB(14, 6, 7)
	infernoBg.BackgroundTransparency = 1
	infernoBg.BorderSizePixel = 0
	infernoBg.Parent = deathGui

	local infernoGrad = Instance.new("UIGradient")
	infernoGrad.Rotation = 90
	infernoGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0.0, Color3.fromRGB(8, 4, 6)),
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(24, 8, 9)),
		ColorSequenceKeypoint.new(0.88, Color3.fromRGB(68, 18, 12)),
		ColorSequenceKeypoint.new(1.0, Color3.fromRGB(115, 34, 14)),
	})
	infernoGrad.Parent = infernoBg

	-- Capa 2: Brasas discretas flotando hacia arriba
	local emberLayer = Instance.new("Frame")
	emberLayer.Size = UDim2.new(1, 0, 1, 0)
	emberLayer.BackgroundTransparency = 1
	emberLayer.ZIndex = 2
	emberLayer.Parent = deathGui

	type Ember = { Frame: Frame, X: number, Y: number, Speed: number, Drift: number, Phase: number }
	local embers: { Ember } = {}
	for i = 1, 22 do
		local e = Instance.new("Frame")
		local sz = math.random(3, 6)
		e.Size = UDim2.new(0, sz, 0, sz)
		e.BackgroundColor3 = if i % 3 == 0 then Color3.fromRGB(255, 165, 55) else Color3.fromRGB(225, 72, 28)
		e.BackgroundTransparency = 0.25
		e.BorderSizePixel = 0
		e.Rotation = 45
		e.Parent = emberLayer
		table.insert(embers, {
			Frame = e,
			X = math.random(),
			Y = math.random(),
			Speed = 0.08 + math.random() * 0.14,
			Drift = 0.015 + math.random() * 0.025,
			Phase = math.random() * math.pi * 2,
		})
	end

	-- Capa 3: Tapiz Inca que se consume/quema desde el centro revelando el infierno discreto
	local tapestryLeft = Instance.new("Frame")
	tapestryLeft.Name = "BurningTapestryLeft"
	tapestryLeft.Size = UDim2.new(0.5, 0, 1, 0)
	tapestryLeft.Position = UDim2.new(0, 0, 0, 0)
	tapestryLeft.BackgroundColor3 = Color3.fromRGB(48, 12, 14)
	tapestryLeft.BackgroundTransparency = 0.12
	tapestryLeft.BorderSizePixel = 0
	tapestryLeft.ZIndex = 4
	tapestryLeft.Parent = deathGui

	local burnEdgeLeft = Instance.new("Frame")
	burnEdgeLeft.Size = UDim2.new(0, 8, 1, 0)
	burnEdgeLeft.Position = UDim2.new(1, -6, 0, 0)
	burnEdgeLeft.BackgroundColor3 = Color3.fromRGB(255, 125, 32)
	burnEdgeLeft.BorderSizePixel = 0
	burnEdgeLeft.ZIndex = 5
	burnEdgeLeft.Parent = tapestryLeft

	local tapestryRight = Instance.new("Frame")
	tapestryRight.Name = "BurningTapestryRight"
	tapestryRight.Size = UDim2.new(0.5, 0, 1, 0)
	tapestryRight.Position = UDim2.new(0.5, 0, 0, 0)
	tapestryRight.BackgroundColor3 = Color3.fromRGB(48, 12, 14)
	tapestryRight.BackgroundTransparency = 0.12
	tapestryRight.BorderSizePixel = 0
	tapestryRight.ZIndex = 4
	tapestryRight.Parent = deathGui

	local burnEdgeRight = Instance.new("Frame")
	burnEdgeRight.Size = UDim2.new(0, 8, 1, 0)
	burnEdgeRight.Position = UDim2.new(0, -2, 0, 0)
	burnEdgeRight.BackgroundColor3 = Color3.fromRGB(255, 125, 32)
	burnEdgeRight.BorderSizePixel = 0
	burnEdgeRight.ZIndex = 5
	burnEdgeRight.Parent = tapestryRight

	-- Bandas de tapiz geométrico inca arriba y abajo (enmarcan toda la pantalla)
	local topBand = buildIncaTapestryBand(deathGui, true)
	topBand.ZIndex = 6
	local botBand = buildIncaTapestryBand(deathGui, false)
	botBand.ZIndex = 6

	-- Capa 4: Texto Quechua "WAÑURQANKI" ("Moriste")
	local quechuaTitle = Instance.new("TextLabel")
	quechuaTitle.Name = "QuechuaDeathText"
	quechuaTitle.AnchorPoint = Vector2.new(0.5, 0.5)
	quechuaTitle.Size = UDim2.new(0.9, 0, 0, 110)
	quechuaTitle.Position = UDim2.new(0.5, 0, 0.46, 0)
	quechuaTitle.BackgroundTransparency = 1
	quechuaTitle.Font = Enum.Font.Antique
	quechuaTitle.TextSize = 72
	quechuaTitle.TextColor3 = Color3.fromRGB(215, 42, 36)
	quechuaTitle.TextStrokeColor3 = Color3.fromRGB(220, 155, 52)
	quechuaTitle.TextStrokeTransparency = 0.55
	quechuaTitle.TextTransparency = 1
	quechuaTitle.Text = "W A Ñ U R Q A N K I"
	quechuaTitle.ZIndex = 10
	quechuaTitle.Parent = deathGui

	local subText = Instance.new("TextLabel")
	subText.AnchorPoint = Vector2.new(0.5, 0.5)
	subText.Size = UDim2.new(0.8, 0, 0, 30)
	subText.Position = UDim2.new(0.5, 0, 0.57, 0)
	subText.BackgroundTransparency = 1
	subText.Font = Enum.Font.GothamMedium
	subText.TextSize = 15
	subText.TextColor3 = Color3.fromRGB(218, 186, 138)
	subText.TextTransparency = 1
	subText.Text = "HAS CAÍDO EN LAS SOMBRAS DE QUITO"
	subText.ZIndex = 10
	subText.Parent = deathGui

	local emberConn: RBXScriptConnection? = nil

	local function showDeathOverlay()
		player:SetAttribute("ActiveMenuPanel", "")
		-- Si La Dama Tapada está mostrando su cinemática de terror (1.8 s), esperar a que termine
		local damaGui = playerGui:FindFirstChild("DamaTapadaCinematicUI")
		if damaGui and damaGui:IsA("ScreenGui") and damaGui.Enabled then
			task.wait(1.85)
		end

		deathGui.Enabled = true
		infernoBg.BackgroundTransparency = 1
		quechuaTitle.TextTransparency = 1
		quechuaTitle.TextSize = 62
		subText.TextTransparency = 1

		-- Reiniciar paneles del tapiz quemándose desde el centro
		tapestryLeft.Size = UDim2.new(0.5, 0, 1, 0)
		tapestryLeft.Position = UDim2.new(0, 0, 0, 0)
		tapestryLeft.BackgroundTransparency = 0.14
		tapestryRight.Size = UDim2.new(0.5, 0, 1, 0)
		tapestryRight.Position = UDim2.new(0.5, 0, 0, 0)
		tapestryRight.BackgroundTransparency = 0.14

		playOneShot2D("rbxassetid://9114221580", 0.75, 0.5, 3.2)

		TweenService:Create(infernoBg, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 0.12,
		}):Play()

		-- Quemado progresivo del tapiz inca hacia los bordes revelando el infierno discreto
		TweenService:Create(tapestryLeft, TweenInfo.new(2.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
			Size = UDim2.new(0.11, 0, 1, 0),
			BackgroundTransparency = 0.35,
		}):Play()
		TweenService:Create(tapestryRight, TweenInfo.new(2.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
			Size = UDim2.new(0.11, 0, 1, 0),
			Position = UDim2.new(0.89, 0, 0, 0),
			BackgroundTransparency = 0.35,
		}):Play()

		-- Aparición solemne de "WAÑURQANKI"
		TweenService:Create(quechuaTitle, TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			TextTransparency = 0,
			TextSize = 76,
		}):Play()
		task.delay(0.45, function()
			if deathGui.Enabled then
				TweenService:Create(subText, TweenInfo.new(0.9), { TextTransparency = 0.15 }):Play()
			end
		end)

		if emberConn then
			emberConn:Disconnect()
		end
		emberConn = RunService.RenderStepped:Connect(function(dt: number)
			local t = os.clock()
			for _, em in ipairs(embers) do
				em.Y -= em.Speed * dt
				if em.Y < -0.05 then
					em.Y = 1.05
					em.X = math.random()
				end
				local xPos = em.X + math.sin(t * 2.2 + em.Phase) * em.Drift
				em.Frame.Position = UDim2.new(xPos, 0, em.Y, 0)
			end
		end)
	end

	local function hideDeathOverlay()
		if not deathGui.Enabled then
			return
		end
		if emberConn then
			emberConn:Disconnect()
			emberConn = nil
		end
		TweenService:Create(infernoBg, TweenInfo.new(0.55), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(quechuaTitle, TweenInfo.new(0.45), { TextTransparency = 1 }):Play()
		TweenService:Create(subText, TweenInfo.new(0.45), { TextTransparency = 1 }):Play()
		task.delay(0.58, function()
			deathGui.Enabled = false
		end)
	end

	local function bindCharacter(char: Model)
		hideDeathOverlay()
		local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
		if hum then
			hum.Died:Connect(function()
				task.spawn(showDeathOverlay)
			end)
		end
	end

	player.CharacterAdded:Connect(bindCharacter)
	if player.Character then
		task.spawn(bindCharacter, player.Character)
	end
end

-- ============================================================================
-- ARRANQUE
-- ============================================================================
setupDeathScreen()
task.defer(runTitleScreen)
