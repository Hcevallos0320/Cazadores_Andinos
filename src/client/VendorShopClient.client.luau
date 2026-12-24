--!strict
-- VendorShopClient.client.luau — Tiendas RPG Comerciales Split 3D (Armas, Armaduras y Pociones)
--   - DisplayOrder = 15 + oculta temporalmente el dock inferior (HideBottomDock) y ProximityPrompts mientras está abierta
--   - Encabezado bronce/oro sólido con saldo visible de Monedas, Plata y Constelaciones del Abismo + botón rojo X 3D
--   - 2 pestañas en Armas y Armaduras: COMPRAR | FORJAR / MEJORAR (1.0 -> 1.1 -> ... -> 1.5 -> 2.0 -> ... -> 5.0)
--   - Izquierda (55%): Cuadrícula de tarjetas con color de rareza y miniaturas 3D (ViewportFrame)
--   - Derecha (45%): Escenario 3D giratorio en grande, barras de stats, comparación verde Actual -> Siguiente y botón 3D táctil
--   - CERO bloqueo de debounce: mejora consecutiva fluida en tiempo real hasta 5.0.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local WeaponConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeaponConfig"))
local ArmorCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArmorCatalog"))
local CombatBalanceConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("CombatBalanceConfig"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local vendorOpenRemote = Remotes.Get("VendorOpen")
local vendorPurchaseRemote = Remotes.Get("VendorPurchase")
local vendorNotifyRemote = Remotes.Get("VendorNotify")

local gui = Instance.new("ScreenGui")
gui.Name = "VendorShopUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
pcall(function()
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
end)
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 15
gui.Parent = playerGui

-- Blur suave cuando la tienda está abierta
local shopBlur = Lighting:FindFirstChild("VendorShopBlur") :: BlurEffect?
if not shopBlur then
	local b = Instance.new("BlurEffect")
	b.Name = "VendorShopBlur"
	b.Size = 0
	b.Enabled = true
	b.Parent = Lighting
	shopBlur = b
end

-- ============================================================================
-- ESTADO GLOBAL DECLARADO AL INICIO (EVITA CUALQUIER ERROR DE REFERENCIA/DEBOUNCE)
-- ============================================================================
type RarityKey = "Common" | "Rare" | "Epic" | "Legendary" | "Celestial"
type ShopTab = "Buy" | "Forge"

type ItemPayload = {
	Id: string,
	Name: string,
	Description: string,
	Substats: string?,
	Rarity: string?,
	IsRobux: boolean?,
	Owned: boolean?,
	Equipped: boolean?,
	Price: number,
	Color: { number }?,
	WeaponId: string?,
	ArmorId: string?,
	MaterialCost: { [string]: number }?,
}

type ShopState = {
	VendorType: string,
	Title: string,
	Coins: number,
	Silver: number,
	Constellations: number,
	EquippedWeapon: string,
	EquippedArmor: string,
	OwnedWeapons: { string },
	OwnedArmors: { string },
	WeaponLevels: { [string]: any },
	ArmorLevels: { [string]: any },
	Items: { ItemPayload },
}

local shopState: ShopState = {
	VendorType = "Weapons",
	Title = "LA FORJA DEL CAZADOR",
	Coins = 100,
	Silver = 0,
	Constellations = 0,
	EquippedWeapon = "EstoqueColonial",
	EquippedArmor = "PeregrinoParamo",
	OwnedWeapons = { "EstoqueColonial" },
	OwnedArmors = { "PeregrinoParamo" },
	WeaponLevels = { EstoqueColonial = { Tier = 1, Sub = 0 } },
	ArmorLevels = { PeregrinoParamo = { Tier = 1, Sub = 0 } },
	Items = {},
}

local activeTab: ShopTab = "Buy"
local selectedKey: string = ""
local forgeInFlight = false
local inspectorModel: Model? = nil
local inspectorBaseCF: CFrame = CFrame.new()
local spinAngle = 0.0

-- ============================================================================
-- TEMAS DE RAREZA, CATÁLOGO VISUAL DE ARMADURAS Y HELPERS 3D
-- ============================================================================
type RarityTheme = {
	Label: string,
	Top: Color3,
	Bottom: Color3,
	Border: Color3,
	Light: Color3,
}

local RARITY_THEMES: { [RarityKey]: RarityTheme } = {
	Common = {
		Label = "COMÚN",
		Top = Color3.fromRGB(75, 85, 99),
		Bottom = Color3.fromRGB(31, 41, 55),
		Border = Color3.fromRGB(156, 163, 175),
		Light = Color3.fromRGB(215, 224, 236),
	},
	Rare = {
		Label = "RARO",
		Top = Color3.fromRGB(37, 99, 235),
		Bottom = Color3.fromRGB(30, 58, 138),
		Border = Color3.fromRGB(96, 165, 250),
		Light = Color3.fromRGB(145, 198, 255),
	},
	Epic = {
		Label = "ÉPICO",
		Top = Color3.fromRGB(147, 51, 234),
		Bottom = Color3.fromRGB(76, 29, 149),
		Border = Color3.fromRGB(192, 132, 252),
		Light = Color3.fromRGB(210, 155, 255),
	},
	Legendary = {
		Label = "LEGENDARIO",
		Top = Color3.fromRGB(245, 158, 11),
		Bottom = Color3.fromRGB(146, 64, 14),
		Border = Color3.fromRGB(253, 224, 71),
		Light = Color3.fromRGB(255, 222, 135),
	},
	Celestial = {
		Label = "CELESTIAL",
		Top = Color3.fromRGB(239, 68, 68),
		Bottom = Color3.fromRGB(127, 29, 29),
		Border = Color3.fromRGB(252, 165, 165),
		Light = Color3.fromRGB(255, 170, 145),
	},
}

type ArmorMeta = {
	Id: string,
	Name: string,
	ShortName: string,
	Rarity: RarityKey,
	MaxHPBonus: number,
	DefenseBonus: number,
	BonusStamina: number?,
	BonusSkillDmg: number?,
	SkillCooldownReduction: number?,
	PassivesText: string?,
	Description: string,
	PrimaryColor: Color3,
	TrimColor: Color3,
	GemColor: Color3,
}

local REAL_ARMOR_RARITIES: { [string]: RarityKey } = {
	Armor_01_RondadorQuito = "Common",
	Armor_02_GuerreroCaranqui = "Common",
	Armor_03_TercioReal = "Rare",
	Armor_04_ChamanYachak = "Rare",
	Armor_05_InquisidorVoto = "Epic",
	Armor_06_CaciqueAbismo = "Epic",
	Armor_07_IntiReySol = "Legendary",
	Armor_08_ConquistadorReal = "Legendary",
	Armor_09_SincretismoDemoniaco = "Legendary",
}

local ARMOR_META: { [string]: ArmorMeta } = {
	PeregrinoParamo = {
		Id = "PeregrinoParamo",
		Name = "Peregrino del Páramo",
		ShortName = "Peregrino",
		Rarity = "Common",
		MaxHPBonus = 0,
		DefenseBonus = 0.0,
		Description = "Atuendo ligero de cuero curtido y poncho oscuro ideal para explorar la cordillera.",
		PrimaryColor = Color3.fromRGB(84, 72, 62),
		TrimColor = Color3.fromRGB(152, 128, 92),
		GemColor = Color3.fromRGB(185, 190, 200),
	},
	ArmaduraBasilica = {
		Id = "ArmaduraBasilica",
		Name = "Armadura de la Basílica",
		ShortName = "Basílica",
		Rarity = "Rare",
		MaxHPBonus = 40,
		DefenseBonus = 0.06,
		Description = "Coraza templada en hierro neogótico con grabados sagrados de la Basílica.",
		PrimaryColor = Color3.fromRGB(58, 66, 86),
		TrimColor = Color3.fromRGB(220, 178, 68),
		GemColor = Color3.fromRGB(72, 162, 255),
	},
	ArmaduraCotopaxi = {
		Id = "ArmaduraCotopaxi",
		Name = "Armadura del Cotopaxi",
		ShortName = "Cotopaxi",
		Rarity = "Epic",
		MaxHPBonus = 85,
		DefenseBonus = 0.12,
		Description = "Placas de basalto volcánico imbuidas con fuego del cráter andino.",
		PrimaryColor = Color3.fromRGB(48, 36, 54),
		TrimColor = Color3.fromRGB(238, 128, 38),
		GemColor = Color3.fromRGB(255, 92, 28),
	},
	ArmaduraAbismoIwia = {
		Id = "ArmaduraAbismoIwia",
		Name = "Armadura Abismo de Iwia",
		ShortName = "Abismo Iwia",
		Rarity = "Legendary",
		MaxHPBonus = 140,
		DefenseBonus = 0.18,
		Description = "Reliquia forjada con la esencia del Señor del Abismo. Defensa suprema en las Catacumbas.",
		PrimaryColor = Color3.fromRGB(34, 24, 30),
		TrimColor = Color3.fromRGB(245, 185, 58),
		GemColor = Color3.fromRGB(245, 42, 62),
	},
}

-- Inyectar las 9 armaduras reales desde ArmorCatalog preservando 100% sus stats/substats y pasivas originales
for _, aDef in ipairs(ArmorCatalog.List) do
	local accent = Color3.fromRGB(aDef.AccentColor[1], aDef.AccentColor[2], aDef.AccentColor[3])
	local extraParts: { string } = {}
	if aDef.Stats.BonusSkillDmg > 0 then
		table.insert(extraParts, string.format("+%d%% Daño Hab.", math.floor(aDef.Stats.BonusSkillDmg * 100 + 0.5)))
	end
	if aDef.Stats.SkillCooldownReduction > 0 then
		table.insert(extraParts, string.format("-%d%% CD Hab.", math.floor(aDef.Stats.SkillCooldownReduction * 100 + 0.5)))
	end
	for _, p in ipairs(aDef.Passives) do
		table.insert(extraParts, p.Name .. ": " .. p.Description)
	end
	ARMOR_META[aDef.Id] = {
		Id = aDef.Id,
		Name = aDef.Name,
		ShortName = aDef.Name,
		Rarity = REAL_ARMOR_RARITIES[aDef.Id] or "Rare",
		MaxHPBonus = aDef.Stats.BonusHP,
		DefenseBonus = aDef.Stats.BonusDefense,
		BonusStamina = aDef.Stats.BonusStamina,
		BonusSkillDmg = aDef.Stats.BonusSkillDmg,
		SkillCooldownReduction = aDef.Stats.SkillCooldownReduction,
		PassivesText = if #extraParts > 0 then table.concat(extraParts, "  •  ") else nil,
		Description = aDef.Lore,
		PrimaryColor = accent,
		TrimColor = accent,
		GemColor = accent,
	}
end

local function formatNumber(n: number): string
	local rounded = math.floor(n)
	local s = tostring(math.abs(rounded))
	while true do
		local nextStr, k = string.gsub(s, "^(%d+)(%d%d%d)", "%1,%2")
		s = nextStr
		if k == 0 then break end
	end
	return if rounded < 0 then ("-" .. s) else s
end

local function addTextStroke(lbl: GuiObject, thickness: number?)
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(10, 10, 14)
	st.Thickness = thickness or 1.6
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	st.Parent = lbl
end

local function addBorderStroke(frame: GuiObject, col: Color3, thickness: number): UIStroke
	local st = Instance.new("UIStroke")
	st.Color = col
	st.Thickness = thickness
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = frame
	return st
end

type TactileBtn = {
	Root: Frame,
	Cap: TextButton,
	Label: TextLabel,
	Grad: UIGradient,
	SetTheme: (topCol: Color3, botCol: Color3, shadowCol: Color3, text: string, enabled: boolean) -> (),
}

local function create3DButton(
	parent: Instance,
	name: string,
	size: UDim2,
	pos: UDim2,
	topCol: Color3,
	botCol: Color3,
	shadowCol: Color3,
	text: string,
	textSize: number,
	zIndex: number,
	onClick: () -> ()
): TactileBtn
	local root = Instance.new("Frame")
	root.Name = name
	root.Size = size
	root.Position = pos
	root.BackgroundColor3 = shadowCol
	root.BorderSizePixel = 0
	root.ZIndex = zIndex
	root.Parent = parent
	Instance.new("UICorner", root).CornerRadius = UDim.new(0, 8)
	addBorderStroke(root, Color3.fromRGB(10, 10, 14), 2.0)

	local cap = Instance.new("TextButton")
	cap.Size = UDim2.new(1, 0, 1, -4)
	cap.Position = UDim2.new(0, 0, 0, 0)
	cap.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	cap.BorderSizePixel = 0
	cap.AutoButtonColor = false
	cap.Text = ""
	cap.ZIndex = zIndex + 1
	cap.Parent = root
	Instance.new("UICorner", cap).CornerRadius = UDim.new(0, 7)

	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(topCol, botCol)
	grad.Rotation = 90
	grad.Parent = cap

	local bevel = Instance.new("Frame")
	bevel.Size = UDim2.new(1, -6, 0, 2)
	bevel.Position = UDim2.new(0, 3, 0, 2)
	bevel.BackgroundColor3 = Color3.fromRGB(255, 248, 224)
	bevel.BackgroundTransparency = 0.65
	bevel.BorderSizePixel = 0
	bevel.ZIndex = zIndex + 2
	bevel.Parent = cap
	Instance.new("UICorner", bevel).CornerRadius = UDim.new(1, 0)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -8, 1, 0)
	lbl.Position = UDim2.new(0, 4, 0, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.FredokaOne
	lbl.TextSize = textSize
	lbl.TextColor3 = Color3.fromRGB(255, 252, 242)
	lbl.Text = text
	lbl.ZIndex = zIndex + 3
	lbl.Parent = cap
	addTextStroke(lbl, 1.5)

	local isEnabled = true
	cap.MouseButton1Down:Connect(function()
		if not isEnabled then return end
		TweenService:Create(cap, TweenInfo.new(0.06), { Position = UDim2.new(0, 0, 0, 3) }):Play()
	end)
	local function up()
		TweenService:Create(cap, TweenInfo.new(0.10), { Position = UDim2.new(0, 0, 0, 0) }):Play()
	end
	cap.MouseButton1Up:Connect(up)
	cap.MouseLeave:Connect(up)
	cap.MouseButton1Click:Connect(function()
		if not isEnabled then return end
		onClick()
	end)

	return {
		Root = root,
		Wrap = root,
		Cap = cap,
		Label = lbl,
		Grad = grad,
		SetTheme = function(tCol: Color3, bCol: Color3, sCol: Color3, newText: string, enabled: boolean)
			isEnabled = enabled
			root.BackgroundColor3 = sCol
			grad.Color = ColorSequence.new(tCol, bCol)
			lbl.Text = newText
			cap.Active = enabled
		end,
	}
end

-- ============================================================================
-- GENERADORES DE MODELOS 3D PARA VIEWPORTFRAME
-- ============================================================================
local function sanitizeForViewport(model: Instance)
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BaseScript") or desc:IsA("Sound") or desc:IsA("ProximityPrompt") or desc:IsA("TouchTransmitter") then
			desc:Destroy()
		elseif desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanTouch = false
			desc.CanQuery = false
		end
	end
end

local function cloneRealWeaponModel(weaponId: string): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local weaponsFolder = assets and assets:FindFirstChild("Weapons")
	local src = weaponsFolder and weaponsFolder:FindFirstChild(weaponId)
	if not src then
		local char = player.Character
		local bp = player:FindFirstChildOfClass("Backpack")
		for _, cont in ipairs({ char, bp }) do
			if cont then
				for _, t in ipairs(cont:GetChildren()) do
					if t:IsA("Tool") and t:GetAttribute("WeaponId") == weaponId then
						src = t
						break
					end
				end
			end
			if src then break end
		end
	end
	if not src then
		-- Fallback espada estilizada 3D
		local m = Instance.new("Model")
		local blade = Instance.new("Part")
		blade.Size = Vector3.new(0.24, 3.6, 0.08)
		blade.CFrame = CFrame.new(0, 1.0, 0)
		blade.Color = Color3.fromRGB(210, 218, 228)
		blade.Material = Enum.Material.Metal
		blade.Anchored = true
		blade.Parent = m
		local guard = Instance.new("Part")
		guard.Size = Vector3.new(1.1, 0.22, 0.28)
		guard.CFrame = CFrame.new(0, -0.75, 0)
		guard.Color = Color3.fromRGB(218, 175, 58)
		guard.Material = Enum.Material.Metal
		guard.Anchored = true
		guard.Parent = m
		local grip = Instance.new("Part")
		grip.Size = Vector3.new(0.22, 0.85, 0.22)
		grip.CFrame = CFrame.new(0, -1.25, 0)
		grip.Color = Color3.fromRGB(48, 32, 26)
		grip.Material = Enum.Material.Leather
		grip.Anchored = true
		grip.Parent = m
		return m
	end

	local wrap = Instance.new("Model")
	wrap.Name = weaponId .. "_ShopVP"
	local clone = src:Clone()
	sanitizeForViewport(clone)
	if clone:IsA("Model") or clone:IsA("Tool") then
		for _, ch in ipairs(clone:GetChildren()) do
			if ch:IsA("BasePart") or ch:IsA("Model") then
				ch.Parent = wrap
			end
		end
		clone:Destroy()
	elseif clone:IsA("BasePart") then
		clone.Parent = wrap
	end
	return wrap
end

local LEGACY_ARMOR_MODEL_MAP: { [string]: string } = {
	PeregrinoParamo = "Armor_01_RondadorQuito",
	ArmaduraExplorador = "Armor_02_GuerreroCaranqui",
	ArmaduraBasilica = "Armor_03_TercioReal",
	ArmaduraCotopaxi = "Armor_06_CaciqueAbismo",
	ArmaduraAbismoIwia = "Armor_09_SincretismoDemoniaco",
}

-- Clona el modelo 3D real importado desde ReplicatedStorage.Assets.Armors (cero cubos provisionales)
local function buildArmor3D(meta: ArmorMeta): Model
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local armorsFolder = assets and assets:FindFirstChild("Armors")
	local modelName = LEGACY_ARMOR_MODEL_MAP[meta.Id] or meta.Id
	local tpl = armorsFolder and (armorsFolder:FindFirstChild(modelName) or armorsFolder:FindFirstChild("Armor_01_RondadorQuito"))

	local wrap = Instance.new("Model")
	wrap.Name = meta.Id .. "_Real3D"
	if tpl then
		local clone = tpl:Clone()
		sanitizeForViewport(clone)
		if clone:IsA("Model") then
			for _, child in ipairs(clone:GetChildren()) do
				child.Parent = wrap
			end
			clone:Destroy()
		elseif clone:IsA("BasePart") then
			clone.Parent = wrap
		end
	end
	return wrap
end

local function buildPotion3D(liquidColor: Color3): Model
	local m = Instance.new("Model")
	local glass = Instance.new("Part")
	glass.Shape = Enum.PartType.Ball
	glass.Size = Vector3.new(2.1, 2.1, 2.1)
	glass.CFrame = CFrame.new(0, -0.2, 0)
	glass.Color = Color3.fromRGB(220, 238, 255)
	glass.Material = Enum.Material.Glass
	glass.Transparency = 0.52
	glass.Anchored = true
	glass.Parent = m

	local liq = Instance.new("Part")
	liq.Shape = Enum.PartType.Ball
	liq.Size = Vector3.new(1.68, 1.68, 1.68)
	liq.CFrame = CFrame.new(0, -0.32, 0)
	liq.Color = liquidColor
	liq.Material = Enum.Material.Neon
	liq.Anchored = true
	liq.Parent = m

	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.26, 2.15, 2.15)
	ring.CFrame = CFrame.new(0, -0.15, 0) * CFrame.Angles(0, 0, math.rad(90))
	ring.Color = Color3.fromRGB(218, 175, 58)
	ring.Material = Enum.Material.Metal
	ring.Anchored = true
	ring.Parent = m

	local neck = Instance.new("Part")
	neck.Shape = Enum.PartType.Cylinder
	neck.Size = Vector3.new(0.95, 0.72, 0.72)
	neck.CFrame = CFrame.new(0, 1.05, 0) * CFrame.Angles(0, 0, math.rad(90))
	neck.Color = Color3.fromRGB(210, 228, 245)
	neck.Material = Enum.Material.Glass
	neck.Transparency = 0.42
	neck.Anchored = true
	neck.Parent = m

	local cork = Instance.new("Part")
	cork.Shape = Enum.PartType.Cylinder
	cork.Size = Vector3.new(0.48, 0.62, 0.62)
	cork.CFrame = CFrame.new(0, 1.58, 0) * CFrame.Angles(0, 0, math.rad(90))
	cork.Color = Color3.fromRGB(132, 84, 44)
	cork.Material = Enum.Material.Wood
	cork.Anchored = true
	cork.Parent = m
	return m
