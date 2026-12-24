--!strict
-- DynamicAudioController.client.luau — Sistema Profesional de Audio Dinámico por Capas
-- CAZADORES ANDINOS: LA BASÍLICA (QUITO)
-- 3 SoundGroups separados (MusicGroup, AmbienceGroup, BossLayer) + Máquina de estados estricta ("Zone" | "Boss" | "Dead")
-- Garantiza: Cero solapamiento, crossfade suave, corte inmediato de música de jefe al morir y retorno a Plaza Central.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local AudioConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("AudioConfig"))
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local localPlayer = Players.LocalPlayer
local rng = Random.new()

-- ============================================================================
-- 1. CREACIÓN DE LOS 3 SOUND GROUPS (AISLADOS DE LOS SFX DE COMBATE)
-- ============================================================================
local function getOrCreateSoundGroup(name: string): (SoundGroup, ReverbSoundEffect, EqualizerSoundEffect)
	local sg = SoundService:FindFirstChild(name)
	if not sg or not sg:IsA("SoundGroup") then
		if sg then
			sg:Destroy()
		end
		local newSg = Instance.new("SoundGroup")
		newSg.Name = name
		newSg.Volume = 1.0
		newSg.Parent = SoundService
		sg = newSg
	end

	local rev = sg:FindFirstChild("DynamicReverb")
	if not rev or not rev:IsA("ReverbSoundEffect") then
		local r = Instance.new("ReverbSoundEffect")
		r.Name = "DynamicReverb"
		r.DecayTime = 0.8
		r.Density = 0.6
		r.Diffusion = 0.7
		r.WetLevel = -16
		r.DryLevel = 0
		r.Parent = sg
		rev = r
	end

	local eq = sg:FindFirstChild("DynamicEQ")
	if not eq or not eq:IsA("EqualizerSoundEffect") then
		local e = Instance.new("EqualizerSoundEffect")
		e.Name = "DynamicEQ"
		e.LowGain = 0
		e.MidGain = 0
		e.HighGain = 0
		e.Parent = sg
		eq = e
	end

	return sg :: SoundGroup, rev :: ReverbSoundEffect, eq :: EqualizerSoundEffect
end

local musicGroup, musicReverb, musicEQ = getOrCreateSoundGroup("MusicGroup")
local ambienceGroup, ambienceReverb, ambienceEQ = getOrCreateSoundGroup("AmbienceGroup")
local bossLayerGroup, bossReverb, bossEQ = getOrCreateSoundGroup("BossLayer")

local function createChannel(name: string, parent: Instance, group: SoundGroup): Sound
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("Sound") then
		existing:Stop()
		existing.Volume = 0
		existing.SoundGroup = group
		return existing
	end
	local s = Instance.new("Sound")
	s.Name = name
	s.Looped = true
	s.Volume = 0
	s.SoundGroup = group
	s.Parent = parent
	return s
end

local musicA = createChannel("MusicA", musicGroup, musicGroup)
local musicB = createChannel("MusicB", musicGroup, musicGroup)
local activeMusicChannel = musicA
local inactiveMusicChannel = musicB

local ambA = createChannel("AmbA", ambienceGroup, ambienceGroup)
local ambB = createChannel("AmbB", ambienceGroup, ambienceGroup)
local activeAmbChannel = ambA
local inactiveAmbChannel = ambB

local bossA = createChannel("BossA", bossLayerGroup, bossLayerGroup)
local bossB = createChannel("BossB", bossLayerGroup, bossLayerGroup)
local activeBossChannel = bossA
local inactiveBossChannel = bossB

local oneShotFolder = ambienceGroup:FindFirstChild("OneShots")
if not oneShotFolder then
	local f = Instance.new("Folder")
	f.Name = "OneShots"
	f.Parent = ambienceGroup
	oneShotFolder = f
end

-- ============================================================================
-- 2. ESTADO INTERNO Y MÁQUINA DE ESTADOS ESTRICTA
-- ============================================================================
export type AudioState = "Zone" | "Boss" | "Dead"

local currentState: AudioState = "Zone"
local currentZone: string = "PlazaCentral"
local currentMusicKey: string? = nil
local currentAmbKey: string? = nil

local activeBossName: string? = nil
local activeBossTier: "FinalBoss" | "MiniBoss" = "MiniBoss"
local activeBossPhase: number = 1
local activeBossTrackKey: string? = nil
local activeBossModel: Model? = nil
local lastBossHudTimestamp: number = 0

