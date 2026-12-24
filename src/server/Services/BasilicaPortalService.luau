--!strict
-- BasilicaPortalService.luau — Todos los portales blindados con SafeTeleport:
--   1. Plaza <-> Basílica (InteriorEntranceSpawn / InteriorExitTrigger)
--   2. Basílica <-> Catacumbas (CatacombsGateTrigger / CatacombsExitTrigger -> CatacombsReturnSpawn)
--   3. Puente L3 <-> Cámara del Mini-Jefe (MiniBoss_LockedGate con llave / MiniBossExitTrigger)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local BasilicaPortalService = {}
local teleportDebounce: { [number]: number } = {}

Players.PlayerRemoving:Connect(function(plr: Player)
	teleportDebounce[plr.UserId] = nil
end)

local function getChamber(): Instance?
	return Workspace:FindFirstChild("BasilicaInteriorChamber") or Workspace:FindFirstChild("BasilicaInteriorZone")
end

local function ensurePersistentModels(container: Instance?)
	if not container then
		return
	end
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("Model") then
			pcall(function()
				child.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
			end)
		end
	end
end

local function getExteriorDoorAnchor(): (BasePart?, CFrame)
	local sw = Workspace:FindFirstChild("StaticWorld")
	local doors = (sw and sw:FindFirstChild("BasilicaDoors")) or Workspace:FindFirstChild("BasilicaDoors", true)
	if doors then
		local centerBody = doors:FindFirstChild("Center_Body", true)
			or doors:FindFirstChild("BasilicaDoor_Center_Body", true)
			or doors:FindFirstChild("BasilicaDoor_Center_WoodPanel", true)
			or doors:FindFirstChildWhichIsA("BasePart", true)
		if centerBody and centerBody:IsA("BasePart") then
			return centerBody, CFrame.new(centerBody.Position + Vector3.new(0, -4, 15))
		end
	end
	return nil, CFrame.new(0, 6, -42)
end

-- Raycast hacia abajo filtrando personajes, NoCollide_Decor y partes no colisionables
local function findSolidFloorHit(originPos: Vector3): RaycastResult?
	local filterList: { Instance } = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then
			table.insert(filterList, plr.Character)
		end
	end
	for _, folderName in ipairs({ "Enemies", "InteriorEnemies", "CatacombsEnemies" }) do
		local f = Workspace:FindFirstChild(folderName)
		if f then
			table.insert(filterList, f)
		end
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true

	local castOrigin = originPos + Vector3.new(0, 10, 0)
	for _ = 1, 8 do
		params.FilterDescendantsInstances = filterList
		local hit = Workspace:Raycast(castOrigin, Vector3.new(0, -30, 0), params)
		if not hit then
			return nil
		end
		local inst = hit.Instance
		local fullName = inst.Name .. " " .. (inst.Parent and inst.Parent.Name or "")
		if inst.CanCollide
			and not string.find(fullName, "NoCollide", 1, true)
			and not string.find(fullName, "Handrails", 1, true)
			and not string.find(fullName, "Barrier", 1, true)
		then
			return hit
		end
		table.insert(filterList, inst)
	end
	return nil
end

-- Función universal segura para TODOS los portales (ancla -> stream -> raycast -> estabiliza -> desancla)
local function SafeTeleport(player: Player, targetCFrame: CFrame)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not root or not root.Parent or not hum or hum.Health <= 0 then
		return
	end

	-- 1. Anclar y congelar al jugador durante la transición
	root.Anchored = true
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero

	-- 2. Forzar carga de Streaming en el destino antes de soltar al jugador
	pcall(function()
		player:RequestStreamAroundAsync(targetCFrame.Position, 3)
	end)

	-- 3. Ajuste exacto al suelo sólido con Raycast (o respaldo +4.5 studs si no hay impacto)
	local hit = findSolidFloorHit(targetCFrame.Position)
	local finalCFrame: CFrame
	if hit then
		finalCFrame = CFrame.new(hit.Position + Vector3.new(0, 3.8, 0)) * targetCFrame.Rotation
	else
		finalCFrame = targetCFrame + Vector3.new(0, 4.5, 0)
	end

	-- 4. Teletransportar y estabilizar 0.25s todavía anclado para sincronizar física y cliente
	if char.Parent and root.Parent then
		char:PivotTo(finalCFrame)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
	task.wait(0.25)

	-- 5. Desanclar y forzar estado Running para evitar caída libre
	if char.Parent and root.Parent then
		root.Anchored = false
		if hum.Parent and hum.Health > 0 then
			hum:ChangeState(Enum.HumanoidStateType.Running)
		end
	end