end

local function buildCrest3D(accent: Color3, isShield: boolean): Model
	local m = Instance.new("Model")
	if isShield then
		local base = Instance.new("Part")
		base.Size = Vector3.new(2.0, 2.5, 0.35)
		base.Color = Color3.fromRGB(52, 48, 58)
		base.Material = Enum.Material.Metal
		base.Anchored = true
		base.Parent = m
		local rim = Instance.new("Part")
		rim.Size = Vector3.new(2.2, 2.7, 0.22)
		rim.CFrame = CFrame.new(0, 0, 0.08)
		rim.Color = accent
		rim.Material = Enum.Material.Metal
		rim.Anchored = true
		rim.Parent = m
		local emblem = Instance.new("Part")
		emblem.Size = Vector3.new(0.9, 0.9, 0.25)
		emblem.CFrame = CFrame.new(0, 0.1, -0.14) * CFrame.Angles(0, 0, math.rad(45))
		emblem.Color = accent
		emblem.Material = Enum.Material.Neon
		emblem.Anchored = true
		emblem.Parent = m
	else
		local crystal = Instance.new("Part")
		crystal.Size = Vector3.new(1.5, 2.2, 1.5)
		crystal.CFrame = CFrame.Angles(math.rad(22), math.rad(45), math.rad(16))
		crystal.Color = accent
		crystal.Material = Enum.Material.Neon
		crystal.Transparency = 0.14
		crystal.Anchored = true
		crystal.Parent = m
		local ring = Instance.new("Part")
		ring.Size = Vector3.new(2.4, 0.22, 2.4)
		ring.CFrame = CFrame.Angles(math.rad(28), math.rad(15), math.rad(-22))
		ring.Color = Color3.fromRGB(224, 182, 68)
		ring.Material = Enum.Material.Metal
		ring.Anchored = true
		ring.Parent = m
	end
	return m
end

local function mountModelInViewport(vp: ViewportFrame, model: Model, lightCol: Color3, tiltDiagonal: boolean): Model
	vp:ClearAllChildren()
	local world = Instance.new("WorldModel")
	world.Parent = vp
	model.Parent = world

	local cf, size = model:GetBoundingBox()
	local centerOffset = cf.Position
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.CFrame = desc.CFrame - centerOffset
		end
	end
	if tiltDiagonal then
		model:PivotTo(CFrame.Angles(math.rad(14), math.rad(-25), math.rad(38)))
	else
		model:PivotTo(CFrame.Angles(math.rad(10), math.rad(20), 0))
	end

	local _, finalSize = model:GetBoundingBox()
	local radius = math.max(finalSize.Magnitude * 0.5, 0.75)
	local dist = radius * 2.1

	local cam = Instance.new("Camera")
	cam.FieldOfView = 38
	cam.CFrame = CFrame.lookAt(Vector3.new(0, radius * 0.14, dist), Vector3.new(0, 0, 0))
	cam.Parent = vp
	vp.CurrentCamera = cam
	vp.Ambient = Color3.fromRGB(185, 178, 168)
	vp.LightColor = Color3.fromRGB(255, 238, 208):Lerp(lightCol, 0.35)
	vp.LightDirection = Vector3.new(-0.6, -0.7, -1.0)
	return model
end

-- ============================================================================
-- VENTANA SPLIT COMERCIAL RPG (55% IZQUIERDA CUADRÍCULA 3D | 45% DERECHA INSPECTOR/FORJA)
-- ============================================================================
local modal = Instance.new("Frame")
modal.Name = "CommercialShopModal"
modal.AnchorPoint = Vector2.new(0.5, 0.5)
modal.Position = UDim2.new(0.5, 0, 0.53, 0)
modal.Active = true
modal.Size = UDim2.new(0, 880, 0, 560)
modal.BackgroundColor3 = Color3.fromRGB(14, 15, 22)
modal.BorderSizePixel = 0
modal.Visible = false
modal.ZIndex = 10
modal.Parent = gui
Instance.new("UICorner", modal).CornerRadius = UDim.new(0, 14)
addBorderStroke(modal, Color3.fromRGB(10, 10, 14), 3.0)

