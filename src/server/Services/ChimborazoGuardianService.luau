--!strict
-- ChimborazoGuardianService.luau — Conecta al Anciano Guardián (GuardianChimborazo_NPC) en el fondo del pozo
-- con diálogos misteriosos sobre la leyenda de La Ciudad Oculta del Chimborazo y prepara CiudadOculta_EntranceTrigger.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))

local ChimborazoGuardianService = {}

local DIALOGUES = {
	{
		Title = "EL UMBRAL DEL GIGANTE DORMIDO",
		Text = "Has descendido por las aguas que nadie se atreve a seguir, Cazador... Detrás de esa boca de piedra duerme la Ciudad Oculta del Chimborazo: calles milenarias de roca tallada y oro sagrado que el hielo escondió de los hombres.",
		ButtonText = "Escuchar más",
	},
	{
		Title = "ADVERTENCIA DEL GUARDIÁN",
		Text = "Muchos bajaron buscando riquezas y ninguno volvió a ver la luna de Quito. La Ciudad Oculta no perdona a los codiciosos ni a los débiles... Afila tu acero, templa tu espíritu y recuerda mi voz cuando la niebla se abra ante ti.",
		ButtonText = "Entendido",
	},
}

local playerDialogueIdx: { [Player]: number } = {}
local lastTriggerToast: { [Player]: number } = {}

function ChimborazoGuardianService.Init()
	local npc = Workspace:FindFirstChild("GuardianChimborazo_NPC", true)
	if npc and npc:IsA("Model") then
		local host = npc:FindFirstChild("HumanoidRootPart") or npc:FindFirstChild("UpperTorso") or npc:FindFirstChildWhichIsA("BasePart")
		if host and host:IsA("BasePart") then
			local prompt = host:FindFirstChild("TalkGuardianPrompt") :: ProximityPrompt?
			if not prompt then
				local p = Instance.new("ProximityPrompt")
				p.Name = "TalkGuardianPrompt"
				p.ActionText = "Hablar con el Anciano"
				p.ObjectText = "Guardián del Chimborazo"
				p.KeyboardKeyCode = Enum.KeyCode.E
				p.MaxActivationDistance = 14
				p.RequiresLineOfSight = false
				p.Parent = host
				prompt = p
			end

			if prompt then
				prompt.Triggered:Connect(function(player: Player)
					local idx = (playerDialogueIdx[player] or 0) % #DIALOGUES + 1
					playerDialogueIdx[player] = idx
					local entry = DIALOGUES[idx]
					Remotes.Get("QuestDialog"):FireClient(player, {
						Speaker = "ANCIANO GUARDIÁN DEL CHIMBORAZO",
						Title = entry.Title,
						Text = entry.Text,
						ButtonText = entry.ButtonText,
					})
				end)
			end
		end
		print("[ChimborazoGuardianService] GuardianChimborazo_NPC enlazado con diálogos de la Ciudad Oculta.")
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
				Title = "CIUDAD OCULTA DEL CHIMBORAZO",
				Subtitle = "SANTUARIO SUBTERRÁNEO DEL SOL",
				Duration = 4.0,
			})
		end)
		print("[ChimborazoGuardianService] CiudadOculta_EntranceTrigger conectado a ZoneBanner (estilo Souls).")
	end

	Players.PlayerRemoving:Connect(function(plr: Player)
		playerDialogueIdx[plr] = nil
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
