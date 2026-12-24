--!strict
-- DailyRouletteService.luau — Ruleta Diaria de 30 Días (100% servidor, persistente en DataStore)
-- REGLA ESTRICTA DE PREMIOS: SOLO materiales (Plata / Constelaciones), consumibles (Pociones), XP y poco Oro.
-- PROHIBIDO incluir espadas, armas de pago, armas raras ni armas legendarias.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))

local DailyRouletteService = {}

local COOLDOWN_SECONDS = 86400 -- 24 horas

export type RouletteSector = {
	Index: number,
	Label: string,
	ShortLabel: string,
	Kind: "Silver" | "Gold" | "PotionHeal" | "PotionFury" | "XP",
	Amount: number,
	Weight: number,
	Tier: "Common" | "Good",
	Color: { number },
}

export type MilestoneReward = {
	Day: number,
	Silver: number,
	Gold: number,
	Constellations: number,
	Label: string,
}

local SECTORS: { RouletteSector } = {
	{ Index = 1,  Label = "3 Plata",                 ShortLabel = "3 Plata",     Kind = "Silver",     Amount = 3,   Weight = 18, Tier = "Common", Color = { 132, 152, 182 } },
	{ Index = 2,  Label = "5 Monedas de Oro",        ShortLabel = "5 Oro",       Kind = "Gold",       Amount = 5,   Weight = 15, Tier = "Common", Color = { 216, 168, 52 } },
	{ Index = 3,  Label = "1x Poción Curación",      ShortLabel = "1x Curación", Kind = "PotionHeal", Amount = 1,   Weight = 14, Tier = "Common", Color = { 206, 56, 68 } },
	{ Index = 4,  Label = "5 Plata",                 ShortLabel = "5 Plata",     Kind = "Silver",     Amount = 5,   Weight = 16, Tier = "Common", Color = { 154, 176, 206 } },
	{ Index = 5,  Label = "+150 XP",                 ShortLabel = "+150 XP",     Kind = "XP",         Amount = 150, Weight = 13, Tier = "Common", Color = { 76, 164, 242 } },
	{ Index = 6,  Label = "1x Poción de Furia",      ShortLabel = "1x Furia",    Kind = "PotionFury", Amount = 1,   Weight = 12, Tier = "Common", Color = { 232, 128, 42 } },
	{ Index = 7,  Label = "8 Plata",                 ShortLabel = "8 Plata",     Kind = "Silver",     Amount = 8,   Weight = 11, Tier = "Common", Color = { 166, 188, 222 } },
	{ Index = 8,  Label = "10 Monedas de Oro",       ShortLabel = "10 Oro",      Kind = "Gold",       Amount = 10,  Weight = 11, Tier = "Common", Color = { 234, 186, 56 } },
	{ Index = 9,  Label = "12 Plata",                ShortLabel = "12 Plata",    Kind = "Silver",     Amount = 12,  Weight = 5,  Tier = "Good",   Color = { 138, 214, 248 } },
	{ Index = 10, Label = "15 Monedas de Oro",       ShortLabel = "15 Oro",      Kind = "Gold",       Amount = 15,  Weight = 4,  Tier = "Good",   Color = { 255, 212, 74 } },
	{ Index = 11, Label = "2x Pociones Curación",    ShortLabel = "2x Curación", Kind = "PotionHeal", Amount = 2,   Weight = 4,  Tier = "Good",   Color = { 228, 72, 128 } },
}

local MILESTONES: { [number]: MilestoneReward } = {
	[7]  = { Day = 7,  Silver = 10, Gold = 15, Constellations = 0, Label = "Hito Día 7: +10 Plata y +15 Oro" },
	[15] = { Day = 15, Silver = 15, Gold = 0,  Constellations = 1, Label = "Hito Día 15: +15 Plata y +1 Constelación del Abismo" },
	[21] = { Day = 21, Silver = 20, Gold = 20, Constellations = 1, Label = "Hito Día 21: +20 Plata, +20 Oro y +1 Constelación" },
	[30] = { Day = 30, Silver = 25, Gold = 25, Constellations = 2, Label = "Hito Día 30: +25 Plata, +25 Oro y +2 Constelaciones" },
}

local TOTAL_WEIGHT = 0
for _, s in ipairs(SECTORS) do
	TOTAL_WEIGHT += s.Weight
end

local spinBusy: { [Player]: boolean } = {}

local function getOrCreateRemoteFn(name: string): RemoteFunction
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	if not folder then
		local f = Instance.new("Folder")
		f.Name = "Remotes"
		f.Parent = ReplicatedStorage
		folder = f
	end
	local existing = folder:FindFirstChild(name)
	if existing and existing:IsA("RemoteFunction") then
		return existing
	end
	local rf = Instance.new("RemoteFunction")
	rf.Name = name
	rf.Parent = folder
	return rf
end

local function ensureRouletteData(data: { [string]: any }): { DaysClaimed: number, LastClaimTime: number }
	if type(data.LoginRoulette) ~= "table" then
		data.LoginRoulette = { DaysClaimed = 0, LastClaimTime = 0 }
	end
	local lr = data.LoginRoulette
	lr.DaysClaimed = math.clamp(math.floor(tonumber(lr.DaysClaimed) or 0), 0, 30)
	lr.LastClaimTime = math.max(0, math.floor(tonumber(lr.LastClaimTime) or 0))
	return lr
end

