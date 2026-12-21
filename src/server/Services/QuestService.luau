--!strict
-- QuestService.luau — Cadena de 4 Misiones de Cantuña (SIN armas gratis) + Tablero de Misiones (Contratos Repetibles)
-- + Rastreador en vivo (MissionTrackerUpdate) y persistencia blindada en DataStore.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local ArmorService = require(script.Parent:WaitForChild("ArmorService"))

local QuestService = {}

export type QuestState = "NotStarted" | "Active" | "ReadyToTurnIn" | "Completed"

export type StoryQuestDef = {
	Id: string,
	Order: number,
	Title: string,
	ShortTitle: string,
	ObjectiveText: string,
	TargetLabel: string,
	GoalCount: number,
	XPReward: number,
	CoinReward: number,
	GrantsKey: boolean?,
	OfferPages: { string },
	ReminderPages: { string },
	CompletePages: { string },
}

export type ContractDef = {
	Id: string,
	Order: number,
	Title: string,
	Description: string,
	TargetLabel: string,
	GoalCount: number,
	CoinReward: number,
}

export type ActiveContractState = {
	Id: string,
	Progress: number,
	Ready: boolean,
}

-- ============================================================================
-- 1. CADENA DE 4 MISIONES PRINCIPALES DE CANTUÑA (NUNCA REGALA ARMAS)
-- ============================================================================
local STORY_ORDER: { string } = {
	"BaptismHunter",
	"PurifyNave",
	"MissingStone",
	"TowerStalker",
}

