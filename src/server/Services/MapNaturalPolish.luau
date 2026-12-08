--!strict
-- MapNaturalPolish.luau — Pulido natural del mapa sin tocar Basílica, tiendas ni vendedores:
--   1. Elimina las 2 vigas flotantes sobrantes en la unión Zona 1 / Zona 2.
--   2. Añade 3 portones de madera colonial café oscuro con herrajes de bronce en los 3 arcos frontales de la Basílica.
--   3. Reemplaza montañas cúbicas/lago por Terrain orgánico redondeado (FillBall), río real serpenteante y
--      escalinata colonial lateral de piedra con barandal y mirador al borde del río.
--
-- Ejecutar en Barra de Comandos (Modo Edición):
--   require(game.ServerScriptService.Server.Services.MapNaturalPolish:Clone()).Run()

local Workspace = game:GetService("Workspace")

local MapNaturalPolish = {}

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

local function isProtected(inst: Instance): boolean
	local cur: Instance? = inst
	while cur and cur ~= Workspace do
		local n = cur.Name
		if
			n == "01_Basilica"
			or n == "Shop_Weapons"
			or n == "Shop_Armor"
			or n == "Shop_Potions"
			or n == "Vendors"
			or n == "Enemies"
			or n == "CampfireArea"
			or n == "PerimeterFence"
			or n == "OpenTransition"
			or n == "PorticoLights"
			or n == "CornerLights"
			or n == "BasilicaLights"
			or n == "BasilicaDoors"
			or n == "RiverStaircase"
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

-- =========================================================================
-- 1. ELIMINAR LAS 2 VIGAS FLOTANTES SOBRANTES EN LA UNIÓN ZONA 1 / ZONA 2
-- =========================================================================
local function removeFloatingBeams(): number
	local removed = 0
	local toDelete: { BasePart } = {}

	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:IsA("BasePart") and not desc:IsA("Terrain") and not desc:IsA("SpawnLocation") and not isProtected(desc) then
			local pos = desc.Position
			local sz = desc.Size
			-- Vigas horizontales flotando en la unión Z ∈ [62, 102], sobresaliendo desde los laterales (|X| ∈ [18, 92], Y > 5)
			local isBeamShape = (sz.Y <= 4.5 and (sz.X >= 8 or sz.Z >= 8)) or (sz.Z <= 4.5 and sz.X >= 10)
			if pos.Z >= 60 and pos.Z <= 104 and math.abs(pos.X) >= 16 and math.abs(pos.X) <= 95 and pos.Y >= 5.0 and isBeamShape then
				table.insert(toDelete, desc)
			end
		end
	end

	for _, p in ipairs(toDelete) do
		if p.Parent then
			print("[MapNaturalPolish] Viga flotante eliminada: " .. p:GetFullName())
			p:Destroy()
			removed += 1
		end
	end
	return removed
end

