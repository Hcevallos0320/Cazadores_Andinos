--!strict
-- ArmorService.luau — Gestión en servidor de las 9 Armaduras (6 Comunes desbloqueables + 3 Premium Robux)
--   - Montaje 3D articulado sobre el personaje R15 (Head, UpperTorso, LowerTorso, LeftUpperArm, RightUpperArm)
--   - Estadísticas reales + pasivas situacionales equilibradas + integración con MarketplaceService (GamePass / Robux)

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local ArmorCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArmorCatalog"))
local CombatBalanceConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("CombatBalanceConfig"))
local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))

local ArmorService = {}

type PlayerArmorState = {
	Unlocked: { [string]: boolean },
	Equipped: string, -- "" = sin armadura equipada
}

local stateByPlayer: { [Player]: PlayerArmorState } = {}

local function getState(player: Player): PlayerArmorState
	local st = stateByPlayer[player]
	if not st then
		st = {
			Unlocked = {},
			Equipped = "",
		}
		stateByPlayer[player] = st
	end
	return st
end

local function pushUnlocksToSessionData(player: Player, st: PlayerArmorState, updateEquipped: boolean?)
	local api = ServerStorage:FindFirstChild("PlayerDataAPI")
	local getFn = api and api:FindFirstChild("GetData")
	local commitFn = api and api:FindFirstChild("CommitData")
	local syncFn = api and api:FindFirstChild("SyncUI")
	if not (getFn and getFn:IsA("BindableFunction") and commitFn and commitFn:IsA("BindableFunction")) then
		return
	end
	local data = getFn:Invoke(player)
	if type(data) ~= "table" then
		return
	end
	local changed = false
	if type(data.OwnedArmors) ~= "table" then
		data.OwnedArmors = { "PeregrinoParamo" }
		changed = true
	end
	if type(data.ArmorLevels) ~= "table" then
		data.ArmorLevels = {}
		changed = true
	end
	-- Importar primero armaduras ya compradas en tienda/inventario hacia ArmorService
	for _, ownedId in ipairs(data.OwnedArmors) do
		if type(ownedId) == "string" and ArmorCatalog.Get(ownedId) and not st.Unlocked[ownedId] then
			st.Unlocked[ownedId] = true
		end
	end
	-- Exportar armaduras desbloqueadas en ArmorService hacia SessionData.OwnedArmors
	for unlockedId, isOwned in pairs(st.Unlocked) do
		if isOwned then
			local found = false
			for _, existing in ipairs(data.OwnedArmors) do
				if existing == unlockedId then
					found = true
					break
				end
			end
			if not found then
				table.insert(data.OwnedArmors, unlockedId)
				changed = true
			end
			if type(data.ArmorLevels[unlockedId]) ~= "table" then
				data.ArmorLevels[unlockedId] = { Tier = 1, Sub = 0 }
				changed = true
			end
		end
	end
	if updateEquipped then
		local nextEq = if st.Equipped ~= "" then st.Equipped else "PeregrinoParamo"
		if data.EquippedArmor ~= nextEq then
			data.EquippedArmor = nextEq
			changed = true
		end
	end
	if changed then
		commitFn:Invoke(player, data)
		if syncFn and syncFn:IsA("BindableFunction") then
			syncFn:Invoke(player)
		end
	end
end

local function checkAutoUnlocks(player: Player, st: PlayerArmorState)
	local lvl = ProgressionService.GetLevel(player)
	local kills = GameLoop.GetStats(player).Kills

	if lvl >= 2 then
		st.Unlocked["Armor_01_RondadorQuito"] = true
	end
	if player:GetAttribute("Quest_MissingStone") == "Completed" then
		st.Unlocked["Armor_02_GuerreroCaranqui"] = true
	end
	if kills >= 20 then
		st.Unlocked["Armor_03_TercioReal"] = true
	end
	if player:GetAttribute("HasLanternKey") == true or player:GetAttribute("DefeatedSupayChaman") == true then
		st.Unlocked["Armor_04_ChamanYachak"] = true
	end
	if player:GetAttribute("DefeatedLaTunda") == true then
		st.Unlocked["Armor_05_InquisidorVoto"] = true
	end
	if player:GetAttribute("DefeatedArchonBoss") == true then
		st.Unlocked["Armor_06_CaciqueAbismo"] = true
	end

	-- Verificar propiedad de GamePass real para las 3 armaduras Premium si ya tienen GamePassId > 0
	for _, def in ipairs(ArmorCatalog.List) do
		if def.Tier == "Premium" and def.GamePassId and def.GamePassId > 0 and not st.Unlocked[def.Id] and player.UserId > 0 then
			local passId = def.GamePassId
			local ok, owns = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
			end)
			if ok and owns then
				st.Unlocked[def.Id] = true
			end
		end
	end

	pushUnlocksToSessionData(player, st, false)
