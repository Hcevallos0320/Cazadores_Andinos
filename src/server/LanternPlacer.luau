--!strict
-- LanternPlacer.luau — Elimina farolas viejas de bloques y coloca ColonialLantern de Blender sobre el pavimento

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local LanternPlacer = {}

-- Limpia definitivamente cualquier farol viejo de bloques en Workspace.World (sin tocar StaticWorld)
local function removeLegacyBlockLanterns()
	local world = Workspace:FindFirstChild("World")
	if not world then
		return
	end

	local removed = 0
	for _, desc in ipairs(world:GetDescendants()) do
		if desc.Parent and (desc.Name == "Faroles_Controlados" or string.match(desc.Name, "^Farol_%d+") or desc.Name == "FarolColonial") then
			desc:Destroy()
			removed += 1
		end
	end
	if removed > 0 then
		print(string.format("[LanternPlacer] %d farolas/grupos viejos de bloques eliminados.", removed))
	end
end

local function raycastPavementY(x: number, z: number, excludeList: { Instance }): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excludeList

	local res = Workspace:Raycast(Vector3.new(x, 80, z), Vector3.new(0, -160, 0), params)
	if res then
		return res.Position.Y
	end
	return nil
end

local function resolveBasePart(inst: Instance?): BasePart?
	if not inst then
		return nil
	end
	if inst:IsA("BasePart") then
		return inst
	end
	return inst:FindFirstChildWhichIsA("BasePart", true)
end

local function styleLanternParts(clone: Instance)
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("BasePart") then
			-- Eliminar SurfaceAppearance blanco/vacío para que se vea el color y material real
			for _, child in ipairs(d:GetChildren()) do
				if child:IsA("SurfaceAppearance") then
					child:Destroy()
				end
			end
			local n = string.lower(d.Name)
			local pn = d.Parent and string.lower(d.Parent.Name) or ""
			if string.find(n, "glass", 1, true) or string.find(pn, "glass", 1, true) or string.find(n, "vidrio", 1, true) then
				d.Color = Color3.fromRGB(255, 200, 115)
				d.Material = Enum.Material.Neon
			elseif string.find(n, "stone", 1, true) or string.find(pn, "stone", 1, true) or string.find(n, "base", 1, true) then
				d.Color = Color3.fromRGB(68, 66, 72)
				d.Material = Enum.Material.Slate
			else
				d.Color = Color3.fromRGB(32, 34, 38)
				d.Material = Enum.Material.Metal
			end
		end
	end
end

local function anchorAllParts(inst: Instance)
	if inst:IsA("BasePart") then
		inst.Anchored = true
		inst.CanCollide = true
	end
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = not (string.find(d.Name, "Glass", 1, true) ~= nil)
		end
	end
end

function LanternPlacer.PlacePlazaLanterns()
	-- 1. Eliminar siempre las farolas viejas antes de hacer raycast (evita apilamientos)
	removeLegacyBlockLanterns()

	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local props = assets and assets:FindFirstChild("Props")
	local template = props and props:FindFirstChild("ColonialLantern")
	if not template then
		warn("[LanternPlacer] Falta ReplicatedStorage.Assets.Props.ColonialLantern. Importa ColonialLantern.glb y colócalo ahí.")
		return
	end

	local world = Workspace:FindFirstChild("World")
	if not world then
		local f = Instance.new("Folder")
		f.Name = "World"
		f.Parent = Workspace
		world = f
	end

	local oldContainer = world:FindFirstChild("Faroles_Blender")
	if oldContainer then
		oldContainer:Destroy()
	end
	local container = Instance.new("Folder")
	container.Name = "Faroles_Blender"
	container.Parent = world

	local exclude: { Instance } = { container }
	local enemies = Workspace:FindFirstChild("Enemies")
	if enemies then
		table.insert(exclude, enemies)
	end
	local staticWorld = Workspace:FindFirstChild("StaticWorld")
	if staticWorld then
		table.insert(exclude, staticWorld)
	end

	local placed = 0
	for idx, spot in ipairs(Config.World.LanternSpots) do
		local hitY = raycastPavementY(spot.Pos.X, spot.Pos.Z, exclude)
		local groundY = hitY or 0.0

		local clone = template:Clone()
		clone.Name = "ColonialLantern_" .. idx
		anchorAllParts(clone)
		styleLanternParts(clone)
		clone.Parent = container

		-- Auto-escalar a 15 studs de altura si Roblox importó 1m = 1 stud (~4.2 studs)
		if clone:IsA("Model") then
			local _, rawSize = clone:GetBoundingBox()
			if rawSize.Y > 0.1 and rawSize.Y < 9.0 then
				clone:ScaleTo(15.0 / rawSize.Y)
			end
		elseif clone:IsA("BasePart") and clone.Size.Y > 0.1 and clone.Size.Y < 9.0 then
			local factor = 15.0 / clone.Size.Y
			clone.Size = clone.Size * factor
		end

		-- Apoyar la base exactamente sobre el pavimento (Y = groundY)
		local targetCF = CFrame.new(spot.Pos.X, groundY, spot.Pos.Z) * CFrame.Angles(0, math.rad(spot.YawDeg), 0)
		if clone:IsA("Model") then
			clone:PivotTo(targetCF)
			local bCF, bSize = clone:GetBoundingBox()
			local minY = bCF.Position.Y - (bSize.Y * 0.5)
			clone:PivotTo(clone:GetPivot() + Vector3.new(0, groundY - minY, 0))
		elseif clone:IsA("BasePart") then
			clone.CFrame = CFrame.new(spot.Pos.X, groundY + (clone.Size.Y * 0.5), spot.Pos.Z)
				* CFrame.Angles(0, math.rad(spot.YawDeg), 0)
		end

		-- Agregar PointLight cálida dentro de Lantern_Glass (resolviendo si es Model o BasePart)
		local lightHost = resolveBasePart(clone:FindFirstChild("Lantern_Glass", true))
			or resolveBasePart(clone)

		if lightHost then
			local existingLight = lightHost:FindFirstChildOfClass("PointLight")
			if existingLight then
				existingLight:Destroy()
			end
			local light = Instance.new("PointLight")
			light.Name = "LanternWarmLight"
			light.Color = Color3.fromRGB(255, 190, 105)
			light.Range = 38
			light.Brightness = 2.4
			light.Shadows = false
			light.Parent = lightHost
		end

		placed += 1
	end

	print(string.format("[LanternPlacer] %d faroles ColonialLantern colocados sobre el pavimento con luz cálida.", placed))
end

return LanternPlacer