local modalScale = Instance.new("UIScale")
modalScale.Scale = 1
modalScale.Parent = modal

local innerGold = Instance.new("Frame")
innerGold.Size = UDim2.new(1, -6, 1, -6)
innerGold.Position = UDim2.new(0, 3, 0, 3)
innerGold.BackgroundTransparency = 1
innerGold.ZIndex = 11
innerGold.Parent = modal
Instance.new("UICorner", innerGold).CornerRadius = UDim.new(0, 12)
addBorderStroke(innerGold, Color3.fromRGB(208, 162, 56), 1.8)

-- ENCABEZADO SÓLIDO BRONCE/ORO CON SALDO DE MONEDAS, PLATA Y CONSTELACIONES + BOTÓN ROJO X 3D
local topBar = Instance.new("Frame")
topBar.Name = "HeaderBar"
topBar.Size = UDim2.new(1, 0, 0, 62)
topBar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
topBar.BorderSizePixel = 0
topBar.ZIndex = 12
topBar.Parent = modal
Instance.new("UICorner", topBar).CornerRadius = UDim.new(0, 12)

local topGrad = Instance.new("UIGradient")
topGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(186, 136, 46)),
	ColorSequenceKeypoint.new(0.55, Color3.fromRGB(132, 90, 24)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(86, 56, 16)),
})
topGrad.Rotation = 90
topGrad.Parent = topBar

local topBottomLine = Instance.new("Frame")
topBottomLine.Size = UDim2.new(1, 0, 0, 3)
topBottomLine.Position = UDim2.new(0, 0, 1, -3)
topBottomLine.BackgroundColor3 = Color3.fromRGB(12, 10, 16)
topBottomLine.BorderSizePixel = 0
topBottomLine.ZIndex = 13
topBottomLine.Parent = topBar

local titleLbl = Instance.new("TextLabel")
titleLbl.Position = UDim2.new(0, 20, 0, 8)
titleLbl.Size = UDim2.new(0, 420, 0, 44)
titleLbl.BackgroundTransparency = 1
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.Font = Enum.Font.Fondamento
titleLbl.TextSize = 23
titleLbl.TextColor3 = Color3.fromRGB(255, 246, 214)
titleLbl.Text = "LA FORJA DEL CAZADOR"
titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
titleLbl.ZIndex = 14
titleLbl.Parent = topBar
addTextStroke(titleLbl, 2.0)

-- Píldoras de saldo visibles arriba a la derecha (Monedas, Plata, Constelaciones del Abismo)
local walletBar = Instance.new("Frame")
walletBar.AnchorPoint = Vector2.new(1, 0.5)
walletBar.Position = UDim2.new(1, -66, 0.5, 0)
walletBar.Size = UDim2.new(0, 360, 0, 34)
walletBar.BackgroundTransparency = 1
walletBar.ZIndex = 14
walletBar.Parent = topBar

local walletLayout = Instance.new("UIListLayout")
walletLayout.FillDirection = Enum.FillDirection.Horizontal
walletLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
walletLayout.VerticalAlignment = Enum.VerticalAlignment.Center
walletLayout.Padding = UDim.new(0, 8)
walletLayout.Parent = walletBar

local function makeCurrencyBadge(order: number, name: string, dotCol: Color3, labelCol: Color3, width: number): TextLabel
	local pill = Instance.new("Frame")
	pill.Name = name
	pill.LayoutOrder = order
	pill.Size = UDim2.new(0, width, 0, 30)
	pill.BackgroundColor3 = Color3.fromRGB(16, 14, 22)
	pill.BackgroundTransparency = 0.10
	pill.BorderSizePixel = 0
	pill.ZIndex = 14
	pill.Parent = walletBar
	Instance.new("UICorner", pill).CornerRadius = UDim.new(1, 0)
	addBorderStroke(pill, dotCol, 1.4)

	local dot = Instance.new("Frame")
	dot.Size = UDim2.new(0, 12, 0, 12)
	dot.Position = UDim2.new(0, 9, 0.5, -6)
	dot.BackgroundColor3 = dotCol
	dot.BorderSizePixel = 0
	dot.ZIndex = 15
	dot.Parent = pill
	Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

	local txt = Instance.new("TextLabel")
	txt.Size = UDim2.new(1, -28, 1, 0)
	txt.Position = UDim2.new(0, 25, 0, 0)
	txt.BackgroundTransparency = 1
	txt.TextXAlignment = Enum.TextXAlignment.Left
	txt.Font = Enum.Font.FredokaOne
	txt.TextSize = 13
	txt.TextColor3 = labelCol
	txt.Text = "0"
	txt.ZIndex = 15
	txt.Parent = pill
	addTextStroke(txt, 1.3)
	return txt
end

local coinsWalletLbl = makeCurrencyBadge(1, "CoinsBadge", Color3.fromRGB(250, 204, 52), Color3.fromRGB(255, 228, 120), 116)
local silverWalletLbl = makeCurrencyBadge(2, "SilverBadge", Color3.fromRGB(206, 222, 240), Color3.fromRGB(232, 242, 255), 104)
local constWalletLbl = makeCurrencyBadge(3, "ConstBadge", Color3.fromRGB(168, 118, 255), Color3.fromRGB(224, 192, 255), 118)

local closeShop: () -> ()

-- Botón rojo X 3D
create3DButton(
	topBar,
	"ShopCloseBtn",
	UDim2.new(0, 40, 0, 40),
	UDim2.new(1, -50, 0.5, -20),
	Color3.fromRGB(232, 56, 62),
	Color3.fromRGB(158, 24, 30),
	Color3.fromRGB(88, 12, 16),
	"X",
	18,
	15,
	function()
		closeShop()
	end
)

-- BARRA DE PESTAÑAS SUPERIORES: COMPRAR | FORJAR / MEJORAR
local tabBar = Instance.new("Frame")
tabBar.Name = "ShopTabs"
tabBar.Position = UDim2.new(0, 16, 0, 72)
tabBar.Size = UDim2.new(1, -32, 0, 38)
tabBar.BackgroundTransparency = 1
tabBar.ZIndex = 12
tabBar.Parent = modal

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 10)
tabLayout.Parent = tabBar

local renderShop: () -> ()

local buyTabBtn = create3DButton(
	tabBar,
	"TabBuy",
	UDim2.new(0, 190, 0, 36),
	UDim2.new(0, 0, 0, 0),
	Color3.fromRGB(238, 178, 48),
	Color3.fromRGB(172, 110, 18),
	Color3.fromRGB(92, 54, 10),
	"COMPRAR",
	15,
	13,
	function()
		activeTab = "Buy"
		selectedKey = ""
		renderShop()
	end
)

local forgeTabBtn = create3DButton(
	tabBar,
	"TabForge",
	UDim2.new(0, 220, 0, 36),
	UDim2.new(0, 0, 0, 0),
	Color3.fromRGB(64, 62, 82),
	Color3.fromRGB(40, 38, 54),
	Color3.fromRGB(22, 20, 30),
	"FORJAR / MEJORAR",
	15,
	13,
	function()
		if shopState.VendorType == "Potions" then return end
		activeTab = "Forge"
		selectedKey = ""
		renderShop()
	end
)

-- CUERPO SPLIT: IZQUIERDA 55% CUADRÍCULA 3D | DERECHA 45% INSPECTOR 3D GIRATORIO
local bodyFrame = Instance.new("Frame")
bodyFrame.Position = UDim2.new(0, 16, 0, 118)
bodyFrame.Size = UDim2.new(1, -32, 1, -134)
bodyFrame.BackgroundTransparency = 1
bodyFrame.ZIndex = 12
bodyFrame.Parent = modal

local leftPane = Instance.new("Frame")
leftPane.Size = UDim2.new(0.55, -8, 1, 0)
leftPane.BackgroundColor3 = Color3.fromRGB(19, 19, 28)
leftPane.BorderSizePixel = 0
leftPane.ZIndex = 12
leftPane.Parent = bodyFrame
Instance.new("UICorner", leftPane).CornerRadius = UDim.new(0, 10)
addBorderStroke(leftPane, Color3.fromRGB(58, 54, 72), 1.6)

local gridScroll = Instance.new("ScrollingFrame")
gridScroll.Size = UDim2.new(1, -12, 1, -12)
gridScroll.Position = UDim2.new(0, 6, 0, 6)
gridScroll.BackgroundTransparency = 1
gridScroll.BorderSizePixel = 0
gridScroll.ScrollBarThickness = 5
gridScroll.ScrollBarImageColor3 = Color3.fromRGB(212, 175, 55)
gridScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
gridScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
gridScroll.ZIndex = 13
gridScroll.Parent = leftPane

local gridLayout = Instance.new("UIGridLayout")
gridLayout.CellSize = UDim2.new(0, 140, 0, 146)
gridLayout.CellPadding = UDim2.new(0, 8, 0, 8)
gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
gridLayout.Parent = gridScroll

-- PANEL DERECHO (45%): ESCENARIO 3D + STATS + COMPARACIÓN FORJA + BOTÓN 3D
local rightPane = Instance.new("Frame")
rightPane.Position = UDim2.new(0.55, 8, 0, 0)
rightPane.Size = UDim2.new(0.45, -8, 1, 0)
rightPane.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
rightPane.BorderSizePixel = 0
rightPane.ZIndex = 12
rightPane.Parent = bodyFrame
Instance.new("UICorner", rightPane).CornerRadius = UDim.new(0, 10)
local rightStroke = addBorderStroke(rightPane, Color3.fromRGB(186, 146, 58), 2.0)

local stageBox = Instance.new("Frame")
stageBox.Position = UDim2.new(0, 10, 0, 10)
stageBox.Size = UDim2.new(1, -20, 0, 152)
stageBox.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
stageBox.BorderSizePixel = 0
stageBox.ClipsDescendants = true
stageBox.ZIndex = 13
stageBox.Parent = rightPane
Instance.new("UICorner", stageBox).CornerRadius = UDim.new(0, 9)
local stageGrad = Instance.new("UIGradient")
stageGrad.Color = ColorSequence.new(Color3.fromRGB(64, 72, 86), Color3.fromRGB(22, 26, 36))
stageGrad.Rotation = 90
stageGrad.Parent = stageBox
local stageStroke = addBorderStroke(stageBox, Color3.fromRGB(156, 163, 175), 1.8)

local inspectorVP = Instance.new("ViewportFrame")
inspectorVP.Size = UDim2.new(1, -8, 1, -8)
inspectorVP.Position = UDim2.new(0, 4, 0, 4)
inspectorVP.BackgroundTransparency = 1
inspectorVP.ZIndex = 14
inspectorVP.Parent = stageBox

local rarityBadge = Instance.new("TextLabel")
rarityBadge.Position = UDim2.new(0, 8, 0, 8)
rarityBadge.Size = UDim2.new(0, 108, 0, 22)
rarityBadge.BackgroundColor3 = Color3.fromRGB(75, 85, 99)
rarityBadge.Font = Enum.Font.FredokaOne
rarityBadge.TextSize = 11
rarityBadge.TextColor3 = Color3.fromRGB(255, 252, 240)
rarityBadge.Text = "COMÚN"
rarityBadge.ZIndex = 16
rarityBadge.Parent = stageBox
Instance.new("UICorner", rarityBadge).CornerRadius = UDim.new(0, 6)
addTextStroke(rarityBadge, 1.3)

local levelBadgeTop = Instance.new("TextLabel")
levelBadgeTop.AnchorPoint = Vector2.new(1, 0)
levelBadgeTop.Position = UDim2.new(1, -8, 0, 8)
levelBadgeTop.Size = UDim2.new(0, 82, 0, 22)
levelBadgeTop.BackgroundColor3 = Color3.fromRGB(16, 14, 24)
levelBadgeTop.BackgroundTransparency = 0.14
levelBadgeTop.Font = Enum.Font.FredokaOne
levelBadgeTop.TextSize = 11
levelBadgeTop.TextColor3 = Color3.fromRGB(255, 224, 112)
levelBadgeTop.Text = "Nvl 1.0"
levelBadgeTop.Visible = false
levelBadgeTop.ZIndex = 16
levelBadgeTop.Parent = stageBox
Instance.new("UICorner", levelBadgeTop).CornerRadius = UDim.new(0, 6)
addBorderStroke(levelBadgeTop, Color3.fromRGB(218, 175, 58), 1.2)

