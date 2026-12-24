--!strict
-- EnemyRewardService.luau — Registro de contribución de daño (>= 15% o golpe final),
-- cálculo exacto de XP/Monedas por nivel vía CombatBalanceConfig, drops de materiales + Constelaciones
-- y notificaciones visuales limpias al jugador.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local CombatBalanceConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("CombatBalanceConfig"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))
local QuestService = require(script.Parent:WaitForChild("QuestService"))

local EnemyRewardService = {}

-- Tabla débil por instancia de enemigo: enemyModel -> { [Player]: damageDealt }
local damageContrib: { [Model]: { [Player]: number } } = {}

function EnemyRewardService.RecordDamage(enemyModel: Model, player: Player?, amount: number)
	if not enemyModel or not player or not player.Parent or amount <= 0 then
		return
	end
	local map = damageContrib[enemyModel]
	if not map then
		map = {}
		damageContrib[enemyModel] = map
		enemyModel.AncestryChanged:Connect(function(_, parent)
			if not parent then
				damageContrib[enemyModel] = nil
			end
		end)
	end
	map[player] = (map[player] or 0) + amount
end

function EnemyRewardService.ClearEnemy(enemyModel: Model)
	damageContrib[enemyModel] = nil
end

local function collectQualifyingPlayers(enemyModel: Model, maxHP: number, fallbackKiller: Player?): { Player }
	local result: { Player } = {}
	local added: { [Player]: boolean } = {}
	local minRequired = math.max(1, maxHP * CombatBalanceConfig.REWARD_DAMAGE_SHARE_MIN)

	local map = damageContrib[enemyModel]
	if map then
		for plr, dealt in pairs(map) do
			if plr.Parent == Players and dealt >= minRequired then
				table.insert(result, plr)
				added[plr] = true
			end
		end
	end

	-- El golpe final siempre califica aunque haya rematado con menos del 15%
	if fallbackKiller and fallbackKiller.Parent == Players and not added[fallbackKiller] then
		table.insert(result, fallbackKiller)
		added[fallbackKiller] = true
	end

	-- Respaldo extremo: si nadie tenía registro, buscar el jugador más cercano en combate
	if #result == 0 then
		local root = enemyModel:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local bestP: Player? = nil
			local bestD = 70
			for _, p in ipairs(Players:GetPlayers()) do
				local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if r then
					local d = (r.Position - root.Position).Magnitude
					if d < bestD then
						bestD = d
						bestP = p
					end
				end
			end
			if bestP then
				table.insert(result, bestP)
			end
		end
	end

	return result
end

function EnemyRewardService.DistributeDeathRewards(
	enemyModel: Model,
	profileKey: CombatBalanceConfig.EnemyProfileKey,
	level: number,
	maxHP: number,
	killingPlayer: Player?
)
	-- Esqueletos invocados (NoLoot=true) jamás sueltan loot ni XP para evitar farm infinito
	if enemyModel:GetAttribute("NoLoot") == true or enemyModel:GetAttribute("IsSummon") == true then
		damageContrib[enemyModel] = nil
		return
	end
	local stats = CombatBalanceConfig.ComputeEnemyStats(profileKey, level)
	local recipients = collectQualifyingPlayers(enemyModel, maxHP, killingPlayer)
	damageContrib[enemyModel] = nil

	for _, plr in ipairs(recipients) do
		GameLoop.AddKillReward(plr, stats.Coins)
		ProgressionService.AddXP(plr, stats.XP)

		local silverDropped = 0
		local constDropped = 0
		local isVIP = (plr:GetAttribute("HasPass_VIP") == true)
		local vipLuckBonus = if isVIP then 0.15 else 0.0

		if profileKey == "AyaHuma" or profileKey == "BellaAurora" or profileKey == "ElChuzalongo" or profileKey == "LaDamaTapada" then
			-- Enemigos normales: Monedas + XP + único material normal unificado (Plata)
			local dropProb = math.min(1.0, (if level >= 10 then 0.90 else 0.78) + vipLuckBonus)
			if math.random() <= dropProb then
				silverDropped = if level >= 25 then math.random(3, 5) elseif level >= 12 then math.random(2, 3) elseif level >= 6 then math.random(1, 2) else 1
				PlayerDataService.AddMaterial(plr, "Plata", silverDropped)
			end
			-- Bendición VIP (+15% suerte): probabilidad extra de 1 Constelación en enemigos de nivel alto (>= 25)
			if isVIP and level >= 25 and math.random() <= 0.15 then
				constDropped = 1
				PlayerDataService.AddMaterial(plr, "Constelacion", 1)
			end
		elseif profileKey == "MinijefeSalaLlave" then
			-- Minijefe Nvl 22 (La Tunda): Monedas altas + XP alta + 1-2 Constelaciones del Abismo + Plata extra
			constDropped = math.random(1, 2) + (if isVIP and math.random() <= 0.15 then 1 else 0)
			silverDropped = math.random(4, 6) + (if isVIP then 1 else 0)
			PlayerDataService.AddMaterial(plr, "Constelacion", constDropped)
			PlayerDataService.AddMaterial(plr, "Plata", silverDropped)
		elseif profileKey == "JefeCatacumbas" then
			-- Jefe Nvl 25 (Iwia): Monedas altas + XP alta + 2-3 Constelaciones del Abismo + Plata extra
			constDropped = math.random(2, 3) + (if isVIP and math.random() <= 0.15 then 1 else 0)
			silverDropped = math.random(6, 10) + (if isVIP then 2 else 0)
			PlayerDataService.AddMaterial(plr, "Constelacion", constDropped)
			PlayerDataService.AddMaterial(plr, "Plata", silverDropped)
		end

		-- Actualizar progreso de Misiones de Cantuña y Contratos Repetibles en tiempo real
		local enemyZone = tostring(enemyModel:GetAttribute("EnemyZone") or "")
		QuestService.OnEnemyKilled(plr, profileKey, enemyZone)

		PlayerDataService.SyncCoinsAndLevel(plr)
		task.spawn(PlayerDataService.ForceSave, plr)

		-- Tarjeta discreta de recompensa a la derecha (2.5s estilo Sword Art Eternity)
		Remotes.Get("EnemyRewardCard"):FireClient(plr, {
			EnemyName = stats.Profile.DisplayName,
			Level = stats.Level,
			Rank = stats.Profile.Rank,
			XP = stats.XP,
			Coins = stats.Coins,
			Silver = silverDropped,
			Constellations = constDropped,
		})
	end
end

return EnemyRewardService
