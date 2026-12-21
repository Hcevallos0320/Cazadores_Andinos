--!strict
-- ShowcaseClient.client.luau — MODO SHOWCASE CINEMATOGRÁFICO + TOUR INTERACTIVO (F8)
--   • Tráiler automático (16:9 ~50 s / 9:16 TikTok ~33 s) con cámaras Catmull-Rom sobre RenderStep
--   • Tour interactivo (ZONAS DE QUITO | BESTIARIO) con vuelo suave + órbita pendular
--   • Tarjetas editoriales animadas, letterbox, máscaras 9:16 con zonas seguras de TikTok, DoF, viñeta
--   • Restauración total al salir (Esc / fin del tráiler). Lore: SOLO Quito, nunca otro volcán/ciudad.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local Audio = require(script.Parent:WaitForChild("Controllers"):WaitForChild("ShowcaseAudioController"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera = Workspace.CurrentCamera :: Camera
local control = Remotes.Get("ShowcaseControl")

-- ============================================================================
-- TIPOS Y ESTADO
-- ============================================================================
type CardTag = { string }
type CardData = { Title: string, Body: string, Tags: { CardTag } }

type Plan = {
	Id: string,
	Dur: number,
	Fov: number,
	FovEnd: number?,
	Sample: (u: number, tiktok: boolean) -> (Vector3, Vector3),
	DipIn: boolean?,
	Env: string?,
	Swell: boolean?,
	Card: CardData?,
	CardAt: number?,
	CardHold: number?,
	OnStart: (() -> ())?,
	TelegraphAt: number?,
	TelegraphModel: (() -> Model?)?,
	SummonModel: (() -> Model?)?,
	SummonAt: number?,
	Closing: boolean?,
}

type Current = { Plan: Plan, T0: number, Loop: boolean }

local fmt = "16:9" -- "16:9" | "9:16"
local mode = "None" -- "None" | "Menu" | "Trailer" | "Tour"
local active = false
local token = 0
local cardToken = 0
local current: Current? = nil
local lastSafe: Vector3? = nil
local lastCamPos = Vector3.zero
local lastCamFocus = Vector3.zero
local blend: { Pos: Vector3, Focus: Vector3, T0: number, Dur: number }? = nil
local uiHidden = false

local savedCamType: Enum.CameraType = Enum.CameraType.Custom
local savedFov = 70
local savedGuis: { [ScreenGui]: boolean } = {}
local savedBillboards: { [BillboardGui]: boolean } = {}
local savedCore: { [Enum.CoreGuiType]: boolean } = {}
local hudConn: RBXScriptConnection? = nil
local billboardConn: RBXScriptConnection? = nil
local dof: DepthOfFieldEffect? = nil
local bloom: BloomEffect? = nil

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true
rayParams.RespectCanCollide = true

local function px(f: number): number
	return math.floor(camera.ViewportSize.Y * f + 0.5)
end

-- ============================================================================
-- UI BASE
-- ============================================================================
local ui = Instance.new("ScreenGui")
ui.Name = "ShowcaseUI"
ui.ResetOnSpawn = false
ui.IgnoreGuiInset = true
ui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ui.DisplayOrder = 100
ui.Parent = playerGui

local GOLD = Color3.fromRGB(224, 178, 68)
local GOLD_LIGHT = Color3.fromRGB(250, 224, 140)

local function newFrame(parent: Instance, name: string, z: number): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.ZIndex = z
	f.Parent = parent
	return f
end

-- Marco seguro (16:9 = pantalla completa | 9:16 = franja central con UIAspectRatioConstraint 0.5625)
local safeRoot = newFrame(ui, "SafeRoot", 65)
safeRoot.AnchorPoint = Vector2.new(0.5, 0.5)
safeRoot.Position = UDim2.fromScale(0.5, 0.5)
safeRoot.Size = UDim2.fromScale(1, 1)
local aspect = Instance.new("UIAspectRatioConstraint")
aspect.AspectRatio = 0.5625
aspect.AspectType = Enum.AspectType.FitWithinMaxSize
aspect.DominantAxis = Enum.DominantAxis.Height

local function newBlack(name: string, z: number): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = Color3.new(0, 0, 0)
	f.BorderSizePixel = 0
	f.ZIndex = z
	f.Visible = false
	f.Parent = ui
	return f
end

local barTop = newBlack("LetterboxTop", 30)
barTop.Size = UDim2.new(1, 0, 0, 0)
local barBottom = newBlack("LetterboxBottom", 30)
barBottom.AnchorPoint = Vector2.new(0, 1)
barBottom.Position = UDim2.fromScale(0, 1)
barBottom.Size = UDim2.new(1, 0, 0, 0)
local maskL = newBlack("MaskLeft", 31)
local maskR = newBlack("MaskRight", 31)
local overlay = newBlack("FadeOverlay", 60)
overlay.Size = UDim2.fromScale(1, 1)
overlay.BackgroundTransparency = 1
overlay.Visible = true

-- Viñeta suave en los bordes (4 degradados)
local vignette = newFrame(ui, "Vignette", 25)
vignette.Size = UDim2.fromScale(1, 1)
vignette.Visible = false
do
	local function edge(anchor: Vector2, pos: UDim2, size: UDim2, rot: number)
		local f = Instance.new("Frame")
		f.AnchorPoint = anchor
		f.Position = pos
		f.Size = size
		f.BackgroundColor3 = Color3.new(0, 0, 0)
		f.BorderSizePixel = 0
		f.ZIndex = 25
		local g = Instance.new("UIGradient")
		g.Rotation = rot
		g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.38), NumberSequenceKeypoint.new(1, 1) })
		g.Parent = f
		f.Parent = vignette
	end
	edge(Vector2.new(0, 0), UDim2.fromScale(0, 0), UDim2.fromScale(0.16, 1), 0)
	edge(Vector2.new(1, 0), UDim2.fromScale(1, 0), UDim2.fromScale(0.16, 1), 180)
	edge(Vector2.new(0, 0), UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.2), 90)
	edge(Vector2.new(0, 1), UDim2.fromScale(0, 1), UDim2.fromScale(1, 0.2), 270)
end

local function fadeOverlay(toTransparency: number, t: number)
	TweenService:Create(overlay, TweenInfo.new(t, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
		BackgroundTransparency = toTransparency,
	}):Play()
end

local function updateMasks()
	if fmt == "9:16" and active then
		local ap, as = safeRoot.AbsolutePosition, safeRoot.AbsoluteSize
		maskL.Visible = true
		maskR.Visible = true
		maskL.Position = UDim2.fromOffset(0, 0)
		maskL.Size = UDim2.new(0, math.max(0, ap.X), 1, 0)
		maskR.Position = UDim2.fromOffset(ap.X + as.X, 0)
		maskR.Size = UDim2.new(1, -(ap.X + as.X), 1, 0)
	else
		maskL.Visible = false
		maskR.Visible = false
	end
end

local function applyFormatLayout(animate: boolean)
	if fmt == "9:16" then
		aspect.Parent = safeRoot
		barTop.Visible = false
		barBottom.Visible = false
	else
		aspect.Parent = nil
		barTop.Visible = true
		barBottom.Visible = true
		local t = if animate then 1.0 else 0
		TweenService:Create(barTop, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.new(1, 0, 0.085, 0) }):Play()
		TweenService:Create(barBottom, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.new(1, 0, 0.085, 0) }):Play()
	end
end

local function hideLetterbox()
	barTop.Size = UDim2.new(1, 0, 0, 0)
	barBottom.Size = UDim2.new(1, 0, 0, 0)
	barTop.Visible = false
	barBottom.Visible = false
	maskL.Visible = false
	maskR.Visible = false
	aspect.Parent = nil
end

