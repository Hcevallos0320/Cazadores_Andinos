--!strict
-- StarterPlazaPolish.luau — Pulido de Zona 1 SIN mover ni rotar las 3 tiendas existentes:
--   1. Abre quirúrgicamente el paso central bloqueado hacia la Basílica (48 studs libres) + Gran Arco Colonial Abierto.
--   2. Construye Workspace.StarterPlaza.CampfireArea (Hoguera del Cazador + Árbol Andino + bancas/barriles).
--   3. Construye Workspace.StarterPlaza.PerimeterFence (pretil de piedra + reja de hierro + pilares con bronce + barrera invisible 25 studs).
-- Ejecutar en Barra de Comandos (Modo Edición):
--   require(game.ServerScriptService.Server.Services.StarterPlazaPolish:Clone()).Run()

local Workspace = game:GetService("Workspace")

local StarterPlazaPolish = {}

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
	Shape: Enum.PartType?,
	Transparency: number?,
	CanCollide: boolean?,
}): Part
	local p = Instance.new("Part")
	p.Name = props.Name
	p.Size = props.Size
	p.CFrame = props.CFrame
	p.Color = props.Color
	p.Material = props.Material
	if props.Shape then
		p.Shape = props.Shape
	end
	p.Transparency = props.Transparency or 0
	p.Anchored = true
	p.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = props.Parent
	return p
end

local function isProtectedAncestor(inst: Instance): boolean
	local cur: Instance? = inst
	while cur and cur ~= Workspace do
		local n = cur.Name
		if n == "StaticWorld" or n == "Vendors" or n == "Enemies" or n == "PlazaLanterns" or n == "StarterPlaza" or n == "01_Basilica" then
			return true
		end
		cur = cur.Parent
	end
	return false
end

-- 1. Abrir quirúrgicamente el corredor central (X ∈ [-22, +22], Z ∈ [48, 108], Y > 0.8)
-- Si una pared ancha cruza el corredor, se recorta en 2 mitades (izquierda y derecha) para conservar los costados.
local function carveCentralGateway(): number
	local GAP_HALF_X = 22.0 -- 44 studs completamente despejados
	local MIN_Z = 46.0
	local MAX_Z = 108.0
	local carved = 0

	local candidates: { BasePart } = {}
	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:IsA("BasePart") and not desc:IsA("Terrain") and not desc:IsA("SpawnLocation") and not isProtectedAncestor(desc) then
			local lower = string.lower(desc.Name)
			local isFloor = string.find(lower, "suelo", 1, true)
				or string.find(lower, "pavimento", 1, true)
				or string.find(lower, "piso", 1, true)
				or string.find(lower, "adoquin", 1, true)
				or string.find(lower, "fuente", 1, true)
				or (desc.Position.Y <= 0.6 and desc.Size.Y <= 2.5)
			if not isFloor then
				table.insert(candidates, desc)
			end
		end
	end

	for _, part in ipairs(candidates) do
		if not part.Parent then
			continue
		end
		local pos = part.Position
		local sz = part.Size
		-- AABB aproximada del BasePart
		local minX, maxX = pos.X - sz.X * 0.5, pos.X + sz.X * 0.5
		local minZ, maxZ = pos.Z - sz.Z * 0.5, pos.Z + sz.Z * 0.5
		local maxY = pos.Y + sz.Y * 0.5

		if maxY > 1.2 and maxZ >= MIN_Z and minZ <= MAX_Z and maxX >= -GAP_HALF_X and minX <= GAP_HALF_X then
			-- Si la pieza es muy ancha en X y sobresale por los lados, dividirla en ala izquierda y ala derecha
			local extendsLeft = minX < (-GAP_HALF_X - 2.0)
			local extendsRight = maxX > (GAP_HALF_X + 2.0)
			local isAxisAligned = math.abs(part.CFrame.LookVector.X) < 0.1 or math.abs(part.CFrame.LookVector.Z) < 0.1

			if (extendsLeft or extendsRight) and isAxisAligned and part:IsA("Part") then
				if extendsLeft then
					local leftW = (-GAP_HALF_X) - minX
					local leftPart = part:Clone()
					leftPart.Name = part.Name .. "_AlaIzq"
					leftPart.Size = Vector3.new(leftW, sz.Y, sz.Z)
					leftPart.CFrame = CFrame.new(minX + leftW * 0.5, pos.Y, pos.Z)
					leftPart.Parent = part.Parent
				end
				if extendsRight then
					local rightW = maxX - GAP_HALF_X
					local rightPart = part:Clone()
					rightPart.Name = part.Name .. "_AlaDer"
					rightPart.Size = Vector3.new(rightW, sz.Y, sz.Z)
					rightPart.CFrame = CFrame.new(GAP_HALF_X + rightW * 0.5, pos.Y, pos.Z)
					rightPart.Parent = part.Parent
				end
			end

			part:Destroy()
			carved += 1
		end
	end

	return carved
