--!strict
-- QuestService.luau — Sistema modular de Misiones Crípticas (sin flechas ni marcadores) + NPC Cantuña
-- Misión 1: "La Piedra que Faltó" (+250 XP + 250 monedas)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local ArmorService = require(script.Parent:WaitForChild("ArmorService"))

local QuestService = {}

export type QuestState = "NotStarted" | "Active" | "ReadyToTurnIn" | "Completed"

export type QuestDef = {
	Id: string,
	Title: string,
	OfferText: string,
	ReminderText: string,
	CompleteText: string,
	AfterText: string,
	XPReward: number,
	CoinReward: number,
}

-- Listado modular de misiones (fácil de extender con futuros encargos de Cantuña)
local QUESTS: { [string]: QuestDef } = {
	MissingStone = {
		Id = "MissingStone",
		Title = "La Piedra que Faltó",
		OfferText = "Cazador... la iglesia parece terminada ante los ojos del pueblo, pero falta una sola piedra sagrada para sellar mi pacto. No busques arriba donde reza la gente... baja a las entrañas frías de las Catacumbas. Donde el agua oscura susurra entre la piedra rota y el silencio pesa más que el hierro, allí quedó olvidada mi última piedra.",
		ReminderText = "Aún no siento el peso de esa piedra en tus manos. Recuerda: abajo en las Catacumbas, donde el agua oscura susurra entre la piedra rota...",
		CompleteText = "¡La encontraste! Con esta última piedra el pacto al fin respira en paz. Toma estas monedas y mi gratitud, Cazador... descansa un instante, porque pronto tendré nuevos encargos en las sombras de Quito.",
		AfterText = "La piedra ya reposa en su sitio, Cazador. Mantente atento; pronto tendré nuevos encargos para ti.",
		XPReward = 250,
		CoinReward = 250,
	},
}

local playerQuests: { [Player]: { [string]: QuestState } } = {}
local cantunaModel: Model? = nil
local cantunaHead: BasePart? = nil
local cantunaHeadBaseCF: CFrame? = nil

local function getQuestState(player: Player, questId: string): QuestState
	local map = playerQuests[player]
	if not map then
		map = {}
		playerQuests[player] = map
	end
	return map[questId] or "NotStarted"
end

local function setQuestState(player: Player, questId: string, st: QuestState)
	local map = playerQuests[player]
	if not map then
		map = {}
		playerQuests[player] = map
	end
	map[questId] = st
	player:SetAttribute("Quest_" .. questId, st)
end

local function paintCantunaPart(p: BasePart)
	local sa = p:FindFirstChildOfClass("SurfaceAppearance")
	if sa then sa:Destroy() end
	if p:IsA("MeshPart") then (p :: MeshPart).TextureID = "" end
	local n = p.Name
	if n == "UpperTorso" or n == "Poncho" then
		p.Color = Color3.fromRGB(145, 32, 32)
		p.Material = Enum.Material.Fabric
	elseif n == "Hat_BandAndFeathers" then
		p.Color = Color3.fromRGB(220, 175, 55)
		p.Material = Enum.Material.Fabric
	elseif n == "SashAndBag" or n == "Sandals" then
		p.Color = Color3.fromRGB(95, 62, 38)
		p.Material = Enum.Material.Leather
	elseif n == "CrossedArms_Shirt" or n == "LegWarmers" then
		p.Color = Color3.fromRGB(220, 212, 198)
		p.Material = Enum.Material.Fabric
	elseif n == "Hat" or n == "Head_Hair" or n == "LowerTorso" then
		p.Color = Color3.fromRGB(45, 34, 28)
		p.Material = Enum.Material.Fabric
	else
		p.Color = Color3.fromRGB(185, 130, 95)
		p.Material = Enum.Material.SmoothPlastic
	end
end