local STORY_QUESTS: { [string]: StoryQuestDef } = {
	BaptismHunter = {
		Id = "BaptismHunter",
		Order = 1,
		Title = "El Bautismo del Cazador",
		ShortTitle = "Bautismo del Cazador",
		ObjectiveText = "Derrota 6 Aya Humas en la Plaza Principal",
		TargetLabel = "Aya Humas",
		GoalCount = 6,
		XPReward = 60,
		CoinReward = 120,
		OfferPages = {
			"Bienvenido a Quito, Cazador. Antes de cruzar las puertas de mi Basílica, debes aprender a sobrevivir en la Plaza.",
			"Usa [Clic Izq] para encadenar tu combo de espada. Mantén [F] o [Clic Der] para bloquear golpes enemigos.",
			"Cuando el enemigo brille con un destello AMARILLO, presiona [F] justo a tiempo para ejecutar un PARRY y aturdirlo.",
			"Si ves un destello ROJO intenso, es imbloqueable: usa [Shift] para esquivar con Dash antes del impacto.",
			"Demuestra tu temple ahora: derrota 6 Aya Humas en la Plaza Principal y vuelve a hablar conmigo.",
		},
		ReminderPages = {
			"Recuerda: [Clic Izq] combo, [F / Clic Der] Parry al destello amarillo, [Shift] Dash ante destellos rojos.",
			"Derrota 6 Aya Humas en la Plaza Principal y regresa conmigo.",
		},
		CompletePages = {
			"¡Bien luchado, Cazador! Tu pulso es firme y ya dominas el ritmo del acero.",
			"Toma estas monedas y experiencia. Ahora que probaste tu filo afuera, tengo una prueba dentro del templo.",
		},
	},
	PurifyNave = {
		Id = "PurifyNave",
		Order = 2,
		Title = "Purificación de la Nave",
		ShortTitle = "Purificación de la Nave",
		ObjectiveText = "Derrota 5 espíritus dentro de la Basílica",
		TargetLabel = "Espíritus en Basílica",
		GoalCount = 5,
		XPReward = 120,
		CoinReward = 280,
		OfferPages = {
			"Las sombras han profanado los pasillos y balcones de la Basílica. Allí dentro moran espíritus mucho más fuertes.",
			"Antes de confiarte el secreto que ocultan las Catacumbas, debo saber que resistes la oscuridad del templo.",
			"Entra a la Basílica y derrota 5 espíritus (Aya Huma o Bella Aurora). Ten cuidado con los esqueletos de Aurora.",
		},
		ReminderPages = {
			"Aún resuenan demasiados lamentos dentro del templo, Cazador.",
			"Entra a la Basílica y derrota 5 espíritus entre sus pisos y habitaciones.",
		},
		CompletePages = {
			"Has limpiado la nave con coraje, Cazador. Ahora sé que puedo confiarte mi mayor secreto.",
			"Recibe tu recompensa y háblame de nuevo cuando estés listo para descender a las Catacumbas.",
		},
	},
	MissingStone = {
		Id = "MissingStone",
		Order = 3,
		Title = "La Piedra que Faltó",
		ShortTitle = "La Piedra que Faltó",
		ObjectiveText = "Encuentra la Piedra Sagrada en las Catacumbas",
		TargetLabel = "Piedra Sagrada",
		GoalCount = 1,
		XPReward = 180,
		CoinReward = 350,
		GrantsKey = true,
		OfferPages = {
			"La Basílica parece terminada ante los ojos de Quito, pero falta una piedra sagrada para sellar mi pacto.",
			"No busques arriba ni junto al riachuelo abierto. Adéntrate en el laberinto más hondo de las Catacumbas.",
			"En un rincón sin salida del osario más oscuro, oculta tras una columna rota y escombros viejos, allí quedó escondida.",
			"Tráeme esa piedra y te entregaré la Llave de la Basílica para abrir la Cámara Superior.",
		},
		ReminderPages = {
			"Aún no siento el peso de esa piedra en tus manos, Cazador.",
			"Búscala en el rincón sin salida más oscuro del laberinto de osarios en las Catacumbas, tras una columna quebrada...",
		},
		CompletePages = {
			"¡La encontraste! Con esta última piedra mi pacto al fin respira en paz.",
			"Como prometí, toma la Llave de la Basílica. La reja de la torre alta cederá para siempre ante ti.",
			"Lleva estas monedas y prepárate: en lo alto de la torre acecha La Tunda.",
		},
	},
	TowerStalker = {
		Id = "TowerStalker",
		Order = 4,
		Title = "La Acechadora de la Torre",
		ShortTitle = "Acechadora de la Torre",
		ObjectiveText = "Derrota a La Tunda (Nvl 22) en la Cámara Superior",
		TargetLabel = "La Tunda",
		GoalCount = 1,
		XPReward = 300,
		CoinReward = 600,
		OfferPages = {
			"Ahora que posees la Llave de la Basílica, la Cámara Superior de la Torre aguarda en el puente más alto.",
			"Allí anida La Tunda, la Acechadora Carmesí (Nivel 22). Es veloz, letal y castiga a quien se descuida.",
			"Abre la reja superior, derrótala y regresa conmigo para cerrar este capítulo en la Basílica.",
		},
		ReminderPages = {
			"La Tunda sigue acechando en la Cámara Superior de la Torre.",
			"Sube por el puente del tercer piso, abre la reja con tu Llave de la Basílica y derrótala.",
		},
		CompletePages = {
			"¡Asombroso! Has vencido a La Tunda y librado la torre alta de su maldición.",
			"Toma esta generosa recompensa, Cazador. Ahora estás listo para descender hacia Iwia en las Catacumbas y la Ciudad Perdida.",
		},
	},
}

local ALL_DONE_PAGES: { string } = {
	"Has cumplido todas mis pruebas con honor, Cazador. La Basílica y la Plaza te deben su respiro.",
	"Si necesitas más monedas para la Forja, revisa el Tablero de Misiones a mi lado: siempre hay contratos activos.",
}

-- ============================================================================
-- 2. CONTRATOS REPETIBLES DEL TABLERO DE MISIONES (1 ACTIVO A LA VEZ)
-- ============================================================================
local CONTRACT_ORDER: { string } = {
	"Contract_PlazaGuard",
	"Contract_BrokenVeil",
	"Contract_DeepCleanse",
	"Contract_LegendHunter",
}

