--!strict
-- SupayCutsceneClient.client.luau — Cinemática en tiempo real (5.8s) de ruptura de las 4 cadenas de Supay Chamán
--   - Oculta HUD temporalmente, agrega barras cinematográficas (letterbox), cámara Scriptable con shake,
--     sonidos metálicos de tensión y ruptura, tarjeta serif dorada y retorno suave al combate.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "SupayCutsceneUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 18
gui.Enabled = false
gui.Parent = playerGui

local topBar = Instance.new("Frame")
topBar.Size = UDim2.new(1, 0, 0, 0)
topBar.BackgroundColor3 = Color3.fromRGB(4, 4, 6)
topBar.BorderSizePixel = 0
topBar.Parent = gui

local botBar = Instance.new("Frame")
botBar.AnchorPoint = Vector2.new(0, 1)
botBar.Position = UDim2.new(0, 0, 1, 0)
botBar.Size = UDim2.new(1, 0, 0, 0)
botBar.BackgroundColor3 = Color3.fromRGB(4, 4, 6)
botBar.BorderSizePixel = 0
botBar.Parent = gui

local titleWrap = Instance.new("Frame")
titleWrap.AnchorPoint = Vector2.new(0.5, 0.5)
titleWrap.Position = UDim2.new(0.5, 0, 0.72, 0)
titleWrap.Size = UDim2.new(0, 620, 0, 96)
titleWrap.BackgroundTransparency = 1
titleWrap.Visible = false
titleWrap.Parent = gui

local mainTitle = Instance.new("TextLabel")
mainTitle.Size = UDim2.new(1, 0, 0, 56)
mainTitle.BackgroundTransparency = 1
mainTitle.Font = Enum.Font.Fondamento
mainTitle.TextSize = 48
mainTitle.TextColor3 = Color3.fromRGB(255, 214, 96)
mainTitle.Text = "SUPAY CHAMÁN"
mainTitle.TextTransparency = 1
mainTitle.Parent = titleWrap
local mtStroke = Instance.new("UIStroke")
mtStroke.Color = Color3.fromRGB(10, 8, 12)
mtStroke.Thickness = 2.6
mtStroke.Parent = mainTitle

local subTitle = Instance.new("TextLabel")
subTitle.Size = UDim2.new(1, 0, 0, 28)
subTitle.Position = UDim2.new(0, 0, 0, 56)
subTitle.BackgroundTransparency = 1
subTitle.Font = Enum.Font.Antique
subTitle.TextSize = 22
subTitle.TextColor3 = Color3.fromRGB(242, 232, 206)
subTitle.Text = "Señor Encadenado del Templo Oculto · Nivel 45"
subTitle.TextTransparency = 1
subTitle.Parent = titleWrap
local stStroke = Instance.new("UIStroke")
stStroke.Color = Color3.fromRGB(10, 8, 12)
stStroke.Thickness = 1.8
stStroke.Parent = subTitle

local function playOneShot(soundId: string, volume: number, pitch: number)
	local s = Instance.new("Sound")
	s.SoundId = soundId
	s.Volume = volume
	s.PlaybackSpeed = pitch
	s.Parent = SoundService
	s:Play()
	s.Ended:Connect(function()
		s:Destroy()
	end)
	task.delay(4, function()
		if s.Parent then s:Destroy() end
	end)
end

local isPlaying = false

