--!strict
-- HUDClient.client.luau — HUD fantasía oscura: Vida, Estamina, Monedas, Aya Humas,
-- Medidor Celestial de 12 Combos (San Miguel / Virgen Apocalíptica) con temporizador y cooldown, y guía de controles.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local SoundController = require(script.Parent:WaitForChild("Controllers"):WaitForChild("SoundController"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local hudRemote = Remotes.Get("HUDUpdate")
local comboRemote = Remotes.Get("ComboUpdate")

local gui = Instance.new("ScreenGui")
gui.Name = "CazadoresHUD"
gui.ResetOnSpawn = false
gui.Parent = playerGui

-- Panel superior izquierdo: Vida + Estamina + Monedas + Bajas
local panel = Instance.new("Frame")
panel.Name = "StatusPanel"
panel.Size = UDim2.new(0, 272, 0, 114)
panel.Position = UDim2.new(0, 18, 0, 18)
panel.BackgroundColor3 = Color3.fromRGB(16, 15, 20)
panel.BackgroundTransparency = 0.16
panel.BorderSizePixel = 0
panel.Parent = gui

local pCorner = Instance.new("UICorner")
pCorner.CornerRadius = UDim.new(0, 10)
pCorner.Parent = panel

local pStroke = Instance.new("UIStroke")
pStroke.Color = Color3.fromRGB(185, 145, 70)
pStroke.Thickness = 1.4
pStroke.Parent = panel

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -20, 0, 20)
title.Position = UDim2.new(0, 12, 0, 6)
title.BackgroundTransparency = 1
title.TextXAlignment = Enum.TextXAlignment.Left
title.Font = Enum.Font.GothamBold
title.TextSize = 12
title.TextColor3 = Color3.fromRGB(235, 210, 155)
title.Text = "CAZADORES ANDINOS — LA BASÍLICA"
title.Parent = panel

-- Barra de vida
local hpBg = Instance.new("Frame")
hpBg.Size = UDim2.new(1, -24, 0, 15)
hpBg.Position = UDim2.new(0, 12, 0, 30)
hpBg.BackgroundColor3 = Color3.fromRGB(35, 25, 28)
hpBg.BorderSizePixel = 0
hpBg.Parent = panel
Instance.new("UICorner", hpBg).CornerRadius = UDim.new(0, 5)

local hpFill = Instance.new("Frame")
hpFill.Size = UDim2.new(1, 0, 1, 0)
hpFill.BackgroundColor3 = Color3.fromRGB(190, 42, 48)
hpFill.BorderSizePixel = 0
hpFill.Parent = hpBg
Instance.new("UICorner", hpFill).CornerRadius = UDim.new(0, 5)

local hpText = Instance.new("TextLabel")
hpText.Size = UDim2.new(1, 0, 1, 0)
hpText.BackgroundTransparency = 1
hpText.Font = Enum.Font.GothamBold
hpText.TextSize = 11
hpText.TextColor3 = Color3.fromRGB(255, 245, 240)
hpText.Text = "100 / 100"
hpText.Parent = hpBg

-- Barra discreta de Estamina (Sprint / Esquive / Ataques)
local stamBg = Instance.new("Frame")
stamBg.Size = UDim2.new(1, -24, 0, 9)
stamBg.Position = UDim2.new(0, 12, 0, 51)
stamBg.BackgroundColor3 = Color3.fromRGB(25, 32, 38)
stamBg.BorderSizePixel = 0
stamBg.Parent = panel
Instance.new("UICorner", stamBg).CornerRadius = UDim.new(0, 4)

local stamFill = Instance.new("Frame")
stamFill.Size = UDim2.new(1, 0, 1, 0)
stamFill.BackgroundColor3 = Color3.fromRGB(95, 195, 235)
stamFill.BorderSizePixel = 0
stamFill.Parent = stamBg
Instance.new("UICorner", stamFill).CornerRadius = UDim.new(0, 4)

-- Monedas y Bajas
local statsRow = Instance.new("TextLabel")
statsRow.Size = UDim2.new(1, -24, 0, 26)
statsRow.Position = UDim2.new(0, 12, 0, 72)
statsRow.BackgroundTransparency = 1
statsRow.TextXAlignment = Enum.TextXAlignment.Left
statsRow.Font = Enum.Font.GothamBold
statsRow.TextSize = 15
statsRow.TextColor3 = Color3.fromRGB(255, 212, 95)
statsRow.Text = "Monedas: 0   |   Aya Humas: 0"
statsRow.Parent = panel

-- Contador de Combo regular (armas normales)
local comboLabel = Instance.new("TextLabel")
comboLabel.Name = "ComboCounter"
comboLabel.Size = UDim2.new(0, 220, 0, 36)
comboLabel.Position = UDim2.new(1, -240, 0, 96)
comboLabel.BackgroundTransparency = 1
comboLabel.TextXAlignment = Enum.TextXAlignment.Right
comboLabel.Font = Enum.Font.GothamBlack
comboLabel.TextSize = 24
comboLabel.TextColor3 = Color3.fromRGB(255, 235, 190)
comboLabel.TextStrokeTransparency = 0.2
comboLabel.Text = ""
comboLabel.Parent = gui

-- Panel exclusivo de Modo Celestial 12 Combos (San Miguel / Virgen Apocalíptica)
local celFrame = Instance.new("Frame")
celFrame.Name = "Celestial12Panel"
celFrame.Size = UDim2.new(0, 238, 0, 56)
celFrame.Position = UDim2.new(1, -256, 0, 96)
celFrame.BackgroundColor3 = Color3.fromRGB(16, 14, 24)
celFrame.BackgroundTransparency = 0.14
celFrame.Visible = false
celFrame.Parent = gui
Instance.new("UICorner", celFrame).CornerRadius = UDim.new(0, 9)

local celStroke = Instance.new("UIStroke")
celStroke.Color = Color3.fromRGB(130, 220, 255)
celStroke.Thickness = 1.6
celStroke.Parent = celFrame

local celTitle = Instance.new("TextLabel")
celTitle.Size = UDim2.new(1, -16, 0, 22)
celTitle.Position = UDim2.new(0, 8, 0, 6)
celTitle.BackgroundTransparency = 1
celTitle.TextXAlignment = Enum.TextXAlignment.Left
celTitle.Font = Enum.Font.GothamBlack
celTitle.TextSize = 12
celTitle.TextColor3 = Color3.fromRGB(255, 232, 130)
celTitle.Text = "✦ MODO CELESTIAL: 0 / 12"
celTitle.Parent = celFrame

local celBarBg = Instance.new("Frame")
celBarBg.Size = UDim2.new(1, -16, 0, 14)
celBarBg.Position = UDim2.new(0, 8, 0, 32)
celBarBg.BackgroundColor3 = Color3.fromRGB(28, 26, 40)
celBarBg.BorderSizePixel = 0
celBarBg.Parent = celFrame
Instance.new("UICorner", celBarBg).CornerRadius = UDim.new(0, 5)

local celBarFill = Instance.new("Frame")
celBarFill.Size = UDim2.new(0, 0, 1, 0)
celBarFill.BackgroundColor3 = Color3.fromRGB(255, 205, 65)
celBarFill.BorderSizePixel = 0
celBarFill.Parent = celBarBg
Instance.new("UICorner", celBarFill).CornerRadius = UDim.new(0, 5)

-- Banner central de activación Modo Celestial
local celestialBanner = Instance.new("TextLabel")
celestialBanner.Name = "CelestialBanner"
celestialBanner.Size = UDim2.new(0, 560, 0, 46)
celestialBanner.Position = UDim2.new(0.5, -280, 0, 66)
celestialBanner.BackgroundColor3 = Color3.fromRGB(24, 18, 12)
celestialBanner.BackgroundTransparency = 1
celestialBanner.Font = Enum.Font.GothamBlack
celestialBanner.TextSize = 20
celestialBanner.TextColor3 = Color3.fromRGB(255, 228, 105)
celestialBanner.TextStrokeTransparency = 0.2
celestialBanner.TextTransparency = 1
celestialBanner.Text = "✦ MODO CELESTIAL ACTIVADO ✦"
celestialBanner.Parent = gui
Instance.new("UICorner", celestialBanner).CornerRadius = UDim.new(0, 8)

-- Toast flotante al ganar monedas
local gainToast = Instance.new("TextLabel")
gainToast.Size = UDim2.new(0, 260, 0, 28)
gainToast.Position = UDim2.new(0, 18, 0, 138)
gainToast.BackgroundTransparency = 1
gainToast.TextXAlignment = Enum.TextXAlignment.Left
gainToast.Font = Enum.Font.GothamBlack
gainToast.TextSize = 15
gainToast.TextColor3 = Color3.fromRGB(255, 225, 110)
gainToast.TextStrokeTransparency = 0.25
gainToast.TextTransparency = 1
gainToast.Text = ""
gainToast.Parent = gui

-- Indicador de controles
local hint = Instance.new("TextLabel")
hint.Size = UDim2.new(0, 580, 0, 28)
hint.Position = UDim2.new(0.5, -290, 1, -110)
hint.BackgroundColor3 = Color3.fromRGB(16, 15, 20)
hint.BackgroundTransparency = 0.30
hint.Font = Enum.Font.GothamMedium
hint.TextSize = 13
hint.TextColor3 = Color3.fromRGB(228, 222, 210)
hint.Text = "[Clic Izq] Combo  |  [F / Clic Der] Bloquear/Parry  |  [Shift] Correr / Tap: Esquivar  |  [I] Inventario"
hint.Parent = gui
Instance.new("UICorner", hint).CornerRadius = UDim.new(0, 8)

local function bindCharacterHealth(char: Model)
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	local function updateHP()
		local ratio = math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1)
		hpFill.Size = UDim2.new(ratio, 0, 1, 0)
		hpText.Text = string.format("%d / %d", math.floor(hum.Health), math.floor(hum.MaxHealth))
	end
	updateHP()
	hum.HealthChanged:Connect(updateHP)
