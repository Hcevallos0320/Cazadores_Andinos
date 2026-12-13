--!strict
-- QuestDialogClient.client.luau — Cuadro de diálogo sobrio dark-fantasy para Cantuña (sin flechas ni marcadores)
-- + Brillo ámbar muy tenue en Cantuña_MissingStone visible ÚNICAMENTE a < 14 studs.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "QuestDialogUI"
gui.ResetOnSpawn = false
gui.Parent = playerGui

local box = Instance.new("Frame")
box.Name = "DialogBox"
box.Size = UDim2.new(0, 560, 0, 195)
box.Position = UDim2.new(0.5, -280, 1, -295)
box.BackgroundColor3 = Color3.fromRGB(16, 14, 20)
box.BackgroundTransparency = 0.08
box.Visible = false
box.Parent = gui
Instance.new("UICorner", box).CornerRadius = UDim.new(0, 10)
local st = Instance.new("UIStroke")
st.Color = Color3.fromRGB(185, 142, 65)
st.Thickness = 1.6
st.Parent = box

local speakerLbl = Instance.new("TextLabel")
speakerLbl.Size = UDim2.new(1, -28, 0, 24)
speakerLbl.Position = UDim2.new(0, 16, 0, 10)
speakerLbl.BackgroundTransparency = 1
speakerLbl.TextXAlignment = Enum.TextXAlignment.Left
speakerLbl.Font = Enum.Font.GothamBlack
speakerLbl.TextSize = 15
speakerLbl.TextColor3 = Color3.fromRGB(245, 205, 110)
speakerLbl.Text = "CANTUÑA"
speakerLbl.Parent = box

local titleLbl = Instance.new("TextLabel")
titleLbl.Size = UDim2.new(1, -28, 0, 18)
titleLbl.Position = UDim2.new(0, 16, 0, 32)
titleLbl.BackgroundTransparency = 1
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.Font = Enum.Font.GothamBold
titleLbl.TextSize = 12
titleLbl.TextColor3 = Color3.fromRGB(190, 175, 145)
titleLbl.Text = ""
titleLbl.Parent = box

local bodyLbl = Instance.new("TextLabel")
bodyLbl.Size = UDim2.new(1, -32, 0, 86)
bodyLbl.Position = UDim2.new(0, 16, 0, 54)
bodyLbl.BackgroundTransparency = 1
bodyLbl.TextXAlignment = Enum.TextXAlignment.Left
bodyLbl.TextYAlignment = Enum.TextYAlignment.Top
bodyLbl.TextWrapped = true
bodyLbl.Font = Enum.Font.GothamMedium
bodyLbl.TextSize = 13
bodyLbl.TextColor3 = Color3.fromRGB(235, 230, 222)
bodyLbl.Text = ""
bodyLbl.Parent = box

local rewardLbl = Instance.new("TextLabel")
rewardLbl.Size = UDim2.new(0, 300, 0, 22)
rewardLbl.Position = UDim2.new(0, 16, 1, -36)
rewardLbl.BackgroundTransparency = 1
rewardLbl.TextXAlignment = Enum.TextXAlignment.Left
rewardLbl.Font = Enum.Font.GothamBlack
rewardLbl.TextSize = 13
rewardLbl.TextColor3 = Color3.fromRGB(255, 215, 85)
rewardLbl.Text = ""
rewardLbl.Parent = box

local okBtn = Instance.new("TextButton")
okBtn.Size = UDim2.new(0, 150, 0, 30)
okBtn.Position = UDim2.new(1, -166, 1, -40)
okBtn.BackgroundColor3 = Color3.fromRGB(145, 102, 36)
okBtn.Font = Enum.Font.GothamBold
okBtn.TextSize = 13
okBtn.TextColor3 = Color3.fromRGB(255, 248, 232)
okBtn.Text = "Entendido"
okBtn.Parent = box
Instance.new("UICorner", okBtn).CornerRadius = UDim.new(0, 6)

okBtn.MouseButton1Click:Connect(function()
	box.Visible = false
end)

Remotes.Get("QuestDialog").OnClientEvent:Connect(function(data: any)
	if type(data) ~= "table" then return end
	speakerLbl.Text = tostring(data.Speaker or "CANTUÑA")
	titleLbl.Text = tostring(data.Title or "")
	bodyLbl.Text = tostring(data.Text or "")
	rewardLbl.Text = tostring(data.RewardText or "")
	okBtn.Text = tostring(data.ButtonText or "Cerrar")
	box.Visible = true
end)

-- Brillo ámbar muy tenue en Cantuña_MissingStone visible ÚNICAMENTE cuando el jugador está a < 14 studs
RunService.Heartbeat:Connect(function()
	local cc = Workspace:FindFirstChild("CatacombsChamber")
	local stone = cc and (cc:FindFirstChild("Cantuña_MissingStone") or cc:FindFirstChild("Cantuna_MissingStone"))
	if not stone or not stone:IsA("BasePart") then return end
	local rune = stone:FindFirstChild("AncientEngraving") :: BasePart?
	local light = rune and rune:FindFirstChildOfClass("PointLight")
	if not rune or not light then return end

	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local dist = if root then (root.Position - stone.Position).Magnitude else 999
	if dist < 14 then
		local t = math.clamp(1 - dist / 14, 0, 1)
		rune.Transparency = 0.85 - 0.55 * t
		light.Brightness = 1.15 * t
	else
		rune.Transparency = 0.92
		light.Brightness = 0
	end
end)
