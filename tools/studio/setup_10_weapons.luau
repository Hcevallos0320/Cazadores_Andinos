--!strict
-- tools/studio/setup_10_weapons.luau — Script para Command Bar o Roblox Studio MCP
-- Toma los 10 modelos .fbx importados desde assets/exports/weapons/, elimina cualquier SurfaceAppearance/TextureID gris,
-- aplica los colores y materiales reales de WeaponConfig y los organiza en ReplicatedStorage.Assets.Weapons.<WeaponId>.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local WeaponConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeaponConfig"))

local assets = ReplicatedStorage:FindFirstChild("Assets")
if not assets then
	assets = Instance.new("Folder")
	assets.Name = "Assets"
	assets.Parent = ReplicatedStorage
end

local weaponsFolder = assets:FindFirstChild("Weapons")
if not weaponsFolder then
	weaponsFolder = Instance.new("Folder")
	weaponsFolder.Name = "Weapons"
	weaponsFolder.Parent = assets
end

local function styleModel(model: Instance, wDef: WeaponConfig.WeaponDef): number
	local defaultStyle = wDef.PartStyles.Blade or { Color = Color3.fromRGB(205, 210, 220), Material = Enum.Material.Metal }
	local parts: { BasePart } = {}
	if model:IsA("BasePart") then
		table.insert(parts, model)
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end

	for _, p in ipairs(parts) do
		for _, ch in ipairs(p:GetChildren()) do
			if ch:IsA("SurfaceAppearance") then
				ch:Destroy()
			end
		end
		if p:IsA("MeshPart") then
			(p :: MeshPart).TextureID = ""
		end

		local matched: WeaponConfig.PartStyle? = wDef.PartStyles[p.Name]
		if not matched then
			local low = string.lower(p.Name)
			for key, style in pairs(wDef.PartStyles) do
				if string.find(low, string.lower(key), 1, true) then
					matched = style
					break
				end
			end
		end

		local finalStyle = matched or defaultStyle
		p.Color = finalStyle.Color
		p.Material = finalStyle.Material
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.Massless = true
	end
	return #parts
end

local foundCount = 0
for _, wDef in ipairs(WeaponConfig.GetOrderedList()) do
	local candidate: Instance? = Workspace:FindFirstChild(wDef.Id)
		or Workspace:FindFirstChild(wDef.Id .. ".fbx")
		or weaponsFolder:FindFirstChild(wDef.Id)
		or weaponsFolder:FindFirstChild(wDef.Id .. ".fbx")

	if candidate then
		-- Si había una versión vieja en ReplicatedStorage y una nueva en Workspace, reemplazar la vieja
		if candidate.Parent == Workspace then
			local old = weaponsFolder:FindFirstChild(wDef.Id)
			if old and old ~= candidate then
				old:Destroy()
			end
		end
		candidate.Name = wDef.Id
		local partCount = styleModel(candidate, wDef)
		candidate.Parent = weaponsFolder
		foundCount += 1
		print(string.format("[Setup10Weapons] OK %-28s | %d piezas pintadas (Anti-Gris) -> ReplicatedStorage.Assets.Weapons.%s", wDef.Id, partCount, wDef.Id))
	else
		warn(string.format("[Setup10Weapons] FALTA importar assets/exports/weapons/%s.fbx en Studio.", wDef.Id))
	end
end

print(string.format("[Setup10Weapons] Resumen: %d / 10 armas instaladas y configuradas.", foundCount))
