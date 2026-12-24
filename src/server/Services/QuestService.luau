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
		CoinReward = 5,
		OfferPages = {
			"Bienvenido a Quito, Cazador. Soy Cantuña, el maestro que levantó el Atrio de la Iglesia de San Francisco.",
			"__CONTROLS_COMBAT__",
			"__CONTROLS_MENUS__",
			"Demuestra tu temple ahora: derrota 6 Aya Humas en la Plaza Principal y vuelve a hablar conmigo.",
		},
		ReminderPages = {
			"__CONTROLS_COMBAT__",
			"Derrota 6 Aya Humas en la Plaza Principal y regresa conmigo.",
		},
		CompletePages = {
			"¡Bien luchado, Cazador! Tu pulso es firme y ya dominas el ritmo del acero.",
			"Toma estas monedas y experiencia. Ahora que probaste tu filo afuera, tengo encargos clave para guiarte en Quito.",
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
		CoinReward = 8,
		OfferPages = {
			"Las sombras han profanado los pasillos y balcones de la Basílica. Allí dentro moran espíritus mucho más fuertes.",
			"Antes de confiarte el paradero de mi piedra de San Francisco en las Catacumbas, debo saber que resistes la oscuridad.",
			"Entra a la Basílica y derrota 5 espíritus (Aya Huma o Bella Aurora). Ten cuidado con los esqueletos de Aurora.",
		},
		ReminderPages = {
			"Aún resuenan demasiados lamentos dentro de la Basílica, Cazador.",
			"Entra y derrota 5 espíritus entre sus pisos y habitaciones.",
		},
		CompletePages = {
			"Has limpiado la nave con coraje, Cazador. Ahora sé que puedo confiarte mi mayor secreto.",
			"Recibe tu recompensa y háblame de nuevo cuando estés listo para descender a las Catacumbas.",
		},
	},
	MissingStone = {
		Id = "MissingStone",
		Order = 3,
		Title = "La Piedra de San Francisco",
		ShortTitle = "Piedra de San Francisco",
		ObjectiveText = "Recupera la Piedra del Atrio de San Francisco en las Catacumbas",
		TargetLabel = "Piedra de San Francisco",
		GoalCount = 1,
		XPReward = 180,
		CoinReward = 15,
		GrantsKey = true,
		OfferPages = {
			"Yo escondí la última piedra del Atrio de la Iglesia de San Francisco para engañar al diablo y salvar mi alma... pero las sombras la arrastraron hasta las catacumbas bajo esta Basílica.",
			"No busques arriba ni junto al riachuelo abierto. Adéntrate en el laberinto más hondo de las Catacumbas.",
			"En un rincón sin salida del osario más oscuro, oculta tras una columna rota y escombros viejos, allí quedó escondida mi piedra de San Francisco.",
			"Tráemela y te entregaré la Llave de la Basílica para abrir la Cámara Superior.",
		},
		ReminderPages = {
			"Aún no siento el peso de mi piedra del Atrio de San Francisco en tus manos, Cazador.",
			"Búscala en el rincón sin salida más oscuro del laberinto de osarios en las Catacumbas, tras una columna quebrada...",
		},
		CompletePages = {
			"¡La recuperaste! La última piedra del Atrio de San Francisco al fin regresa a salvo y mi pacto respira en paz.",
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
		CoinReward = 20,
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
			"Toma tu recompensa, Cazador. Ahora estás listo para descender hacia Iwia en las Catacumbas y las profundidades bajo Quito.",
		},
	},
}

-- ============================================================================
-- 1B. 3 MISIONES INTRODUCTORIAS ALEATORIAS DE CANTUÑA (GUÍA INICIAL, 8–10 M)
-- ============================================================================
export type IntroRandomQuestDef = {
	Id: string,
	Title: string,
	ObjectiveText: string,
	TargetLabel: string,
	GoalCount: number,
	CoinReward: number,
	XPReward: number,
	TrackMode: "ParryOrPlaza" | "Silver" | "Basilica",
	OfferPages: { string },
	ReminderPages: { string },
	CompletePages: { string },
}

