--!strict
-- ZoneBannerClient.client.luau — Banner cinematográfico estilo Dark Souls / Elden Ring al descubrir zonas
-- Muestra el título centrado (4 s) con línea dorada animada y sonido profundo ambiental.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "SoulsZoneBannerUI"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 20
gui.Parent = playerGui

local container = Instance.new("Frame")
container.Name = "BannerContainer"
container.Size = UDim2.new(1, 0, 0, 140)
container.Position = UDim2.new(0, 0, 0.36, -70)
container.BackgroundTransparency = 1
container.Visible = false
container.Parent = gui

-- Banda oscura muy sutil detrás del texto
local backdrop = Instance.new("Frame")
backdrop.Size = UDim2.new(1, 0, 1, 0)
backdrop.BackgroundColor3 = Color3.fromRGB(8, 8, 12)
backdrop.BackgroundTransparency = 1
backdrop.BorderSizePixel = 0
backdrop.Parent = container

local titleLbl = Instance.new("TextLabel")
titleLbl.Name = "ZoneTitle"
titleLbl.Size = UDim2.new(1, -80, 0, 56)
titleLbl.Position = UDim2.new(0, 40, 0, 26)
titleLbl.BackgroundTransparency = 1
titleLbl.Font = Enum.Font.Antique
titleLbl.TextSize = 44
titleLbl.TextColor3 = Color3.fromRGB(242, 224, 172)
titleLbl.TextStrokeColor3 = Color3.fromRGB(12, 10, 14)
titleLbl.TextStrokeTransparency = 1
titleLbl.TextTransparency = 1
titleLbl.Text = ""
titleLbl.Parent = container

local goldLine = Instance.new("Frame")
goldLine.Name = "GoldDivider"
goldLine.Size = UDim2.new(0, 20, 0, 2)
goldLine.Position = UDim2.new(0.5, -10, 0, 88)
goldLine.BackgroundColor3 = Color3.fromRGB(218, 176, 76)
goldLine.BackgroundTransparency = 1
goldLine.BorderSizePixel = 0
goldLine.Parent = container

local subLbl = Instance.new("TextLabel")
subLbl.Name = "ZoneSubtitle"
subLbl.Size = UDim2.new(1, -80, 0, 26)
subLbl.Position = UDim2.new(0, 40, 0, 96)
subLbl.BackgroundTransparency = 1
subLbl.Font = Enum.Font.GothamMedium
subLbl.TextSize = 15
subLbl.TextColor3 = Color3.fromRGB(195, 185, 160)
subLbl.TextStrokeTransparency = 1
subLbl.TextTransparency = 1
subLbl.Text = ""
subLbl.Parent = container

local activeToken = 0

Remotes.Get("ZoneBanner").OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" or type(payload.Title) ~= "string" then
		return
	end
	activeToken += 1
	local myToken = activeToken

	local duration = math.clamp(tonumber(payload.Duration) or 4.0, 2.5, 6.0)
	titleLbl.Text = payload.Title
	subLbl.Text = if type(payload.Subtitle) == "string" then payload.Subtitle else ""

	container.Visible = true
	backdrop.BackgroundTransparency = 1
	titleLbl.TextTransparency = 1
	titleLbl.TextStrokeTransparency = 1
	subLbl.TextTransparency = 1
	goldLine.BackgroundTransparency = 1
	goldLine.Size = UDim2.new(0, 40, 0, 2)
	goldLine.Position = UDim2.new(0.5, -20, 0, 88)

	-- Sonido profundo ambiental estilo Souls
	local chime = Instance.new("Sound")
	chime.SoundId = "rbxassetid://9119713951"
	chime.Volume = 0.72
	chime.PlaybackSpeed = 0.52
	chime.Parent = SoundService
	chime:Play()
	task.delay(4.5, function()
		if chime.Parent then
			chime:Destroy()
		end
	end)

	-- Fade In (0.7 s)
	local fadeIn = TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
	TweenService:Create(backdrop, fadeIn, { BackgroundTransparency = 0.55 }):Play()
	TweenService:Create(titleLbl, fadeIn, { TextTransparency = 0, TextStrokeTransparency = 0.25 }):Play()
	TweenService:Create(subLbl, fadeIn, { TextTransparency = 0.15, TextStrokeTransparency = 0.4 }):Play()
	TweenService:Create(goldLine, fadeIn, {
		BackgroundTransparency = 0.1,
		Size = UDim2.new(0, 520, 0, 2),
		Position = UDim2.new(0.5, -260, 0, 88),
	}):Play()

	-- Mantener y Fade Out suave al cumplirse los 4 segundos
	task.delay(duration - 0.85, function()
		if activeToken ~= myToken then
			return
		end
		local fadeOut = TweenInfo.new(0.85, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
		TweenService:Create(backdrop, fadeOut, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(titleLbl, fadeOut, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		TweenService:Create(subLbl, fadeOut, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		TweenService:Create(goldLine, fadeOut, { BackgroundTransparency = 1 }):Play()
		task.delay(0.9, function()
			if activeToken == myToken then
				container.Visible = false
			end
		end)
	end)
end)