local function spawnCantunaInPlaza()
	-- Si ya existe el Avatar R15 nativo Cantuna_NPC en Workspace (Zona Segura), úsalo directo sin sobrescribir sus colores ni accesorios
	local existingR15 = Workspace:FindFirstChild("Cantuna_NPC")
	local model: Model
	if existingR15 and existingR15:IsA("Model") and existingR15:GetAttribute("IsR15NPC") == true then
		model = existingR15
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = (d.Name == "HumanoidRootPart")
			end
		end
	else
		local old = Workspace:FindFirstChild("Cantuna_NPC_World")
		if old then old:Destroy() end

		local safeX, safeZ = -16.0, 178.0
		local hit = Workspace:Raycast(Vector3.new(safeX, 30, safeZ), Vector3.new(0, -60, 0))
		local groundY = if hit then hit.Position.Y else 0.5
		local spawnPos = Vector3.new(safeX, groundY, safeZ)

		local assets = ReplicatedStorage:FindFirstChild("Assets")
		local npcs = assets and assets:FindFirstChild("NPCs")
		local tpl = npcs and npcs:FindFirstChild("Cantuna_NPC")
		if tpl and tpl:IsA("Model") then
			model = tpl:Clone()
			model.Name = "Cantuna_NPC_World"
			model.PrimaryPart = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			model:PivotTo(CFrame.lookAt(spawnPos + Vector3.new(0, 3, 0), Vector3.new(0, groundY + 3, 198)))
			local cf, sz = model:GetBoundingBox()
			model:PivotTo(model:GetPivot() + Vector3.new(0, groundY - (cf.Position.Y - sz.Y * 0.5), 0))
			model.Parent = Workspace
		else
			return
		end
	end

	local host = model:FindFirstChild("UpperTorso", true) or model:FindFirstChild("HumanoidRootPart", true) or model:FindFirstChildWhichIsA("BasePart", true)
	if host and host:IsA("BasePart") then
		local oldP = host:FindFirstChild("TalkCantunaPrompt")
		if oldP then oldP:Destroy() end
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "TalkCantunaPrompt"
		prompt.ObjectText = "Cantuña"
		prompt.ActionText = "Hablar con Cantuña"
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Parent = host

		prompt.Triggered:Connect(function(player: Player)
			local q = QUESTS.MissingStone
			local st = getQuestState(player, q.Id)
			if st == "NotStarted" then
				setQuestState(player, q.Id, "Active")
				Remotes.Get("QuestDialog"):FireClient(player, {
					Speaker = "CANTUÑA",
					Title = q.Title,
					Text = q.OfferText,
					ButtonText = "Entendido",
				})
			elseif st == "Active" then
				Remotes.Get("QuestDialog"):FireClient(player, {
					Speaker = "CANTUÑA",
					Title = q.Title,
					Text = q.ReminderText,
					ButtonText = "Seguiré buscando",
				})
			elseif st == "ReadyToTurnIn" then
				setQuestState(player, q.Id, "Completed")
				ProgressionService.AddXP(player, q.XPReward)
				GameLoop.AddCoins(player, q.CoinReward)
				ArmorService.GrantUnlock(player, "Armor_02_GuerreroCaranqui")
				-- Guardar misión completada en SessionData.CompletedQuests + ForceSave
				local api = game:GetService("ServerStorage"):FindFirstChild("PlayerDataAPI")
				local getFn = api and api:FindFirstChild("GetData")
				local commitFn = api and api:FindFirstChild("CommitData")
				local saveFn = api and api:FindFirstChild("ForceSave")
				if getFn and getFn:IsA("BindableFunction") then
					local data = getFn:Invoke(player)
					if type(data) == "table" then
						if type(data.CompletedQuests) ~= "table" then data.CompletedQuests = {} end
						local exists = false
						for _, id in ipairs(data.CompletedQuests) do
							if id == q.Id then exists = true; break end
						end
						if not exists then table.insert(data.CompletedQuests, q.Id) end
						if type(data.Quests) ~= "table" then data.Quests = {} end
						data.Quests[q.Id] = "Completed"
						-- Recompensa Legendaria de Cantuña: Filo del Pacto de Cantuña
						if type(data.OwnedWeapons) ~= "table" then data.OwnedWeapons = { "EstoqueColonial" } end
						local hasPacto = false
						for _, wid in ipairs(data.OwnedWeapons) do
							if wid == "FiloPactoCantuna" then hasPacto = true; break end
						end
						if not hasPacto then
							table.insert(data.OwnedWeapons, "FiloPactoCantuna")
						end
						if commitFn and commitFn:IsA("BindableFunction") then
							commitFn:Invoke(player, data)
						end
					end
				end
				if saveFn and saveFn:IsA("BindableFunction") then
					task.spawn(function() saveFn:Invoke(player) end)
				end
				Remotes.Get("QuestDialog"):FireClient(player, {
					Speaker = "CANTUÑA",
					Title = q.Title .. " — COMPLETADA",
					Text = q.CompleteText,
					RewardText = string.format("+%d XP  |  +%d Monedas  |  Filo del Pacto de Cantuña", q.XPReward, q.CoinReward),
					ButtonText = "Aceptar Recompensa",
				})
			else
				Remotes.Get("QuestDialog"):FireClient(player, {
					Speaker = "CANTUÑA",
					Title = "Encargos de Quito",
					Text = q.AfterText,
					ButtonText = "Cerrar",
				})
			end
		end)
	end

	cantunaModel = model
	-- Animación idle suave con Motor6D Waist y Neck nativos del Avatar R15
	local waist = model:FindFirstChild("Waist", true)
	local neck = model:FindFirstChild("Neck", true)
	if waist and waist:IsA("Motor6D") then
		local baseW = waist.C0
		local baseN = if neck and neck:IsA("Motor6D") then neck.C0 else nil
		RunService.Heartbeat:Connect(function()
			if not model.Parent or not waist.Parent then return end
			local t = os.clock()
			local b = math.sin(t * 1.9)
			waist.C0 = baseW * CFrame.new(0, b * 0.03, 0) * CFrame.Angles(math.rad(b * 1.2), 0, 0)
			if neck and neck:IsA("Motor6D") and baseN then
				neck.C0 = baseN * CFrame.Angles(math.rad(b * 1.5), math.rad(math.sin(t * 0.7) * 6), 0)
			end
		end)
	end