end

local function syncToClient(player: Player)
	local st = getState(player)
	checkAutoUnlocks(player, st)
	local unlockedList: { string } = {}
	for id, v in pairs(st.Unlocked) do
		if v then
			table.insert(unlockedList, id)
		end
	end
	Remotes.Get("ArmorSync"):FireClient(player, {
		Unlocked = unlockedList,
		Equipped = st.Equipped,
	})
end

-- Tabla de ajuste fino opcional por ArmorId (yaw en grados, offset en studs, scale multiplicador)
local ARMOR_OFFSETS: { [string]: { yaw: number, offset: Vector3, scale: number } } = {
	-- Ejemplo: ["Armor_01_RondadorQuito"] = { yaw = 0, offset = Vector3.zero, scale = 1.0 },
}

-- Mapeo de IDs heredados o iniciales hacia su modelo 3D real en ReplicatedStorage/Assets/Armors
local VISUAL_ALIAS_MAP: { [string]: string } = {
	PeregrinoParamo = "Armor_01_RondadorQuito",
	ArmaduraBasilica = "Armor_03_TercioReal",
	ArmaduraCotopaxi = "Armor_06_CaciqueAbismo",
	ArmaduraAbismoIwia = "Armor_09_SincretismoDemoniaco",
}

local function resolveVisualArmorId(rawId: string): string
	if rawId == "" then
		return ""
	end
	if VISUAL_ALIAS_MAP[rawId] then
		return VISUAL_ALIAS_MAP[rawId]
	end
	return rawId
end

local function findArmorTemplate(visualId: string): (Instance?, { string })
	local available: { string } = {}
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local armorsFolder = assets and assets:FindFirstChild("Armors")
	if armorsFolder then
		local exact = armorsFolder:FindFirstChild(visualId)
		local lowerTarget = string.lower(visualId)
		for _, child in ipairs(armorsFolder:GetChildren()) do
			table.insert(available, child.Name)
			if not exact and string.lower(child.Name) == lowerTarget then
				exact = child
			end
		end
		if exact then
			return exact, available
		end
	end
	if assets then
		local fallback = assets:FindFirstChild(visualId)
		if fallback then
			return fallback, available
		end
	end
	return nil, available
end

