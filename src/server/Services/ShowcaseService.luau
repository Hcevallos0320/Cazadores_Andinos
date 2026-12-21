--!strict
-- ShowcaseService.luau — Soporte de servidor para el Modo Showcase / Tráiler (solo pruebas y grabación).
-- Protege al jugador mientras graba: lo aparta a la Zona Segura, lo ancla, le da ForceField y los enemigos lo ignoran.
-- También ejecuta poses telegrafiadas de enemigos y esqueletos de demostración bajo petición del cliente.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local DemonAnimator = require(script.Parent.Parent:WaitForChild("DemonAnimator"))
local EnemyService = require(script.Parent.Parent:WaitForChild("EnemyService"))

local ShowcaseService = {}

-- Pon true solo si quieres que CUALQUIER jugador pueda usar F8 (por defecto: Studio o el creador del juego)
local ALLOW_ANY_PLAYER = false

local HIDE_SPOT = Vector3.new(-665, 0, 20) -- centro de la Gran Plaza Colonial (Zona Segura), lejos de todas las tomas

local saved: { [Player]: CFrame } = {}
local spawnedSkeletons: { [Player]: { Model } } = {}

local function isAllowed(player: Player): boolean
	return ALLOW_ANY_PLAYER or RunService:IsStudio() or (game.CreatorId ~= 0 and player.UserId == game.CreatorId)
end

local function cleanupSkeletons(player: Player)
	local list = spawnedSkeletons[player]
	if list then
		for _, sk in ipairs(list) do
			if sk.Parent then
				sk:Destroy()
			end
		end
	end
	spawnedSkeletons[player] = nil
end

local function exitShowcase(player: Player)
	if player:GetAttribute("ShowcaseMode") ~= true then
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if char then
		local ff = char:FindFirstChild("ShowcaseForceField")
		if ff then
			ff:Destroy()
		end
	end
	if root then
		local cf = saved[player]
		if cf then
			root.AssemblyLinearVelocity = Vector3.zero
			char:PivotTo(cf)
		end
		root.Anchored = false
	end
	saved[player] = nil
	cleanupSkeletons(player)
	player:SetAttribute("ShowcaseMode", false)
end

local function enterShowcase(player: Player)
	if player:GetAttribute("ShowcaseMode") == true then
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not char or not root then
		return
	end
	saved[player] = root.CFrame

	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = { char }
	local hit = Workspace:Raycast(Vector3.new(HIDE_SPOT.X, 120, HIDE_SPOT.Z), Vector3.new(0, -300, 0), rp)
	local gy = if hit then hit.Position.Y else 0
	char:PivotTo(CFrame.new(HIDE_SPOT.X, gy + 4, HIDE_SPOT.Z))
	root.AssemblyLinearVelocity = Vector3.zero
	root.Anchored = true

	local ff = Instance.new("ForceField")
	ff.Name = "ShowcaseForceField"
	ff.Visible = false
	ff.Parent = char

	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.Health = hum.MaxHealth
	end
	player:SetAttribute("ShowcaseMode", true)
end

local function isValidEnemy(m: unknown): Model?
	if typeof(m) ~= "Instance" or not (m :: Instance):IsA("Model") then
		return nil
	end
	local model = m :: Model
	if model:GetAttribute("IsEnemy") ~= true and model:GetAttribute("IsBoss") ~= true then
		return nil
	end
	return model
end

function ShowcaseService.Init()
	local remote = Remotes.Get("ShowcaseControl")

	local function stampAllowed(player: Player)
		player:SetAttribute("ShowcaseAllowed", isAllowed(player))
	end
	for _, p in ipairs(Players:GetPlayers()) do
		stampAllowed(p)
	end
	Players.PlayerAdded:Connect(stampAllowed)

	Players.PlayerRemoving:Connect(function(player: Player)
		saved[player] = nil
		cleanupSkeletons(player)
	end)

	remote.OnServerEvent:Connect(function(player: Player, payload: unknown)
		if type(payload) ~= "table" or not isAllowed(player) then
			return
		end
		local action = (payload :: any).Action
		if action == "Enter" then
			enterShowcase(player)
		elseif action == "Exit" then
			exitShowcase(player)
		elseif action == "Telegraph" and player:GetAttribute("ShowcaseMode") == true then
			local model = isValidEnemy((payload :: any).Model)
			local root = model and model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if model and root then
				pcall(function()
					DemonAnimator.TriggerAttack(model, "OverheadSlam")
				end)
				local profile = tostring(model:GetAttribute("EnemyProfile") or "AyaHuma")
				pcall(function()
					Remotes.Get("EnemyVFX"):FireClient(player, {
						Kind = "Telegraph",
						Position = root.Position + Vector3.new(0, 3.6, 0),
						Theme = if profile == "BellaAurora" then "BellaAurora" else "AyaHuma",
						AttackKind = "Parryable",
						Duration = 0.7,
					})
				end)
			end
		elseif action == "Summon" and player:GetAttribute("ShowcaseMode") == true then
			local model = isValidEnemy((payload :: any).Model)
			if model and model:GetAttribute("EnemyProfile") == "BellaAurora" and not spawnedSkeletons[player] then
				local ok, list = pcall(function()
					return EnemyService.SpawnShowcaseSkeletons(model)
				end)
				if ok then
					spawnedSkeletons[player] = list
				end
			end
		end
	end)
	print("[ShowcaseService] Modo Showcase listo (F8 en Studio / creador).")
end

return ShowcaseService