local CONTRACTS: { [string]: ContractDef } = {
	Contract_PlazaGuard = {
		Id = "Contract_PlazaGuard",
		Order = 1,
		Title = "Guardia de la Plaza",
		Description = "Derrota 6 Aya Humas en la Plaza Principal o calles exteriores.",
		TargetLabel = "Aya Humas",
		GoalCount = 6,
		CoinReward = 100,
	},
	Contract_BrokenVeil = {
		Id = "Contract_BrokenVeil",
		Order = 2,
		Title = "Velo Roto",
		Description = "Derrota 6 Bellas Auroras dentro de la Basílica.",
		TargetLabel = "Bellas Auroras",
		GoalCount = 6,
		CoinReward = 280,
	},
	Contract_DeepCleanse = {
		Id = "Contract_DeepCleanse",
		Order = 3,
		Title = "Limpieza Profunda",
		Description = "Derrota 8 enemigos en las profundidades de las Catacumbas.",
		TargetLabel = "Enemigos Catacumbas",
		GoalCount = 8,
		CoinReward = 360,
	},
	Contract_LegendHunter = {
		Id = "Contract_LegendHunter",
		Order = 4,
		Title = "Cazador de Leyendas",
		Description = "Derrota a La Tunda (Torre) o a Iwia (Jefe de Catacumbas).",
		TargetLabel = "Jefe / Minijefe",
		GoalCount = 1,
		CoinReward = 500,
	},
}

-- Estado en memoria por jugador
local playerQuests: { [Player]: { [string]: QuestState } } = {}
local playerProgress: { [Player]: { [string]: number } } = {}
local playerContract: { [Player]: ActiveContractState } = {}

local cantunaModel: Model? = nil
local cantunaHead: BasePart? = nil
local cantunaHeadBaseCF: CFrame? = nil

local function ensurePlayerMaps(player: Player)
	if not playerQuests[player] then
		playerQuests[player] = {}
	end
	if not playerProgress[player] then
		playerProgress[player] = {}
	end
	if not playerContract[player] then
		playerContract[player] = { Id = "", Progress = 0, Ready = false }
	end
end

local function getQuestState(player: Player, questId: string): QuestState
	ensurePlayerMaps(player)
	return playerQuests[player][questId] or "NotStarted"
end

local function setQuestState(player: Player, questId: string, st: QuestState)
	ensurePlayerMaps(player)
	playerQuests[player][questId] = st
	player:SetAttribute("Quest_" .. questId, st)
end

local function getQuestProgress(player: Player, questId: string): number
	ensurePlayerMaps(player)
	return math.max(0, math.floor(playerProgress[player][questId] or 0))
end

local function setQuestProgress(player: Player, questId: string, val: number)
	ensurePlayerMaps(player)
	playerProgress[player][questId] = math.max(0, math.floor(val))
end

-- Devuelve la primera misión de la cadena que aún no ha sido completada
local function getCurrentStoryQuest(player: Player): StoryQuestDef?
	for _, qId in ipairs(STORY_ORDER) do
		if getQuestState(player, qId) ~= "Completed" then
			return STORY_QUESTS[qId]
		end
	end
	return nil
end

local function persistToDataStore(player: Player, grantBasilicaKey: boolean?)
	local api = ServerStorage:FindFirstChild("PlayerDataAPI")
	local getFn = api and api:FindFirstChild("GetData")
	local commitFn = api and api:FindFirstChild("CommitData")
	local syncFn = api and api:FindFirstChild("SyncUI")
	local saveFn = api and api:FindFirstChild("ForceSave")
	if getFn and getFn:IsA("BindableFunction") then
		local data = getFn:Invoke(player)
		if type(data) == "table" then
			data.Quests = QuestService.ExportData(player)
			data.QuestProgress = QuestService.ExportProgress(player)
			data.ActiveContract = QuestService.ExportContract(player)

			if type(data.CompletedQuests) ~= "table" then
				data.CompletedQuests = {}
			end
			for qId, st in pairs(data.Quests) do
				if st == "Completed" then
					local exists = false
					for _, v in ipairs(data.CompletedQuests) do
						if v == qId then
							exists = true
							break
						end
					end
					if not exists then
						table.insert(data.CompletedQuests, qId)
					end
				end
			end

			if grantBasilicaKey then
				data.HasLanternKey = true
				if type(data.KeyItems) ~= "table" then
					data.KeyItems = {}
				end
				data.KeyItems.LlaveBasilica = true
			end

			if commitFn and commitFn:IsA("BindableFunction") then
				commitFn:Invoke(player, data)
			end
		end
	end
	if syncFn and syncFn:IsA("BindableFunction") then
		syncFn:Invoke(player)
	end
	if saveFn and saveFn:IsA("BindableFunction") then
		task.spawn(function()
			saveFn:Invoke(player)
		end)
	end
end

