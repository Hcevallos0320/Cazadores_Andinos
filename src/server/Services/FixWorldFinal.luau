--!strict
-- FixWorldFinal.luau — Corrección arquitectónica y paisajística definitiva (sin romper Basílica, tiendas ni vendedores):
--   1. Encaja al ras los 3 portones de madera dentro de los arcos de piedra de la Basílica (sin huecos ni flotar).
--   2. Construye muros de contención y contrafuertes/pilares de piedra hasta Y = -45 bajo toda la plaza, paseo y Basílica.
--   3. Elimina la escalera vieja bajo el piso, abre un vano de 12 studs en la baranda Este del Paseo Comercial (Z=154)
--      y construye una escalera exterior 100% a cielo abierto bajando al muelle del río con barandas y barrera invisible.
--   4. Limpia Terrain y genera un valle continuo de 1200x1200 studs con math.noise (FBM + ridged noise), cero vacío azul,
--      cauce serpenteante de río real y cordillera con volcanes nevados orgánicos.
--
-- Ejecutar en Barra de Comandos (Modo Edición):
--   require(game.ServerScriptService.Server.Services.FixWorldFinal:Clone()).Run()

local Workspace = game:GetService("Workspace")

local FixWorldFinal = {}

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

-- =========================================================================
-- 1. ENCAJAR AL RAS LOS 3 PORTONES DE MADERA DENTRO DE LOS ARCOS DE LA BASÍLICA
-- =========================================================================
local function rebuildFlushBasilicaDoors()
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

	-- Empotrar 6.2 studs hacia adentro (-Z) respecto al frente exterior para que calcen exactamente dentro del nicho de piedra
	local doorZ = frontZ - 6.2
	local woodCol = Color3.fromRGB(72, 42, 24)
	local trimWood = Color3.fromRGB(48, 28, 16)
	local bronze = Color3.fromRGB(155, 125, 72)
	local iron = Color3.fromRGB(36, 38, 44)

	local function buildFlushDoor(name: string, xPos: number, baseY: number, width: number, height: number)
		makePart({
			Name = name .. "_WoodPanel",
			Size = Vector3.new(width, height, 2.2),
			CFrame = CFrame.new(xPos, baseY + height * 0.5, doorZ),
			Color = woodCol,
			Material = Enum.Material.WoodPlanks,
			Parent = doors,
		})
		makePart({
			Name = name .. "_CenterStrip",
			Size = Vector3.new(0.7, height, 2.45),
			CFrame = CFrame.new(xPos, baseY + height * 0.5, doorZ + 0.08),
			Color = trimWood,
			Material = Enum.Material.Wood,
			Parent = doors,
		})
		for _, fracY in ipairs({ 0.22, 0.54, 0.82 }) do
			makePart({
				Name = name .. "_IronBand",
				Size = Vector3.new(width - 0.5, 0.6, 2.4),
				CFrame = CFrame.new(xPos, baseY + height * fracY, doorZ + 0.08),
				Color = iron,
				Material = Enum.Material.Metal,
				Parent = doors,
			})
		end
		for _, side in ipairs({ -1, 1 }) do
			makePart({
				Name = name .. "_BronzePlate",
				Size = Vector3.new(1.2, 2.0, 0.35),
				CFrame = CFrame.new(xPos + side * 1.7, baseY + height * 0.40, doorZ + 1.2),
				Color = bronze,
				Material = Enum.Material.Metal,
				Parent = doors,
			})
			makePart({
				Name = name .. "_BronzeHandle",
				Size = Vector3.new(0.95, 0.95, 0.45),
				CFrame = CFrame.new(xPos + side * 1.7, baseY + height * 0.37, doorZ + 1.45),
				Color = bronze,
				Material = Enum.Material.Metal,
				Shape = Enum.PartType.Ball,
				Parent = doors,
			})
		end
	end

	buildFlushDoor("BasilicaDoor_Center", centerX, 8.0, 15.6, 22.0)
	buildFlushDoor("BasilicaDoor_Left", centerX - 31.5, 8.0, 10.4, 16.5)
	buildFlushDoor("BasilicaDoor_Right", centerX + 31.5, 8.0, 10.4, 16.5)