end

local function teleportWithFade(player: Player, targetCF: CFrame, entering: boolean, titleText: string, zone: string?)
	local now = os.clock()
	local uid = player.UserId
	if now - (teleportDebounce[uid] or 0) < 1.5 then
		return
	end
	teleportDebounce[uid] = now

	Remotes.Get("BasilicaTransition"):FireClient(player, {
		Entering = entering,
		Title = titleText,
		Zone = zone,
	})

	task.delay(0.42, function()
		SafeTeleport(player, targetCF)
	end)
end

local function resolveCatacombsReturnCFrame(chamber: Instance, catTrigger: BasePart?): CFrame
	-- Prioridad 1: Punto dedicado CatacombsReturnSpawn creado por SetupBasilicaInterior
	local dedicated = chamber:FindFirstChild("CatacombsReturnSpawn")
	if dedicated and dedicated:IsA("BasePart") then
		return dedicated.CFrame
	end

	-- Prioridad 2: Calcular descanso seguro hacia adentro (dirección a InteriorEntranceSpawn) validado por Raycast
	local entranceSpawn = chamber:FindFirstChild("InteriorEntranceSpawn") :: BasePart?
	if catTrigger and entranceSpawn then
		local dir = Vector3.new(0, 0, entranceSpawn.Position.Z - catTrigger.Position.Z)
		if dir.Magnitude > 0.1 then
			local unitDir = dir.Unit
			local candidate = catTrigger.Position + unitDir * 10.0 + Vector3.new(0, 2.0, 0)
			if findSolidFloorHit(candidate) then
				return CFrame.lookAt(candidate, candidate + unitDir * 20.0)
			end
		end
	end

	-- Prioridad 3 (respaldo 100% seguro sobre L1_Floor_Main): InteriorEntranceSpawn
	if entranceSpawn then
		return entranceSpawn.CFrame
	end
	return CFrame.new(3000, 124, 0)
end

local function startCandleFlicker(chamber: Instance)
	local lights: { { Light: PointLight, Base: number, Phase: number } } = {}
	for _, d in ipairs(chamber:GetDescendants()) do
		if d:IsA("PointLight") and d.Name == "CandleFlicker" then
			table.insert(lights, {
				Light = d,
				Base = d.Brightness,
				Phase = math.random() * math.pi * 2,
			})
		end
	end
	if #lights == 0 then
		return
	end

	RunService.Heartbeat:Connect(function()
		local t = os.clock()
		for _, item in ipairs(lights) do
			if item.Light.Parent then
				local wave = math.sin(t * 7.5 + item.Phase) * 0.14 + math.sin(t * 15.2 + item.Phase * 2.0) * 0.08
				item.Light.Brightness = math.max(1.1, item.Base + wave)
			end
		end
	end)
end

