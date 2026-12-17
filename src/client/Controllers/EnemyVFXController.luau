--!strict
-- EnemyVFXController.luau — Sistema centralizado y optimizado de VFX para TODOS los enemigos (Aya Huma, Minijefe Carmesí e Iwia):
--   1. Estelas de ataque (Trail) activadas solo durante el frame activo (ámbar Aya Huma, carmesí Minijefe, dorado/negro Iwia)
--   2. Destellos de anticipación (Telegraphing): PointLight breve + partículas convergentes
--   3. Ondas de impacto en el suelo: anillo expansivo TweenService + partículas de rocas/polvo
--   4. Feedback de golpe direccional, explosión metálica en Parry perfecto y disolución en cenizas al morir.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local ProceduralWeaponAnimator = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("ProceduralWeaponAnimator"))

local EnemyVFXController = {}
local initialized = false

type Palette = { Primary: Color3, Secondary: Color3 }

local PALETTES: { [string]: Palette } = {
	AyaHuma = { Primary = Color3.fromRGB(255, 175, 45), Secondary = Color3.fromRGB(215, 65, 25) },
	MiniBoss = { Primary = Color3.fromRGB(235, 28, 52), Secondary = Color3.fromRGB(95, 12, 24) },
	Iwia = { Primary = Color3.fromRGB(255, 195, 58), Secondary = Color3.fromRGB(28, 18, 36) },
	Executioner = { Primary = Color3.fromRGB(195, 32, 36), Secondary = Color3.fromRGB(65, 58, 62) },
	Necromancer = { Primary = Color3.fromRGB(95, 235, 130), Secondary = Color3.fromRGB(125, 45, 210) },
}

local function getPalette(theme: string?): Palette
	if theme and PALETTES[theme] then
		return PALETTES[theme]
	end
	return PALETTES.AyaHuma
end

local function makeAnchor(pos: Vector3, lifetime: number): Part
	local p = Instance.new("Part")
	p.Name = "EnemyVFX_Node"
	p.Size = Vector3.new(0.4, 0.4, 0.4)
	p.CFrame = CFrame.new(pos)
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CastShadow = false
	p.Parent = Workspace
	Debris:AddItem(p, lifetime)
	return p
end

-- 1. Estela de ataque (Trail) efímera en arma, garra o cola
function EnemyVFXController.AttachSwingTrail(part: BasePart?, theme: string?, duration: number?)
	if not part or not part.Parent then
		return
	end
	local pal = getPalette(theme)
	local dur = duration or 0.34
	local trail = part:FindFirstChild("EnemySwingTrail") :: Trail?
	if not trail then
		local half = math.max(1.2, part.Size.Y * 0.48)
		local a0 = Instance.new("Attachment")
		a0.Name = "VFXTrail0"
		a0.Position = Vector3.new(0, half, 0)
		a0.Parent = part
		local a1 = Instance.new("Attachment")
		a1.Name = "VFXTrail1"
		a1.Position = Vector3.new(0, -half, 0)
		a1.Parent = part

		local tr = Instance.new("Trail")
		tr.Name = "EnemySwingTrail"
		tr.Attachment0 = a0
		tr.Attachment1 = a1
		tr.Lifetime = 0.22
		tr.MinLength = 0.06
		tr.LightEmission = 0.85
		tr.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.12),
			NumberSequenceKeypoint.new(1, 1.0),
		})
		tr.Enabled = false
		tr.Parent = part
		trail = tr
	end
	if trail then
		trail.Color = ColorSequence.new(pal.Primary, pal.Secondary)
		trail.Enabled = true
		task.delay(dur, function()
			if trail and trail.Parent then
				trail.Enabled = false
			end
		end)
	end
end

-- 2. Destello de anticipación (Telegraphing): PointLight breve + partículas convergentes + sonido de advertencia
function EnemyVFXController.PlayTelegraphFlash(pos: Vector3, theme: string?)
	local pal = getPalette(theme)
	local node = makeAnchor(pos, 0.75)

	local warnSfx = Instance.new("Sound")
	warnSfx.SoundId = "rbxassetid://12222030"
	warnSfx.Volume = 0.55
	warnSfx.PlaybackSpeed = 1.65
	warnSfx.RollOffMaxDistance = 48
	warnSfx.Parent = node
	warnSfx:Play()

	local pl = Instance.new("PointLight")
	pl.Color = pal.Primary
	pl.Brightness = 4.6
	pl.Range = 22
	pl.Shadows = false
	pl.Parent = node
	TweenService:Create(pl, TweenInfo.new(0.45), { Brightness = 0 }):Play()

	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(pal.Primary, Color3.fromRGB(255, 250, 220))
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.0), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(0.24, 0.42)
	pe.Speed = NumberRange.new(8, 16)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.LightEmission = 1.0
	pe.Rate = 0
	pe.Parent = node
	pe:Emit(16)
end

