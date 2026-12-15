--!strict
-- VendorService.luau — Detecta globalmente mercaderes vía CollectionService
-- (Tags: PotionVendor, WeaponVendor, ShieldVendor) y Workspace.Vendors,
-- agrega ProximityPrompt, animación procedural de respiración y catálogo conectado a monedas/pociones.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local ProceduralAnimator = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ProceduralAnimator"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))
local ProgressionService = require(script.Parent:WaitForChild("ProgressionService"))

export type ShopItem = {
	Id: string,
	Name: string,
	Description: string,
	Price: number,
	Category: string,
	Color: { number },
}

type AnimatedVendor = {
	Model: Model,
	Head: Instance?,
	Torso: Instance?,
	HeadBaseCF: CFrame?,
	TorsoBaseCF: CFrame?,
	Phase: number,
}

local VendorService = {}
local animatedVendors: { [Model]: AnimatedVendor } = {}
local registeredVendors: { [Model]: boolean } = {}
local heartbeatConn: RBXScriptConnection? = nil

local VENDOR_TITLES: { [string]: { Title: string, Prompt: string } } = {
	Potions = {
		Title = "LA BOTICA OSCURA — MERCADER DE POCIONES",
		Prompt = "Hablar con Mercader de Pociones",
	},
	Weapons = {
		Title = "LA FORJA DEL CAZADOR — MERCADER DE ARMAS",
		Prompt = "Hablar con Mercader de Armas",
	},
	Shields = {
		Title = "ARMERÍA ANDINA — GUARDIANA DE ESCUDOS",
		Prompt = "Hablar con Mercader de Escudos",
	},
}

local CATALOG: { [string]: { ShopItem } } = {
	Potions = {
		{
			Id = "minor_heal",
			Name = "Poción de Curación Menor",
			Description = "Objeto consumible: recupera +45 HP al instante.",
			Price = 25,
			Category = "Potions",
			Color = { 230, 50, 50 },
		},
		{
			Id = "andean_fury",
			Name = "Elixir de Furia Andina",
			Description = "Objeto consumible: +30% daño con espada durante 20 s.",
			Price = 50,
			Category = "Potions",
			Color = { 240, 165, 43 },
		},
	},
	Weapons = {
		{
			Id = "blessed_edge",
			Name = "Filo Consagrado (Mejora)",
			Description = "+15% daño permanente con tu Espada del Cazador.",
			Price = 80,
			Category = "Weapons",
			Color = { 210, 180, 95 },
		},
		{
			Id = "holy_water_blessing",
			Name = "Bendición de Agua Bendita",
			Description = "+30% daño contra Aya Huma durante 35 s.",
			Price = 45,
			Category = "Weapons",
			Color = { 75, 195, 240 },
		},
		{
			Id = "skill_Q",
			Name = "[Q] Tajo del Cóndor (Habilidad)",
			Description = "Proyecta media luna dorada perforante. Compra o sube hasta Nvl 5.",
			Price = 100,
			Category = "Weapons",
			Color = { 255, 205, 65 },
		},
		{
			Id = "skill_E",
			Name = "[E] Golpe Sísmico Andino (Habilidad)",
			Description = "Onda expansiva AoE + empuje + aturdimiento. Compra o sube hasta Nvl 5.",
			Price = 150,
			Category = "Weapons",
			Color = { 255, 155, 45 },
		},
		{
			Id = "skill_R",
			Name = "[R] Furia del Volcán (Habilidad)",
			Description = "Espada en fuego volcánico 8 s (+35% daño). Compra o sube hasta Nvl 5.",
			Price = 200,
			Category = "Weapons",
			Color = { 255, 85, 25 },
		},
	},
	Shields = {
		{
			Id = "andean_buckler",
			Name = "Escudo de Bronce Andino",
			Description = "Aumenta tu Vida Máxima en +25 HP permanentemente.",
			Price = 60,
			Category = "Shields",
			Color = { 165, 130, 72 },
		},
		{
			Id = "basilica_aegis",
			Name = "Égida de la Basílica",
			Description = "Aumenta tu Vida Máxima en +50 HP permanentemente.",
			Price = 120,
			Category = "Shields",
			Color = { 140, 45, 55 },
		},
	},
}

local function findItemById(itemId: string): ShopItem?
	for _, list in pairs(CATALOG) do
		for _, item in ipairs(list) do
			if item.Id == itemId then
				return item
			end
		end
	end
	return nil
