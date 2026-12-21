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

-- 2. Destello de anticipación estilo RPG (Telegraphing):
--    - "Parryable" (default): Diamante/estrella Amarillo-Blanco brillante + sonido metálico agudo (bloqueable y parryable)
--    - "Heavy" (imbloqueable): Diamante/estrella Rojo intenso + alerta grave (exige esquivar con Dash)
function EnemyVFXController.PlayTelegraphFlash(pos: Vector3, theme: string?, attackKind: string?, duration: number?)
	local isHeavy = (attackKind == "Heavy" or attackKind == "Unblockable")
	local dur = math.clamp(duration or 0.50, 0.35, 1.1)
	local flashColor = if isHeavy then Color3.fromRGB(255, 34, 48) else Color3.fromRGB(255, 232, 118)
	local coreColor = if isHeavy then Color3.fromRGB(255, 145, 145) else Color3.fromRGB(255, 255, 245)
	local node = makeAnchor(pos, dur + 0.35)

	local warnSfx = Instance.new("Sound")
	warnSfx.SoundId = "rbxassetid://12222030"
	warnSfx.Volume = if isHeavy then 0.72 else 0.58
	warnSfx.PlaybackSpeed = if isHeavy then 1.12 else 1.78
	warnSfx.RollOffMaxDistance = 58
	warnSfx.Parent = node
	warnSfx:Play()

	local pl = Instance.new("PointLight")
	pl.Color = flashColor
	pl.Brightness = if isHeavy then 5.8 else 4.6
	pl.Range = 24
	pl.Shadows = false
	pl.Parent = node
	TweenService:Create(pl, TweenInfo.new(dur), { Brightness = 0 }):Play()

	-- Indicador brillante tipo diamante/estrella estilo Deepwoken / Action-RPG
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(0, 72, 0, 72)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 95
	bb.Parent = node

	local outer = Instance.new("Frame")
	outer.AnchorPoint = Vector2.new(0.5, 0.5)
	outer.Position = UDim2.fromScale(0.5, 0.5)
	outer.Size = UDim2.new(0, 12, 0, 12)
	outer.Rotation = 45
	outer.BackgroundColor3 = flashColor
	outer.BackgroundTransparency = 0.08
	outer.BorderSizePixel = 0
	outer.Parent = bb

	local oStroke = Instance.new("UIStroke")
	oStroke.Color = coreColor
	oStroke.Thickness = 2.6
	oStroke.Parent = outer

	local horiz = Instance.new("Frame")
	horiz.AnchorPoint = Vector2.new(0.5, 0.5)
	horiz.Position = UDim2.fromScale(0.5, 0.5)
	horiz.Size = UDim2.new(0, 8, 0, 4)
	horiz.BackgroundColor3 = coreColor
	horiz.BorderSizePixel = 0
	horiz.Parent = bb
	Instance.new("UICorner", horiz).CornerRadius = UDim.new(1, 0)

	local vert = Instance.new("Frame")
	vert.AnchorPoint = Vector2.new(0.5, 0.5)
	vert.Position = UDim2.fromScale(0.5, 0.5)
	vert.Size = UDim2.new(0, 4, 0, 8)
	vert.BackgroundColor3 = coreColor
	vert.BorderSizePixel = 0
	vert.Parent = bb
	Instance.new("UICorner", vert).CornerRadius = UDim.new(1, 0)

	local targetSz = if isHeavy then 36 else 28
	TweenService:Create(outer, TweenInfo.new(dur * 0.55, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = UDim2.new(0, targetSz, 0, targetSz),
		Rotation = 135,
	}):Play()
	TweenService:Create(horiz, TweenInfo.new(dur * 0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.new(0, targetSz * 1.9, 0, 4),
	}):Play()
	TweenService:Create(vert, TweenInfo.new(dur * 0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.new(0, 4, 0, targetSz * 1.9),
	}):Play()

	task.delay(dur * 0.62, function()
		if bb.Parent then
			TweenService:Create(outer, TweenInfo.new(dur * 0.38), { BackgroundTransparency = 1, Size = UDim2.new(0, targetSz * 1.35, 0, targetSz * 1.35) }):Play()
			TweenService:Create(oStroke, TweenInfo.new(dur * 0.38), { Transparency = 1 }):Play()
			TweenService:Create(horiz, TweenInfo.new(dur * 0.38), { BackgroundTransparency = 1 }):Play()
			TweenService:Create(vert, TweenInfo.new(dur * 0.38), { BackgroundTransparency = 1 }):Play()
		end
	end)

	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(flashColor, coreColor)
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(0.22, 0.38)
	pe.Speed = NumberRange.new(8, 16)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.LightEmission = 1.0
	pe.Rate = 0
	pe.Parent = node
	pe:Emit(if isHeavy then 22 else 14)