-- ============================================================================
-- TARJETAS DE INFORMACIÓN (estética editorial, sin cajones pesados)
-- ============================================================================
local cardGroup: CanvasGroup? = nil

local function clearCard(animated: boolean)
	local g = cardGroup
	cardGroup = nil
	if g then
		if animated then
			TweenService:Create(g, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { GroupTransparency = 1 }):Play()
			task.delay(0.5, function()
				g:Destroy()
			end)
		else
			g:Destroy()
		end
	end
end

local function showCard(data: CardData, hold: number)
	cardToken += 1
	local my = cardToken
	clearCard(false)
	Audio.CardSfx()

	local tt = (fmt == "9:16")
	local vp = camera.ViewportSize
	local frameW = if tt then vp.Y * 0.5625 else vp.X
	local cardW = if tt then frameW * 0.74 else math.min(frameW * 0.34, 600)
	local titleSize = px(if tt then 0.034 else 0.040)
	local bodySize = px(if tt then 0.0215 else 0.0225)
	local tagSize = px(if tt then 0.0175 else 0.0165)
	local pad = px(0.016)
	local lineW = math.max(2, px(0.0032))
	local innerX = lineW + pad
	local innerW = cardW - innerX - pad

	local titleB = TextService:GetTextSize(data.Title, titleSize, Enum.Font.Fondamento, Vector2.new(innerW, 2000))
	local bodyB = TextService:GetTextSize(data.Body, bodySize, Enum.Font.MontserratMedium, Vector2.new(innerW, 2000))
	local tagRowH = tagSize + px(0.010)
	local gapA = px(0.010)
	local gapB = px(0.014)
	local totalH = pad + titleB.Y + gapA + bodyB.Y + gapB + #data.Tags * tagRowH + pad

	local g = Instance.new("CanvasGroup")
	g.Name = "InfoCard"
	g.BackgroundTransparency = 1
	g.GroupTransparency = 1
	g.ZIndex = 40
	g.Size = UDim2.fromOffset(cardW, totalH)
	if tt then
		g.AnchorPoint = Vector2.new(0.5, 1)
		g.Position = UDim2.fromScale(0.46, 0.76) -- zonas seguras TikTok: 15% arriba, 22% abajo, 14% derecha
	else
		g.AnchorPoint = Vector2.new(0, 1)
		g.Position = UDim2.fromScale(0.07, 0.855)
	end
	g.Parent = safeRoot
	cardGroup = g

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(6, 6, 10)
	bg.BorderSizePixel = 0
	bg.ZIndex = 40
	local bgGrad = Instance.new("UIGradient")
	bgGrad.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.28), NumberSequenceKeypoint.new(0.7, 0.62), NumberSequenceKeypoint.new(1, 1) })
	bgGrad.Parent = bg
	bg.Parent = g

	local line = Instance.new("Frame")
	line.Size = UDim2.new(0, lineW, 0, 0)
	line.BackgroundColor3 = GOLD
	line.BorderSizePixel = 0
	line.ZIndex = 42
	line.Parent = g
	TweenService:Create(line, TweenInfo.new(0.5, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Size = UDim2.new(0, lineW, 1, 0) }):Play()

	local function label(text: string, font: Enum.Font, size: number, color: Color3, y: number, h: number, xOff: number, w: number): TextLabel
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Font = font
		l.Text = text
		l.TextSize = size
		l.TextColor3 = color
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextYAlignment = Enum.TextYAlignment.Top
		l.TextWrapped = true
		l.TextTransparency = 1
		l.Position = UDim2.fromOffset(xOff + 16, y)
		l.Size = UDim2.fromOffset(w, h)
		l.ZIndex = 44
		l.Parent = g
		return l
	end

	local function slideIn(l: TextLabel, finalX: number, delay: number)
		task.delay(delay, function()
			if l.Parent then
				local stroke = Instance.new("UIStroke")
				stroke.Thickness = 1.2
				stroke.Color = Color3.new(0, 0, 0)
				stroke.Transparency = 0.45
				stroke.Parent = l
				TweenService:Create(l, TweenInfo.new(0.5, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
					TextTransparency = 0,
					Position = UDim2.fromOffset(finalX, l.Position.Y.Offset),
				}):Play()
			end
		end)
	end

	local y = pad
	local title = label(data.Title, Enum.Font.Fondamento, titleSize, GOLD_LIGHT, y, titleB.Y, innerX, innerW)
	slideIn(title, innerX, 0.25)
	y += titleB.Y + gapA
	local body = label(data.Body, Enum.Font.MontserratMedium, bodySize, Color3.fromRGB(228, 224, 234), y, bodyB.Y, innerX, innerW)
	slideIn(body, innerX, 0.45)
	y += bodyB.Y + gapB

	for i, tag in ipairs(data.Tags) do
		local k = label(tag[1], Enum.Font.MontserratBold, tagSize, Color3.fromRGB(150, 146, 164), y, tagSize + 4, innerX, innerW * 0.30)
		local v = label(tag[2], Enum.Font.MontserratBold, tagSize, GOLD, y, tagSize + 4, innerX + innerW * 0.30, innerW * 0.70)
		v.TextWrapped = false
		slideIn(k, innerX, 0.70 + i * 0.13)
		slideIn(v, innerX + innerW * 0.30, 0.70 + i * 0.13)
		y += tagRowH
	end

	TweenService:Create(g, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { GroupTransparency = 0 }):Play()
	g.Visible = not uiHidden

	if hold < 1e6 then
		task.delay(hold, function()
			if cardToken == my and cardGroup == g then
				clearCard(true)
			end
		end)
	end
end

-- ============================================================================
-- CIERRE COMERCIAL (título dorado + partículas)
-- ============================================================================
local closingFolder = newFrame(ui, "Closing", 66)
closingFolder.Size = UDim2.fromScale(1, 1)

local function clearClosing()
	for _, c in ipairs(closingFolder:GetChildren()) do
		c:Destroy()
	end
	for _, c in ipairs(safeRoot:GetChildren()) do
		if c.Name == "ClosingTitleHolder" then
			c:Destroy()
		end
	end
end

