--!strict
-- VendorService.luau — Detecta NPCs en Workspace.Vendors (VendorType = "Potions" | "Weapons" | "Shields"),
-- agrega ProximityPrompt, animación procedural de respiración, catálogo conectado a monedas y pociones consumibles.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local GameLoop = require(script.Parent.Parent:WaitForChild("GameLoop"))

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
			Description = "+30% daño contra Penitentes durante 35 s.",
			Price = 45,
			Category = "Weapons",
			Color = { 75, 195, 240 },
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

local function inferVendorType(model: Model): string?
	local attr = model:GetAttribute("VendorType")
	if type(attr) == "string" and CATALOG[attr] then
		return attr
	end
	local lower = string.lower(model.Name)
	if string.find(lower, "potion", 1, true) or string.find(lower, "botica", 1, true) then
		model:SetAttribute("VendorType", "Potions")
		return "Potions"
	elseif string.find(lower, "weapon", 1, true) or string.find(lower, "forja", 1, true) or string.find(lower, "arma", 1, true) then
		model:SetAttribute("VendorType", "Weapons")
		return "Weapons"
	elseif string.find(lower, "shield", 1, true) or string.find(lower, "armor", 1, true) or string.find(lower, "escudo", 1, true) then
		model:SetAttribute("VendorType", "Shields")
		return "Shields"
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
	local item = findItemById(rawItemId)
	if not item then
		return
	end

	local notify = Remotes.Get("VendorNotify")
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
		if hum then
			hum.MaxHealth = 100 + totalBonus
			hum.Health = math.min(hum.MaxHealth, hum.Health + bonus)
		end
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

	-- Anclar ProximityPrompt en Torso/Head/PrimaryPart
	local anchorPart = resolveBasePart(model:FindFirstChild("Torso", true))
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
			local stats = GameLoop.GetStats(player)
			Remotes.Get("VendorOpen"):FireClient(player, {
				VendorType = vendorType,
				Title = info.Title,
				Coins = stats.Coins,
				Items = CATALOG[vendorType],
			})
		end)
	end

	-- Animación procedural suave de respiración en Head y Torso
	local headInst = model:FindFirstChild("Head", true)
	local torsoInst = model:FindFirstChild("Torso", true)
	animatedVendors[model] = {
		Model = model,
		Head = headInst,
		Torso = torsoInst,
		HeadBaseCF = headInst and getPivotOrCFrame(headInst) or nil,
		TorsoBaseCF = torsoInst and getPivotOrCFrame(torsoInst) or nil,
		Phase = math.random() * math.pi * 2,
	}
	ensureBreathingLoop()

	print(string.format("[VendorService] Mercader registrado: %s (VendorType = %s)", model.Name, vendorType))
end

function VendorService.Init()
	local vendorsFolder = Workspace:FindFirstChild("Vendors")
	if not vendorsFolder then
		local f = Instance.new("Folder")
		f.Name = "Vendors"
		f.Parent = Workspace
		vendorsFolder = f
	end

	for _, child in ipairs(vendorsFolder:GetChildren()) do
		if child:IsA("Model") then
			registerVendorModel(child)
		end
	end

	vendorsFolder.ChildAdded:Connect(function(child: Instance)
		if child:IsA("Model") then
			task.defer(function()
				if child.Parent then
					registerVendorModel(child)
				end
			end)
		end
	end)

	-- Reaplicar bono de vida máxima al respawnear si compró escudos
	Players.PlayerAdded:Connect(function(player: Player)
		player.CharacterAdded:Connect(function(char: Model)
			local hum = char:WaitForChild("Humanoid") :: Humanoid
			local bonus = player:GetAttribute("ShieldMaxHPBonus")
			if type(bonus) == "number" and bonus > 0 then
				hum.MaxHealth = 100 + bonus
				hum.Health = hum.MaxHealth
			end
		end)
	end)

	Remotes.Get("VendorPurchase").OnServerEvent:Connect(function(player: Player, itemId: unknown)
		handlePurchase(player, itemId)
	end)
end

return VendorService