local function resolveR15LimbForPiece(char: Model, pieceName: string): BasePart?
	local n = string.lower(pieceName)
	local upperTorso = (char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")) :: BasePart?
	local lowerTorso = (char:FindFirstChild("LowerTorso") or upperTorso) :: BasePart?
	local head = char:FindFirstChild("Head") :: BasePart?

	-- Casco / Cabeza
	if string.find(n, "helmet") or string.find(n, "casco") or string.find(n, "head") or string.find(n, "cabeza") or string.find(n, "hat") or string.find(n, "sombrero") then
		return head
	end
	-- Hombreras / Brazos
	local isLeft = string.find(n, "left") ~= nil or string.find(n, "izq") ~= nil
	local isRight = string.find(n, "right") ~= nil or string.find(n, "der") ~= nil
	if string.find(n, "pauldron") or string.find(n, "shoulder") or string.find(n, "hombro") or string.find(n, "hombrera") or string.find(n, "upperarm") then
		if isLeft then
			return (char:FindFirstChild("LeftUpperArm") or char:FindFirstChild("Left Arm")) :: BasePart?
		elseif isRight then
			return (char:FindFirstChild("RightUpperArm") or char:FindFirstChild("Right Arm")) :: BasePart?
		end
	end
	if string.find(n, "lowerarm") or string.find(n, "forearm") or string.find(n, "bracer") or string.find(n, "antebrazo") then
		if isLeft then
			return (char:FindFirstChild("LeftLowerArm") or char:FindFirstChild("Left Arm")) :: BasePart?
		elseif isRight then
			return (char:FindFirstChild("RightLowerArm") or char:FindFirstChild("Right Arm")) :: BasePart?
		end
	end
	-- Piernas / Grebas
	if string.find(n, "upperleg") or string.find(n, "thigh") or string.find(n, "muslo") then
		if isLeft then
			return (char:FindFirstChild("LeftUpperLeg") or char:FindFirstChild("Left Leg")) :: BasePart?
		elseif isRight then
			return (char:FindFirstChild("RightUpperLeg") or char:FindFirstChild("Right Leg")) :: BasePart?
		end
	end
	if string.find(n, "lowerleg") or string.find(n, "greave") or string.find(n, "greba") or string.find(n, "leg") or string.find(n, "pierna") or string.find(n, "boot") then
		if isLeft then
			return (char:FindFirstChild("LeftLowerLeg") or char:FindFirstChild("Left Leg")) :: BasePart?
		elseif isRight then
			return (char:FindFirstChild("RightLowerLeg") or char:FindFirstChild("Right Leg")) :: BasePart?
		end
	end
	-- Cinturón / Faldón / LowerTorso
	if string.find(n, "belt") or string.find(n, "lowertorso") or string.find(n, "cintur") or string.find(n, "faldon") or string.find(n, "waist") then
		return lowerTorso
	end
	-- Pechera / Capa / Torso / Runas de pecho
	if string.find(n, "chest") or string.find(n, "pech") or string.find(n, "torso") or string.find(n, "cape") or string.find(n, "capa") or string.find(n, "armorrunes") then
		return upperTorso
	end
	return nil
end

local function clearArmorVisuals(char: Model)
	for _, name in ipairs({ "EquippedArmorVisual", "EquippedArmor3D" }) do
		local old = char:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	for _, child in ipairs(char:GetChildren()) do
		if child:IsA("Accessory") and child:GetAttribute("IsCustomArmor") == true then
			child:Destroy()
		end
	end
end

local function waitForCharacterReady(player: Player, char: Model, seq: number): (Humanoid?, BasePart?)
	local deadline = os.clock() + 5.0
	local hum = char:FindFirstChildOfClass("Humanoid")
	local torso = (char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")) :: BasePart?
	while os.clock() < deadline do
		if not player.Parent or not char.Parent then
			return nil, nil
		end
		if char:GetAttribute("ArmorEquipSeq") ~= seq then
			return nil, nil
		end
		hum = hum or char:FindFirstChildOfClass("Humanoid")
		torso = torso or ((char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")) :: BasePart?)
		if hum and torso and player:HasAppearanceLoaded() then
			break
		end
		task.wait(0.08)
	end
	if not player.Parent or not char.Parent or char:GetAttribute("ArmorEquipSeq") ~= seq then
		return nil, nil
	end
	return hum, torso
end

function ArmorService.ApplyArmorVisual(player: Player, character: Model?, rawArmorId: string)
	local char = character or player.Character
	if not char or not char.Parent then
		return
	end

	local nextSeq = (tonumber(char:GetAttribute("ArmorEquipSeq")) or 0) + 1
	char:SetAttribute("ArmorEquipSeq", nextSeq)

	task.spawn(function()
		local hum, upperTorso = waitForCharacterReady(player, char, nextSeq)
		if not hum or not upperTorso then
			return
		end
		if char:GetAttribute("ArmorEquipSeq") ~= nextSeq then
			return
		end

		clearArmorVisuals(char)

		local visualId = resolveVisualArmorId(rawArmorId)
		if visualId == "" then
			print(string.format(
				"[ArmorVisual] Player=%s | ArmorId=%s | Found=false | Mode=None | Parts=0 | Visible=0 | Scale=1.00",
				player.Name, tostring(rawArmorId)
			))
			return
		end

		local tpl, available = findArmorTemplate(visualId)
		if not tpl then
			warn(string.format(
				"[ArmorVisual] Player=%s | ArmorId=%s (resolved=%s) | Found=false | Available={%s}",
				player.Name, tostring(rawArmorId), visualId, table.concat(available, ", ")
			))
			print(string.format(
				"[ArmorVisual] Player=%s | ArmorId=%s | Found=false | Mode=None | Parts=0 | Visible=0 | Scale=1.00",
				player.Name, tostring(rawArmorId)
			))
			return
		end

		local def = ArmorCatalog.Get(visualId)
		local clone = tpl:Clone()

		-- Preparación física estricta ANTES de parentar al personaje
		local allParts: { BasePart } = {}
		local visibleCount = 0
		for _, desc in ipairs(clone:GetDescendants()) do
			if desc:IsA("BaseScript") or desc:IsA("Humanoid") or desc:IsA("Motor6D") then
				desc:Destroy()
			elseif desc:IsA("BasePart") then
				desc.Anchored = false
				desc.CanCollide = false
				desc.CanTouch = false
				desc.CanQuery = false
				desc.Massless = true
				table.insert(allParts, desc)
				if desc.Transparency < 0.99 then
					visibleCount += 1
				end
			end
		end
		if clone:IsA("BasePart") then
			clone.Anchored = false
			clone.CanCollide = false
			clone.CanTouch = false
			clone.CanQuery = false
			clone.Massless = true
			table.insert(allParts, clone)
			if clone.Transparency < 0.99 then
				visibleCount += 1
			end
		end

		if #allParts > 0 and visibleCount == 0 then
			warn(string.format(
				"[ArmorVisual] Todas las %d piezas de %s tenían Transparency >= 0.99; restaurando visibilidad.",
				#allParts, visualId
			))
			for _, p in ipairs(allParts) do
				p.Transparency = 0
			end
			visibleCount = #allParts
		end

		-- CASO A: Accessory / Layered Clothing (WrapLayer)
		local wrapLayer = clone:FindFirstChildWhichIsA("WrapLayer", true)
		if clone:IsA("Accessory") or wrapLayer then
			local acc = if clone:IsA("Accessory") then clone else clone:FindFirstChildWhichIsA("Accessory", true)
			if acc then
				acc:SetAttribute("IsCustomArmor", true)
				hum:AddAccessory(acc)
				if acc ~= clone then
					clone:Destroy()
				end
				print(string.format(
					"[ArmorVisual] Player=%s | ArmorId=%s | Found=true | Mode=A | Parts=%d | Visible=%d | Scale=1.00",
					player.Name, tostring(rawArmorId), #allParts, visibleCount
				))
				return
			end
		end

		local tune = ARMOR_OFFSETS[visualId] or ARMOR_OFFSETS[rawArmorId]
		local tuneYaw = if tune then CFrame.Angles(0, math.rad(tune.yaw), 0) else CFrame.identity
		local tuneOff = if tune then tune.offset else Vector3.zero
		local tuneScale = if tune then tune.scale else 1.0

		local container = Instance.new("Model")
		container.Name = "EquippedArmorVisual"

		if def and def.Tier == "Premium" then
			local aura = Instance.new("PointLight")
			aura.Name = "PremiumArmorAura"
			aura.Color = Color3.fromRGB(def.AccentColor[1], def.AccentColor[2], def.AccentColor[3])
			aura.Brightness = 1.6
			aura.Range = 11
			aura.Parent = upperTorso
			container.Destroying:Connect(function()
				if aura.Parent then
					aura:Destroy()
				end
			end)
		end

		-- Detectar si es Caso B (piezas separadas por extremidad R15) o Caso C (bloque/modelo unificado)
		local mappedCount = 0
		for _, p in ipairs(allParts) do
			if resolveR15LimbForPiece(char, p.Name) then
				mappedCount += 1
			end
		end

		local scaleFactor = 1.0 * tuneScale
		local mode = "C"

		if mappedCount >= 2 then
			-- CASO B: Piezas separadas articuladas por extremidad R15
			mode = "B"
			local chestSample = clone:FindFirstChild("Chest_UpperTorso", true)
			if chestSample and chestSample:IsA("BasePart") and chestSample.Size.Y > 0.05 then
				local rawH = math.max(chestSample.Size.Y, chestSample.Size.Z)
				if rawH < 1.2 then
					scaleFactor = math.clamp((upperTorso.Size.Y * 1.08) / chestSample.Size.Y, 0.5, 6.0) * tuneScale
				end
			end
			if clone:IsA("Model") and math.abs(scaleFactor - 1.0) > 0.05 then
				clone:ScaleTo(scaleFactor)
			end

			-- Guardar offsets relativos de runas emisivas respecto a su pieza base antes de moverlas
			local chestPart = clone:FindFirstChild("Chest_UpperTorso", true)
			local headPart = clone:FindFirstChild("Helmet_Head", true)
			local chestEmit = clone:FindFirstChild("ArmorRunes_Emissive", true)
			local headEmit = clone:FindFirstChild("HelmetRunes_Emissive", true)
			local chestRel: CFrame? = if chestPart and chestPart:IsA("BasePart") and chestEmit and chestEmit:IsA("BasePart")
				then chestPart.CFrame:ToObjectSpace(chestEmit.CFrame)
				else nil
			local headRel: CFrame? = if headPart and headPart:IsA("BasePart") and headEmit and headEmit:IsA("BasePart")
				then headPart.CFrame:ToObjectSpace(headEmit.CFrame)
				else nil

			local attachedParts = 0
			for _, piece in ipairs(allParts) do
				local targetLimb = resolveR15LimbForPiece(char, piece.Name) or upperTorso
				if targetLimb then
					if def and string.find(piece.Name, "Emissive", 1, true) then
						local sa = piece:FindFirstChildOfClass("SurfaceAppearance")
						if sa then
							sa:Destroy()
						end
						if piece:IsA("MeshPart") then
							piece.TextureID = ""
						end
						piece.Color = Color3.fromRGB(def.AccentColor[1], def.AccentColor[2], def.AccentColor[3])
						piece.Material = Enum.Material.Neon
					end

					if piece.Name == "ArmorRunes_Emissive" and chestRel then
						piece.CFrame = targetLimb.CFrame * tuneYaw * chestRel
					elseif piece.Name == "HelmetRunes_Emissive" and headRel then
						piece.CFrame = targetLimb.CFrame * CFrame.new(0, 0.25, 0) * tuneYaw * headRel
					elseif string.find(string.lower(piece.Name), "helmet") or string.find(string.lower(piece.Name), "casco") then
						piece.CFrame = targetLimb.CFrame * CFrame.new(0, 0.25, 0) * tuneYaw * CFrame.new(tuneOff)
					else
						piece.CFrame = targetLimb.CFrame * tuneYaw * CFrame.new(tuneOff)
					end

					piece.Parent = container
					local w = Instance.new("WeldConstraint")
					w.Part0 = targetLimb
					w.Part1 = piece
					w.Parent = piece
					attachedParts += 1
				end
			end

			clone:Destroy()
			container.Parent = char

			print(string.format(
				"[ArmorVisual] Player=%s | ArmorId=%s | Found=true | Mode=%s | Parts=%d | Visible=%d | Scale=%.2f",
				player.Name, tostring(rawArmorId), mode, attachedParts, visibleCount, scaleFactor
			))
		else
			-- CASO C: Modelo o MeshPart unificado
			mode = "C"
			if clone:IsA("Model") then
				local ext = clone:GetExtentsSize()
				if ext.Y > 0.05 then
					local targetH = if ext.Y > 3.0 then 5.0 else (upperTorso.Size.Y * 1.15)
					if ext.Y < 1.3 or ext.Y > 6.5 then
						scaleFactor = math.clamp(targetH / ext.Y, 0.25, 6.0) * tuneScale
						clone:ScaleTo(scaleFactor)
					end
				end
				local bboxCF = clone:GetBoundingBox()
				local desiredCF = upperTorso.CFrame * tuneYaw * CFrame.new(tuneOff)
				for _, p in ipairs(allParts) do
					local rel = bboxCF:ToObjectSpace(p.CFrame)
					p.CFrame = desiredCF * rel
					p.Parent = container
					local w = Instance.new("WeldConstraint")
					w.Part0 = upperTorso
					w.Part1 = p
					w.Parent = p
				end
				clone:Destroy()
			elseif clone:IsA("BasePart") then
				clone.CFrame = upperTorso.CFrame * tuneYaw * CFrame.new(tuneOff)
				clone.Parent = container
				local w = Instance.new("WeldConstraint")
				w.Part0 = upperTorso
				w.Part1 = clone
				w.Parent = clone
			end
			container.Parent = char

			print(string.format(
				"[ArmorVisual] Player=%s | ArmorId=%s | Found=true | Mode=%s | Parts=%d | Visible=%d | Scale=%.2f",
				player.Name, tostring(rawArmorId), mode, #allParts, visibleCount, scaleFactor
			))
		end
	end)
end

local function attachArmorVisuals(player: Player, armorId: string)
	ArmorService.ApplyArmorVisual(player, player.Character, armorId)
end

local function triggerAsyncSave(player: Player)
	task.spawn(function()
		local api = ServerStorage:FindFirstChild("PlayerDataAPI")
		local saveFn = api and api:FindFirstChild("ForceSave")
		if saveFn and saveFn:IsA("BindableFunction") then
			pcall(function()
				saveFn:Invoke(player)
			end)
		end
	end)
end

local function applyArmorAttributes(player: Player, armorId: string)
	local effectiveId = if armorId ~= "" then armorId else "PeregrinoParamo"
	local def = if armorId ~= "" then ArmorCatalog.Get(armorId) else nil
	local hpBonus = if def then def.Stats.BonusHP else 0
	local defBonus = if def then def.Stats.BonusDefense else 0
	local tier, sub = 1, 0

	local api = ServerStorage:FindFirstChild("PlayerDataAPI")
	local getFn = api and api:FindFirstChild("GetData")
	local commitFn = api and api:FindFirstChild("CommitData")
	local syncFn = api and api:FindFirstChild("SyncUI")
	if getFn and getFn:IsA("BindableFunction") then
		local data = getFn:Invoke(player)
		if type(data) == "table" then
			if type(data.ArmorLevels) ~= "table" then
				data.ArmorLevels = {}
			end
			local al = CombatBalanceConfig.NormalizeEquipmentLevel(data.ArmorLevels[effectiveId])
			data.ArmorLevels[effectiveId] = al
			tier, sub = al.Tier, al.Sub
			if def then
				local eff = CombatBalanceConfig.ComputeEffectiveArmorStats({
					MaxHPBonus = def.Stats.BonusHP,
					DefenseBonus = def.Stats.BonusDefense,
				}, tier, sub)
				hpBonus = eff.MaxHPBonus
				defBonus = eff.DefenseBonus
			end
			data.EquippedArmor = effectiveId
			if type(data.OwnedArmors) ~= "table" then
				data.OwnedArmors = { "PeregrinoParamo" }
			end
			local st = stateByPlayer[player]
			if st then
				for unlockedId, isOwned in pairs(st.Unlocked) do
					if isOwned then
						local found = false
						for _, existing in ipairs(data.OwnedArmors) do
							if existing == unlockedId then
								found = true
								break
							end
						end
						if not found then
							table.insert(data.OwnedArmors, unlockedId)
						end
						if type(data.ArmorLevels[unlockedId]) ~= "table" then
							data.ArmorLevels[unlockedId] = { Tier = 1, Sub = 0 }
						end
					end
				end
			end
			if commitFn and commitFn:IsA("BindableFunction") then
				commitFn:Invoke(player, data)
			end
		end
	end

	player:SetAttribute("EquippedArmor", effectiveId)
	player:SetAttribute("EquippedArmorTier", tier)
	player:SetAttribute("EquippedArmorSub", sub)
	player:SetAttribute("ArmorBonusHP", hpBonus)
	player:SetAttribute("ArmorMaxHPBonus", hpBonus)
	player:SetAttribute("ArmorBonusStamina", if def then def.Stats.BonusStamina else 0)
	player:SetAttribute("ArmorBonusDefense", defBonus)
	player:SetAttribute("ArmorDefenseBonus", defBonus)
	player:SetAttribute("ArmorBonusSkillDmg", if def then def.Stats.BonusSkillDmg else 0)
	player:SetAttribute("ArmorSkillCDR", if def then def.Stats.SkillCooldownReduction else 0)
	ProgressionService.RefreshCharacterStats(player, false)
	attachArmorVisuals(player, effectiveId)

	if syncFn and syncFn:IsA("BindableFunction") then
		syncFn:Invoke(player)
	end
end

-- ============================================================================
-- API PÚBLICA
-- ============================================================================

function ArmorService.InitPlayer(player: Player)
	local st = getState(player)
	checkAutoUnlocks(player, st)

	player.CharacterAdded:Connect(function(newChar: Model)
		local cur = stateByPlayer[player]
		local eqAttr = tostring(player:GetAttribute("EquippedArmor") or "")
		local targetId = if cur and cur.Equipped ~= "" then cur.Equipped elseif eqAttr ~= "" then eqAttr else "PeregrinoParamo"
		ArmorService.ApplyArmorVisual(player, newChar, targetId)
	end)

	syncToClient(player)
end

function ArmorService.CleanupPlayer(player: Player)
	stateByPlayer[player] = nil
end

function ArmorService.ExportData(player: Player): ({ string }, string)
	local st = getState(player)
	checkAutoUnlocks(player, st)
	local list: { string } = {}
	for id, v in pairs(st.Unlocked) do
		if v then
			table.insert(list, id)
		end
	end
	return list, st.Equipped
end

function ArmorService.ApplySavedData(player: Player, unlockedList: { string }?, equippedId: string?)
	local st = getState(player)
	if type(unlockedList) == "table" then
		for _, id in ipairs(unlockedList) do
			if type(id) == "string" and ArmorCatalog.Get(id) then
				st.Unlocked[id] = true
			end
		end
	end
	checkAutoUnlocks(player, st)
	if type(equippedId) == "string" and equippedId ~= "" and ArmorCatalog.Get(equippedId) then
		st.Unlocked[equippedId] = true
		st.Equipped = equippedId
		applyArmorAttributes(player, equippedId)
	else
		-- Conservar el EquippedArmor real de DataStore (ej. PeregrinoParamo) y montar su malla 3D real sin borrar el atributo
		local activeId = if type(equippedId) == "string" and equippedId ~= "" then equippedId else tostring(player:GetAttribute("EquippedArmor") or "PeregrinoParamo")
		st.Equipped = activeId
		ArmorService.ApplyArmorVisual(player, player.Character, activeId)
	end
	syncToClient(player)
end

function ArmorService.RefreshEquippedVisualAndStats(player: Player, armorId: string, effectiveHP: number?, effectiveDef: number?)
	local visualId = resolveVisualArmorId(armorId)
	local def = if visualId ~= "" then ArmorCatalog.Get(visualId) else nil
	local hpBonus = effectiveHP or (if def then def.Stats.BonusHP else 0)
	local defBonus = effectiveDef or (if def then def.Stats.BonusDefense else 0)
	player:SetAttribute("ArmorBonusHP", hpBonus)
	player:SetAttribute("ArmorMaxHPBonus", hpBonus)
	player:SetAttribute("ArmorBonusStamina", if def then def.Stats.BonusStamina else 0)
	player:SetAttribute("ArmorBonusDefense", defBonus)
	player:SetAttribute("ArmorDefenseBonus", defBonus)
	player:SetAttribute("ArmorBonusSkillDmg", if def then def.Stats.BonusSkillDmg else 0)
	player:SetAttribute("ArmorSkillCDR", if def then def.Stats.SkillCooldownReduction else 0)

	local st = getState(player)
	if def then
		st.Unlocked[visualId] = true
		st.Equipped = armorId
	elseif armorId ~= "" then
		st.Equipped = armorId
	end
	ArmorService.ApplyArmorVisual(player, player.Character, armorId)
	ProgressionService.RefreshCharacterStats(player, false)
	syncToClient(player)
end

function ArmorService.GrantUnlock(player: Player, armorId: string)
	local def = ArmorCatalog.Get(armorId)
	if not def then
		return
	end
	local st = getState(player)
	if st.Unlocked[armorId] then
		return
	end
	st.Unlocked[armorId] = true
	syncToClient(player)
	triggerAsyncSave(player)
	Remotes.Get("VendorNotify"):FireClient(player, {
		Text = string.format("¡Armadura Desbloqueada: %s! (Ábrela con [K])", def.Name),
		Success = true,
	})
end

function ArmorService.Init()
	Remotes.Get("ArmorAction").OnServerEvent:Connect(function(player: Player, payload: unknown)
		if type(payload) ~= "table" then
			return
		end
		local req = payload :: { Action: unknown, ArmorId: unknown }
		local action = req.Action
		local armorId = req.ArmorId
		local st = getState(player)
		checkAutoUnlocks(player, st)
		local notify = Remotes.Get("VendorNotify")

		if action == "RequestSync" then
			syncToClient(player)
			return
		end

		if action == "Unequip" then
			st.Equipped = ""
			applyArmorAttributes(player, "")
			syncToClient(player)
			triggerAsyncSave(player)
			notify:FireClient(player, { Text = "Armadura desequipada.", Success = true })
			return
		end

		if type(armorId) ~= "string" then
			return
		end
		local def = ArmorCatalog.Get(armorId)
		if not def then
			return
		end

		if action == "Equip" then
			if not st.Unlocked[armorId] then
				notify:FireClient(player, { Text = "Aún no has desbloqueado esta armadura.", Success = false })
				return
			end
			st.Equipped = armorId
			applyArmorAttributes(player, armorId)
			syncToClient(player)
			triggerAsyncSave(player)
			notify:FireClient(player, {
				Text = string.format("¡Equipaste %s!", def.Name),
				Success = true,
			})
		elseif action == "UnlockCoins" and def.Tier == "Common" and def.CoinCost then
			if st.Unlocked[armorId] then
				return
			end
			if not GameLoop.SpendCoins(player, def.CoinCost) then
				notify:FireClient(player, {
					Text = string.format("Necesitas %d monedas para desbloquear %s.", def.CoinCost, def.Name),
					Success = false,
				})
				return
			end
			st.Unlocked[armorId] = true
			st.Equipped = armorId
			applyArmorAttributes(player, armorId)
			syncToClient(player)
			triggerAsyncSave(player)
			notify:FireClient(player, {
				Text = string.format("¡Desbloqueaste y equipaste %s!", def.Name),
				Success = true,
			})
		elseif action == "BuyPremium" and def.Tier == "Premium" then
			if st.Unlocked[armorId] then
				st.Equipped = armorId
				applyArmorAttributes(player, armorId)
				syncToClient(player)
				triggerAsyncSave(player)
				return
			end
			if def.GamePassId and def.GamePassId > 0 then
				MarketplaceService:PromptGamePassPurchase(player, def.GamePassId)
			elseif RunService:IsStudio() then
				-- Modo Prueba en Roblox Studio cuando GamePassId aún es 0
				st.Unlocked[armorId] = true
				st.Equipped = armorId
				applyArmorAttributes(player, armorId)
				syncToClient(player)
				triggerAsyncSave(player)
				notify:FireClient(player, {
					Text = string.format("[Modo Prueba Studio] ¡%s desbloqueada y equipada!", def.Name),
					Success = true,
				})
			else
				notify:FireClient(player, {
					Text = "Configura el GamePassId real en ArmorCatalog.luau al publicar en Roblox.",
					Success = false,
				})
			end
		end
	end)

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, gamePassId: number, wasPurchased: boolean)
		if not wasPurchased or not player or not player.Parent then
			return
		end
		for _, def in ipairs(ArmorCatalog.List) do
			if def.Tier == "Premium" and def.GamePassId == gamePassId then
				local st = getState(player)
				st.Unlocked[def.Id] = true
				st.Equipped = def.Id
				applyArmorAttributes(player, def.Id)
				syncToClient(player)
				local apiFolder = ServerStorage:FindFirstChild("PlayerDataAPI")
				local syncUiFn = apiFolder and apiFolder:FindFirstChild("SyncUI")
				if syncUiFn and syncUiFn:IsA("BindableFunction") then
					pcall(function()
						syncUiFn:Invoke(player)
					end)
				end
				triggerAsyncSave(player)
				Remotes.Get("VendorNotify"):FireClient(player, {
					Text = string.format("¡Compra completada! %s equipada y guardada en tu inventario.", def.Name),
					Success = true,
					Golden = true,
				})
				break
			end
		end
	end)
end

return ArmorService