-- ============================================================================
-- 3. SINCRONIZACIÓN DE RASTREADOR HUD Y TABLERO DE MISIONES
-- ============================================================================
function QuestService.SyncTracker(player: Player)
	if not player.Parent then
		return
	end
	ensurePlayerMaps(player)

	local storyEntry: { [string]: any }? = nil
	local curStory = getCurrentStoryQuest(player)
	if curStory then
		local st = getQuestState(player, curStory.Id)
		if st == "Active" or st == "ReadyToTurnIn" then
			local curCount = if st == "ReadyToTurnIn" then curStory.GoalCount else getQuestProgress(player, curStory.Id)
			storyEntry = {
				Id = curStory.Id,
				Title = curStory.ShortTitle,
				Objective = curStory.ObjectiveText,
				TargetLabel = curStory.TargetLabel,
				Progress = curCount,
				Goal = curStory.GoalCount,
				Ready = (st == "ReadyToTurnIn"),
				TurnInHint = if st == "ReadyToTurnIn" then "Vuelve con Cantuña" else nil,
			}
		end
	end

	local contractEntry: { [string]: any }? = nil
	local cState = playerContract[player]
	if cState and cState.Id ~= "" and CONTRACTS[cState.Id] then
		local cDef = CONTRACTS[cState.Id]
		contractEntry = {
			Id = cDef.Id,
			Title = cDef.Title,
			TargetLabel = cDef.TargetLabel,
			Progress = math.min(cDef.GoalCount, cState.Progress),
			Goal = cDef.GoalCount,
			Ready = cState.Ready,
			CoinReward = cDef.CoinReward,
			TurnInHint = if cState.Ready then "Cobra en el Tablero" else nil,
		}
	end

	Remotes.Get("MissionTrackerUpdate"):FireClient(player, {
		Story = storyEntry,
		Contract = contractEntry,
	})
end

function QuestService.BuildMissionBoardPayload(player: Player): { [string]: any }
	ensurePlayerMaps(player)

	local curStory = getCurrentStoryQuest(player)
	local storyPayload: { [string]: any }
	if curStory then
		local st = getQuestState(player, curStory.Id)
		local prog = if st == "ReadyToTurnIn" then curStory.GoalCount else getQuestProgress(player, curStory.Id)
		storyPayload = {
			AllCompleted = false,
			Id = curStory.Id,
			Order = curStory.Order,
			TotalQuests = #STORY_ORDER,
			Title = curStory.Title,
			Objective = curStory.ObjectiveText,
			TargetLabel = curStory.TargetLabel,
			State = st,
			Progress = prog,
			Goal = curStory.GoalCount,
			CoinReward = curStory.CoinReward,
			XPReward = curStory.XPReward,
			GrantsKey = curStory.GrantsKey == true,
		}
	else
		storyPayload = {
			AllCompleted = true,
			TotalQuests = #STORY_ORDER,
			Title = "Historia de la Basílica Completada",
			Objective = "Has completado las 4 pruebas de Cantuña.",
			State = "Completed",
		}
	end

	local cState = playerContract[player]
	local contractsList: { { [string]: any } } = {}
	for _, cId in ipairs(CONTRACT_ORDER) do
		local cDef = CONTRACTS[cId]
		local isActive = (cState.Id == cDef.Id)
		table.insert(contractsList, {
			Id = cDef.Id,
			Title = cDef.Title,
			Description = cDef.Description,
			TargetLabel = cDef.TargetLabel,
			Goal = cDef.GoalCount,
			CoinReward = cDef.CoinReward,
			IsActive = isActive,
			Progress = if isActive then math.min(cDef.GoalCount, cState.Progress) else 0,
			Ready = if isActive then cState.Ready else false,
		})
	end

	return {
		Story = storyPayload,
		ActiveContractId = cState.Id,
		Contracts = contractsList,
	}
end

function QuestService.OpenMissionBoard(player: Player)
	Remotes.Get("MissionBoardOpen"):FireClient(player, QuestService.BuildMissionBoardPayload(player))
end

-- ============================================================================
-- 4. PROGRESO EN TIEMPO REAL AL DERROTAR ENEMIGOS
-- ============================================================================
local function isBasilicaZone(zone: string): boolean
	return string.sub(zone, 1, 16) == "BasilicaInterior"
end

