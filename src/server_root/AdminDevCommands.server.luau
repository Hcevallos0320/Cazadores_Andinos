--!strict
-- AdminDevCommands.server.luau (ServerScriptService/AdminDevCommands)
-- Comandos de desarrollador por chat (TextChatService + fallback player.Chatted):
--   /noagro (alias /fantasma, /paz) -> Los enemigos y jefes ignoran 100% al dev y sueltan agro.
--   /dios   (alias /god)            -> Bloquea todo daño en CombatService y mantiene Health = MaxHealth.
--   /vel <número>                   -> Ajusta WalkSpeed entre 8 y 120.
--   /activarjefe                    -> Permite activar a Supay Chamán / jefes aunque estés en /noagro.
--   /normal                         -> Apaga /noagro, /dios y restaura WalkSpeed = 16.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

-- Lista blanca de UserIds de desarrolladores autorizados (además de Studio y CreatorId)
local ADMIN_USER_IDS: { [number]: boolean } = {
	-- [123456789] = true, -- Añade aquí tu UserId o el de tu compañero si publican fuera de Studio
}

local function isAuthorizedDev(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	if game.CreatorId > 0 and player.UserId == game.CreatorId then
		return true
	end
	return ADMIN_USER_IDS[player.UserId] == true
end

local godConnections: { [Player]: RBXScriptConnection } = {}
local lastCommandAt: { [Player]: number } = {}

local function notifyDev(player: Player, msg: string, isSuccess: boolean?)
	pcall(function()
		Remotes.Get("VendorNotify"):FireClient(player, {
			Text = "[DEV] " .. msg,
			Success = if isSuccess == nil then true else isSuccess,
			Golden = true,
		})
	end)
end

local function bindGodModeToCharacter(player: Player, character: Model)
	if godConnections[player] then
		godConnections[player]:Disconnect()
		godConnections[player] = nil
	end
	if player:GetAttribute("DevGodMode") ~= true then
		return
	end
	local hum = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 5) :: Humanoid?
	if not hum then
		return
	end
	hum.Health = hum.MaxHealth
	godConnections[player] = hum.HealthChanged:Connect(function(newHP: number)
		if player:GetAttribute("DevGodMode") == true and newHP < hum.MaxHealth and hum.MaxHealth > 0 then
			hum.Health = hum.MaxHealth
		end
	end)
end

local function applyAttributesToCharacter(player: Player, character: Model)
	local noAggro = (player:GetAttribute("DevNoAggro") == true)
	local godMode = (player:GetAttribute("DevGodMode") == true)
	character:SetAttribute("DevNoAggro", noAggro)
	character:SetAttribute("DevGodMode", godMode)

	local savedSpeed = player:GetAttribute("DevWalkSpeed")
	if type(savedSpeed) == "number" then
		local hum = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 5) :: Humanoid?
		if hum then
			hum.WalkSpeed = math.clamp(savedSpeed, 8, 120)
		end
	end
	bindGodModeToCharacter(player, character)
end

local function setNoAggro(player: Player, enabled: boolean)
	player:SetAttribute("DevNoAggro", enabled)
	if not enabled then
		player:SetAttribute("DevForceBossAggro", false)
	end
	if player.Character then
		player.Character:SetAttribute("DevNoAggro", enabled)
	end
	if enabled then
		notifyDev(player, "MODO SIN AGRO ACTIVO — Todos los enemigos y jefes te ignoran.", true)
	else
		notifyDev(player, "MODO SIN AGRO DESACTIVADO — Los enemigos volverán a atacarte normal.", false)
	end
end

local function setGodMode(player: Player, enabled: boolean)
	player:SetAttribute("DevGodMode", enabled)
	if player.Character then
		player.Character:SetAttribute("DevGodMode", enabled)
		bindGodModeToCharacter(player, player.Character)
	elseif godConnections[player] then
		godConnections[player]:Disconnect()
		godConnections[player] = nil
	end
	if enabled then
		notifyDev(player, "MODO DIOS ACTIVO — Inmune a todo daño (Health = MaxHealth).", true)
	else
		notifyDev(player, "MODO DIOS DESACTIVADO.", false)
	end
end

local function setWalkSpeed(player: Player, rawVal: string?)
	local num = tonumber(rawVal or "")
	if not num then
		notifyDev(player, "Uso: /vel <número entre 8 y 120> (ej. /vel 45)", false)
		return
	end
	local clamped = math.clamp(math.floor(num + 0.5), 8, 120)
	player:SetAttribute("DevWalkSpeed", clamped)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = clamped
	end
	notifyDev(player, string.format("Velocidad ajustada a %d studs/s.", clamped), true)
end