end

local function resolveBasePart(inst: Instance?): BasePart?
	if not inst then
		return nil
	end
	if inst:IsA("BasePart") then
		return inst
	end
	return inst:FindFirstChildWhichIsA("BasePart", true)
end

local TAG_TO_TYPE: { [string]: string } = {
	PotionVendor = "Potions",
	WeaponVendor = "Weapons",
	ShieldVendor = "Shields",
}

local TYPE_TO_TAG: { [string]: string } = {
	Potions = "PotionVendor",
	Weapons = "WeaponVendor",
	Shields = "ShieldVendor",
}

local function inferVendorType(model: Model): string?
	-- 1. Prioridad: Tags globales de CollectionService
	for tag, vType in pairs(TAG_TO_TYPE) do
		if CollectionService:HasTag(model, tag) then
			model:SetAttribute("VendorType", vType)
			return vType
		end
	end
	-- 2. Atributo VendorType explícito
	local attr = model:GetAttribute("VendorType")
	if type(attr) == "string" and CATALOG[attr] then
		local tag = TYPE_TO_TAG[attr]
		if tag and not CollectionService:HasTag(model, tag) then
			CollectionService:AddTag(model, tag)
		end
		return attr
	end
	-- 3. Inferencia por nombre
	local lower = string.lower(model.Name)
	local inferred: string? = nil
	if string.find(lower, "potion", 1, true) or string.find(lower, "botica", 1, true) or string.find(lower, "chaman", 1, true) then
		inferred = "Potions"
	elseif string.find(lower, "weapon", 1, true) or string.find(lower, "forja", 1, true) or string.find(lower, "arma", 1, true) or string.find(lower, "espadachin", 1, true) then
		inferred = "Weapons"
	elseif string.find(lower, "shield", 1, true) or string.find(lower, "armor", 1, true) or string.find(lower, "escudo", 1, true) or string.find(lower, "monja", 1, true) then
		inferred = "Shields"
	end
	if inferred then
		model:SetAttribute("VendorType", inferred)
		local tag = TYPE_TO_TAG[inferred]
		if tag and not CollectionService:HasTag(model, tag) then
			CollectionService:AddTag(model, tag)
		end
		return inferred
	end
	return nil
end

local function emitPotionBurst(char: Model, colorA: Color3, colorB: Color3)
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "PotionEffectFX"
	emitter.Color = ColorSequence.new(colorA, colorB)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.7),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Lifetime = NumberRange.new(0.45, 0.85)
	emitter.Speed = NumberRange.new(4, 10)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = 0
	emitter.Parent = root
	emitter:Emit(24)
	Debris:AddItem(emitter, 1.1)
end

-- Entrega una poción consumible como Tool en el inventario del jugador
local function giveConsumablePotion(player: Player, itemId: string, toolName: string, bottleColor: Color3)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return
	end

	local tool = Instance.new("Tool")
	tool.Name = toolName
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	tool.GripPos = Vector3.new(0, -0.35, 0)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Shape = Enum.PartType.Ball
	handle.Size = Vector3.new(0.75, 0.9, 0.75)
	handle.Color = bottleColor
	handle.Material = Enum.Material.Neon
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool

	local used = false
	tool.Activated:Connect(function()
		if used then
			return
		end
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not char or not hum or hum.Health <= 0 then
			return
		end
		used = true

		local notify = Remotes.Get("VendorNotify")
		if itemId == "minor_heal" then
			hum.Health = math.min(hum.MaxHealth, hum.Health + 45)
			emitPotionBurst(char, Color3.fromRGB(85, 240, 120), Color3.fromRGB(235, 65, 65))
			notify:FireClient(player, {
				Text = "+45 HP recuperados (Poción de Curación Menor)",
				Success = true,
			})
		elseif itemId == "andean_fury" then
			player:SetAttribute("FuryBuffEnd", os.clock() + 20)
			emitPotionBurst(char, Color3.fromRGB(255, 175, 45), Color3.fromRGB(235, 45, 35))
			notify:FireClient(player, {
				Text = "¡Furia Andina activa! +30% daño con espada por 20 s",
				Success = true,
			})
		end

		tool:Destroy()
	end)

	tool.Parent = backpack
end