local detailNameLbl = Instance.new("TextLabel")
detailNameLbl.Position = UDim2.new(0, 12, 0, 168)
detailNameLbl.Size = UDim2.new(1, -24, 0, 26)
detailNameLbl.BackgroundTransparency = 1
detailNameLbl.TextXAlignment = Enum.TextXAlignment.Left
detailNameLbl.Font = Enum.Font.Fondamento
detailNameLbl.TextSize = 20
detailNameLbl.TextColor3 = Color3.fromRGB(255, 246, 218)
detailNameLbl.TextTruncate = Enum.TextTruncate.AtEnd
detailNameLbl.Text = ""
detailNameLbl.ZIndex = 14
detailNameLbl.Parent = rightPane
addTextStroke(detailNameLbl, 1.5)

local detailScroll = Instance.new("ScrollingFrame")
detailScroll.Position = UDim2.new(0, 12, 0, 196)
detailScroll.Size = UDim2.new(1, -24, 1, -264)
detailScroll.BackgroundTransparency = 1
detailScroll.BorderSizePixel = 0
detailScroll.ScrollBarThickness = 4
detailScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
detailScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
detailScroll.ZIndex = 13
detailScroll.Parent = rightPane

local detailList = Instance.new("UIListLayout")
detailList.FillDirection = Enum.FillDirection.Vertical
detailList.SortOrder = Enum.SortOrder.LayoutOrder
detailList.Padding = UDim.new(0, 6)
detailList.Parent = detailScroll

-- 3 Barras de stats visuales
type StatBar = { Row: Frame, Title: TextLabel, Val: TextLabel, Fill: Frame, Grad: UIGradient }
local statBars: { StatBar } = {}
for i = 1, 3 do
	local row = Instance.new("Frame")
	row.LayoutOrder = i
	row.Size = UDim2.new(1, -4, 0, 24)
	row.BackgroundTransparency = 1
	row.Visible = false
	row.ZIndex = 14
	row.Parent = detailScroll

	local tLbl = Instance.new("TextLabel")
	tLbl.Size = UDim2.new(0, 88, 1, 0)
	tLbl.BackgroundTransparency = 1
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.Font = Enum.Font.FredokaOne
	tLbl.TextSize = 11
	tLbl.TextColor3 = Color3.fromRGB(224, 218, 206)
	tLbl.ZIndex = 15
	tLbl.Parent = row

	local barBg = Instance.new("Frame")
	barBg.Position = UDim2.new(0, 92, 0.5, -7)
	barBg.Size = UDim2.new(1, -96, 0, 14)
	barBg.BackgroundColor3 = Color3.fromRGB(12, 12, 18)
	barBg.BorderSizePixel = 0
	barBg.ClipsDescendants = true
	barBg.ZIndex = 14
	barBg.Parent = row
	Instance.new("UICorner", barBg).CornerRadius = UDim.new(0, 5)
	addBorderStroke(barBg, Color3.fromRGB(54, 52, 68), 1.2)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(0.5, 0, 1, 0)
	fill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	fill.BorderSizePixel = 0
	fill.ZIndex = 15
	fill.Parent = barBg
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 5)
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Parent = fill

	local vLbl = Instance.new("TextLabel")
	vLbl.Size = UDim2.new(1, -8, 1, 0)
	vLbl.BackgroundTransparency = 1
	vLbl.TextXAlignment = Enum.TextXAlignment.Right
	vLbl.Font = Enum.Font.FredokaOne
	vLbl.TextSize = 11
	vLbl.TextColor3 = Color3.fromRGB(255, 252, 244)
	vLbl.ZIndex = 16
	vLbl.Parent = barBg
	addTextStroke(vLbl, 1.3)

	table.insert(statBars, { Row = row, Title = tLbl, Val = vLbl, Fill = fill, Grad = g })
end

local descLbl = Instance.new("TextLabel")
descLbl.LayoutOrder = 4
descLbl.Size = UDim2.new(1, -4, 0, 0)
descLbl.AutomaticSize = Enum.AutomaticSize.Y
descLbl.BackgroundColor3 = Color3.fromRGB(15, 15, 22)
descLbl.BorderSizePixel = 0
descLbl.TextXAlignment = Enum.TextXAlignment.Left
descLbl.TextYAlignment = Enum.TextYAlignment.Top
descLbl.TextWrapped = true
descLbl.Font = Enum.Font.GothamMedium
descLbl.TextSize = 12
descLbl.TextColor3 = Color3.fromRGB(216, 212, 206)
descLbl.Text = ""
descLbl.ZIndex = 14
descLbl.Parent = detailScroll
Instance.new("UICorner", descLbl).CornerRadius = UDim.new(0, 7)
local dPad = Instance.new("UIPadding")
dPad.PaddingTop = UDim.new(0, 6)
dPad.PaddingBottom = UDim.new(0, 6)
dPad.PaddingLeft = UDim.new(0, 8)
dPad.PaddingRight = UDim.new(0, 8)
dPad.Parent = descLbl

-- Bloque de comparación verde + costo exacto (solo visible en pestaña FORJAR o en compras con costo de materiales)
local infoCard = Instance.new("Frame")
infoCard.LayoutOrder = 5
infoCard.Size = UDim2.new(1, -4, 0, 0)
infoCard.AutomaticSize = Enum.AutomaticSize.Y
infoCard.BackgroundColor3 = Color3.fromRGB(22, 20, 32)
infoCard.BorderSizePixel = 0
infoCard.Visible = false
infoCard.ZIndex = 14
infoCard.Parent = detailScroll
Instance.new("UICorner", infoCard).CornerRadius = UDim.new(0, 8)
local infoCardStroke = addBorderStroke(infoCard, Color3.fromRGB(218, 170, 52), 1.5)

local icPad = Instance.new("UIPadding")
icPad.PaddingTop = UDim.new(0, 6)
icPad.PaddingBottom = UDim.new(0, 6)
icPad.PaddingLeft = UDim.new(0, 8)
icPad.PaddingRight = UDim.new(0, 8)
icPad.Parent = infoCard

local icLayout = Instance.new("UIListLayout")
icLayout.FillDirection = Enum.FillDirection.Vertical
icLayout.Padding = UDim.new(0, 4)
icLayout.Parent = infoCard

local infoHeadline = Instance.new("TextLabel")
infoHeadline.LayoutOrder = 1
infoHeadline.Size = UDim2.new(1, 0, 0, 18)
infoHeadline.BackgroundTransparency = 1
infoHeadline.TextXAlignment = Enum.TextXAlignment.Left
infoHeadline.Font = Enum.Font.FredokaOne
infoHeadline.TextSize = 13
infoHeadline.TextColor3 = Color3.fromRGB(255, 224, 108)
infoHeadline.Text = ""
infoHeadline.ZIndex = 15
infoHeadline.Parent = infoCard
addTextStroke(infoHeadline, 1.3)

local infoCompareLbl = Instance.new("TextLabel")
infoCompareLbl.LayoutOrder = 2
infoCompareLbl.Size = UDim2.new(1, 0, 0, 0)
infoCompareLbl.AutomaticSize = Enum.AutomaticSize.Y
infoCompareLbl.BackgroundTransparency = 1
infoCompareLbl.TextXAlignment = Enum.TextXAlignment.Left
infoCompareLbl.TextWrapped = true
infoCompareLbl.Font = Enum.Font.GothamBold
infoCompareLbl.TextSize = 12
infoCompareLbl.TextColor3 = Color3.fromRGB(110, 242, 154)
infoCompareLbl.Text = ""
infoCompareLbl.ZIndex = 15
infoCompareLbl.Parent = infoCard

local infoCostLbl = Instance.new("TextLabel")
infoCostLbl.LayoutOrder = 3
infoCostLbl.Size = UDim2.new(1, 0, 0, 0)
infoCostLbl.AutomaticSize = Enum.AutomaticSize.Y
infoCostLbl.BackgroundTransparency = 1
infoCostLbl.TextXAlignment = Enum.TextXAlignment.Left
infoCostLbl.TextWrapped = true
infoCostLbl.Font = Enum.Font.GothamMedium
infoCostLbl.TextSize = 11
infoCostLbl.TextColor3 = Color3.fromRGB(242, 232, 210)
infoCostLbl.Text = ""
infoCostLbl.ZIndex = 15
infoCostLbl.Parent = infoCard

local statusMsgLbl = Instance.new("TextLabel")
statusMsgLbl.LayoutOrder = 4
statusMsgLbl.Size = UDim2.new(1, 0, 0, 16)
statusMsgLbl.BackgroundTransparency = 1
statusMsgLbl.TextXAlignment = Enum.TextXAlignment.Left
statusMsgLbl.Font = Enum.Font.GothamBold
statusMsgLbl.TextSize = 11
statusMsgLbl.TextColor3 = Color3.fromRGB(110, 242, 154)
statusMsgLbl.Text = ""
statusMsgLbl.Visible = false
statusMsgLbl.ZIndex = 15
statusMsgLbl.Parent = infoCard

-- Botón grande táctil inferior con relieve 3D + Botón VENDER (cuando es equipo poseído)
local currentPrimaryAction: (() -> ())? = nil
local currentSellAction: (() -> ())? = nil

local primaryBtn = create3DButton(
	rightPane,
	"ShopPrimaryActionBtn",
	UDim2.new(1, -24, 0, 44),
	UDim2.new(0, 12, 1, -54),
	Color3.fromRGB(246, 184, 48),
	Color3.fromRGB(184, 118, 18),
	Color3.fromRGB(98, 56, 10),
	"COMPRAR",
	16,
	16,
	function()
		if currentPrimaryAction then
			currentPrimaryAction()
		end
	end
)

local sellBtn = create3DButton(
	rightPane,
	"ShopSellActionBtn",
	UDim2.new(0.38, -16, 0, 44),
	UDim2.new(0.62, 4, 1, -54),
	Color3.fromRGB(178, 36, 44),
	Color3.fromRGB(118, 20, 26),
	Color3.fromRGB(64, 10, 14),
	"VENDER",
	13,
	16,
	function()
		if currentSellAction then
			currentSellAction()
		end
	end
)
sellBtn.Wrap.Visible = false

local CLIENT_ARMOR_PRICES: { [string]: number } = {
	PeregrinoParamo = 0,
	Armor_01_RondadorQuito = 800,
	Armor_02_GuerreroCaranqui = 1000,
	Armor_03_TercioReal = 2200,
	Armor_04_ChamanYachak = 2900,
	Armor_05_InquisidorVoto = 5200,
	Armor_06_CaciqueAbismo = 6500,
	Armor_07_IntiReySol = 10500,
	Armor_08_ConquistadorReal = 12200,
	Armor_09_SincretismoDemoniaco = 14000,
}

-- Modal de confirmación de venta (DisplayOrder = 16, siempre encima de la tienda)
local confirmGui = Instance.new("ScreenGui")
confirmGui.Name = "VendorSellConfirmGui"
confirmGui.ResetOnSpawn = false
confirmGui.IgnoreGuiInset = true
confirmGui.DisplayOrder = 16
confirmGui.Enabled = false
confirmGui.Parent = playerGui

local confirmBackdrop = Instance.new("TextButton")
confirmBackdrop.Size = UDim2.new(1, 0, 1, 0)
confirmBackdrop.BackgroundColor3 = Color3.fromRGB(4, 4, 8)
confirmBackdrop.BackgroundTransparency = 0.35
confirmBackdrop.Text = ""
confirmBackdrop.AutoButtonColor = false
confirmBackdrop.Parent = confirmGui

local confirmBox = Instance.new("Frame")
confirmBox.AnchorPoint = Vector2.new(0.5, 0.5)
confirmBox.Position = UDim2.new(0.5, 0, 0.5, 0)
confirmBox.Size = UDim2.new(0, 430, 0, 210)
confirmBox.BackgroundColor3 = Color3.fromRGB(18, 16, 24)
confirmBox.BorderSizePixel = 0
confirmBox.Parent = confirmBackdrop
Instance.new("UICorner", confirmBox).CornerRadius = UDim.new(0, 12)
addBorderStroke(confirmBox, Color3.fromRGB(214, 168, 56), 2.2)

