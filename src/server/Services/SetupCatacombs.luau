--!strict
-- SetupCatacombs.luau — Montaje de Basilica_Catacombs en Workspace.CatacombsChamber (6000, 120, 0)
-- Incluye colisiones precisas, riachuelo subterráneo con niebla, velas cálidas en Laberinto/Riachuelo,
-- iluminación azul cian en la Cámara del Jefe y puntos de portal Entrada/Salida.
--
-- Ejecutar en Barra de Comandos (Modo Edición):
--   require(game.ServerScriptService.Server.Services.SetupCatacombs:Clone()).Run()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local SetupCatacombs = {}

local CATACOMBS_ORIGIN = Vector3.new(6000, 120, 0)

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

local function findAndArchiveTemplate(name: string): Model?
	local assets = getOrCreateFolder(ReplicatedStorage, "Assets")
	local buildings = getOrCreateFolder(assets, "Buildings")
	local props = assets:FindFirstChild("Props")

	local inWs = Workspace:FindFirstChild(name)
	if inWs and inWs:IsA("Model") then
		local oldArchived = buildings:FindFirstChild(name)
		if oldArchived then
			oldArchived:Destroy()
		end
		inWs.Parent = buildings
		return inWs
	end

	local found = buildings:FindFirstChild(name) or (props and props:FindFirstChild(name))
	if found and found:IsA("Model") then
		return found
	end
	return nil
end

local function getCenterAndSize(inst: Instance): (Vector3, Vector3)
	if inst:IsA("Model") then
		local cf, sz = inst:GetBoundingBox()
		return cf.Position, sz
	elseif inst:IsA("BasePart") then
		return inst.Position, inst.Size
	end
	return Vector3.zero, Vector3.zero
end