function BasilicaPortalService.Init()
	local chamber = getChamber()
	local catChamber = Workspace:FindFirstChild("CatacombsChamber")
	ensurePersistentModels(chamber)
	ensurePersistentModels(catChamber)

	local extAnchor, extReturnCF = getExteriorDoorAnchor()

	-- 1. Portón Central Exterior -> "Ingresar a la Basílica"
	if extAnchor then
		local oldP = extAnchor:FindFirstChild("BasilicaEnterPrompt")
		if oldP then
			oldP:Destroy()
		end
		local enterPrompt = Instance.new("ProximityPrompt")
		enterPrompt.Name = "BasilicaEnterPrompt"
		enterPrompt.ObjectText = "Basílica del Voto Nacional"
		enterPrompt.ActionText = "Ingresar a la Basílica"
		enterPrompt.KeyboardKeyCode = Enum.KeyCode.E
		enterPrompt.HoldDuration = 0
		enterPrompt.MaxActivationDistance = 14
		enterPrompt.RequiresLineOfSight = false
		enterPrompt.ClickablePrompt = true
		enterPrompt.Enabled = true
		enterPrompt.Parent = extAnchor

		enterPrompt.Triggered:Connect(function(player: Player)
			local ch = getChamber()
			local spawnMarker = ch and ch:FindFirstChild("InteriorEntranceSpawn") :: BasePart?
			if spawnMarker then
				teleportWithFade(player, spawnMarker.CFrame, true, "LA BASÍLICA DEL VOTO NACIONAL — NAVE CENTRAL", "Basilica")
			else
				Remotes.Get("VendorNotify"):FireClient(player, {
					Text = "Ejecuta SetupBasilicaInterior en Studio para montar el interior.",
					Success = false,
				})
			end
		end)
	end

	-- 2. Portales dentro de la Basílica + Catacumbas + Cámara del Mini-Jefe
	if chamber then
		local exitAnchor = (chamber:FindFirstChild("InteriorExitTrigger") or chamber:FindFirstChild("InteriorEntranceSpawn")) :: BasePart?
		if exitAnchor then
			local oldExit = exitAnchor:FindFirstChild("BasilicaExitPrompt")
			if oldExit then
				oldExit:Destroy()
			end
			local exitPrompt = Instance.new("ProximityPrompt")
			exitPrompt.Name = "BasilicaExitPrompt"
			exitPrompt.ObjectText = "Portón Principal"
			exitPrompt.ActionText = "Salir a la Plaza"
			exitPrompt.KeyboardKeyCode = Enum.KeyCode.E
			exitPrompt.HoldDuration = 0
			exitPrompt.MaxActivationDistance = 14
			exitPrompt.RequiresLineOfSight = false
			exitPrompt.ClickablePrompt = true
			exitPrompt.Enabled = true
			exitPrompt.Parent = exitAnchor

			exitPrompt.Triggered:Connect(function(player: Player)
				teleportWithFade(player, extReturnCF, false, "PLAZA DE LA BASÍLICA", "Plaza")
			end)
		end

		local catTrigger = chamber:FindFirstChild("CatacombsGateTrigger") :: BasePart?
		if catTrigger then
			local oldCat = catTrigger:FindFirstChild("CatacombsPrompt")
			if oldCat then
				oldCat:Destroy()
			end
			local catPrompt = Instance.new("ProximityPrompt")
			catPrompt.Name = "CatacombsPrompt"
			catPrompt.ObjectText = "Portón de las Catacumbas"
			catPrompt.ActionText = "Descender a las Catacumbas"
			catPrompt.KeyboardKeyCode = Enum.KeyCode.E
			catPrompt.HoldDuration = 0
			catPrompt.MaxActivationDistance = 14
			catPrompt.RequiresLineOfSight = false
			catPrompt.ClickablePrompt = true
			catPrompt.Enabled = true
			catPrompt.Parent = catTrigger

			catPrompt.Triggered:Connect(function(player: Player)
				local cc = Workspace:FindFirstChild("CatacombsChamber")
				local catSpawn = cc and cc:FindFirstChild("CatacombsEntranceSpawn") :: BasePart?
				if catSpawn then
					teleportWithFade(player, catSpawn.CFrame, true, "LAS CATACUMBAS DE LA BASÍLICA — LABERINTO DE OSARIOS", "Catacombs")
				else
					Remotes.Get("VendorNotify"):FireClient(player, {
						Text = "Ejecuta SetupCatacombs en Studio para montar las Catacumbas.",
						Success = false,
					})
				end
			end)
		end

		-- Portal inverso Catacumbas -> Basílica (usando CatacombsReturnSpawn + SafeTeleport)
		if catChamber then
			local catExit = catChamber:FindFirstChild("CatacombsExitTrigger") :: BasePart?
			if catExit then
				local oldCatExit = catExit:FindFirstChild("CatacombsExitPrompt")
				if oldCatExit then
					oldCatExit:Destroy()
				end
				local catExitPrompt = Instance.new("ProximityPrompt")
				catExitPrompt.Name = "CatacombsExitPrompt"
				catExitPrompt.ObjectText = "Portón de la Cripta"
				catExitPrompt.ActionText = "Volver a la Basílica"
				catExitPrompt.KeyboardKeyCode = Enum.KeyCode.E
				catExitPrompt.HoldDuration = 0
				catExitPrompt.MaxActivationDistance = 14
				catExitPrompt.RequiresLineOfSight = false
				catExitPrompt.ClickablePrompt = true
				catExitPrompt.Enabled = true
				catExitPrompt.Parent = catExit

				catExitPrompt.Triggered:Connect(function(player: Player)
					local retCF = resolveCatacombsReturnCFrame(chamber, catTrigger)
					teleportWithFade(player, retCF, true, "LA BASÍLICA DEL VOTO NACIONAL — NAVE CENTRAL", "Basilica")
				end)
			end
			startCandleFlicker(catChamber)

			-- Corriente animada del riachuelo subterráneo (OffsetStudsV continuo en ambas capas)
			local waterPart = catChamber:FindFirstChild("CatacombsStreamWater")
			if waterPart then
				local f1 = waterPart:FindFirstChild("StreamFlowLayer1") :: Texture?
				local f2 = waterPart:FindFirstChild("StreamFlowLayer2") :: Texture?
				if f1 or f2 then
					RunService.Heartbeat:Connect(function(dt: number)
						if f1 and f1.Parent then
							f1.OffsetStudsV = (f1.OffsetStudsV + dt * 4.5) % f1.StudsPerTileV
						end
						if f2 and f2.Parent then
							f2.OffsetStudsV = (f2.OffsetStudsV + dt * 2.8) % f2.StudsPerTileV
						end
					end)
				end
			end
		end

		-- 3. Puerta con Llave de la Cámara del Mini-Jefe (Torre de la Linterna)
		local function hasLanternKey(player: Player): boolean
			if player:GetAttribute("HasLanternKey") == true or player:GetAttribute("HasBasilicaKey") == true then
				return true
			end
			local bp = player:FindFirstChildOfClass("Backpack")
			if bp and (bp:FindFirstChild("Llave de la Basílica") or bp:FindFirstChild("Llave de la Linterna")) then
				return true
			end
			local char = player.Character
			if char and (char:FindFirstChild("Llave de la Basílica") or char:FindFirstChild("Llave de la Linterna")) then
				return true
			end
			return false
		end

		local gateAnchor = chamber:FindFirstChild("MiniBossGatePromptAnchor") :: BasePart?
		if not gateAnchor then
			local newAnchor = Instance.new("Part")
			newAnchor.Name = "MiniBossGatePromptAnchor"
			newAnchor.Transparency = 1
			newAnchor.Anchored = true
			newAnchor.CanCollide = false
			newAnchor.CanQuery = false
			newAnchor.Parent = chamber
			gateAnchor = newAnchor
		end
		local tundaInsideCF = CFrame.lookAt(Vector3.new(3000.0, 208.5, 165.0), Vector3.new(3000.0, 208.5, 202.0))
		local tundaOutsideCF = CFrame.lookAt(Vector3.new(3000.0, 211.0, 140.5), Vector3.new(3000.0, 211.0, 110.0))

		-- Mantener la reja física SIEMPRE cerrada y sólida (solo pasan con teletransporte tras validar llave)
		for _, desc in ipairs(chamber:GetDescendants()) do
			if desc:IsA("BasePart") and string.find(desc.Name, "MiniBoss_LockedGate", 1, true) then
				desc.Anchored = true
				desc.CanCollide = true
			end
		end

		if gateAnchor then
			gateAnchor.Anchored = true
			gateAnchor.CanCollide = false
			gateAnchor.Transparency = 1
			gateAnchor.Size = Vector3.new(8, 8, 2)
			gateAnchor.CFrame = CFrame.new(3000.0, 212.5, 146.5)

			local oldMb = gateAnchor:FindFirstChild("MiniBossGatePrompt")
			if oldMb then
				oldMb:Destroy()
			end
			local gatePrompt = Instance.new("ProximityPrompt")
			gatePrompt.Name = "MiniBossGatePrompt"
			gatePrompt.ObjectText = "Guarida de La Tunda"
			gatePrompt.ActionText = "Subir"
			gatePrompt.KeyboardKeyCode = Enum.KeyCode.E
			gatePrompt.HoldDuration = 0
			gatePrompt.MaxActivationDistance = 14
			gatePrompt.RequiresLineOfSight = false
			gatePrompt.ClickablePrompt = true
			gatePrompt.Enabled = true
			gatePrompt.Parent = gateAnchor

			gatePrompt.Triggered:Connect(function(player: Player)
				-- Si ya la desbloqueó permanentemente, teletransportar directamente adentro (la reja NO se abre)
				if player:GetAttribute("UnlockedTundaChamber") == true then
					teleportWithFade(player, tundaInsideCF, true, "GUARIDA DE LA TUNDA — TORRE DE LA LINTERNA", "Basilica")
					return
				end
				if not hasLanternKey(player) then
					Remotes.Get("VendorNotify"):FireClient(player, {
						Text = "Cerrado — Completa la misión de Cantuña para obtener la Llave de la Basílica.",
						Success = false,
					})
					return
				end

				-- DESBLOQUEO PERMANENTE POR JUGADOR (guardado en DataStore) + Teletransporte seguro
				player:SetAttribute("UnlockedTundaChamber", true)
				local api = game:GetService("ServerStorage"):FindFirstChild("PlayerDataAPI")
				local getFn = api and api:FindFirstChild("GetData")
				local commitFn = api and api:FindFirstChild("CommitData")
				local saveFn = api and api:FindFirstChild("ForceSave")
				if getFn and getFn:IsA("BindableFunction") then
					local data = getFn:Invoke(player)
					if type(data) == "table" then
						data.UnlockedTundaChamber = true
						if commitFn and commitFn:IsA("BindableFunction") then
							commitFn:Invoke(player, data)
						end
					end
				end
				if saveFn and saveFn:IsA("BindableFunction") then
					task.spawn(function() saveFn:Invoke(player) end)
				end

				Remotes.Get("VendorNotify"):FireClient(player, {
					Text = "¡Cámara de La Tunda desbloqueada permanentemente!",
					Success = true,
					Golden = true,
				})
				teleportWithFade(player, tundaInsideCF, true, "GUARIDA DE LA TUNDA — TORRE DE LA LINTERNA", "Basilica")
			end)
		end

		local mbExitTrigger = chamber:FindFirstChild("MiniBossExitTrigger") :: BasePart?
		if not mbExitTrigger then
			local newExit = Instance.new("Part")
			newExit.Name = "MiniBossExitTrigger"
			newExit.Transparency = 1
			newExit.Anchored = true
			newExit.CanCollide = false
			newExit.CanQuery = false
			newExit.Parent = chamber
			mbExitTrigger = newExit
		end
		local mbReturn = chamber:FindFirstChild("MiniBossBridgeReturn") :: BasePart?
		if mbExitTrigger then
			mbExitTrigger.Anchored = true
			mbExitTrigger.CanCollide = false
			mbExitTrigger.Transparency = 1
			mbExitTrigger.Size = Vector3.new(8, 8, 2)
			mbExitTrigger.CFrame = CFrame.new(3000.0, 212.5, 158.5)

			local oldMbExit = mbExitTrigger:FindFirstChild("MiniBossExitPrompt")
			if oldMbExit then
				oldMbExit:Destroy()
			end
			local mbExitPrompt = Instance.new("ProximityPrompt")
			mbExitPrompt.Name = "MiniBossExitPrompt"
			mbExitPrompt.ObjectText = "Volver abajo (Puente)"
			mbExitPrompt.ActionText = "Salir"
			mbExitPrompt.KeyboardKeyCode = Enum.KeyCode.E
			mbExitPrompt.HoldDuration = 0
			mbExitPrompt.MaxActivationDistance = 14
			mbExitPrompt.RequiresLineOfSight = false
			mbExitPrompt.ClickablePrompt = true
			mbExitPrompt.Enabled = true
			mbExitPrompt.Parent = mbExitTrigger

			mbExitPrompt.Triggered:Connect(function(player: Player)
				local destCF = if mbReturn then CFrame.lookAt(mbReturn.Position + Vector3.new(0, 0.5, -2.0), mbReturn.Position + Vector3.new(0, 0.5, -30)) else tundaOutsideCF
				teleportWithFade(player, destCF, true, "PUENTE DE LAS BÓVEDAS — PISO 3", "Basilica")
			end)
		end

		startCandleFlicker(chamber)

		-- Auditoría de Portales y Accesos en Output
		local function auditLine(label: string, prompt: ProximityPrompt?, destOk: boolean)
			local en = prompt ~= nil and prompt.Enabled
			local losFalse = prompt ~= nil and (not prompt.RequiresLineOfSight)
			local ok = en and losFalse and destOk
			print(string.format(
				"  %s | %s | %s | %s | UserId | %s",
				label,
				tostring(en),
				tostring(losFalse),
				tostring(destOk),
				ok and "OK" or "ERROR"
			))
		end
		print("------------------------------------------------------------------------------------")
		print("[PortalAudit] Acceso | PromptActivo | LineOfSight(false) | DestinoValido | DebouncePorJugador | Estado")
		print("------------------------------------------------------------------------------------")
		auditLine("Plaza -> Basílica", extAnchor and extAnchor:FindFirstChild("BasilicaEnterPrompt") :: ProximityPrompt?, chamber:FindFirstChild("InteriorEntranceSpawn") ~= nil)
		auditLine("Basílica -> Plaza", exitAnchor and exitAnchor:FindFirstChild("BasilicaExitPrompt") :: ProximityPrompt?, true)
		auditLine("Basílica -> Catacumbas", catTrigger and catTrigger:FindFirstChild("CatacombsPrompt") :: ProximityPrompt?, (catChamber and catChamber:FindFirstChild("CatacombsEntranceSpawn")) ~= nil)
		auditLine("Catacumbas -> Basílica", catChamber and catChamber:FindFirstChild("CatacombsExitPrompt", true) :: ProximityPrompt?, true)
		auditLine("Subida a La Tunda", gateAnchor and gateAnchor:FindFirstChild("MiniBossGatePrompt") :: ProximityPrompt?, true)
		auditLine("Salida de La Tunda", mbExitTrigger and mbExitTrigger:FindFirstChild("MiniBossExitPrompt") :: ProximityPrompt?, true)
		print("------------------------------------------------------------------------------------")
		print("[BasilicaPortalService] Todos los portales activos con SafeTeleport (Plaza <-> Basílica <-> Catacumbas + Guarida de La Tunda).")
	end
end

return BasilicaPortalService
