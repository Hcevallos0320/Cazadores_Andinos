--!strict
-- VolcanoClient.client.luau — Efectos en exterior durante la erupción: rugido grave, lluvia de ceniza,
-- resplandor volcánico en atmósfera y temblor sutil de cámara (NUNCA en interiores).

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local player = Players.LocalPlayer

local eruptionEnd = 0.0
local ashPart: Part? = nil
local ashEmitter: ParticleEmitter? = nil
local savedAtmColor: Color3? = nil

local function isPlayerOutdoors(): boolean
	local ch = player.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	-- BasilicaInteriorChamber está en X=3000 y CatacombsChamber en X=6000
	return math.abs(root.Position.X) < 1200
end

local function ensureAshEmitter()
	if ashPart and ashPart.Parent then
		return
	end
	local p = Instance.new("Part")
	p.Name = "LocalVolcanicAshEmitter"
	p.Size = Vector3.new(60, 1, 60)
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.Parent = Workspace

	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(Color3.fromRGB(220, 190, 170), Color3.fromRGB(95, 85, 90))
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0.08) })
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.8, 0.55),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	pe.Lifetime = NumberRange.new(3.5, 6.0)
	pe.Rate = 55
	pe.Speed = NumberRange.new(2, 5)
	pe.Acceleration = Vector3.new(2.5, -5.5, 3.0)
	pe.EmissionDirection = Enum.NormalId.Bottom
	pe.Enabled = false
	pe.Parent = p

	ashPart = p
	ashEmitter = pe
end

local function playRumble()
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://9114221580"
	s.PlaybackSpeed = 0.42
	s.Volume = 0.65
	s.Parent = SoundService
	s:Play()
	task.delay(5.0, function()
		if s.Parent then s:Destroy() end
	end)
end

Remotes.Get("VolcanoEruption").OnClientEvent:Connect(function(payload: { Active: boolean, Duration: number? })
	if type(payload) ~= "table" then
		return
	end
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")

	if payload.Active then
		if not isPlayerOutdoors() then
			return
		end
		local dur = tonumber(payload.Duration) or 12.0
		eruptionEnd = os.clock() + dur
		ensureAshEmitter()
		if ashEmitter then ashEmitter.Enabled = true end

		if atm then
			savedAtmColor = atm.Color
			TweenService:Create(atm, TweenInfo.new(1.8), {
				Color = Color3.fromRGB(115, 62, 52),
			}):Play()
		end
	else
		eruptionEnd = 0
		if ashEmitter then ashEmitter.Enabled = false end
		if atm and savedAtmColor then
			TweenService:Create(atm, TweenInfo.new(2.2), {
				Color = savedAtmColor,
			}):Play()
		end
	end
end)

RunService.RenderStepped:Connect(function()
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root then
		return
	end

	local now = os.clock()
	if now < eruptionEnd and isPlayerOutdoors() then
		if ashPart then
			ashPart.CFrame = CFrame.new(root.Position + Vector3.new(0, 26, 0))
		end
		if ashEmitter and not ashEmitter.Enabled then
			ashEmitter.Enabled = true
		end
		-- Temblor sutil de cámara que disminuye suavemente al final
		local remaining = eruptionEnd - now
		local intensity = math.clamp(remaining / 12.0, 0.25, 1.0) * 0.28
		hum.CameraOffset = Vector3.new(
			(math.random() - 0.5) * 2 * intensity,
			(math.random() - 0.5) * 2 * intensity,
			0
		)
	else
		if ashEmitter and ashEmitter.Enabled then
			ashEmitter.Enabled = false
		end
		if hum.CameraOffset.Magnitude > 0.001 then
			hum.CameraOffset = hum.CameraOffset:Lerp(Vector3.zero, 0.25)
		end
	end
end)
