-- tools/studio/setup_nine_armors.luau
-- Mueve las 9 armaduras importadas desde Workspace a ReplicatedStorage.Assets.Armors
-- y configura sus sub-mallas emisivas (*_Emissive) en Material.Neon (Regla 8).

local RS = game:GetService("ReplicatedStorage")
local WS = game:GetService("Workspace")

local assets = RS:FindFirstChild("Assets")
if not assets then
	assets = Instance.new("Folder")
	assets.Name = "Assets"
	assets.Parent = RS
end

local armors = assets:FindFirstChild("Armors")
if not armors then
	armors = Instance.new("Folder")
	armors.Name = "Armors"
	armors.Parent = assets
end

local ARMOR_SPECS = {
	{ Name = "Armor_01_RondadorQuito", Glow = Color3.fromRGB(168, 124, 64) },
	{ Name = "Armor_02_GuerreroCaranqui", Glow = Color3.fromRGB(195, 118, 56) },
	{ Name = "Armor_03_TercioReal", Glow = Color3.fromRGB(145, 152, 168) },
	{ Name = "Armor_04_ChamanYachak", Glow = Color3.fromRGB(255, 115, 32) },
	{ Name = "Armor_05_InquisidorVoto", Glow = Color3.fromRGB(190, 48, 62) },
	{ Name = "Armor_06_CaciqueAbismo", Glow = Color3.fromRGB(255, 72, 20) },
	{ Name = "Armor_07_IntiReySol", Glow = Color3.fromRGB(255, 210, 55) },
	{ Name = "Armor_08_ConquistadorReal", Glow = Color3.fromRGB(235, 185, 85) },
	{ Name = "Armor_09_SincretismoDemoniaco", Glow = Color3.fromRGB(255, 48, 22) },
}

local okCount = 0
for _, spec in ipairs(ARMOR_SPECS) do
	local found = WS:FindFirstChild(spec.Name) or armors:FindFirstChild(spec.Name)
	if found then
		for _, old in ipairs(armors:GetChildren()) do
			if old ~= found and old.Name == spec.Name then
				old:Destroy()
			end
		end
		found.Name = spec.Name
		found.Parent = armors
		for _, d in ipairs(found:GetDescendants()) do
			if d:IsA("BasePart") and string.find(d.Name, "Emissive", 1, true) then
				for _, c in ipairs(d:GetChildren()) do
					if c:IsA("SurfaceAppearance") then c:Destroy() end
				end
				if d:IsA("MeshPart") then d.TextureID = "" end
				d.Color = spec.Glow
				d.Material = Enum.Material.Neon
			end
		end
		okCount += 1
		print("[SetupArmors] OK -> ReplicatedStorage.Assets.Armors." .. spec.Name)
	else
		warn("[SetupArmors] Falta importar: " .. spec.Name)
	end
end

print(string.format("=== [SetupArmors] %d/9 armaduras listas en ReplicatedStorage.Assets.Armors ===", okCount))