local function resetNormal(player: Player)
	player:SetAttribute("DevNoAggro", false)
	player:SetAttribute("DevGodMode", false)
	player:SetAttribute("DevForceBossAggro", false)
	player:SetAttribute("DevWalkSpeed", nil)
	if godConnections[player] then
		godConnections[player]:Disconnect()
		godConnections[player] = nil
	end
	if player.Character then
		player.Character:SetAttribute("DevNoAggro", false)
		player.Character:SetAttribute("DevGodMode", false)
		local hum = player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.WalkSpeed = 16
		end
	end
	notifyDev(player, "Modo Normal restaurado (Sin Agro OFF, Dios OFF, WalkSpeed = 16).", true)
end

local function handleDevCommand(player: Player, rawMessage: string)
	if not isAuthorizedDev(player) then
		return
	end
	local trimmed = string.gsub(rawMessage, "^%s*(.-)%s*$", "%1")
	if string.sub(trimmed, 1, 1) ~= "/" then
		return
	end

	-- Evitar doble ejecución si TextChatCommand y player.Chatted disparan juntos
	local now = os.clock()
	if lastCommandAt[player] and (now - lastCommandAt[player]) < 0.15 then
		return
	end

	local parts = string.split(trimmed, " ")
	local cmd = string.lower(parts[1] or "")
	local arg1 = parts[2]

	if cmd == "/noagro" or cmd == "/fantasma" or cmd == "/paz" then
		lastCommandAt[player] = now
		setNoAggro(player, player:GetAttribute("DevNoAggro") ~= true)
	elseif cmd == "/dios" or cmd == "/god" then
		lastCommandAt[player] = now
		setGodMode(player, player:GetAttribute("DevGodMode") ~= true)
	elseif cmd == "/vel" then
		lastCommandAt[player] = now
		setWalkSpeed(player, arg1)
	elseif cmd == "/activarjefe" then
		lastCommandAt[player] = now
		local nextVal = (player:GetAttribute("DevForceBossAggro") ~= true)
		player:SetAttribute("DevForceBossAggro", nextVal)
		notifyDev(
			player,
			if nextVal then "Activación de jefes permitida aun con /noagro." else "Activación de jefes bloqueada nuevamente bajo /noagro.",
			true
		)
	elseif cmd == "/normal" then
		lastCommandAt[player] = now
		resetNormal(player)
	end
end

-- Registrar comandos en TextChatService (chat moderno de Roblox, esperando carpeta de forma asíncrona)
local function registerTextChatCommands()
	local commandsFolder = TextChatService:WaitForChild("TextChatCommands", 10)
	if not commandsFolder then
		return
	end

	local defs = {
		{ Name = "DevNoAgroCmd", Primary = "/noagro", Secondary = "/fantasma" },
		{ Name = "DevPazCmd", Primary = "/paz", Secondary = "" },
		{ Name = "DevGodCmd", Primary = "/dios", Secondary = "/god" },
		{ Name = "DevVelCmd", Primary = "/vel", Secondary = "" },
		{ Name = "DevActivateBossCmd", Primary = "/activarjefe", Secondary = "" },
		{ Name = "DevNormalCmd", Primary = "/normal", Secondary = "" },
	}

	for _, def in ipairs(defs) do
		local existing = commandsFolder:FindFirstChild(def.Name)
		if existing then
			existing:Destroy()
		end
		local cmdObj = Instance.new("TextChatCommand")
		cmdObj.Name = def.Name
		cmdObj.PrimaryAlias = def.Primary
		cmdObj.SecondaryAlias = def.Secondary
		cmdObj.Enabled = true
		cmdObj.Parent = commandsFolder

		cmdObj.Triggered:Connect(function(textSource: TextSource, unfilteredText: string)
			local plr = Players:GetPlayerByUserId(textSource.UserId)
			if plr then
				handleDevCommand(plr, unfilteredText)
			end
		end)
	end
end

task.spawn(function()
	pcall(registerTextChatCommands)
end)

local function hookPlayer(player: Player)
	player.Chatted:Connect(function(msg: string)
		handleDevCommand(player, msg)
	end)
	player.CharacterAdded:Connect(function(char: Model)
		task.defer(applyAttributesToCharacter, player, char)
	end)
	if player.Character then
		applyAttributesToCharacter(player, player.Character)
	end
end

Players.PlayerAdded:Connect(hookPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	hookPlayer(p)
end

Players.PlayerRemoving:Connect(function(player: Player)
	if godConnections[player] then
		godConnections[player]:Disconnect()
		godConnections[player] = nil
	end
	lastCommandAt[player] = nil
end)

print("[AdminDevCommands] Comandos de desarrollador activos (/noagro, /fantasma, /paz, /dios, /god, /vel, /activarjefe, /normal).")