end

-- Construye el Gran Arco Colonial Abierto (40 studs libres de ancho x 24 studs libres de alto)
local function buildGrandArchway(starterPlaza: Folder)
	-- Limpiar pilares previos simples de PaseoComercial para evitar solapamiento
	local staticWorld = Workspace:FindFirstChild("StaticWorld")
	local paseo = staticWorld and staticWorld:FindFirstChild("PaseoComercial")
	if paseo then
		for _, ch in ipairs(paseo:GetChildren()) do
			if ch.Name == "ArcoEntrada_Pilar" or ch.Name == "ArcoEntrada_Capitel" then
				ch:Destroy()
			end
		end
	end

	local old = starterPlaza:FindFirstChild("GrandArchway")
	if old then
		old:Destroy()
	end
	local arch = Instance.new("Model")
	arch.Name = "GrandArchway"
	arch.Parent = starterPlaza

	local stoneDark = Color3.fromRGB(64, 62, 68)
	local stoneTrim = Color3.fromRGB(118, 112, 104)
	local bronze = Color3.fromRGB(155, 125, 72)
	local zArch = 82.0

	-- Dos pilares laterales de piedra volcánica oscura (X = ±23 -> 40 studs libres entre caras interiores)
	for _, side in ipairs({ -1, 1 }) do
		local px = side * 23.0
		-- Pedestal base
		makePart({ Name = "ArchBase", Size = Vector3.new(8.2, 3.0, 8.2), CFrame = CFrame.new(px, 1.5, zArch), Color = stoneDark, Material = Enum.Material.Cobblestone, Parent = arch })
		-- Fuste principal (hasta Y = 25)
		makePart({ Name = "ArchPillar", Size = Vector3.new(6.0, 22.0, 6.0), CFrame = CFrame.new(px, 14.0, zArch), Color = stoneDark, Material = Enum.Material.Slate, Parent = arch })
		-- Capitel moldurado
		makePart({ Name = "ArchCapital", Size = Vector3.new(8.0, 2.2, 8.0), CFrame = CFrame.new(px, 25.6, zArch), Color = stoneTrim, Material = Enum.Material.Sandstone, Parent = arch })
		-- Remate superior + esfera de bronce
		makePart({ Name = "ArchFinialBase", Size = Vector3.new(5.2, 2.5, 5.2), CFrame = CFrame.new(px, 31.2, zArch), Color = stoneTrim, Material = Enum.Material.Sandstone, Parent = arch })
		makePart({ Name = "ArchBronzeOrb", Size = Vector3.new(2.8, 2.8, 2.8), CFrame = CFrame.new(px, 33.8, zArch), Color = bronze, Material = Enum.Material.Metal, Shape = Enum.PartType.Ball, Parent = arch })

		-- Antorcha / Farol de fuego flanqueando la entrada (lado Sur del pilar)
		local tx = side * 19.2
		local tz = zArch + 4.4
		makePart({ Name = "ArchTorchStand", Size = Vector3.new(1.8, 7.5, 1.8), CFrame = CFrame.new(tx, 3.75, tz), Color = stoneDark, Material = Enum.Material.Cobblestone, Parent = arch })
		makePart({ Name = "ArchTorchBowl", Size = Vector3.new(2.8, 1.0, 2.8), CFrame = CFrame.new(tx, 7.8, tz), Color = Color3.fromRGB(40, 42, 48), Material = Enum.Material.Metal, Parent = arch })
		local ember = makePart({ Name = "ArchTorchFlame", Size = Vector3.new(1.6, 0.8, 1.6), CFrame = CFrame.new(tx, 8.5, tz), Color = Color3.fromRGB(255, 125, 40), Material = Enum.Material.Neon, Parent = arch, CanCollide = false })
		local fire = Instance.new("Fire")
		fire.Color = Color3.fromRGB(255, 145, 45)
		fire.SecondaryColor = Color3.fromRGB(255, 65, 25)
		fire.Size = 3.2
		fire.Heat = 6
		fire.Parent = ember
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 165, 75)
		pl.Brightness = 2.0
		pl.Range = 36
		pl.Shadows = false
		pl.Parent = ember
	end

	-- Dintel / Arco superior despejado en Y = 26.5..30 (25+ studs de altura libre)
	makePart({ Name = "ArchLintelMain", Size = Vector3.new(52.0, 3.2, 5.4), CFrame = CFrame.new(0, 28.0, zArch), Color = stoneDark, Material = Enum.Material.Slate, Parent = arch })
	makePart({ Name = "ArchCornice", Size = Vector3.new(55.0, 1.4, 6.8), CFrame = CFrame.new(0, 30.2, zArch), Color = stoneTrim, Material = Enum.Material.Sandstone, Parent = arch })
	-- Clave central de bronce/piedra
	makePart({ Name = "ArchKeystone", Size = Vector3.new(5.2, 4.8, 6.2), CFrame = CFrame.new(0, 28.4, zArch), Color = stoneTrim, Material = Enum.Material.Sandstone, Parent = arch })
	makePart({ Name = "ArchCrossEmblemV", Size = Vector3.new(0.8, 3.4, 0.5), CFrame = CFrame.new(0, 28.5, zArch + 3.2), Color = bronze, Material = Enum.Material.Metal, Parent = arch })
	makePart({ Name = "ArchCrossEmblemH", Size = Vector3.new(2.2, 0.8, 0.5), CFrame = CFrame.new(0, 29.1, zArch + 3.2), Color = bronze, Material = Enum.Material.Metal, Parent = arch })