local confirmTitle = Instance.new("TextLabel")
confirmTitle.Size = UDim2.new(1, -24, 0, 34)
confirmTitle.Position = UDim2.new(0, 12, 0, 12)
confirmTitle.BackgroundTransparency = 1
confirmTitle.Font = Enum.Font.Fondamento
confirmTitle.TextSize = 22
confirmTitle.TextColor3 = Color3.fromRGB(255, 224, 120)
confirmTitle.Text = "CONFIRMAR VENTA DE EQUIPO"
confirmTitle.Parent = confirmBox

local confirmBody = Instance.new("TextLabel")
confirmBody.Size = UDim2.new(1, -32, 0, 76)
confirmBody.Position = UDim2.new(0, 16, 0, 52)
confirmBody.BackgroundTransparency = 1
confirmBody.Font = Enum.Font.GothamMedium
confirmBody.TextSize = 14
confirmBody.TextColor3 = Color3.fromRGB(240, 234, 222)
confirmBody.TextWrapped = true
confirmBody.Text = ""
confirmBody.Parent = confirmBox

local pendingSellPayload: { ItemId: string, Category: "Weapon" | "Armor" }? = nil
local sellInFlight = false

local confirmYesBtn = create3DButton(
	confirmBox,
	"ConfirmSellYesBtn",
	UDim2.new(0.5, -18, 0, 42),
	UDim2.new(0, 14, 1, -56),
	Color3.fromRGB(185, 34, 42),
	Color3.fromRGB(122, 18, 24),
	Color3.fromRGB(64, 8, 12),
	"CONFIRMAR VENTA",
	13,
	20,
	function()
		if sellInFlight or not pendingSellPayload then
			return
		end
		sellInFlight = true
		local payload = pendingSellPayload
		confirmGui.Enabled = false
		pendingSellPayload = nil

		local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
		local sellFn = remotesFolder and remotesFolder:FindFirstChild("SellEquipment")
		local ok, res = pcall(function()
			if sellFn and sellFn:IsA("RemoteFunction") then
				return sellFn:InvokeServer(payload.ItemId, payload.Category)
			end
			return { Success = false, Message = "Servicio de venta no disponible." }
		end)
		sellInFlight = false

		if ok and type(res) == "table" then
			showToast(tostring(res.Message or ""), res.Success == true, false)
			if type(res.Coins) == "number" then shopState.Coins = res.Coins end
			if type(res.Silver) == "number" then shopState.Silver = res.Silver end
			if type(res.Constellations) == "number" then shopState.Constellations = res.Constellations end
			if type(res.OwnedWeapons) == "table" then shopState.OwnedWeapons = res.OwnedWeapons end
			if type(res.OwnedArmors) == "table" then shopState.OwnedArmors = res.OwnedArmors end
			if type(res.WeaponLevels) == "table" then shopState.WeaponLevels = res.WeaponLevels end
			if type(res.ArmorLevels) == "table" then shopState.ArmorLevels = res.ArmorLevels end
			-- Actualizar flags Owned en shopState.Items
			if res.Success then
				for _, it in ipairs(shopState.Items) do
					if (payload.Category == "Weapon" and it.WeaponId == payload.ItemId)
						or (payload.Category == "Armor" and it.ArmorId == payload.ItemId) then
						it.Owned = false
						it.Equipped = false
					end
				end
				selectedKey = ""
			end
			renderShop()
		else
			showToast("No se pudo completar la venta.", false, false)
		end
	end
)

local confirmCancelBtn = create3DButton(
	confirmBox,
	"ConfirmSellCancelBtn",
	UDim2.new(0.5, -18, 0, 42),
	UDim2.new(0.5, 4, 1, -56),
	Color3.fromRGB(78, 76, 94),
	Color3.fromRGB(50, 48, 62),
	Color3.fromRGB(26, 24, 34),
	"CANCELAR",
	13,
	20,
	function()
		confirmGui.Enabled = false
		pendingSellPayload = nil
	end
)

local function openSellConfirmModal(itemId: string, category: "Weapon" | "Armor", displayName: string, lvlLabel: string, refundCoins: number, refundSilver: number)
	pendingSellPayload = { ItemId = itemId, Category = category }
	confirmBody.Text = string.format(
		"¿Vender %s (Nvl %s)?\nRecibirás: +%s Monedas y +%s Plata.\n(Las Constelaciones del Abismo no se reembolsan)",
		displayName, lvlLabel, formatNumber(refundCoins), formatNumber(refundSilver)
	)
	confirmGui.Enabled = true
end

local function configureSellButton(show: boolean, itemId: string?, category: ("Weapon" | "Armor")?, displayName: string?, basePrice: number?, tier: number?, sub: number?, rarity: string?, isEquipped: boolean?)
	if not show or not itemId or not category then
		sellBtn.Wrap.Visible = false
		currentSellAction = nil
		primaryBtn.Wrap.Size = UDim2.new(1, -24, 0, 44)
		return
	end
	primaryBtn.Wrap.Size = UDim2.new(0.62, -16, 0, 44)
	sellBtn.Wrap.Visible = true

	if itemId == "EstoqueColonial" or itemId == "PeregrinoParamo" then
		currentSellAction = nil
		sellBtn.SetTheme(Color3.fromRGB(64, 62, 74), Color3.fromRGB(44, 42, 52), Color3.fromRGB(24, 22, 30), "INICIAL", false)
		return
	end
	if isEquipped then
		currentSellAction = nil
		sellBtn.SetTheme(Color3.fromRGB(64, 62, 74), Color3.fromRGB(44, 42, 52), Color3.fromRGB(24, 22, 30), "EQUIPADO", false)
		return
	end

	local refund = CombatBalanceConfig.ComputeSellRefund(basePrice or 0, tier or 1, sub or 0, rarity)
	local lvlLabel = CombatBalanceConfig.FormatEquipmentLevel(tier or 1, sub or 0)
	local sellTxt = string.format("VENDER (+%s M)", formatNumber(refund.Coins))
	currentSellAction = function()
		openSellConfirmModal(itemId, category, displayName or itemId, lvlLabel, refund.Coins, refund.Silver)
	end
	sellBtn.SetTheme(Color3.fromRGB(178, 36, 44), Color3.fromRGB(118, 20, 26), Color3.fromRGB(64, 10, 14), sellTxt, true)
end

-- Toast flotante superior (incluye estilo dorado especial para Llave de la Basílica)
local toast = Instance.new("TextLabel")
toast.Name = "VendorToast"
toast.AnchorPoint = Vector2.new(0.5, 0)
toast.Size = UDim2.new(0, 480, 0, 38)
toast.Position = UDim2.new(0.5, 0, 0, 22)
toast.BackgroundColor3 = Color3.fromRGB(20, 18, 26)
toast.BackgroundTransparency = 1
toast.Font = Enum.Font.FredokaOne
toast.TextSize = 15
toast.TextColor3 = Color3.fromRGB(255, 235, 165)
toast.TextTransparency = 1
toast.Text = ""
toast.ZIndex = 30
toast.Parent = gui
Instance.new("UICorner", toast).CornerRadius = UDim.new(0, 9)
local toastStroke = addBorderStroke(toast, Color3.fromRGB(232, 188, 66), 1.6)
toastStroke.Transparency = 1