function QuestService.OnEnemyKilled(player: Player, profileKey: string, enemyZone: string)
	if not player or not player.Parent then
		return
	end
	ensurePlayerMaps(player)

	local changed = false

	-- A. Historia Principal (Cantuña)
	local curStory = getCurrentStoryQuest(player)
	if curStory and getQuestState(player, curStory.Id) == "Active" then
		local matches = false
		if curStory.Id == "BaptismHunter" then
			matches = (profileKey == "AyaHuma" and (enemyZone == "Plaza" or enemyZone == ""))
		elseif curStory.Id == "PurifyNave" then
			matches = ((profileKey == "AyaHuma" or profileKey == "BellaAurora") and isBasilicaZone(enemyZone))
		elseif curStory.Id == "TowerStalker" then
			matches = (profileKey == "MinijefeSalaLlave")
		end

		if matches then
			local nextVal = math.min(curStory.GoalCount, getQuestProgress(player, curStory.Id) + 1)
			setQuestProgress(player, curStory.Id, nextVal)
			changed = true
			if nextVal >= curStory.GoalCount then
				setQuestState(player, curStory.Id, "ReadyToTurnIn")
				Remotes.Get("VendorNotify"):FireClient(player, {
					Text = string.format("¡Misión lista: %s! Regresa con Cantuña en la Plaza.", curStory.Title),
					Success = true,
					Golden = true,
				})
			end
		end
	end

	-- B. Contrato Repetible Activo
	local cState = playerContract[player]
	if cState and cState.Id ~= "" and not cState.Ready then
		local cDef = CONTRACTS[cState.Id]
		if cDef then
			local cMatch = false
			if cDef.Id == "Contract_PlazaGuard" then
				cMatch = (profileKey == "AyaHuma" and (enemyZone == "Plaza" or enemyZone == "CentroHistorico" or enemyZone == ""))
			elseif cDef.Id == "Contract_BrokenVeil" then
				cMatch = (profileKey == "BellaAurora" and isBasilicaZone(enemyZone))
			elseif cDef.Id == "Contract_DeepCleanse" then
				cMatch = (enemyZone == "Catacombs" and (profileKey == "AyaHuma" or profileKey == "BellaAurora"))
			elseif cDef.Id == "Contract_LegendHunter" then
				cMatch = (profileKey == "MinijefeSalaLlave" or profileKey == "JefeCatacumbas")
			end

			if cMatch then
				cState.Progress = math.min(cDef.GoalCount, cState.Progress + 1)
				changed = true
				if cState.Progress >= cDef.GoalCount then
					cState.Ready = true
					Remotes.Get("VendorNotify"):FireClient(player, {
						Text = string.format("¡Contrato '%s' completado! Cobra +%d Monedas en el Tablero.", cDef.Title, cDef.CoinReward),
						Success = true,
						Golden = true,
					})
				end
			end
		end
	end

	if changed then
		QuestService.SyncTracker(player)
	end
end

-- ============================================================================
-- 5. INTERACCIÓN CON CANTUÑA (CADENA PROGRESIVA, NUNCA REGALA ARMAS)
-- ============================================================================
local function completeStoryQuest(player: Player, q: StoryQuestDef, model: Model)
	setQuestState(player, q.Id, "Completed")
	setQuestProgress(player, q.Id, q.GoalCount)

	ProgressionService.AddXP(player, q.XPReward)
	GameLoop.AddCoins(player, q.CoinReward)

	-- REGLA ESTRICTA: Cantuña NUNCA regala ningún arma. Solo Monedas, XP y la Llave de la Basílica en Misión 3.
	local rewardSummary = string.format("+%d Monedas  ·  +%d XP", q.CoinReward, q.XPReward)
	if q.GrantsKey then
		player:SetAttribute("HasLanternKey", true)
		player:SetAttribute("HasBasilicaKey", true)
		local okA, ArmorService = pcall(function()
			return require(script.Parent:WaitForChild("ArmorService"))
		end)
		if okA and ArmorService then
			ArmorService.GrantUnlock(player, "Armor_02_GuerreroCaranqui")
		end
		rewardSummary = "LLAVE DE LA BASÍLICA  ·  " .. rewardSummary
		Remotes.Get("VendorNotify"):FireClient(player, {
			Text = "¡Has obtenido la Llave de la Basílica!",
			Success = true,
			Golden = true,
		})
	end

	persistToDataStore(player, q.GrantsKey == true)
	QuestService.SyncTracker(player)

	Remotes.Get("QuestDialog"):FireClient(player, {
		Speaker = "CANTUÑA",
		SpeakerTitle = "MAESTRO CONSTRUCTOR DE QUITO",
		Title = q.Title .. " — COMPLETADA",
		Pages = q.CompletePages,
		NpcModel = model,
		RewardText = rewardSummary,
		ButtonText = "Aceptar Recompensa",
	})