end

-- 2. Zona de Hoguera del Cazador + Árbol Andino de Fantasía Oscura (esquina inferior derecha: X = +56, Z = +182)
local function buildCampfireArea(starterPlaza: Folder)
	local old = starterPlaza:FindFirstChild("CampfireArea")
	if old then
		old:Destroy()
	end
	local area = Instance.new("Model")
	area.Name = "CampfireArea"
	area.Parent = starterPlaza

	local cx, cz = 54.0, 180.0
	local floorY = 0.35

	-- Plataforma circular empedrada alrededor de la hoguera
	makePart({
		Name = "CampfirePatio",
		Size = Vector3.new(28, 0.3, 28),
		CFrame = CFrame.new(cx, floorY + 0.05, cz),
		Color = Color3.fromRGB(62, 58, 56),
		Material = Enum.Material.Slate,
		Parent = area,
	})

	-- Círculo de 12 piedras volcánicas oscuras
	local stoneCount = 12
	for i = 1, stoneCount do
		local ang = (i / stoneCount) * math.pi * 2
		local sx = cx + math.cos(ang) * 4.2
		local sz = cz + math.sin(ang) * 4.2
		makePart({
			Name = "FireStone_" .. i,
			Size = Vector3.new(1.8, 1.3 + (i % 2) * 0.3, 1.6),
			CFrame = CFrame.new(sx, floorY + 0.7, sz) * CFrame.Angles(0, -ang, 0),
			Color = Color3.fromRGB(54, 52, 58),
			Material = Enum.Material.Rock,
			Parent = area,
		})
	end

	-- Lecho de brasas + troncos carbonizados cruzados
	local embers = makePart({
		Name = "CampfireEmbers",
		Size = Vector3.new(5.2, 0.6, 5.2),
		CFrame = CFrame.new(cx, floorY + 0.4, cz),
		Color = Color3.fromRGB(255, 95, 30),
		Material = Enum.Material.Neon,
		Shape = Enum.PartType.Cylinder,
		Parent = area,
		CanCollide = false,
	})
	embers.CFrame = CFrame.new(cx, floorY + 0.35, cz) * CFrame.Angles(0, 0, math.rad(90))

	for i = 1, 4 do
		local ang = math.rad(i * 45)
		makePart({
			Name = "CharredLog_" .. i,
			Size = Vector3.new(1.0, 5.4, 1.0),
			CFrame = CFrame.new(cx, floorY + 0.9, cz) * CFrame.Angles(math.rad(72), ang, 0),
			Color = Color3.fromRGB(36, 26, 22),
			Material = Enum.Material.Wood,
			Parent = area,
		})
	end

	-- Espada vieja clavada en el centro (guiño RPG clásico)
	local swordCF = CFrame.new(cx, floorY + 2.8, cz) * CFrame.Angles(math.rad(10), math.rad(25), math.rad(-8))
	makePart({ Name = "BonfireSword_Blade", Size = Vector3.new(0.28, 4.2, 0.55), CFrame = swordCF, Color = Color3.fromRGB(115, 118, 126), Material = Enum.Material.Metal, Parent = area })
	makePart({ Name = "BonfireSword_Guard", Size = Vector3.new(0.42, 0.35, 2.2), CFrame = swordCF * CFrame.new(0, 2.0, 0), Color = Color3.fromRGB(155, 125, 72), Material = Enum.Material.Metal, Parent = area })
	makePart({ Name = "BonfireSword_Hilt", Size = Vector3.new(0.32, 1.35, 0.38), CFrame = swordCF * CFrame.new(0, 2.8, 0), Color = Color3.fromRGB(58, 36, 26), Material = Enum.Material.Leather, Parent = area })

	-- Fuego + chispas ascendentes + PointLight naranja cálida (Range=32, Brightness=2.2)
	local fireAnchor = makePart({
		Name = "CampfireLightCore",
		Size = Vector3.new(1, 1, 1),
		CFrame = CFrame.new(cx, floorY + 1.8, cz),
		Color = Color3.fromRGB(255, 145, 55),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 1,
		CanCollide = false,
		Parent = area,
	})
	local fire = Instance.new("Fire")
	fire.Color = Color3.fromRGB(255, 145, 55)
	fire.SecondaryColor = Color3.fromRGB(235, 55, 20)
	fire.Size = 6.5
	fire.Heat = 9
	fire.Parent = fireAnchor

	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "CampfireSparks"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 225, 110), Color3.fromRGB(255, 75, 25))
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	sparks.Lifetime = NumberRange.new(1.2, 2.4)
	sparks.Rate = 18
	sparks.Speed = NumberRange.new(3, 7)
	sparks.SpreadAngle = Vector2.new(25, 25)
	sparks.LightEmission = 1
	sparks.Parent = fireAnchor

	local pl = Instance.new("PointLight")
	pl.Color = Color3.fromRGB(255, 145, 55)
	pl.Brightness = 2.2
	pl.Range = 32
	pl.Shadows = true
	pl.Parent = fireAnchor

	-- Árbol Andino de Fantasía Oscura a un costado (X = +72, Z = +194, sin tapar Shop_Armor)
	local tx, tz = 72.0, 194.0
	local bark = Color3.fromRGB(48, 34, 28)
	local leafDark = Color3.fromRGB(28, 56, 40)
	local leafMid = Color3.fromRGB(38, 72, 48)
	-- Tronco grueso retorcido + raíces
	makePart({ Name = "TreeRootBase", Size = Vector3.new(6.0, 3.0, 6.0), CFrame = CFrame.new(tx, floorY + 1.4, tz) * CFrame.Angles(0, math.rad(20), 0), Color = bark, Material = Enum.Material.Wood, Parent = area })
	makePart({ Name = "TreeTrunkLow", Size = Vector3.new(4.0, 10.0, 4.0), CFrame = CFrame.new(tx, floorY + 6.5, tz) * CFrame.Angles(math.rad(6), 0, math.rad(-5)), Color = bark, Material = Enum.Material.Wood, Parent = area })
	makePart({ Name = "TreeTrunkHigh", Size = Vector3.new(3.0, 9.0, 3.0), CFrame = CFrame.new(tx - 0.8, floorY + 14.5, tz - 0.5) * CFrame.Angles(math.rad(-7), math.rad(15), math.rad(8)), Color = bark, Material = Enum.Material.Wood, Parent = area })
	-- Ramas principales
	for _, bSpec in ipairs({
		{ Off = Vector3.new(-4.5, 17.5, -2.5), Rot = Vector3.new(0.2, 0, 0.75) },
		{ Off = Vector3.new(4.2, 18.0, 2.0), Rot = Vector3.new(-0.2, 0, -0.7) },
		{ Off = Vector3.new(-1.0, 18.5, 4.5), Rot = Vector3.new(0.65, 0, 0.1) },
	}) do
		makePart({
			Name = "TreeBranch",
			Size = Vector3.new(1.8, 9.0, 1.8),
			CFrame = CFrame.new(tx + bSpec.Off.X, floorY + bSpec.Off.Y, tz + bSpec.Off.Z) * CFrame.Angles(bSpec.Rot.X, bSpec.Rot.Y, bSpec.Rot.Z),
			Color = bark,
			Material = Enum.Material.Wood,
			Parent = area,
		})
	end
	-- Copa frondosa verde-bosque oscuro en capas orgánicas
	for idx, cSpec in ipairs({
		{ Off = Vector3.new(0, 24.5, 0), Sz = Vector3.new(17, 9, 17), Col = leafDark },
		{ Off = Vector3.new(-7.5, 20.5, -4.0), Sz = Vector3.new(12, 7.5, 12), Col = leafMid },
		{ Off = Vector3.new(6.8, 21.0, 3.5), Sz = Vector3.new(12, 7.5, 12), Col = leafDark },
		{ Off = Vector3.new(-2.0, 21.5, 6.8), Sz = Vector3.new(11, 7.0, 11), Col = leafMid },
		{ Off = Vector3.new(3.5, 22.0, -5.8), Sz = Vector3.new(11, 6.5, 11), Col = leafDark },
	}) do
		makePart({
			Name = "TreeCanopy_" .. idx,
			Size = cSpec.Sz,
			CFrame = CFrame.new(tx + cSpec.Off.X, floorY + cSpec.Off.Y, tz + cSpec.Off.Z),
			Color = cSpec.Col,
			Material = Enum.Material.Grass,
			Shape = Enum.PartType.Ball,
			Parent = area,
			CanCollide = false,
		})
	end

	-- 2 Bancas coloniales mirando hacia la hoguera
	local benchSpecs = {
		{ Pos = Vector3.new(cx - 10.5, floorY, cz - 2.0), Look = Vector3.new(cx, floorY, cz) },
		{ Pos = Vector3.new(cx - 2.0, floorY, cz + 10.5), Look = Vector3.new(cx, floorY, cz) },
	}
	for bIdx, bs in ipairs(benchSpecs) do
		local cf = CFrame.lookAt(bs.Pos, bs.Look)
		makePart({ Name = "CampBenchSeat_" .. bIdx, Size = Vector3.new(8.0, 0.7, 2.2), CFrame = cf * CFrame.new(0, 1.5, 0), Color = Color3.fromRGB(78, 48, 32), Material = Enum.Material.WoodPlanks, Parent = area })
		makePart({ Name = "CampBenchBack_" .. bIdx, Size = Vector3.new(8.0, 1.6, 0.45), CFrame = cf * CFrame.new(0, 2.5, 1.0), Color = Color3.fromRGB(68, 42, 28), Material = Enum.Material.WoodPlanks, Parent = area })
		for _, lx in ipairs({ -3.2, 3.2 }) do
			makePart({ Name = "CampBenchLeg", Size = Vector3.new(0.45, 1.5, 2.0), CFrame = cf * CFrame.new(lx, 0.75, 0), Color = Color3.fromRGB(36, 38, 44), Material = Enum.Material.Metal, Parent = area })
		end
	end

	-- Barriles y cajas de suministros + farolito bajo
	for _, bPos in ipairs({ Vector3.new(cx + 9.0, floorY + 1.8, cz - 7.5), Vector3.new(cx + 11.4, floorY + 1.8, cz - 5.2) }) do
		local barrel = makePart({
			Name = "SupplyBarrel",
			Size = Vector3.new(3.6, 2.8, 2.8),
			CFrame = CFrame.new(bPos) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(82, 54, 34),
			Material = Enum.Material.WoodPlanks,
			Shape = Enum.PartType.Cylinder,
			Parent = area,
		})
		barrel.Name = "SupplyBarrel"
	end
	makePart({ Name = "SupplyCrate", Size = Vector3.new(3.2, 3.0, 3.2), CFrame = CFrame.new(cx + 7.5, floorY + 1.5, cz - 10.5) * CFrame.Angles(0, math.rad(18), 0), Color = Color3.fromRGB(98, 68, 42), Material = Enum.Material.WoodPlanks, Parent = area })

	for _, lPos in ipairs({ Vector3.new(cx - 11.5, floorY, cz + 9.5), Vector3.new(cx + 11.0, floorY, cz + 8.0) }) do
		makePart({ Name = "LowLanternPost", Size = Vector3.new(1.2, 3.2, 1.2), CFrame = CFrame.new(lPos.X, floorY + 1.6, lPos.Z), Color = Color3.fromRGB(54, 52, 58), Material = Enum.Material.Cobblestone, Parent = area })
		local bulb = makePart({ Name = "LowLanternGlow", Size = Vector3.new(1.0, 1.2, 1.0), CFrame = CFrame.new(lPos.X, floorY + 3.6, lPos.Z), Color = Color3.fromRGB(255, 200, 120), Material = Enum.Material.Neon, Parent = area })
		local lpl = Instance.new("PointLight")
		lpl.Color = Color3.fromRGB(255, 190, 110)
		lpl.Brightness = 1.2
		lpl.Range = 20
		lpl.Shadows = false
		lpl.Parent = bulb
	end