local function playClosing()
	clearClosing()
	local tt = (fmt == "9:16")
	fadeOverlay(0, 1.3)

	-- Partículas doradas flotando
	for i = 1, 44 do
		task.delay(math.random() * 1.2, function()
			if not active then
				return
			end
			local p = Instance.new("Frame")
			local s = math.random(3, 7)
			p.Size = UDim2.fromOffset(s, s)
			p.Position = UDim2.fromScale(math.random(), 1.05)
			p.BackgroundColor3 = if math.random() < 0.5 then GOLD else GOLD_LIGHT
			p.BackgroundTransparency = 0.15
			p.BorderSizePixel = 0
			p.ZIndex = 56
			Instance.new("UICorner", p).CornerRadius = UDim.new(1, 0)
			p.Parent = closingFolder
			local d = 3.5 + math.random() * 2.5
			TweenService:Create(p, TweenInfo.new(d, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
				Position = UDim2.fromScale(p.Position.X.Scale + (math.random() - 0.5) * 0.08, -0.05),
				BackgroundTransparency = 1,
			}):Play()
			task.delay(d + 0.1, function()
				p:Destroy()
			end)
		end)
	end

	local holder = newFrame(safeRoot, "ClosingTitleHolder", 70)
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(if tt then 0.46 else 0.5, 0.46)
	holder.Size = UDim2.fromScale(if tt then 0.78 else 0.9, 0.4)

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.fromScale(1, 0.62)
	title.Position = UDim2.fromScale(0, 0.0)
	title.Font = Enum.Font.Fondamento
	title.Text = "CAZADORES ANDINOS — LA BASÍLICA"
	title.TextSize = px(if tt then 0.062 else 0.080)
	title.TextWrapped = true
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextTransparency = 1
	title.ZIndex = 71
	title.Parent = holder
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Transparency = 1
	stroke.Parent = title
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(150, 104, 32)),
		ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 236, 160)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(226, 174, 62)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 104, 32)),
	})
	grad.Rotation = 90
	grad.Parent = title

	local sub = Instance.new("TextLabel")
	sub.BackgroundTransparency = 1
	sub.Size = UDim2.fromScale(1, 0.2)
	sub.Position = UDim2.fromScale(0, 0.66)
	sub.Font = Enum.Font.MontserratBold
	sub.Text = "LEYENDAS DE QUITO · MUY PRONTO EN ROBLOX"
	sub.TextSize = px(if tt then 0.0215 else 0.026)
	sub.TextWrapped = true
	sub.TextColor3 = Color3.fromRGB(236, 230, 214)
	sub.TextTransparency = 1
	sub.ZIndex = 71
	sub.Parent = holder
	local subStroke = Instance.new("UIStroke")
	subStroke.Thickness = 1.5
	subStroke.Color = Color3.new(0, 0, 0)
	subStroke.Transparency = 1
	subStroke.Parent = sub

	task.delay(1.0, function()
		if not title.Parent then
			return
		end
		TweenService:Create(title, TweenInfo.new(1.0, Enum.EasingStyle.Quad), { TextTransparency = 0 }):Play()
		TweenService:Create(stroke, TweenInfo.new(1.0, Enum.EasingStyle.Quad), { Transparency = 0 }):Play()
	end)
	task.delay(1.7, function()
		if not sub.Parent then
			return
		end
		TweenService:Create(sub, TweenInfo.new(0.8, Enum.EasingStyle.Quad), { TextTransparency = 0 }):Play()
		TweenService:Create(subStroke, TweenInfo.new(0.8, Enum.EasingStyle.Quad), { Transparency = 0.2 }):Play()
	end)
end

-- ============================================================================
-- CÁMARA: Catmull-Rom + anti-atravesar paredes
-- ============================================================================
local function catmull(pts: { Vector3 }, u: number): Vector3
	local n = #pts
	if n == 1 then
		return pts[1]
	end
	u = math.clamp(u, 0, 1)
	local seg = math.min(n - 2, math.floor(u * (n - 1)))
	local t = u * (n - 1) - seg
	local p0 = pts[math.max(1, seg)]
	local p1 = pts[seg + 1]
	local p2 = pts[seg + 2]
	local p3 = pts[math.min(n, seg + 3)]
	local t2, t3 = t * t, t * t * t
	return (p1 * 2 + (p2 - p0) * t + (p0 * 2 - p1 * 5 + p2 * 4 - p3) * t2 + (p1 * 3 - p0 - p2 * 3 + p3) * t3) * 0.5
end

local function pathSample(posPts: { Vector3 }, focusPts: { Vector3 }): (number, boolean) -> (Vector3, Vector3)
	return function(u: number, _tt: boolean)
		return catmull(posPts, u), catmull(focusPts, u)
	end
end

local function refreshRayFilter()
	local ignore: { Instance } = {}
	if player.Character then
		table.insert(ignore, player.Character)
	end
	for _, n in ipairs({ "Enemies", "InteriorEnemies", "CatacombsEnemies", "CentroHistoricoEnemies", "Vendors", "Cantuna_NPC", "GuardianChimborazo_NPC" }) do
		local f = Workspace:FindFirstChild(n)
		if f then
			table.insert(ignore, f)
		end
	end
	rayParams.FilterDescendantsInstances = ignore
end

local function safePos(prev: Vector3?, want: Vector3): Vector3
	if not prev then
		return want
	end
	local d = want - prev
	if d.Magnitude < 0.05 then
		return want
	end
	local res = Workspace:Raycast(prev, d, rayParams)
	if res then
		return res.Position - d.Unit * 1.6
	end
	return want
end

local function rootOf(m: Instance?): BasePart?
	if not m or not m:IsA("Model") then
		return nil
	end
	local r = m:FindFirstChild("HumanoidRootPart")
	if r and r:IsA("BasePart") then
		return r
	end
	return m.PrimaryPart
end

local function alive(m: Model): boolean
	local h = m:FindFirstChildOfClass("Humanoid")
	return h ~= nil and h.Health > 0
end

local function findEnemy(folderNames: { string }, profile: string, near: Vector3): Model?
	local best: Model? = nil
	local bestD = math.huge
	for _, n in ipairs(folderNames) do
		local folder = Workspace:FindFirstChild(n)
		if folder then
			for _, m in ipairs(folder:GetChildren()) do
				if m:IsA("Model") and m:GetAttribute("EnemyProfile") == profile and m:GetAttribute("IsSummon") ~= true and alive(m) then
					local r = rootOf(m)
					if r then
						local d = (r.Position - near).Magnitude
						if d < bestD then
							bestD, best = d, m
						end
					end
				end
			end
		end
	end
	return best
end

local function findMiniBoss(): Model?
	for _, scope in ipairs({ Workspace, Workspace:FindFirstChild("BasilicaInteriorChamber") }) do
		if scope then
			for _, m in ipairs(scope:GetDescendants()) do
				if m:IsA("Model") and (m:GetAttribute("EnemyProfile") == "MinijefeSalaLlave" or m.Name == "LaTunda_MiniBoss") and rootOf(m) then
					return m
				end
			end
		end
	end
	return nil
end

local function findCatacombsBoss(): (Model?, Vector3)
	local cc = Workspace:FindFirstChild("CatacombsChamber")
	local fallback = Vector3.new(6000, 128, 300)
	local sp = cc and cc:FindFirstChild("BossSpawnPoint", true)
	if sp and sp:IsA("BasePart") then
		fallback = sp.Position
	end
	for _, m in ipairs(Workspace:GetDescendants()) do
		if m:IsA("Model") and (m:GetAttribute("IsBoss") == true or m.Name == "CatacombsBossInstance") and m:GetAttribute("EnemyProfile") ~= "MinijefeSalaLlave" then
			local r = rootOf(m)
			if r and r.Position.X > 4000 then
				return m, r.Position
			end
		end
	end
	return nil, fallback
end

-- Órbita pendular con brazo anti-pared (nunca atraviesa muros)
local function orbitSample(getTarget: () -> Vector3, getBase: () -> number, radius: number, height: number, sweepDeg: number, lookY: number): (number, boolean) -> (Vector3, Vector3)
	return function(u: number, tt: boolean)
		local target = getTarget()
		local focus = target + Vector3.new(0, lookY, 0)
		local a = getBase() + math.rad(-sweepDeg * 0.5 + sweepDeg * u)
		local r = radius * (if tt then 0.88 else 1)
		local dir = Vector3.new(math.sin(a), 0, math.cos(a))
		local want = target + dir * r + Vector3.new(0, height, 0)
		local vec = want - focus
		local res = Workspace:Raycast(focus, vec, rayParams)
		if res then
			want = focus + vec.Unit * math.max(3, res.Distance - 1.5)
		end
		return want, focus
	end
end