local function handlePurchase(player: Player, rawItemId: unknown)
	if type(rawItemId) ~= "string" then
		return
	end
	local notify = Remotes.Get("VendorNotify")

	-- Habilidades especiales comprables y mejorables (Nivel 1 al 5) validadas por ProgressionService
	if rawItemId == "skill_Q" or rawItemId == "skill_E" or rawItemId == "skill_R" then
		local skillKey = string.sub(rawItemId, 7, 7)
		local ok, msg = ProgressionService.BuyOrUpgradeSkill(player, skillKey, false)
		notify:FireClient(player, { Text = msg, Success = ok })
		return
	end

	local item = findItemById(rawItemId)
	if not item then
		return
	end

	if not GameLoop.SpendCoins(player, item.Price) then
		notify:FireClient(player, {
			Text = string.format("Monedas insuficientes (%d requeridas).", item.Price),
			Success = false,
		})
		return
	end

	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")

	if item.Id == "minor_heal" then
		giveConsumablePotion(player, item.Id, item.Name, Color3.fromRGB(230, 50, 50))
		notify:FireClient(player, {
			Text = "Compraste Poción de Curación Menor (en tu inventario).",
			Success = true,
		})
	elseif item.Id == "andean_fury" then
		giveConsumablePotion(player, item.Id, item.Name, Color3.fromRGB(240, 165, 43))
		notify:FireClient(player, {
			Text = "Compraste Elixir de Furia Andina (en tu inventario).",
			Success = true,
		})
	elseif item.Id == "blessed_edge" then
		local cur = player:GetAttribute("WeaponDamageMult")
		local nextMult = (type(cur) == "number" and cur or 1.0) + 0.15
		player:SetAttribute("WeaponDamageMult", nextMult)
		if char then
			emitPotionBurst(char, Color3.fromRGB(255, 225, 110), Color3.fromRGB(255, 255, 255))
		end
		notify:FireClient(player, {
			Text = string.format("¡Filo Consagrado! Daño de espada ahora x%.2f", nextMult),
			Success = true,
		})
	elseif item.Id == "holy_water_blessing" then
		player:SetAttribute("FuryBuffEnd", os.clock() + 35)
		if char then
			emitPotionBurst(char, Color3.fromRGB(95, 220, 255), Color3.fromRGB(255, 255, 255))
		end
		notify:FireClient(player, {
			Text = "¡Agua Bendita activa! +30% daño por 35 s",
			Success = true,
		})
	elseif item.Id == "andean_buckler" or item.Id == "basilica_aegis" then
		local bonus = (item.Id == "basilica_aegis") and 50 or 25
		local curBonus = player:GetAttribute("ShieldMaxHPBonus")
		local totalBonus = (type(curBonus) == "number" and curBonus or 0) + bonus
		player:SetAttribute("ShieldMaxHPBonus", totalBonus)
		ProgressionService.RefreshCharacterStats(player, false)
		if char then
			emitPotionBurst(char, Color3.fromRGB(220, 185, 95), Color3.fromRGB(120, 240, 150))
		end
		notify:FireClient(player, {
			Text = string.format("¡%s equipado! Vida Máxima +%d HP", item.Name, bonus),
			Success = true,
		})
	end
end

local function getPivotOrCFrame(inst: Instance): CFrame?
	if inst:IsA("Model") then
		return inst:GetPivot()
	elseif inst:IsA("BasePart") then
		return inst.CFrame
	end
	return nil
end

local function setPivotOrCFrame(inst: Instance, cf: CFrame)
	if inst:IsA("Model") then
		inst:PivotTo(cf)
	elseif inst:IsA("BasePart") then
		inst.CFrame = cf
	end
end

local function ensureBreathingLoop()
	if heartbeatConn then
		return
	end
	heartbeatConn = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for model, state in pairs(animatedVendors) do
			if not model.Parent then
				animatedVendors[model] = nil
				continue
			end
			local breath = math.sin(now * 2.0 + state.Phase)
			local sway = math.sin(now * 0.9 + state.Phase)

			if state.Torso and state.Torso.Parent and state.TorsoBaseCF then
				setPivotOrCFrame(
					state.Torso,
					state.TorsoBaseCF * CFrame.new(0, breath * 0.045, 0) * CFrame.Angles(math.rad(breath * 1.2), 0, 0)
				)
			end
			if state.Head and state.Head.Parent and state.HeadBaseCF then
				setPivotOrCFrame(
					state.Head,
					state.HeadBaseCF * CFrame.new(0, breath * 0.055, 0) * CFrame.Angles(math.rad(breath * 2.0), math.rad(sway * 5.5), 0)
				)
			end
		end
	end)
