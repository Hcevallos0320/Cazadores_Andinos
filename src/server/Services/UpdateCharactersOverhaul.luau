--!strict
-- UpdateCharactersOverhaul.luau — Reemplaza limpiamente los 3 Vendedores viejos en Workspace.Vendors
-- (conservando sus posiciones exactas en las tiendas) y registra 01_Demon_Penitent, 02_Demon_Catacombs
-- y 01_Demon_Greatsword en ReplicatedStorage.Assets sin romper tiendas ni spawns.
--
-- Ejecutar en Command Bar (Modo Edición):
--   require(game.ServerScriptService.Server.Services.UpdateCharactersOverhaul:Clone()).Run()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local UpdateCharactersOverhaul = {}

local function getOrCreateFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function registerAssetFromWorkspace(assetName: string, targetFolder: Folder): boolean
	local found = Workspace:FindFirstChild(assetName)
	if not found then
		return false
	end
	local old = targetFolder:FindFirstChild(assetName)
	if old then
		old:Destroy()
	end
	found.Parent = targetFolder
	print(string.format("[UpdateCharactersOverhaul] Registrado %s -> %s", assetName, targetFolder:GetFullName()))
	return true
end

function UpdateCharactersOverhaul.Run()
	local assets = getOrCreateFolder(ReplicatedStorage, "Assets")
	local enemiesFolder = getOrCreateFolder(assets, "Enemies")
	local weaponsFolder = getOrCreateFolder(assets, "Weapons")
	local vendorsFolder = getOrCreateFolder(Workspace, "Vendors")

	-- 1. Registrar nuevos prefabs de Penitentes (Plaza/Basílica + Catacumbas) y Espadón
	registerAssetFromWorkspace("01_Demon_Penitent", enemiesFolder)
	registerAssetFromWorkspace("Demon_Penitent", enemiesFolder)
	registerAssetFromWorkspace("02_Demon_Catacombs", enemiesFolder)
	registerAssetFromWorkspace("01_Demon_Greatsword", weaponsFolder)

	-- 2. Reemplazar los 3 vendedores en Workspace.Vendors conservando su CFrame exacto
	local vendorSpecs = {
		{ Name = "NPC_PotionVendor", VendorType = "Potions" },
		{ Name = "NPC_WeaponVendor", VendorType = "Weapons" },
		{ Name = "NPC_ShieldVendor", VendorType = "Shields" },
	}

	local swapped = 0
	for _, spec in ipairs(vendorSpecs) do
		local fresh = Workspace:FindFirstChild(spec.Name)
		if fresh and fresh:IsA("Model") then
			-- Buscar el vendedor viejo en Workspace.Vendors para heredar su CFrame exacto
			local targetCF: CFrame? = nil
			for _, existing in ipairs(vendorsFolder:GetChildren()) do
				if existing:IsA("Model")
					and (existing.Name == spec.Name or existing:GetAttribute("VendorType") == spec.VendorType)
				then
					targetCF = existing:GetPivot()
					existing:Destroy()
				end
			end

			fresh:SetAttribute("VendorType", spec.VendorType)
			fresh.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
			local _, sz = fresh:GetBoundingBox()
			if sz.Y > 0.5 and sz.Y < 3.5 then
				fresh:ScaleTo(6.1 / sz.Y)
			end
			for _, d in ipairs(fresh:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = true
				end
			end
			if targetCF then
				fresh:PivotTo(targetCF)
			end
			fresh.Parent = vendorsFolder
			swapped += 1
			print(string.format("[UpdateCharactersOverhaul] Vendedor actualizado: %s (VendorType=%s)", spec.Name, spec.VendorType))
		end
	end

	print(string.format("[UpdateCharactersOverhaul] Listo: %d vendedores reemplazados y enemigos registrados en ReplicatedStorage.Assets.", swapped))
end

return UpdateCharactersOverhaul
