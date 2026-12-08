--!strict
-- WorldVisualsPolish.luau — Pulido Visual Integral (5 bloques sin mover la Basílica ni las 3 tiendas):
--   1. Elimina por completo la pared divisoria central / caseta marrón entre Zona 1 y Zona 2.
--   2. Gira 180° a los 3 vendedores (NPC_PotionVendor, NPC_WeaponVendor, NPC_ShieldVendor) para que miren a la puerta.
--   3. Colorea e ilumina TODAS las farolas coloniales del mapa (quita SurfaceAppearance blanco + Metal/Slate/Neon + PointLight).
--   4. Aplica iluminación nocturna andina legible (LightingSetup) + luces cálidas bajo los portales coloniales.
--   5. Crea Workspace.BackgroundScenery: Río Andino perimetral (Y=-18) + Cordillera y 2 Volcanes Nevados a 380-620 studs.
--
-- Ejecutar en Barra de Comandos (Modo Edición):
--   require(game.ServerScriptService.Server.Services.WorldVisualsPolish:Clone()).Run()

local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")
local LightingSetup = require(ServerScriptService:WaitForChild("Server"):WaitForChild("Services"):WaitForChild("LightingSetup"):Clone())

local WorldVisualsPolish = {}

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

local function isProtectedForWallRemoval(inst: Instance): boolean
	local cur: Instance? = inst
	while cur and cur ~= Workspace do
		local n = cur.Name
		if
			n == "StaticWorld"
			or n == "01_Basilica"
			or n == "Vendors"
			or n == "Enemies"
			or n == "BackgroundScenery"
			or n == "CampfireArea"
			or n == "PerimeterFence"
			or n == "PorticoLights"
			or string.find(n, "Lantern", 1, true)
			or string.find(n, "Farol", 1, true)
		then
			return true
		end
		cur = cur.Parent
	end
	return false
end

-- =========================================================================
-- 1. ELIMINAR POR COMPLETO LA PARED DIVISORIA CENTRAL (Z ∈ [44, 106], X ∈ [-88, +88])
-- =========================================================================
local function removeCentralDividingWall(): number
	local removed = 0

	-- Eliminar el arco central previo si existía
	local starterPlaza = Workspace:FindFirstChild("StarterPlaza")
	if starterPlaza then
		local oldArch = starterPlaza:FindFirstChild("GrandArchway")
		if oldArch then
			oldArch:Destroy()
			removed += 1
		end
	end

	-- Destruir cualquier pared/caseta/arco/techo atravesado en la franja divisoria entre Zona 1 y Zona 2
	local toDelete: { BasePart } = {}
	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:IsA("BasePart") and not desc:IsA("Terrain") and not desc:IsA("SpawnLocation") and not isProtectedForWallRemoval(desc) then
			local lower = string.lower(desc.Name)
			local isFloor = string.find(lower, "suelo", 1, true)
				or string.find(lower, "pavimento", 1, true)
				or string.find(lower, "piso", 1, true)
				or string.find(lower, "adoquin", 1, true)
				or string.find(lower, "fuente", 1, true)
				or (desc.Position.Y <= 0.7 and desc.Size.Y <= 2.6)

			if not isFloor then
				local pos = desc.Position
				local sz = desc.Size
				local minZ, maxZ = pos.Z - sz.Z * 0.5, pos.Z + sz.Z * 0.5
				local maxY = pos.Y + sz.Y * 0.5
				-- Todo muro/caseta divisoria en la banda Sur de la plaza (Z ∈ [44, 106]) dentro de X ∈ [-88, +88]
				if maxY > 1.2 and maxZ >= 46 and minZ <= 104 and math.abs(pos.X) < 88 then
					table.insert(toDelete, desc)
				-- También eliminar bloques gigantes oscuros pegados detrás de la Basílica (si quedó alguno)
				elseif pos.Z < -120 and (sz.Y > 40 or sz.X > 150) then
					table.insert(toDelete, desc)
				end
			end
		end
	end

	for _, p in ipairs(toDelete) do
		if p.Parent then
			p:Destroy()
			removed += 1
		end
	end

	-- Transición limpia y 100% abierta: franja sutil de adoquín + 2 bolardos bajos en los extremos
	local sp = getOrCreateFolder(Workspace, "StarterPlaza")
	local oldTrans = sp:FindFirstChild("OpenTransition")
	if oldTrans then
		oldTrans:Destroy()
	end
	local trans = Instance.new("Model")
	trans.Name = "OpenTransition"
	trans.Parent = sp
	makePart({
		Name = "TransitionCobbleBand",
		Size = Vector3.new(176, 0.22, 14),
		CFrame = CFrame.new(0, 0.04, 80),
		Color = Color3.fromRGB(108, 102, 94),
		Material = Enum.Material.Cobblestone,
		Parent = trans,
	})
	for _, side in ipairs({ -1, 1 }) do
		makePart({
			Name = "TransitionLowPillar",
			Size = Vector3.new(3.6, 5.2, 3.6),
			CFrame = CFrame.new(side * 34, 2.6, 80),
			Color = Color3.fromRGB(68, 66, 72),
			Material = Enum.Material.Slate,
			Parent = trans,
		})
		makePart({
			Name = "TransitionBronzeOrb",
			Size = Vector3.new(1.8, 1.8, 1.8),
			CFrame = CFrame.new(side * 34, 5.9, 80),
			Color = Color3.fromRGB(155, 125, 72),
			Material = Enum.Material.Metal,
			Shape = Enum.PartType.Ball,
			Parent = trans,
		})
	end

	return removed