end

local function paintVendorDirect(model: Model, vendorType: string)
	local function setPart(p: BasePart, col: Color3, mat: Enum.Material)
		for _, c in ipairs(p:GetChildren()) do
			if c:IsA("SurfaceAppearance") then c:Destroy() end
		end
		if p:IsA("MeshPart") then (p :: MeshPart).TextureID = "" end
		p.Color = col
		p.Material = mat
	end

	for _, d in ipairs(model:GetDescendants()) do
		if not d:IsA("BasePart") then continue end
		local n = d.Name
		if vendorType == "Potions" then
			if n == "Hair" or n == "Cloak" or n == "LowerTorso" then
				setPart(d, Color3.fromRGB(28, 22, 20), Enum.Material.Fabric)
			elseif n == "FacePaint" then
				setPart(d, Color3.fromRGB(225, 220, 212), Enum.Material.SmoothPlastic)
			elseif n == "SkullNecklace" then
				setPart(d, Color3.fromRGB(205, 198, 180), Enum.Material.Limestone)
			elseif n == "RedBeads" then
				setPart(d, Color3.fromRGB(180, 28, 32), Enum.Material.SmoothPlastic)
			elseif n == "GoldDetails" then
				setPart(d, Color3.fromRGB(210, 165, 55), Enum.Material.Metal)
			elseif n == "Belt" then
				setPart(d, Color3.fromRGB(88, 48, 30), Enum.Material.Leather)
			else
				setPart(d, Color3.fromRGB(145, 98, 72), Enum.Material.SmoothPlastic)
			end
		elseif vendorType == "Weapons" then
			if n == "Hair" or n == "Hakama" then
				setPart(d, Color3.fromRGB(20, 20, 24), Enum.Material.Fabric)
			elseif n == "RedBandages" then
				setPart(d, Color3.fromRGB(135, 24, 28), Enum.Material.Fabric)
			elseif n == "WhiteSash" then
				setPart(d, Color3.fromRGB(215, 210, 202), Enum.Material.Fabric)
			elseif n == "Chains" then
				setPart(d, Color3.fromRGB(70, 72, 78), Enum.Material.Metal)
			elseif n == "Sword_Scabbard" then
				setPart(d, Color3.fromRGB(58, 38, 32), Enum.Material.Wood)
			elseif n == "Sword_Hilt" then
				setPart(d, Color3.fromRGB(78, 52, 95), Enum.Material.Fabric)
			elseif n == "Sword_Gold" then
				setPart(d, Color3.fromRGB(205, 165, 60), Enum.Material.Metal)
			else
				setPart(d, Color3.fromRGB(205, 202, 198), Enum.Material.SmoothPlastic)
			end
		elseif vendorType == "Shields" then
			if n == "Cloak" then
				setPart(d, Color3.fromRGB(16, 16, 20), Enum.Material.Fabric)
			elseif n == "Hair" then
				setPart(d, Color3.fromRGB(105, 24, 28), Enum.Material.SmoothPlastic)
			elseif n == "Eyes" then
				setPart(d, Color3.fromRGB(255, 185, 45), Enum.Material.Neon)
			elseif n == "Cross" then
				setPart(d, Color3.fromRGB(175, 140, 55), Enum.Material.Metal)
			else
				setPart(d, Color3.fromRGB(185, 192, 198), Enum.Material.SmoothPlastic)
			end
		end
	end
end