-- =========================================================================
-- 2. PORTONES DE MADERA COLONIAL EN LOS 3 ARCOS FRONTALES DE LA BASÍLICA
-- =========================================================================
local function buildBasilicaWoodenDoors()
	local staticWorld = getOrCreateFolder(Workspace, "StaticWorld")
	local old = staticWorld:FindFirstChild("BasilicaDoors")
	if old then
		old:Destroy()
	end
	local doors = Instance.new("Model")
	doors.Name = "BasilicaDoors"
	doors.Parent = staticWorld

	local centerX = 0.0
	local frontZ = -54.0
	local basilica = staticWorld:FindFirstChild("01_Basilica") or Workspace:FindFirstChild("01_Basilica", true)
	if basilica and basilica:IsA("Model") then
		local facade = basilica:FindFirstChild("Basilica_MainFacade", true)
		if facade and facade:IsA("BasePart") then
			centerX = facade.Position.X
			frontZ = facade.Position.Z + facade.Size.Z * 0.5
		elseif facade and facade:IsA("Model") then
			local fCF, fSz = facade:GetBoundingBox()
			centerX = fCF.Position.X
			frontZ = fCF.Position.Z + fSz.Z * 0.5
		else
			local bCF, bSz = basilica:GetBoundingBox()
			centerX = bCF.Position.X
			frontZ = bCF.Position.Z + bSz.Z * 0.5 - 6.0
		end
	end

	local woodCol = Color3.fromRGB(72, 42, 24)
	local trimWood = Color3.fromRGB(48, 28, 16)
	local bronze = Color3.fromRGB(155, 125, 72)
	local iron = Color3.fromRGB(36, 38, 44)

	local function buildPortalDoor(name: string, xPos: number, baseY: number, zPos: number, width: number, height: number)
		-- Hojas de madera colonial café oscuro
		makePart({
			Name = name .. "_WoodPanel",
			Size = Vector3.new(width, height, 1.4),
			CFrame = CFrame.new(xPos, baseY + height * 0.5, zPos),
			Color = woodCol,
			Material = Enum.Material.WoodPlanks,
			Parent = doors,
		})
		-- Listón central divisor entre ambas hojas + marco perimetral
		makePart({
			Name = name .. "_CenterStrip",
			Size = Vector3.new(0.8, height, 1.8),
			CFrame = CFrame.new(xPos, baseY + height * 0.5, zPos + 0.15),
			Color = trimWood,
			Material = Enum.Material.Wood,
			Parent = doors,
		})
		-- Bandas horizontales de hierro forjado
		for _, fracY in ipairs({ 0.22, 0.55, 0.84 }) do
			makePart({
				Name = name .. "_IronBand",
				Size = Vector3.new(width - 0.6, 0.65, 1.75),
				CFrame = CFrame.new(xPos, baseY + height * fracY, zPos + 0.12),
				Color = iron,
				Material = Enum.Material.Metal,
				Parent = doors,
			})
		end
		-- Dos argollas/manijas de bronce envejecido en el centro
		for _, side in ipairs({ -1, 1 }) do
			makePart({
				Name = name .. "_BronzePlate",
				Size = Vector3.new(1.4, 2.2, 0.4),
				CFrame = CFrame.new(xPos + side * 2.0, baseY + height * 0.42, zPos + 0.9),
				Color = bronze,
				Material = Enum.Material.Metal,
				Parent = doors,
			})
			makePart({
				Name = name .. "_BronzeHandle",
				Size = Vector3.new(1.1, 1.1, 0.5),
				CFrame = CFrame.new(xPos + side * 2.0, baseY + height * 0.39, zPos + 1.2),
				Color = bronze,
				Material = Enum.Material.Metal,
				Shape = Enum.PartType.Ball,
				Parent = doors,
			})
		end
	end

	-- Portal central gigante + 2 portales laterales en los arcos de la Basílica
	local doorZ = frontZ - 1.5
	buildPortalDoor("BasilicaDoor_Center", centerX, 8.2, doorZ, 17.5, 23.0)
	buildPortalDoor("BasilicaDoor_Left", centerX - 31.5, 8.2, doorZ, 11.5, 17.5)
	buildPortalDoor("BasilicaDoor_Right", centerX + 31.5, 8.2, doorZ, 11.5, 17.5)
end

