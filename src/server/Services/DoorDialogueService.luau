--!strict
-- DoorDialogueService.luau — Sistema modular de puertas interactivas estilo Bloodborne
-- Al tocar una puerta con [E], suena un doble golpe en madera (3D), aplica cooldown de 3 s
-- y envía un diálogo de ciudadano aterrado al cliente.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local DoorDialogueService = {}

export type DoorLine = {
	Speaker: string,
	Text: string,
}

local KNOCK_COOLDOWN = 3.0
-- Sonido verificado de impacto seco en Roblox Studio (reproducido en doble golpe grave tipo nudillos en madera)
local KNOCK_SOUND_ID = "rbxassetid://9114221580"

-- Respuestas fijas por puerta (DoorId 1..8) + respaldo aleatorio para cualquier puerta extra
local DOOR_LINES: { DoorLine } = {
	{
		Speaker = "VOZ TEMBLOROSA TRAS LA PUERTA",
		Text = "¡Vete de aquí! No abrimos a nadie después del anochecer...",
	},
	{
		Speaker = "ANCIANA ATERRADA",
		Text = "¡Lárgate! Si La Dama Tapada te siguió hasta mi puerta, nos condenarás a todos.",
	},
	{
		Speaker = "SUSURRO TRAS EL CERROJO",
		Text = "¡Shhh! Cállate y aléjate de aquí, el volcán despertó a los demonios.",
	},
	{
		Speaker = "VECINO DESCONFIADO",
		Text = "¿Eres cazador? Pues ve a la Basílica y déjanos en paz...",
	},
	{
		Speaker = "VOZ RONCA EN LA PENUMBRA",
		Text = "No hay nada para ti aquí, forastero. ¡Fuera!",
	},
	{
		Speaker = "CIUDADANO ENCERRADO",
		Text = "Nadie sale desde que Iwia rugió en las catacumbas... vete.",
	},
	{
		Speaker = "MADRE ESCONDIDA",
		Text = "Apaga esa luz y aléjate... si los Aya Huma oyen tus pasos, derribarán la puerta.",
	},
	{
		Speaker = "FAROLERO ASUSTADO",
		Text = "Dicen que un chamán demonio guarda la llave en el segundo piso de la Basílica... yo no pienso salir. ¡Fuera!",
	},
	{
		Speaker = "ESCRIBANO ENCIERRADO",
		Text = "Escribí el testamento de media calle esta semana... vete antes de que el humo del volcán nos ahogue.",
	},
	{
		Speaker = "CAMPANERO HERIDO",
		Text = "No toques más. Desde que el agua baja helada del volcán, algo camina por los tejados de La Ronda...",
	},
	{
		Speaker = "NOVICIA TRAS LA REJA",
		Text = "Rezamos tras tres cerrojos. Si buscas bendiciones, habla con la Monja en la plaza, ¡no aquí!",
	},
	{
		Speaker = "AGUATERO TEMBLOROSO",
		Text = "El acueducto viejo aún trae agua de la cumbre, pero de noche trae también ecos de las catacumbas... lárgate.",
	},
	{
		Speaker = "VIGÍA DEL CAMPANARIO",
		Text = "¡Aléjate de mi portal! Vi a La Tunda saltar entre las gárgolas de la Basílica hace una hora.",
	},
	{
		Speaker = "FORASTERO OCULTO",
		Text = "Cierra el pico, cazador. Si nos descubren en este callejón, ni tu espada nos salva.",
	},
}

local registeredDoors: { [Instance]: boolean } = {}
local lastKnockByDoor: { [Instance]: number } = {}
local initialized = false

local function playWoodKnock(doorPart: BasePart)
	-- Doble golpe rápido en madera pesada (toc-toc)
	for i = 1, 2 do
		task.delay((i - 1) * 0.19, function()
			if not doorPart.Parent then
				return
			end
			local s = Instance.new("Sound")
			s.Name = "WoodKnock_" .. i
			s.SoundId = KNOCK_SOUND_ID
			s.Volume = 0.85
			s.PlaybackSpeed = if i == 1 then 0.62 else 0.56
			s.RollOffMinDistance = 4
			s.RollOffMaxDistance = 32
			s.Parent = doorPart
			s:Play()
			Debris:AddItem(s, 1.4)
		end)
	end
end

local function resolveDoorLeaf(doorModel: Instance): BasePart?
	if doorModel:IsA("BasePart") then
		return doorModel
	end
	if doorModel:IsA("Model") then
		if doorModel.PrimaryPart then
			return doorModel.PrimaryPart
		end
		local leaf = doorModel:FindFirstChild("DoorLeaf", true)
		if leaf and leaf:IsA("BasePart") then
			return leaf
		end
		return doorModel:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function bindDoor(doorObj: Instance)
	if registeredDoors[doorObj] then
		return
	end
	local leaf = resolveDoorLeaf(doorObj)
	if not leaf then
		return
	end
	registeredDoors[doorObj] = true

	local houseAttr = doorObj:GetAttribute("HouseTitle")
	local houseTitle = if type(houseAttr) == "string" and houseAttr ~= "" then houseAttr else "Puerta Colonial"

	local prompt = leaf:FindFirstChildOfClass("ProximityPrompt")
	if not prompt then
		prompt = Instance.new("ProximityPrompt")
		prompt.Name = "KnockPrompt"
		prompt.Parent = leaf
	end
	prompt.ActionText = "Tocar puerta"
	prompt.ObjectText = houseTitle
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 7
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false

	prompt.Triggered:Connect(function(player: Player)
		local now = os.clock()
		local last = lastKnockByDoor[doorObj] or 0
		if (now - last) < KNOCK_COOLDOWN then
			return
		end
		lastKnockByDoor[doorObj] = now

		playWoodKnock(leaf)

		local idAttr = doorObj:GetAttribute("DoorId")
		local idx = if type(idAttr) == "number" and idAttr >= 1
			then ((math.floor(idAttr) - 1) % #DOOR_LINES) + 1
			else math.random(1, #DOOR_LINES)
		local chosen = DOOR_LINES[idx]

		-- Pequeña pausa realista tras el "toc-toc" antes de que respondan desde adentro
		task.delay(0.32, function()
			if not player.Parent then
				return
			end
			Remotes.Get("DoorDialogue"):FireClient(player, {
				Speaker = chosen.Speaker,
				House = houseTitle,
				Text = chosen.Text,
			})
		end)
	end)
end

local function scanAndBindDoors(): number
	local count = 0
	for _, rootName in ipairs({ "CentroHistorico", "ColonialRoundPlaza" }) do
		local container = Workspace:FindFirstChild(rootName)
		local doorsFolder = container and container:FindFirstChild("InteractiveDoors")
		if doorsFolder then
			for _, child in ipairs(doorsFolder:GetChildren()) do
				bindDoor(child)
				count += 1
			end
		end
	end
	-- También detectar cualquier otra puerta marcada con IsInteractiveDoor = true
	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:GetAttribute("IsInteractiveDoor") == true and not registeredDoors[desc] then
			bindDoor(desc)
			count += 1
		end
	end
	return count
end

function DoorDialogueService.Init()
	if initialized then
		return
	end
	initialized = true

	task.defer(function()
		local boundCount = scanAndBindDoors()
		print(string.format("[DoorDialogueService] Sistema de puertas estilo Bloodborne activo (%d puertas enlazadas).", boundCount))
	end)
end

return DoorDialogueService
