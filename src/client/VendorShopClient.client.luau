--!strict
-- VendorShopClient.client.luau — Interfaz de tienda colonial oscura para Mercaderes + avisos de compra/poción

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local vendorOpenRemote = Remotes.Get("VendorOpen")
local vendorPurchaseRemote = Remotes.Get("VendorPurchase")
local vendorNotifyRemote = Remotes.Get("VendorNotify")

local gui = Instance.new("ScreenGui")
gui.Name = "VendorShopUI"
gui.ResetOnSpawn = false
gui.Parent = playerGui

-- Ventana modal centrada
local window = Instance.new("Frame")
window.Name = "ShopModal"
window.Size = UDim2.new(0, 460, 0, 340)
window.Position = UDim2.new(0.5, -230, 0.5, -170)
window.BackgroundColor3 = Color3.fromRGB(18, 16, 22)
window.BackgroundTransparency = 0.06
window.BorderSizePixel = 0
window.Visible = false
window.Parent = gui

local wCorner = Instance.new("UICorner")
wCorner.CornerRadius = UDim.new(0, 12)
wCorner.Parent = window

local wStroke = Instance.new("UIStroke")
wStroke.Color = Color3.fromRGB(185, 145, 70)
wStroke.Thickness = 1.6
wStroke.Parent = window

local header = Instance.new("TextLabel")
header.Size = UDim2.new(1, -56, 0, 38)
header.Position = UDim2.new(0, 16, 0, 10)
header.BackgroundTransparency = 1
header.TextXAlignment = Enum.TextXAlignment.Left
header.Font = Enum.Font.GothamBlack
header.TextSize = 15
header.TextColor3 = Color3.fromRGB(240, 215, 155)
header.Text = "MERCADER"
header.Parent = window

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 32, 0, 32)
closeBtn.Position = UDim2.new(1, -42, 0, 12)
closeBtn.BackgroundColor3 = Color3.fromRGB(65, 25, 30)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 16
closeBtn.TextColor3 = Color3.fromRGB(255, 235, 230)
closeBtn.Text = "X"
closeBtn.Parent = window

local cCorner = Instance.new("UICorner")
cCorner.CornerRadius = UDim.new(0, 6)
cCorner.Parent = closeBtn

local listFrame = Instance.new("ScrollingFrame")
listFrame.Size = UDim2.new(1, -32, 1, -70)
listFrame.Position = UDim2.new(0, 16, 0, 56)
listFrame.BackgroundTransparency = 1
listFrame.BorderSizePixel = 0
listFrame.ScrollBarThickness = 4
listFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
listFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
listFrame.Parent = window

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 10)
listLayout.Parent = listFrame

-- Barra de aviso flotante en la parte superior para compras y efectos de pociones
local toast = Instance.new("TextLabel")
toast.Name = "VendorToast"
toast.Size = UDim2.new(0, 440, 0, 34)
toast.Position = UDim2.new(0.5, -220, 0, 22)
toast.BackgroundColor3 = Color3.fromRGB(20, 18, 26)
toast.BackgroundTransparency = 1
toast.Font = Enum.Font.GothamBold
toast.TextSize = 14
toast.TextColor3 = Color3.fromRGB(255, 235, 165)
toast.TextTransparency = 1
toast.Text = ""
toast.Parent = gui

local tCorner = Instance.new("UICorner")
tCorner.CornerRadius = UDim.new(0, 8)
tCorner.Parent = toast

local function showToast(msg: string, success: boolean)
	toast.Text = msg
	toast.TextColor3 = success and Color3.fromRGB(255, 232, 140) or Color3.fromRGB(255, 105, 105)
	toast.BackgroundTransparency = 0.18
	toast.TextTransparency = 0
	task.delay(2.4, function()
		TweenService:Create(toast, TweenInfo.new(0.45), {
			BackgroundTransparency = 1,
			TextTransparency = 1,
		}):Play()
	end)
end

