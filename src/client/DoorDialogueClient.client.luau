--!strict
-- DoorDialogueClient.client.luau — Cuadro de diálogo oscuro estilo Bloodborne/Quito
-- para las puertas interactivas de la Plaza Colonial Redonda y sus callejones.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "DoorDialogueUI"
gui.ResetOnSpawn = false
gui.Parent = playerGui

local box = Instance.new("Frame")
box.Name = "DoorDialogBox"
box.Size = UDim2.new(0, 540, 0, 148)
box.Position = UDim2.new(0.5, -270, 1, -245)
box.BackgroundColor3 = Color3.fromRGB(16, 14, 20)
box.BackgroundTransparency = 0.08
box.Visible = false
box.Parent = gui
Instance.new("UICorner", box).CornerRadius = UDim.new(0, 10)

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(185, 142, 65)
stroke.Thickness = 1.6
stroke.Parent = box

local speakerLbl = Instance.new("TextLabel")
speakerLbl.Size = UDim2.new(1, -28, 0, 22)
speakerLbl.Position = UDim2.new(0, 16, 0, 10)
speakerLbl.BackgroundTransparency = 1
speakerLbl.TextXAlignment = Enum.TextXAlignment.Left
speakerLbl.Font = Enum.Font.GothamBlack
speakerLbl.TextSize = 14
speakerLbl.TextColor3 = Color3.fromRGB(245, 205, 110)
speakerLbl.Text = "VOZ TRAS LA PUERTA"
speakerLbl.Parent = box

local houseLbl = Instance.new("TextLabel")
houseLbl.Size = UDim2.new(1, -28, 0, 16)
houseLbl.Position = UDim2.new(0, 16, 0, 32)
houseLbl.BackgroundTransparency = 1
houseLbl.TextXAlignment = Enum.TextXAlignment.Left
houseLbl.Font = Enum.Font.GothamBold
houseLbl.TextSize = 11
houseLbl.TextColor3 = Color3.fromRGB(175, 162, 138)
houseLbl.Text = ""
houseLbl.Parent = box

local bodyLbl = Instance.new("TextLabel")
bodyLbl.Size = UDim2.new(1, -32, 0, 56)
bodyLbl.Position = UDim2.new(0, 16, 0, 52)
bodyLbl.BackgroundTransparency = 1
bodyLbl.TextXAlignment = Enum.TextXAlignment.Left
bodyLbl.TextYAlignment = Enum.TextYAlignment.Top
bodyLbl.TextWrapped = true
bodyLbl.Font = Enum.Font.GothamMedium
bodyLbl.TextSize = 14
bodyLbl.TextColor3 = Color3.fromRGB(238, 232, 222)
bodyLbl.Text = ""
bodyLbl.Parent = box

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 120, 0, 28)
closeBtn.Position = UDim2.new(1, -136, 1, -36)
closeBtn.BackgroundColor3 = Color3.fromRGB(120, 82, 32)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 12
closeBtn.TextColor3 = Color3.fromRGB(255, 248, 232)
closeBtn.Text = "Alejarse"
closeBtn.Parent = box
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

local displayToken = 0

local function hideBox()
	displayToken += 1
	box.Visible = false
end

closeBtn.MouseButton1Click:Connect(hideBox)

Remotes.Get("DoorDialogue").OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" then
		return
	end
	displayToken += 1
	local myToken = displayToken

	speakerLbl.Text = tostring(payload.Speaker or "VOZ TRAS LA PUERTA")
	houseLbl.Text = tostring(payload.House or "Puerta Colonial")
	bodyLbl.Text = '"' .. tostring(payload.Text or "...") .. '"'

	box.Position = UDim2.new(0.5, -270, 1, -225)
	box.Visible = true
	TweenService:Create(box, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, -270, 1, -245),
	}):Play()

	-- Cierre automático suave tras 6.5 s para no estorbar la exploración
	task.delay(6.5, function()
		if displayToken == myToken then
			box.Visible = false
		end
	end)
end)
