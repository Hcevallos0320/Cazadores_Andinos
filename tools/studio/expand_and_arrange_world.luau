--!strict
-- tools/studio/expand_and_arrange_world.luau
-- Script de Command Bar para Roblox Studio (Modo Edición) que reestructura el mapa en 2 Zonas amplias:
--   ZONA 2 (Z ∈ [-100, +80]): Gran Plaza de la Basílica ampliada (190x165 studs) con muro Sur abierto (56 studs libres)
--   ZONA 1 (Z ∈ [+80, +225]): Paseo Comercial Seguro (180x145 studs) con avenida colonial, farolas, bancas,
--                             SpawnLocation al sur mirando al Norte, las 3 tiendas con puertas mirando a la calle central
--                             y los 3 vendedores detrás de sus mostradores con luz cálida interior.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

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

local function makePart(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material,
	Parent: Instance,
	CanCollide: boolean?,
}): Part
	local p = Instance.new("Part")
	p.Name = props.Name
	p.Size = props.Size
	p.CFrame = props.CFrame
	p.Color = props.Color
	p.Material = props.Material
	p.Anchored = true
	p.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = props.Parent
	return p
end

local function getInstCenter(inst: Instance): Vector3?
	if inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Model") then
		local ok, cf = pcall(function()
			return inst:GetBoundingBox()
		end)
		if ok and cf then
			return cf.Position
		end
	end
	return nil
end

local function shiftInstance(inst: Instance, delta: Vector3)
	if inst:IsA("BasePart") then
		inst.CFrame = inst.CFrame + delta
	elseif inst:IsA("Model") then
		inst:PivotTo(inst:GetPivot() + delta)
	end
end

local staticWorld = getOrCreateFolder(Workspace, "StaticWorld")
local vendorsFolder = getOrCreateFolder(Workspace, "Vendors")

-- =========================================================================
-- 1. ZONA 2 — EXPANDIR LA GRAN PLAZA DE LA BASÍLICA Y ABRIR EL MURO SUR
-- =========================================================================
local world = Workspace:FindFirstChild("World")
local plaza = world and world:FindFirstChild("PlazaColonial")
if plaza then
	-- Solo expandir una vez (idempotente gracias al atributo PlazaExpandedV2)
	local alreadyExpanded = plaza:GetAttribute("PlazaExpandedV2") == true

	for _, child in ipairs(plaza:GetChildren()) do
		local lower = string.lower(child.Name)
		local isProtected = string.find(lower, "fuente", 1, true)
			or string.find(lower, "suelo", 1, true)
			or string.find(lower, "pavimento", 1, true)
			or string.find(lower, "piso", 1, true)
			or string.find(lower, "adoquin", 1, true)
			or string.find(lower, "base", 1, true)
			or child:IsA("SpawnLocation")

		local pos = getInstCenter(child)
		if not isProtected and pos then
			-- Abrir el muro Sur (Z > 50, X ∈ [-36, +36]) para conectar limpiamente con Zona 1
			if pos.Z > 48 and math.abs(pos.X) < 38 then
				child:Destroy()
				continue
			end
			-- Empujar las fachadas laterales hacia afuera (+26 studs cada lado -> patio ~190 studs de ancho)
			if not alreadyExpanded then
				if pos.X < -42 then
					shiftInstance(child, Vector3.new(-26, 0, 0))
				elseif pos.X > 42 then
					shiftInstance(child, Vector3.new(26, 0, 0))
				elseif pos.Z > 48 and math.abs(pos.X) >= 38 then
					shiftInstance(child, Vector3.new(pos.X < 0 and -22 or 22, 0, 12))
				end
			end
		end
	end
	plaza:SetAttribute("PlazaExpandedV2", true)
end

-- Limpiar cualquier extensión anterior para reconstruir limpio sin duplicados
local oldPromenade = staticWorld:FindFirstChild("PaseoComercial")
if oldPromenade then
	oldPromenade:Destroy()
end
local promenade = Instance.new("Model")
promenade.Name = "PaseoComercial"
promenade.Parent = staticWorld

-- Suelo continuo de ampliación de Zona 2 (cubre huecos al empujar fachadas laterales: 220 x 185 studs)
makePart({
	Name = "Zona2_ExtensionSuelo",
	Size = Vector3.new(220, 2, 185),
	CFrame = CFrame.new(0, -1.05, -10),
	Color = Color3.fromRGB(72, 68, 66),
	Material = Enum.Material.Cobblestone,
	Parent = promenade,
})

