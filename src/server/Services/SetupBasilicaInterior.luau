--!strict
-- SetupBasilicaInterior.luau — Análisis y montaje final de Basilica_Interior (3 pisos + Catacumbas)
-- en Workspace.BasilicaInteriorChamber (3000, 120, 0), con puntos exactos de teletransporte,
-- 30 racimos de Floor_CandleCluster parpadeantes y niebla baja a ras del suelo.
--
-- Ejecutar en Barra de Comandos (Modo Edición):
--   require(game.ServerScriptService.Server.Services.SetupBasilicaInterior:Clone()).Run()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local SetupBasilicaInterior = {}

local INTERIOR_ORIGIN = Vector3.new(3000, 120, 0)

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

	-- Prioridad: si el usuario acaba de importar una versión nueva en Workspace, usar esa y archivarla en Buildings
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

function SetupBasilicaInterior.Run()
	local interiorTemplate = findAndArchiveTemplate("Basilica_Interior")
	if not interiorTemplate then
		warn("[SetupBasilicaInterior] No se encontró Basilica_Interior en Workspace ni en ReplicatedStorage.Assets.Buildings.")
		return
	end
	local candleTemplate = findAndArchiveTemplate("Floor_CandleCluster")

	-- 1. Limpiar cualquier cámara interior vieja o duplicado suelto en Workspace
	for _, oldName in ipairs({ "BasilicaInteriorZone", "BasilicaInteriorChamber", "Basilica_Interior" }) do
		for _, child in ipairs(Workspace:GetChildren()) do
			if child.Name == oldName then
				child:Destroy()
			end
		end
	end

	local chamber = Instance.new("Folder")
	chamber.Name = "BasilicaInteriorChamber"
	chamber.Parent = Workspace

	-- 2. Clonar Basilica_Interior, reportar sub-mallas detectadas y ubicar en (3000, 120, 0)
	local interior = interiorTemplate:Clone()
	interior.Name = "Basilica_Interior"
	interior.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	interior.Parent = chamber

	local detectedSubs: { string } = {}
	for _, ch in ipairs(interior:GetChildren()) do
		table.insert(detectedSubs, ch.Name)
	end
	print("[SetupBasilicaInterior] Sub-mallas detectadas en Basilica_Interior: " .. table.concat(detectedSubs, ", "))

	local preciseKeywords = { "Floor", "Stairs", "Galleries", "Bridge", "Room", "Catacombs", "MiniBoss", "Altar", "Walls" }
	local function needsPreciseCollision(inst: Instance): boolean
		local full = inst.Name .. " " .. (inst.Parent and inst.Parent.Name or "")
		for _, kw in ipairs(preciseKeywords) do
			if string.find(full, kw, 1, true) then
				return true
			end
		end
		return false
	end

	for _, d in ipairs(interior:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			local fullName = d.Name .. " " .. (d.Parent and d.Parent.Name or "")
			if string.find(fullName, "NoCollide", 1, true) or string.find(fullName, "Handrails", 1, true) then
				d.CanCollide = false
			else
				d.CanCollide = true
				if d:IsA("MeshPart") and needsPreciseCollision(d) then
					pcall(function()
						d.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
					end)
				end
			end
		end
	end

	-- Escalar a tamaño real Roblox (1 m = 3.5714 studs) si el modelo llegó en metros desde Blender
	local _, rawSz = interior:GetBoundingBox()
	if rawSz.Y > 8 and rawSz.Y < 65 then
		interior:ScaleTo(3.5714)
	end

	-- Centrar X/Z usando la caja completa de la Basílica (L1_Walls o GetBoundingBox) y alinear
	-- únicamente la altura Y a la cara superior de L1_Floor_Main en Y = 120.0
	interior:PivotTo(CFrame.new(INTERIOR_ORIGIN))
	local refInst = interior:FindFirstChild("L1_Walls", true) or interior
	local refPos = getCenterAndSize(refInst)
	interior:PivotTo(interior:GetPivot() + Vector3.new(INTERIOR_ORIGIN.X - refPos.X, 0, INTERIOR_ORIGIN.Z - refPos.Z))

	local flInst = interior:FindFirstChild("L1_Floor_Main", true)
		or interior:FindFirstChild("L1_Floor", true)
		or interior:FindFirstChild("Interior_Floor", true)
	local floorTopY = INTERIOR_ORIGIN.Y
	local fPos2, fSz2 = INTERIOR_ORIGIN, Vector3.new(100, 2, 200)
	if flInst then
		local fPos, fSz = getCenterAndSize(flInst)
		local curFloorTop = fPos.Y + fSz.Y * 0.5
		interior:PivotTo(interior:GetPivot() + Vector3.new(0, INTERIOR_ORIGIN.Y - curFloorTop, 0))
		fPos2, fSz2 = getCenterAndSize(flInst)
		floorTopY = fPos2.Y + fSz2.Y * 0.5
	end

	-- Detectar posición exacta del Altar y de la Entrada (extremo opuesto al altar)
	local altarInst = interior:FindFirstChild("L1_Altar", true) or interior:FindFirstChild("Interior_Altar", true)
	local altarPos = Vector3.new(INTERIOR_ORIGIN.X, floorTopY, INTERIOR_ORIGIN.Z - 102.0)
	if altarInst then
		altarPos = getCenterAndSize(altarInst)
	end
	local entranceSign = if altarPos.Z < INTERIOR_ORIGIN.Z then 1 else -1

	-- 3. Puntos de teletransporte exactos (invisibles, anclados, CanCollide = false)
	local function makeTrigger(name: string, cf: CFrame, size: Vector3): Part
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

	-- Calcular la entrada directamente desde el borde real de L1_Floor_Main para garantizar piso sólido debajo
	local entranceEdgeZ = fPos2.Z + entranceSign * (fSz2.Z * 0.5)
	local entranceZ = entranceEdgeZ - entranceSign * 18.0
	local exitDoorZ = entranceEdgeZ - entranceSign * 4.5

	-- Punto de llegada frente a la entrada interior mirando hacia el Altar Mayor
	makeTrigger(
		"InteriorEntranceSpawn",
		CFrame.lookAt(
			Vector3.new(INTERIOR_ORIGIN.X, floorTopY + 3.2, entranceZ),
			Vector3.new(INTERIOR_ORIGIN.X, floorTopY + 3.2, altarPos.Z)
		),
		Vector3.new(6, 1, 6)
	)

	-- Trigger pegado al portón interior de salida
	makeTrigger(
		"InteriorExitTrigger",
		CFrame.new(INTERIOR_ORIGIN.X, floorTopY + 5.0, exitDoorZ),
		Vector3.new(14, 10, 4)
	)

	-- Trigger al final de la escalinata Catacombs_Gate / Catacombs_Stairs (frente al Gran Portón de Cripta)
	local catInst = interior:FindFirstChild("Catacombs_Gate", true)
		or interior:FindFirstChild("Catacombs_Stairs", true)
		or interior:FindFirstChild("Catacombs_Descent", true)
	local catGatePos = Vector3.new(INTERIOR_ORIGIN.X + 41.0, floorTopY - 19.0, altarPos.Z - entranceSign * 36.0)
	if catInst then
		local cPos, cSz = getCenterAndSize(catInst)
		catGatePos = Vector3.new(cPos.X, cPos.Y - cSz.Y * 0.35, cPos.Z - entranceSign * (cSz.Z * 0.42))
	end
	makeTrigger("CatacombsGateTrigger", CFrame.new(catGatePos), Vector3.new(10, 8, 6))

	-- Punto dedicado de retorno desde las Catacumbas sobre el descanso sólido frente al portón mirando hacia la escalera de subida
	local catReturnPos = catGatePos + Vector3.new(0, 1.5, entranceSign * 10.0)
	makeTrigger(
		"CatacombsReturnSpawn",
		CFrame.lookAt(catReturnPos, catReturnPos + Vector3.new(0, 2.0, entranceSign * 24.0)),
		Vector3.new(6, 1, 6)
	)

	-- Triggers de la Cámara del Mini-Jefe (Torre de la Linterna: L4_MiniBoss_Chamber + MiniBoss_LockedGate)
	local mbChamber = interior:FindFirstChild("L4_MiniBoss_Chamber", true)
	local mbGate = interior:FindFirstChild("MiniBoss_LockedGate", true)
	local mbFloorY = floorTopY + 87.5
	local mbCenter = Vector3.new(INTERIOR_ORIGIN.X, mbFloorY, altarPos.Z - entranceSign * 58.0)
	if mbChamber then
		local mPos, mSz = getCenterAndSize(mbChamber)
		mbFloorY = mPos.Y - mSz.Y * 0.5 + 2.2
		mbCenter = Vector3.new(mPos.X, mbFloorY, mPos.Z)
	end
	local gatePos = mbCenter + Vector3.new(0, 8.0, entranceSign * 31.0)
	if mbGate then
		gatePos = getCenterAndSize(mbGate)
	end
	makeTrigger("MiniBossGatePromptAnchor", CFrame.new(gatePos + Vector3.new(0, 0, entranceSign * 2.5)), Vector3.new(14, 14, 6))
	makeTrigger(
		"MiniBossSpawn",
		CFrame.lookAt(
			Vector3.new(mbCenter.X, mbFloorY + 3.2, gatePos.Z - entranceSign * 14.0),
			Vector3.new(mbCenter.X, mbFloorY + 3.2, mbCenter.Z)
		),
		Vector3.new(6, 1, 6)
	)
	makeTrigger("MiniBossExitTrigger", CFrame.new(gatePos - Vector3.new(0, 1.0, entranceSign * 6.0)), Vector3.new(12, 10, 6))
	makeTrigger(
		"MiniBossBridgeReturn",
		CFrame.lookAt(
			Vector3.new(gatePos.X, mbFloorY + 3.2, gatePos.Z + entranceSign * 8.0),
			Vector3.new(gatePos.X, mbFloorY + 3.2, gatePos.Z + entranceSign * 30.0)
		),
		Vector3.new(6, 1, 6)
	)

	-- Luz dorada ambiental dentro de la Torre de la Linterna (Cámara del Mini-Jefe)
	local lanternLightPart = makeTrigger("MiniBossLanternGlow", CFrame.new(mbCenter + Vector3.new(0, 22.0, 0)), Vector3.new(2, 2, 2))
	local lGlow = Instance.new("PointLight")
	lGlow.Name = "LanternTowerLight"
	lGlow.Color = Color3.fromRGB(255, 209, 92)
	lGlow.Range = 60
	lGlow.Brightness = 2.6
	lGlow.Shadows = false
	lGlow.Parent = lanternLightPart

	-- 4. Distribuir racimos de Floor_CandleCluster con PointLight parpadeante + niebla baja
	local candlesFolder = Instance.new("Model")
	candlesFolder.Name = "InteriorCandles"
	candlesFolder.Parent = chamber

	local candleSpots: { Vector3 } = {}
	-- 14 racimos bordeando el pasillo central de rombos (X = ±18)
	for _, zOff in ipairs({ -108, -76, -44, -12, 20, 52, 84 }) do
		table.insert(candleSpots, Vector3.new(INTERIOR_ORIGIN.X - 18.0, floorTopY, INTERIOR_ORIGIN.Z + zOff))
		table.insert(candleSpots, Vector3.new(INTERIOR_ORIGIN.X + 18.0, floorTopY, INTERIOR_ORIGIN.Z + zOff))
	end
	-- 8 racimos en bases de columnas góticas (X = ±30)
	for _, zOff in ipairs({ -84, -28, 28, 84 }) do
		table.insert(candleSpots, Vector3.new(INTERIOR_ORIGIN.X - 30.0, floorTopY, INTERIOR_ORIGIN.Z + zOff))
		table.insert(candleSpots, Vector3.new(INTERIOR_ORIGIN.X + 30.0, floorTopY, INTERIOR_ORIGIN.Z + zOff))
	end
	-- 6 racimos en semicírculo alrededor del Altar Mayor
	for i = 0, 5 do
		local ang = math.rad(-75 + i * 30)
		local cx = altarPos.X + math.sin(ang) * 28.0
		local cz = altarPos.Z + entranceSign * math.cos(ang) * 25.0
		table.insert(candleSpots, Vector3.new(cx, floorTopY, cz))
	end
	-- 2 racimos flanqueando el Portón de las Catacumbas
	table.insert(candleSpots, catGatePos + Vector3.new(-4.5, -2.0, entranceSign * 4.0))
	table.insert(candleSpots, catGatePos + Vector3.new(4.5, -2.0, entranceSign * 4.0))

	-- Velas en las 2 habitaciones del Piso 1 (Sacristía y Reliquias) y las 2 salas del Piso 2
	for _, roomName in ipairs({ "L1_Room_Sacristia", "L1_Room_Reliquias", "L2_Room_NorthWest", "L2_Room_NorthEast" }) do
		local rInst = interior:FindFirstChild(roomName, true)
		if rInst then
			local rPos, rSz = getCenterAndSize(rInst)
			local rFloorY = rPos.Y - rSz.Y * 0.5 + 1.4
			table.insert(candleSpots, Vector3.new(rPos.X - rSz.X * 0.25, rFloorY, rPos.Z - rSz.Z * 0.25))
			table.insert(candleSpots, Vector3.new(rPos.X + rSz.X * 0.25, rFloorY, rPos.Z + rSz.Z * 0.25))
		end
	end

	-- 6 racimos en círculo alrededor de la Cámara del Mini-Jefe (Torre de la Linterna)
	for i = 0, 5 do
		local ang = math.rad(i * 60)
		table.insert(candleSpots, Vector3.new(mbCenter.X + math.cos(ang) * 22.0, mbFloorY, mbCenter.Z + math.sin(ang) * 22.0))
	end

	for idx, spot in ipairs(candleSpots) do
		local host: BasePart?
		if candleTemplate then
			local cClone = candleTemplate:Clone()
			cClone.Name = "FloorCandle_" .. idx
			cClone.Parent = candlesFolder
			local _, cSz = cClone:GetBoundingBox()
			if cSz.Y > 0.1 and cSz.Y < 1.5 then
				cClone:ScaleTo(2.7 / cSz.Y)
			end
			cClone:PivotTo(CFrame.new(spot) * CFrame.Angles(0, math.rad(idx * 47), 0))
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
			fb.Name = "CandleFallback_" .. idx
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
			pl.Color = Color3.fromRGB(255, 165, 75)
			pl.Range = 28
			pl.Brightness = 1.9
			pl.Shadows = false
			pl.Parent = host

			local spark = Instance.new("ParticleEmitter")
			spark.Name = "CandleFlameSparks"
			spark.Color = ColorSequence.new(Color3.fromRGB(255, 195, 85), Color3.fromRGB(255, 95, 35))
			spark.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0) })
			spark.Lifetime = NumberRange.new(0.4, 0.9)
			spark.Rate = 4
			spark.Speed = NumberRange.new(0.8, 1.8)
			spark.LightEmission = 1
			spark.Parent = host
		end
	end

	-- Niebla baja mística a ras del piso de toda la nave, habitaciones laterales y Cámara del Mini-Jefe
	local fogFolder = Instance.new("Model")
	fogFolder.Name = "InteriorLowFog"
	fogFolder.Parent = chamber
	local function addFogPad(pos: Vector3, size: Vector3)
		local pad = Instance.new("Part")
		pad.Name = "FogEmitterPad"
		pad.Size = size
		pad.CFrame = CFrame.new(pos)
		pad.Transparency = 1
		pad.Anchored = true
		pad.CanCollide = false
		pad.CanQuery = false
		pad.Parent = fogFolder

		local mist = Instance.new("ParticleEmitter")
		mist.Name = "GothicFloorMist"
		mist.Color = ColorSequence.new(Color3.fromRGB(115, 130, 160), Color3.fromRGB(65, 75, 100))
		mist.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.0),
			NumberSequenceKeypoint.new(0.35, 0.78),
			NumberSequenceKeypoint.new(0.75, 0.82),
			NumberSequenceKeypoint.new(1, 1.0),
		})
		mist.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 8), NumberSequenceKeypoint.new(1, 14) })
		mist.Lifetime = NumberRange.new(5.5, 8.5)
		mist.Rate = 6
		mist.Speed = NumberRange.new(0.3, 0.9)
		mist.SpreadAngle = Vector2.new(180, 15)
		mist.Parent = pad
	end

	for _, zOff in ipairs({ -105, -52, 0, 52, 105 }) do
		addFogPad(Vector3.new(INTERIOR_ORIGIN.X, floorTopY + 0.6, INTERIOR_ORIGIN.Z + zOff), Vector3.new(80, 0.4, 48))
	end
	for _, roomName in ipairs({ "L1_Room_Sacristia", "L1_Room_Reliquias" }) do
		local rInst = interior:FindFirstChild(roomName, true)
		if rInst then
			local rPos, rSz = getCenterAndSize(rInst)
			addFogPad(Vector3.new(rPos.X, floorTopY + 0.6, rPos.Z), Vector3.new(math.max(20, rSz.X * 0.7), 0.4, math.max(20, rSz.Z * 0.7)))
		end
	end
	addFogPad(Vector3.new(mbCenter.X, mbFloorY + 0.6, mbCenter.Z), Vector3.new(44, 0.4, 44))

	print(string.format("[SetupBasilicaInterior] Montaje completo en Workspace.BasilicaInteriorChamber: 3 triggers + %d racimos de velas + niebla baja.", #candleSpots))
end

return SetupBasilicaInterior