local INTRO_RANDOM_QUESTS: { IntroRandomQuestDef } = {
	{
		Id = "Intro_SteelTrial",
		Title = "Prueba del Acero",
		ObjectiveText = "Realiza 3 Parrys exitosos o derrota 4 Aya Humas en la Plaza",
		TargetLabel = "Parrys / Aya Humas",
		GoalCount = 3,
		CoinReward = 8,
		XPReward = 45,
		TrackMode = "ParryOrPlaza",
		OfferPages = {
			"Para sobrevivir en Quito debes dominar el acero. Practica tu defensa: haz 3 Parrys exitosos [F] al destello amarillo (o derrota 4 Aya Humas en la Plaza).",
			"Vuelve cuando hayas templado tus reflejos.",
		},
		ReminderPages = {
			"Sigue practicando la Prueba del Acero: logra 3 Parrys [F] o derrota Aya Humas en la Plaza.",
		},
		CompletePages = {
			"¡Excelente reflejo, Cazador! El Parry te salvará frente a los peores jefes de Quito. Toma tu paga.",
		},
	},
	{
		Id = "Intro_NoviceForger",
		Title = "Forjador Novato",
		ObjectiveText = "Recolecta 3 de Plata derrotando enemigos y visita la Forja",
		TargetLabel = "Plata",
		GoalCount = 3,
		CoinReward = 10,
		XPReward = 50,
		TrackMode = "Silver",
		OfferPages = {
			"Tu arma inicial pronto se quedará corta. Derrota enemigos para recolectar 3 de Plata y acércate a los mercaderes para mejorar tu equipo.",
			"Tráeme noticias cuando reúnas esa Plata.",
		},
		ReminderPages = {
			"Aún necesitas reunir 3 de Plata derrotando enemigos en Quito.",
		},
		CompletePages = {
			"¡Bien hecho! Recuerda usar tu Plata en la Forja para subir tus armas y armaduras hasta Nivel 5.0.",
		},
	},
	{
		Id = "Intro_TempleShadows",
		Title = "Sombras del Templo",
		ObjectiveText = "Entra a La Basílica y derrota 3 enemigos en su interior",
		TargetLabel = "Enemigos Basílica",
		GoalCount = 3,
		CoinReward = 10,
		XPReward = 65,
		TrackMode = "Basilica",
		OfferPages = {
			"Más allá de la Plaza, el verdadero peligro aguarda dentro de La Basílica. Cruza el portal, enfrenta sus sombras y derrota 3 enemigos en su interior.",
			"Regresa vivo para reclamar tu paga.",
		},
		ReminderPages = {
			"Entra al interior de La Basílica y derrota 3 enemigos para completar este encargo.",
		},
		CompletePages = {
			"Has dado tu primer paso en las zonas de mayor peligro de Quito. Toma tu recompensa, Cazador.",
		},
	},
}

local INTRO_BY_ID: { [string]: IntroRandomQuestDef } = {}
for _, iq in ipairs(INTRO_RANDOM_QUESTS) do
	INTRO_BY_ID[iq.Id] = iq
end

local ALL_DONE_PAGES: { string } = {
	"Has cumplido mis pruebas principales con honor, Cazador. El Atrio de San Francisco y la Plaza te deben su respiro.",
	"Si buscas más oro, revisa el Tablero de Misiones a mi lado o vuelve a hablar conmigo para nuevos encargos rápidos.",
}

-- ============================================================================
-- 2. SISTEMA DE MISIONES DIARIAS ROTATIVAS CADA 24 HORAS (GRADOS C, B, A, S)
-- ============================================================================
export type DailyQuestDef = {
	Id: string,
	Grade: "C" | "B" | "A" | "S",
	Title: string,
	Description: string,
	TargetLabel: string,
	GoalCount: number,
	CoinReward: number,
	TrackType: "KillPlaza" | "Parry" | "Silver" | "KillBasilica" | "KillBella" | "KillUpperFloors" | "KillCatacombs" | "KillHighSpirits" | "KillTunda" | "KillIwia",
}

export type DailyQuestState = {
	DaySeed: number,
	CompletedIds: { [string]: boolean },
	ActiveDailyId: string,
	Progress: number,
}