-- =========================================================================
-- 3. TERRENO ORGÁNICO (TERRAIN:FILLBALL) + RÍO SERPENTEANTE + ESCALERA LATERAL
-- =========================================================================
local function buildOrganicTerrainAndRiver()
	-- Eliminar montañas cúbicas y lago plano anteriores
	local bg = Workspace:FindFirstChild("BackgroundScenery")
	if bg then
		local oldH = bg:FindFirstChild("AndeanHorizon")
		if oldH then
			oldH:Destroy()
		end
		local oldR = bg:FindFirstChild("River")
		if oldR then
			oldR:Destroy()
		end
	end

	local terrain = Workspace.Terrain
	terrain:Clear()
	terrain.WaterColor = Color3.fromRGB(40, 95, 140)
	terrain.WaterReflectance = 0.85
	terrain.WaterTransparency = 0.28
	terrain.WaterWaveSize = 0.22
	terrain.WaterWaveSpeed = 8

	-- 3A. Cauce de río serpenteante por el costado Este (+X) y detrás de la Basílica (-Z)
	local riverPoints = {
		Vector3.new(155, -18, 290),
		Vector3.new(148, -18, 210),
		Vector3.new(162, -18, 130),
		Vector3.new(150, -18, 50),
		Vector3.new(142, -18, -25), -- Zona junto a la escalera lateral
		Vector3.new(158, -18, -105),
		Vector3.new(125, -18, -195),
		Vector3.new(40, -18, -245),
		Vector3.new(-65, -18, -255),
		Vector3.new(-175, -18, -235),
		Vector3.new(-280, -18, -210),
	}

	for i = 1, #riverPoints - 1 do
		local a = riverPoints[i]
		local b = riverPoints[i + 1]
		local seg = b - a
		local len = seg.Magnitude
		local mid = (a + b) * 0.5
		local cf = CFrame.lookAt(mid, b)

		-- Lecho de roca + orillas suaves a ambos lados
		terrain:FillBlock(cf * CFrame.new(0, -10, 0), Vector3.new(96, 12, len + 26), Enum.Material.Rock)
		terrain:FillBlock(cf * CFrame.new(-42, -3, 0), Vector3.new(26, 14, len + 24), Enum.Material.Ground)
		terrain:FillBlock(cf * CFrame.new(42, -3, 0), Vector3.new(26, 14, len + 24), Enum.Material.Ground)
		-- Volumen real de agua serpenteante
		terrain:FillBlock(cf * CFrame.new(0, -1, 0), Vector3.new(58, 10, len + 22), Enum.Material.Water)
	end

	-- 3B. Cordillera Andina orgánica y redondeada (a > 360 studs del centro, cero cubos)
	local function sculptRoundedMountain(x: number, z: number, radius: number, height: number, hasSnow: boolean)
		-- Base amplia de roca + ladera de pasto oscuro andino
		terrain:FillBall(Vector3.new(x, -25, z), radius, Enum.Material.Rock)
		terrain:FillBall(Vector3.new(x + radius * 0.28, -20, z - radius * 0.15), radius * 0.82, Enum.Material.Grass)
		terrain:FillBall(Vector3.new(x - radius * 0.25, -22, z + radius * 0.20), radius * 0.78, Enum.Material.Rock)
		-- Cuerpo medio redondeado
		terrain:FillBall(Vector3.new(x, -15 + height * 0.38, z), radius * 0.68, Enum.Material.Rock)
		-- Cumbre suave (con nieve si es volcán)
		terrain:FillBall(
			Vector3.new(x, -15 + height * 0.72, z),
			radius * 0.42,
			hasSnow and Enum.Material.Snow or Enum.Material.Rock
		)
		if hasSnow then
			terrain:FillBall(Vector3.new(x, -15 + height * 0.92, z), radius * 0.24, Enum.Material.Snow)
		end
	end

	-- 14 colinas y montañas orgánicas formando el horizonte andino (380 - 620 studs)
	local ridgeCount = 14
	for i = 1, ridgeCount do
		local ang = (i / ridgeCount) * math.pi * 2
		local dist = 420 + (i % 3) * 75
		local mx = math.cos(ang) * dist
		local mz = 20 + math.sin(ang) * dist
		local rad = 105 + (i % 3) * 28
		local h = 130 + (i % 4) * 35
		sculptRoundedMountain(mx, mz, rad, h, false)
	end

	-- 2 Volcanes Nevados orgánicos detrás de la Basílica
	sculptRoundedMountain(-220, -540, 155, 290, true)
	sculptRoundedMountain(250, -560, 145, 270, true)

	-- 3C. Escalinata lateral colonial hacia el río (costado Este junto a la Basílica: X = +92 -> +126, Z = -24)
	local staticWorld = getOrCreateFolder(Workspace, "StaticWorld")
	local oldStairs = staticWorld:FindFirstChild("RiverStaircase")
	if oldStairs then
		oldStairs:Destroy()
	end
	local stairs = Instance.new("Model")
	stairs.Name = "RiverStaircase"
	stairs.Parent = staticWorld

	local stoneCol = Color3.fromRGB(70, 68, 74)
	local ironCol = Color3.fromRGB(32, 34, 40)
	local zCenter = -24.0
	local stairW = 14.0
	local steps = 20

	-- 20 escalones descendiendo suavemente de Y = 0 a Y = -14
	for s = 0, steps - 1 do
		local sx = 92.0 + s * 1.6
		local sy = -0.35 - s * 0.68
		makePart({
			Name = "RiverStep_" .. (s + 1),
			Size = Vector3.new(2.0, 1.2, stairW),
			CFrame = CFrame.new(sx, sy, zCenter),
			Color = stoneCol,
			Material = Enum.Material.Cobblestone,
			Parent = stairs,
		})
	end

	-- Barandales de hierro inclinados a ambos lados de la escalera
	local runX = steps * 1.6
	local dropY = steps * 0.68
	local railLen = math.sqrt(runX * runX + dropY * dropY)
	local railPitch = math.atan2(dropY, runX)
	local railMidX = 92.0 + (steps * 1.6) * 0.5
	local railMidY = 2.6 - (steps * 0.68) * 0.5
	for _, side in ipairs({ -1, 1 }) do
		makePart({
			Name = "StairHandrail",
			Size = Vector3.new(railLen, 0.4, 0.4),
			CFrame = CFrame.new(railMidX, railMidY, zCenter + side * (stairW * 0.5 - 0.3)) * CFrame.Angles(0, 0, -railPitch),
			Color = ironCol,
			Material = Enum.Material.Metal,
			Parent = stairs,
		})
	end

	-- Mirador/orilla de piedra al borde del río (Y = -14.2) + barrera invisible anti-ahogamiento
	local deckX = 92.0 + steps * 1.6 + 10.0
	local deckY = -14.2
	makePart({
		Name = "RiverOverlookDeck",
		Size = Vector3.new(20, 2.0, 24),
		CFrame = CFrame.new(deckX, deckY, zCenter),
		Color = Color3.fromRGB(76, 74, 80),
		Material = Enum.Material.Cobblestone,
		Parent = stairs,
	})
	-- Pretil bajo + barrera invisible sobre el agua profunda
	makePart({ Name = "DeckRailEast", Size = Vector3.new(1.5, 3.2, 24), CFrame = CFrame.new(deckX + 9.2, deckY + 2.4, zCenter), Color = stoneCol, Material = Enum.Material.Slate, Parent = stairs })
	makePart({ Name = "DeckBarrierEast", Size = Vector3.new(2.0, 20.0, 26), CFrame = CFrame.new(deckX + 10.2, deckY + 10.0, zCenter), Color = Color3.fromRGB(255, 0, 0), Material = Enum.Material.SmoothPlastic, Transparency = 1, Parent = stairs })
	for _, side in ipairs({ -1, 1 }) do
		makePart({ Name = "DeckRailSide", Size = Vector3.new(20, 3.2, 1.5), CFrame = CFrame.new(deckX, deckY + 2.4, zCenter + side * 11.2), Color = stoneCol, Material = Enum.Material.Slate, Parent = stairs })
		makePart({ Name = "DeckBarrierSide", Size = Vector3.new(22, 20.0, 2.0), CFrame = CFrame.new(deckX, deckY + 10.0, zCenter + side * 12.2), Color = Color3.fromRGB(255, 0, 0), Material = Enum.Material.SmoothPlastic, Transparency = 1, Parent = stairs })
		-- Farolitos cálidos en el mirador del río
		local lamp = makePart({
			Name = "RiverDeckLantern",
			Size = Vector3.new(1.4, 2.2, 1.4),
			CFrame = CFrame.new(deckX + 8.8, deckY + 5.2, zCenter + side * 10.5),
			Color = Color3.fromRGB(255, 200, 115),
			Material = Enum.Material.Neon,
			Parent = stairs,
		})
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 190, 110)
		pl.Brightness = 1.8
		pl.Range = 30
		pl.Shadows = false
		pl.Parent = lamp
	end
end

function MapNaturalPolish.Run()
	local beams = removeFloatingBeams()
	buildBasilicaWoodenDoors()
	buildOrganicTerrainAndRiver()
	print(string.format("[MapNaturalPolish] Completado: %d vigas flotantes eliminadas | 3 portones de madera en Basílica | Terrain orgánico, río serpenteante y escalinata lateral creados.", beams))
end

return MapNaturalPolish
