--!strict
-- FixLightingAndGate.luau — Corrección quirúrgica de 4 puntos:
--   1. Elimina SOLO la caseta marrón central por coordenadas (|X| < 22, Z ∈ [50, 118], Y > 1.5) e imprime cada pieza borrada.
--   2. Aplica Noche de Luna Llena legible (LightingSetup) + PointLight cálidas en las 4 esquinas y unión de zonas.
--   3. Instala 8 reflectores arquitectónicos en Workspace.StaticWorld.BasilicaLights (4 entrada/escalinata + 4 fachada/torres).
--   4. Hace visibles el Río Andino (reflejo lunar) y la Cordillera/2 Volcanes Nevados alejados (620-820 studs, azul-gris + nieve).
--
-- Ejecutar en Barra de Comandos (Modo Edición):
--   require(game.ServerScriptService.Server.Services.FixLightingAndGate:Clone()).Run()

local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")
local LightingSetup = require(ServerScriptService:WaitForChild("Server"):WaitForChild("Services"):WaitForChild("LightingSetup"):Clone())

local FixLightingAndGate = {}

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
	Transparency: number?,
	Reflectance: number?,
	CanCollide: boolean?,
}): Part
	local p = Instance.new("Part")
	p.Name = props.Name
	p.Size = props.Size
	p.CFrame = props.CFrame
	p.Color = props.Color
	p.Material = props.Material
	p.Transparency = props.Transparency or 0
	p.Reflectance = props.Reflectance or 0
	p.Anchored = true
	p.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = props.Parent
	return p
end

-- =========================================================================
-- 1. ELIMINACIÓN QUIRÚRGICA DE LA CASETA MARRÓN CENTRAL POR COORDENADAS
-- =========================================================================
local function isNeverDelete(inst: Instance): boolean
	local cur: Instance? = inst
	while cur and cur ~= Workspace do
		local n = cur.Name
		if
			n == "01_Basilica"
			or n == "Shop_Weapons"
			or n == "Shop_Armor"
			or n == "Shop_Potions"
			or n == "NPC_PotionVendor"
			or n == "NPC_WeaponVendor"
			or n == "NPC_ShieldVendor"
			or n == "Vendors"
			or n == "Enemies"
			or n == "CampfireArea"
			or n == "PerimeterFence"
			or n == "OpenTransition"
			or n == "PorticoLights"
			or n == "CornerLights"
			or n == "BasilicaLights"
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