-- Rebalanceo estricto de Oro: Mínimo 5 M, Máximo absoluto global 30 M
local DAILY_POOLS_BY_GRADE: { [string]: { DailyQuestDef } } = {
	C = {
		{ Id = "Daily_C_PlazaPatrol", Grade = "C", Title = "Patrulla de la Plaza", Description = "Derrota 6 Aya Humas en la Plaza Principal.", TargetLabel = "Aya Humas", GoalCount = 6, CoinReward = 6, TrackType = "KillPlaza" },
		{ Id = "Daily_C_SteelReflex", Grade = "C", Title = "Reflejos de Acero", Description = "Realiza 5 Parrys exitosos en combate.", TargetLabel = "Parrys", GoalCount = 5, CoinReward = 8, TrackType = "Parry" },
		{ Id = "Daily_C_CautiousHunter", Grade = "C", Title = "Cazador Precavido", Description = "Recolecta 4 de Plata de enemigos.", TargetLabel = "Plata", GoalCount = 4, CoinReward = 10, TrackType = "Silver" },
	},
	B = {
		{ Id = "Daily_B_TempleEchoes", Grade = "B", Title = "Ecos del Templo", Description = "Derrota 5 enemigos dentro de la Basílica.", TargetLabel = "Enemigos Basílica", GoalCount = 5, CoinReward = 12, TrackType = "KillBasilica" },
		{ Id = "Daily_B_VeilBreaker", Grade = "B", Title = "Rompevelos", Description = "Derrota 4 Bellas Auroras en el templo o catacumbas.", TargetLabel = "Bellas Auroras", GoalCount = 4, CoinReward = 14, TrackType = "KillBella" },
		{ Id = "Daily_B_GalleryGuard", Grade = "B", Title = "Guardia de las Galerías", Description = "Derrota 5 enemigos en el 2.º o 3.º piso de la Basílica.", TargetLabel = "Enemigos Pisos 2–3", GoalCount = 5, CoinReward = 16, TrackType = "KillUpperFloors" },
	},
	A = {
		{ Id = "Daily_A_UndergroundCleanse", Grade = "A", Title = "Limpieza Subterránea", Description = "Derrota 8 enemigos en las Catacumbas.", TargetLabel = "Enemigos Catacumbas", GoalCount = 8, CoinReward = 18, TrackType = "KillCatacombs" },
		{ Id = "Daily_A_SteadyForger", Grade = "A", Title = "Forjador Constante", Description = "Reúne 10 de Plata en una jornada.", TargetLabel = "Plata", GoalCount = 10, CoinReward = 20, TrackType = "Silver" },
		{ Id = "Daily_A_NightHunt", Grade = "A", Title = "Cacería Nocturna", Description = "Derrota 12 espíritus Nvl 10–20 (Basílica o Catacumbas).", TargetLabel = "Espíritus Nvl 10–20", GoalCount = 12, CoinReward = 24, TrackType = "KillHighSpirits" },
	},
	S = {
		{ Id = "Daily_S_TowerChallenge", Grade = "S", Title = "Desafío de la Torre", Description = "Derrota a La Tunda (Nvl 22) en la Cámara Superior.", TargetLabel = "La Tunda", GoalCount = 1, CoinReward = 26, TrackType = "KillTunda" },
		{ Id = "Daily_S_ParryMaster", Grade = "S", Title = "Maestro del Parry", Description = "Ejecuta 8 Parrys exitosos en combate.", TargetLabel = "Parrys", GoalCount = 8, CoinReward = 28, TrackType = "Parry" },
		{ Id = "Daily_S_AbyssLord", Grade = "S", Title = "Señor del Abismo", Description = "Derrota al Jefe de las Catacumbas (Nvl 25).", TargetLabel = "Jefe Catacumbas", GoalCount = 1, CoinReward = 30, TrackType = "KillIwia" },
	},
}

local ALL_DAILIES_BY_ID: { [string]: DailyQuestDef } = {}
for _, list in pairs(DAILY_POOLS_BY_GRADE) do
	for _, d in ipairs(list) do
		ALL_DAILIES_BY_ID[d.Id] = d
	end
end

local GRADE_ORDER: { "C" | "B" | "A" | "S" } = { "C", "B", "A", "S" }

local function getCurrentDaySeed(): number
	return math.floor(os.time() / 86400)
end

local function getSecondsUntilReset(): number
	return 86400 - (os.time() % 86400)
end