end

-- =========================================================================
-- 2. GIRAR 180° A LOS 3 VENDEDORES (PARA QUE MIREN DE FRENTE A LA PUERTA)
-- =========================================================================
local function flipVendors180(): number
	local flipped = 0
	for _, vName in ipairs({ "NPC_PotionVendor", "NPC_WeaponVendor", "NPC_ShieldVendor" }) do
		local vendor = Workspace:FindFirstChild(vName, true)
		if vendor and vendor:IsA("Model") then
			if vendor:GetAttribute("FlippedFront180") ~= true then
				local cf = vendor:GetBoundingBox()
				local piv = vendor:GetPivot()
				local rotCF = CFrame.new(cf.Position) * CFrame.Angles(0, math.rad(180), 0) * CFrame.new(-cf.Position)
				vendor:PivotTo(rotCF * piv)
				vendor:SetAttribute("FlippedFront180", true)
				flipped += 1
			end
		end
	end
	return flipped
end

-- =========================================================================
-- 3. COLOREAR E ILUMINAR TODAS LAS FAROLAS COLONIALES DEL MAPA
-- =========================================================================
local function colorAndLightAllLanterns(): number
	local count = 0
	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:IsA("Model") then
			local lName = string.lower(desc.Name)
			if string.find(lName, "lantern", 1, true) or string.find(lName, "farol", 1, true) then
				local glassPart: BasePart? = nil
				local highestPart: BasePart? = nil
				local highestY = -math.huge

				for _, p in ipairs(desc:GetDescendants()) do
					if p:IsA("BasePart") then
						for _, child in ipairs(p:GetChildren()) do
							if child:IsA("SurfaceAppearance") then
								child:Destroy()
							end
						end
						if p.Position.Y > highestY then
							highestY = p.Position.Y
							highestPart = p
						end
						local pn = string.lower(p.Name)
						local parN = p.Parent and string.lower(p.Parent.Name) or ""
						if string.find(pn, "glass", 1, true) or string.find(parN, "glass", 1, true) or string.find(pn, "vidrio", 1, true) then
							p.Color = Color3.fromRGB(255, 200, 115)
							p.Material = Enum.Material.Neon
							glassPart = p
						elseif string.find(pn, "stone", 1, true) or string.find(parN, "stone", 1, true) or string.find(pn, "base", 1, true) then
							p.Color = Color3.fromRGB(68, 66, 72)
							p.Material = Enum.Material.Slate
						else
							p.Color = Color3.fromRGB(32, 34, 38)
							p.Material = Enum.Material.Metal
						end
					end
				end

				local host = glassPart or highestPart
				if host then
					if not glassPart then
						host.Color = Color3.fromRGB(255, 200, 115)
						host.Material = Enum.Material.Neon
					end
					for _, child in ipairs(host:GetChildren()) do
						if child:IsA("PointLight") then
							child:Destroy()
						end
					end
					local pl = Instance.new("PointLight")
					pl.Name = "LanternWarmLight"
					pl.Color = Color3.fromRGB(255, 190, 105)
					pl.Brightness = 2.4
					pl.Range = 38
					pl.Shadows = false
					pl.Parent = host
					count += 1
				end
			end
		end
	end
	return count