local toastToken = 0
local function showToast(msg: string, success: boolean, isGolden: boolean?)
	toastToken += 1
	local myToken = toastToken
	toast.Text = msg
	if isGolden then
		toast.BackgroundColor3 = Color3.fromRGB(48, 34, 12)
		toast.TextColor3 = Color3.fromRGB(255, 228, 92)
		toastStroke.Color = Color3.fromRGB(255, 214, 72)
	elseif success then
		toast.BackgroundColor3 = Color3.fromRGB(18, 22, 26)
		toast.TextColor3 = Color3.fromRGB(255, 234, 148)
		toastStroke.Color = Color3.fromRGB(218, 175, 58)
	else
		toast.BackgroundColor3 = Color3.fromRGB(36, 16, 18)
		toast.TextColor3 = Color3.fromRGB(255, 120, 120)
		toastStroke.Color = Color3.fromRGB(220, 62, 62)
	end
	toast.BackgroundTransparency = 0.12
	toast.TextTransparency = 0
	toastStroke.Transparency = 0
	task.delay(if isGolden then 3.8 else 2.5, function()
		if toastToken ~= myToken then return end
		TweenService:Create(toast, TweenInfo.new(0.45), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
		TweenService:Create(toastStroke, TweenInfo.new(0.45), { Transparency = 1 }):Play()
	end)
end

-- Rotación 3D eficiente solo mientras la tienda está abierta
RunService.RenderStepped:Connect(function(dt: number)
	if not modal.Visible or not inspectorModel or not inspectorModel.Parent then
		return
	end
	spinAngle += dt * 0.85
	inspectorModel:PivotTo(CFrame.Angles(0, spinAngle, 0) * inspectorBaseCF)
end)

local function setStatBar(index: number, visible: boolean, label: string, ratio: number, valueText: string, topCol: Color3, botCol: Color3)
	local sb = statBars[index]
	if not sb then return end
	sb.Row.Visible = visible
	if not visible then return end
	sb.Title.Text = label
	sb.Val.Text = valueText
	sb.Grad.Color = ColorSequence.new(topCol, botCol)
	TweenService:Create(sb.Fill, TweenInfo.new(0.20, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.new(math.clamp(ratio, 0.06, 1), 0, 1, 0),
	}):Play()
end

local function resolveRarityKey(rarityStr: string?, isRobux: boolean?): RarityKey
	if isRobux then return "Celestial" end
	if rarityStr == "Legendary" then return "Legendary"
	elseif rarityStr == "Epic" then return "Epic"
	elseif rarityStr == "Rare" then return "Rare"
	elseif rarityStr == "Celestial" then return "Celestial"
	end
	return "Common"
end

local function updateWalletUI()
	coinsWalletLbl.Text = formatNumber(shopState.Coins)
	silverWalletLbl.Text = "Plata: " .. formatNumber(shopState.Silver)
	constWalletLbl.Text = "Const.: " .. formatNumber(shopState.Constellations)
end

-- ============================================================================
-- INSPECTOR DERECHO (MODO COMPRAR Y MODO FORJAR / MEJORAR 1.0 -> 5.0)
-- ============================================================================
local cardStrokesByKey: { [string]: { Stroke: UIStroke, BaseCol: Color3 } } = {}

local function highlightSelectedCard()
	for k, info in pairs(cardStrokesByKey) do
		if k == selectedKey then
			info.Stroke.Color = Color3.fromRGB(255, 224, 92)
			info.Stroke.Thickness = 3.2
		else
			info.Stroke.Color = info.BaseCol
			info.Stroke.Thickness = 2.0
		end
	end
end

local function performForgeUpgrade(itemId: string, category: "Weapon" | "Armor")
	if forgeInFlight then
		return
	end
	forgeInFlight = true
	statusMsgLbl.Visible = true
	statusMsgLbl.Text = "Forjando..."
	statusMsgLbl.TextColor3 = Color3.fromRGB(255, 224, 112)

	local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
	local upgradeFn = remotesFolder and (remotesFolder:FindFirstChild("UpgradeWeapon") or remotesFolder:FindFirstChild("UpgradeEquipment"))

	local ok, res = pcall(function()
		if upgradeFn and upgradeFn:IsA("RemoteFunction") then
			return upgradeFn:InvokeServer(itemId, category)
		end
		return { Success = false, Message = "Servicio de forja no disponible." }
	end)

	-- SIEMPRE liberar inmediatamente para permitir mejoras consecutivas sin bloquearse jamás
	forgeInFlight = false

	if ok and type(res) == "table" then
		statusMsgLbl.Visible = true
		statusMsgLbl.Text = tostring(res.Message or "")
		statusMsgLbl.TextColor3 = if res.Success then Color3.fromRGB(110, 242, 154) else Color3.fromRGB(255, 116, 116)
		showToast(tostring(res.Message or ""), res.Success == true, res.Success == true and string.find(tostring(res.Message or ""), "ASCEND", 1, true) ~= nil)

		if type(res.Coins) == "number" then shopState.Coins = res.Coins end
		if type(res.Silver) == "number" then shopState.Silver = res.Silver end
		if type(res.Constellations) == "number" then shopState.Constellations = res.Constellations end
		if type(res.WeaponLevels) == "table" then shopState.WeaponLevels = res.WeaponLevels end
		if type(res.ArmorLevels) == "table" then shopState.ArmorLevels = res.ArmorLevels end
		if res.Success and res.NewTier and res.NewSub then
			if category == "Armor" then
				shopState.ArmorLevels[itemId] = { Tier = res.NewTier, Sub = res.NewSub }
			else
				shopState.WeaponLevels[itemId] = { Tier = res.NewTier, Sub = res.NewSub }
			end
		end
		renderShop()
	else
		statusMsgLbl.Visible = true
		statusMsgLbl.Text = "No se pudo completar la forja. Intenta de nuevo."
		statusMsgLbl.TextColor3 = Color3.fromRGB(255, 116, 116)
	end
end

local function inspectForgeEntry(itemId: string, category: "Weapon" | "Armor")
	selectedKey = itemId
	local theme = RARITY_THEMES.Common
	local previewModel: Model? = nil
	local tiltDiagonal = false

	if category == "Weapon" then
		local wDef = WeaponConfig.Get(itemId)
		local wl = CombatBalanceConfig.NormalizeWeaponLevel(shopState.WeaponLevels[itemId])
		local eff = CombatBalanceConfig.ComputeEffectiveWeaponStats(wDef, wl.Tier, wl.Sub)
		local upg = CombatBalanceConfig.GetNextWeaponUpgrade(wl.Tier, wl.Sub, wDef.Rarity)

		theme = RARITY_THEMES[resolveRarityKey(wDef.Rarity, wDef.IsRobux)]
		detailNameLbl.Text = wDef.DisplayName
		levelBadgeTop.Visible = true
		levelBadgeTop.Text = if eff.IsMax then "★ MAESTRÍA 5.0" else ("Nvl " .. eff.LevelLabel)
		descLbl.Text = wDef.Description .. "  •  " .. wDef.SubstatSummary

		setStatBar(1, true, "DAÑO", eff.Damage / 110, tostring(eff.Damage), Color3.fromRGB(239, 68, 68), Color3.fromRGB(165, 28, 28))
		setStatBar(2, true, "CRÍTICO", (eff.CritChance * 100) / 35, string.format("%.1f%%", eff.CritChance * 100), Color3.fromRGB(245, 185, 38), Color3.fromRGB(168, 102, 14))
		setStatBar(3, true, "VELOCIDAD", eff.AttackSpeed / 1.7, string.format("%.3fx", eff.AttackSpeed), Color3.fromRGB(56, 189, 248), Color3.fromRGB(29, 78, 216))

		infoCard.Visible = true
		if not upg then
			infoCardStroke.Color = Color3.fromRGB(255, 215, 68)
			infoHeadline.Text = "★ MAESTRÍA 5.0 — +5% DAÑO FINAL + BRILLO DORADO"
			infoHeadline.TextColor3 = Color3.fromRGB(255, 224, 98)
			infoCompareLbl.Text = string.format("Daño Final: %d  |  Crít: %.1f%%  |  Mult: %.2fx", eff.Damage, eff.CritChance * 100, eff.CritMultiplier)
			infoCostLbl.Text = "Esta arma alcanzó la Maestría 5.0 (máximo)."
			currentPrimaryAction = nil
			primaryBtn.SetTheme(Color3.fromRGB(185, 142, 38), Color3.fromRGB(122, 88, 18), Color3.fromRGB(68, 48, 10), "★ MAESTRÍA 5.0", false)
		else
			local nextEff = CombatBalanceConfig.ComputeEffectiveWeaponStats(wDef, upg.NextTier, upg.NextSub)
			local canAfford = (shopState.Silver >= upg.Silver) and (shopState.Constellations >= upg.Constellations) and (shopState.Coins >= upg.Coins)
			infoCardStroke.Color = if upg.IsAscension then Color3.fromRGB(192, 132, 252) else Color3.fromRGB(218, 170, 52)
			infoHeadline.Text = if upg.IsAscension
				then string.format("ASCENSIÓN %d: Nvl %s → Nvl %s", upg.AscensionNumber, eff.LevelLabel, upg.NextLabel)
				else string.format("MEJORA DE FORJA: Nvl %s → Nvl %s", eff.LevelLabel, upg.NextLabel)
			infoHeadline.TextColor3 = if upg.IsAscension then Color3.fromRGB(224, 178, 255) else Color3.fromRGB(255, 224, 112)

			infoCompareLbl.Text = string.format(
				"Daño: %d → %d  |  Crít: %.1f%% → %.1f%%  |  Vel: %.2f → %.3f",
				eff.Damage, nextEff.Damage,
				eff.CritChance * 100, nextEff.CritChance * 100,
				eff.AttackSpeed, nextEff.AttackSpeed
			)

			local costParts: { string } = {
				string.format("Plata: %d/%d", shopState.Silver, upg.Silver),
				string.format("Monedas: %s/%s", formatNumber(shopState.Coins), formatNumber(upg.Coins)),
			}
			if upg.Constellations > 0 then
				table.insert(costParts, 1, string.format("Constelaciones del Abismo: %d/%d", shopState.Constellations, upg.Constellations))
			end
			infoCostLbl.Text = "Costo: " .. table.concat(costParts, "  •  ")
			infoCostLbl.TextColor3 = if canAfford then Color3.fromRGB(165, 246, 185) else Color3.fromRGB(255, 162, 152)

			local btnTxt = if upg.IsAscension then ("ASCENDER → " .. upg.NextLabel) else ("FORJAR → " .. upg.NextLabel)
			currentPrimaryAction = function()
				performForgeUpgrade(itemId, "Weapon")
			end
			if canAfford then
				if upg.IsAscension then
					primaryBtn.SetTheme(Color3.fromRGB(168, 72, 245), Color3.fromRGB(108, 36, 178), Color3.fromRGB(58, 18, 98), btnTxt, true)
				else
					primaryBtn.SetTheme(Color3.fromRGB(246, 184, 48), Color3.fromRGB(184, 118, 18), Color3.fromRGB(98, 56, 10), btnTxt, true)
				end
			else
				primaryBtn.SetTheme(Color3.fromRGB(82, 78, 96), Color3.fromRGB(54, 52, 66), Color3.fromRGB(28, 26, 38), btnTxt, true)
			end
		end

		configureSellButton(true, itemId, "Weapon", wDef.DisplayName, wDef.Price, wl.Tier, wl.Sub, wDef.Rarity, shopState.EquippedWeapon == itemId)
		previewModel = cloneRealWeaponModel(itemId)
		tiltDiagonal = true
	else
		local aMeta = ARMOR_META[itemId] or ARMOR_META.PeregrinoParamo
		local al = CombatBalanceConfig.NormalizeEquipmentLevel(shopState.ArmorLevels[itemId])
		local effA = CombatBalanceConfig.ComputeEffectiveArmorStats(aMeta, al.Tier, al.Sub)
		local upg = CombatBalanceConfig.GetNextEquipmentUpgrade(al.Tier, al.Sub, aMeta.Rarity)

		theme = RARITY_THEMES[aMeta.Rarity]
		detailNameLbl.Text = aMeta.Name
		levelBadgeTop.Visible = true
		levelBadgeTop.Text = if effA.IsMax then "★ MAESTRÍA 5.0" else ("Nvl " .. effA.LevelLabel)
		descLbl.Text = aMeta.Description

		setStatBar(1, true, "VIDA EXTRA", math.max(0.08, effA.MaxHPBonus / 340), "+" .. tostring(effA.MaxHPBonus) .. " HP", Color3.fromRGB(239, 68, 68), Color3.fromRGB(165, 28, 28))
		setStatBar(2, true, "DEFENSA", math.max(0.08, (effA.DefenseBonus * 100) / 36), string.format("+%.1f%%", effA.DefenseBonus * 100), Color3.fromRGB(59, 130, 246), Color3.fromRGB(30, 64, 175))
		local stam = aMeta.BonusStamina or 0
		if stam > 0 then
			setStatBar(3, true, "ESTAMINA", math.clamp(stam / 45, 0.15, 1), "+" .. tostring(stam), Color3.fromRGB(34, 197, 94), Color3.fromRGB(21, 128, 61))
		else
			setStatBar(3, false, "", 0, "", Color3.new(), Color3.new())
		end
		if aMeta.PassivesText then
			descLbl.Text = aMeta.Description .. "  •  " .. aMeta.PassivesText
		end

		infoCard.Visible = true
		if not upg then
			infoCardStroke.Color = Color3.fromRGB(255, 215, 68)
			infoHeadline.Text = "★ MAESTRÍA 5.0 — +3% REDUCCIÓN DE DAÑO EXTRA"
			infoHeadline.TextColor3 = Color3.fromRGB(255, 224, 98)
			infoCompareLbl.Text = string.format("Vida Extra: +%d HP  |  Defensa: +%.1f%%", effA.MaxHPBonus, effA.DefenseBonus * 100)
			infoCostLbl.Text = "Esta armadura alcanzó la Maestría 5.0 (máximo)."
			currentPrimaryAction = nil
			primaryBtn.SetTheme(Color3.fromRGB(185, 142, 38), Color3.fromRGB(122, 88, 18), Color3.fromRGB(68, 48, 10), "★ MAESTRÍA 5.0", false)
		else
			local nextEff = CombatBalanceConfig.ComputeEffectiveArmorStats(aMeta, upg.NextTier, upg.NextSub)
			local canAfford = (shopState.Silver >= upg.Silver) and (shopState.Constellations >= upg.Constellations) and (shopState.Coins >= upg.Coins)
			infoCardStroke.Color = if upg.IsAscension then Color3.fromRGB(192, 132, 252) else Color3.fromRGB(218, 170, 52)
			infoHeadline.Text = if upg.IsAscension
				then string.format("ASCENSIÓN %d: Nvl %s → Nvl %s", upg.AscensionNumber, effA.LevelLabel, upg.NextLabel)
				else string.format("MEJORA DE ARMADURA: Nvl %s → Nvl %s", effA.LevelLabel, upg.NextLabel)
			infoHeadline.TextColor3 = if upg.IsAscension then Color3.fromRGB(224, 178, 255) else Color3.fromRGB(255, 224, 112)

			infoCompareLbl.Text = string.format(
				"Vida: +%d → +%d HP  |  Defensa: +%.1f%% → +%.1f%%",
				effA.MaxHPBonus, nextEff.MaxHPBonus,
				effA.DefenseBonus * 100, nextEff.DefenseBonus * 100
			)

			local costParts: { string } = {
				string.format("Plata: %d/%d", shopState.Silver, upg.Silver),
				string.format("Monedas: %s/%s", formatNumber(shopState.Coins), formatNumber(upg.Coins)),
			}
			if upg.Constellations > 0 then
				table.insert(costParts, 1, string.format("Constelaciones del Abismo: %d/%d", shopState.Constellations, upg.Constellations))
			end
			infoCostLbl.Text = "Costo: " .. table.concat(costParts, "  •  ")
			infoCostLbl.TextColor3 = if canAfford then Color3.fromRGB(165, 246, 185) else Color3.fromRGB(255, 162, 152)

			local btnTxt = if upg.IsAscension then ("ASCENDER → " .. upg.NextLabel) else ("FORJAR → " .. upg.NextLabel)
			currentPrimaryAction = function()
				performForgeUpgrade(itemId, "Armor")
			end
			if canAfford then
				if upg.IsAscension then
					primaryBtn.SetTheme(Color3.fromRGB(168, 72, 245), Color3.fromRGB(108, 36, 178), Color3.fromRGB(58, 18, 98), btnTxt, true)
				else
					primaryBtn.SetTheme(Color3.fromRGB(246, 184, 48), Color3.fromRGB(184, 118, 18), Color3.fromRGB(98, 56, 10), btnTxt, true)
				end
			else
				primaryBtn.SetTheme(Color3.fromRGB(82, 78, 96), Color3.fromRGB(54, 52, 66), Color3.fromRGB(28, 26, 38), btnTxt, true)
			end
		end

		configureSellButton(true, itemId, "Armor", aMeta.Name, CLIENT_ARMOR_PRICES[itemId] or 0, al.Tier, al.Sub, aMeta.Rarity, shopState.EquippedArmor == itemId)
		previewModel = buildArmor3D(aMeta)
	end

	rarityBadge.BackgroundColor3 = theme.Top
	rarityBadge.Text = theme.Label
	stageGrad.Color = ColorSequence.new(theme.Top, theme.Bottom)
	stageStroke.Color = theme.Border
	rightStroke.Color = theme.Border

	inspectorModel = nil
	spinAngle = 0
	if previewModel then
		local mounted = mountModelInViewport(inspectorVP, previewModel, theme.Light, tiltDiagonal)
		inspectorModel = mounted
		inspectorBaseCF = mounted:GetPivot()
	end
end

local function inspectBuyEntry(item: ItemPayload)
	selectedKey = item.Id
	local theme = RARITY_THEMES[resolveRarityKey(item.Rarity, item.IsRobux)]
	local previewModel: Model? = nil
	local tiltDiagonal = false
	levelBadgeTop.Visible = false
	statusMsgLbl.Visible = false

	detailNameLbl.Text = item.Name
	descLbl.Text = item.Description .. (if item.Substats and item.Substats ~= "" then ("  •  " .. item.Substats) else "")

	if item.WeaponId then
		local wDef = WeaponConfig.Get(item.WeaponId)
		local wl = CombatBalanceConfig.NormalizeWeaponLevel(shopState.WeaponLevels[item.WeaponId])
		local eff = CombatBalanceConfig.ComputeEffectiveWeaponStats(wDef, wl.Tier, wl.Sub)
		if item.Owned then
			levelBadgeTop.Visible = true
			levelBadgeTop.Text = if eff.IsMax then "MÁX 5.0" else ("Nvl " .. eff.LevelLabel)
		end
		setStatBar(1, true, "DAÑO", eff.Damage / 110, tostring(eff.Damage), Color3.fromRGB(239, 68, 68), Color3.fromRGB(165, 28, 28))
		setStatBar(2, true, "CRÍTICO", (eff.CritChance * 100) / 35, string.format("%.1f%%", eff.CritChance * 100), Color3.fromRGB(245, 185, 38), Color3.fromRGB(168, 102, 14))
		setStatBar(3, true, "VELOCIDAD", eff.AttackSpeed / 1.7, string.format("%.2fx", eff.AttackSpeed), Color3.fromRGB(56, 189, 248), Color3.fromRGB(29, 78, 216))
		previewModel = cloneRealWeaponModel(item.WeaponId)
		tiltDiagonal = true
	elseif item.ArmorId then
		local aMeta = ARMOR_META[item.ArmorId] or ARMOR_META.PeregrinoParamo
		local al = CombatBalanceConfig.NormalizeEquipmentLevel(shopState.ArmorLevels[item.ArmorId])
		local effA = CombatBalanceConfig.ComputeEffectiveArmorStats(aMeta, al.Tier, al.Sub)
		if item.Owned then
			levelBadgeTop.Visible = true
			levelBadgeTop.Text = if effA.IsMax then "MÁX 5.0" else ("Nvl " .. effA.LevelLabel)
		end
		setStatBar(1, true, "VIDA EXTRA", math.max(0.08, effA.MaxHPBonus / 340), "+" .. tostring(effA.MaxHPBonus) .. " HP", Color3.fromRGB(239, 68, 68), Color3.fromRGB(165, 28, 28))
		setStatBar(2, true, "DEFENSA", math.max(0.08, (effA.DefenseBonus * 100) / 36), string.format("+%.1f%%", effA.DefenseBonus * 100), Color3.fromRGB(59, 130, 246), Color3.fromRGB(30, 64, 175))
		local stam = aMeta.BonusStamina or 0
		if stam > 0 then
			setStatBar(3, true, "ESTAMINA", math.clamp(stam / 45, 0.15, 1), "+" .. tostring(stam), Color3.fromRGB(34, 197, 94), Color3.fromRGB(21, 128, 61))
		else
			setStatBar(3, false, "", 0, "", Color3.new(), Color3.new())
		end
		if aMeta.PassivesText then
			descLbl.Text = aMeta.Description .. "  •  " .. aMeta.PassivesText
		end
		configureSellButton(true, itemId, "Armor", aMeta.Name, CLIENT_ARMOR_PRICES[itemId] or 0, al.Tier, al.Sub, aMeta.Rarity, shopState.EquippedArmor == itemId)
		previewModel = buildArmor3D(aMeta)
	elseif item.Id == "minor_heal" or item.Id == "andean_fury" then
		local col = if item.Id == "minor_heal" then Color3.fromRGB(235, 42, 56) else Color3.fromRGB(245, 142, 24)
		setStatBar(1, true, if item.Id == "minor_heal" then "CURACIÓN" else "DAÑO", if item.Id == "minor_heal" then 0.55 else 0.78, if item.Id == "minor_heal" then "+45 HP" else "+30% (20s)", Color3.fromRGB(34, 197, 94), Color3.fromRGB(21, 128, 61))
		setStatBar(2, false, "", 0, "", Color3.new(), Color3.new())
		setStatBar(3, false, "", 0, "", Color3.new(), Color3.new())
		previewModel = buildPotion3D(col)
	else
		local col = if item.Color and #item.Color == 3 then Color3.fromRGB(item.Color[1], item.Color[2], item.Color[3]) else Color3.fromRGB(232, 184, 62)
		setStatBar(1, true, "PRECIO", math.clamp(item.Price / 250, 0.15, 1), formatNumber(item.Price) .. " Monedas", Color3.fromRGB(245, 185, 38), Color3.fromRGB(168, 102, 14))
		setStatBar(2, false, "", 0, "", Color3.new(), Color3.new())
		setStatBar(3, false, "", 0, "", Color3.new(), Color3.new())
		previewModel = buildCrest3D(col, item.Id == "andean_buckler" or item.Id == "basilica_aegis")
	end

	-- Mostrar costos de compra / materiales si aplica
	if not item.Owned then
		infoCard.Visible = true
		infoCardStroke.Color = theme.Border
		infoHeadline.Text = if item.IsRobux then "RELIQUIA CELESTIAL (ROBUX)" else "REQUISITOS DE COMPRA"
		infoHeadline.TextColor3 = theme.Light
		infoCompareLbl.Text = if item.IsRobux then "Desbloqueo inmediato vía Gamepass" else ("Precio: " .. formatNumber(item.Price) .. " Monedas")
		local matsReq: { string } = {}
		if type(item.MaterialCost) == "table" then
			local reqPlata = tonumber(item.MaterialCost.Plata) or 0
			local reqConst = tonumber(item.MaterialCost.Constelacion) or 0
			if reqPlata > 0 then table.insert(matsReq, string.format("Plata: %d/%d", shopState.Silver, reqPlata)) end
			if reqConst > 0 then table.insert(matsReq, string.format("Constelaciones: %d/%d", shopState.Constellations, reqConst)) end
		end
		infoCostLbl.Text = if #matsReq > 0 then ("Materiales: " .. table.concat(matsReq, "  •  ")) else "Sin materiales adicionales."
		infoCostLbl.TextColor3 = Color3.fromRGB(238, 228, 206)
	else
		infoCard.Visible = false
	end

	if item.Equipped then
		currentPrimaryAction = nil
		primaryBtn.SetTheme(Color3.fromRGB(48, 128, 86), Color3.fromRGB(30, 82, 54), Color3.fromRGB(18, 48, 32), "EQUIPADO", false)
	elseif item.Owned then
		currentPrimaryAction = function()
			vendorPurchaseRemote:FireServer(item.Id)
		end
		primaryBtn.SetTheme(Color3.fromRGB(58, 118, 212), Color3.fromRGB(32, 74, 152), Color3.fromRGB(18, 42, 92), "EQUIPAR", true)
	elseif item.IsRobux then
		currentPrimaryAction = function()
			vendorPurchaseRemote:FireServer(item.Id)
		end
		primaryBtn.SetTheme(Color3.fromRGB(220, 62, 68), Color3.fromRGB(148, 28, 34), Color3.fromRGB(82, 14, 18), "OBTENER (ROBUX)", true)
	else
		currentPrimaryAction = function()
			vendorPurchaseRemote:FireServer(item.Id)
		end
		primaryBtn.SetTheme(Color3.fromRGB(246, 184, 48), Color3.fromRGB(184, 118, 18), Color3.fromRGB(98, 56, 10), "COMPRAR — " .. formatNumber(item.Price) .. " M", true)
	end

	-- Mostrar botón VENDER si el jugador ya posee esta arma o armadura en la pestaña COMPRAR
	if item.Owned and item.WeaponId then
		local wDef = WeaponConfig.Get(item.WeaponId)
		local wl = CombatBalanceConfig.NormalizeWeaponLevel(shopState.WeaponLevels[item.WeaponId])
		configureSellButton(true, item.WeaponId, "Weapon", wDef.DisplayName, wDef.Price, wl.Tier, wl.Sub, wDef.Rarity, item.Equipped == true)
	elseif item.Owned and item.ArmorId then
		local aMeta = ARMOR_META[item.ArmorId] or ARMOR_META.PeregrinoParamo
		local al = CombatBalanceConfig.NormalizeEquipmentLevel(shopState.ArmorLevels[item.ArmorId])
		configureSellButton(true, item.ArmorId, "Armor", aMeta.Name, item.Price, al.Tier, al.Sub, aMeta.Rarity, item.Equipped == true)
	else
		configureSellButton(false)
	end

	rarityBadge.BackgroundColor3 = theme.Top
	rarityBadge.Text = theme.Label
	stageGrad.Color = ColorSequence.new(theme.Top, theme.Bottom)
	stageStroke.Color = theme.Border
	rightStroke.Color = theme.Border

	inspectorModel = nil
	spinAngle = 0
	if previewModel then
		local mounted = mountModelInViewport(inspectorVP, previewModel, theme.Light, tiltDiagonal)
		inspectorModel = mounted
		inspectorBaseCF = mounted:GetPivot()
	end
end

-- ============================================================================
-- CONSTRUCCIÓN DE TARJETAS 3D EN LA CUADRÍCULA IZQUIERDA (55%)
-- ============================================================================
local function createGridCard(
	order: number,
	key: string,
	shortTitle: string,
	theme: RarityTheme,
	topLeftTag: string?,
	topRightTag: string?,
	topRightColor: Color3?,
	model3D: Model?,
	tiltDiagonal: boolean,
	onSelect: () -> ()
)
	local card = Instance.new("TextButton")
	card.Name = "ShopCard_" .. key
	card.LayoutOrder = order
	card.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	card.BorderSizePixel = 0
	card.AutoButtonColor = false
	card.ClipsDescendants = true
	card.Text = ""
	card.ZIndex = 14
	card.Parent = gridScroll
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)

	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(theme.Top, theme.Bottom)
	grad.Rotation = 90
	grad.Parent = card

	local st = addBorderStroke(card, theme.Border, 2.0)
	cardStrokesByKey[key] = { Stroke = st, BaseCol = theme.Border }

	local vp = Instance.new("ViewportFrame")
	vp.Size = UDim2.new(1, -6, 1, -28)
	vp.Position = UDim2.new(0, 3, 0, 3)
	vp.BackgroundTransparency = 1
	vp.ZIndex = 15
	vp.Parent = card
	if model3D then
		mountModelInViewport(vp, model3D, theme.Light, tiltDiagonal)
	end

	local nameBar = Instance.new("Frame")
	nameBar.Size = UDim2.new(1, 0, 0, 28)
	nameBar.Position = UDim2.new(0, 0, 1, -28)
	nameBar.BackgroundColor3 = Color3.fromRGB(10, 10, 16)
	nameBar.BackgroundTransparency = 0.20
	nameBar.BorderSizePixel = 0
	nameBar.ZIndex = 16
	nameBar.Parent = card

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, -8, 1, 0)
	nameLbl.Position = UDim2.new(0, 4, 0, 0)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.FredokaOne
	nameLbl.TextSize = 12
	nameLbl.TextColor3 = Color3.fromRGB(252, 248, 238)
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl.Text = shortTitle
	nameLbl.ZIndex = 17
	nameLbl.Parent = nameBar
	addTextStroke(nameLbl, 1.3)

	if topLeftTag and topLeftTag ~= "" then
		local isMax = string.find(topLeftTag, "5.0", 1, true) ~= nil
		local lTag = Instance.new("TextLabel")
		lTag.Size = UDim2.new(0, if isMax then 52 else 42, 0, 18)
		lTag.Position = UDim2.new(0, 4, 0, 4)
		lTag.BackgroundColor3 = if isMax then Color3.fromRGB(218, 152, 24) else Color3.fromRGB(14, 14, 22)
		lTag.BackgroundTransparency = if isMax then 0 else 0.14
		lTag.Font = Enum.Font.FredokaOne
		lTag.TextSize = 10
		lTag.TextColor3 = if isMax then Color3.fromRGB(255, 252, 232) else Color3.fromRGB(255, 224, 112)
		lTag.Text = topLeftTag
		lTag.ZIndex = 18
		lTag.Parent = card
		Instance.new("UICorner", lTag).CornerRadius = UDim.new(0, 5)
		addBorderStroke(lTag, Color3.fromRGB(10, 10, 14), 1.3)
	end

	if topRightTag and topRightTag ~= "" then
		local rTag = Instance.new("TextLabel")
		rTag.AnchorPoint = Vector2.new(1, 0)
		rTag.Size = UDim2.new(0, 62, 0, 18)
		rTag.Position = UDim2.new(1, -4, 0, 4)
		rTag.BackgroundColor3 = topRightColor or Color3.fromRGB(34, 197, 94)
		rTag.Font = Enum.Font.FredokaOne
		rTag.TextSize = 10
		rTag.TextColor3 = Color3.fromRGB(255, 255, 255)
		rTag.Text = topRightTag
		rTag.ZIndex = 18
		rTag.Parent = card
		Instance.new("UICorner", rTag).CornerRadius = UDim.new(0, 5)
		addBorderStroke(rTag, Color3.fromRGB(10, 10, 14), 1.3)
	end

	card.MouseButton1Click:Connect(function()
		onSelect()
		highlightSelectedCard()
	end)
