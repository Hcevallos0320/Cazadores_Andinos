--!strict
-- DeathCinematicController.luau — Cinemática de terror de 1.8 s cuando La Dama Tapada mata al jugador:
--   - Zoom agresivo de cámara frente a su rostro velado + temblor intenso + viñeta negra/carmesí + grito 2D
--   - Garantiza siempre devolver CameraType = Custom al terminar y al reaparecer (cero bugs de cámara).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local DeathCinematicController = {}
local initialized = false
local activeConn: RBXScriptConnection? = nil

local function restoreCamera(player: Player)
	if activeConn then
		activeConn:Disconnect()
		activeConn = nil
	end
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	cam.CameraType = Enum.CameraType.Custom
	cam.FieldOfView = 70
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if hum then
		cam.CameraSubject = hum
	end
end

function DeathCinematicController.Init()
	if initialized then
		return
	end
	initialized = true

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	-- Overlay de viñeta carmesí/negra + fade final a negro
	local gui = Instance.new("ScreenGui")
	gui.Name = "DamaTapadaCinematicUI"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Parent = playerGui

	local vignette = Instance.new("Frame")
	vignette.Size = UDim2.new(1, 0, 1, 0)
	vignette.BackgroundColor3 = Color3.fromRGB(35, 4, 8)
	vignette.BackgroundTransparency = 0.45
	vignette.BorderSizePixel = 0
	vignette.Parent = gui

	local fadeBlack = Instance.new("Frame")
	fadeBlack.Size = UDim2.new(1, 0, 1, 0)
	fadeBlack.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	fadeBlack.BackgroundTransparency = 1
	fadeBlack.BorderSizePixel = 0
	fadeBlack.Parent = gui

	-- Garantía absoluta: al reaparecer el personaje, la cámara SIEMPRE vuelve a Custom
	player.CharacterAdded:Connect(function()
		gui.Enabled = false
		fadeBlack.BackgroundTransparency = 1
		restoreCamera(player)
	end)

	Remotes.Get("DamaTapadaKillCinematic").OnClientEvent:Connect(function(payload: any)
		local damaModel: Model? = if type(payload) == "table" and typeof(payload.Dama) == "Instance" and payload.Dama:IsA("Model")
			then payload.Dama
			else nil

		local cam = Workspace.CurrentCamera
		if not cam then
			return
		end

		if activeConn then
			activeConn:Disconnect()
			activeConn = nil
		end

		gui.Enabled = true
		fadeBlack.BackgroundTransparency = 1
		vignette.BackgroundTransparency = 0.35

		-- Grito desgarrador 2D de alto impacto (verificado Loaded=true en Studio)
		local scream = Instance.new("Sound")
		scream.Name = "DamaTapadaScream2D"
		scream.SoundId = "rbxassetid://9119713951"
		scream.PlaybackSpeed = 1.65
		scream.Volume = 1.4
		scream.Parent = SoundService
		local dist = Instance.new("DistortionSoundEffect")
		dist.Level = 0.45
		dist.Parent = scream
		local rev = Instance.new("ReverbSoundEffect")
		rev.DecayTime = 2.5
		rev.WetLevel = -4
		rev.Parent = scream
		scream:Play()
		task.delay(2.5, function()
			if scream.Parent then scream:Destroy() end
		end)

		cam.CameraType = Enum.CameraType.Scriptable
		local t0 = os.clock()
		local duration = 1.80

		local headPart = damaModel and (damaModel:FindFirstChild("Head", true) :: BasePart? or damaModel:FindFirstChild("HumanoidRootPart") :: BasePart?)
		local fallbackPos = if headPart then headPart.Position else (cam.CFrame.Position + cam.CFrame.LookVector * 6)
		local fallbackFwd = if headPart then headPart.CFrame.LookVector else -cam.CFrame.LookVector

		activeConn = RunService.RenderStepped:Connect(function()
			local elapsed = os.clock() - t0
			local alpha = math.clamp(elapsed / duration, 0, 1)

			local facePos = if headPart and headPart.Parent then headPart.Position else fallbackPos
			local faceFwd = if headPart and headPart.Parent then headPart.CFrame.LookVector else fallbackFwd

			-- Zoom agresivo hacia su rostro velado + temblor violento
			local distFront = 4.6 - 2.4 * alpha
			local shake = Vector3.new(
				(math.random() - 0.5) * 0.55,
				(math.random() - 0.5) * 0.55,
				(math.random() - 0.5) * 0.35
			)
			local camPos = facePos + faceFwd * distFront + Vector3.new(0, 0.25, 0) + shake
			cam.CFrame = CFrame.lookAt(camPos, facePos + Vector3.new(0, 0.15, 0))
			cam.FieldOfView = 70 - 18 * alpha

			if elapsed >= duration then
				if activeConn then
					activeConn:Disconnect()
					activeConn = nil
				end
				TweenService:Create(fadeBlack, TweenInfo.new(0.28), { BackgroundTransparency = 0 }):Play()
				task.delay(0.45, function()
					restoreCamera(player)
					TweenService:Create(fadeBlack, TweenInfo.new(0.45), { BackgroundTransparency = 1 }):Play()
					task.delay(0.5, function()
						gui.Enabled = false
					end)
				end)
			end
		end)
	end)
end

return DeathCinematicController
