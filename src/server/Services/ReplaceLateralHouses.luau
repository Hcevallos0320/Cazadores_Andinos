--!strict
-- ReplaceLateralHouses.luau — Reemplaza las fachadas laterales viejas de bloques a izquierda y derecha
-- de la Plaza de la Basílica por filas modulares A - B - A - B de ColonialHouse_A y ColonialHouse_B.
-- NO toca la Basílica, las 3 tiendas, la fuente ni los vendedores.
--
-- Ejecutar en Barra de Comandos (Modo Edición):
--   require(game.ServerScriptService.Server.Services.ReplaceLateralHouses:Clone()).Run()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ReplaceLateralHouses = {}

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

local function isProtected(inst: Instance): boolean
	local cur: Instance? = inst
	while cur and cur ~= Workspace do
		local n = cur.Name
		if
			n == "StaticWorld"
			or n == "01_Basilica"
			or n == "Shop_Weapons"
			or n == "Shop_Armor"
			or n == "Shop_Potions"
			or n == "Vendors"
			or n == "Enemies"
			or n == "StarterPlaza"
			or n == "BackgroundScenery"
			or string.find(n, "Lantern", 1, true)
			or string.find(n, "Farol", 1, true)
			or string.find(string.lower(n), "fuente", 1, true)
		then
			return true
		end
		cur = cur.Parent
	end
	return false
end

local function removeLegacyLateralHouses(): number
	local removed = 0
	local toDelete: { BasePart } = {}

	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:IsA("BasePart") and not desc:IsA("Terrain") and not desc:IsA("SpawnLocation") and not isProtected(desc) then
			local pos = desc.Position
			local sz = desc.Size
			local lower = string.lower(desc.Name)
			local isFloor = string.find(lower, "suelo", 1, true)
				or string.find(lower, "pavimento", 1, true)
				or string.find(lower, "piso", 1, true)
				or string.find(lower, "adoquin", 1, true)
				or (pos.Y <= 1.0 and sz.Y <= 2.5)

			-- Fachadas laterales viejas de la Plaza de la Basílica: |X| >= 58, Z ∈ [-82, +74], Y > 1.2
			if not isFloor and math.abs(pos.X) >= 58.0 and pos.Z >= -82.0 and pos.Z <= 74.0 and pos.Y > 1.2 then
				table.insert(toDelete, desc)
			end
		end
	end

	for _, p in ipairs(toDelete) do
		if p.Parent then
			p:Destroy()
			removed += 1
		end
	end
	return removed
end

local function findTemplate(name: string): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local buildings = assets and assets:FindFirstChild("Buildings")
	local found = (buildings and buildings:FindFirstChild(name)) or Workspace:FindFirstChild(name)
	if found and found:IsA("Model") then
		-- Si estaba suelta en Workspace, moverla a ReplicatedStorage.Assets.Buildings para mantener limpio el mapa
		if found:IsDescendantOf(Workspace) then
			local aFolder = getOrCreateFolder(ReplicatedStorage, "Assets")
			local bFolder = getOrCreateFolder(aFolder, "Buildings")
			found.Parent = bFolder
		end
		return found
	end
	return nil
end

function ReplaceLateralHouses.Run()
	local houseA = findTemplate("ColonialHouse_A")
	local houseB = findTemplate("ColonialHouse_B")
	if not houseA or not houseB then
		warn("[ReplaceLateralHouses] Faltan ColonialHouse_A y/o ColonialHouse_B en ReplicatedStorage.Assets.Buildings (o Workspace). Impórtalas primero.")
		return
	end

	local removed = removeLegacyLateralHouses()

	local staticWorld = getOrCreateFolder(Workspace, "StaticWorld")
	local oldRow = staticWorld:FindFirstChild("LateralHouses")
	if oldRow then
		oldRow:Destroy()
	end
	local container = Instance.new("Model")
	container.Name = "LateralHouses"
	container.Parent = staticWorld

	-- Ancho modular exacto: 12.0 m * 3.5714 = 42.86 studs -> 4 módulos (A-B-A-B) cubren 171.4 studs por costado
	local TARGET_MOD_WIDTH = 42.86
	local TARGET_HEIGHT = 37.5
	local zStart = -66.0 -- De Norte (-66) a Sur (+62.6) a lo largo de la Plaza de la Basílica
	local pattern = { houseA, houseB, houseA, houseB }

	local placed = 0
	for _, side in ipairs({ -1, 1 }) do
		-- Costado Oeste en X = -84 mirando al Este (+X); Costado Este en X = +84 mirando al Oeste (-X)
		-- En Blender frente = -Y -> en glTF/Roblox frente = +Z:
		--   Rotar +90° en Y -> frente apunta a +X (costado Oeste mirando al centro)
		--   Rotar -90° en Y -> frente apunta a -X (costado Este mirando al centro)
		local yaw = if side < 0 then math.rad(90) else math.rad(-90)
		local rowX = side * 86.0

		for idx, template in ipairs(pattern) do
			local clone = template:Clone()
			clone.Name = string.format("%s_%s_%d", template.Name, side < 0 and "West" or "East", idx)
			clone.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
			clone.Parent = container

			for _, d in ipairs(clone:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = true
					d.CanCollide = true
				end
			end

			-- Auto-escalar a tamaño modular exacto (42.86 studs de ancho) si llegó en metros (12 studs)
			local _, rawSz = clone:GetBoundingBox()
			if rawSz.Y > 1.0 and rawSz.Y < 20.0 then
				clone:ScaleTo(TARGET_HEIGHT / rawSz.Y)
			end

			local zCenter = zStart + (idx - 1) * TARGET_MOD_WIDTH
			clone:PivotTo(CFrame.new(rowX, 0, zCenter) * CFrame.Angles(0, yaw, 0))

			-- Apoyar base exacta en Y = 0.0 con GetBoundingBox()
			local bCF, bSz = clone:GetBoundingBox()
			local minY = bCF.Position.Y - bSz.Y * 0.5
			clone:PivotTo(clone:GetPivot() + Vector3.new(rowX - bCF.Position.X, 0.0 - minY, zCenter - bCF.Position.Z))
			placed += 1
		end
	end

	print(string.format("[ReplaceLateralHouses] Completado: %d piezas viejas eliminadas | %d casas coloniales (A-B-A-B por lado) colocadas en Workspace.StaticWorld.LateralHouses.", removed, placed))
end

return ReplaceLateralHouses