end

player.CharacterAdded:Connect(bindCharacterHealth)
if player.Character then
	bindCharacterHealth(player.Character)
end

player:GetAttributeChangedSignal("Stamina"):Connect(function()
	local v = player:GetAttribute("Stamina")
	local maxV = tonumber(player:GetAttribute("MaxStamina")) or 100
	if type(v) == "number" then
		stamFill.Size = UDim2.new(math.clamp(v / math.max(1, maxV), 0, 1), 0, 1, 0)
	end
end)

hudRemote.OnClientEvent:Connect(function(payload: { Coins: number, Kills: number, LastGain: number? })
	if type(payload) ~= "table" then
		return
	end
	statsRow.Text = string.format("Monedas: %d   |   Aya Humas: %d", payload.Coins or 0, payload.Kills or 0)

	if payload.LastGain and payload.LastGain > 0 then
		gainToast.Text = string.format("+%d Monedas (Aya Huma derrotado)", payload.LastGain)
		gainToast.TextTransparency = 0
		gainToast.TextStrokeTransparency = 0.25
		task.delay(1.4, function()
			TweenService:Create(gainToast, TweenInfo.new(0.5), {
				TextTransparency = 1,
				TextStrokeTransparency = 1,
			}):Play()
		end)
	end
end)

-- Estado local del temporizador visual del Modo Celestial 12 Combos
local celEndClock = 0.0
local celCooldownEndClock = 0.0
local celActive = false
local celShow12 = false
local celModeName = "MODO CELESTIAL"
local celType = "ArchangelFire"
local celCombo = 0
local celMaxCombo = 12