local function removeCentralBrownGatehouse(): number
	local removedNames: { string } = {}
	local candidates: { BasePart } = {}

	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:IsA("BasePart") and not desc:IsA("Terrain") and not desc:IsA("SpawnLocation") and not isNeverDelete(desc) then
			local pos = desc.Position
			local sz = desc.Size
			local lower = string.lower(desc.Name)
			local isFloor = string.find(lower, "suelo", 1, true)
				or string.find(lower, "pavimento", 1, true)
				or string.find(lower, "piso", 1, true)
				or string.find(lower, "adoquin", 1, true)
				or string.find(lower, "avenida", 1, true)
				or string.find(lower, "explanada", 1, true)
				or string.find(lower, "acera", 1, true)
				or (pos.Y <= 1.2 and sz.Y <= 2.6)

			-- Coordenadas exactas de la caseta marrón central: |X| < 22, Z ∈ [50, 118], Y > 1.5
			if not isFloor and math.abs(pos.X) < 22.0 and pos.Z >= 50.0 and pos.Z <= 118.0 and pos.Y > 1.5 then
				table.insert(candidates, desc)
			end
		end
	end

	for _, part in ipairs(candidates) do
		if part.Parent then
			table.insert(removedNames, part:GetFullName())
			part:Destroy()
		end
	end

	if #removedNames > 0 then
		print(string.format("[FixLightingAndGate] Caseta central eliminada (%d piezas): %s", #removedNames, table.concat(removedNames, ", ")))
	else
		print("[FixLightingAndGate] No se encontraron piezas bloqueando el pasillo central (|X|<22, Z=50..118, Y>1.5).")
	end
	return #removedNames
end

-- =========================================================================
-- 2. LUCES EN LAS 4 ESQUINAS DE LA PLAZA + UNIÓN CON EL PASEO COMERCIAL
-- =========================================================================
local function placeCornerFillLights()
	local sp = getOrCreateFolder(Workspace, "StarterPlaza")
	local old = sp:FindFirstChild("CornerLights")
	if old then
		old:Destroy()
	end
	local container = Instance.new("Model")
	container.Name = "CornerLights"
	container.Parent = sp

	local spots = {
		-- 4 esquinas de la Gran Plaza
		Vector3.new(-76, 13, -52),
		Vector3.new(76, 13, -52),
		Vector3.new(-76, 13, 54),
		Vector3.new(76, 13, 54),
		-- Unión entre Paseo Comercial (Zona 1) y Gran Plaza (Zona 2)
		Vector3.new(-44, 13, 82),
		Vector3.new(44, 13, 82),
		Vector3.new(0, 15, 82),
	}

	for idx, pos in ipairs(spots) do
		local node = makePart({
			Name = "CornerFillLight_" .. idx,
			Size = Vector3.new(1, 1, 1),
			CFrame = CFrame.new(pos),
			Color = Color3.fromRGB(255, 200, 125),
			Material = Enum.Material.SmoothPlastic,
			Transparency = 1,
			CanCollide = false,
			Parent = container,
		})
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 195, 120)
		pl.Brightness = 1.8
		pl.Range = 36
		pl.Shadows = false
		pl.Parent = node
	end
end

-- =========================================================================
-- 3. ILUMINACIÓN ARQUITECTÓNICA DE LA BASÍLICA (Workspace.StaticWorld.BasilicaLights)
-- =========================================================================
local function placeBasilicaArchitecturalLights()
	local staticWorld = getOrCreateFolder(Workspace, "StaticWorld")
	local old = staticWorld:FindFirstChild("BasilicaLights")
	if old then
		old:Destroy()
	end
	local container = Instance.new("Model")
	container.Name = "BasilicaLights"
	container.Parent = staticWorld

	-- Referencia real del frente de 01_Basilica si existe
	local frontZ = -54.0
	local centerX = 0.0
	local basilica = staticWorld:FindFirstChild("01_Basilica") or Workspace:FindFirstChild("01_Basilica", true)
	if basilica and basilica:IsA("Model") then
		local bCF, bSz = basilica:GetBoundingBox()
		centerX = bCF.Position.X
		frontZ = bCF.Position.Z + bSz.Z * 0.5
	end

	-- 4 reflectores cálidos en entrada y escalinata (Range=60, Brightness=3.2, Color=255,200,125)
	local entranceSpots = {
		Vector3.new(centerX - 28, 12, frontZ + 10),
		Vector3.new(centerX + 28, 12, frontZ + 10),
		Vector3.new(centerX - 11, 20, frontZ + 4),
		Vector3.new(centerX + 11, 20, frontZ + 4),
	}
	for i, pos in ipairs(entranceSpots) do
		local host = makePart({
			Name = "BasilicaEntranceFlood_" .. i,
			Size = Vector3.new(1, 1, 1),
			CFrame = CFrame.new(pos),
			Color = Color3.fromRGB(255, 200, 125),
			Material = Enum.Material.SmoothPlastic,
			Transparency = 1,
			CanCollide = false,
			Parent = container,
		})
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 200, 125)
		pl.Brightness = 3.2
		pl.Range = 60
		pl.Shadows = false
		pl.Parent = host
	end

	-- 4 focos arquitectónicos frente a fachada media y torres gemelas (Range=60, Brightness=2.5, Color=240,215,175)
	local towerSpots = {
		Vector3.new(centerX - 30, 58, frontZ + 14),
		Vector3.new(centerX + 30, 58, frontZ + 14),
		Vector3.new(centerX - 26, 118, frontZ + 16),
		Vector3.new(centerX + 26, 118, frontZ + 16),
	}
	for i, pos in ipairs(towerSpots) do
		local host = makePart({
			Name = "BasilicaTowerFlood_" .. i,
			Size = Vector3.new(1, 1, 1),
			CFrame = CFrame.new(pos),
			Color = Color3.fromRGB(240, 215, 175),
			Material = Enum.Material.SmoothPlastic,
			Transparency = 1,
			CanCollide = false,
			Parent = container,
		})
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(240, 215, 175)
		pl.Brightness = 2.5
		pl.Range = 60
		pl.Shadows = false
		pl.Parent = host
	end