end

-- =========================================================================
-- 2. CIMIENTOS, MUROS DE CONTENCIÓN Y CONTRAFUERTES HASTA Y = -45 (CERO FLOTAR)
-- =========================================================================
local function buildFoundationSupports()
	local staticWorld = getOrCreateFolder(Workspace, "StaticWorld")
	local old = staticWorld:FindFirstChild("FoundationSupports")
	if old then
		old:Destroy()
	end
	local supp = Instance.new("Model")
	supp.Name = "FoundationSupports"
	supp.Parent = staticWorld

	local wallCol = Color3.fromRGB(54, 52, 58)
	local buttressCol = Color3.fromRGB(66, 64, 70)
	local wallH = 45.0
	local wallMidY = -22.8

	-- Muros perimetrales profundos bajo la Plaza + Basílica + Paseo Comercial
	makePart({ Name = "Foundation_West", Size = Vector3.new(10, wallH, 345), CFrame = CFrame.new(-95, wallMidY, 58), Color = wallCol, Material = Enum.Material.Cobblestone, Parent = supp })
	makePart({ Name = "Foundation_East", Size = Vector3.new(10, wallH, 345), CFrame = CFrame.new(95, wallMidY, 58), Color = wallCol, Material = Enum.Material.Cobblestone, Parent = supp })
	makePart({ Name = "Foundation_South", Size = Vector3.new(200, wallH, 10), CFrame = CFrame.new(0, wallMidY, 229), Color = wallCol, Material = Enum.Material.Cobblestone, Parent = supp })
	makePart({ Name = "Foundation_NorthBasilica", Size = Vector3.new(210, wallH, 14), CFrame = CFrame.new(0, wallMidY, -112), Color = wallCol, Material = Enum.Material.Cobblestone, Parent = supp })

	-- Contrafuertes / pilares gruesos cada 24 studs a lo largo de los costados y sur
	for z = -100, 220, 24 do
		for _, side in ipairs({ -1, 1 }) do
			makePart({
				Name = "ButtressPillar_Side",
				Size = Vector3.new(6.5, wallH, 6.5),
				CFrame = CFrame.new(side * 99.5, wallMidY, z),
				Color = buttressCol,
				Material = Enum.Material.Slate,
				Parent = supp,
			})
		end
	end
	for x = -84, 84, 24 do
		makePart({
			Name = "ButtressPillar_South",
			Size = Vector3.new(6.5, wallH, 6.5),
			CFrame = CFrame.new(x, wallMidY, 233.5),
			Color = buttressCol,
			Material = Enum.Material.Slate,
			Parent = supp,
		})
	end
end

