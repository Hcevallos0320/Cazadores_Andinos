--!strict
-- ChestVisualClient.client.luau — Actualiza visualmente cada Cofre Diario (24h) SOLO para el jugador local
-- (cerrado + brillo dorado si disponible; tapa abierta + apagado + contador HH:MM:SS si ya lo reclamó hoy)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local lidClosedCFs: { [Model]: CFrame } = {}
local chestRemSec: { [string]: number } = {}
local chestById: { [string]: Model } = {}

local function formatHMS(sec: number): string
	local s = math.max(0, math.floor(sec))
	local h = math.floor(s / 3600)
	local m = math.floor((s % 3600) / 60)
	local r = s % 60
	return string.format("%02d:%02d:%02d", h, m, r)
end

local function scanChests()
	for _, d in ipairs(Workspace:GetDescendants()) do
		if d:IsA("Model") and type(d:GetAttribute("ChestId")) == "string" and d:GetAttribute("ChestId") ~= "" then
			local cid = tostring(d:GetAttribute("ChestId"))
			chestById[cid] = d
			local lid = d:FindFirstChild("ChestLid") :: BasePart?
			if lid and not lidClosedCFs[d] then
				lidClosedCFs[d] = lid.CFrame
			end
		end
	end
end

local function applyChestVisual(cid: string, rem: number)
	local model = chestById[cid]
	if not model or not model.Parent then
		return
	end
	local lid = model:FindFirstChild("ChestLid") :: BasePart?
	local body = (model:FindFirstChild("ChestBody") or model.PrimaryPart) :: BasePart?
	local prompt = model:FindFirstChild("DailyChestPrompt", true) :: ProximityPrompt?

	if body then
		local glow = body:FindFirstChild("ChestAvailGlow") :: PointLight?
		if not glow then
			local pl = Instance.new("PointLight")
			pl.Name = "ChestAvailGlow"
			pl.Color = Color3.fromRGB(255, 208, 76)
			pl.Range = 10
			pl.Parent = body
			glow = pl
		end
		if glow then
			glow.Brightness = if rem <= 0 then 1.8 else 0
		end
	end

	if lid and lidClosedCFs[model] then
		if rem <= 0 then
			lid.CFrame = lidClosedCFs[model]
		else
			lid.CFrame = lidClosedCFs[model] * CFrame.new(0, 0.45, -0.55) * CFrame.Angles(math.rad(-55), 0, 0)
		end
	end

	if prompt then
		if rem <= 0 then
			prompt.ActionText = "Abrir Cofre (+5 Monedas)"
		else
			prompt.ActionText = "Disponible en " .. formatHMS(rem)
		end
	end
end

Remotes.Get("ChestStateSync").OnClientEvent:Connect(function(stateMap: any)
	if type(stateMap) ~= "table" then
		return
	end
	scanChests()
	for cid, rem in pairs(stateMap) do
		if type(cid) == "string" and type(rem) == "number" then
			chestRemSec[cid] = rem
			applyChestVisual(cid, rem)
		end
	end
end)

task.spawn(function()
	while true do
		task.wait(1)
		for cid, rem in pairs(chestRemSec) do
			if rem > 0 then
				local nextRem = math.max(0, rem - 1)
				chestRemSec[cid] = nextRem
				applyChestVisual(cid, nextRem)
			end
		end
	end
end)