end

local function bindMissingStone()
	local cc = Workspace:FindFirstChild("CatacombsChamber")
	local stone = cc and (cc:FindFirstChild("Cantuña_MissingStone") or cc:FindFirstChild("Cantuna_MissingStone"))
	if not stone then
		return
	end
	local prompt = stone:FindFirstChildWhichIsA("ProximityPrompt", true)
	if not prompt then
		return
	end
	prompt.Triggered:Connect(function(player: Player)
		local st = getQuestState(player, "MissingStone")
		if st == "Completed" then
			Remotes.Get("VendorNotify"):FireClient(player, {
				Text = "Ya devolviste la Piedra Sagrada a Cantuña.",
				Success = true,
			})
			return
		end
		if st == "ReadyToTurnIn" then
			Remotes.Get("VendorNotify"):FireClient(player, {
				Text = "Ya llevas la Piedra Sagrada. Vuelve con Cantuña en la Plaza.",
				Success = true,
			})
			return
		end
		setQuestState(player, "MissingStone", "ReadyToTurnIn")
		Remotes.Get("VendorNotify"):FireClient(player, {
			Text = "Recogiste la Piedra Sagrada de Cantuña. Regresa con él a la Plaza.",
			Success = true,
		})
	end)
end

function QuestService.ExportData(player: Player): { [string]: string }
	local out: { [string]: string } = {}
	local map = playerQuests[player]
	if map then
		for questId, st in pairs(map) do
			out[questId] = st
		end
	end
	return out
end

function QuestService.ApplySavedData(player: Player, savedQuests: { [string]: string }?)
	if type(savedQuests) ~= "table" then
		return
	end
	local map: { [string]: QuestState } = {}
	for questId, rawState in pairs(savedQuests) do
		if type(questId) == "string"
			and (rawState == "NotStarted" or rawState == "Active" or rawState == "ReadyToTurnIn" or rawState == "Completed")
		then
			local validState = rawState :: QuestState
			map[questId] = validState
			player:SetAttribute("Quest_" .. questId, validState)
		end
	end
	playerQuests[player] = map
end

function QuestService.CleanupPlayer(player: Player)
	playerQuests[player] = nil
end

function QuestService.Init()
	task.defer(function()
		spawnCantunaInPlaza()
		bindMissingStone()

		-- Animación idle sutil de Cantuña: respiración + leve giro de cabeza hacia el jugador cercano
		RunService.Heartbeat:Connect(function()
			if not cantunaHead or not cantunaHeadBaseCF or not cantunaHead.Parent then
				return
			end
			local now = os.clock()
			local breath = math.sin(now * 1.8) * 0.05
			local targetCF = cantunaHeadBaseCF * CFrame.new(0, breath, 0)
			for _, plr in ipairs(Players:GetPlayers()) do
				local r = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if r and (r.Position - cantunaHeadBaseCF.Position).Magnitude <= 16 then
					local flat = Vector3.new(r.Position.X, cantunaHeadBaseCF.Position.Y, r.Position.Z)
					local lookCF = CFrame.lookAt(cantunaHeadBaseCF.Position, flat)
					targetCF = cantunaHeadBaseCF:Lerp(lookCF, 0.35) * CFrame.new(0, breath, 0)
					break
				end
			end
			cantunaHead.CFrame = cantunaHead.CFrame:Lerp(targetCF, 0.12)
		end)
	end)

	print("[QuestService] Cantuña y Misión Críptica 'La Piedra que Faltó' activos.")
end

return QuestService