end

-- =========================================================================
-- 4. LUCES CÁLIDAS BAJO LOS PORTALES COLONIALES (ELIMINA ESQUINAS NEGRAS)
-- =========================================================================
local function placePorticoLights(): number
	local sp = getOrCreateFolder(Workspace, "StarterPlaza")
	local old = sp:FindFirstChild("PorticoLights")
	if old then
		old:Destroy()
	end
	local container = Instance.new("Model")
	container.Name = "PorticoLights"
	container.Parent = sp

	local placed = 0
	for _, sideX in ipairs({ -88, 88 }) do
		for zPos = -56, 48, 24 do
			local lamp = makePart({
				Name = "PorticoLamp",
				Size = Vector3.new(1.1, 1.4, 1.1),
				CFrame = CFrame.new(sideX, 11.5, zPos),
				Color = Color3.fromRGB(255, 198, 120),
				Material = Enum.Material.Neon,
				CanCollide = false,
				Parent = container,
			})
			local pl = Instance.new("PointLight")
			pl.Color = Color3.fromRGB(255, 185, 105)
			pl.Brightness = 1.3
			pl.Range = 24
			pl.Shadows = false
			pl.Parent = lamp
			placed += 1
		end
	end
	return placed
end

-- =========================================================================
-- 5. PAISAJE DE FONDO: RÍO PERIMETRAL (Y=-18) + CORDILLERA Y 2 VOLCANES NEVADOS
-- =========================================================================
local function buildBackgroundScenery()
	local bg = getOrCreateFolder(Workspace, "BackgroundScenery")
	local oldRiver = bg:FindFirstChild("River")
	if oldRiver then
		oldRiver:Destroy()
	end
	local oldHorizon = bg:FindFirstChild("AndeanHorizon")
	if oldHorizon then
		oldHorizon:Destroy()
	end

	-- 5A. Río Andino perimetral a 18 studs por debajo de la plaza
	local river = Instance.new("Model")
	river.Name = "River"
	river.Parent = bg

	-- Lecho oscuro profundo + lámina de agua reflectante rodeando los 4 lados del mapa
	makePart({
		Name = "RiverBed",
		Size = Vector3.new(1500, 4, 1500),
		CFrame = CFrame.new(0, -24, 50),
		Color = Color3.fromRGB(22, 26, 36),
		Material = Enum.Material.Slate,
		Parent = river,
	})
	makePart({
		Name = "AndeanRiverWater",
		Size = Vector3.new(1500, 3, 1500),
		CFrame = CFrame.new(0, -19.5, 50),
		Color = Color3.fromRGB(28, 52, 74),
		Material = Enum.Material.Glass,
		Transparency = 0.25,
		CanCollide = false,
		Parent = river,
	})

	-- Muro de contención de piedra volcánica bajando desde el mirador hasta el río (evita bordes flotantes)
	local cliffColor = Color3.fromRGB(48, 46, 52)
	makePart({ Name = "CliffWall_West", Size = Vector3.new(8, 24, 340), CFrame = CFrame.new(-95, -12, 65), Color = cliffColor, Material = Enum.Material.Rock, Parent = river })
	makePart({ Name = "CliffWall_East", Size = Vector3.new(8, 24, 340), CFrame = CFrame.new(95, -12, 65), Color = cliffColor, Material = Enum.Material.Rock, Parent = river })
	makePart({ Name = "CliffWall_South", Size = Vector3.new(198, 24, 8), CFrame = CFrame.new(0, -12, 231), Color = cliffColor, Material = Enum.Material.Rock, Parent = river })
	makePart({ Name = "CliffWall_North", Size = Vector3.new(230, 24, 10), CFrame = CFrame.new(0, -12, -110), Color = cliffColor, Material = Enum.Material.Rock, Parent = river })

	-- Rocas oscuras en las orillas inferiores del río
	for i = 1, 28 do
		local ang = (i / 28) * math.pi * 2
		local rDist = 140 + (i % 4) * 26
		local rx = math.cos(ang) * rDist
		local rz = 45 + math.sin(ang) * (rDist + 65)
		makePart({
			Name = "RiverRock_" .. i,
			Size = Vector3.new(14 + (i % 3) * 7, 9 + (i % 4) * 3, 12 + (i % 3) * 6),
			CFrame = CFrame.new(rx, -17.5, rz) * CFrame.Angles(0, ang, 0),
			Color = Color3.fromRGB(42, 44, 52),
			Material = Enum.Material.Rock,
			Parent = river,
		})
	end

	-- 5B. Cordillera Andina + 2 Volcanes Nevados a distancia real de horizonte (380 - 620 studs)
	local horizon = Instance.new("Model")
	horizon.Name = "AndeanHorizon"
	horizon.Parent = bg

	local function buildMountainPeak(
		name: string,
		x: number,
		z: number,
		baseWidth: number,
		height: number,
		rockColor: Color3,
		snowCap: boolean
	)
		local tiers = 5
		for t = 1, tiers do
			local frac = (t - 1) / tiers
			local w = baseWidth * (1.0 - frac * 0.78)
			local h = (height / tiers) * 1.18
			local y = -22 + frac * height + h * 0.45
			local isSnow = snowCap and (t >= 4)
			makePart({
				Name = string.format("%s_T%d", name, t),
				Size = Vector3.new(w, h, w * 0.92),
				CFrame = CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(t * 22 + (x % 30)), 0),
				Color = isSnow and Color3.fromRGB(212, 226, 245) or rockColor,
				Material = isSnow and Enum.Material.Snow or Enum.Material.Slate,
				CanCollide = false,
				Parent = horizon,
			})
		end
	end

	-- Anillo panorámico de cordillera oscura (16 picos entre 420 y 600 studs)
	local ridgeCount = 16
	for i = 1, ridgeCount do
		local ang = (i / ridgeCount) * math.pi * 2
		local dist = 440 + (i % 3) * 65
		local mx = math.cos(ang) * dist
		local mz = 40 + math.sin(ang) * dist
		local mh = 155 + (i % 4) * 42
		local mw = 190 + (i % 3) * 55
		local shade = Color3.fromRGB(36 + (i % 3) * 6, 42 + (i % 3) * 7, 58 + (i % 3) * 8)
		buildMountainPeak("AndeanRidge_" .. i, mx, mz, mw, mh, shade, false)
	end

	-- 2 Volcanes Nevados icónicos visibles detrás de la Basílica y hacia los costados
	buildMountainPeak("VolcanNevado_Oeste", -235, -510, 290, 355, Color3.fromRGB(40, 46, 64), true)
	buildMountainPeak("VolcanNevado_Este", 275, -535, 275, 330, Color3.fromRGB(38, 44, 60), true)
end

function WorldVisualsPolish.Run()
	local wallsRemoved = removeCentralDividingWall()
	local vendorsFlipped = flipVendors180()
	local lanternsLit = colorAndLightAllLanterns()
	LightingSetup.Apply()
	local porticoLamps = placePorticoLights()
	buildBackgroundScenery()

	print(
		string.format(
			"[WorldVisualsPolish] Completado: %d muro(s) divisorios eliminados | %d vendedores girados 180° | %d farolas coloreadas e iluminadas | %d luces bajo portales | Río y Volcanes creados.",
			wallsRemoved,
			vendorsFlipped,
			lanternsLit,
			porticoLamps
		)
	)
end

return WorldVisualsPolish
