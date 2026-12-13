--!strict
-- VolcanoService.luau — Ciclo de erupción periódica (cada 75–110 s, duración 12 s) para Workspace.AndeanVolcano

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local VolcanoService = {}
local isErupting = false

local ERUPTION_DURATION = 12.0
local MIN_INTERVAL = 75
local MAX_INTERVAL = 110

local function spawnVisualLavaRocks(craterPos: Vector3)
	-- Dispara 14 rocas volcánicas incandescentes (100% visuales, CanCollide = false) en arcos altos
	for i = 1, 14 do
		task.delay((i - 1) * 0.65, function()
			if not isErupting then
				return
			end
			local rock = Instance.new("Part")
			rock.Name = "VolcanicBombFX"
			rock.Shape = Enum.PartType.Ball
			local sz = math.random(4, 8)
			rock.Size = Vector3.new(sz, sz, sz)
			rock.Color = Color3.fromRGB(255, 92, 20)
			rock.Material = Enum.Material.Neon
			rock.Anchored = true
			rock.CanCollide = false
			rock.CanQuery = false
			rock.CastShadow = false
			rock.CFrame = CFrame.new(craterPos + Vector3.new(math.random(-14, 14), 8, math.random(-14, 14)))
			rock.Parent = Workspace

			local angle = math.random() * math.pi * 2
			local hSpeed = math.random(35, 85)
			local vx = math.cos(angle) * hSpeed
			local vz = math.sin(angle) * hSpeed
			local vy = math.random(120, 175)
			local gravity = 72
			local t0 = os.clock()

			task.spawn(function()
				while rock.Parent and (os.clock() - t0) < 4.2 do
					local dt = RunService.Heartbeat:Wait()
					vy -= gravity * dt
					rock.CFrame = rock.CFrame + Vector3.new(vx * dt, vy * dt, vz * dt)
					if rock.Position.Y < 40 then
						break
					end
				end
				if rock.Parent then
					rock:Destroy()
				end
			end)
			Debris:AddItem(rock, 4.5)
		end)
	end
end

function VolcanoService.TriggerEruption()
	if isErupting then
		return
	end
	local volc = Workspace:FindFirstChild("AndeanVolcano")
	local core = volc and volc:FindFirstChild("VolcanoCraterCore") :: BasePart?
	if not core then
		return
	end

	isErupting = true
	local craterLight = core:FindFirstChild("CraterLight") :: PointLight?
	local fire = core:FindFirstChild("EruptionFire") :: ParticleEmitter?
	local sparks = core:FindFirstChild("EruptionSparks") :: ParticleEmitter?
	local smoke = core:FindFirstChild("VolcanoSmoke") :: ParticleEmitter?

	-- 1. Alerta + intensificación de luz del cráter y fuego
	if craterLight then
		TweenService:Create(craterLight, TweenInfo.new(1.2), {
			Brightness = 14.0,
			Color = Color3.fromRGB(255, 115, 25),
		}):Play()
	end
	if fire then fire.Enabled = true end
	if sparks then sparks.Enabled = true end
	if smoke then smoke.Rate = 32 end

	Remotes.Get("VolcanoEruption"):FireAllClients({
		Active = true,
		Duration = ERUPTION_DURATION,
	})

	-- 2. Chorro visual de rocas volcánicas
	spawnVisualLavaRocks(core.Position)

	-- 3. Restaurar estado calmado tras 12 s
	task.delay(ERUPTION_DURATION, function()
		isErupting = false
		if fire and fire.Parent then fire.Enabled = false end
		if sparks and sparks.Parent then sparks.Enabled = false end
		if smoke and smoke.Parent then smoke.Rate = 14 end
		if craterLight and craterLight.Parent then
			TweenService:Create(craterLight, TweenInfo.new(2.0), {
				Brightness = 4.5,
				Color = Color3.fromRGB(255, 95, 25),
			}):Play()
		end
		Remotes.Get("VolcanoEruption"):FireAllClients({
			Active = false,
			Duration = 0,
		})
	end)
end

function VolcanoService.Init()
	task.spawn(function()
		while true do
			local waitSec = math.random(MIN_INTERVAL, MAX_INTERVAL)
			task.wait(waitSec)
			VolcanoService.TriggerEruption()
			task.wait(ERUPTION_DURATION + 1)
		end
	end)
	print("[VolcanoService] Volcán Andino activo (erupciones periódicas cada 75–110 s).")
end

return VolcanoService