-- ============================================================================
-- DATOS DE TARJETAS (lore: SOLO Quito)
-- ============================================================================
local CARDS: { [string]: CardData } = {
	Plaza = { Title = "QUITO COLONIAL", Body = "Donde las leyendas no duermen. Acepta contratos, forja tu equipo y prepárate para la noche.", Tags = { { "ZONA", "Plaza Principal" }, { "CONTRATOS", "Tablero de Cantuña" }, { "EQUIPO", "Forja 1.0 → 5.0" } } },
	Basilica = { Title = "LA BASÍLICA", Body = "3 niveles infestados de ánimas (Nvl 10–20). Domina el Parry y la Forja 1.0 → 5.0 con Plata.", Tags = { { "NIVEL", "10 – 20" }, { "ZONA", "Nave · 2.º piso · Puente" }, { "BOTÍN", "Plata" } } },
	AyaHuma = { Title = "AYA HUMA", Body = "Espíritu de doble rostro · Guardián de la Plaza y los pasillos · Suelta Plata para forja.", Tags = { { "NIVEL", "1–3 Plaza · 10–20 Basílica" }, { "ZONA", "Plaza y pasillos" }, { "BOTÍN", "Plata" } } },
	Bella = { Title = "BELLA AURORA", Body = "Espectro de la Basílica · Invoca esqueletos de las sombras · Niveles 10–20.", Tags = { { "NIVEL", "10 – 20" }, { "ZONA", "La Basílica" }, { "BOTÍN", "Plata" } } },
	Tunda = { Title = "LA TUNDA — ACECHADORA CARMESÍ", Body = "Sellada tras la Llave de la Basílica · Otorga Constelaciones del Abismo.", Tags = { { "NIVEL", "22 · Minijefe" }, { "ZONA", "Torre Superior" }, { "BOTÍN", "Constelaciones del Abismo" } } },
	Catacombs = { Title = "LAS CATACUMBAS DE QUITO", Body = "El pacto olvidado de Cantuña y el guardián final (Nvl 25).", Tags = { { "NIVEL", "10 – 25" }, { "ZONA", "Catacumbas · Salón del Trono" }, { "BOTÍN", "Constelaciones del Abismo" } } },
	Depths = { Title = "PROFUNDIDADES DE QUITO", Body = "Un mundo antiguo sepultado bajo la piedra... Próximamente.", Tags = { { "ZONA", "Ciudad Subterránea" }, { "ESTADO", "Próximamente" } } },
	Guardian = { Title = "EL ANCIANO GUARDIÁN", Body = "Custodio del sello bajo Quito. Solo cederá ante quien domine la Basílica y las Catacumbas.", Tags = { { "ZONA", "Umbral sellado" }, { "ESTADO", "Próximamente" } } },
}