-- =========================================================================
-- 2. ZONA 1 — PASEO COMERCIAL SEGURO (EXTENSIÓN SUR: 180 x 145 STUDS)
-- =========================================================================
-- Base empedrada principal (Z ∈ [80, 225])
makePart({
	Name = "Zona1_ExplanadaBase",
	Size = Vector3.new(184, 2, 148),
	CFrame = CFrame.new(0, -1.0, 154),
	Color = Color3.fromRGB(68, 64, 62),
	Material = Enum.Material.Cobblestone,
	Parent = promenade,
})

-- Avenida central peatonal hacia la Basílica (52 studs de ancho)
makePart({
	Name = "Zona1_AvenidaCentral",
	Size = Vector3.new(52, 0.2, 146),
	CFrame = CFrame.new(0, 0.02, 154),
	Color = Color3.fromRGB(98, 92, 84),
	Material = Enum.Material.Slate,
	Parent = promenade,
})

-- Aceras elevadas laterales donde descansan las tiendas
for _, side in ipairs({ -1, 1 }) do
	makePart({
		Name = side < 0 and "Zona1_AceraOeste" or "Zona1_AceraEste",
		Size = Vector3.new(64, 0.35, 146),
		CFrame = CFrame.new(side * 58, 0.175, 154),
		Color = Color3.fromRGB(82, 78, 76),
		Material = Enum.Material.Cobblestone,
		Parent = promenade,
	})
	-- Bordillo de piedra
	makePart({
		Name = "Bordillo",
		Size = Vector3.new(1.6, 0.45, 146),
		CFrame = CFrame.new(side * 26.8, 0.225, 154),
		Color = Color3.fromRGB(115, 110, 104),
		Material = Enum.Material.Sandstone,
		Parent = promenade,
	})
end

-- Pilares monumentales del Arco Abierto entre Zona 1 (Segura) y Zona 2 (Combate) — 48 studs libres en el centro
for _, side in ipairs({ -1, 1 }) do
	makePart({
		Name = "ArcoEntrada_Pilar",
		Size = Vector3.new(6, 22, 6),
		CFrame = CFrame.new(side * 27, 11, 80),
		Color = Color3.fromRGB(122, 116, 108),
		Material = Enum.Material.Sandstone,
		Parent = promenade,
	})
	makePart({
		Name = "ArcoEntrada_Capitel",
		Size = Vector3.new(7.5, 2, 7.5),
		CFrame = CFrame.new(side * 27, 22.5, 80),
		Color = Color3.fromRGB(146, 138, 124),
		Material = Enum.Material.Sandstone,
		Parent = promenade,
	})
end

-- Bancas coloniales y faroles a lo largo del Paseo Comercial
local lanternTemplate = ReplicatedStorage:FindFirstChild("Assets")
	and ReplicatedStorage.Assets:FindFirstChild("Props")
	and ReplicatedStorage.Assets.Props:FindFirstChild("ColonialLantern")

