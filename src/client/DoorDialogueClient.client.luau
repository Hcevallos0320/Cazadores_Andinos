--!strict
-- DoorDialogueClient.client.luau — Cuadro de diálogo estilizado (DisplayOrder = 15) con efecto máquina de escribir
-- y ocultado temporal de ProximityPrompts para las puertas interactivas de Quito Colonial.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "DoorDialogueUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 15
gui.Parent = playerGui

local tickSound = Instance.new("Sound")
tickSound.SoundId = "rbxassetid://12221967"
tickSound.Volume = 0.10
tickSound.Parent = SoundService

local stage = Instance.new("Frame")
stage.Name = "DoorDialogStage"
stage.AnchorPoint = Vector2.new(0.5, 1)
stage.Size = UDim2.new(0, 620, 0, 162)
stage.Position = UDim2.new(0.5, 0, 1, -28)
stage.BackgroundTransparency = 1
stage.Visible = false
stage.Parent = gui

local banner = Instance.new("Frame")
banner.Position = UDim2.new(0, 16, 0, 0)
banner.Size = UDim2.new(0, 340, 0, 36)
banner.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
banner.BorderSizePixel = 0
banner.ZIndex = 5
banner.Parent = stage
Instance.new("UICorner", banner).CornerRadius = UDim.new(0, 7)
local bGrad = Instance.new("UIGradient")
bGrad.Color = ColorSequence.new(Color3.fromRGB(145, 98, 34), Color3.fromRGB(58, 38, 18))
bGrad.Parent = banner
local bStroke = Instance.new("UIStroke")
bStroke.Color = Color3.fromRGB(232, 192, 92)
bStroke.Thickness = 1.6
bStroke.Parent = banner

local speakerLbl = Instance.new("TextLabel")
speakerLbl.Position = UDim2.new(0, 14, 0, 2)
speakerLbl.Size = UDim2.new(1, -24, 0, 20)
speakerLbl.BackgroundTransparency = 1
speakerLbl.TextXAlignment = Enum.TextXAlignment.Left
speakerLbl.Font = Enum.Font.Fondamento
speakerLbl.TextSize = 18
speakerLbl.TextColor3 = Color3.fromRGB(255, 244, 212)
speakerLbl.Text = "VOZ TRAS LA PUERTA"
speakerLbl.ZIndex = 6
speakerLbl.Parent = banner

local houseLbl = Instance.new("TextLabel")
houseLbl.Position = UDim2.new(0, 14, 0, 20)
houseLbl.Size = UDim2.new(1, -24, 0, 14)
houseLbl.BackgroundTransparency = 1
houseLbl.TextXAlignment = Enum.TextXAlignment.Left
houseLbl.Font = Enum.Font.Antique
houseLbl.TextSize = 11
houseLbl.TextColor3 = Color3.fromRGB(224, 200, 148)
houseLbl.Text = ""
houseLbl.ZIndex = 6
houseLbl.Parent = banner

local box = Instance.new("Frame")
box.Name = "DoorDialogBox"
box.Position = UDim2.new(0, 0, 0, 26)
box.Size = UDim2.new(1, 0, 1, -26)
box.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
box.BorderSizePixel = 0
box.ZIndex = 2
box.Parent = stage
Instance.new("UICorner", box).CornerRadius = UDim.new(0, 10)
local boxGrad = Instance.new("UIGradient")
boxGrad.Color = ColorSequence.new(Color3.fromRGB(20, 18, 26), Color3.fromRGB(10, 10, 15))
boxGrad.Rotation = 90
boxGrad.Parent = box
local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(185, 142, 65)
stroke.Thickness = 1.8
stroke.Parent = box

local bodyLbl = Instance.new("TextLabel")
bodyLbl.Size = UDim2.new(1, -44, 0, 62)
bodyLbl.Position = UDim2.new(0, 22, 0, 22)
bodyLbl.BackgroundTransparency = 1
bodyLbl.TextXAlignment = Enum.TextXAlignment.Left
bodyLbl.TextYAlignment = Enum.TextYAlignment.Top
bodyLbl.TextWrapped = true
bodyLbl.Font = Enum.Font.GothamMedium
bodyLbl.TextSize = 15
bodyLbl.TextColor3 = Color3.fromRGB(244, 238, 228)
bodyLbl.Text = ""
bodyLbl.ZIndex = 4
bodyLbl.Parent = box

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 134, 0, 30)
closeBtn.Position = UDim2.new(1, -150, 1, -40)
closeBtn.BackgroundColor3 = Color3.fromRGB(145, 96, 32)
closeBtn.Font = Enum.Font.FredokaOne
closeBtn.TextSize = 13
closeBtn.TextColor3 = Color3.fromRGB(255, 248, 232)
closeBtn.Text = "[Esc] Alejarse"
closeBtn.ZIndex = 5
closeBtn.Parent = box
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

local displayToken = 0

local function hideBox()
	if not stage.Visible then return end
	displayToken += 1
	stage.Visible = false
	ProximityPromptService.Enabled = true
	player:SetAttribute("HideBottomDock", false)
end

closeBtn.MouseButton1Click:Connect(hideBox)
UserInputService.InputBegan:Connect(function(input: InputObject)
	if stage.Visible and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.E) then
		hideBox()
	end
end)

Remotes.Get("DoorDialogue").OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" then
		return
	end
	displayToken += 1
	local myToken = displayToken

	speakerLbl.Text = tostring(payload.Speaker or "VOZ TRAS LA PUERTA")
	houseLbl.Text = tostring(payload.House or "Puerta Colonial")
	local fullText = '"' .. tostring(payload.Text or "...") .. '"'
	bodyLbl.Text = ""

	ProximityPromptService.Enabled = false
	player:SetAttribute("HideBottomDock", true)
	stage.Position = UDim2.new(0.5, 0, 1, 16)
	stage.Visible = true
	TweenService:Create(stage, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, 0, 1, -28),
	}):Play()

	task.spawn(function()
		local idx = 0
		for _, cp in utf8.codes(fullText) do
			if displayToken ~= myToken then return end
			idx += 1
			local nextOff = utf8.offset(fullText, idx + 1)
			bodyLbl.Text = if nextOff then string.sub(fullText, 1, nextOff - 1) else fullText
			if cp ~= 32 and idx % 2 == 1 then
				tickSound.PlaybackSpeed = 0.90 + math.random() * 0.16
				tickSound:Play()
			end
			task.wait(0.020)
		end
	end)

	task.delay(6.5, function()
		if displayToken == myToken then
			hideBox()
		end
	end)
end)
