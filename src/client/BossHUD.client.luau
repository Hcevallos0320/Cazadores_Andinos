--!strict
-- BossHUD.client.luau — Barra de Vida de Jefe Final estilizada en la parte superior de la pantalla

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "BossHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Enabled = false
gui.Parent = playerGui

local container = Instance.new("Frame")
container.Name = "BossContainer"
container.Size = UDim2.new(0, 560, 0, 74)
container.Position = UDim2.new(0.5, -280, 0, 26)
container.BackgroundColor3 = Color3.fromRGB(14, 12, 18)
container.BackgroundTransparency = 0.16
container.BorderSizePixel = 0
container.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = container

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(255, 184, 48)
stroke.Thickness = 2
stroke.Parent = container

local title = Instance.new("TextLabel")
title.Name = "BossTitle"
title.Size = UDim2.new(1, -24, 0, 28)
title.Position = UDim2.new(0, 12, 0, 6)
title.BackgroundTransparency = 1
title.Text = "IWIA — SEÑOR DEL ABISMO"
title.Font = Enum.Font.GothamBlack
title.TextSize = 18
title.TextColor3 = Color3.fromRGB(255, 212, 118)
title.TextStrokeTransparency = 0.35
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = container

local phaseBadge = Instance.new("TextLabel")
phaseBadge.Name = "PhaseBadge"
phaseBadge.Size = UDim2.new(0, 180, 0, 22)
phaseBadge.Position = UDim2.new(1, -192, 0, 9)
phaseBadge.BackgroundTransparency = 1
phaseBadge.Text = "FASE I"
phaseBadge.Font = Enum.Font.GothamBold
phaseBadge.TextSize = 13
phaseBadge.TextColor3 = Color3.fromRGB(220, 180, 110)
phaseBadge.TextXAlignment = Enum.TextXAlignment.Right
phaseBadge.Parent = container

local barBg = Instance.new("Frame")
barBg.Name = "BarBG"
barBg.Size = UDim2.new(1, -24, 0, 20)
barBg.Position = UDim2.new(0, 12, 0, 42)
barBg.BackgroundColor3 = Color3.fromRGB(28, 22, 30)
barBg.BorderSizePixel = 0
barBg.Parent = container

local barCorner = Instance.new("UICorner")
barCorner.CornerRadius = UDim.new(0, 5)
barCorner.Parent = barBg

local barFill = Instance.new("Frame")
barFill.Name = "Fill"
barFill.Size = UDim2.new(1, 0, 1, 0)
barFill.BackgroundColor3 = Color3.fromRGB(190, 28, 38)
barFill.BorderSizePixel = 0
barFill.Parent = barBg

local fillCorner = Instance.new("UICorner")
fillCorner.CornerRadius = UDim.new(0, 5)
fillCorner.Parent = barFill

local hpLabel = Instance.new("TextLabel")
hpLabel.Name = "HPLabel"
hpLabel.Size = UDim2.new(1, 0, 1, 0)
hpLabel.BackgroundTransparency = 1
hpLabel.Text = "3,000 / 3,000"
hpLabel.Font = Enum.Font.GothamBold
hpLabel.TextSize = 13
hpLabel.TextColor3 = Color3.fromRGB(255, 245, 230)
hpLabel.TextStrokeTransparency = 0.25
hpLabel.Parent = barBg

Remotes.Get("BossHUDUpdate").OnClientEvent:Connect(function(data: { [string]: any })
	if type(data) ~= "table" or not data.Visible then
		gui.Enabled = false
		return
	end

	gui.Enabled = true
	local hp = tonumber(data.Health) or tonumber(data.HP) or 0
	local maxHp = math.max(1, tonumber(data.MaxHealth) or tonumber(data.MaxHP) or 3000)
	local ratio = math.clamp(hp / maxHp, 0, 1)
	local phase = tonumber(data.Phase) or 1
	local bossName = tostring(data.Name or data.BossName or "IWIA — SEÑOR DEL ABISMO")

	title.Text = bossName
	hpLabel.Text = string.format("%d / %d", hp, maxHp)

	if data.Defeated then
		phaseBadge.Text = "DERROTADO"
		phaseBadge.TextColor3 = Color3.fromRGB(255, 215, 90)
		title.Text = bossName .. " — DERROTADO"
	elseif phase == 2 then
		local defaultP2 = if string.find(string.upper(bossName), "SUPAY", 1, true)
			then "FASE II — UKU PACHA (IMBLOQUEABLE)"
			else "FASE II — FURIA DE IWIA"
		phaseBadge.Text = tostring(data.PhaseTitle or defaultP2)
		phaseBadge.TextColor3 = Color3.fromRGB(255, 110, 65)
		barFill.BackgroundColor3 = Color3.fromRGB(235, 110, 32)
	else
		phaseBadge.Text = tostring(data.PhaseTitle or "FASE I")
		phaseBadge.TextColor3 = Color3.fromRGB(220, 180, 110)
		barFill.BackgroundColor3 = Color3.fromRGB(190, 28, 38)
	end

	TweenService:Create(barFill, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.new(ratio, 0, 1, 0),
	}):Play()
end)