RunService.RenderStepped:Connect(function()
	if not celShow12 then
		celFrame.Visible = false
		return
	end
	celFrame.Visible = true
	local now = os.clock()
	local isStar = (celType == "ApocalypticStar")
	local accent = if isStar then Color3.fromRGB(130, 228, 255) else Color3.fromRGB(255, 205, 65)

	if celActive and now < celEndClock then
		local rem = math.max(0, celEndClock - now)
		local ratio = math.clamp(rem / 12.0, 0, 1)
		celTitle.Text = string.format("✦ %s — %.1fs", celModeName, rem)
		celTitle.TextColor3 = accent
		celBarFill.BackgroundColor3 = accent
		celBarFill.Size = UDim2.new(ratio, 0, 1, 0)
		celStroke.Color = accent
	elseif now < celCooldownEndClock then
		local rem = math.max(0, celCooldownEndClock - now)
		local ratio = 1 - math.clamp(rem / 15.0, 0, 1)
		celTitle.Text = string.format("Recarga Celestial: %.0fs", math.ceil(rem))
		celTitle.TextColor3 = Color3.fromRGB(165, 165, 185)
		celBarFill.BackgroundColor3 = Color3.fromRGB(100, 105, 128)
		celBarFill.Size = UDim2.new(ratio, 0, 1, 0)
		celStroke.Color = Color3.fromRGB(95, 95, 115)
	else
		celActive = false
		local ratio = math.clamp(celCombo / math.max(1, celMaxCombo), 0, 1)
		celTitle.Text = string.format("✦ CELESTIAL: %d / %d", celCombo, celMaxCombo)
		celTitle.TextColor3 = Color3.fromRGB(245, 228, 175)
		celBarFill.BackgroundColor3 = accent
		celBarFill.Size = UDim2.new(ratio, 0, 1, 0)
		celStroke.Color = accent
	end
end)