-- 2B. Arco de Corte 3D de NPC (SlashVFX oscuro/rojo en el instante real del golpe)
function EnemyVFXController.PlaySlashArc(originCF: CFrame, style: string?, theme: string?, scale: number?)
	local pal = getPalette(theme)
	local safeStyle: ProceduralWeaponAnimator.SlashStyle = "HorizontalRL"
	if style == "HorizontalLR" or style == "DiagonalUp" or style == "ThrustCone" or style == "VerticalSlam" then
		safeStyle = style
	end
	ProceduralWeaponAnimator.SpawnSlashVFX(originCF, safeStyle, pal.Primary, pal.Secondary, scale or 1.25)

	local node = makeAnchor(originCF.Position, 0.7)
	local whoosh = Instance.new("Sound")
	whoosh.SoundId = "rbxassetid://12222216"
	whoosh.Volume = 0.6
	whoosh.PlaybackSpeed = 0.78
	whoosh.RollOffMaxDistance = 48
	whoosh.Parent = node
	whoosh:Play()
end

-- 3. Onda de impacto en el suelo (anillo expansivo + partículas de rocas/polvo)
function EnemyVFXController.PlayGroundWave(pos: Vector3, radius: number, theme: string?)
	local pal = getPalette(theme)
	local diam = radius * 2

	local ring = Instance.new("Part")
	ring.Name = "EnemyGroundWaveFX"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.55, 4, 4)
	ring.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90))
	ring.Color = pal.Primary
	ring.Material = Enum.Material.Neon
	ring.Transparency = 0.2
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CastShadow = false
	ring.Parent = Workspace

	TweenService:Create(ring, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.25, diam, diam),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 0.5)

	local dustNode = makeAnchor(pos + Vector3.new(0, 0.8, 0), 0.9)
	local dust = Instance.new("ParticleEmitter")
	dust.Color = ColorSequence.new(pal.Primary, Color3.fromRGB(85, 72, 65))
	dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.3), NumberSequenceKeypoint.new(1, 0) })
	dust.Lifetime = NumberRange.new(0.35, 0.65)
	dust.Speed = NumberRange.new(12, 24)
	dust.SpreadAngle = Vector2.new(75, 75)
	dust.LightEmission = 0.55
	dust.Rate = 0
	dust.Parent = dustNode
	dust:Emit(20)
end

-- 4. Feedback de golpe, Parry metálico y Muerte en cenizas
function EnemyVFXController.PlayParryBurst(pos: Vector3)
	local node = makeAnchor(pos, 0.7)
	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 235, 125)
	pl.Brightness = 5.0
	pl.Range = 20
	pl.Shadows = false
	pl.Parent = node
	TweenService:Create(pl, TweenInfo.new(0.35), { Brightness = 0 }):Play()

	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 245, 165), Color3.fromRGB(255, 195, 55))
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.65), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(0.22, 0.42)
	pe.Speed = NumberRange.new(16, 30)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.LightEmission = 1.0
	pe.Rate = 0
	pe.Parent = node
	pe:Emit(24)
end

function EnemyVFXController.PlayDeathAshes(pos: Vector3, theme: string?)
	local pal = getPalette(theme)
	local node = makeAnchor(pos, 1.4)
	local ash = Instance.new("ParticleEmitter")
	ash.Color = ColorSequence.new(pal.Primary, Color3.fromRGB(24, 20, 26))
	ash.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 0) })
	ash.Lifetime = NumberRange.new(0.65, 1.15)
	ash.Speed = NumberRange.new(4, 11)
	ash.Acceleration = Vector3.new(0, 8, 0)
	ash.SpreadAngle = Vector2.new(180, 180)
	ash.LightEmission = 0.4
	ash.Rate = 0
	ash.Parent = node
	ash:Emit(28)
end

function EnemyVFXController.Init()
	if initialized then
		return
	end
	initialized = true

	Remotes.Get("EnemyVFX").OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		local kind = payload.Kind
		local theme = payload.Theme
		if kind == "SwingTrail" and payload.Part and typeof(payload.Part) == "Instance" and payload.Part:IsA("BasePart") then
			EnemyVFXController.AttachSwingTrail(payload.Part, theme, tonumber(payload.Duration))
		elseif kind == "SlashArc" and typeof(payload.CFrame) == "CFrame" then
			EnemyVFXController.PlaySlashArc(payload.CFrame, payload.Style, theme, tonumber(payload.Scale))
		elseif kind == "Telegraph" and typeof(payload.Position) == "Vector3" then
			EnemyVFXController.PlayTelegraphFlash(payload.Position, theme)
		elseif kind == "GroundWave" and typeof(payload.Position) == "Vector3" then
			EnemyVFXController.PlayGroundWave(payload.Position, tonumber(payload.Radius) or 14, theme)
		elseif kind == "DeathAshes" and typeof(payload.Position) == "Vector3" then
			EnemyVFXController.PlayDeathAshes(payload.Position, theme)
		end
	end)

	Remotes.Get("ParrySuccess").OnClientEvent:Connect(function(data: any)
		if type(data) == "table" and typeof(data.Position) == "Vector3" then
			EnemyVFXController.PlayParryBurst(data.Position)
		end
	end)
end

return EnemyVFXController
