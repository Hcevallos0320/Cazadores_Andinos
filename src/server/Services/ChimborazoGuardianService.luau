--!strict
-- ChimborazoGuardianService.luau — Anciano Guardián de la Ciudad Perdida (animación Idle solemne + cristal rotativo
-- + diálogo cinematográfico paginado + banner de entrada + cofres del Chimborazo)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))

local ChimborazoGuardianService = {}

local GUARDIAN_PAGES: { string } = {
	"Detente, viajero... Has descendido más allá de los murmullos de Quito, hasta el umbral que nadie osa nombrar.",
	"Tras esta puerta grabada en oro antiguo duerme la Ciudad Perdida bajo los Andes: santuarios olvidados que el Chimborazo sepultó hace siglos.",
	"Los sellos que guardan este paso aún resisten. Solo cuando un Cazador domine los horrores de la Basílica y venza las profundidades de las Catacumbas, la piedra cederá.",
	"Templa tu hoja, fortalece tu espíritu y conquista el Abismo primero... Cuando estés listo, la Ciudad Perdida abrirá su destino ante ti.",
}

local lastTriggerToast: { [Player]: number } = {}

local function setupGuardianIdleAnimation(npc: Model)
	local headGroup = npc:FindFirstChild("HeadGroup")
	local headAnchor = headGroup and headGroup:FindFirstChild("Head") :: BasePart?
	local torsoGroup = npc:FindFirstChild("TorsoGroup")
	local staffGroup = npc:FindFirstChild("CeremonialStaff")
	local crystal = staffGroup and staffGroup:FindFirstChild("StaffFloatingCrystal") :: BasePart?
	local sunHalo = staffGroup and staffGroup:FindFirstChild("StaffSunHalo") :: BasePart?

	-- Guardar CFrames relativos iniciales de cabeza y torso para animación suave sin drift
	local headBaseCF = if headAnchor then headAnchor.CFrame else nil
	local headRelParts: { { Part: BasePart, Rel: CFrame } } = {}
	if headGroup and headBaseCF then
		for _, d in ipairs(headGroup:GetDescendants()) do
			if d:IsA("BasePart") then
				table.insert(headRelParts, { Part = d, Rel = headBaseCF:ToObjectSpace(d.CFrame) })
			end
		end
	end

	local torsoParts: { { Part: BasePart, BaseCF: CFrame } } = {}
	if torsoGroup then
		for _, d in ipairs(torsoGroup:GetDescendants()) do
			if d:IsA("BasePart") then
				table.insert(torsoParts, { Part = d, BaseCF = d.CFrame })
			end
		end
	end

	local crystalBaseCF = if crystal then crystal.CFrame else nil
	local haloBaseCF = if sunHalo then sunHalo.CFrame else nil
	local currentYaw = 0.0

	RunService.Heartbeat:Connect(function(dt: number)
		if not npc.Parent then
			return
		end
		local t = os.clock()
		local breathY = math.sin(t * 1.35) * 0.065

		-- 1. Respiración solemne del torso y manto
		for _, entry in ipairs(torsoParts) do
			if entry.Part.Parent then
				entry.Part.CFrame = entry.BaseCF * CFrame.new(0, breathY, 0)
			end
		end

		-- 2. Giro suave de la cabeza mirando al jugador cercano (<= 24 studs)
		if headBaseCF and #headRelParts > 0 then
			local desiredYaw = math.sin(t * 0.45) * math.rad(6)
			local nearestDist = 24.0
			local nearestPos: Vector3? = nil
			for _, plr in ipairs(Players:GetPlayers()) do
				local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if r then
					local d = (r.Position - headBaseCF.Position).Magnitude
					if d < nearestDist then
						nearestDist = d
						nearestPos = r.Position
					end
				end
			end

			if nearestPos then
				local toPlr = Vector3.new(nearestPos.X - headBaseCF.Position.X, 0, nearestPos.Z - headBaseCF.Position.Z)
				if toPlr.Magnitude > 0.5 then
					local localDir = headBaseCF:VectorToObjectSpace(toPlr.Unit)
					-- En Roblox LookVector apunta a -Z local
					local yaw = math.atan2(-localDir.X, -localDir.Z)
					desiredYaw = math.clamp(yaw, math.rad(-38), math.rad(38))
				end
			end

			local alpha = math.clamp(dt * 3.5, 0, 1)
			currentYaw = currentYaw + (desiredYaw - currentYaw) * alpha
			local headAnimCF = headBaseCF * CFrame.new(0, breathY * 1.15, 0) * CFrame.Angles(math.rad(math.sin(t * 1.35) * 1.4), currentYaw, 0)
			for _, entry in ipairs(headRelParts) do
				if entry.Part.Parent then
					entry.Part.CFrame = headAnimCF * entry.Rel
				end
			end
		end

		-- 3. Sol Andino / cristal flotante rotando lentamente sobre el báculo
		local bob = math.sin(t * 2.1) * 0.14
		if crystal and crystal.Parent and crystalBaseCF then
			crystal.CFrame = CFrame.new(crystalBaseCF.Position + Vector3.new(0, bob, 0))
				* CFrame.Angles(math.rad(45) + t * 0.55, t * 1.15, math.rad(45))
		end
		if sunHalo and sunHalo.Parent and haloBaseCF then
			sunHalo.CFrame = CFrame.new(haloBaseCF.Position + Vector3.new(0, bob, 0))
				* CFrame.Angles(math.rad(72) + math.sin(t * 1.1) * 0.18, -t * 0.85, 0)
		end
	end)
