--!strict
-- BasilicaPortalClient.client.luau — Fundido suave a negro (0.4s), título cinemático y atmósfera local interior/exterior

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local transitionRemote = Remotes.Get("BasilicaTransition")

local gui = Instance.new("ScreenGui")
gui.Name = "BasilicaTransitionUI"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 50
gui.Parent = playerGui

local blackFade = Instance.new("Frame")
blackFade.Size = UDim2.new(1, 0, 1, 0)
blackFade.BackgroundColor3 = Color3.fromRGB(6, 5, 10)
blackFade.BackgroundTransparency = 1
blackFade.BorderSizePixel = 0
blackFade.Parent = gui

local titleLbl = Instance.new("TextLabel")
titleLbl.Size = UDim2.new(1, -40, 0, 56)
titleLbl.Position = UDim2.new(0, 20, 0.22, 0)
titleLbl.BackgroundTransparency = 1
titleLbl.Font = Enum.Font.Antique
titleLbl.TextSize = 36
titleLbl.TextColor3 = Color3.fromRGB(242, 220, 165)
titleLbl.TextStrokeTransparency = 0.25
titleLbl.TextTransparency = 1
titleLbl.Text = ""
titleLbl.Parent = gui

local function setInteriorAtmosphere(inside: boolean, zone: string?)
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if inside and zone == "Catacombs" then
		-- Atmósfera subterránea densa y tétrica pero 100% legible (velas + luz cian del Trono)
		Lighting.Brightness = 0.65
		Lighting.Ambient = Color3.fromRGB(34, 38, 48)
		Lighting.OutdoorAmbient = Color3.fromRGB(38, 44, 58)
		Lighting.ExposureCompensation = 0.20
		if atmo then
			atmo.Density = 0.50
			atmo.Offset = 0.12
			atmo.Color = Color3.fromRGB(24, 30, 42)
			atmo.Decay = Color3.fromRGB(12, 15, 24)
		end
	elseif inside then
		-- Penumbra gótica con niebla densa que hace resaltar las velas del piso y los vitrales
		Lighting.Brightness = 0.75
		Lighting.Ambient = Color3.fromRGB(36, 38, 52)
		Lighting.OutdoorAmbient = Color3.fromRGB(40, 44, 62)
		Lighting.ExposureCompensation = 0.15
		if atmo then
			atmo.Density = 0.42
			atmo.Offset = 0.15
			atmo.Color = Color3.fromRGB(32, 38, 56)
			atmo.Decay = Color3.fromRGB(16, 18, 30)
		end
	else
		-- Restaurar Noche Andina de Luna Llena en la Plaza
		Lighting.ClockTime = 21.5
		Lighting.Brightness = 2.6
		Lighting.Ambient = Color3.fromRGB(85, 95, 120)
		Lighting.OutdoorAmbient = Color3.fromRGB(105, 120, 150)
		Lighting.ExposureCompensation = 0.35
		if atmo then
			atmo.Density = 0.22
			atmo.Offset = 0.35
			atmo.Color = Color3.fromRGB(70, 90, 130)
			atmo.Decay = Color3.fromRGB(35, 45, 70)
		end
	end
end

-- Al reaparecer en el Paseo Comercial, asegurar atmósfera exterior restaurada
player.CharacterAdded:Connect(function()
	setInteriorAtmosphere(false, nil)
end)

transitionRemote.OnClientEvent:Connect(function(payload: { Entering: boolean, Title: string?, Zone: string? })
	if type(payload) ~= "table" then
		return
	end

	-- 1. Fundido a negro (0.4s)
	TweenService:Create(blackFade, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		BackgroundTransparency = 0,
	}):Play()

	task.delay(0.45, function()
		setInteriorAtmosphere(payload.Entering == true, payload.Zone)

		-- 2. Abrir vista (0.55s)
		TweenService:Create(blackFade, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			BackgroundTransparency = 1,
		}):Play()

		-- 3. Título cinemático breve
		if payload.Title and #payload.Title > 0 then
			titleLbl.Text = payload.Title
			TweenService:Create(titleLbl, TweenInfo.new(0.45), { TextTransparency = 0 }):Play()
			task.delay(2.8, function()
				TweenService:Create(titleLbl, TweenInfo.new(0.75), { TextTransparency = 1 }):Play()
			end)
		end
	end)
end)

-- ============================================================================
-- ACCESO POR TELETRANSPORTE A LA GUARIDA DE LA TUNDA (REJA SIEMPRE CERRADA)
-- La reja MiniBoss_LockedGate* permanece SIEMPRE cerrada y sólida para impedir
-- que jugadores sin llave entren caminando. Solo se entra/sale usando los
-- ProximityPrompt ("Subir" / "Salir") que validan llave o desbloqueo permanente.
-- ============================================================================
local function enforceClosedTundaGateAndPrompts()
	local chamber = Workspace:FindFirstChild("BasilicaInteriorChamber")
	if not chamber then
		return
	end

	local gatePrompt = chamber:FindFirstChild("MiniBossGatePrompt", true)
	if gatePrompt and gatePrompt:IsA("ProximityPrompt") then
		gatePrompt.Enabled = true
	end
	local exitPrompt = chamber:FindFirstChild("MiniBossExitPrompt", true)
	if exitPrompt and exitPrompt:IsA("ProximityPrompt") then
		exitPrompt.Enabled = true
	end

	for _, desc in ipairs(chamber:GetDescendants()) do
		if desc:IsA("BasePart") and string.find(desc.Name, "MiniBoss_LockedGate", 1, true) then
			desc.CanCollide = true
			desc.CanQuery = true
		end
	end
end

player:GetAttributeChangedSignal("UnlockedTundaChamber"):Connect(enforceClosedTundaGateAndPrompts)
Workspace.ChildAdded:Connect(function(ch)
	if ch.Name == "BasilicaInteriorChamber" then
		task.delay(0.5, enforceClosedTundaGateAndPrompts)
	end
end)
task.delay(1.0, enforceClosedTundaGateAndPrompts)