local function pickDailyForGrade(grade: string, daySeed: number): DailyQuestDef
	local pool = DAILY_POOLS_BY_GRADE[grade]
	local rngPrev = Random.new((daySeed - 1) * 131 + string.byte(grade, 1))
	local prevIdx = rngPrev:NextInteger(1, #pool)
	local rng = Random.new(daySeed * 131 + string.byte(grade, 1))
	local idx = rng:NextInteger(1, #pool)
	if #pool > 1 and idx == prevIdx then
		idx = (idx % #pool) + 1
	end
	return pool[idx]
end

local function getTodaysDailies(daySeed: number): { DailyQuestDef }
	local out: { DailyQuestDef } = {}
	for _, g in ipairs(GRADE_ORDER) do
		table.insert(out, pickDailyForGrade(g, daySeed))
	end
	return out
end

-- Estado en memoria por jugador
local playerQuests: { [Player]: { [string]: QuestState } } = {}
local playerProgress: { [Player]: { [string]: number } } = {}
local playerContract: { [Player]: ActiveContractState } = {}
local playerDaily: { [Player]: DailyQuestState } = {}
local playerIntroQuest: { [Player]: { Id: string, Progress: number, LastCompletedId: string } } = {}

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
	local today = getCurrentDaySeed()
	local dState = playerDaily[player]
	if not dState or dState.DaySeed ~= today then
		playerDaily[player] = {
			DaySeed = today,
			CompletedIds = {},
			ActiveDailyId = "",
			Progress = 0,
		}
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
			data.DailyQuestData = QuestService.ExportDailyData(player)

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
-- 3. SINCRONIZACIÓN DE RASTREADOR HUD (QuestSyncEvent) Y TABLERO DE MISIONES
-- ============================================================================
function QuestService.SyncTracker(player: Player)
	if not player.Parent then
		return
	end
	ensurePlayerMaps(player)

	local activeList: { { [string]: any } } = {}
	local storyEntry: { [string]: any }? = nil
	local readyCount = 0

	local curStory = getCurrentStoryQuest(player)
	if curStory then
		local st = getQuestState(player, curStory.Id)
		if st == "Active" or st == "ReadyToTurnIn" then
			local isReady = (st == "ReadyToTurnIn")
			if isReady then
				readyCount += 1
			end
			local curCount = if isReady then curStory.GoalCount else getQuestProgress(player, curStory.Id)
			local objText = if isReady and curStory.Id == "MissingStone"
				then "Entrega la Piedra Sagrada a Cantuña en la Plaza"
				elseif isReady then "Habla con Cantuña en la Plaza para cobrar"
				else curStory.ObjectiveText
			local rewText = string.format("+%d M  ·  +%d XP", curStory.CoinReward, curStory.XPReward)
			storyEntry = {
				Id = curStory.Id,
				Title = curStory.ShortTitle,
				Objective = objText,
				TargetLabel = curStory.TargetLabel,
				Progress = curCount,
				Goal = curStory.GoalCount,
				Ready = isReady,
				TurnInHint = if isReady then "¡Lista! Habla con Cantuña" else nil,
			}
			table.insert(activeList, {
				Id = curStory.Id,
				Title = curStory.Title,
				ObjectiveText = objText,
				Current = curCount,
				Target = curStory.GoalCount,
				RewardText = rewText,
				Type = "Historia",
				Ready = isReady,
				TurnInHint = "¡Lista! Habla con Cantuña",
			})
		end
	end

	local contractEntry: { [string]: any }? = nil
	local dState = playerDaily[player]
	local todays = getTodaysDailies(dState.DaySeed)
	local availableDailyCount = 0
	for _, dDef in ipairs(todays) do
		if not dState.CompletedIds[dDef.Id] then
			availableDailyCount += 1
		end
	end

	if dState.ActiveDailyId ~= "" and ALL_DAILIES_BY_ID[dState.ActiveDailyId] and not dState.CompletedIds[dState.ActiveDailyId] then
		local dDef = ALL_DAILIES_BY_ID[dState.ActiveDailyId]
		local curP = math.min(dDef.GoalCount, dState.Progress)
		local isReady = (curP >= dDef.GoalCount)
		if isReady then
			readyCount += 1
		end
		contractEntry = {
			Id = dDef.Id,
			Title = dDef.Title,
			TargetLabel = dDef.TargetLabel,
			Progress = curP,
			Goal = dDef.GoalCount,
			Ready = isReady,
			CoinReward = dDef.CoinReward,
			TurnInHint = if isReady then "¡Lista! Reclama en Tablero" else nil,
		}
		table.insert(activeList, {
			Id = dDef.Id,
			Title = dDef.Title,
			ObjectiveText = dDef.Description,
			Current = curP,
			Target = dDef.GoalCount,
			RewardText = string.format("+%d Monedas", dDef.CoinReward),
			Type = "Diaria",
			Grade = dDef.Grade,
			Ready = isReady,
			TurnInHint = "¡Lista! Reclama en Tablero",
		})
	end

	local badgeCount = if readyCount > 0 then readyCount else availableDailyCount
	player:SetAttribute("MissionsBadgeCount", badgeCount)

	Remotes.Get("QuestSyncEvent"):FireClient(player, {
		Quests = activeList,
		DaySeed = dState.DaySeed,
		SecondsUntilReset = getSecondsUntilReset(),
		AvailableDailyCount = availableDailyCount,
		ReadyToClaimCount = readyCount,
	})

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

	local dState = playerDaily[player]
	local todays = getTodaysDailies(dState.DaySeed)
	local contractsList: { { [string]: any } } = {}
	for _, dDef in ipairs(todays) do
		local isDone = (dState.CompletedIds[dDef.Id] == true)
		local isActive = (not isDone) and (dState.ActiveDailyId == dDef.Id)
		local prog = if isDone then dDef.GoalCount elseif isActive then math.min(dDef.GoalCount, dState.Progress) else 0
		table.insert(contractsList, {
			Id = dDef.Id,
			Grade = dDef.Grade,
			Title = dDef.Title,
			Description = dDef.Description,
			TargetLabel = dDef.TargetLabel,
			Goal = dDef.GoalCount,
			CoinReward = dDef.CoinReward,
			IsActive = isActive,
			CompletedToday = isDone,
			Progress = prog,
			Ready = isActive and (prog >= dDef.GoalCount),
		})
	end

	return {
		Story = storyPayload,
		ActiveContractId = dState.ActiveDailyId,
		DaySeed = dState.DaySeed,
		SecondsUntilReset = getSecondsUntilReset(),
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

	-- A2. Misión Introductoria Aleatoria de Cantuña (si tiene una activa)
	local introSt = playerIntroQuest[player]
	if introSt and introSt.Id ~= "" then
		local iq = INTRO_BY_ID[introSt.Id]
		if iq and introSt.Progress < iq.GoalCount then
			local iMatch = false
			if iq.TrackMode == "ParryOrPlaza" and profileKey == "AyaHuma" and (enemyZone == "Plaza" or enemyZone == "") then
				iMatch = true
			elseif iq.TrackMode == "Basilica" and isBasilicaZone(enemyZone) then
				iMatch = true
			end
			if iMatch then
				introSt.Progress = math.min(iq.GoalCount, introSt.Progress + 1)
				changed = true
				if introSt.Progress >= iq.GoalCount then
					Remotes.Get("VendorNotify"):FireClient(player, {
						Text = string.format("¡Encargo de Cantuña listo: %s! Regresa para cobrar +%d M.", iq.Title, iq.CoinReward),
						Success = true,
						Golden = true,
					})
				end
			end
		end
	end

	-- B. Misión Diaria Activa (24h rotativa por Grado C/B/A/S)
	local dState = playerDaily[player]
	if dState and dState.ActiveDailyId ~= "" and not dState.CompletedIds[dState.ActiveDailyId] then
		local dDef = ALL_DAILIES_BY_ID[dState.ActiveDailyId]
		if dDef and dState.Progress < dDef.GoalCount then
			local dMatch = false
			if dDef.TrackType == "KillPlaza" then
				dMatch = (profileKey == "AyaHuma" and (enemyZone == "Plaza" or enemyZone == "CentroHistorico" or enemyZone == ""))
			elseif dDef.TrackType == "KillBasilica" then
				dMatch = isBasilicaZone(enemyZone)
			elseif dDef.TrackType == "KillBella" then
				dMatch = (profileKey == "BellaAurora")
			elseif dDef.TrackType == "KillUpperFloors" then
				dMatch = (enemyZone == "BasilicaInterior_P2" or enemyZone == "BasilicaInterior_P3" or isBasilicaZone(enemyZone))
			elseif dDef.TrackType == "KillCatacombs" then
				dMatch = (enemyZone == "Catacombs")
			elseif dDef.TrackType == "KillHighSpirits" then
				dMatch = (isBasilicaZone(enemyZone) or enemyZone == "Catacombs")
			elseif dDef.TrackType == "KillTunda" then
				dMatch = (profileKey == "MinijefeSalaLlave")
			elseif dDef.TrackType == "KillIwia" then
				dMatch = (profileKey == "JefeCatacumbas")
			end

			if dMatch then
				dState.Progress = math.min(dDef.GoalCount, dState.Progress + 1)
				changed = true
				if dState.Progress >= dDef.GoalCount then
					Remotes.Get("VendorNotify"):FireClient(player, {
						Text = string.format("¡Misión Diaria [%s] lista: %s! Reclama +%d Monedas.", dDef.Grade, dDef.Title, dDef.CoinReward),
						Success = true,
						Golden = true,
					})
				end
			end
		end
	end

	if changed then
		persistToDataStore(player, false)
		QuestService.SyncTracker(player)
	end
end

function QuestService.OnParrySuccess(player: Player)
	if not player or not player.Parent then
		return
	end
	ensurePlayerMaps(player)
	local introSt = playerIntroQuest[player]
	if introSt and introSt.Id ~= "" then
		local iq = INTRO_BY_ID[introSt.Id]
		if iq and iq.TrackMode == "ParryOrPlaza" and introSt.Progress < iq.GoalCount then
			introSt.Progress = math.min(iq.GoalCount, introSt.Progress + 1)
			if introSt.Progress >= iq.GoalCount then
				Remotes.Get("VendorNotify"):FireClient(player, {
					Text = string.format("¡Encargo de Cantuña listo: %s! Regresa para cobrar +%d M.", iq.Title, iq.CoinReward),
					Success = true,
					Golden = true,
				})
			end
			QuestService.SyncTracker(player)
		end
	end
	local dState = playerDaily[player]
	if not dState or dState.ActiveDailyId == "" or dState.CompletedIds[dState.ActiveDailyId] then
		return
	end
	local dDef = ALL_DAILIES_BY_ID[dState.ActiveDailyId]
	if dDef and dDef.TrackType == "Parry" and dState.Progress < dDef.GoalCount then
		dState.Progress = math.min(dDef.GoalCount, dState.Progress + 1)
		if dState.Progress >= dDef.GoalCount then
			Remotes.Get("VendorNotify"):FireClient(player, {
				Text = string.format("¡Misión Diaria [%s] lista: %s! Reclama +%d Monedas.", dDef.Grade, dDef.Title, dDef.CoinReward),
				Success = true,
				Golden = true,
			})
		end
		persistToDataStore(player, false)
		QuestService.SyncTracker(player)
	end
end

function QuestService.OnSilverCollected(player: Player, amount: number)
	if not player or not player.Parent or amount <= 0 then
		return
	end
	ensurePlayerMaps(player)
	local introSt = playerIntroQuest[player]
	if introSt and introSt.Id ~= "" then
		local iq = INTRO_BY_ID[introSt.Id]
		if iq and iq.TrackMode == "Silver" and introSt.Progress < iq.GoalCount then
			introSt.Progress = math.min(iq.GoalCount, introSt.Progress + math.floor(amount))
			if introSt.Progress >= iq.GoalCount then
				Remotes.Get("VendorNotify"):FireClient(player, {
					Text = string.format("¡Encargo de Cantuña listo: %s! Regresa para cobrar +%d M.", iq.Title, iq.CoinReward),
					Success = true,
					Golden = true,
				})
			end
			QuestService.SyncTracker(player)
		end
	end
	local dState = playerDaily[player]
	if not dState or dState.ActiveDailyId == "" or dState.CompletedIds[dState.ActiveDailyId] then
		return
	end
	local dDef = ALL_DAILIES_BY_ID[dState.ActiveDailyId]
	if dDef and dDef.TrackType == "Silver" and dState.Progress < dDef.GoalCount then
		dState.Progress = math.min(dDef.GoalCount, dState.Progress + math.floor(amount))
		if dState.Progress >= dDef.GoalCount then
			Remotes.Get("VendorNotify"):FireClient(player, {
				Text = string.format("¡Misión Diaria [%s] lista: %s! Reclama +%d Monedas.", dDef.Grade, dDef.Title, dDef.CoinReward),
				Success = true,
				Golden = true,
			})
		end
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
		prompt.MaxActivationDistance = 11
		prompt.RequiresLineOfSight = false
		prompt.ClickablePrompt = true
		prompt.HoldDuration = 0
		prompt.Parent = host

		prompt.Triggered:Connect(function(player: Player)
			-- 0. Si tiene una misión introductoria aleatoria de Cantuña activa o lista, resolverla primero
			local introSt = playerIntroQuest[player]
			if introSt and introSt.Id ~= "" then
				local iq = INTRO_BY_ID[introSt.Id]
				if iq then
					if introSt.Progress >= iq.GoalCount then
						introSt.LastCompletedId = iq.Id
						introSt.Id = ""
						introSt.Progress = 0
						GameLoop.AddCoins(player, iq.CoinReward)
						ProgressionService.AddXP(player, iq.XPReward)
						persistToDataStore(player, false)
						QuestService.SyncTracker(player)
						Remotes.Get("QuestDialog"):FireClient(player, {
							Speaker = "CANTUÑA",
							SpeakerTitle = "MAESTRO DEL ATRIO DE SAN FRANCISCO",
							Title = iq.Title .. " — COMPLETADA",
							Pages = iq.CompletePages,
							NpcModel = model,
							RewardText = string.format("+%d Monedas  ·  +%d XP", iq.CoinReward, iq.XPReward),
							ButtonText = "Aceptar Recompensa",
						})
						return
					else
						Remotes.Get("QuestDialog"):FireClient(player, {
							Speaker = "CANTUÑA",
							SpeakerTitle = "MAESTRO DEL ATRIO DE SAN FRANCISCO",
							Title = string.format("%s (%d/%d)", iq.Title, introSt.Progress, iq.GoalCount),
							Pages = iq.ReminderPages,
							NpcModel = model,
							ButtonText = "Seguir en el encargo",
						})
						return
					end
				end
			end

			local curStory = getCurrentStoryQuest(player)
			if not curStory then
				-- Todas las misiones principales completadas -> ofrecer aleatoriamente 1 de las 3 misiones introductorias sin repetir la recién hecha
				if player:GetAttribute("HasLanternKey") ~= true then
					player:SetAttribute("HasLanternKey", true)
					player:SetAttribute("HasBasilicaKey", true)
				end
				local lastId = if introSt then introSt.LastCompletedId else ""
				local candidates: { IntroRandomQuestDef } = {}
				for _, iq in ipairs(INTRO_RANDOM_QUESTS) do
					if iq.Id ~= lastId then
						table.insert(candidates, iq)
					end
				end
				local pick = candidates[math.random(1, math.max(1, #candidates))] or INTRO_RANDOM_QUESTS[1]
				Remotes.Get("QuestDialog"):FireClient(player, {
					Speaker = "CANTUÑA",
					SpeakerTitle = "MAESTRO DEL ATRIO DE SAN FRANCISCO",
					Title = "Encargo de Cantuña — " .. pick.Title,
					Pages = pick.OfferPages,
					NpcModel = model,
					QuestId = pick.Id,
					ActionKind = "AcceptQuest",
					RewardText = string.format("Recompensa: +%d Monedas  ·  +%d XP", pick.CoinReward, pick.XPReward),
					ButtonText = "Aceptar Encargo",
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
			p.MaxActivationDistance = 11
			p.RequiresLineOfSight = false
			p.ClickablePrompt = true
			p.HoldDuration = 0
			p.Parent = host
			prompt = p
		end
	end
	if prompt then
		prompt.ClickablePrompt = true
		prompt.RequiresLineOfSight = false
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 11
		prompt.Enabled = true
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

function QuestService.ExportDailyData(player: Player): { [string]: any }
	ensurePlayerMaps(player)
	local d = playerDaily[player]
	local completedArr: { string } = {}
	for id, v in pairs(d.CompletedIds) do
		if v then
			table.insert(completedArr, id)
		end
	end
	return {
		DaySeed = d.DaySeed,
		CompletedIds = completedArr,
		ActiveDailyId = d.ActiveDailyId,
		Progress = d.Progress,
	}
end

function QuestService.ApplySavedData(
	player: Player,
	savedQuests: { [string]: string }?,
	savedProgress: { [string]: number }?,
	savedContract: { [string]: any }?,
	savedDaily: { [string]: any }?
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

	local today = getCurrentDaySeed()
	local dState: DailyQuestState = {
		DaySeed = today,
		CompletedIds = {},
		ActiveDailyId = "",
		Progress = 0,
	}
	if type(savedDaily) == "table" and tonumber(savedDaily.DaySeed) == today then
		if type(savedDaily.CompletedIds) == "table" then
			for _, id in ipairs(savedDaily.CompletedIds) do
				if type(id) == "string" then
					dState.CompletedIds[id] = true
				end
			end
		end
		local activeId = tostring(savedDaily.ActiveDailyId or "")
		if activeId ~= "" and ALL_DAILIES_BY_ID[activeId] and not dState.CompletedIds[activeId] then
			dState.ActiveDailyId = activeId
			dState.Progress = math.clamp(math.floor(tonumber(savedDaily.Progress) or 0), 0, ALL_DAILIES_BY_ID[activeId].GoalCount)
		end
	end
	playerDaily[player] = dState

	task.defer(function()
		QuestService.SyncTracker(player)
	end)
end

function QuestService.CleanupPlayer(player: Player)
	playerQuests[player] = nil
	playerProgress[player] = nil
	playerContract[player] = nil
	playerDaily[player] = nil
	playerIntroQuest[player] = nil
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
		if action == "Accept" and type(questId) == "string" then
			if STORY_QUESTS[questId] then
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
			elseif INTRO_BY_ID[questId] then
				local iq = INTRO_BY_ID[questId]
				local prev = playerIntroQuest[player]
				playerIntroQuest[player] = {
					Id = iq.Id,
					Progress = 0,
					LastCompletedId = if prev then prev.LastCompletedId else "",
				}
				QuestService.SyncTracker(player)
				Remotes.Get("VendorNotify"):FireClient(player, {
					Text = string.format("Encargo de Cantuña aceptado: %s (+%d M)", iq.Title, iq.CoinReward),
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

		if action == "Refresh" or action == "OpenFromHUD" then
			QuestService.OpenMissionBoard(player)
			return
		end

		local dState = playerDaily[player]
		if action == "AcceptContract" then
			local dDef = ALL_DAILIES_BY_ID[contractId]
			if not dDef then
				return
			end
			if dState.CompletedIds[dDef.Id] then
				Remotes.Get("VendorNotify"):FireClient(player, { Text = "Ya completaste esta misión diaria hoy.", Success = false })
				QuestService.OpenMissionBoard(player)
				return
			end
			if dState.ActiveDailyId ~= "" and dState.ActiveDailyId ~= dDef.Id then
				Remotes.Get("VendorNotify"):FireClient(player, {
					Text = "Solo puedes tener 1 misión diaria activa a la vez. Abandona o cobra la actual.",
					Success = false,
				})
				QuestService.OpenMissionBoard(player)
				return
			end
			dState.ActiveDailyId = dDef.Id
			dState.Progress = 0
			persistToDataStore(player, false)
			QuestService.SyncTracker(player)
			QuestService.OpenMissionBoard(player)
			Remotes.Get("VendorNotify"):FireClient(player, {
				Text = string.format("Misión Diaria [%s] aceptada: %s (+%d M)", dDef.Grade, dDef.Title, dDef.CoinReward),
				Success = true,
				Golden = true,
			})
		elseif action == "ClaimContract" then
			local dDef = ALL_DAILIES_BY_ID[dState.ActiveDailyId]
			if not dDef or dState.Progress < dDef.GoalCount or dState.CompletedIds[dDef.Id] then
				return
			end
			GameLoop.AddCoins(player, dDef.CoinReward)
			dState.CompletedIds[dDef.Id] = true
			dState.ActiveDailyId = ""
			dState.Progress = 0
			persistToDataStore(player, false)
			QuestService.SyncTracker(player)
			QuestService.OpenMissionBoard(player)
			Remotes.Get("VendorNotify"):FireClient(player, {
				Text = string.format("¡Diaria [%s] '%s' cobrada! +%d Monedas", dDef.Grade, dDef.Title, dDef.CoinReward),
				Success = true,
				Golden = true,
			})
		elseif action == "AbandonContract" then
			if dState.ActiveDailyId ~= "" then
				dState.ActiveDailyId = ""
				dState.Progress = 0
				persistToDataStore(player, false)
				QuestService.SyncTracker(player)
				QuestService.OpenMissionBoard(player)
				Remotes.Get("VendorNotify"):FireClient(player, {
					Text = "Misión diaria abandonada. Puedes elegir otra del Tablero.",
					Success = true,
				})
			end
		end
	end)

	-- Vigilante automático de cambio de día (cada 24 horas refresca las misiones diarias)
	task.spawn(function()
		local lastSeed = getCurrentDaySeed()
		while true do
			task.wait(30)
			local curSeed = getCurrentDaySeed()
			if curSeed ~= lastSeed then
				lastSeed = curSeed
				for _, plr in ipairs(Players:GetPlayers()) do
					ensurePlayerMaps(plr)
					QuestService.SyncTracker(plr)
				end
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

	-- Auditoría de recompensas de oro (5–30 M estricto) impresa en consola al iniciar
	local rows: { string } = {}
	local maxGold = 0
	for _, qId in ipairs(STORY_ORDER) do
		local q = STORY_QUESTS[qId]
		maxGold = math.max(maxGold, q.CoinReward)
		table.insert(rows, string.format("[Historia] %s=%dM", q.Title, q.CoinReward))
	end
	for _, iq in ipairs(INTRO_RANDOM_QUESTS) do
		maxGold = math.max(maxGold, iq.CoinReward)
		table.insert(rows, string.format("[Intro] %s=%dM", iq.Title, iq.CoinReward))
	end
	for _, g in ipairs(GRADE_ORDER) do
		for _, d in ipairs(DAILY_POOLS_BY_GRADE[g]) do
			maxGold = math.max(maxGold, d.CoinReward)
			table.insert(rows, string.format("[Diaria-%s] %s=%dM", d.Grade, d.Title, d.CoinReward))
		end
	end
	print(string.format("[QuestService] Tabla de Oro (Max=%dM <= 30M): %s", maxGold, table.concat(rows, " | ")))
	print("[QuestService] Cantuña (Atrio de San Francisco + 3 intro aleatorias) + Diarias 24h activos.")
end

return QuestService
