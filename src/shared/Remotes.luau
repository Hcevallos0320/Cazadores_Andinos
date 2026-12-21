--!strict
-- Remotes.luau — Gestión limpia y segura de RemoteEvents para Fase 3

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local REMOTE_NAMES = {
	"SwordAttack",
	"CombatFeedback",
	"HUDUpdate",
	"VendorOpen",
	"VendorPurchase",
	"VendorNotify",
	"CombatState",
	"ComboUpdate",
	"ParrySuccess",
	"PlayerExecuted",
	"BasilicaTransition",
	"BossHUDUpdate",
	"VolcanoEruption",
	"ProgressionUpdate",
	"AllocateStat",
	"CastSkill",
	"BuyOrUpgradeSkill",
	"EnemyVFX",
	"QuestDialog",
	"QuestAction",
	"MissionBoardOpen",
	"MissionBoardAction",
	"MissionTrackerUpdate",
	"QuestSyncEvent",
	"ChestStateSync",
	"SupayCutsceneEvent",
	"ShowcaseControl",
	"DamaTapadaKillCinematic",
	"DoorDialogue",
	"InventoryUpdate",
	"EquipItem",
	"WeaponSwing",
	"ZoneBanner",
	"EnemyRewardCard",
	"ArmorSync",
	"ArmorAction",
}

local Remotes = {}
local cache: { [string]: RemoteEvent } = {}

local function getFolder(): Folder
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	if folder and folder:IsA("Folder") then
		return folder
	end
	if RunService:IsServer() then
		local created = Instance.new("Folder")
		created.Name = "Remotes"
		created.Parent = ReplicatedStorage
		return created
	end
	return ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

function Remotes.InitServer()
	local folder = getFolder()
	for _, name in ipairs(REMOTE_NAMES) do
		local ev = folder:FindFirstChild(name)
		if not ev then
			local created = Instance.new("RemoteEvent")
			created.Name = name
			created.Parent = folder
			cache[name] = created
		else
			cache[name] = ev :: RemoteEvent
		end
	end
end

function Remotes.Get(name: string): RemoteEvent
	if cache[name] then
		return cache[name]
	end
	local folder = getFolder()
	if RunService:IsServer() then
		local ev = folder:FindFirstChild(name)
		if not ev then
			local created = Instance.new("RemoteEvent")
			created.Name = name
			created.Parent = folder
			cache[name] = created
			return created
		end
		cache[name] = ev :: RemoteEvent
		return cache[name]
	else
		local ev = folder:WaitForChild(name) :: RemoteEvent
		cache[name] = ev
		return ev
	end
end

return Remotes