end

-- =========================================================================
-- 4. RÍO VISIBLE DE NOCHE + CORDILLERA Y VOLCANES CONTRASTADOS Y ALEJADOS
-- =========================================================================
local function upgradeRiverAndVolcanoes()
	-- Ajustar agua de Terrain por si hay agua de terreno presente
	local terrain = Workspace.Terrain
	terrain.WaterColor = Color3.fromRGB(45, 95, 145)
	terrain.WaterReflectance = 0.9
	terrain.WaterTransparency = 0.25

	local bg = getOrCreateFolder(Workspace, "BackgroundScenery")
	local river = bg:FindFirstChild("River")
	if river then
		local waterPart = river:FindFirstChild("AndeanRiverWater")
		if waterPart and waterPart:IsA("BasePart") then
			waterPart.Color = Color3.fromRGB(45, 95, 145)
			waterPart.Material = Enum.Material.SmoothPlastic
			waterPart.Reflectance = 0.55
			waterPart.Transparency = 0.15
		end
	end

	-- Reconstruir AndeanHorizon más alejado (620 - 820 studs) con roca azul-gris media y cumbres nevadas claras
	local oldHorizon = bg:FindFirstChild("AndeanHorizon")
	if oldHorizon then
		oldHorizon:Destroy()
	end
	local horizon = Instance.new("Model")
	horizon.Name = "AndeanHorizon"
	horizon.Parent = bg

	local function buildPeak(name: string, x: number, z: number, baseW: number, height: number, rockCol: Color3, snowCap: boolean)
		local tiers = 5
		for t = 1, tiers do
			local frac = (t - 1) / tiers
			local w = baseW * (1.0 - frac * 0.78)
			local h = (height / tiers) * 1.15
			local y = -22 + frac * height + h * 0.45
			local isSnow = snowCap and (t >= 4)
			makePart({
				Name = string.format("%s_T%d", name, t),
				Size = Vector3.new(w, h, w * 0.9),
				CFrame = CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(t * 24 + (x % 35)), 0),
				Color = isSnow and Color3.fromRGB(215, 225, 240) or rockCol,
				Material = isSnow and Enum.Material.Snow or Enum.Material.Slate,
				CanCollide = false,
				Parent = horizon,
			})
		end
	end

	-- Anillo lejano de cordillera andina (640 a 820 studs -> horizonte limpio, nunca pegado al patio)
	local ridgeCount = 16
	for i = 1, ridgeCount do
		local ang = (i / ridgeCount) * math.pi * 2
		local dist = 640 + (i % 3) * 85
		local mx = math.cos(ang) * dist
		local mz = 40 + math.sin(ang) * dist
		local mh = 190 + (i % 4) * 45
		local mw = 230 + (i % 3) * 60
		local rockCol = Color3.fromRGB(68 + (i % 3) * 4, 78 + (i % 3) * 5, 102 + (i % 3) * 6)
		buildPeak("AndeanRidge_" .. i, mx, mz, mw, mh, rockCol, false)
	end

	-- 2 Volcanes Nevados icónicos detrás de la Basílica reflejando la luz de la luna
	buildPeak("VolcanNevado_Oeste", -310, -720, 350, 440, Color3.fromRGB(68, 78, 102), true)
	buildPeak("VolcanNevado_Este", 340, -750, 330, 410, Color3.fromRGB(68, 78, 102), true)
end

function FixLightingAndGate.Run()
	local removed = removeCentralBrownGatehouse()
	LightingSetup.Apply()
	placeCornerFillLights()
	placeBasilicaArchitecturalLights()
	upgradeRiverAndVolcanoes()

	print(
		string.format(
			"[FixLightingAndGate] Completado: %d pieza(s) de la caseta central eliminadas | Luna llena aplicada | 7 luces de esquina | 8 reflectores en Basílica | Río y Volcanes contrastados.",
			removed
		)
	)
end

return FixLightingAndGate