end

renderShop = function()
	titleLbl.Text = shopState.Title
	updateWalletUI()

	local supportsForge = (shopState.VendorType == "Weapons" or shopState.VendorType == "Shields")
	forgeTabBtn.Root.Visible = supportsForge
	if not supportsForge and activeTab == "Forge" then
		activeTab = "Buy"
	end

	if activeTab == "Buy" then
		buyTabBtn.SetTheme(Color3.fromRGB(238, 178, 48), Color3.fromRGB(172, 110, 18), Color3.fromRGB(92, 54, 10), "COMPRAR", true)
		forgeTabBtn.SetTheme(Color3.fromRGB(64, 62, 82), Color3.fromRGB(40, 38, 54), Color3.fromRGB(22, 20, 30), "FORJAR / MEJORAR", true)
	else
		buyTabBtn.SetTheme(Color3.fromRGB(64, 62, 82), Color3.fromRGB(40, 38, 54), Color3.fromRGB(22, 20, 30), "COMPRAR", true)
		forgeTabBtn.SetTheme(Color3.fromRGB(168, 72, 245), Color3.fromRGB(108, 36, 178), Color3.fromRGB(58, 18, 98), "FORJAR / MEJORAR", true)
	end

	for _, c in ipairs(gridScroll:GetChildren()) do
		if c:IsA("GuiObject") then c:Destroy() end
	end
	table.clear(cardStrokesByKey)

	if activeTab == "Forge" then
		if shopState.VendorType == "Weapons" then
			local firstId: string? = nil
			for i, wId in ipairs(shopState.OwnedWeapons) do
				local idStr = tostring(wId)
				local wDef = WeaponConfig.Get(idStr)
				local wl = CombatBalanceConfig.NormalizeWeaponLevel(shopState.WeaponLevels[idStr])
				local lvlStr = if wl.Tier >= 5 then "MÁX 5.0" else CombatBalanceConfig.FormatWeaponLevel(wl.Tier, wl.Sub)
				local theme = RARITY_THEMES[resolveRarityKey(wDef.Rarity, wDef.IsRobux)]
				local isEq = (shopState.EquippedWeapon == idStr)
				if not firstId then firstId = idStr end
				createGridCard(
					i,
					idStr,
					wDef.DisplayName,
					theme,
					lvlStr,
					if isEq then "EQUIPADA" else nil,
					Color3.fromRGB(34, 197, 94),
					cloneRealWeaponModel(idStr),
					true,
					function() inspectForgeEntry(idStr, "Weapon") end
				)
			end
			if selectedKey == "" or not cardStrokesByKey[selectedKey] then
				selectedKey = firstId or ""
			end
			if selectedKey ~= "" then
				inspectForgeEntry(selectedKey, "Weapon")
				highlightSelectedCard()
			end
		else
			local firstId: string? = nil
			for i, aId in ipairs(shopState.OwnedArmors) do
				local idStr = tostring(aId)
				local aMeta = ARMOR_META[idStr] or ARMOR_META.PeregrinoParamo
				local al = CombatBalanceConfig.NormalizeEquipmentLevel(shopState.ArmorLevels[idStr])
				local lvlStr = if al.Tier >= 5 then "MÁX 5.0" else CombatBalanceConfig.FormatEquipmentLevel(al.Tier, al.Sub)
				local theme = RARITY_THEMES[aMeta.Rarity]
				local isEq = (shopState.EquippedArmor == idStr)
				if not firstId then firstId = idStr end
				createGridCard(
					i,
					idStr,
					aMeta.ShortName,
					theme,
					lvlStr,
					if isEq then "EQUIPADA" else nil,
					Color3.fromRGB(34, 197, 94),
					buildArmor3D(aMeta),
					false,
					function() inspectForgeEntry(idStr, "Armor") end
				)
			end
			if selectedKey == "" or not cardStrokesByKey[selectedKey] then
				selectedKey = firstId or ""
			end
			if selectedKey ~= "" then
				inspectForgeEntry(selectedKey, "Armor")
				highlightSelectedCard()
			end
		end
	else
		-- Pestaña COMPRAR
		local firstItem: ItemPayload? = nil
		local selectedItem: ItemPayload? = nil
		for i, item in ipairs(shopState.Items) do
			if not firstItem then firstItem = item end
			if item.Id == selectedKey then selectedItem = item end
			local theme = RARITY_THEMES[resolveRarityKey(item.Rarity, item.IsRobux)]
			local model3D: Model? = nil
			local tilt = false
			if item.WeaponId then
				model3D = cloneRealWeaponModel(item.WeaponId)
				tilt = true
			elseif item.ArmorId then
				model3D = buildArmor3D(ARMOR_META[item.ArmorId] or ARMOR_META.PeregrinoParamo)
			elseif item.Id == "minor_heal" or item.Id == "andean_fury" then
				model3D = buildPotion3D(if item.Id == "minor_heal" then Color3.fromRGB(235, 42, 56) else Color3.fromRGB(245, 142, 24))
			else
				local col = if item.Color and #item.Color == 3 then Color3.fromRGB(item.Color[1], item.Color[2], item.Color[3]) else Color3.fromRGB(232, 184, 62)
				model3D = buildCrest3D(col, item.Id == "andean_buckler" or item.Id == "basilica_aegis")
			end

			local priceTag = if item.IsRobux then "ROBUX" elseif item.Price == 0 then "INICIAL" else (formatNumber(item.Price) .. " M")
			local rightTag: string? = nil
			local rightCol: Color3? = nil
			if item.Equipped then
				rightTag = "EQUIP."
				rightCol = Color3.fromRGB(34, 197, 94)
			elseif item.Owned then
				rightTag = "TUYO"
				rightCol = Color3.fromRGB(58, 118, 212)
			end

			createGridCard(
				i,
				item.Id,
				item.Name,
				theme,
				priceTag,
				rightTag,
				rightCol,
				model3D,
				tilt,
				function() inspectBuyEntry(item) end
			)
		end

		local target = selectedItem or firstItem
		if target then
			inspectBuyEntry(target)
			highlightSelectedCard()
		end
	end