-- =========================================================================
-- 3. ESCALERA EXTERIOR 100% A CIELO ABIERTO HACIA EL RÍO (COSTADO ESTE Z = 154)
-- =========================================================================
local function buildOpenAirRiverStaircase()
	local staticWorld = getOrCreateFolder(Workspace, "StaticWorld")
	local old = staticWorld:FindFirstChild("RiverStaircase")
	if old then
		old:Destroy()
	end

	-- Abrir un vano limpio de 12 studs en la baranda Este del Paseo Comercial (Z ∈ [148, 160])
	local sp = Workspace:FindFirstChild("StarterPlaza")
	local fence = sp and sp:FindFirstChild("PerimeterFence")
	if fence then
		local GAP_Z0, GAP_Z1 = 148.0, 160.0
		local eastParts: { BasePart } = {}
		for _, d in ipairs(fence:GetDescendants()) do
			if d:IsA("BasePart") and string.find(d.Name, "EastFence", 1, true) then
				table.insert(eastParts, d)
			end
		end
		for _, p in ipairs(eastParts) do
			if not p.Parent then
				continue
			end
			local pos = p.Position
			local sz = p.Size
			local minZ, maxZ = pos.Z - sz.Z * 0.5, pos.Z + sz.Z * 0.5
			if maxZ >= GAP_Z0 and minZ <= GAP_Z1 then
				-- Si es un tramo largo (pretil, pasamanos o barrera invisible), dividirlo en Norte y Sur dejando el vano abierto
				if sz.Z > 15 and p:IsA("Part") then
					if minZ < GAP_Z0 - 1 then
						local lenN = GAP_Z0 - minZ
						local pN = p:Clone()
						pN.Size = Vector3.new(sz.X, sz.Y, lenN)
						pN.CFrame = CFrame.new(pos.X, pos.Y, minZ + lenN * 0.5)
						pN.Parent = p.Parent
					end
					if maxZ > GAP_Z1 + 1 then
						local lenS = maxZ - GAP_Z1
						local pS = p:Clone()
						pS.Size = Vector3.new(sz.X, sz.Y, lenS)
						pS.CFrame = CFrame.new(pos.X, pos.Y, GAP_Z1 + lenS * 0.5)
						pS.Parent = p.Parent
					end
				end
				p:Destroy()
			end
		end
	end

	local stairs = Instance.new("Model")
	stairs.Name = "RiverStaircase"
	stairs.Parent = staticWorld

	local stoneCol = Color3.fromRGB(72, 70, 76)
	local ironCol = Color3.fromRGB(32, 34, 40)
	local zC = 154.0
	local stairW = 11.5

	-- Descanso superior exterior al ras de la acera Este (X = 91..101, Y = 0.35, cielo 100% abierto)
	makePart({ Name = "StairTopLanding", Size = Vector3.new(10, 1.5, stairW), CFrame = CFrame.new(96, -0.4, zC), Color = stoneCol, Material = Enum.Material.Cobblestone, Parent = stairs })
	makePart({ Name = "StairTopSupport", Size = Vector3.new(9, 44, stairW), CFrame = CFrame.new(96, -23, zC), Color = Color3.fromRGB(54, 52, 58), Material = Enum.Material.Slate, Parent = stairs })

	-- 20 escalones descendiendo por el exterior hacia el Este (X = 101 -> 133, Y = 0.2 -> -14.2)
	local steps = 20
	local stepDX = 1.6
	local stepDY = 0.72
	for s = 0, steps - 1 do
		local sx = 101.0 + s * stepDX
		local sy = 0.0 - s * stepDY
		makePart({ Name = "RiverStep_" .. (s + 1), Size = Vector3.new(2.0, 1.2, stairW), CFrame = CFrame.new(sx, sy, zC), Color = stoneCol, Material = Enum.Material.Cobblestone, Parent = stairs })
		-- Base sólida debajo de cada escalón hasta el fondo para que no flote
		if s % 3 == 0 then
			makePart({ Name = "StepPillar", Size = Vector3.new(3.2, 32, stairW - 0.6), CFrame = CFrame.new(sx, sy - 16.5, zC), Color = Color3.fromRGB(52, 50, 56), Material = Enum.Material.Slate, Parent = stairs })
		end
	end

	-- Barandales inclinados de hierro forjado a ambos lados
	local runX = steps * stepDX
	local dropY = steps * stepDY
	local railLen = math.sqrt(runX * runX + dropY * dropY)
	local railPitch = math.atan2(dropY, runX)
	local railMidX = 101.0 + runX * 0.5
	local railMidY = 3.2 - dropY * 0.5
	for _, side in ipairs({ -1, 1 }) do
		makePart({
			Name = "StairHandrail",
			Size = Vector3.new(railLen, 0.45, 0.45),
			CFrame = CFrame.new(railMidX, railMidY, zC + side * (stairW * 0.5 - 0.3)) * CFrame.Angles(0, 0, -railPitch),
			Color = ironCol,
			Material = Enum.Material.Metal,
			Parent = stairs,
		})
	end

	-- Muelle/mirador de piedra al borde del río (X = 143, Y = -14.4, Z = 154) con cimiento sólido, barandas y barrera invisible
	local deckX = 101.0 + runX + 10.0
	local deckY = -14.6
	makePart({ Name = "RiverDockDeck", Size = Vector3.new(20, 2.0, 24), CFrame = CFrame.new(deckX, deckY, zC), Color = Color3.fromRGB(78, 76, 82), Material = Enum.Material.Cobblestone, Parent = stairs })
	makePart({ Name = "RiverDockFoundation", Size = Vector3.new(19, 26, 23), CFrame = CFrame.new(deckX, deckY - 14, zC), Color = Color3.fromRGB(50, 48, 54), Material = Enum.Material.Slate, Parent = stairs })

	-- Barandas del muelle + barrera invisible anti-ahogamiento sobre el agua
	makePart({ Name = "DockRailEast", Size = Vector3.new(1.5, 3.4, 24), CFrame = CFrame.new(deckX + 9.2, deckY + 2.6, zC), Color = stoneCol, Material = Enum.Material.Slate, Parent = stairs })
	makePart({ Name = "DockBarrierEast", Size = Vector3.new(2.0, 22, 26), CFrame = CFrame.new(deckX + 10.2, deckY + 11, zC), Color = Color3.fromRGB(255, 0, 0), Material = Enum.Material.SmoothPlastic, Transparency = 1, Parent = stairs })
	for _, side in ipairs({ -1, 1 }) do
		makePart({ Name = "DockRailSide", Size = Vector3.new(20, 3.4, 1.5), CFrame = CFrame.new(deckX, deckY + 2.6, zC + side * 11.2), Color = stoneCol, Material = Enum.Material.Slate, Parent = stairs })
		makePart({ Name = "DockBarrierSide", Size = Vector3.new(22, 22, 2.0), CFrame = CFrame.new(deckX, deckY + 11, zC + side * 12.2), Color = Color3.fromRGB(255, 0, 0), Material = Enum.Material.SmoothPlastic, Transparency = 1, Parent = stairs })
		local lamp = makePart({
			Name = "DockLantern",
			Size = Vector3.new(1.4, 2.2, 1.4),
			CFrame = CFrame.new(deckX + 8.8, deckY + 5.4, zC + side * 10.5),
			Color = Color3.fromRGB(255, 200, 115),
			Material = Enum.Material.Neon,
			Parent = stairs,
		})
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 190, 110)
		pl.Brightness = 1.9
		pl.Range = 34
		pl.Shadows = false
		pl.Parent = lamp
	end