local function buildStatePayload(player: Player): { [string]: any }
	local data = PlayerDataService.GetData(player)
	local daysClaimed = 0
	local lastClaim = 0
	if data then
		local lr = ensureRouletteData(data)
		daysClaimed = lr.DaysClaimed
		lastClaim = lr.LastClaimTime
	end
	local now = os.time()
	local elapsed = now - lastClaim
	local remaining = if lastClaim <= 0 or elapsed >= COOLDOWN_SECONDS then 0 else (COOLDOWN_SECONDS - elapsed)
	local canSpin = (remaining == 0)
	local nextDay = (daysClaimed % 30) + 1

	player:SetAttribute("RouletteCanSpin", canSpin)
	player:SetAttribute("RouletteDaysClaimed", daysClaimed)

	return {
		DaysClaimed = daysClaimed,
		NextDay = nextDay,
		CanSpin = canSpin,
		CooldownRemaining = remaining,
		Sectors = SECTORS,
		Milestones = MILESTONES,
	}
end

local function rollWeightedSector(): RouletteSector
	local r = math.random(1, TOTAL_WEIGHT)
	local acc = 0
	for _, s in ipairs(SECTORS) do
		acc += s.Weight
		if r <= acc then
			return s
		end
	end
	return SECTORS[1]
end

local function grantSectorReward(player: Player, data: { [string]: any }, sector: RouletteSector)
	if type(data.Materials) ~= "table" then
		data.Materials = { Plata = 0, Constelacion = 0 }
	end
	if type(data.Potions) ~= "table" then
		data.Potions = { minor_heal = 0, andean_fury = 0 }
	end

	if sector.Kind == "Silver" then
		data.Materials.Plata = math.max(0, math.floor(tonumber(data.Materials.Plata) or 0)) + sector.Amount
	elseif sector.Kind == "Gold" then
		GameLoop.AddCoins(player, sector.Amount)
		data.Coins = math.max(0, GameLoop.GetStats(player).Coins)
	elseif sector.Kind == "PotionHeal" then
		data.Potions.minor_heal = math.max(0, math.floor(tonumber(data.Potions.minor_heal) or 0)) + sector.Amount
	elseif sector.Kind == "PotionFury" then
		data.Potions.andean_fury = math.max(0, math.floor(tonumber(data.Potions.andean_fury) or 0)) + sector.Amount
	elseif sector.Kind == "XP" then
		ProgressionService.AddXP(player, sector.Amount)
	end
end

local function grantMilestoneBonus(player: Player, data: { [string]: any }, milestone: MilestoneReward)
	if type(data.Materials) ~= "table" then
		data.Materials = { Plata = 0, Constelacion = 0 }
	end
	if milestone.Silver > 0 then
		data.Materials.Plata = math.max(0, math.floor(tonumber(data.Materials.Plata) or 0)) + milestone.Silver
	end
	if milestone.Gold > 0 then
		GameLoop.AddCoins(player, milestone.Gold)
		data.Coins = math.max(0, GameLoop.GetStats(player).Coins)
	end
	if milestone.Constellations > 0 then
		data.Materials.Constelacion = math.max(0, math.floor(tonumber(data.Materials.Constelacion) or 0)) + milestone.Constellations
	end
end

function DailyRouletteService.SyncPlayerAttribute(player: Player)
	if player and player.Parent then
		buildStatePayload(player)
	end
end

function DailyRouletteService.HandleSpin(player: Player): { [string]: any }
	if spinBusy[player] then
		return { Success = false, Message = "Giro en proceso..." }
	end
	local data = PlayerDataService.GetData(player)
	if not data then
		return { Success = false, Message = "Cargando tus datos, intenta en un segundo." }
	end

	local lr = ensureRouletteData(data)
	local now = os.time()
	if lr.LastClaimTime > 0 and (now - lr.LastClaimTime) < COOLDOWN_SECONDS then
		return {
			Success = false,
			Message = "Ya reclamaste tu giro diario. Vuelve cuando termine el contador.",
			State = buildStatePayload(player),
		}
	end

	spinBusy[player] = true
	local nextDay = (lr.DaysClaimed % 30) + 1
	local winner = rollWeightedSector()

	grantSectorReward(player, data, winner)

	local milestone = MILESTONES[nextDay]
	local milestoneText = ""
	if milestone then
		grantMilestoneBonus(player, data, milestone)
		milestoneText = milestone.Label
	end

	lr.DaysClaimed = nextDay
	lr.LastClaimTime = now
	data.LoginRoulette = lr

	PlayerDataService.CommitData(player, data)
	PlayerDataService.SyncUI(player)
	task.spawn(PlayerDataService.ForceSave, player)

	local updatedState = buildStatePayload(player)
	spinBusy[player] = nil

	local notifyMsg = string.format("Ruleta Día %d/30: ¡Recibiste %s!", nextDay, winner.Label)
	if milestoneText ~= "" then
		notifyMsg = notifyMsg .. " + " .. milestoneText
	end
	task.delay(4.3, function()
		if player and player.Parent then
			Remotes.Get("VendorNotify"):FireClient(player, {
				Text = notifyMsg,
				Success = true,
				Golden = true,
			})
		end
	end)

	return {
		Success = true,
		WinningIndex = winner.Index,
		RewardLabel = winner.Label,
		DayClaimed = nextDay,
		MilestoneText = milestoneText,
		State = updatedState,
	}
end

function DailyRouletteService.Init()
	local rf = getOrCreateRemoteFn("DailyRouletteAction")
	rf.OnServerInvoke = function(player: Player, action: unknown)
		if action == "GetState" then
			return buildStatePayload(player)
		elseif action == "Spin" then
			return DailyRouletteService.HandleSpin(player)
		end
		return { Success = false, Message = "Acción desconocida." }
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		spinBusy[player] = nil
	end)

	print("[DailyRouletteService] Ruleta de Inicio de Sesión de 30 Días (11 casillas sin armas + hitos Día 7/15/21/30) activa.")
end

return DailyRouletteService