local function registerVendorModel(model: Model)
	if registeredVendors[model] then
		return
	end
	local vendorType = inferVendorType(model)
	if not vendorType then
		return
	end
	registeredVendors[model] = true
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local isR15NPC = model:GetAttribute("IsR15NPC") == true
	if not isR15NPC then
		paintVendorDirect(model, vendorType)
		-- Auto-escalar si Roblox importó 1m = 1 stud (~1.7 studs) -> ~6.1 studs (1.72 m)
		local _, rawSize = model:GetBoundingBox()
		if rawSize.Y > 0.5 and rawSize.Y < 3.5 then
			local prevBottom = model:GetBoundingBox().Position.Y - rawSize.Y * 0.5
			model:ScaleTo(6.1 / rawSize.Y)
			local newCF, newSize = model:GetBoundingBox()
			local newBottom = newCF.Position.Y - newSize.Y * 0.5
			model:PivotTo(model:GetPivot() + Vector3.new(0, prevBottom - newBottom, 0))
		end
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
			end
		end
	else
		-- Avatar R15 nativo: solo HumanoidRootPart anclado para conservar Motor6D de respiración
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = (d.Name == "HumanoidRootPart")
			end
		end
		-- Animación idle suave usando Motor6D Waist y Neck nativos del R15
		local waist = model:FindFirstChild("Waist", true)
		local neck = model:FindFirstChild("Neck", true)
		if waist and waist:IsA("Motor6D") then
			local baseWaist = waist.C0
			local baseNeck = if neck and neck:IsA("Motor6D") then neck.C0 else nil
			local phase = math.random() * math.pi * 2
			RunService.Heartbeat:Connect(function()
				if not model.Parent or not waist.Parent then return end
				local t = os.clock()
				local b = math.sin(t * 2.0 + phase)
				waist.C0 = baseWaist * CFrame.new(0, b * 0.03, 0) * CFrame.Angles(math.rad(b * 1.4), 0, 0)
				if neck and neck:IsA("Motor6D") and baseNeck then
					neck.C0 = baseNeck * CFrame.Angles(math.rad(b * 1.5), math.rad(math.sin(t * 0.8 + phase) * 5), 0)
				end
			end)
		end
	end

	-- Anclar ProximityPrompt en UpperTorso/Head/HumanoidRootPart
	local anchorPart = resolveBasePart(model:FindFirstChild("UpperTorso", true))
		or resolveBasePart(model:FindFirstChild("Torso", true))
		or resolveBasePart(model:FindFirstChild("Head", true))
		or model.PrimaryPart
		or model:FindFirstChildWhichIsA("BasePart", true)

	if anchorPart then
		local existingPrompt = anchorPart:FindFirstChildOfClass("ProximityPrompt")
		if existingPrompt then
			existingPrompt:Destroy()
		end
		local info = VENDOR_TITLES[vendorType]
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "VendorPrompt"
		prompt.ActionText = info.Prompt
		prompt.ObjectText = info.Title
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Parent = anchorPart

		prompt.Triggered:Connect(function(player: Player)
			ProceduralAnimator.TriggerVendorGreet(model)
			local stats = GameLoop.GetStats(player)
			Remotes.Get("VendorOpen"):FireClient(player, {
				VendorType = vendorType,
				Title = info.Title,
				Coins = stats.Coins,
				Items = CATALOG[vendorType],
			})
		end)
	end

	-- Animación procedural viva 60 FPS (respiración + seguimiento de cabeza + saludo al hablar)
	ProceduralAnimator.RegisterVendor(model)

	print(string.format("[VendorService] Mercader registrado con ProceduralAnimator: %s (VendorType = %s)", model.Name, vendorType))
end

function VendorService.Init()
	local function tryRegister(inst: Instance)
		if inst:IsA("Model") and inst:IsDescendantOf(Workspace) then
			registerVendorModel(inst)
		end
	end

	-- 1. Registro global por CollectionService (funciona en Inicio, Plaza Redonda y futuras iglesias/zonas)
	for tag in pairs(TAG_TO_TYPE) do
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do
			tryRegister(inst)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst: Instance)
			task.defer(function()
				if inst.Parent then
					tryRegister(inst)
				end
			end)
		end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst: Instance)
			if inst:IsA("Model") then
				registeredVendors[inst] = nil
			end
		end)
	end

	-- 2. Respaldo para carpetas de vendedores existentes (Workspace.Vendors y ColonialRoundPlaza.PlazaVendors)
	local vendorsFolder = Workspace:FindFirstChild("Vendors")
	if not vendorsFolder then
		local f = Instance.new("Folder")
		f.Name = "Vendors"
		f.Parent = Workspace
		vendorsFolder = f
	end
	for _, child in ipairs(vendorsFolder:GetChildren()) do
		tryRegister(child)
	end
	vendorsFolder.ChildAdded:Connect(function(child: Instance)
		task.defer(function()
			if child.Parent then
				tryRegister(child)
			end
		end)
	end)

	local plaza = Workspace:FindFirstChild("ColonialRoundPlaza")
	local plazaVendors = plaza and plaza:FindFirstChild("PlazaVendors")
	if plazaVendors then
		for _, child in ipairs(plazaVendors:GetChildren()) do
			tryRegister(child)
		end
	end

	Remotes.Get("VendorPurchase").OnServerEvent:Connect(function(player: Player, itemId: unknown)
		handlePurchase(player, itemId)
	end)
end

return VendorService