for _, zPos in ipairs({ 102, 154, 200 }) do
	for _, side in ipairs({ -1, 1 }) do
		-- Farol colonial
		if lanternTemplate and lanternTemplate:IsA("Model") then
			local lClone = lanternTemplate:Clone()
			lClone.Name = "PaseoLantern"
			lClone.Parent = promenade
			local _, lSz = lClone:GetBoundingBox()
			if lSz.Y > 0.5 and lSz.Y < 9.0 then
				lClone:ScaleTo(15.0 / lSz.Y)
			end
			lClone:PivotTo(CFrame.new(side * 24.5, 0, zPos))
			local lCF, lNewSz = lClone:GetBoundingBox()
			lClone:PivotTo(lClone:GetPivot() + Vector3.new(0, 0.35 - (lCF.Position.Y - lNewSz.Y * 0.5), 0))
			for _, d in ipairs(lClone:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = true
				end
			end
			local glass = lClone:FindFirstChild("Lantern_Glass", true)
			local host = (glass and glass:IsA("BasePart") and glass)
				or (glass and glass:FindFirstChildWhichIsA("BasePart", true))
				or lClone:FindFirstChildWhichIsA("BasePart", true)
			if host then
				local pl = Instance.new("PointLight")
				pl.Color = Color3.fromRGB(255, 200, 138)
				pl.Brightness = 1.25
				pl.Range = 42
				pl.Shadows = false
				pl.Parent = host
			end
		end

		-- Banca de madera junto a la acera
		makePart({
			Name = "PaseoBanca",
			Size = Vector3.new(2.2, 1.4, 7.5),
			CFrame = CFrame.new(side * 28.8, 1.05, zPos + 8),
			Color = Color3.fromRGB(84, 52, 34),
			Material = Enum.Material.WoodPlanks,
			Parent = promenade,
		})
	end
end

-- Mover SpawnLocation al inicio Sur del Paseo Comercial mirando al Norte (-Z, hacia las tiendas y la Basílica)
local spawnLoc = Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
if not spawnLoc then
	spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "SpawnLocation"
	spawnLoc.Size = Vector3.new(10, 1, 10)
	spawnLoc.Transparency = 1
	spawnLoc.CanCollide = false
	spawnLoc.Anchored = true
	spawnLoc.Parent = Workspace
end
spawnLoc.CFrame = CFrame.new(0, 0.6, 210) * CFrame.Angles(0, 0, 0) -- LookVector = (0, 0, -1) hacia el Norte

-- =========================================================================
-- 3. ACOMODAR Y ROTAR CORRECTAMENTE LAS 3 TIENDAS Y SUS 3 VENDEDORES
-- =========================================================================
local shopLayout = {
	{
		Shop = "Shop_Weapons",
		Vendor = "NPC_WeaponVendor",
		VendorType = "Weapons",
		Pos = Vector3.new(-54, 0.35, 130),
		DesiredFrontDir = Vector3.new(1, 0, 0), -- Puerta mirando hacia el Este (+X, calle central)
	},
	{
		Shop = "Shop_Armor",
		Vendor = "NPC_ShieldVendor",
		VendorType = "Shields",
		Pos = Vector3.new(54, 0.35, 130),
		DesiredFrontDir = Vector3.new(-1, 0, 0), -- Puerta mirando hacia el Oeste (-X, calle central)
	},
	{
		Shop = "Shop_Potions",
		Vendor = "NPC_PotionVendor",
		VendorType = "Potions",
		Pos = Vector3.new(-54, 0.35, 180),
		DesiredFrontDir = Vector3.new(1, 0, 0), -- Puerta mirando hacia el Este (+X, calle central)
	},
}

local function orientModelToDesiredFront(model: Model, frontPartName: string, backPartName: string, desiredDir: Vector3)
	local frontInst = model:FindFirstChild(frontPartName, true)
	local backInst = model:FindFirstChild(backPartName, true)
	local fPos = frontInst and getInstCenter(frontInst)
	local bPos = backInst and getInstCenter(backInst)
	if not fPos or not bPos then
		return
	end
	local curDir = Vector3.new(fPos.X - bPos.X, 0, fPos.Z - bPos.Z)
	if curDir.Magnitude < 0.01 then
		return
	end
	curDir = curDir.Unit
	local targetDir = Vector3.new(desiredDir.X, 0, desiredDir.Z).Unit

	-- Ángulo exacto en Y para alinear curDir -> targetDir
	local curAng = math.atan2(curDir.X, curDir.Z)
	local tgtAng = math.atan2(targetDir.X, targetDir.Z)
	local deltaYaw = tgtAng - curAng

	local cf = model:GetBoundingBox()
	local piv = model:GetPivot()
	local rotCF = CFrame.new(cf.Position) * CFrame.Angles(0, deltaYaw, 0) * CFrame.new(-cf.Position)
	model:PivotTo(rotCF * piv)
end

for _, cfg in ipairs(shopLayout) do
	local shop = Workspace:FindFirstChild(cfg.Shop, true)
	if shop and shop:IsA("Model") then
		shop.Parent = staticWorld
		shop.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		for _, d in ipairs(shop:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = true
			end
		end

		-- Escala real Roblox (1 m = 3.57 studs -> altura total ~24.2 studs)
		local _, rawSz = shop:GetBoundingBox()
		if rawSz.Y > 1.0 and rawSz.Y < 14.0 then
			shop:ScaleTo(24.2 / rawSz.Y)
		end

		-- Mover al lote en Zona 1 y orientar MATEMÁTICAMENTE la puerta abierta hacia la calle central
		shop:PivotTo(CFrame.new(cfg.Pos))
		orientModelToDesiredFront(shop, "Shop_Wall_Front_Top", "Shop_Wall_Back", cfg.DesiredFrontDir)

		local sCF, sSz = shop:GetBoundingBox()
		local minY = sCF.Position.Y - sSz.Y * 0.5
		shop:PivotTo(shop:GetPivot() + Vector3.new(cfg.Pos.X - sCF.Position.X, cfg.Pos.Y - minY, cfg.Pos.Z - sCF.Position.Z))

		-- Luz cálida interior en el techo de la tienda
		local roofPart = shop:FindFirstChild("Shop_Roof", true)
		local lightHost = (roofPart and roofPart:IsA("BasePart") and roofPart)
			or (roofPart and roofPart:FindFirstChildWhichIsA("BasePart", true))
			or shop:FindFirstChildWhichIsA("BasePart", true)
		if lightHost then
			local oldL = lightHost:FindFirstChild("ShopInteriorWarmLight")
			if oldL then
				oldL:Destroy()
			end
			local pl = Instance.new("PointLight")
			pl.Name = "ShopInteriorWarmLight"
			pl.Color = Color3.fromRGB(255, 212, 148)
			pl.Brightness = 1.65
			pl.Range = 38
			pl.Shadows = false
			pl.Parent = lightHost
		end

		-- Posicionar al vendedor detrás del mostrador (Shop_Counter) mirando hacia la puerta abierta
		local vendor = Workspace:FindFirstChild(cfg.Vendor, true)
		if vendor and vendor:IsA("Model") then
			vendor.Parent = vendorsFolder
			vendor:SetAttribute("VendorType", cfg.VendorType)
			vendor.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
			for _, d in ipairs(vendor:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = true
					d.CanCollide = false
				end
			end

			local _, vRawSz = vendor:GetBoundingBox()
			if vRawSz.Y > 0.5 and vRawSz.Y < 3.5 then
				vendor:ScaleTo(6.1 / vRawSz.Y)
			end

			local floorY = cfg.Pos.Y + 0.50
			local floorObj = shop:FindFirstChild("Shop_Floor", true)
			if floorObj and floorObj:IsA("BasePart") then
				floorY = floorObj.Position.Y + floorObj.Size.Y * 0.5
			elseif floorObj and floorObj:IsA("Model") then
				local fCF, fSz = floorObj:GetBoundingBox()
				floorY = fCF.Position.Y + fSz.Y * 0.5
			end

			local counterInst = shop:FindFirstChild("Shop_Counter", true)
			local counterCenter = counterInst and getInstCenter(counterInst) or cfg.Pos
			-- Detrás del mostrador = opuesto a DesiredFrontDir
			local behindCounter = Vector3.new(
				counterCenter.X - cfg.DesiredFrontDir.X * 4.4,
				floorY,
				counterCenter.Z - cfg.DesiredFrontDir.Z * 4.4
			)
			-- En Blender el frente del NPC es -Y -> glTF/Roblox +Z, así que lookAt mirando en dirección opuesta o alineado a DesiredFrontDir
			vendor:PivotTo(CFrame.lookAt(behindCounter, behindCounter - cfg.DesiredFrontDir))
			local vCF, vSz = vendor:GetBoundingBox()
			vendor:PivotTo(vendor:GetPivot() + Vector3.new(0, floorY - (vCF.Position.Y - vSz.Y * 0.5), 0))
		end

		-- Verificación de orientación para el Output
		local fInst = shop:FindFirstChild("Shop_Wall_Front_Top", true)
		local bInst = shop:FindFirstChild("Shop_Wall_Back", true)
		local fp = fInst and getInstCenter(fInst)
		local bp = bInst and getInstCenter(bInst)
		local finalDot = (fp and bp) and Vector3.new(fp.X - bp.X, 0, fp.Z - bp.Z).Unit:Dot(cfg.DesiredFrontDir.Unit) or 0
		print(string.format("[ExpandWorld] %s ubicada en (%.0f, %.0f) | Puerta hacia calle (dot=%.2f) | Vendedor: %s", cfg.Shop, cfg.Pos.X, cfg.Pos.Z, finalDot, cfg.Vendor))
	end
end

-- Re-alinear Basílica y eliminar montaña trasera usando GameLoop
local ok, G = pcall(function()
	return require(game.ServerScriptService.Server.GameLoop:Clone())
end)
if ok and G then
	G.ProtectStaticWorld()
	G.RemoveRearMountainBackdrop()
end

print("=== [ExpandWorld] Rediseño de 2 Zonas completado: Zona 1 (Paseo Comercial) + Zona 2 (Gran Plaza) ===")