-- ============================================================================
-- PLANES DE CÁMARA (TRÁILER)
-- ============================================================================
local function V(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

local function cantunaPos(): Vector3
	local r = rootOf(Workspace:FindFirstChild("Cantuna_NPC"))
	return if r then r.Position else V(-16, 3, 178)
end

local function enemyPlan(id: string, dur: number, fov: number, finder: () -> (Model?, Vector3), radius: number, height: number, lookY: number, sweep: number, card: CardData?, doTelegraph: boolean, doSummon: boolean): Plan
	local holder: { Model: Model?, Fallback: Vector3, Base: number } = { Model = nil, Fallback = V(0, 0, 0), Base = 0 }
	local plan: Plan = {
		Id = id,
		Dur = dur,
		Fov = fov,
		DipIn = true,
		Card = card,
		CardAt = 0.5,
		Sample = orbitSample(function()
			local r = rootOf(holder.Model)
			return if r then r.Position else holder.Fallback
		end, function()
			return holder.Base
		end, radius, height, sweep, lookY),
		OnStart = function()
			local m, fb = finder()
			holder.Model, holder.Fallback = m, fb
			local r = rootOf(m)
			if r then
				local look = r.CFrame.LookVector
				holder.Base = math.atan2(look.X, look.Z) + math.rad(8)
			end
		end,
	}
	if doTelegraph or doSummon then
		plan.TelegraphModel = function()
			return holder.Model
		end
	end
	if doTelegraph then
		plan.TelegraphAt = dur * 0.42
	end
	if doSummon then
		plan.SummonModel = function()
			return holder.Model
		end
	end
	return plan
end

local function buildPlans(tt: boolean): { Plan }
	local fov = if tt then 60 else 68
	local cp = cantunaPos()

	local plaza: Plan = {
		Id = "Plaza", Dur = 10.5, Fov = fov, FovEnd = fov - 6,
		Card = CARDS.Plaza, CardAt = 1.0, CardHold = 8.2,
		Sample = pathSample(
			{ cp + V(20, 34, 62), cp + V(10, 6, 16), V(cp.X - 6, 11, 128), V(2, 14, 86), V(0, 15, 48), V(2, 15, 14), V(0, 18, -24), V(0, 24, -46) },
			{ cp + V(3, 4, -2), cp + V(3, 4, -3), V(0, 6, 130), V(0, 7, 70), V(0, 6, 10), V(0, 20, -70), V(0, 30, -90) }
		),
	}

	local facade: Plan = {
		Id = "FacadeHook", Dur = 4.2, Fov = fov, FovEnd = fov - 8,
		Card = CARDS.Plaza, CardAt = 1.2, CardHold = 2.8,
		Sample = pathSample({ V(0, 18, -2), V(0, 20, -20), V(0, 24, -36) }, { V(0, 30, -88), V(0, 31, -88), V(0, 32, -88) }),
	}

	local naveUp: Plan = {
		Id = "NaveUp", Dur = if tt then 4.8 else 8.5, Fov = fov, FovEnd = fov - 4, DipIn = true, Env = "Surface",
		Card = CARDS.Basilica, CardAt = 0.8, CardHold = if tt then 3.6 else 12.5,
		Sample = pathSample(
			{ V(3000, 126, 106), V(3000, 127, 66), V(2998, 133, 24), V(2990, 143, -14), V(2978, 155, -46), V(2976, 160, -80) },
			{ V(3000, 135, -120), V(3000, 137, -120), V(3000, 142, -125), V(3005, 150, -125), V(3010, 160, -120), V(3010, 168, -100) }
		),
	}

	local bridge: Plan = {
		Id = "Bridge", Dur = 5.5, Fov = fov, DipIn = true,
		Sample = pathSample(
			{ V(3000, 198, -118), V(3000, 198, -40), V(3000, 198.5, 40), V(3000, 199, 108) },
			{ V(3000, 197, -70), V(3000, 197, 5), V(3000, 198, 80), V(3000, 207, 150) }
		),
	}

	local aya = enemyPlan("AyaHuma", if tt then 3.2 else 4.6, fov, function()
		local m = findEnemy({ "Enemies" }, "AyaHuma", V(0, 0, -16))
		return m, V(0, 5, -16)
	end, 17, 5, 1.5, 100, CARDS.AyaHuma, true, false)

	local bella = enemyPlan("BellaAurora", if tt then 3.4 else 5.0, fov, function()
		local m = findEnemy({ "InteriorEnemies" }, "BellaAurora", V(3000, 121, 20))
		return m, V(3010, 124, 20)
	end, 13, 3.5, 1.5, 100, CARDS.Bella, true, true)
	bella.TelegraphAt = bella.Dur * 0.6

	local tunda = enemyPlan("LaTunda", if tt then 3.6 else 5.0, fov, function()
		local m = findMiniBoss()
		return m, V(3000, 210, 202)
	end, 18, 4, 2.5, 90, CARDS.Tunda, true, false)

	local catA: Plan = {
		Id = "CatEntrance", Dur = if tt then 2.4 else 5.0, Fov = fov, DipIn = true, Env = "Cave",
		Card = CARDS.Catacombs, CardAt = 0.6, CardHold = if tt then 5.5 else 13.0,
		Sample = pathSample(
			{ V(6000, 124.5, 22), V(6000, 124.5, 48), V(6001, 125, 80), V(6000, 125.5, 108) },
			{ V(6000, 124.5, 52), V(6000, 125, 82), V(6000, 125.5, 112), V(6000, 126, 140) }
		),
	}

	local catStream: Plan = {
		Id = "CatStream", Dur = 3.4, Fov = fov, DipIn = true, Env = "Cave",
		Sample = pathSample(
			{ V(5983.5, 125, 196), V(5985, 125, 218), V(6000, 125, 236) },
			{ V(5985, 124, 220), V(5995, 124, 235), V(6016, 124, 252) }
		),
	}

	local throneHolder: { Boss: Vector3, Dir: Vector3, Dist: number } = { Boss = V(6000, 128, 300), Dir = V(0, 0, -1), Dist = 30 }
	local throne: Plan = {
		Id = "Throne", Dur = if tt then 4.2 else 6.5, Fov = fov, FovEnd = fov - 8, DipIn = true, Env = "Cave",
		OnStart = function()
			local _, bpos = findCatacombsBoss()
			throneHolder.Boss = bpos
			local best, bestD = V(0, 0, -1), 0.0
			for i = 0, 7 do
				local a = i * math.pi / 4
				local d = V(math.sin(a), 0, math.cos(a))
				local res = Workspace:Raycast(bpos + V(0, 4, 0), d * 55, rayParams)
				local dist = if res then res.Distance - 2 else 53
				if dist > bestD then
					bestD, best = dist, d
				end
			end
			throneHolder.Dir = best
			throneHolder.Dist = math.clamp(bestD, 16, 44)
		end,
		Sample = function(u: number, _tt: boolean)
			local b = throneHolder.Boss
			local a = math.rad(-14 + 28 * u)
			local rot = CFrame.Angles(0, a, 0)
			local dir = rot:VectorToWorldSpace(throneHolder.Dir)
			local dist = throneHolder.Dist * (1 - 0.5 * u)
			local pos = b + dir * dist + V(0, 3 + 7 * u, 0)
			return pos, b + V(0, 4 + 3 * u, 0)
		end,
	}

	local gpos = (function(): Vector3
		local r = rootOf(Workspace:FindFirstChild("GuardianChimborazo_NPC"))
		return if r then r.Position else V(-1023.9, -113.9, -221.1)
	end)()
	local guardian: Plan = {
		Id = "Guardian", Dur = if tt then 3.2 else 5.0, Fov = fov, FovEnd = fov - 8, DipIn = true, Env = "Cave",
		Card = CARDS.Depths, CardAt = 0.7, CardHold = if tt then 8.0 else 11.5,
		Sample = pathSample(
			{ gpos + V(6, 1.2, -21), gpos + V(2.6, 1.8, -13), gpos + V(0.8, 2.4, -9.5) },
			{ gpos + V(0, 2.6, 0), gpos + V(0.6, 3.6, 0), gpos + V(1.9, 5.6, -1.6) }
		),
	}

	local fall: Vector3 = V(-1100, -95, 40)
	for _, d in ipairs((Workspace:FindFirstChild("CiudadOcultaChimborazo") or Workspace):GetDescendants()) do
		local n = string.lower(d.Name)
		if (string.find(n, "waterfall", 1, true) or string.find(n, "cascada", 1, true)) and d:IsA("BasePart") then
			fall = d.Position
			break
		end
	end
	local city: Plan = {
		Id = "City", Dur = if tt then 6.0 else 8.0, Fov = fov, FovEnd = fov + 6, DipIn = true, Env = "Cave", Swell = true,
		Sample = pathSample(
			{ V(-1024, -111, -212), V(-1024, -109, -190), V(-1024, -106, -168), V(-1024, -92, -140), V(-1024, -72, -96), V(-1010, -60, -40), V(-990, -52, 10) },
			{ V(-1024, -108, -150), V(-1024, -104, -110), V(-1024, -100, -60), V(-1024, -98, 0), V(-1030, -95, 40), fall, fall }
		),
	}

	local closing: Plan = {
		Id = "Closing", Dur = 4.4, Fov = fov, Closing = true,
		Sample = pathSample({ V(-990, -52, 10), V(-984, -50, 22) }, { fall, fall }),
	}

	if tt then
		return { facade, naveUp, aya, bella, tunda, catA, throne, guardian, city, closing }
	end
	return { plaza, naveUp, bridge, aya, bella, tunda, catA, catStream, throne, guardian, city, closing }
end

-- ============================================================================
-- RESTAURACIÓN Y OCULTAR HUD
-- ============================================================================
local CORE_TYPES = { Enum.CoreGuiType.Backpack, Enum.CoreGuiType.Chat, Enum.CoreGuiType.Health, Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.EmotesMenu, Enum.CoreGuiType.SelfView }

local function hideHud()
	for _, g in ipairs(playerGui:GetChildren()) do
		if g:IsA("ScreenGui") and g ~= ui then
			savedGuis[g] = g.Enabled
			g.Enabled = false
		end
	end
	hudConn = playerGui.ChildAdded:Connect(function(c)
		if c:IsA("ScreenGui") and c ~= ui then
			if savedGuis[c] == nil then
				savedGuis[c] = c.Enabled
			end
			c.Enabled = false
		end
	end)
	for _, t in ipairs(CORE_TYPES) do
		local ok, v = pcall(function()
			return StarterGui:GetCoreGuiEnabled(t)
		end)
		if ok then
			savedCore[t] = v
			pcall(function()
				StarterGui:SetCoreGuiEnabled(t, false)
			end)
		end
	end
	ProximityPromptService.Enabled = false
end

local function hideBillboards()
	for _, d in ipairs(Workspace:GetDescendants()) do
		if d:IsA("BillboardGui") then
			savedBillboards[d] = d.Enabled
			d.Enabled = false
		end
	end
	billboardConn = Workspace.DescendantAdded:Connect(function(d)
		if d:IsA("BillboardGui") then
			savedBillboards[d] = true
			d.Enabled = false
		end
	end)
end

local function restoreHud()
	if hudConn then
		hudConn:Disconnect()
		hudConn = nil
	end
	if billboardConn then
		billboardConn:Disconnect()
		billboardConn = nil
	end
	for g, v in pairs(savedGuis) do
		if g.Parent then
			g.Enabled = v
		end
	end
	table.clear(savedGuis)
	for b, v in pairs(savedBillboards) do
		if b.Parent then
			b.Enabled = v
		end
	end
	table.clear(savedBillboards)
	for t, v in pairs(savedCore) do
		pcall(function()
			StarterGui:SetCoreGuiEnabled(t, v)
		end)
	end
	table.clear(savedCore)
	ProximityPromptService.Enabled = true
end

local function createEffects()
	local d = Instance.new("DepthOfFieldEffect")
	d.Name = "ShowcaseDOF"
	d.FarIntensity = 0.14
	d.NearIntensity = 0
	d.InFocusRadius = 32
	d.FocusDistance = 40
	d.Parent = Lighting
	dof = d
	local b = Instance.new("BloomEffect")
	b.Name = "ShowcaseBloom"
	b.Intensity = 0.28
	b.Size = 22
	b.Threshold = 1.15
	b.Parent = Lighting
	bloom = b
end

local function destroyEffects()
	if dof then
		dof:Destroy()
		dof = nil
	end
	if bloom then
		bloom:Destroy()
		bloom = nil
	end
end

-- ============================================================================
-- RENDER LOOP DE CÁMARA
-- ============================================================================
local function onRender()
	if not active then
		return
	end
	updateMasks()
	local cur = current
	if not cur then
		return
	end
	local plan = cur.Plan
	local tt = (fmt == "9:16")
	local el = os.clock() - cur.T0
	local u: number
	if cur.Loop then
		u = 0.5 - 0.5 * math.cos(el * 0.42)
	else
		local lin = math.clamp(el / plan.Dur, 0, 1)
		u = lin * 0.65 + (lin * lin * (3 - 2 * lin)) * 0.35 -- ease suave
	end
	local pos, focus = plan.Sample(u, tt)
	pos = safePos(lastSafe, pos)
	lastSafe = pos

	if blend then
		local a = math.clamp((os.clock() - blend.T0) / blend.Dur, 0, 1)
		a = a * a * (3 - 2 * a)
		pos = blend.Pos:Lerp(pos, a)
		focus = blend.Focus:Lerp(focus, a)
		if a >= 1 then
			blend = nil
		end
	end

	local f0 = if tt then math.clamp(plan.Fov, 58, 62) else plan.Fov
	local f1 = if plan.FovEnd then (if tt then math.clamp(plan.FovEnd, 58, 62) else plan.FovEnd) else f0
	local lin2 = if cur.Loop then 0 else math.clamp(el / plan.Dur, 0, 1)
	camera.CFrame = CFrame.lookAt(pos, focus)
	camera.FieldOfView = f0 + (f1 - f0) * lin2
	lastCamPos, lastCamFocus = pos, focus
	if dof then
		dof.FocusDistance = math.max(8, (pos - focus).Magnitude)
	end
end

-- ============================================================================
-- SESIÓN (entrar / salir)
-- ============================================================================
local function beginSession(): boolean
	if active then
		return false
	end
	if player:GetAttribute("ShowcaseAllowed") ~= true then
		return false
	end
	control:FireServer({ Action = "Enter" })
	local t0 = os.clock()
	while player:GetAttribute("ShowcaseMode") ~= true and os.clock() - t0 < 3 do
		task.wait(0.05)
	end
	if player:GetAttribute("ShowcaseMode") ~= true then
		warn("[Showcase] El servidor no confirmó el modo Showcase (¿personaje cargado?).")
		return false
	end
	active = true
	refreshRayFilter()
	savedCamType = camera.CameraType
	savedFov = camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	overlay.BackgroundTransparency = 0
	hideHud()
	createEffects()
	vignette.Visible = true
	applyFormatLayout(true)
	Audio.Start()
	task.spawn(hideBillboards)
	RunService:BindToRenderStep("ShowcaseCamera", Enum.RenderPriority.Camera.Value + 1, onRender)
	return true
end

local function exitSession(fastAudio: boolean)
	if not active then
		return
	end
	active = false
	token += 1
	cardToken += 1
	current = nil
	blend = nil
	lastSafe = nil
	mode = "None"
	pcall(function()
		RunService:UnbindFromRenderStep("ShowcaseCamera")
	end)
	clearCard(false)
	clearClosing()
	destroyEffects()
	vignette.Visible = false
	hideLetterbox()
	overlay.BackgroundTransparency = 1
	camera.CameraType = Enum.CameraType.Custom
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		camera.CameraSubject = hum
	end
	camera.FieldOfView = if savedFov > 0 then savedFov else 70
	restoreHud()
	Audio.Stop(fastAudio)
	control:FireServer({ Action = "Exit" })
	local tourBar = ui:FindFirstChild("TourBar")
	if tourBar then
		(tourBar :: Frame).Visible = false
	end
	uiHidden = false
end

-- ============================================================================
-- DIRECTOR DEL TRÁILER
-- ============================================================================
local function flashEnemy(m: Model)
	local h = Instance.new("Highlight")
	h.FillColor = Color3.fromRGB(255, 226, 96)
	h.OutlineColor = Color3.fromRGB(255, 250, 210)
	h.FillTransparency = 0.35
	h.OutlineTransparency = 0.1
	h.Adornee = m
	h.Parent = m
	TweenService:Create(h, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
	task.delay(0.9, function()
		h:Destroy()
	end)
end

local function startPlan(plan: Plan, loop: boolean)
	lastSafe = nil
	current = { Plan = plan, T0 = os.clock(), Loop = loop }
	if plan.OnStart then
		plan.OnStart()
	end
	if plan.Env then
		Audio.SetEnvironment(plan.Env)
	end
	if plan.Swell then
		Audio.Swell()
	end
	local my = token
	if plan.Card then
		local card = plan.Card
		task.delay(plan.CardAt or 0.5, function()
			if token == my and active and current and current.Plan == plan then
				showCard(card, if loop then 1e9 else (plan.CardHold or (plan.Dur - 1.0)))
			end
		end)
	end
	if plan.SummonModel then
		task.delay(plan.SummonAt or (plan.Dur * 0.25), function()
			if token == my and active then
				local m = (plan.SummonModel :: any)() :: Model?
				if m then
					control:FireServer({ Action = "Summon", Model = m })
				end
			end
		end)
	end
	if plan.TelegraphAt and plan.TelegraphModel then
		local getModel = plan.TelegraphModel :: any
		task.delay(plan.TelegraphAt, function()
			if token == my and active then
				local m = getModel() :: Model?
				if m then
					flashEnemy(m)
					control:FireServer({ Action = "Telegraph", Model = m })
				end
			end
		end)
	end
	if plan.Closing then
		playClosing()
		task.delay(plan.Dur - 2.4, function()
			if token == my and active then
				Audio.FadeOutMusic()
			end
		end)
	end
end

local function runTrailer()
	mode = "Trailer"
	token += 1
	local my = token
	local plans = buildPlans(fmt == "9:16")
	fadeOverlay(1, 0.9)
	for i, plan in ipairs(plans) do
		if token ~= my or not active then
			return
		end
		if i > 1 and plan.DipIn then
			-- el dip-out ya se disparó al final del plan anterior; cámbiamos de plano en negro y reaparecemos
			startPlan(plan, false)
			fadeOverlay(1, 0.5)
		else
			startPlan(plan, false)
		end
		local nextPlan = plans[i + 1]
		local dipped = false
		while token == my and active and os.clock() - (current :: Current).T0 < plan.Dur do
			if nextPlan and nextPlan.DipIn and not dipped and os.clock() - (current :: Current).T0 > plan.Dur - 0.4 then
				dipped = true
				fadeOverlay(0, 0.38)
			end
			RunService.Heartbeat:Wait()
		end
	end
	if token == my and active then
		task.wait(0.2)
		exitSession(false)
	end
end

-- ============================================================================
-- TOUR INTERACTIVO
-- ============================================================================
type TourItem = { Name: string, Make: () -> Plan }

local function loopPlan(id: string, getTarget: () -> Vector3, base: number, radius: number, height: number, lookY: number, sweep: number, card: CardData?, env: string?, onStart: (() -> ())?): Plan
	return {
		Id = id, Dur = 9999, Fov = if fmt == "9:16" then 60 else 66, Env = env, Card = card, CardAt = 1.5,
		Sample = orbitSample(getTarget, function()
			return base
		end, radius, height, sweep, lookY),
		OnStart = onStart,
	}
end

local function enemyTourPlan(id: string, finder: () -> (Model?, Vector3), radius: number, height: number, lookY: number, card: CardData, env: string?, telegraph: boolean, summon: boolean): Plan
	local p = enemyPlan(id, 9999, if fmt == "9:16" then 60 else 66, finder, radius, height, lookY, 110, card, telegraph or summon, summon)
	p.DipIn = nil
	p.Env = env
	if telegraph then
		p.TelegraphAt = 3.2
	end
	if summon then
		p.SummonAt = 1.8
		p.TelegraphAt = 4.2
	end
	return p
end

local zoneItems: { TourItem } = {
	{ Name = "Plaza Principal", Make = function() return loopPlan("z1", function() return V(0, 6, -10) end, 0, 70, 36, 0, 110, CARDS.Plaza, "Surface") end },
	{ Name = "Cantuña y Tablero", Make = function() return loopPlan("z2", function() return cantunaPos() + V(2, 3, -2) end, math.rad(40), 20, 8, 0, 100, CARDS.Plaza, "Surface") end },
	{ Name = "Fachada de La Basílica", Make = function() return loopPlan("z3", function() return V(0, 28, -88) end, 0, 85, 24, 0, 90, CARDS.Basilica, "Surface") end },
	{ Name = "Nave Principal", Make = function() return loopPlan("z4", function() return V(3000, 138, -20) end, 0, 34, 8, 0, 80, CARDS.Basilica, "Surface") end },
	{ Name = "2.º Piso (Galerías)", Make = function() return loopPlan("z5", function() return V(3000, 158, 0) end, math.rad(90), 26, 4, 0, 80, CARDS.Basilica, "Surface") end },
	{ Name = "Puente del 3.er Piso", Make = function() return loopPlan("z6", function() return V(3000, 196, 0) end, 0, 12, 4, 0, 80, CARDS.Basilica, "Surface") end },
	{ Name = "Torre de La Tunda", Make = function() return loopPlan("z7", function() return V(3000, 210, 196) end, math.pi, 17, 5, 1, 90, CARDS.Tunda, "Surface") end },
	{ Name = "Catacumbas", Make = function() return loopPlan("z8", function() return V(6000, 123, 60) end, math.rad(180), 14, 5, 1, 100, CARDS.Catacombs, "Cave") end },
	{ Name = "Salón Azul del Trono", Make = function()
		local _, bpos = findCatacombsBoss()
		return loopPlan("z9", function() return bpos end, math.rad(180), 30, 8, 4, 90, CARDS.Catacombs, "Cave")
	end },
	{ Name = "El Anciano Guardián", Make = function()
		local r = rootOf(Workspace:FindFirstChild("GuardianChimborazo_NPC"))
		local gp = if r then r.Position else V(-1023.9, -113.9, -221.1)
		return loopPlan("z10", function() return gp + V(0, 2, 0) end, math.rad(180), 11, 2, 1.5, 80, CARDS.Guardian, "Cave")
	end },
	{ Name = "Ciudad Subterránea", Make = function() return loopPlan("z11", function() return V(-1024, -95, 40) end, math.rad(180), 95, 55, 0, 90, CARDS.Depths, "Cave") end },
}

local bestiaryItems: { TourItem } = {
	{ Name = "Aya Huma", Make = function()
		return enemyTourPlan("b1", function() return findEnemy({ "Enemies" }, "AyaHuma", V(0, 0, -16)), V(0, 5, -16) end, 17, 5, 1.5, CARDS.AyaHuma, "Surface", true, false)
	end },
	{ Name = "Bella Aurora + Esqueletos", Make = function()
		return enemyTourPlan("b2", function() return findEnemy({ "InteriorEnemies" }, "BellaAurora", V(3000, 121, 20)), V(3010, 124, 20) end, 13, 3.5, 1.5, CARDS.Bella, "Surface", true, true)
	end },
	{ Name = "La Tunda (Minijefe Nvl 22)", Make = function()
		return enemyTourPlan("b3", function() return findMiniBoss(), V(3000, 210, 202) end, 18, 4, 2.5, CARDS.Tunda, "Surface", true, false)
	end },
	{ Name = "Jefe de las Catacumbas (Nvl 25)", Make = function()
		return enemyTourPlan("b4", function() local m, p = findCatacombsBoss() return m, p end, 30, 9, 5, CARDS.Catacombs, "Cave", false, false)
	end },
}

local tourBar: Frame
local itemScroll: ScrollingFrame
local tabButtons: { [string]: TextButton } = {}
local currentTab = "ZONAS"

local function selectTourItem(item: TourItem)
	if mode ~= "Tour" or not active then
		return
	end
	token += 1
	local my = token
	local plan = item.Make()
	local oldPos, oldFocus = lastCamPos, lastCamFocus
	local function go()
		startPlan(plan, true)
		local startPos = plan.Sample(0.5, fmt == "9:16")
		if (startPos - oldPos).Magnitude > 140 then
			blend = nil
			lastSafe = nil
		else
			blend = { Pos = oldPos, Focus = oldFocus, T0 = os.clock(), Dur = 2.2 }
		end
	end
	-- Si el destino está lejos: dip a negro; si está cerca: vuelo suave
	local probePos = plan.Sample(0.5, fmt == "9:16")
	if (probePos - oldPos).Magnitude > 140 then
		fadeOverlay(0, 0.35)
		task.delay(0.4, function()
			if token == my and active then
				go()
				fadeOverlay(1, 0.6)
			end
		end)
	else
		go()
	end
end

local function populateTour(tab: string)
	currentTab = tab
	for _, c in ipairs(itemScroll:GetChildren()) do
		if c:IsA("TextButton") then
			c:Destroy()
		end
	end
	for name, b in pairs(tabButtons) do
		b.TextColor3 = if name == tab then GOLD_LIGHT else Color3.fromRGB(160, 156, 172)
	end
	local list = if tab == "ZONAS" then zoneItems else bestiaryItems
	for i, item in ipairs(list) do
		local b = Instance.new("TextButton")
		b.LayoutOrder = i
		b.AutomaticSize = Enum.AutomaticSize.X
		b.Size = UDim2.new(0, 0, 1, 0)
		b.BackgroundColor3 = Color3.fromRGB(18, 16, 24)
		b.BackgroundTransparency = 0.25
		b.BorderSizePixel = 0
		b.Font = Enum.Font.MontserratBold
		b.TextSize = 14
		b.TextColor3 = Color3.fromRGB(236, 230, 214)
		b.Text = "  " .. item.Name .. "  "
		b.AutoButtonColor = true
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
		local st = Instance.new("UIStroke")
		st.Color = GOLD
		st.Transparency = 0.55
		st.Thickness = 1
		st.Parent = b
		b.MouseButton1Click:Connect(function()
			selectTourItem(item)
		end)
		b.Parent = itemScroll
	end
end

do
	tourBar = Instance.new("Frame")
	tourBar.Name = "TourBar"
	tourBar.AnchorPoint = Vector2.new(0.5, 1)
	tourBar.Position = UDim2.new(0.5, 0, 1, -14)
	tourBar.Size = UDim2.new(0.8, 0, 0, 96)
	tourBar.BackgroundColor3 = Color3.fromRGB(8, 8, 12)
	tourBar.BackgroundTransparency = 0.45
	tourBar.BorderSizePixel = 0
	tourBar.ZIndex = 80
	tourBar.Visible = false
	tourBar.Parent = ui
	Instance.new("UICorner", tourBar).CornerRadius = UDim.new(0, 10)
	local ts = Instance.new("UIStroke")
	ts.Color = GOLD
	ts.Transparency = 0.7
	ts.Parent = tourBar

	local tabRow = newFrame(tourBar, "Tabs", 81)
	tabRow.Size = UDim2.new(1, -20, 0, 30)
	tabRow.Position = UDim2.fromOffset(10, 8)
	local tl = Instance.new("UIListLayout")
	tl.FillDirection = Enum.FillDirection.Horizontal
	tl.Padding = UDim.new(0, 22)
	tl.Parent = tabRow
	for _, nm in ipairs({ "ZONAS", "BESTIARIO" }) do
		local tb = Instance.new("TextButton")
		tb.AutomaticSize = Enum.AutomaticSize.X
		tb.Size = UDim2.new(0, 0, 1, 0)
		tb.BackgroundTransparency = 1
		tb.Font = Enum.Font.Fondamento
		tb.TextSize = 20
		tb.Text = if nm == "ZONAS" then "ZONAS DE QUITO" else "BESTIARIO"
		tb.TextColor3 = Color3.fromRGB(160, 156, 172)
		tb.ZIndex = 82
		tb.Parent = tabRow
		tabButtons[nm] = tb
		tb.MouseButton1Click:Connect(function()
			populateTour(nm)
		end)
	end
	local hint = Instance.new("TextLabel")
	hint.AnchorPoint = Vector2.new(1, 0)
	hint.Position = UDim2.new(1, -14, 0, 12)
	hint.Size = UDim2.fromOffset(300, 22)
	hint.BackgroundTransparency = 1
	hint.Font = Enum.Font.Montserrat
	hint.TextSize = 12
	hint.TextXAlignment = Enum.TextXAlignment.Right
	hint.TextColor3 = Color3.fromRGB(170, 166, 182)
	hint.Text = "[H] Ocultar UI  ·  [Esc] Salir"
	hint.ZIndex = 82
	hint.Parent = tourBar

	itemScroll = Instance.new("ScrollingFrame")
	itemScroll.Position = UDim2.fromOffset(10, 46)
	itemScroll.Size = UDim2.new(1, -20, 0, 38)
	itemScroll.BackgroundTransparency = 1
	itemScroll.BorderSizePixel = 0
	itemScroll.ScrollBarThickness = 3
	itemScroll.CanvasSize = UDim2.new()
	itemScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	itemScroll.ScrollingDirection = Enum.ScrollingDirection.X
	itemScroll.ZIndex = 81
	itemScroll.Parent = tourBar
	local il = Instance.new("UIListLayout")
	il.FillDirection = Enum.FillDirection.Horizontal
	il.Padding = UDim.new(0, 8)
	il.Parent = itemScroll
end

local function runTour()
	mode = "Tour"
	token += 1
	tourBar.Visible = true
	fadeOverlay(1, 0.9)
	populateTour("ZONAS")
	-- Plano inicial: vista aérea de la Plaza
	startPlan(zoneItems[1].Make(), true)
end

-- ============================================================================
-- MENÚ [F8]
-- ============================================================================
local menu = Instance.new("Frame")
menu.Name = "ShowcaseMenu"
menu.AnchorPoint = Vector2.new(0.5, 0.5)
menu.Position = UDim2.fromScale(0.5, 0.5)
menu.Size = UDim2.fromOffset(470, 352)
menu.BackgroundColor3 = Color3.fromRGB(10, 9, 14)
menu.BackgroundTransparency = 0.08
menu.BorderSizePixel = 0
menu.ZIndex = 90
menu.Visible = false
menu.Parent = ui
Instance.new("UICorner", menu).CornerRadius = UDim.new(0, 10)
do
	local s = Instance.new("UIStroke")
	s.Color = GOLD
	s.Thickness = 1.5
	s.Transparency = 0.35
	s.Parent = menu

	local function mk(cls: string, props: { [string]: any }): any
		local o = Instance.new(cls)
		for k, v in pairs(props) do
			(o :: any)[k] = v
		end
		o.Parent = menu
		return o
	end

	mk("TextLabel", { Size = UDim2.new(1, 0, 0, 44), Position = UDim2.fromOffset(0, 10), BackgroundTransparency = 1, Font = Enum.Font.Fondamento, TextSize = 28, TextColor3 = GOLD_LIGHT, Text = "MODO SHOWCASE — QUITO", ZIndex = 91 })
	mk("TextLabel", { Size = UDim2.new(1, -40, 0, 18), Position = UDim2.fromOffset(20, 54), BackgroundTransparency = 1, Font = Enum.Font.MontserratMedium, TextSize = 12, TextColor3 = Color3.fromRGB(170, 166, 182), Text = "Solo pruebas y grabación  ·  [F8] cerrar  ·  [Esc] salir  ·  [H] ocultar UI", ZIndex = 91 })
	mk("TextLabel", { Size = UDim2.new(1, -40, 0, 18), Position = UDim2.fromOffset(20, 86), BackgroundTransparency = 1, Font = Enum.Font.MontserratBold, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = GOLD, Text = "FORMATO", ZIndex = 91 })

	local fmtButtons: { [string]: TextButton } = {}
	local function refreshFmt()
		for k, b in pairs(fmtButtons) do
			local on = (k == fmt)
			b.BackgroundColor3 = if on then Color3.fromRGB(70, 52, 20) else Color3.fromRGB(24, 22, 30)
			b.TextColor3 = if on then GOLD_LIGHT else Color3.fromRGB(190, 186, 200)
		end
	end
	local function fmtBtn(key: string, text: string, x: number)
		local b = mk("TextButton", { Size = UDim2.fromOffset(205, 36), Position = UDim2.fromOffset(x, 108), Font = Enum.Font.MontserratBold, TextSize = 13, Text = text, BorderSizePixel = 0, ZIndex = 91, AutoButtonColor = true })
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
		fmtButtons[key] = b
		b.MouseButton1Click:Connect(function()
			fmt = key
			refreshFmt()
		end)
	end
	fmtBtn("16:9", "[16:9]  YouTube / Roblox", 20)
	fmtBtn("9:16", "[9:16]  TikTok / Reels", 245)
	refreshFmt()

	local function bigBtn(text: string, y: number, sub: string, onClick: () -> ())
		local b = mk("TextButton", { Size = UDim2.new(1, -40, 0, 66), Position = UDim2.fromOffset(20, y), BackgroundColor3 = Color3.fromRGB(26, 22, 16), Font = Enum.Font.Fondamento, TextSize = 22, TextColor3 = GOLD_LIGHT, Text = text, BorderSizePixel = 0, ZIndex = 91, AutoButtonColor = true, TextYAlignment = Enum.TextYAlignment.Top })
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
		local bs = Instance.new("UIStroke")
		bs.Color = GOLD
		bs.Transparency = 0.5
		bs.Parent = b
		local pd = Instance.new("UIPadding")
		pd.PaddingTop = UDim.new(0, 8)
		pd.Parent = b
		local sl = Instance.new("TextLabel")
		sl.BackgroundTransparency = 1
		sl.Size = UDim2.new(1, 0, 0, 20)
		sl.Position = UDim2.new(0, 0, 1, -28)
		sl.Font = Enum.Font.MontserratMedium
		sl.TextSize = 12
		sl.TextColor3 = Color3.fromRGB(176, 172, 188)
		sl.Text = sub
		sl.ZIndex = 92
		sl.Parent = b
		b.MouseButton1Click:Connect(onClick)
	end

	bigBtn("Reproducir Video Completo", 160, "Modo tráiler automático (limpia el HUD y graba)", function()
		menu.Visible = false
		task.spawn(function()
			if beginSession() then
				mode = "Trailer"
				runTrailer()
			else
				mode = "None"
			end
		end)
	end)
	bigBtn("Explorar Mapa y Enemigos", 242, "Tour interactivo: ZONAS DE QUITO | BESTIARIO", function()
		menu.Visible = false
		task.spawn(function()
			if beginSession() then
				runTour()
			else
				mode = "None"
			end
		end)
	end)
end

-- ============================================================================
-- ENTRADAS
-- ============================================================================
UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
	if input.KeyCode == Enum.KeyCode.F8 then
		if player:GetAttribute("ShowcaseAllowed") ~= true then
			return
		end
		if active then
			exitSession(true)
		else
			menu.Visible = not menu.Visible
			mode = if menu.Visible then "Menu" else "None"
		end
	elseif input.KeyCode == Enum.KeyCode.Escape then
		if active then
			exitSession(true)
		elseif menu.Visible then
			menu.Visible = false
			mode = "None"
		end
	elseif input.KeyCode == Enum.KeyCode.H and active and not processed then
		uiHidden = not uiHidden
		tourBar.Visible = (mode == "Tour") and not uiHidden
		if cardGroup then
			cardGroup.Visible = not uiHidden
		end
	end
end)

-- Seguridad: si el personaje muere/respawnea o el jugador sale, restaurar
player.AncestryChanged:Connect(function()
	if active then
		exitSession(true)
	end
end)