comboRemote.OnClientEvent:Connect(function(data: {
	Combo: number,
	MaxCombo: number?,
	Show12Counter: boolean?,
	Celestial: boolean,
	CelestialModeName: string?,
	CelestialType: string?,
	CelestialRemaining: number?,
	CooldownRemaining: number?,
	JustActivated: boolean?,
})
	if type(data) ~= "table" then
		return
	end
	local now = os.clock()
	celShow12 = (data.Show12Counter == true)
	celActive = (data.Celestial == true)
	celCombo = data.Combo or 0
	celMaxCombo = data.MaxCombo or 12
	celModeName = data.CelestialModeName or "MODO CELESTIAL"
	celType = data.CelestialType or "ArchangelFire"

	if celActive and (data.CelestialRemaining or 0) > 0 then
		celEndClock = now + (data.CelestialRemaining or 12)
	elseif not celActive then
		celEndClock = 0
	end
	if (data.CooldownRemaining or 0) > 0 then
		celCooldownEndClock = now + (data.CooldownRemaining or 0)
	else
		celCooldownEndClock = 0
	end

	if celShow12 then
		comboLabel.Text = ""
	elseif celCombo <= 0 then
		comboLabel.Text = ""
	else
		comboLabel.Text = string.format("Combo: %dx", celCombo)
		comboLabel.TextColor3 = Color3.fromRGB(255, 240, 215)
	end

	if data.JustActivated then
		local isStar = (celType == "ApocalypticStar")
		celestialBanner.Text = string.format("✦ %s ACTIVADO (12s) ✦", celModeName)
		celestialBanner.TextColor3 = if isStar then Color3.fromRGB(145, 232, 255) else Color3.fromRGB(255, 220, 80)
		celestialBanner.BackgroundTransparency = 0.18
		celestialBanner.TextTransparency = 0
		SoundController.PlaySFX("ParryClang", isStar and 1.15 or 0.78)
		task.delay(3.0, function()
			TweenService:Create(celestialBanner, TweenInfo.new(0.6), {
				BackgroundTransparency = 1,
				TextTransparency = 1,
			}):Play()
		end)
	end
end)
