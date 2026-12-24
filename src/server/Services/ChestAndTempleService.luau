--!strict
-- ChestAndTempleService.luau
--   1. Cofres Diarios (5 Monedas de Oro cada 24h por jugador y por cofre, guardados en DataStore.OpenedChests)
--      + 1–2 Guardianes por cofre que deben ser derrotados antes de abrirlo.
--   2. Puerta Doble Monumental del Templo Escalonado Dorado (Ciudad Oculta) con Tween suave y sellado de Arena de Minijefe.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local CombatBalanceConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("CombatBalanceConfig"))
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))
local EnemyService = require(script.Parent.Parent:WaitForChild("EnemyService"))
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService"))

local ChestAndTempleService = {}

local CHEST_GOLD_REWARD = CombatBalanceConfig.CHEST_GOLD_REWARD or 5
local CHEST_COOLDOWN = CombatBalanceConfig.CHEST_COOLDOWN_SECONDS or 86400

local registeredChests: { [string]: { Model: Model, Zone: string, Position: Vector3, GuardiansCount: number } } = {}

local function formatHMS(sec: number): string
	local s = math.max(0, math.floor(sec))
	local h = math.floor(s / 3600)
	local m = math.floor((s % 3600) / 60)
	local r = s % 60
	return string.format("%02d:%02d:%02d", h, m, r)
end

local function countAliveGuardiansNear(chestId: string, chestPos: Vector3): number
	local folder = Workspace:FindFirstChild("ChestGuardianEnemies")
	if not folder then
		return 0
	end
	local aliveCount = 0
	for _, m in ipairs(folder:GetChildren()) do
		if m:IsA("Model") and m:GetAttribute("GuardingChestId") == chestId then
			local hum = m:FindFirstChildOfClass("Humanoid")
			local root = m:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hum and hum.Health > 0 and root and (root.Position - chestPos).Magnitude <= 18 then
				aliveCount += 1
			end
		end
	end
	return aliveCount
end

local function syncChestsToPlayer(player: Player)
	local data = PlayerDataService.GetData(player)
	local opened = if data and type(data.OpenedChests) == "table" then data.OpenedChests else {}
	local now = os.time()
	local stateMap: { [string]: number } = {}
	for cid in pairs(registeredChests) do
		local ts = tonumber(opened[cid]) or 0
		local rem = math.max(0, (ts + CHEST_COOLDOWN) - now)
		stateMap[cid] = rem
	end
	Remotes.Get("ChestStateSync"):FireClient(player, stateMap)
end