end

-- ============================================================================
-- ABRIR / CERRAR TIENDA + SINCRONIZACIÓN DE CAPAS Y DOCK INFERIOR
-- ============================================================================
closeShop = function()
	if not modal.Visible then return end
	confirmGui.Enabled = false
	pendingSellPayload = nil
	modal.Visible = false
	forgeInFlight = false
	inspectorModel = nil
	if shopBlur then
		TweenService:Create(shopBlur, TweenInfo.new(0.22), { Size = 0 }):Play()
	end
	ProximityPromptService.Enabled = true
	player:SetAttribute("HideBottomDock", false)
end

UserInputService.InputBegan:Connect(function(input: InputObject)
	if input.KeyCode == Enum.KeyCode.Escape and modal.Visible then
		closeShop()
	end
end)

vendorOpenRemote.OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" then return end
	local isRefresh = (payload.RefreshOnly == true)
	if isRefresh and not modal.Visible then
		return
	end

	shopState.VendorType = tostring(payload.VendorType or shopState.VendorType)
	shopState.Title = tostring(payload.Title or shopState.Title)
	if type(payload.Coins) == "number" then shopState.Coins = payload.Coins end
	if type(payload.Silver) == "number" then shopState.Silver = payload.Silver end
	if type(payload.Constellations) == "number" then shopState.Constellations = payload.Constellations end
	if type(payload.EquippedWeapon) == "string" then shopState.EquippedWeapon = payload.EquippedWeapon end
	if type(payload.EquippedArmor) == "string" then shopState.EquippedArmor = payload.EquippedArmor end
	if type(payload.OwnedWeapons) == "table" then shopState.OwnedWeapons = payload.OwnedWeapons end
	if type(payload.OwnedArmors) == "table" then shopState.OwnedArmors = payload.OwnedArmors end
	if type(payload.WeaponLevels) == "table" then shopState.WeaponLevels = payload.WeaponLevels end
	if type(payload.ArmorLevels) == "table" then shopState.ArmorLevels = payload.ArmorLevels end
	if type(payload.Items) == "table" then shopState.Items = payload.Items end

	if not isRefresh then
		activeTab = "Buy"
		selectedKey = ""
		statusMsgLbl.Visible = false
		player:SetAttribute("ActiveMenuPanel", "")
		player:SetAttribute("HideBottomDock", true)
		ProximityPromptService.Enabled = false
		if shopBlur then
			TweenService:Create(shopBlur, TweenInfo.new(0.22), { Size = 10 }):Play()
		end
		gui.Enabled = true
		modal.Visible = true
		local cam = Workspace.CurrentCamera
		local targetScale = 1.0
		if cam then
			local vp = cam.ViewportSize
			local baseW = math.max(1, modal.Size.X.Offset)
			local baseH = math.max(1, modal.Size.Y.Offset)
			targetScale = math.clamp(math.min(1.0, (vp.X * 0.92) / baseW, (vp.Y * 0.86) / baseH), 0.42, 1.0)
		end
		modalScale.Scale = targetScale * 0.92
		TweenService:Create(modalScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = targetScale,
		}):Play()
	end

	renderShop()
end)

-- Mantener sincronizados Monedas, Plata, Constelaciones y Niveles en vivo si llegan por InventoryUpdate
Remotes.Get("InventoryUpdate").OnClientEvent:Connect(function(data: any)
	if type(data) ~= "table" then return end
	if type(data.Coins) == "number" then shopState.Coins = data.Coins end
	if type(data.Materials) == "table" then
		shopState.Silver = math.max(0, math.floor(tonumber(data.Materials.Plata) or 0))
		shopState.Constellations = math.max(0, math.floor(tonumber(data.Materials.Constelacion) or 0))
	end
	if type(data.OwnedWeapons) == "table" then shopState.OwnedWeapons = data.OwnedWeapons end
	if type(data.OwnedArmors) == "table" then shopState.OwnedArmors = data.OwnedArmors end
	if type(data.WeaponLevels) == "table" then shopState.WeaponLevels = data.WeaponLevels end
	if type(data.ArmorLevels) == "table" then shopState.ArmorLevels = data.ArmorLevels end
	if type(data.EquippedWeapon) == "string" then shopState.EquippedWeapon = data.EquippedWeapon end
	if type(data.EquippedArmor) == "string" then shopState.EquippedArmor = data.EquippedArmor end
	if modal.Visible then
		renderShop()
	end
end)

vendorNotifyRemote.OnClientEvent:Connect(function(payload: any)
	if type(payload) == "table" and type(payload.Text) == "string" then
		showToast(payload.Text, payload.Success == true, payload.Golden == true)
	end
end)