end

function ChimborazoGuardianService.Init()
	local npc = Workspace:FindFirstChild("GuardianChimborazo_NPC", true)
	if npc and npc:IsA("Model") then
		local host = npc:FindFirstChild("HumanoidRootPart")
			or npc:FindFirstChild("UpperTorso", true)
			or npc:FindFirstChildWhichIsA("BasePart", true)
		if host and host:IsA("BasePart") then
			local prompt = host:FindFirstChild("TalkGuardianPrompt") :: ProximityPrompt?
			if not prompt then
				local p = Instance.new("ProximityPrompt")
				p.Name = "TalkGuardianPrompt"
				p.ActionText = "Hablar con el Anciano"
				p.ObjectText = "Anciano Guardián"
				p.KeyboardKeyCode = Enum.KeyCode.E
				p.MaxActivationDistance = 14
				p.RequiresLineOfSight = false
				p.Parent = host
				prompt = p
			end

			if prompt then
				prompt.Triggered:Connect(function(player: Player)
					Remotes.Get("QuestDialog"):FireClient(player, {
						Speaker = "ANCIANO GUARDIÁN",
						SpeakerTitle = "CUSTODIO DE LA CIUDAD PERDIDA",
						Title = "EL SELLO BAJO LOS ANDES",
						Pages = GUARDIAN_PAGES,
						NpcModel = npc,
						ButtonText = "Seguiré mi camino",
					})
				end)
			end
		end

		setupGuardianIdleAnimation(npc)
		print("[ChimborazoGuardianService] Anciano Guardián (rediseño solemne + báculo rotativo + diálogo cinematográfico) activo.")
	end

	-- Regla de lore: todo texto visible del mundo habla solo de Quito (sin 'Chimborazo')
	local runes = Workspace:FindFirstChild("LostCity_DoorRunes", true)
	local runeLbl = runes and runes:FindFirstChildWhichIsA("TextLabel", true)
	if runeLbl then
		(runeLbl :: TextLabel).Text = "✦  INTI  ·  QUITO ANTIGUO  ·  UMBRAL SELLADO  ✦"
	end

	-- Conectar CiudadOculta_EntranceTrigger -> Banner estilo Dark Souls / Elden Ring (cooldown 15s)
	local trigger = Workspace:FindFirstChild("CiudadOculta_EntranceTrigger", true)
	if trigger and trigger:IsA("BasePart") then
		trigger.Touched:Connect(function(hit: BasePart)
			local char = hit.Parent
			if not char then
				return
			end
			local plr = Players:GetPlayerFromCharacter(char)
			if not plr then
				return
			end
			local now = os.clock()
			if (now - (lastTriggerToast[plr] or 0)) < 15.0 then
				return
			end
			lastTriggerToast[plr] = now
			Remotes.Get("ZoneBanner"):FireClient(plr, {
				Title = "CIUDAD PERDIDA BAJO QUITO",
				Subtitle = "SANTUARIO SUBTERRÁNEO BAJO LA PIEDRA",
				Duration = 4.0,
			})
		end)
		print("[ChimborazoGuardianService] CiudadOculta_EntranceTrigger conectado a ZoneBanner.")
	end

	Players.PlayerRemoving:Connect(function(plr: Player)
		lastTriggerToast[plr] = nil
	end)

	-- Cofres de tesoro antiguos de la Ciudad Oculta (CollectionService "ChimborazoChest")
	local openedByPlayer: { [Player]: { [Model]: boolean } } = {}
	for _, chest in ipairs(CollectionService:GetTagged("ChimborazoChest")) do
		if chest:IsA("Model") then
			local prompt = chest:FindFirstChild("OpenChestPrompt", true)
			if prompt and prompt:IsA("ProximityPrompt") then
				prompt.Triggered:Connect(function(player: Player)
					local map = openedByPlayer[player]
					if not map then
						map = {}
						openedByPlayer[player] = map
					end
					if map[chest] then
						Remotes.Get("VendorNotify"):FireClient(player, {
							Text = "Ya reclamaste el tesoro de este cofre.",
							Success = false,
						})
						return
					end
					map[chest] = true
					local coins = tonumber(chest:GetAttribute("RewardCoins")) or 120
					GameLoop.AddCoins(player, coins)
					Remotes.Get("VendorNotify"):FireClient(player, {
						Text = string.format("✦ ¡Tesoro del Chimborazo encontrado! +%d Monedas ✦", coins),
						Success = true,
					})
				end)
			end
		end
	end
end

return ChimborazoGuardianService