function SetupCatacombs.Run()
	local catTemplate = findAndArchiveTemplate("Basilica_Catacombs")
	if not catTemplate then
		warn("[SetupCatacombs] No se encontró Basilica_Catacombs en Workspace ni en ReplicatedStorage.Assets.Buildings.")
		return
	end
	local candleTemplate = findAndArchiveTemplate("Floor_CandleCluster")

	-- 1. Limpiar versiones viejas o duplicados sueltos
	for _, oldName in ipairs({ "CatacombsChamber", "Basilica_Catacombs" }) do
		for _, child in ipairs(Workspace:GetChildren()) do
			if child.Name == oldName then
				child:Destroy()
			end
		end
	end

	local chamber = Instance.new("Folder")
	chamber.Name = "CatacombsChamber"
	chamber.Parent = Workspace

	-- 2. Clonar y montar en (6000, 120, 0) con Persistent + colisiones precisas
	local catModel = catTemplate:Clone()
	catModel.Name = "Basilica_Catacombs"
	catModel.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	catModel.Parent = chamber

	local preciseKeywords = { "Floor", "Walls", "Channel", "Throne" }
	local function needsPrecise(full: string): boolean
		for _, kw in ipairs(preciseKeywords) do
			if string.find(full, kw, 1, true) then
				return true
			end
		end
		return false
	end

	for _, d in ipairs(catModel:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			local fullName = d.Name .. " " .. (d.Parent and d.Parent.Name or "")
			if string.find(fullName, "NoCollide", 1, true)
				or string.find(fullName, "Vaults", 1, true)
				or string.find(fullName, "BossArena_Arches", 1, true)
			then
				d.CanCollide = false
			else
				d.CanCollide = true
				if d:IsA("MeshPart") and needsPrecise(fullName) then
					pcall(function()
						d.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
					end)
				end
			end
		end
	end

	-- Escalar a tamaño real Roblox (1 m = 3.5714 studs) si llegó en metros desde Blender
	local _, rawSz = catModel:GetBoundingBox()
	if rawSz.Y > 8 and rawSz.Y < 50 then
		catModel:ScaleTo(3.5714)
	end

	-- Ubicar en (6000, 120, 0) y alinear la cara superior del piso del Laberinto en Y = 120.0
	catModel:PivotTo(CFrame.new(CATACOMBS_ORIGIN))
	local labFloor = catModel:FindFirstChild("Catacombs_Labyrinth_Floor", true)
	local bossFloor = catModel:FindFirstChild("BossArena_Floor", true)
	local streamChan = catModel:FindFirstChild("Catacombs_Stream_Channel", true)
	local throneInst = catModel:FindFirstChild("BossArena_Throne", true)

	local floorTopY = CATACOMBS_ORIGIN.Y
	if labFloor then
		local fPos, fSz = getCenterAndSize(labFloor)
		local curTop = fPos.Y + fSz.Y * 0.5
		catModel:PivotTo(catModel:GetPivot() + Vector3.new(0, CATACOMBS_ORIGIN.Y - curTop, 0))
		local fPos2, fSz2 = getCenterAndSize(labFloor)
		floorTopY = fPos2.Y + fSz2.Y * 0.5
	end

	-- Determinar dirección Norte (hacia la Cámara del Jefe) vs Sur (Entrada)
	local labPos, labSz = if labFloor then getCenterAndSize(labFloor) else CATACOMBS_ORIGIN, Vector3.new(120, 2, 160)
	local bossPos, bossSz = if bossFloor then getCenterAndSize(bossFloor) else CATACOMBS_ORIGIN + Vector3.new(0, 0, -280), Vector3.new(150, 2, 200)
	local northSign = if bossPos.Z < labPos.Z then -1 else 1
	local entryEdgeZ = labPos.Z - northSign * (labSz.Z * 0.5)

	local function makeMarker(name: string, cf: CFrame, size: Vector3): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = cf
		p.Transparency = 1
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.Parent = chamber
		return p
	end

	-- 3. Puntos de portal (Entrada + Salida de regreso a la Basílica + Centro de Arena del Jefe)
	local spawnPos = Vector3.new(bossPos.X, floorTopY + 3.2, entryEdgeZ + northSign * 14.0)
	makeMarker(
		"CatacombsEntranceSpawn",
		CFrame.lookAt(spawnPos, spawnPos + Vector3.new(0, 0, northSign * 40.0)),
		Vector3.new(6, 1, 6)
	)
	makeMarker(
		"CatacombsExitTrigger",
		CFrame.new(bossPos.X, floorTopY + 5.0, entryEdgeZ + northSign * 4.5),
		Vector3.new(14, 10, 5)
	)
	makeMarker("BossArenaCenter", CFrame.new(bossPos.X, floorTopY + 3.2, bossPos.Z), Vector3.new(10, 1, 10))

	-- 4. Riachuelo subterráneo QUE FLUYE DE VERDAD (cruza por debajo de ambas rejas hasta el fondo de los túneles oscuros)
	if streamChan then
		local cPos, cSz = getCenterAndSize(streamChan)
		local water = Instance.new("Part")
		water.Name = "CatacombsStreamWater"
		water.Size = Vector3.new(math.max(12, cSz.X * 0.78), 2.4, cSz.Z * 0.98)
		water.CFrame = CFrame.new(cPos.X, floorTopY - 2.3, cPos.Z)
		water.Color = Color3.fromRGB(18, 45, 58)
		water.Material = Enum.Material.Glass
		water.Transparency = 0.25
		water.Reflectance = 0.45
		water.Anchored = true
		water.CanCollide = false
		water.CanQuery = false
		water.Parent = chamber

		-- 2 capas de Texture en Top animadas por BasilicaPortalService (OffsetStudsV continuo)
		local flow1 = Instance.new("Texture")
		flow1.Name = "StreamFlowLayer1"
		flow1.Face = Enum.NormalId.Top
		flow1.Texture = "rbxasset://textures/water/normal_01.dds"
		flow1.Color3 = Color3.fromRGB(120, 195, 220)
		flow1.Transparency = 0.58
		flow1.StudsPerTileU = 10
		flow1.StudsPerTileV = 14
		flow1.Parent = water

		local flow2 = Instance.new("Texture")
		flow2.Name = "StreamFlowLayer2"
		flow2.Face = Enum.NormalId.Top
		flow2.Texture = "rbxasset://textures/water/normal_02.dds"
		flow2.Color3 = Color3.fromRGB(180, 225, 240)
		flow2.Transparency = 0.72
		flow2.StudsPerTileU = 7
		flow2.StudsPerTileV = 9
		flow2.OffsetStudsU = 3.5
		flow2.Parent = water

		local mist = Instance.new("ParticleEmitter")
		mist.Name = "StreamMist"
		mist.Color = ColorSequence.new(Color3.fromRGB(130, 185, 205), Color3.fromRGB(70, 110, 135))
		mist.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.0),
			NumberSequenceKeypoint.new(0.35, 0.65),
			NumberSequenceKeypoint.new(1, 1.0),
		})
		mist.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 5), NumberSequenceKeypoint.new(1, 10) })
		mist.Lifetime = NumberRange.new(3.5, 5.5)
		mist.Rate = 16
		mist.Speed = NumberRange.new(2.0, 3.8)
		mist.EmissionDirection = if northSign < 0 then Enum.NormalId.Front else Enum.NormalId.Back
		mist.Parent = water

		-- Espuma blanca suave y bruma justo en ambas rejas y debajo del puente de piedra
		for _, fzOff in ipairs({ -cSz.Z * 0.34, 0, cSz.Z * 0.34 }) do
			local foamPad = makeMarker("StreamFoamPad", CFrame.new(cPos.X, floorTopY - 1.0, cPos.Z + fzOff), Vector3.new(12, 0.5, 8))
			local foam = Instance.new("ParticleEmitter")
			foam.Name = "StreamFoam"
			foam.Color = ColorSequence.new(Color3.fromRGB(220, 242, 250), Color3.fromRGB(130, 185, 205))
			foam.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.85),
				NumberSequenceKeypoint.new(0.4, 0.45),
				NumberSequenceKeypoint.new(1, 1.0),
			})
			foam.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.4), NumberSequenceKeypoint.new(1, 3.2) })
			foam.Lifetime = NumberRange.new(1.5, 2.8)
			foam.Rate = 14
			foam.Speed = NumberRange.new(1.8, 3.4)
			foam.EmissionDirection = if northSign < 0 then Enum.NormalId.Front else Enum.NormalId.Back
			foam.Parent = foamPad
		end
	end

	-- 5. Niebla baja densa subterránea cubriendo todo el Laberinto 7x7
	local fogFolder = Instance.new("Model")
	fogFolder.Name = "CatacombsLowFog"
	fogFolder.Parent = chamber
	for gx = -1, 1 do
		for gz = -1, 1 do
			local pad = makeMarker(
				"MazeFogPad",
				CFrame.new(labPos.X + gx * (labSz.X * 0.30), floorTopY + 0.6, labPos.Z + gz * (labSz.Z * 0.30)),
				Vector3.new(52, 0.4, 52)
			)
			pad.Parent = fogFolder
			local m = Instance.new("ParticleEmitter")
			m.Name = "CatacombFloorMist"
			m.Color = ColorSequence.new(Color3.fromRGB(95, 105, 125), Color3.fromRGB(48, 55, 72))
			m.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1.0),
				NumberSequenceKeypoint.new(0.35, 0.64),
				NumberSequenceKeypoint.new(0.75, 0.72),
				NumberSequenceKeypoint.new(1, 1.0),
			})
			m.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 7), NumberSequenceKeypoint.new(1, 13) })
			m.Lifetime = NumberRange.new(5.0, 8.0)
			m.Rate = 10
			m.Speed = NumberRange.new(0.3, 0.9)
			m.SpreadAngle = Vector2.new(180, 15)
			m.Parent = pad
		end
	end

	-- 6. Iluminación sombría pero 100% legible: velas en el Laberinto 7x7 + Riachuelo + luces superiores en Cámara del Jefe
	local candlesFolder = Instance.new("Model")
	candlesFolder.Name = "CatacombsCandles"
	candlesFolder.Parent = chamber

	-- Cuadrícula de velas en intersecciones, esquinas y frente a los símbolos de secta del Laberinto 7x7
	local warmSpots: { Vector3 } = {}
	local stepX = labSz.X / 7.0
	local stepZ = labSz.Z / 7.0
	local mazeStartX = labPos.X - labSz.X * 0.5
	local mazeStartZ = entryEdgeZ
	local keyCells = {
		{ 3, 0 }, { 3, 1 }, { 4, 1 }, { 5, 1 }, { 6, 1 },
		{ 1, 1 }, { 0, 1 }, { 1, 2 }, { 2, 2 }, { 5, 2 },
		{ 3, 3 }, { 4, 3 }, { 5, 3 }, { 0, 3 },
		{ 1, 4 }, { 2, 4 }, { 3, 4 }, { 4, 4 }, { 5, 4 },
		{ 0, 5 }, { 1, 5 }, { 2, 5 }, { 5, 5 }, { 6, 5 },
		{ 2, 6 }, { 4, 6 },
	}
	for _, cell in ipairs(keyCells) do
		local cx = mazeStartX + (cell[1] + 0.5) * stepX
		local cz = mazeStartZ + northSign * ((cell[2] + 0.5) * stepZ)
		table.insert(warmSpots, Vector3.new(cx, floorTopY, cz))
	end

	if streamChan then
		local cPos, cSz = getCenterAndSize(streamChan)
		for _, zOff in ipairs({ -cSz.Z * 0.28, 0, cSz.Z * 0.28 }) do
			table.insert(warmSpots, Vector3.new(cPos.X - 16.0, floorTopY, cPos.Z + zOff))
			table.insert(warmSpots, Vector3.new(cPos.X + 16.0, floorTopY, cPos.Z + zOff))
		end
	end

	for idx, spot in ipairs(warmSpots) do
		local host: BasePart?
		if candleTemplate then
			local cClone = candleTemplate:Clone()
			cClone.Name = "CatacombCandle_" .. idx
			cClone.Parent = candlesFolder
			local _, cSz = cClone:GetBoundingBox()
			if cSz.Y > 0.1 and cSz.Y < 1.5 then
				cClone:ScaleTo(2.6 / cSz.Y)
			end
			cClone:PivotTo(CFrame.new(spot) * CFrame.Angles(0, math.rad(idx * 53), 0))
			local cCF, cNewSz = cClone:GetBoundingBox()
			cClone:PivotTo(cClone:GetPivot() + Vector3.new(0, spot.Y - (cCF.Position.Y - cNewSz.Y * 0.5), 0))
			for _, d in ipairs(cClone:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = true
					d.CanCollide = false
				end
			end
			host = cClone:FindFirstChildWhichIsA("BasePart", true)
		else
			local fb = Instance.new("Part")
			fb.Name = "CatacombTorch_" .. idx
			fb.Size = Vector3.new(1.2, 2.2, 1.2)
			fb.CFrame = CFrame.new(spot + Vector3.new(0, 1.1, 0))
			fb.Color = Color3.fromRGB(234, 224, 200)
			fb.Material = Enum.Material.SmoothPlastic
			fb.Anchored = true
			fb.CanCollide = false
			fb.Parent = candlesFolder
			host = fb
		end

		if host then
			local pl = Instance.new("PointLight")
			pl.Name = "CandleFlicker"
			pl.Color = Color3.fromRGB(255, 145, 55)
			pl.Range = 32
			pl.Brightness = 2.1
			pl.Shadows = false
			pl.Parent = host
		end
	end

	-- Luces azul cian en costados + LUCES SUPERIORES FRÍAS (azul hielo / luz de luna) iluminando los arcos altos y bóveda estrellada!
	local bossLights = Instance.new("Folder")
	bossLights.Name = "BossArenaLights"
	bossLights.Parent = chamber

	local function addArenaLight(name: string, pos: Vector3, col: Color3, range: number, bright: number)
		local p = makeMarker(name, CFrame.new(pos), Vector3.new(2, 2, 2))
		p.Parent = bossLights
		local pl = Instance.new("PointLight")
		pl.Color = col
		pl.Range = range
		pl.Brightness = bright
		pl.Shadows = false
		pl.Parent = p
	end

	for _, zFrac in ipairs({ -0.34, 0.0, 0.34 }) do
		local lz = bossPos.Z + zFrac * bossSz.Z
		-- Costados cerca de los vitrales cian
		addArenaLight("BossCyanL", Vector3.new(bossPos.X - bossSz.X * 0.38, floorTopY + 32, lz), Color3.fromRGB(70, 185, 225), 60, 1.9)
		addArenaLight("BossCyanR", Vector3.new(bossPos.X + bossSz.X * 0.38, floorTopY + 32, lz), Color3.fromRGB(70, 185, 225), 60, 1.9)
		-- Columnas altas + centro de la bóveda (azul hielo / luz de luna para lucir arcos góticos y techo estrellado!)
		addArenaLight("BossUpperL", Vector3.new(bossPos.X - bossSz.X * 0.30, floorTopY + 66, lz), Color3.fromRGB(110, 175, 220), 60, 2.0)
		addArenaLight("BossUpperR", Vector3.new(bossPos.X + bossSz.X * 0.30, floorTopY + 66, lz), Color3.fromRGB(110, 175, 220), 60, 2.0)
		addArenaLight("BossVaultCenter", Vector3.new(bossPos.X, floorTopY + 74, lz), Color3.fromRGB(110, 175, 220), 60, 2.0)
	end

	if throneInst then
		local tPos = getCenterAndSize(throneInst)
		addArenaLight("BossThroneFocus", Vector3.new(tPos.X, floorTopY + 28, tPos.Z - northSign * 14), Color3.fromRGB(165, 220, 255), 55, 2.3)
	end

	-- 7. Carpeta CatacombsEnemySpawns (8 marcadores apoyados por Raycast) + BossSpawnPoint + Red de seguridad anti-vacío
	local function raycastCatacombsFloor(x: number, z: number): number
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { catModel }
		local res = Workspace:Raycast(Vector3.new(x, floorTopY + 12, z), Vector3.new(0, -28, 0), params)
		return res and res.Position.Y or floorTopY
	end

	local enemySpawnsFolder = Instance.new("Folder")
	enemySpawnsFolder.Name = "CatacombsEnemySpawns"
	enemySpawnsFolder.Parent = chamber

	local spawnCoords: { { Name: string, X: number, Z: number } } = {
		-- 3 callejones sin salida / cámaras de osario (emboscadas)
		{ Name = "Ambush_DeadEnd_SW", X = mazeStartX + 0.5 * stepX, Z = mazeStartZ + northSign * (0.5 * stepZ) },
		{ Name = "Ambush_OssuaryChamber_W", X = mazeStartX + 1.5 * stepX, Z = mazeStartZ + northSign * (2.5 * stepZ) },
		{ Name = "Ambush_OssuaryChamber_E", X = mazeStartX + 4.5 * stepX, Z = mazeStartZ + northSign * (4.5 * stepZ) },
		-- 3 intersecciones clave del laberinto
		{ Name = "Maze_Junction_South", X = mazeStartX + 3.5 * stepX, Z = mazeStartZ + northSign * (1.5 * stepZ) },
		{ Name = "Maze_Junction_East", X = mazeStartX + 5.5 * stepX, Z = mazeStartZ + northSign * (3.5 * stepZ) },
		{ Name = "Maze_Junction_North", X = mazeStartX + 2.5 * stepX, Z = mazeStartZ + northSign * (5.5 * stepZ) },
	}
	if streamChan then
		local cPos, cSz = getCenterAndSize(streamChan)
		-- 2 andenes laterales de la Galería del Riachuelo (lejos del canal de agua)
		table.insert(spawnCoords, { Name = "Stream_Promenade_West", X = cPos.X - 16.5, Z = cPos.Z - northSign * (cSz.Z * 0.16) })
		table.insert(spawnCoords, { Name = "Stream_Promenade_East", X = cPos.X + 16.5, Z = cPos.Z + northSign * (cSz.Z * 0.16) })
	end

	for _, sp in ipairs(spawnCoords) do
		local gy = raycastCatacombsFloor(sp.X, sp.Z)
		local marker = makeMarker(sp.Name, CFrame.new(sp.X, gy + 0.5, sp.Z), Vector3.new(4, 1, 4))
		marker.Parent = enemySpawnsFolder
	end

	-- BossSpawnPoint: centrado frente a las escalinatas del Trono mirando hacia la entrada de la cámara
	local bossSpawnZ = bossPos.Z + northSign * (bossSz.Z * 0.24)
	if throneInst then
		local tPos = getCenterAndSize(throneInst)
		bossSpawnZ = tPos.Z - northSign * 26.0
	end
	local bossFloorY = raycastCatacombsFloor(bossPos.X, bossSpawnZ)
	makeMarker(
		"BossSpawnPoint",
		CFrame.lookAt(
			Vector3.new(bossPos.X, bossFloorY + 1.0, bossSpawnZ),
			Vector3.new(bossPos.X, bossFloorY + 1.0, bossPos.Z - northSign * (bossSz.Z * 0.45))
		),
		Vector3.new(10, 1, 10)
	)

	-- Red de seguridad anti-vacío (perímetro exterior invisible CanCollide = true + malla de contención inferior)
	local barrierFolder = Instance.new("Folder")
	barrierFolder.Name = "AntiVoidBarrier"
	barrierFolder.Parent = chamber
	local mCF, mSz = catModel:GetBoundingBox()
	local mPos = mCF.Position
	local function addBarrier(name: string, pos: Vector3, size: Vector3)
		local b = Instance.new("Part")
		b.Name = name
		b.Size = size
		b.CFrame = CFrame.new(pos)
		b.Transparency = 1
		b.Anchored = true
		b.CanCollide = true
		b.CanQuery = false
		b.Parent = barrierFolder
	end
	addBarrier("Barrier_West", Vector3.new(mPos.X - mSz.X * 0.5 - 3, mPos.Y, mPos.Z), Vector3.new(6, mSz.Y + 40, mSz.Z + 16))
	addBarrier("Barrier_East", Vector3.new(mPos.X + mSz.X * 0.5 + 3, mPos.Y, mPos.Z), Vector3.new(6, mSz.Y + 40, mSz.Z + 16))
	addBarrier("Barrier_South", Vector3.new(mPos.X, mPos.Y, mPos.Z - mSz.Z * 0.5 - 3), Vector3.new(mSz.X + 16, mSz.Y + 40, 6))
	addBarrier("Barrier_North", Vector3.new(mPos.X, mPos.Y, mPos.Z + mSz.Z * 0.5 + 3), Vector3.new(mSz.X + 16, mSz.Y + 40, 6))
	addBarrier("Barrier_UnderFloor", Vector3.new(mPos.X, floorTopY - 14, mPos.Z), Vector3.new(mSz.X + 20, 4, mSz.Z + 20))

	print(string.format("[SetupCatacombs] Montaje completo: %d velas + %d EnemySpawns + BossSpawnPoint + AntiVoidBarrier.", #warmSpots, #spawnCoords))
end

return SetupCatacombs