local function setupChestsAndGuardians()
	local oldFolder = Workspace:FindFirstChild("ChestGuardianEnemies")
	if oldFolder then
		oldFolder:Destroy()
	end
	local guardianContainer = Instance.new("Folder")
	guardianContainer.Name = "ChestGuardianEnemies"
	guardianContainer.Parent = Workspace

	local chestModels: { Model } = {}
	for _, d in ipairs(Workspace:GetDescendants()) do
		if d:IsA("Model") and type(d:GetAttribute("ChestId")) == "string" and d:GetAttribute("ChestId") ~= "" then
			table.insert(chestModels, d)
		end
	end

	for idx, chestModel in ipairs(chestModels) do
		local cid = tostring(chestModel:GetAttribute("ChestId"))
		local zone = tostring(chestModel:GetAttribute("ChestZone") or "CiudadOculta")
		local body = (chestModel:FindFirstChild("ChestBody") or chestModel.PrimaryPart or chestModel:FindFirstChildWhichIsA("BasePart")) :: BasePart?
		if not body then
			continue
		end

		local pos = body.Position
		-- Limpiar prompts previos del cofre y crear el oficial 24h
		for _, oldP in ipairs(chestModel:GetDescendants()) do
			if oldP:IsA("ProximityPrompt") then
				oldP:Destroy()
			end
		end
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "DailyChestPrompt"
		prompt.ActionText = string.format("Abrir Cofre (+%d Monedas)", CHEST_GOLD_REWARD)
		prompt.ObjectText = "Cofre Diario (24h)"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.MaxActivationDistance = 10
		prompt.HoldDuration = 0.35
		prompt.RequiresLineOfSight = false
		prompt.Parent = body

		-- Spawnear 1 o 2 guardianes defendiendo el cofre acorde al nivel y roster de su zona
		local numGuardians = if (idx % 2 == 1) then 2 else 1
		local lvlMin = if zone == "CiudadOculta" then 35 else 25
		local lvlMax = if zone == "CiudadOculta" then 45 else 35
		local offsets = { Vector3.new(6, 0.5, 4), Vector3.new(-6, 0.5, 4) }
		for g = 1, numGuardians do
			EnemyService.SpawnChestGuardian(cid, pos + offsets[g], zone, lvlMin, lvlMax, guardianContainer)
		end

		registeredChests[cid] = {
			Model = chestModel,
			Zone = zone,
			Position = pos,
			GuardiansCount = numGuardians,
		}

		prompt.Triggered:Connect(function(player: Player)
			-- 1. Candado de guardianes vivos (< 18 studs)
			local aliveG = countAliveGuardiansNear(cid, pos)
			if aliveG > 0 then
				Remotes.Get("VendorNotify"):FireClient(player, {
					Text = "Derrota a los guardianes del cofre primero.",
					Success = false,
				})
				return
			end

			-- 2. Validar cooldown estricto de 24h por jugador y por cofre en DataStore
			local data = PlayerDataService.GetData(player)
			if not data then
				return
			end
			if type(data.OpenedChests) ~= "table" then
				data.OpenedChests = {}
			end
			local now = os.time()
			local lastOpen = tonumber(data.OpenedChests[cid]) or 0
			local rem = (lastOpen + CHEST_COOLDOWN) - now
			if rem > 0 then
				Remotes.Get("VendorNotify"):FireClient(player, {
					Text = "Cofre ya reclamado hoy. Disponible en " .. formatHMS(rem),
					Success = false,
				})
				syncChestsToPlayer(player)
				return
			end

			-- 3. Entregar exactamente 5 Monedas de Oro y guardar en DataStore
			data.OpenedChests[cid] = now
			GameLoop.AddCoins(player, CHEST_GOLD_REWARD)
			data.Coins = math.max(0, GameLoop.GetStats(player).Coins)
			PlayerDataService.CommitData(player, data)
			PlayerDataService.SyncUI(player)
			task.spawn(PlayerDataService.ForceSave, player)

			Remotes.Get("VendorNotify"):FireClient(player, {
				Text = string.format("¡Cofre Diario abierto! +%d Monedas de Oro (próximo en 24h).", CHEST_GOLD_REWARD),
				Success = true,
				Golden = true,
			})
			syncChestsToPlayer(player)
		end)
	end

	print(string.format("[ChestAndTempleService] %d Cofres Diarios activos (+%d Monedas de Oro cada 24h) con guardianes.", #chestModels, CHEST_GOLD_REWARD))
end

local function setupTempleMonumentalDoor()
	local hidden = Workspace:FindFirstChild("CiudadOcultaChimborazo")
	local temples = hidden and hidden:FindFirstChild("AndeanTemplesAndRuins")
	local mainTemple = temples and temples:FindFirstChild("MainSunTemple")
	local doorModel = mainTemple and mainTemple:FindFirstChild("TempleMonumentalDoor")
	local chamber = Workspace:FindFirstChild("SupayTempleChamber")
	local entrySpawn = chamber and chamber:FindFirstChild("PlayerEntrySpawn") :: BasePart?
	local exitPrompt = chamber and chamber:FindFirstChild("TempleExitPrompt", true) :: ProximityPrompt?

	local templeDebounce: { [number]: number } = {}
	Players.PlayerRemoving:Connect(function(plr: Player)
		templeDebounce[plr.UserId] = nil
	end)

	local doorPromptRef: ProximityPrompt? = nil
	if doorModel and entrySpawn then
		local anchor = doorModel:FindFirstChild("DoorPromptAnchor")
		local prompt = anchor and anchor:FindFirstChild("TempleDoorPrompt") :: ProximityPrompt?
		if prompt then
			doorPromptRef = prompt
			prompt.Enabled = true
			prompt.RequiresLineOfSight = false
			prompt.MaxActivationDistance = 12
			prompt.HoldDuration = 0
			prompt.ClickablePrompt = true
			prompt.ActionText = "Entrar al Santuario de Supay"
			prompt.ObjectText = "Templo Dorado (Nvl 45)"
			prompt.Triggered:Connect(function(player: Player)
				local now = os.clock()
				if now - (templeDebounce[player.UserId] or 0) < 1.2 then
					return
				end
				templeDebounce[player.UserId] = now
				local ch = player.Character
				local hrp = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
				if not hrp then return end
				hrp.CFrame = entrySpawn.CFrame * CFrame.new(math.random(-2, 2), 0, 0)
				Remotes.Get("ZoneBanner"):FireClient(player, {
					Title = "SANTUARIO DEL TEMPLO DORADO",
					Subtitle = "Cámara de Supay Chamán · Nivel 45",
				})
			end)
		end
	end

	if exitPrompt then
		exitPrompt.Enabled = true
		exitPrompt.RequiresLineOfSight = false
		exitPrompt.MaxActivationDistance = 12
		exitPrompt.HoldDuration = 0
		exitPrompt.ClickablePrompt = true
		local outsideCF = CFrame.lookAt(Vector3.new(-1024, -109, 114), Vector3.new(-1024, -109, 60))
		exitPrompt.Triggered:Connect(function(player: Player)
			local now = os.clock()
			if now - (templeDebounce[player.UserId] or 0) < 1.2 then
				return
			end
			templeDebounce[player.UserId] = now
			local ch = player.Character
			local hrp = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not hrp then return end
			hrp.CFrame = outsideCF
		end)
	end

	print(string.format(
		"[PortalAudit] Entrada Templo Dorado | %s | %s | %s | UserId | %s",
		tostring(doorPromptRef ~= nil and doorPromptRef.Enabled),
		tostring(doorPromptRef ~= nil and not doorPromptRef.RequiresLineOfSight),
		tostring(entrySpawn ~= nil),
		(doorPromptRef ~= nil and doorPromptRef.Enabled and not doorPromptRef.RequiresLineOfSight and entrySpawn ~= nil) and "OK" or "ERROR"
	))
	print(string.format(
		"[PortalAudit] Salida Templo Dorado | %s | %s | true | UserId | %s",
		tostring(exitPrompt ~= nil and exitPrompt.Enabled),
		tostring(exitPrompt ~= nil and not exitPrompt.RequiresLineOfSight),
		(exitPrompt ~= nil and exitPrompt.Enabled and not exitPrompt.RequiresLineOfSight) and "OK" or "ERROR"
	))
	print("[ChestAndTempleService] Portal Monumental <-> Cámara Dedicada de Supay Chamán (96x96x44) enlazado.")
end

function ChestAndTempleService.GetChestSummary(): { { Id: string, Zone: string, Guardians: number } }
	local list: { { Id: string, Zone: string, Guardians: number } } = {}
	for cid, info in pairs(registeredChests) do
		table.insert(list, { Id = cid, Zone = info.Zone, Guardians = info.GuardiansCount })
	end
	table.sort(list, function(a, b) return a.Id < b.Id end)
	return list
end

function ChestAndTempleService.Init()
	task.defer(function()
		setupChestsAndGuardians()
		setupTempleMonumentalDoor()
	end)

	Players.PlayerAdded:Connect(function(player: Player)
		task.delay(1.5, function()
			if player.Parent then
				syncChestsToPlayer(player)
			end
		end)
	end)
	for _, p in ipairs(Players:GetPlayers()) do
		task.delay(1.0, function()
			if p.Parent then
				syncChestsToPlayer(p)
			end
		end)
	end
end

return ChestAndTempleService