Remotes.Get("SupayCutsceneEvent").OnClientEvent:Connect(function(payload: any)
	if isPlaying or type(payload) ~= "table" or payload.Action ~= "Start" then
		return
	end
	isPlaying = true

	local bossPos = if typeof(payload.BossPos) == "Vector3" then payload.BossPos else Vector3.new(-1024, -105, 168)
	local cam = Workspace.CurrentCamera
	if not cam then
		isPlaying = false
		return
	end

	-- Ocultar HUD temporalmente + activar letterbox
	local hud = playerGui:FindFirstChild("CazadoresHUD") :: ScreenGui?
	local tracker = playerGui:FindFirstChild("MissionTrackerHUD") :: ScreenGui?
	if hud then hud.Enabled = false end
	if tracker then tracker.Enabled = false end
	player:SetAttribute("HideBottomDock", true)

	gui.Enabled = true
	topBar.Size = UDim2.new(1, 0, 0, 0)
	botBar.Size = UDim2.new(1, 0, 0, 0)
	TweenService:Create(topBar, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.new(1, 0, 0, 74) }):Play()
	TweenService:Create(botBar, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.new(1, 0, 0, 74) }):Play()

	cam.CameraType = Enum.CameraType.Scriptable
	local startTime = os.clock()
	local playedShatter = false
	local showedTitle = false

	-- Sonido metálico de tensión inicial
	playOneShot("rbxassetid://9114488653", 0.7, 0.78)

	local conn: RBXScriptConnection? = nil
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startTime
		local shakeAmp = 0.0
		local camPos: Vector3
		local lookAt: Vector3

		if elapsed < 1.5 then
			-- 0.0s - 1.5s: Plano contrapicado acercándose hacia Supay encadenado
			local u = elapsed / 1.5
			camPos = bossPos + Vector3.new(-4.5 + u * 2.5, -2.5 + u * 1.2, -22.0 + u * 6.5)
			lookAt = bossPos + Vector3.new(0, 1.4, 0)
			shakeAmp = 0.08 + u * 0.14
		elseif elapsed < 3.4 then
			-- 1.5s - 3.4s: Ruptura explosiva de las 4 cadenas + shake fuerte
			if not playedShatter then
				playedShatter = true
				playOneShot("rbxassetid://9114221580", 1.0, 0.85)
				playOneShot("rbxassetid://9120386436", 0.9, 0.72)
			end
			local u = (elapsed - 1.5) / 1.9
			camPos = bossPos + Vector3.new(-2.0 + u * 5.5, -1.0 + u * 2.2, -15.5 - u * 4.5)
			lookAt = bossPos + Vector3.new(0, 1.8, 0)
			shakeAmp = if elapsed < 2.4 then 0.58 else 0.18
		elseif elapsed < 5.5 then
			-- 3.4s - 5.5s: Rugido, onda expansiva y título serif dorado
			if not showedTitle then
				showedTitle = true
				titleWrap.Visible = true
				mainTitle.TextTransparency = 1
				subTitle.TextTransparency = 1
				TweenService:Create(mainTitle, TweenInfo.new(0.5), { TextTransparency = 0 }):Play()
				TweenService:Create(subTitle, TweenInfo.new(0.65), { TextTransparency = 0 }):Play()
			end
			local u = (elapsed - 3.4) / 2.1
			camPos = bossPos + Vector3.new(3.5 - u * 3.5, 1.2 + u * 1.5, -20.0 - u * 3.0)
			lookAt = bossPos + Vector3.new(0, 2.2, 0)
			shakeAmp = if elapsed < 3.9 then 0.35 else 0.04
		else
			-- 5.5s - 6.0s: Cierre limpio y vuelta al jugador
			if conn then
				conn:Disconnect()
				conn = nil
			end
			TweenService:Create(mainTitle, TweenInfo.new(0.35), { TextTransparency = 1 }):Play()
			TweenService:Create(subTitle, TweenInfo.new(0.35), { TextTransparency = 1 }):Play()
			TweenService:Create(topBar, TweenInfo.new(0.40), { Size = UDim2.new(1, 0, 0, 0) }):Play()
			TweenService:Create(botBar, TweenInfo.new(0.40), { Size = UDim2.new(1, 0, 0, 0) }):Play()

			cam.CameraType = Enum.CameraType.Custom
			if hud then hud.Enabled = true end
			if tracker then tracker.Enabled = true end
			player:SetAttribute("HideBottomDock", false)

			task.delay(0.45, function()
				titleWrap.Visible = false
				gui.Enabled = false
				isPlaying = false
			end)
			return
		end

		local shake = Vector3.new(
			(math.random() - 0.5) * 2 * shakeAmp,
			(math.random() - 0.5) * 2 * shakeAmp,
			0
		)
		cam.CFrame = CFrame.lookAt(camPos + shake, lookAt)
	end)
end)