end

local function spawnCantunaInPlaza()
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
		if old then
			old:Destroy()
		end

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

	local host = model:FindFirstChild("UpperTorso", true)
		or model:FindFirstChild("HumanoidRootPart", true)
		or model:FindFirstChildWhichIsA("BasePart", true)
	if host and host:IsA("BasePart") then
		local oldP = host:FindFirstChild("TalkCantunaPrompt")
		if oldP then
			oldP:Destroy()
		end
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "TalkCantunaPrompt"
		prompt.ObjectText = "Cantuña"
		prompt.ActionText = "Hablar con Cantuña"
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Parent = host

		prompt.Triggered:Connect(function(player: Player)
			local curStory = getCurrentStoryQuest(player)
			if not curStory then
				-- Todas las misiones completadas (asegurar llave activa)
				if player:GetAttribute("HasLanternKey") ~= true then
					player:SetAttribute("HasLanternKey", true)
					player:SetAttribute("HasBasilicaKey", true)
				end
				Remotes.Get("QuestDialog"):FireClient(player, {
					Speaker = "CANTUÑA",
					SpeakerTitle = "MAESTRO CONSTRUCTOR DE QUITO",
					Title = "Encargos de Quito",
					Pages = ALL_DONE_PAGES,
					NpcModel = model,
					ButtonText = "Cerrar",
				})
				return
			end

			local st = getQuestState(player, curStory.Id)
			if st == "NotStarted" then
				local rewardPreview = string.format("+%d Monedas  ·  +%d XP", curStory.CoinReward, curStory.XPReward)
				if curStory.GrantsKey then
					rewardPreview = "Llave de la Basílica  ·  " .. rewardPreview
				end
				Remotes.Get("QuestDialog"):FireClient(player, {
					Speaker = "CANTUÑA",
					SpeakerTitle = "MAESTRO CONSTRUCTOR DE QUITO",
					Title = string.format("Misión %d/%d — %s", curStory.Order, #STORY_ORDER, curStory.Title),
					Pages = curStory.OfferPages,
					NpcModel = model,
					QuestId = curStory.Id,
					ActionKind = "AcceptQuest",
					RewardText = "Recompensa: " .. rewardPreview,
					ButtonText = "Aceptar Misión",
				})
			elseif st == "Active" then
				local prog = getQuestProgress(player, curStory.Id)
				Remotes.Get("QuestDialog"):FireClient(player, {
					Speaker = "CANTUÑA",
					SpeakerTitle = "MAESTRO CONSTRUCTOR DE QUITO",
					Title = string.format("%s (%d/%d)", curStory.Title, prog, curStory.GoalCount),
					Pages = curStory.ReminderPages,
					NpcModel = model,
					QuestId = curStory.Id,
					ButtonText = "Seguiré adelante",
				})
			elseif st == "ReadyToTurnIn" then
				completeStoryQuest(player, curStory, model)
			end
		end)
	end

	cantunaModel = model
	local waist = model:FindFirstChild("Waist", true)
	local neck = model:FindFirstChild("Neck", true)
	if waist and waist:IsA("Motor6D") then
		local baseW = waist.C0
		local baseN = if neck and neck:IsA("Motor6D") then neck.C0 else nil
		RunService.Heartbeat:Connect(function()
			if not model.Parent or not waist.Parent then
				return
			end
			local t = os.clock()
			local b = math.sin(t * 1.9)
			waist.C0 = baseW * CFrame.new(0, b * 0.03, 0) * CFrame.Angles(math.rad(b * 1.2), 0, 0)
			if neck and neck:IsA("Motor6D") and baseN then
				neck.C0 = baseN * CFrame.Angles(math.rad(b * 1.5), math.rad(math.sin(t * 0.7) * 6), 0)
			end
		end)
	end
end

-- ============================================================================
-- 6. ENLACE DE LA PIEDRA DE CANTUÑA (MISIÓN 3) Y TABLERO DE MISIONES 3D
-- ============================================================================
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
		-- Permite recogerla si está en Misión 3 (o guardarla como lista si la descubrió explorando)
		if st == "NotStarted" then
			Remotes.Get("VendorNotify"):FireClient(player, {
				Text = "Encuentras una piedra sagrada tallada... Completa las primeras pruebas de Cantuña para entregársela.",
				Success = true,
				Golden = true,
			})
		else
			Remotes.Get("VendorNotify"):FireClient(player, {
				Text = "Recogiste la Piedra Sagrada de Cantuña. Regresa con él a la Plaza.",
				Success = true,
				Golden = true,
			})
		end
		setQuestProgress(player, "MissingStone", 1)
		setQuestState(player, "MissingStone", "ReadyToTurnIn")
		persistToDataStore(player, false)
		QuestService.SyncTracker(player)
	end)