end

-- =========================================================================
-- 4. TERRAIN REALISTA 1200x1200 CON MATH.NOISE (FBM + RIDGED) Y RÍO CONTINUO (CERO VACÍO)
-- =========================================================================
local function fbmRidged(x: number, z: number): number
	local n1 = 1.0 - math.abs(math.noise(x * 0.0024, z * 0.0024, 1.7))
	local n2 = 1.0 - math.abs(math.noise(x * 0.0058, z * 0.0058, 4.3))
	local n3 = math.noise(x * 0.012, z * 0.012, 9.1) * 0.5 + 0.5
	return (n1 * n1) * 0.62 + (n2 * n2) * 0.28 + n3 * 0.10
end

local function riverDistance(x: number, z: number): number
	-- Tramo Este serpenteante (Z desde +620 hasta -175)
	local eastCurveX = 182.0 + math.sin(z * 0.011) * 18.0
	local dEast = (z >= -195) and math.abs(x - eastCurveX) or math.huge

	-- Tramo Norte serpenteante detrás de la Basílica (X desde +195 hacia -620)
	local northCurveZ = -215.0 + math.sin(x * 0.012) * 20.0
	local dNorth = (x <= 198) and math.abs(z - northCurveZ) or math.huge

	return math.min(dEast, dNorth)
end