end

-- 3. Mirador Colonial Estético + Barrera Invisible Anti-Caída (3 bordes abiertos de Zona 1)
local function buildPerimeterFence(starterPlaza: Folder)
	local old = starterPlaza:FindFirstChild("PerimeterFence")
	if old then
		old:Destroy()
	end
	local fence = Instance.new("Model")
	fence.Name = "PerimeterFence"
	fence.Parent = starterPlaza

	local stoneCol = Color3.fromRGB(64, 62, 68)
	local ironCol = Color3.fromRGB(32, 34, 40)
	local bronzeCol = Color3.fromRGB(155, 125, 72)
	local baseY = 0.35

	local function buildFenceSegment(pStart: Vector3, pEnd: Vector3, tag: string)
		local delta = pEnd - pStart
		local len = delta.Magnitude
		local mid = (pStart + pEnd) * 0.5
		local lookCF = CFrame.lookAt(mid, pEnd)

		-- Pretil bajo de piedra volcánica (3.5 studs alto x 2 studs grosor)
		makePart({ Name = tag .. "_StoneWall", Size = Vector3.new(2.0, 3.5, len), CFrame = lookCF * CFrame.new(0, baseY + 1.75, 0), Color = stoneCol, Material = Enum.Material.Cobblestone, Parent = fence })
		-- Pasamanos superior e inferior de hierro forjado negro (4 studs sobre la piedra -> Y = 3.5..7.5)
		makePart({ Name = tag .. "_IronTopRail", Size = Vector3.new(0.45, 0.35, len), CFrame = lookCF * CFrame.new(0, baseY + 7.4, 0), Color = ironCol, Material = Enum.Material.Metal, Parent = fence })
		makePart({ Name = tag .. "_IronBotRail", Size = Vector3.new(0.45, 0.30, len), CFrame = lookCF * CFrame.new(0, baseY + 3.9, 0), Color = ironCol, Material = Enum.Material.Metal, Parent = fence })

		-- Barrera anti-caída invisible (25 studs de alto sobre el perímetro)
		makePart({
			Name = tag .. "_InvisibleBarrier",
			Size = Vector3.new(2.4, 25.0, len + 2.0),
			CFrame = lookCF * CFrame.new(0, baseY + 16.0, 0),
			Color = Color3.fromRGB(255, 0, 0),
			Material = Enum.Material.SmoothPlastic,
			Transparency = 1,
			CanCollide = true,
			Parent = fence,
		})

		-- Barrotes verticales de hierro cada 2.5 studs y pilares de piedra con esfera de bronce cada 16 studs
		local dir = delta.Unit
		local dist = 0.0
		while dist <= len + 0.1 do
			local pt = pStart + dir * math.min(dist, len)
			local isPillar = (dist < 0.5) or (dist >= len - 0.5) or (math.abs(dist % 16.0) < 1.2)
			if isPillar then
				makePart({ Name = tag .. "_Pillar", Size = Vector3.new(2.8, 8.2, 2.8), CFrame = CFrame.new(pt.X, baseY + 4.1, pt.Z), Color = stoneCol, Material = Enum.Material.Slate, Parent = fence })
				makePart({ Name = tag .. "_BronzeOrb", Size = Vector3.new(1.5, 1.5, 1.5), CFrame = CFrame.new(pt.X, baseY + 8.85, pt.Z), Color = bronzeCol, Material = Enum.Material.Metal, Shape = Enum.PartType.Ball, Parent = fence })
			else
				makePart({ Name = tag .. "_Bar", Size = Vector3.new(0.24, 3.6, 0.24), CFrame = CFrame.new(pt.X, baseY + 5.65, pt.Z), Color = ironCol, Material = Enum.Material.Metal, Parent = fence })
			end
			dist += 2.5
		end
	end

	-- 3 bordes abiertos de la Zona 1: Oeste (X = -91), Este (X = +91) y Sur (Z = +227)
	buildFenceSegment(Vector3.new(-91, 0, 82), Vector3.new(-91, 0, 227), "WestFence")
	buildFenceSegment(Vector3.new(91, 0, 82), Vector3.new(91, 0, 227), "EastFence")
	buildFenceSegment(Vector3.new(-91, 0, 227), Vector3.new(91, 0, 227), "SouthFence")

	-- Faroles decorativos en las 2 esquinas traseras del mirador
	for _, cornerX in ipairs({ -91, 91 }) do
		local lamp = makePart({
			Name = "CornerMiradorLantern",
			Size = Vector3.new(1.8, 2.4, 1.8),
			CFrame = CFrame.new(cornerX, baseY + 10.6, 227),
			Color = Color3.fromRGB(255, 205, 130),
			Material = Enum.Material.Neon,
			Parent = fence,
		})
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 195, 120)
		pl.Brightness = 1.6
		pl.Range = 36
		pl.Shadows = false
		pl.Parent = lamp
	end
end

function StarterPlazaPolish.Run()
	local starterPlaza = getOrCreateFolder(Workspace, "StarterPlaza")

	-- 1. Destruir/recortar el bloque central que obstruye el paso a la Basílica + Gran Arco Colonial
	local carvedCount = carveCentralGateway()
	buildGrandArchway(starterPlaza)

	-- 2. Llenar esquina inferior derecha con Hoguera del Cazador + Árbol Andino
	buildCampfireArea(starterPlaza)

	-- 3. Cerrar los 3 bordes contra el vacío con Mirador Colonial + Barrera Invisible 25 studs
	buildPerimeterFence(starterPlaza)

	print(string.format("[StarterPlazaPolish] Listo: %d bloque(s) centrales recortados/eliminados | Gran Arco abierto (40x24 studs) | Hoguera + Árbol + Mirador anti-vacío creados.", carvedCount))
end

return StarterPlazaPolish