end

-- 2A. Telegrafiado de Área en el Suelo (círculo rojo translúcido que se llena durante el windup antes de detonar)
function EnemyVFXController.PlayGroundTelegraph(pos: Vector3, radius: number, duration: number, colorOverride: Color3?)
	local dur = math.clamp(duration or 0.65, 0.25, 2.0)
	local diam = math.max(3, radius * 2)
	local col = colorOverride or Color3.fromRGB(235, 32, 42)

	-- Borde exterior translúcido indicando el alcance real
	local outer = Instance.new("Part")
	outer.Name = "AoETelegraphOuter"
	outer.Shape = Enum.PartType.Cylinder
	outer.Size = Vector3.new(0.18, diam, diam)
	outer.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90))
	outer.Color = col
	outer.Material = Enum.Material.Neon
	outer.Transparency = 0.72
	outer.Anchored = true
	outer.CanCollide = false
	outer.CanQuery = false
	outer.CastShadow = false
	outer.Parent = Workspace

	-- Disco interior que se expande de 0% a 100% durante el windup
	local inner = Instance.new("Part")
	inner.Name = "AoETelegraphFill"
	inner.Shape = Enum.PartType.Cylinder
	inner.Size = Vector3.new(0.24, 0.6, 0.6)
	inner.CFrame = CFrame.new(pos + Vector3.new(0, 0.04, 0)) * CFrame.Angles(0, 0, math.rad(90))
	inner.Color = col
	inner.Material = Enum.Material.Neon
	inner.Transparency = 0.42
	inner.Anchored = true
	inner.CanCollide = false
	inner.CanQuery = false
	inner.CastShadow = false
	inner.Parent = Workspace

	TweenService:Create(inner, TweenInfo.new(dur, Enum.EasingStyle.Linear), {
		Size = Vector3.new(0.24, diam, diam),
		Transparency = 0.16,
	}):Play()

	Debris:AddItem(outer, dur + 0.08)
	Debris:AddItem(inner, dur + 0.08)
end

-- 2B. Aura oscura/morada de invocación (Bella Aurora — 1.0s windup)
function EnemyVFXController.PlaySummonAura(pos: Vector3, duration: number?)
	local dur = duration or 1.0
	EnemyVFXController.PlayGroundTelegraph(pos, 7.5, dur, Color3.fromRGB(148, 48, 232))

	local node = makeAnchor(pos + Vector3.new(0, 1.0, 0), dur + 0.6)
	local sfx = Instance.new("Sound")
	sfx.SoundId = "rbxassetid://9112775175"
	sfx.Volume = 0.65
	sfx.PlaybackSpeed = 1.45
	sfx.RollOffMaxDistance = 55
	sfx.Parent = node
	sfx:Play()

	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(Color3.fromRGB(165, 65, 255), Color3.fromRGB(75, 245, 145))
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.1), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(0.55, 0.95)
	pe.Speed = NumberRange.new(4, 10)
	pe.Acceleration = Vector3.new(0, 10, 0)
	pe.SpreadAngle = Vector2.new(40, 40)
	pe.LightEmission = 0.9
	pe.Rate = 32
	pe.Parent = node
	task.delay(dur, function()
		if pe.Parent then pe.Enabled = false end
	end)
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
			EnemyVFXController.PlayTelegraphFlash(payload.Position, theme, payload.AttackKind, tonumber(payload.Duration))
		elseif kind == "GroundTelegraph" and typeof(payload.Position) == "Vector3" then
			EnemyVFXController.PlayGroundTelegraph(payload.Position, tonumber(payload.Radius) or 10, tonumber(payload.Duration) or 0.65, payload.Color)
		elseif kind == "SummonAura" and typeof(payload.Position) == "Vector3" then
			EnemyVFXController.PlaySummonAura(payload.Position, tonumber(payload.Duration) or 1.0)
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