local pendingZoneCandidate: string? = nil
local pendingZoneSince: number = 0

local musicVolumeMult: number = tonumber(localPlayer:GetAttribute("MusicVolumeMult")) or 1.0
local oneShotSessionId: number = 0

local activeTweens: { [Instance]: Tween } = {}

local function tweenProp(inst: Instance, duration: number, props: { [string]: any }, style: Enum.EasingStyle?, onDone: (() -> ())?)
	local prev = activeTweens[inst]
	if prev then
		prev:Cancel()
		activeTweens[inst] = nil
	end
	local tw = TweenService:Create(
		inst,
		TweenInfo.new(math.max(0.05, duration), style or Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
		props
	)
	activeTweens[inst] = tw
	tw.Completed:Connect(function(playbackState)
		if activeTweens[inst] == tw then
			activeTweens[inst] = nil
		end
		if playbackState == Enum.PlaybackState.Completed and onDone then
			onDone()
		end
	end)
	tw:Play()
end

local function publishDebugAttributes()
	SoundService:SetAttribute("AudioState", currentState)
	SoundService:SetAttribute("AudioZone", currentZone)
	SoundService:SetAttribute("AudioBoss", activeBossName or "")
	SoundService:SetAttribute("AudioBossPhase", activeBossPhase)
end

-- ============================================================================
-- 3. DETECCIÓN DE ZONA POR COORDENADAS REALES DEL MAPA (CON FALLBACK SEGURO)
-- ============================================================================
local function detectZoneAtPosition(pos: Vector3): string
	-- Sala del Templo Dorado (Supay Chamán)
	if math.abs(pos.X - 8000) < 160 then
		return "Catacombs"
	end
	-- Catacumbas (Iwia / Subterráneo de la Basílica)
	if pos.X >= 4500 and pos.X < 7000 then
		return "Catacombs"
	end
	-- Interior de la Basílica (Pisos 1-3 + Torre de la Linterna)
	if pos.X >= 1800 and pos.X < 4500 then
		return "BasilicaInterior"
	end
	-- Ciudad Subterránea bajo Quito
	if pos.Y < -55 and pos.X < 1000 then
		return "CiudadOculta"
	end
	-- Default seguro: Plaza Central / Calles Coloniales / Plaza Grande
	return "PlazaCentral"
end

local function getPlayerPosition(): Vector3?
	local ch = localPlayer.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

local function isPlayerAlive(): boolean
	local ch = localPlayer.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Health > 0
end

-- ============================================================================
-- 4. APLICACIÓN DE ACÚSTICA (REVERB / EQ) Y CROSSFADES
-- ============================================================================
local function applyGroupAcoustics(rev: ReverbSoundEffect, eq: EqualizerSoundEffect, revPreset: AudioConfig.ReverbPreset, eqPreset: AudioConfig.EQPreset, duration: number)
	tweenProp(rev, duration, {
		DecayTime = revPreset.DecayTime,
		Density = revPreset.Density,
		Diffusion = revPreset.Diffusion,
		WetLevel = revPreset.WetLevel,
		DryLevel = revPreset.DryLevel,
	})
	tweenProp(eq, duration, {
		LowGain = eqPreset.LowGain,
		MidGain = eqPreset.MidGain,
		HighGain = eqPreset.HighGain,
	})
end

local function getAmbienceTargetVolume(ambKey: string?): number
	if not ambKey then
		return 0
	end
	local track = AudioConfig.TRACKS[ambKey]
	if not track then
		return 0
	end
	local duck = 1.0
	if currentState == "Boss" then
		local bossProfile = AudioConfig.BOSSES[activeBossTier]
		duck = bossProfile and bossProfile.AmbienceDuck or 0.30
	elseif currentState == "Dead" then
		duck = 0.35
	end
	return track.Volume * duck * musicVolumeMult
end

local function getZoneMusicTargetVolume(musicKey: string?): number
	if not musicKey then
		return 0
	end
	local track = AudioConfig.TRACKS[musicKey]
	if not track then
		return 0
	end
	if currentState ~= "Zone" then
		return 0
	end
	return track.Volume * musicVolumeMult
end

local function getBossTargetVolume(bossKey: string?): number
	if not bossKey or currentState ~= "Boss" then
		return 0
	end
	local track = AudioConfig.TRACKS[bossKey]
	if not track then
		return 0
	end
	return track.Volume * musicVolumeMult
end

local function crossfadeMusic(trackKey: string, duration: number)
	local track = AudioConfig.TRACKS[trackKey]
	if not track then
		return
	end
	local targetVol = getZoneMusicTargetVolume(trackKey)
	if currentMusicKey == trackKey and activeMusicChannel.IsPlaying then
		tweenProp(activeMusicChannel, duration, { Volume = targetVol, PlaybackSpeed = track.PlaybackSpeed })
		return
	end

	local oldCh = activeMusicChannel
	local newCh = inactiveMusicChannel
	activeMusicChannel = newCh
	inactiveMusicChannel = oldCh
	currentMusicKey = trackKey

	if oldCh.IsPlaying then
		tweenProp(oldCh, duration, { Volume = 0 }, Enum.EasingStyle.Sine, function()
			if oldCh ~= activeMusicChannel then
				oldCh:Stop()
			end
		end)
	end

	newCh.SoundId = track.Id
	newCh.PlaybackSpeed = track.PlaybackSpeed
	newCh.Volume = 0
	newCh.TimePosition = 0
	newCh:Play()
	tweenProp(newCh, duration, { Volume = targetVol })
end

local function crossfadeAmbience(ambKey: string, duration: number)
	local track = AudioConfig.TRACKS[ambKey]
	if not track then
		return
	end
	local targetVol = getAmbienceTargetVolume(ambKey)
	if currentAmbKey == ambKey and activeAmbChannel.IsPlaying then
		tweenProp(activeAmbChannel, duration, { Volume = targetVol, PlaybackSpeed = track.PlaybackSpeed })
		return
	end

	local oldCh = activeAmbChannel
	local newCh = inactiveAmbChannel
	activeAmbChannel = newCh
	inactiveAmbChannel = oldCh
	currentAmbKey = ambKey

	if oldCh.IsPlaying then
		tweenProp(oldCh, duration, { Volume = 0 }, Enum.EasingStyle.Sine, function()
			if oldCh ~= activeAmbChannel then
				oldCh:Stop()
			end
		end)
	end

	newCh.SoundId = track.Id
	newCh.PlaybackSpeed = track.PlaybackSpeed
	newCh.Volume = 0
	newCh.TimePosition = 0
	newCh:Play()
	tweenProp(newCh, duration, { Volume = targetVol })
end

local function crossfadeBossTrack(trackKey: string, speedMult: number, duration: number)
	local track = AudioConfig.TRACKS[trackKey]
	if not track then
		return
	end
	local targetVol = getBossTargetVolume(trackKey)
	local targetSpeed = track.PlaybackSpeed * speedMult

	if activeBossTrackKey == trackKey and activeBossChannel.IsPlaying then
		tweenProp(activeBossChannel, duration, { Volume = targetVol, PlaybackSpeed = targetSpeed })
		return
	end

	local oldCh = activeBossChannel
	local newCh = inactiveBossChannel
	activeBossChannel = newCh
	inactiveBossChannel = oldCh
	activeBossTrackKey = trackKey

	if oldCh.IsPlaying then
		tweenProp(oldCh, duration, { Volume = 0 }, Enum.EasingStyle.Sine, function()
			if oldCh ~= activeBossChannel then
				oldCh:Stop()
			end
		end)
	end

	newCh.SoundId = track.Id
	newCh.PlaybackSpeed = targetSpeed
	newCh.Volume = 0
	newCh.TimePosition = 0
	newCh:Play()
	tweenProp(newCh, duration, { Volume = targetVol })
end

local function stopBossLayer(fadeSeconds: number)
	activeBossTrackKey = nil
	for _, ch in ipairs({ bossA, bossB }) do
		if ch.IsPlaying or ch.Volume > 0.001 then
			tweenProp(ch, fadeSeconds, { Volume = 0 }, Enum.EasingStyle.Sine, function()
				if currentState ~= "Boss" then
					ch:Stop()
				end
			end)
		else
			ch:Stop()
		end
	end
end

-- ============================================================================
-- 5. PROGRAMADOR DE ONE-SHOTS NATURALES (GOTEO, CAMPANAS, RÁFAGAS DE VIENTO)
-- ============================================================================
local function startOneShotsForZone(zoneKey: string)
	oneShotSessionId += 1
	local mySession = oneShotSessionId
	local profile = AudioConfig.ZONES[zoneKey]
	if not profile or not profile.OneShots then
		return
	end

	for _, rule in ipairs(profile.OneShots) do
		task.spawn(function()
			-- Retraso inicial natural para no disparar todos al mismo segundo al spawnear
			task.wait(rng:NextNumber(rule.MinInterval * 0.45, rule.MaxInterval * 0.85))
			while oneShotSessionId == mySession do
				if currentState == "Zone" and currentZone == zoneKey and musicVolumeMult > 0.01 then
					local pickKey = rule.Keys[rng:NextInteger(1, #rule.Keys)]
					local track = AudioConfig.TRACKS[pickKey]
					if track then
						local s = Instance.new("Sound")
						s.Name = "OneShot_" .. pickKey
						s.SoundId = track.Id
						s.SoundGroup = ambienceGroup
						s.Volume = rule.Volume * musicVolumeMult
						s.PlaybackSpeed = rng:NextNumber(rule.MinPitch, rule.MaxPitch)
						s.Looped = false
						s.Parent = oneShotFolder
						s:Play()
						s.Ended:Connect(function()
							if s.Parent then
								s:Destroy()
							end
						end)
						task.delay(16, function()
							if s.Parent then
								s:Destroy()
							end
						end)
					end
				end
				task.wait(rng:NextNumber(rule.MinInterval, rule.MaxInterval))
			end
		end)
	end
end

-- ============================================================================
-- 6. TRANSICIONES DE ESTADO ("Zone" | "Boss" | "Dead")
-- ============================================================================
local function applyZoneAudio(zoneKey: string, forceRestart: boolean?)
	local profile = AudioConfig.ZONES[zoneKey] or AudioConfig.ZONES.PlazaCentral
	local resolvedZone = if AudioConfig.ZONES[zoneKey] then zoneKey else "PlazaCentral"

	local zoneChanged = (resolvedZone ~= currentZone) or forceRestart == true
	currentZone = resolvedZone

	applyGroupAcoustics(musicReverb, musicEQ, profile.Reverb, profile.MusicEQ, AudioConfig.TIMINGS.ZoneCrossfade)
	applyGroupAcoustics(ambienceReverb, ambienceEQ, profile.Reverb, profile.AmbienceEQ, AudioConfig.TIMINGS.AmbienceCrossfade)

	crossfadeMusic(profile.MusicKey, AudioConfig.TIMINGS.ZoneCrossfade)
	crossfadeAmbience(profile.AmbienceKey, AudioConfig.TIMINGS.AmbienceCrossfade)

	if zoneChanged then
		startOneShotsForZone(resolvedZone)
	end
	publishDebugAttributes()
end

local function enterZoneState(zoneKey: string, bossFadeOut: number?)
	currentState = "Zone"
	activeBossName = nil
	activeBossModel = nil
	activeBossPhase = 1
	stopBossLayer(bossFadeOut or AudioConfig.TIMINGS.BossExitFade)
	applyZoneAudio(zoneKey, true)
end

local function enterOrUpdateBossState(bossName: string, phase: number, bossModel: Model?)
	if currentState == "Dead" or not isPlayerAlive() then
		return
	end

	local tier = AudioConfig.GetBossTier(bossName)
	local profile = AudioConfig.BOSSES[tier]
	local clampedPhase = if phase >= 2 then 2 else 1

	local wasBoss = (currentState == "Boss")
	local phaseChanged = wasBoss and (clampedPhase ~= activeBossPhase)
	local tierChanged = wasBoss and (tier ~= activeBossTier)

	currentState = "Boss"
	activeBossName = bossName
	activeBossTier = tier
	activeBossPhase = clampedPhase
	if bossModel then
		activeBossModel = bossModel
	end

	-- Bajar música de zona a 0 y atenuar ambientación (30% MiniBoss / 25% FinalBoss)
	if activeMusicChannel.IsPlaying then
		tweenProp(activeMusicChannel, AudioConfig.TIMINGS.BossEnterFade, { Volume = 0 }, Enum.EasingStyle.Sine, function()
			if currentState == "Boss" then
				activeMusicChannel:Stop()
			end
		end)
	end
	if activeAmbChannel.IsPlaying then
		tweenProp(activeAmbChannel, AudioConfig.TIMINGS.BossEnterFade, {
			Volume = getAmbienceTargetVolume(currentAmbKey),
		})
	end

	applyGroupAcoustics(bossReverb, bossEQ, profile.Reverb, profile.EQ, 1.0)

	local trackKey = profile.Phase1Key
	local speedMult = 1.0
	if clampedPhase >= 2 then
		if profile.Phase2Key then
			trackKey = profile.Phase2Key
		else
			speedMult = profile.Phase2SpeedBoost
		end
	end

	local fadeTime = if phaseChanged then AudioConfig.TIMINGS.BossPhase2Crossfade elseif tierChanged then 1.2 else AudioConfig.TIMINGS.BossEnterFade
	crossfadeBossTrack(trackKey, speedMult, fadeTime)
	publishDebugAttributes()
end

local function handlePlayerDied()
	currentState = "Dead"
	activeBossName = nil
	activeBossModel = nil
	activeBossPhase = 1
	lastBossHudTimestamp = 0

	-- Corte inmediato con fade-out de 1.2s para la música del jefe
	stopBossLayer(AudioConfig.TIMINGS.DeathFadeOut)

	-- Atenuar música de zona y ambiente durante la pantalla de muerte
	if activeMusicChannel.IsPlaying then
		tweenProp(activeMusicChannel, AudioConfig.TIMINGS.DeathFadeOut, { Volume = 0 })
	end
	if activeAmbChannel.IsPlaying then
		tweenProp(activeAmbChannel, AudioConfig.TIMINGS.DeathFadeOut, {
			Volume = getAmbienceTargetVolume(currentAmbKey),
		})
	end
	publishDebugAttributes()
end

local function bindCharacter(character: Model)
	-- Al respawnear, cancelar inmediatamente cualquier rastro de Boss y evaluar zona actual
	activeBossName = nil
	activeBossModel = nil
	activeBossPhase = 1
	lastBossHudTimestamp = 0
	currentState = "Zone"
	stopBossLayer(0.4)

	local hum = character:WaitForChild("Humanoid", 8) :: Humanoid?
	if hum then
		hum.Died:Connect(handlePlayerDied)
	end

	local root = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	local spawnZone = if root then detectZoneAtPosition(root.Position) else "PlazaCentral"
	pendingZoneCandidate = nil
	applyZoneAudio(spawnZone, true)
end

-- ============================================================================
-- 7. DETECCIÓN DE JEFES CERCANOS / HUÍDA / MUERTE DEL JEFE
-- ============================================================================
local BOSS_MODEL_NAMES = {
	"SupayChaman_TempleBoss",
	"Iwia",
	"LaTunda_MiniBoss",
	"LaDamaTapada",
	"ElChuzalongo",
}

local function findNearestActiveBoss(playerPos: Vector3): (Model?, string?, number)
	local bestModel: Model? = nil
	local bestName: string? = nil
	local bestDist = math.huge
	local bestPhase = 1

	local function checkModel(m: Instance)
		if not m:IsA("Model") then
			return
		end
		local hum = m:FindFirstChildOfClass("Humanoid")
		local root = m:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not hum or hum.Health <= 0 or not root then
			return
		end
		local tier = AudioConfig.GetBossTier(m.Name)
		local maxDist = if tier == "FinalBoss" then 130 else 80
		local dist = (root.Position - playerPos).Magnitude
		if dist <= maxDist and dist < bestDist then
			-- Para Supay Chamán, solo activar si ya salió del estado "Chained" o está cerca en combate
			local bossState = m:GetAttribute("BossState")
			if bossState == "Chained" or bossState == "Dead" then
				return
			end
			bestDist = dist
			bestModel = m
			bestName = m.Name
			local hpRatio = if hum.MaxHealth > 0 then hum.Health / hum.MaxHealth else 1
			local attrPhase = tonumber(m:GetAttribute("Phase")) or 1
			bestPhase = if attrPhase >= 2 or hpRatio < 0.5 then 2 else 1
		end
	end

	for _, name in ipairs(BOSS_MODEL_NAMES) do
		local found = workspace:FindFirstChild(name)
		if found then
			checkModel(found)
		end
	end

	local enemiesFolder = workspace:FindFirstChild("Enemies")
	if enemiesFolder then
		for _, child in ipairs(enemiesFolder:GetChildren()) do
			local lower = string.lower(child.Name)
			if string.find(lower, "tunda", 1, true)
				or string.find(lower, "iwia", 1, true)
				or string.find(lower, "supay", 1, true)
				or string.find(lower, "dama", 1, true)
				or string.find(lower, "chuzalongo", 1, true)
			then
				checkModel(child)
			end
		end
	end

	return bestModel, bestName, bestPhase
end

-- ============================================================================
-- 8. CONEXIONES DE EVENTOS (BOSS HUD, PORTALES, VOLUMEN HUD, PERSONAJE)
-- ============================================================================
Remotes.Get("BossHUDUpdate").OnClientEvent:Connect(function(data: any)
	if type(data) ~= "table" then
		return
	end
	if currentState == "Dead" or not isPlayerAlive() then
		return
	end

	local hp = tonumber(data.Health) or 0
	local maxHp = math.max(1, tonumber(data.MaxHealth) or 1)
	local visible = data.Visible == true
	local defeated = data.Defeated == true

	if visible and not defeated and hp > 0 then
		lastBossHudTimestamp = os.clock()
		local bossName = tostring(data.Name or "Jefe")
		local phase = tonumber(data.Phase) or (if (hp / maxHp) < 0.5 then 2 else 1)
		enterOrUpdateBossState(bossName, phase, activeBossModel)
	elseif currentState == "Boss" then
		lastBossHudTimestamp = 0
		local pos = getPlayerPosition()
		local zone = if pos then detectZoneAtPosition(pos) else "PlazaCentral"
		enterZoneState(zone, AudioConfig.TIMINGS.BossExitFade)
	end
end)

Remotes.Get("BasilicaTransition").OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" or currentState == "Dead" then
		return
	end
	local dest = string.lower(tostring(payload.Zone or payload.Destination or payload.Label or ""))
	local targetZone: string? = nil
	if string.find(dest, "catacumb", 1, true) or string.find(dest, "catacomb", 1, true) then
		targetZone = "Catacombs"
	elseif string.find(dest, "basil", 1, true) or string.find(dest, "interior", 1, true) or string.find(dest, "linterna", 1, true) then
		targetZone = "BasilicaInterior"
	elseif string.find(dest, "plaza", 1, true) then
		targetZone = "PlazaCentral"
	elseif string.find(dest, "oculta", 1, true) or string.find(dest, "subterr", 1, true) then
		targetZone = "CiudadOculta"
	end

	if targetZone then
		if currentState == "Boss" then
			enterZoneState(targetZone, 1.0)
		else
			applyZoneAudio(targetZone, false)
		end
	else
		task.delay(0.6, function()
			if currentState == "Zone" then
				local pos = getPlayerPosition()
				applyZoneAudio(if pos then detectZoneAtPosition(pos) else "PlazaCentral", false)
			end
		end)
	end
end)

-- Respetar el botón existente de volumen/mute del HUD ("Música 100%" / "50%" / "Mute")
localPlayer:GetAttributeChangedSignal("MusicVolumeMult"):Connect(function()
	musicVolumeMult = math.clamp(tonumber(localPlayer:GetAttribute("MusicVolumeMult")) or 1.0, 0, 1)
	if currentState == "Zone" then
		tweenProp(activeMusicChannel, 0.25, { Volume = getZoneMusicTargetVolume(currentMusicKey) })
		tweenProp(activeAmbChannel, 0.25, { Volume = getAmbienceTargetVolume(currentAmbKey) })
	elseif currentState == "Boss" then
		tweenProp(activeBossChannel, 0.25, { Volume = getBossTargetVolume(activeBossTrackKey) })
		tweenProp(activeAmbChannel, 0.25, { Volume = getAmbienceTargetVolume(currentAmbKey) })
	end
end)

localPlayer.CharacterAdded:Connect(bindCharacter)
if localPlayer.Character then
	task.spawn(bindCharacter, localPlayer.Character)
else
	applyZoneAudio("PlazaCentral", true)
end

-- ============================================================================
-- 9. BUCLE MONITOR DE ZONA + DISTANCIA/ESTADO DE JEFE (CADA 0.5s)
-- ============================================================================
task.spawn(function()
	while true do
		task.wait(AudioConfig.TIMINGS.MonitorInterval)

		if not isPlayerAlive() then
			if currentState ~= "Dead" then
				handlePlayerDied()
			end
			continue
		end

		local pos = getPlayerPosition()
		if not pos then
			continue
		end

		local detectedZone = detectZoneAtPosition(pos)

		-- Verificar si hay un jefe vivo/activo cerca o si el jefe actual murió/se alejó
		local nearBossModel, nearBossName, nearBossPhase = findNearestActiveBoss(pos)

		if currentState == "Boss" then
			local hudFresh = (os.clock() - lastBossHudTimestamp) < 4.0
			local modelAlive = false
			if activeBossModel and activeBossModel.Parent then
				local bHum = activeBossModel:FindFirstChildOfClass("Humanoid")
				local bRoot = activeBossModel:FindFirstChild("HumanoidRootPart") :: BasePart?
				if bHum and bHum.Health > 0 and bRoot then
					local maxRange = if activeBossTier == "FinalBoss" then 155 else 100
					if (bRoot.Position - pos).Magnitude <= maxRange then
						modelAlive = true
						local hpRatio = if bHum.MaxHealth > 0 then bHum.Health / bHum.MaxHealth else 1
						local attrPhase = tonumber(activeBossModel:GetAttribute("Phase")) or 1
						local newPhase = if attrPhase >= 2 or hpRatio < 0.5 then 2 else 1
						if newPhase ~= activeBossPhase and activeBossName then
							enterOrUpdateBossState(activeBossName, newPhase, activeBossModel)
						end
					end
				end
			end

			-- Si el jefe murió o el jugador huyó fuera del área y el HUD ya no está activo
			if not modelAlive and not hudFresh then
				if nearBossModel and nearBossName then
					enterOrUpdateBossState(nearBossName, nearBossPhase, nearBossModel)
				else
					enterZoneState(detectedZone, AudioConfig.TIMINGS.BossExitFade)
				end
			end
		elseif currentState == "Zone" then
			-- Si se acerca a un jefe activo que aún no disparó BossHUDUpdate
			if nearBossModel and nearBossName then
				enterOrUpdateBossState(nearBossName, nearBossPhase, nearBossModel)
				continue
			end

			-- Histéresis de 0.6s para evitar parpadeos de música en bordes de zonas
			if detectedZone ~= currentZone then
				if pendingZoneCandidate ~= detectedZone then
					pendingZoneCandidate = detectedZone
					pendingZoneSince = os.clock()
				elseif (os.clock() - pendingZoneSince) >= AudioConfig.TIMINGS.ZoneHysteresis then
					pendingZoneCandidate = nil
					applyZoneAudio(detectedZone, false)
				end
			else
				pendingZoneCandidate = nil
			end
		end
	end
end)

-- ============================================================================
-- 10. AUDITORÍA AUTOMÁTICA DE PRELOAD EN OUTPUT (CERO SILENCIOS)
-- ============================================================================
task.spawn(function()
	task.wait(1.0)
	print("====================================================================================")
	print("[DynamicAudio] AUDITORÍA DE PISTAS LEGACY REEMPLAZADAS:")
	for _, old in ipairs(AudioConfig.LEGACY_AUDIT) do
		print(string.format("  - %s | %s | %s", old.Source, old.SoundId, old.Role))
	end

	local preloadFolder = Instance.new("Folder")
	preloadFolder.Name = "_AudioPreloadAudit"
	preloadFolder.Parent = SoundService

	local keys = {}
	for k in pairs(AudioConfig.TRACKS) do
		table.insert(keys, k)
	end
	table.sort(keys)

	local checkList = {}
	for _, key in ipairs(keys) do
		local def = AudioConfig.TRACKS[key]
		local s = Instance.new("Sound")
		s.Name = key
		s.SoundId = def.Id
		s.Parent = preloadFolder
		table.insert(checkList, { Key = key, Def = def, Sound = s })
	end

	pcall(function()
		ContentProvider:PreloadAsync(preloadFolder:GetChildren())
	end)
	task.wait(0.5)

	print("------------------------------------------------------------------------------------")
	print("Clave Audio | Categoría (Zona/Ambiente/Jefe) | SoundId | TimeLength (s) | Estado Carga")
	print("------------------------------------------------------------------------------------")
	local okCount = 0
	for _, item in ipairs(checkList) do
		local loaded = item.Sound.IsLoaded and item.Sound.TimeLength > 0
		if loaded then
			okCount += 1
		end
		print(string.format(
			"%s | %s | %s | %.2fs | %s",
			item.Key,
			item.Def.Category,
			item.Def.Id,
			item.Sound.TimeLength,
			loaded and "OK" or "ERROR"
		))
	end
	print(string.format("[DynamicAudio] Precarga finalizada: %d/%d pistas listas.", okCount, #checkList))
	print("====================================================================================")

	preloadFolder:Destroy()
end)