end

local function bindMissionBoardPrompt()
	local board = Workspace:FindFirstChild("MissionBoard_Plaza", true)
	if not board then
		return
	end
	local prompt = board:FindFirstChild("OpenMissionBoardPrompt", true) :: ProximityPrompt?
	if not prompt then
		local host = board:FindFirstChild("BoardPanel", true) or board:FindFirstChildWhichIsA("BasePart", true)
		if host and host:IsA("BasePart") then
			local p = Instance.new("ProximityPrompt")
			p.Name = "OpenMissionBoardPrompt"
			p.ObjectText = "Tablero de Misiones"
			p.ActionText = "Tablero de Misiones"
			p.KeyboardKeyCode = Enum.KeyCode.E
			p.MaxActivationDistance = 12
			p.RequiresLineOfSight = false
			p.Parent = host
			prompt = p
		end
	end
	if prompt then
		prompt.Triggered:Connect(function(player: Player)
			QuestService.OpenMissionBoard(player)
		end)
		print("[QuestService] Tablero de Misiones 3D (MissionBoard_Plaza) enlazado.")
	end
end

-- ============================================================================
-- 7. EXPORTACIÓN / HIDRATACIÓN DE DATASTORE
-- ============================================================================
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

function QuestService.ExportProgress(player: Player): { [string]: number }
	local out: { [string]: number } = {}
	local map = playerProgress[player]
	if map then
		for questId, count in pairs(map) do
			out[questId] = count
		end
	end
	return out
end

function QuestService.ExportContract(player: Player): ActiveContractState
	local c = playerContract[player]
	if c then
		return { Id = c.Id, Progress = c.Progress, Ready = c.Ready }
	end
	return { Id = "", Progress = 0, Ready = false }
end

function QuestService.ApplySavedData(
	player: Player,
	savedQuests: { [string]: string }?,
	savedProgress: { [string]: number }?,
	savedContract: { [string]: any }?
)
	ensurePlayerMaps(player)
	local map: { [string]: QuestState } = {}
	if type(savedQuests) == "table" then
		for questId, rawState in pairs(savedQuests) do
			if type(questId) == "string"
				and (rawState == "NotStarted" or rawState == "Active" or rawState == "ReadyToTurnIn" or rawState == "Completed")
			then
				local validState = rawState :: QuestState
				map[questId] = validState
				player:SetAttribute("Quest_" .. questId, validState)
				if questId == "MissingStone" and validState == "Completed" then
					player:SetAttribute("HasLanternKey", true)
					player:SetAttribute("HasBasilicaKey", true)
				end
			end
		end
	end
	playerQuests[player] = map

	local progMap: { [string]: number } = {}
	if type(savedProgress) == "table" then
		for qId, rawVal in pairs(savedProgress) do
			if type(qId) == "string" and type(rawVal) == "number" then
				progMap[qId] = math.max(0, math.floor(rawVal))
			end
		end
	end
	playerProgress[player] = progMap

	local cState: ActiveContractState = { Id = "", Progress = 0, Ready = false }
	if type(savedContract) == "table" and type(savedContract.Id) == "string" and CONTRACTS[savedContract.Id] then
		local cDef = CONTRACTS[savedContract.Id]
		local pVal = math.clamp(math.floor(tonumber(savedContract.Progress) or 0), 0, cDef.GoalCount)
		cState = {
			Id = cDef.Id,
			Progress = pVal,
			Ready = (savedContract.Ready == true) or (pVal >= cDef.GoalCount),
		}
	end
	playerContract[player] = cState

	task.defer(function()
		QuestService.SyncTracker(player)
	end)