closeBtn.MouseButton1Click:Connect(function()
	window.Visible = false
end)

UserInputService.InputBegan:Connect(function(input: InputObject)
	if input.KeyCode == Enum.KeyCode.Escape and window.Visible then
		window.Visible = false
	end
end)

type ItemPayload = {
	Id: string,
	Name: string,
	Description: string,
	Price: number,
	Color: { number }?,
}

vendorOpenRemote.OnClientEvent:Connect(function(payload: { Title: string, Items: { ItemPayload } })
	if type(payload) ~= "table" or type(payload.Items) ~= "table" then
		return
	end
	header.Text = payload.Title or "MERCADER"

	for _, child in ipairs(listFrame:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	for _, item in ipairs(payload.Items) do
		local card = Instance.new("Frame")
		card.Size = UDim2.new(1, -6, 0, 84)
		card.BackgroundColor3 = Color3.fromRGB(28, 25, 34)
		card.BorderSizePixel = 0
		card.Parent = listFrame

		local cardCorner = Instance.new("UICorner")
		cardCorner.CornerRadius = UDim.new(0, 8)
		cardCorner.Parent = card

		local accentCol = Color3.fromRGB(205, 165, 85)
		if item.Color and #item.Color == 3 then
			accentCol = Color3.fromRGB(item.Color[1], item.Color[2], item.Color[3])
		end

		local badge = Instance.new("Frame")
		badge.Size = UDim2.new(0, 8, 1, -16)
		badge.Position = UDim2.new(0, 10, 0, 8)
		badge.BackgroundColor3 = accentCol
		badge.BorderSizePixel = 0
		badge.Parent = card

		local bCorner = Instance.new("UICorner")
		bCorner.CornerRadius = UDim.new(0, 4)
		bCorner.Parent = badge

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Size = UDim2.new(1, -145, 0, 24)
		nameLbl.Position = UDim2.new(0, 28, 0, 10)
		nameLbl.BackgroundTransparency = 1
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.Font = Enum.Font.GothamBold
		nameLbl.TextSize = 15
		nameLbl.TextColor3 = Color3.fromRGB(250, 244, 232)
		nameLbl.Text = item.Name
		nameLbl.Parent = card

		local descLbl = Instance.new("TextLabel")
		descLbl.Size = UDim2.new(1, -145, 0, 38)
		descLbl.Position = UDim2.new(0, 28, 0, 34)
		descLbl.BackgroundTransparency = 1
		descLbl.TextXAlignment = Enum.TextXAlignment.Left
		descLbl.TextYAlignment = Enum.TextYAlignment.Top
		descLbl.TextWrapped = true
		descLbl.Font = Enum.Font.Gotham
		descLbl.TextSize = 12
		descLbl.TextColor3 = Color3.fromRGB(195, 190, 185)
		descLbl.Text = item.Description
		descLbl.Parent = card

		local buyBtn = Instance.new("TextButton")
		buyBtn.Size = UDim2.new(0, 104, 0, 38)
		buyBtn.Position = UDim2.new(1, -116, 0.5, -19)
		buyBtn.BackgroundColor3 = Color3.fromRGB(165, 120, 42)
		buyBtn.Font = Enum.Font.GothamBold
		buyBtn.TextSize = 13
		buyBtn.TextColor3 = Color3.fromRGB(255, 250, 235)
		buyBtn.Text = string.format("%d Monedas", item.Price)
		buyBtn.Parent = card

		local btnCorner = Instance.new("UICorner")
		btnCorner.CornerRadius = UDim.new(0, 6)
		btnCorner.Parent = buyBtn

		buyBtn.MouseButton1Click:Connect(function()
			vendorPurchaseRemote:FireServer(item.Id)
		end)
	end

	window.Visible = true
end)

vendorNotifyRemote.OnClientEvent:Connect(function(payload: { Text: string, Success: boolean })
	if type(payload) == "table" and type(payload.Text) == "string" then
		showToast(payload.Text, payload.Success == true)
	end
end)