local function generateRealisticAndeanTerrain()
	local terrain = Workspace.Terrain
	terrain:Clear()
	terrain.WaterColor = Color3.fromRGB(35, 85, 130)
	terrain.WaterReflectance = 0.85
	terrain.WaterTransparency = 0.25
	terrain.WaterWaveSize = 0.15
	terrain.WaterWaveSpeed = 8

	local HALF = 600 -- 1200 x 1200 studs continuos -> CERO vacío azul
	local STEP = 16
	local WATER_Y = -16.0
	local BASE_BOTTOM = -48.0

	for x = -HALF, HALF, STEP do
		for z = -HALF, HALF, STEP do
			-- Respetar el volumen interior de la Plaza, Paseo Comercial y Basílica (nunca enterrarlos)
			local inCityFootprint = (x >= -96 and x <= 96 and z >= -112 and z <= 230)
			if inCityFootprint then
				-- Solo suelo profundo bajo los cimientos (-48 a -22) para que no haya vacío abajo
				terrain:FillBlock(CFrame.new(x, -36, z), Vector3.new(STEP + 2, 26, STEP + 2), Enum.Material.Rock)
				continue
			end

			local rDist = riverDistance(x, z)
			if rDist < 30.0 then
				-- Cauce del río real: lecho de roca (-48 a -24) + agua (-24 a -16)
				local bedY = -24.0 + (rDist / 30.0) * 6.0
				local bedH = bedY - BASE_BOTTOM
				terrain:FillBlock(CFrame.new(x, BASE_BOTTOM + bedH * 0.5, z), Vector3.new(STEP + 3, bedH, STEP + 3), Enum.Material.Rock)
				if bedY < WATER_Y then
					local wH = WATER_Y - bedY
					terrain:FillBlock(CFrame.new(x, bedY + wH * 0.5, z), Vector3.new(STEP + 3, wH, STEP + 3), Enum.Material.Water)
				end
				continue
			end

			-- Distancia al borde de la ciudadela para elevar suavemente el valle hacia la cordillera
			local dxCity = math.max(0, math.abs(x) - 102)
			local dzCity = if z < -116 then (-116 - z) elseif z > 236 then (z - 236) else 0
			local distFromCity = math.sqrt(dxCity * dxCity + dzCity * dzCity)

			-- Suavizado junto a la orilla del río para que el muelle quede limpio
			local riverBankBlend = math.clamp((rDist - 30.0) / 48.0, 0, 1)
			local mountainRamp = math.clamp((distFromCity - 75.0) / 360.0, 0, 1) ^ 1.55

			local noiseVal = fbmRidged(x, z)
			local surfaceY = -15.5 + riverBankBlend * (12.0 * noiseVal) + mountainRamp * (185.0 * noiseVal + 25.0)

			-- Dos grandes picos volcánicos orgánicos integrados en la cordillera Norte (detrás de la Basílica)
			local dVolc1 = math.sqrt((x + 250) ^ 2 + (z + 460) ^ 2)
			if dVolc1 < 220 then
				local cone = (1.0 - dVolc1 / 220) ^ 1.35
				surfaceY += cone * (215.0 + 45.0 * noiseVal)
			end
			local dVolc2 = math.sqrt((x - 270) ^ 2 + (z + 480) ^ 2)
			if dVolc2 < 210 then
				local cone = (1.0 - dVolc2 / 210) ^ 1.35
				surfaceY += cone * (195.0 + 40.0 * noiseVal)
			end

			-- Mantener despejada la zona inmediata del muelle y escalera exterior (X ∈ [96, 165], Z ∈ [132, 176])
			if x >= 96 and x <= 165 and z >= 132 and z <= 176 then
				surfaceY = math.min(surfaceY, -16.5)
			end

			-- Elección natural de material según altitud (LeafyGrass en valle -> Rock en laderas -> Snow en cumbres)
			local mat = Enum.Material.Rock
			if surfaceY >= 138.0 then
				mat = Enum.Material.Snow
			elseif surfaceY <= 18.0 and rDist >= 42.0 then
				mat = Enum.Material.LeafyGrass
			elseif surfaceY <= -10.0 then
				mat = Enum.Material.Ground
			end

			local colH = math.max(8.0, surfaceY - BASE_BOTTOM)
			terrain:FillBlock(
				CFrame.new(x, BASE_BOTTOM + colH * 0.5, z),
				Vector3.new(STEP + 3, colH, STEP + 3),
				mat
			)
		end
	end
end

function FixWorldFinal.Run()
	rebuildFlushBasilicaDoors()
	buildFoundationSupports()
	buildOpenAirRiverStaircase()
	generateRealisticAndeanTerrain()
	print("[FixWorldFinal] Completado: 3 puertas al ras | Cimientos/contrafuertes a -45 studs | Escalera exterior abierta al río | Valle y volcanes 1200x1200 con math.noise (cero vacío).")
end

return FixWorldFinal