end

function QuestService.CleanupPlayer(player: Player)
	playerQuests[player] = nil
	playerProgress[player] = nil
	playerContract[player] = nil
end

-- ============================================================================
-- 8. INICIALIZACIÓN Y REMOTES (QuestAction + MissionBoardAction)
-- ============================================================================
function QuestService.Init()
	Remotes.Get("QuestAction").OnServerEvent:Connect(function(player: Player, payload: unknown)
		if type(payload) ~= "table" then
			return
		end
		local action = (payload :: any).Action
		local questId = (payload :: any).QuestId
		if action == "Accept" and type(questId) == "string" and STORY_QUESTS[questId] then
			local qDef = STORY_QUESTS[questId]
			local cur = getQuestState(player, questId)
			if cur == "NotStarted" then
				setQuestState(player, questId, "Active")
				setQuestProgress(player, questId, 0)
				persistToDataStore(player, false)
				QuestService.SyncTracker(player)
				Remotes.Get("VendorNotify"):FireClient(player, {
					Text = "Misión aceptada: " .. qDef.Title,
					Success = true,
					Golden = true,
				})
			end
		end
	end)

	Remotes.Get("MissionBoardAction").OnServerEvent:Connect(function(player: Player, payload: unknown)
		if type(payload) ~= "table" then
			return
		end
		ensurePlayerMaps(player)
		local action = tostring((payload :: any).Action or "")
		local contractId = tostring((payload :: any).ContractId or "")

		if action == "Refresh" then
			QuestService.OpenMissionBoard(player)
			return
		end

		if action == "AcceptContract" then
			local cDef = CONTRACTS[contractId]
			if not cDef then
				return
			end
			local curC = playerContract[player]
			if curC.Id ~= "" and curC.Id ~= contractId then
				Remotes.Get("VendorNotify"):FireClient(player, {
					Text = "Solo puedes tener 1 contrato repetible activo a la vez. Abandona o cobra el actual.",
					Success = false,
				})
				QuestService.OpenMissionBoard(player)
				return
			end
			playerContract[player] = { Id = cDef.Id, Progress = 0, Ready = false }
			persistToDataStore(player, false)
			QuestService.SyncTracker(player)
			QuestService.OpenMissionBoard(player)
			Remotes.Get("VendorNotify"):FireClient(player, {
				Text = string.format("Contrato aceptado: %s (+%d Monedas)", cDef.Title, cDef.CoinReward),
				Success = true,
				Golden = true,
			})
		elseif action == "ClaimContract" then
			local curC = playerContract[player]
			local cDef = CONTRACTS[curC.Id]
			if not cDef or not curC.Ready then
				return
			end
			GameLoop.AddCoins(player, cDef.CoinReward)
			playerContract[player] = { Id = "", Progress = 0, Ready = false }
			persistToDataStore(player, false)
			QuestService.SyncTracker(player)
			QuestService.OpenMissionBoard(player)
			Remotes.Get("VendorNotify"):FireClient(player, {
				Text = string.format("¡Contrato '%s' cobrado! +%d Monedas", cDef.Title, cDef.CoinReward),
				Success = true,
				Golden = true,
			})
		elseif action == "AbandonContract" then
			local curC = playerContract[player]
			if curC.Id ~= "" then
				playerContract[player] = { Id = "", Progress = 0, Ready = false }
				persistToDataStore(player, false)
				QuestService.SyncTracker(player)
				QuestService.OpenMissionBoard(player)
				Remotes.Get("VendorNotify"):FireClient(player, {
					Text = "Contrato abandonado. Puedes elegir otro en el Tablero.",
					Success = true,
				})
			end
		end
	end)

	task.defer(function()
		spawnCantunaInPlaza()
		bindMissingStone()
		bindMissionBoardPrompt()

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

	print("[QuestService] Cadena de 4 Misiones de Cantuña (sin armas gratis) + 4 Contratos Repetibles activos.")
end

return QuestService
