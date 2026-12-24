--!strict
-- InventoryClient.client.luau — Arsenal del Cazador estilo RPG Comercial (Blox Fruits / Arcane Odyssey / World // Zero)
--   - Diseño Split (60% Cuadrícula de Tarjetas 3D + 40% Inspector 3D Giratorio con barras visuales de stats)
--   - Encabezado bronce/oro sólido + 4 pestañas táctiles (ARMAS, ARMADURAS, POCIONES, MATERIALES)
--   - Modelos 3D reales de ReplicatedStorage.Assets.Weapons + modelos 3D procedurales para armaduras, pociones y materiales
--   - Rotación 3D pausada automáticamente cuando Visible == false (60 FPS garantizados)
--   - Exclusividad mutua con Personaje [C] vía ActiveMenuPanel + tecla [B] / [Esc]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local WeaponConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeaponConfig"))
local ArmorCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ArmorCatalog"))
local CombatBalanceConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("CombatBalanceConfig"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- ============================================================================
-- CAPA COMPARTIDA DE MODALES (DisplayOrder = 10)
-- ============================================================================
local function getModalsGui(): ScreenGui
	local existing = playerGui:FindFirstChild("CazadoresModals")
	if existing and existing:IsA("ScreenGui") then
		return existing
	end
	local waited = playerGui:WaitForChild("CazadoresModals", 2)
	if waited and waited:IsA("ScreenGui") then
		return waited
	end
	local mg = Instance.new("ScreenGui")
	mg.Name = "CazadoresModals"
	mg.ResetOnSpawn = false
	mg.IgnoreGuiInset = false
	pcall(function()
		mg.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	end)
	mg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	mg.DisplayOrder = 10
	mg.Parent = playerGui
	return mg
end

local modalsGui = getModalsGui()

-- ============================================================================
-- PALETAS DE RAREZA, CATÁLOGOS Y HELPERS DE DISEÑO COMERCIAL RPG
-- ============================================================================
type RarityKey = "Common" | "Rare" | "Epic" | "Legendary" | "Celestial"
type TabKey = "Weapons" | "Armors" | "Potions" | "Materials"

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

type ArmorDef = {
	Id: string,
	Name: string,
	ShortName: string,
	Rarity: RarityKey,
	BonusHP: number,
	BonusDefPct: number,
	BonusStamina: number?,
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

local ARMOR_CATALOG: { [string]: ArmorDef } = {
	PeregrinoParamo = {
		Id = "PeregrinoParamo",
		Name = "Peregrino del Páramo",
		ShortName = "Peregrino",
		Rarity = "Common",
		BonusHP = 0,
		BonusDefPct = 0,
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
		BonusHP = 40,
		BonusDefPct = 6,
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
		BonusHP = 85,
		BonusDefPct = 12,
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
		BonusHP = 140,
		BonusDefPct = 18,
		Description = "Reliquia forjada con la esencia del Señor del Abismo. Defensa suprema en las Catacumbas.",
		PrimaryColor = Color3.fromRGB(34, 24, 30),
		TrimColor = Color3.fromRGB(245, 185, 58),
		GemColor = Color3.fromRGB(245, 42, 62),
	},
}

-- Inyectar las 9 armaduras reales desde ArmorCatalog preservando sus stats/substats y pasivas intactas
for _, aDef in ipairs(ArmorCatalog.List) do
	local accent = Color3.fromRGB(aDef.AccentColor[1], aDef.AccentColor[2], aDef.AccentColor[3])
	local extras: { string } = {}
	if aDef.Stats.BonusStamina > 0 then
		table.insert(extras, string.format("+%d Estamina", aDef.Stats.BonusStamina))
	end
	if aDef.Stats.BonusSkillDmg > 0 then
		table.insert(extras, string.format("+%d%% Daño Hab.", math.floor(aDef.Stats.BonusSkillDmg * 100 + 0.5)))
	end
	if aDef.Stats.SkillCooldownReduction > 0 then
		table.insert(extras, string.format("-%d%% CD Hab.", math.floor(aDef.Stats.SkillCooldownReduction * 100 + 0.5)))
	end
	for _, p in ipairs(aDef.Passives) do
		table.insert(extras, p.Name .. ": " .. p.Description)
	end
	local desc = aDef.Lore .. (if #extras > 0 then ("\n" .. table.concat(extras, "  •  ")) else "")
	ARMOR_CATALOG[aDef.Id] = {
		Id = aDef.Id,
		Name = aDef.Name,
		ShortName = aDef.Name,
		Rarity = REAL_ARMOR_RARITIES[aDef.Id] or "Rare",
		BonusHP = aDef.Stats.BonusHP,
		BonusDefPct = math.floor(aDef.Stats.BonusDefense * 100 + 0.5),
		BonusStamina = aDef.Stats.BonusStamina,
		Description = desc,
		PrimaryColor = accent,
		TrimColor = accent,
		GemColor = accent,
	}
end

type PotionDef = {
	Id: string,
	Name: string,
	ShortName: string,
	Rarity: RarityKey,
	PowerLabel: string,
	PowerValue: number,
	PowerMax: number,
	PowerText: string,
	Description: string,
	LiquidColor: Color3,
}

local POTION_CATALOG: { PotionDef } = {
	{
		Id = "minor_heal",
		Name = "Poción de Curación",
		ShortName = "Curación",
		Rarity = "Common",
		PowerLabel = "CURACIÓN",
		PowerValue = 45,
		PowerMax = 100,
		PowerText = "+45 HP",
		Description = "Elixir alquímico de hierbas andinas que restaura 45 puntos de vida al instante.",
		LiquidColor = Color3.fromRGB(235, 38, 56),
	},
	{
		Id = "andean_fury",
		Name = "Elixir de Furia Andina",
		ShortName = "Furia Andina",
		Rarity = "Epic",
		PowerLabel = "PODER OFENSIVO",
		PowerValue = 80,
		PowerMax = 100,
		PowerText = "+25% Daño (20s)",
		Description = "Destilado ígneo que incrementa el daño de tus cortes durante 20 segundos.",
		LiquidColor = Color3.fromRGB(245, 138, 22),
	},
}

type MaterialDef = {
	Id: string,
	Name: string,
	ShortName: string,
	Rarity: RarityKey,
	SourceText: string,
	Description: string,
	CrystalColor: Color3,
	CoreColor: Color3,
}

local MATERIAL_CATALOG: { MaterialDef } = {
	{
		Id = "Plata",
		Name = "Plata Andina",
		ShortName = "Plata",
		Rarity = "Rare",
		SourceText = "Aya Huma / Bella Aurora / Jefes",
		Description = "Material normal unificado para mejorar armas y armaduras (1.0 → 5.0) en las Tiendas de Armas y Armaduras.",
		CrystalColor = Color3.fromRGB(205, 220, 238),
		CoreColor = Color3.fromRGB(248, 252, 255),
	},
	{
		Id = "Constelacion",
		Name = "Constelación del Abismo",
		ShortName = "Constelación",
		Rarity = "Celestial",
		SourceText = "La Tunda Nvl 22 (1–2) / Iwia Nvl 25 (2–3)",
		Description = "Reliquia abisal obligatoria para Ascender armas y armaduras en las Tiendas (1.5→2.0, 2.5→3.0, 3.5→4.0 y 4.5→5.0).",
		CrystalColor = Color3.fromRGB(255, 206, 68),
		CoreColor = Color3.fromRGB(255, 248, 212),
	},
	{
		Id = "LlaveBasilica",
		Name = "Llave de la Basílica",
		ShortName = "Llave Basílica",
		Rarity = "Legendary",
		SourceText = "Misión de Cantuña: 'La Piedra que Faltó'",
		Description = "Objeto clave entregado por Cantuña. Permite abrir la reja superior de la Basílica hacia la cámara de La Tunda.",
		CrystalColor = Color3.fromRGB(245, 192, 54),
		CoreColor = Color3.fromRGB(255, 238, 162),
	},
}

local function formatNumber(n: number): string
	local rounded = math.floor(n)
	local s = tostring(math.abs(rounded))
	while true do
		local nextStr, k = string.gsub(s, "^(%d+)(%d%d%d)", "%1,%2")
		s = nextStr
		if k == 0 then
			break
		end
	end
	return if rounded < 0 then ("-" .. s) else s
end

local function addTextStroke(label: GuiObject, thickness: number?): UIStroke
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(10, 10, 14)
	st.Thickness = thickness or 1.6
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	st.Parent = label
	return st
end

local function addBorderStroke(frame: GuiObject, color: Color3, thickness: number, transparency: number?): UIStroke
	local st = Instance.new("UIStroke")
	st.Color = color
	st.Thickness = thickness
	st.Transparency = transparency or 0
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = frame
	return st
end

-- Botón táctil con profundidad 3D física (base sombreada desplazada 4 px abajo + hundimiento al clic)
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
	addBorderStroke(root, Color3.fromRGB(10, 10, 14), 2.2)

	local cap = Instance.new("TextButton")
	cap.Name = "Cap"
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
	addTextStroke(lbl, 1.6)

	local isEnabled = true

	cap.MouseButton1Down:Connect(function()
		if not isEnabled then return end
		TweenService:Create(cap, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.new(0, 0, 0, 3),
		}):Play()
	end)
	local function releaseCap()
		TweenService:Create(cap, TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.new(0, 0, 0, 0),
		}):Play()
	end
	cap.MouseButton1Up:Connect(releaseCap)
	cap.MouseLeave:Connect(releaseCap)
	cap.MouseButton1Click:Connect(function()
		if not isEnabled then return end
		onClick()
	end)

	return {
		Root = root,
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
-- GENERADORES DE MODELOS 3D PARA VIEWPORTFRAMES (ARMAS REALES + PROCEDURALES)
-- ============================================================================
local function sanitizeModelForViewport(model: Instance)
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
		-- Respaldo: buscar herramienta equipada o en Backpack
		local char = player.Character
		local bp = player:FindFirstChildOfClass("Backpack")
		for _, container in ipairs({ char, bp }) do
			if container then
				for _, t in ipairs(container:GetChildren()) do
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
		return nil
	end

	local wrap = Instance.new("Model")
	wrap.Name = weaponId .. "_Preview"
	local clone = src:Clone()
	sanitizeModelForViewport(clone)
	if clone:IsA("Model") then
		for _, ch in ipairs(clone:GetChildren()) do
			ch.Parent = wrap
		end
		clone:Destroy()
	elseif clone:IsA("Tool") then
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

-- Clona el modelo 3D real importado desde ReplicatedStorage.Assets.Armors (sin cubos provisionales)
local function buildProceduralArmorModel(def: ArmorDef): Model
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local armorsFolder = assets and assets:FindFirstChild("Armors")
	local modelName = LEGACY_ARMOR_MODEL_MAP[def.Id] or def.Id
	local tpl = armorsFolder and (armorsFolder:FindFirstChild(modelName) or armorsFolder:FindFirstChild("Armor_01_RondadorQuito"))

	local m = Instance.new("Model")
	m.Name = def.Id .. "_Real3D"
	if tpl then
		local clone = tpl:Clone()
		sanitizeModelForViewport(clone)
		if clone:IsA("Model") then
			for _, child in ipairs(clone:GetChildren()) do
				child.Parent = m
			end
			clone:Destroy()
		elseif clone:IsA("BasePart") then
			clone.Parent = m
		end
	end
	return m
end

local function buildProceduralPotionModel(def: PotionDef): Model
	local m = Instance.new("Model")
	m.Name = def.Id .. "_3D"

	-- Bulbo de cristal exterior
	local glass = Instance.new("Part")
	glass.Shape = Enum.PartType.Ball
	glass.Size = Vector3.new(2.1, 2.1, 2.1)
	glass.CFrame = CFrame.new(0, -0.2, 0)
	glass.Color = Color3.fromRGB(220, 238, 255)
	glass.Material = Enum.Material.Glass
	glass.Transparency = 0.52
	glass.Anchored = true
	glass.Parent = m

	-- Líquido luminoso interior
	local liq = Instance.new("Part")
	liq.Shape = Enum.PartType.Ball
	liq.Size = Vector3.new(1.68, 1.68, 1.68)
	liq.CFrame = CFrame.new(0, -0.32, 0)
	liq.Color = def.LiquidColor
	liq.Material = Enum.Material.Neon
	liq.Anchored = true
	liq.Parent = m

	-- Anillo metálico dorado de cintura
	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.26, 2.15, 2.15)
	ring.CFrame = CFrame.new(0, -0.15, 0) * CFrame.Angles(0, 0, math.rad(90))
	ring.Color = Color3.fromRGB(218, 175, 58)
	ring.Material = Enum.Material.Metal
	ring.Anchored = true
	ring.Parent = m

	-- Cuello y corcho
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

local function buildProceduralMaterialModel(def: MaterialDef): Model
	local m = Instance.new("Model")
	m.Name = def.Id .. "_3D"

	if def.Id == "LlaveBasilica" then
		-- Llave dorada ornamental de la Basílica
		local shaft = Instance.new("Part")
		shaft.Size = Vector3.new(0.28, 2.2, 0.28)
		shaft.CFrame = CFrame.new(0, -0.2, 0)
		shaft.Color = def.CrystalColor
		shaft.Material = Enum.Material.Metal
		shaft.Anchored = true
		shaft.Parent = m

		local bow = Instance.new("Part")
		bow.Shape = Enum.PartType.Cylinder
		bow.Size = Vector3.new(0.28, 1.15, 1.15)
		bow.CFrame = CFrame.new(0, 1.15, 0) * CFrame.Angles(0, math.rad(90), 0)
		bow.Color = def.CrystalColor
		bow.Material = Enum.Material.Metal
		bow.Anchored = true
		bow.Parent = m

		local gem = Instance.new("Part")
		gem.Shape = Enum.PartType.Ball
		gem.Size = Vector3.new(0.45, 0.45, 0.45)
		gem.CFrame = CFrame.new(0, 1.15, 0)
		gem.Color = Color3.fromRGB(255, 232, 120)
		gem.Material = Enum.Material.Neon
		gem.Anchored = true
		gem.Parent = m

		local tooth1 = Instance.new("Part")
		tooth1.Size = Vector3.new(0.62, 0.24, 0.24)
		tooth1.CFrame = CFrame.new(0.38, -0.85, 0)
		tooth1.Color = def.CrystalColor
		tooth1.Material = Enum.Material.Metal
		tooth1.Anchored = true
		tooth1.Parent = m

		local tooth2 = Instance.new("Part")
		tooth2.Size = Vector3.new(0.46, 0.22, 0.22)
		tooth2.CFrame = CFrame.new(0.30, -1.2, 0)
		tooth2.Color = def.CrystalColor
		tooth2.Material = Enum.Material.Metal
		tooth2.Anchored = true
		tooth2.Parent = m
		return m
	elseif def.Id == "Plata" then
		-- Lingote de Plata Andina brillante con veta metálica
		local ingot = Instance.new("Part")
		ingot.Size = Vector3.new(2.2, 0.85, 1.2)
		ingot.CFrame = CFrame.Angles(math.rad(16), math.rad(28), math.rad(-10))
		ingot.Color = Color3.fromRGB(218, 228, 240)
		ingot.Material = Enum.Material.Metal
		ingot.Anchored = true
		ingot.Parent = m

		local topBar = Instance.new("Part")
		topBar.Size = Vector3.new(1.75, 0.32, 0.86)
		topBar.CFrame = ingot.CFrame * CFrame.new(0, 0.45, 0)
		topBar.Color = Color3.fromRGB(240, 246, 255)
		topBar.Material = Enum.Material.Metal
		topBar.Anchored = true
		topBar.Parent = m

		local gleam = Instance.new("Part")
		gleam.Size = Vector3.new(0.55, 0.16, 0.55)
		gleam.CFrame = ingot.CFrame * CFrame.new(0, 0.62, 0) * CFrame.Angles(0, math.rad(45), 0)
		gleam.Color = Color3.fromRGB(180, 232, 255)
		gleam.Material = Enum.Material.Neon
		gleam.Anchored = true
		gleam.Parent = m
		return m
	end

	-- Constelación del Abismo: estrella/cristal multifacético con aro orbital dorado
	local core = Instance.new("Part")
	core.Size = Vector3.new(1.5, 2.35, 1.5)
	core.CFrame = CFrame.Angles(math.rad(22), math.rad(45), math.rad(16))
	core.Color = def.CrystalColor
	core.Material = Enum.Material.Neon
	core.Transparency = 0.14
	core.Anchored = true
	core.Parent = m

	local inner = Instance.new("Part")
	inner.Shape = Enum.PartType.Ball
	inner.Size = Vector3.new(1.05, 1.05, 1.05)
	inner.CFrame = CFrame.new(0, 0, 0)
	inner.Color = def.CoreColor
	inner.Material = Enum.Material.Neon
	inner.Anchored = true
	inner.Parent = m

	local orbit = Instance.new("Part")
	orbit.Size = Vector3.new(2.55, 0.22, 2.55)
	orbit.CFrame = CFrame.Angles(math.rad(28), math.rad(15), math.rad(-22))
	orbit.Color = Color3.fromRGB(224, 182, 68)
	orbit.Material = Enum.Material.Metal
	orbit.Anchored = true
	orbit.Parent = m

	local shard = Instance.new("Part")
	shard.Size = Vector3.new(0.75, 1.5, 0.75)
	shard.CFrame = CFrame.new(0.9, -0.35, 0.5) * CFrame.Angles(math.rad(-20), math.rad(30), math.rad(-25))
	shard.Color = def.CrystalColor
	shard.Material = Enum.Material.Glass
	shard.Transparency = 0.25
	shard.Anchored = true
	shard.Parent = m

	return m
end

-- Encuadra automáticamente cualquier modelo 3D dentro de un ViewportFrame con ángulo diagonal heroico
local function mountModelInViewport(
	vp: ViewportFrame,
	model: Model,
	lightColor: Color3,
	diagonalTilt: boolean
): (Model, Camera, number)
	vp:ClearAllChildren()

	local wm = Instance.new("WorldModel")
	wm.Parent = vp

	model.Parent = wm

	-- Centrar el modelo en el origen (0,0,0) y orientar en diagonal heroica si es arma
	local bbCF, bbSize = model:GetBoundingBox()
	local maxDim = math.max(bbSize.X, bbSize.Y, bbSize.Z, 0.5)
	local offset = -bbCF.Position
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CFrame = CFrame.new(offset) * d.CFrame
		end
	end

	-- Crear pivot central limpio para rotaciones suaves
	local pivot = Instance.new("Part")
	pivot.Name = "ViewportPivot"
	pivot.Size = Vector3.new(0.2, 0.2, 0.2)
	pivot.Transparency = 1
	pivot.Anchored = true
	pivot.CanCollide = false
	pivot.CFrame = CFrame.new(0, 0, 0)
	pivot.Parent = model
	model.PrimaryPart = pivot

	if diagonalTilt then
		-- Alinear el eje más largo en diagonal heroica (~38°)
		local rotCF = if bbSize.Z >= bbSize.Y and bbSize.Z >= bbSize.X
			then CFrame.Angles(math.rad(18), math.rad(42), math.rad(34))
			elseif bbSize.X >= bbSize.Y
			then CFrame.Angles(math.rad(14), math.rad(-22), math.rad(40))
			else CFrame.Angles(math.rad(12), math.rad(25), math.rad(-35))
		model:PivotTo(rotCF)
	else
		model:PivotTo(CFrame.Angles(math.rad(8), math.rad(24), 0))
	end

	local _, finalSize = model:GetBoundingBox()
	local radius = math.max(finalSize.Magnitude * 0.5, maxDim * 0.55)
	local dist = radius * 2.1

	local cam = Instance.new("Camera")
	cam.FieldOfView = 38
	cam.CFrame = CFrame.lookAt(Vector3.new(0, radius * 0.12, dist), Vector3.new(0, 0, 0))
	cam.Parent = vp
	vp.CurrentCamera = cam
	vp.Ambient = Color3.fromRGB(185, 178, 168)
	vp.LightColor = Color3.fromRGB(255, 238, 208):Lerp(lightColor, 0.35)
	vp.LightDirection = Vector3.new(-0.6, -0.7, -1.0)

	return model, cam, dist
end

-- ============================================================================
-- VENTANA PRINCIPAL DEL INVENTARIO SPLIT 3D
-- ============================================================================
local panel = Instance.new("Frame")
panel.Name = "InventoryPanel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Size = UDim2.fromScale(0.70, 0.76)
panel.Position = UDim2.new(0.5, 0, 0.53, 0)
panel.Active = true
panel.BackgroundColor3 = Color3.fromRGB(18, 17, 24)
panel.BackgroundTransparency = 0.02
panel.BorderSizePixel = 0
panel.ZIndex = 12
panel.Visible = false
panel.Parent = modalsGui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 14)
addBorderStroke(panel, Color3.fromRGB(10, 10, 14), 3.2)

local aspect = Instance.new("UIAspectRatioConstraint")
aspect.AspectRatio = 1.62
aspect.AspectType = Enum.AspectType.FitWithinMaxSize
aspect.DominantAxis = Enum.DominantAxis.Width
aspect.Parent = panel

local sizeLimit = Instance.new("UISizeConstraint")
sizeLimit.MinSize = Vector2.new(680, 420)
sizeLimit.MaxSize = Vector2.new(1040, 640)
sizeLimit.Parent = panel

local panelScale = Instance.new("UIScale")
panelScale.Scale = 1
panelScale.Parent = panel

-- Borde interior metálico bronce
local innerFrame = Instance.new("Frame")
innerFrame.Size = UDim2.new(1, -6, 1, -6)
innerFrame.Position = UDim2.new(0, 3, 0, 3)
innerFrame.BackgroundColor3 = Color3.fromRGB(22, 20, 29)
innerFrame.BorderSizePixel = 0
innerFrame.ClipsDescendants = true
innerFrame.ZIndex = 12
innerFrame.Parent = panel
Instance.new("UICorner", innerFrame).CornerRadius = UDim.new(0, 11)
addBorderStroke(innerFrame, Color3.fromRGB(178, 132, 46), 1.8, 0.15)

-- ============================================================================
-- A. BARRA SUPERIOR SÓLIDA BRONCE/ORO + MONEDAS + BOTÓN X 3D
-- ============================================================================
local topBar = Instance.new("Frame")
topBar.Name = "HeaderBar"
topBar.Size = UDim2.new(1, 0, 0, 56)
topBar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
topBar.BorderSizePixel = 0
topBar.ZIndex = 14
topBar.Parent = innerFrame

local topGrad = Instance.new("UIGradient")
topGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(196, 146, 52)),
	ColorSequenceKeypoint.new(0.55, Color3.fromRGB(154, 108, 30)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(102, 68, 16)),
})
topGrad.Rotation = 90
topGrad.Parent = topBar

local topHighlight = Instance.new("Frame")
topHighlight.Size = UDim2.new(1, 0, 0, 2)
topHighlight.BackgroundColor3 = Color3.fromRGB(255, 232, 162)
topHighlight.BackgroundTransparency = 0.45
topHighlight.BorderSizePixel = 0
topHighlight.ZIndex = 15
topHighlight.Parent = topBar

local topBottomBorder = Instance.new("Frame")
topBottomBorder.Size = UDim2.new(1, 0, 0, 3)
topBottomBorder.Position = UDim2.new(0, 0, 1, -3)
topBottomBorder.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
topBottomBorder.BorderSizePixel = 0
topBottomBorder.ZIndex = 15
topBottomBorder.Parent = topBar

local headerTitle = Instance.new("TextLabel")
headerTitle.Size = UDim2.new(0.55, 0, 1, -4)
headerTitle.Position = UDim2.new(0, 18, 0, 1)
headerTitle.BackgroundTransparency = 1
headerTitle.TextXAlignment = Enum.TextXAlignment.Left
headerTitle.Font = Enum.Font.Fondamento
headerTitle.TextSize = 26
headerTitle.TextColor3 = Color3.fromRGB(255, 245, 212)
headerTitle.Text = "ARSENAL DEL CAZADOR"
headerTitle.ZIndex = 16
headerTitle.Parent = topBar
addTextStroke(headerTitle, 2.2)

-- Contador visual de Monedas en el encabezado
local headerCoins = Instance.new("Frame")
headerCoins.Name = "HeaderCoinsPill"
headerCoins.AnchorPoint = Vector2.new(1, 0.5)
headerCoins.Size = UDim2.new(0, 152, 0, 32)
headerCoins.Position = UDim2.new(1, -64, 0.5, -1)
headerCoins.BackgroundColor3 = Color3.fromRGB(22, 18, 24)
headerCoins.BorderSizePixel = 0
headerCoins.ZIndex = 15
headerCoins.Parent = topBar
Instance.new("UICorner", headerCoins).CornerRadius = UDim.new(1, 0)
addBorderStroke(headerCoins, Color3.fromRGB(10, 10, 14), 2)

local hCoinDot = Instance.new("Frame")
hCoinDot.Size = UDim2.new(0, 16, 0, 16)
hCoinDot.Position = UDim2.new(0, 9, 0.5, -8)
hCoinDot.BackgroundColor3 = Color3.fromRGB(250, 204, 52)
hCoinDot.BorderSizePixel = 0
hCoinDot.ZIndex = 16
hCoinDot.Parent = headerCoins
Instance.new("UICorner", hCoinDot).CornerRadius = UDim.new(1, 0)
addBorderStroke(hCoinDot, Color3.fromRGB(120, 74, 12), 1.4)

local headerCoinsLbl = Instance.new("TextLabel")
headerCoinsLbl.Size = UDim2.new(1, -34, 1, 0)
headerCoinsLbl.Position = UDim2.new(0, 30, 0, 0)
headerCoinsLbl.BackgroundTransparency = 1
headerCoinsLbl.TextXAlignment = Enum.TextXAlignment.Left
headerCoinsLbl.Font = Enum.Font.FredokaOne
headerCoinsLbl.TextSize = 15
headerCoinsLbl.TextColor3 = Color3.fromRGB(255, 224, 118)
headerCoinsLbl.Text = "100"
headerCoinsLbl.ZIndex = 16
headerCoinsLbl.Parent = headerCoins
addTextStroke(headerCoinsLbl, 1.5)

-- Botón X rojo carmesí con volumen 3D
create3DButton(
	topBar,
	"CloseInventoryBtn",
	UDim2.new(0, 38, 0, 38),
	UDim2.new(1, -50, 0, 8),
	Color3.fromRGB(235, 58, 68),
	Color3.fromRGB(165, 22, 32),
	Color3.fromRGB(88, 12, 18),
	"X",
	18,
	16,
	function()
		player:SetAttribute("ActiveMenuPanel", "")
	end
)

-- ============================================================================
-- 4 PESTAÑAS TÁCTILES (ARMAS, ARMADURAS, POCIONES, MATERIALES)
-- ============================================================================
local tabStrip = Instance.new("Frame")
tabStrip.Name = "TabStrip"
tabStrip.Size = UDim2.new(1, -24, 0, 44)
tabStrip.Position = UDim2.new(0, 12, 0, 62)
tabStrip.BackgroundTransparency = 1
tabStrip.ZIndex = 14
tabStrip.Parent = innerFrame

local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
tabLayout.Padding = UDim.new(0, 8)
tabLayout.Parent = tabStrip

local activeTab: TabKey = "Weapons"
local selectedItemId: string = "EstoqueColonial"
local tabButtons: { [TabKey]: TactileBtn } = {}

local TAB_DEFS: { { Key: TabKey, Title: string, Order: number } } = {
	{ Key = "Weapons", Title = "ARMAS", Order = 1 },
	{ Key = "Armors", Title = "ARMADURAS", Order = 2 },
	{ Key = "Potions", Title = "POCIONES", Order = 3 },
	{ Key = "Materials", Title = "MATERIALES", Order = 4 },
}

local renderAll: () -> () = function() end

local function refreshTabStyles()
	for _, td in ipairs(TAB_DEFS) do
		local tb = tabButtons[td.Key]
		if tb then
			local isActive = (td.Key == activeTab)
			if isActive then
				tb.SetTheme(
					Color3.fromRGB(246, 188, 56),
					Color3.fromRGB(182, 118, 22),
					Color3.fromRGB(98, 58, 8),
					td.Title,
					true
				)
				tb.Root.Size = UDim2.new(0.24, -4, 0, 40)
			else
				tb.SetTheme(
					Color3.fromRGB(64, 62, 78),
					Color3.fromRGB(40, 38, 52),
					Color3.fromRGB(20, 18, 28),
					td.Title,
					true
				)
				tb.Root.Size = UDim2.new(0.24, -4, 0, 35)
			end
		end
	end
end

for _, td in ipairs(TAB_DEFS) do
	local tb = create3DButton(
		tabStrip,
		"Tab_" .. td.Key,
		UDim2.new(0.24, -4, 0, 36),
		UDim2.new(0, 0, 0, 0),
		Color3.fromRGB(64, 62, 78),
		Color3.fromRGB(40, 38, 52),
		Color3.fromRGB(20, 18, 28),
		td.Title,
		15,
		15,
		function()
			if activeTab ~= td.Key then
				activeTab = td.Key
				selectedItemId = ""
				refreshTabStyles()
				renderAll()
			end
		end
	)
	tb.Root.LayoutOrder = td.Order
	tabButtons[td.Key] = tb
end
refreshTabStyles()

-- ============================================================================
-- CUERPO SPLIT: IZQUIERDA (58% CUADRÍCULA 3D) + DERECHA (42% INSPECTOR 3D)
-- ============================================================================
local bodyArea = Instance.new("Frame")
bodyArea.Name = "SplitBody"
bodyArea.Size = UDim2.new(1, -24, 1, -118)
bodyArea.Position = UDim2.new(0, 12, 0, 110)
bodyArea.BackgroundTransparency = 1
bodyArea.ZIndex = 13
bodyArea.Parent = innerFrame

-- PANEL IZQUIERDO — CUADRÍCULA DE TARJETAS VISUALES 3D
local gridBox = Instance.new("Frame")
gridBox.Name = "ItemGridContainer"
gridBox.Size = UDim2.new(0.58, -6, 1, 0)
gridBox.Position = UDim2.new(0, 0, 0, 0)
gridBox.BackgroundColor3 = Color3.fromRGB(14, 14, 20)
gridBox.BorderSizePixel = 0
gridBox.ZIndex = 13
gridBox.Parent = bodyArea
Instance.new("UICorner", gridBox).CornerRadius = UDim.new(0, 10)
addBorderStroke(gridBox, Color3.fromRGB(58, 52, 68), 2)

local gridScroll = Instance.new("ScrollingFrame")
gridScroll.Name = "ItemGridScroll"
gridScroll.Size = UDim2.new(1, -12, 1, -12)
gridScroll.Position = UDim2.new(0, 6, 0, 6)
gridScroll.BackgroundTransparency = 1
gridScroll.BorderSizePixel = 0
gridScroll.ScrollBarThickness = 6
gridScroll.ScrollBarImageColor3 = Color3.fromRGB(235, 182, 58)
gridScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
gridScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
gridScroll.ZIndex = 14
gridScroll.Parent = gridBox

local gridPad = Instance.new("UIPadding")
gridPad.PaddingTop = UDim.new(0, 6)
gridPad.PaddingBottom = UDim.new(0, 8)
gridPad.PaddingLeft = UDim.new(0, 6)
gridPad.PaddingRight = UDim.new(0, 6)
gridPad.Parent = gridScroll

local gridLayout = Instance.new("UIGridLayout")
gridLayout.CellSize = UDim2.new(0, 115, 0, 135)
gridLayout.CellPadding = UDim2.new(0, 10, 0, 10)
gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
gridLayout.Parent = gridScroll

-- PANEL DERECHO — INSPECTOR 3D GIRATORIO + BARRAS VISUALES + BOTÓN GIGANTE
local inspectorBox = Instance.new("Frame")
inspectorBox.Name = "InspectorPanel"
inspectorBox.Size = UDim2.new(0.42, -6, 1, 0)
inspectorBox.Position = UDim2.new(0.58, 6, 0, 0)
inspectorBox.BackgroundColor3 = Color3.fromRGB(15, 14, 21)
inspectorBox.BorderSizePixel = 0
inspectorBox.ZIndex = 13
inspectorBox.Parent = bodyArea
Instance.new("UICorner", inspectorBox).CornerRadius = UDim.new(0, 10)
local inspectorStroke = addBorderStroke(inspectorBox, Color3.fromRGB(168, 128, 48), 2)

-- Escenario 3D Grande (~29% de altura para mostrar stats + forja sin scroll)
local stageFrame = Instance.new("Frame")
stageFrame.Name = "InspectorStage"
stageFrame.Size = UDim2.new(1, -16, 0.29, 0)
stageFrame.Position = UDim2.new(0, 8, 0, 8)
stageFrame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
stageFrame.BorderSizePixel = 0
stageFrame.ClipsDescendants = true
stageFrame.ZIndex = 14
stageFrame.Parent = inspectorBox
Instance.new("UICorner", stageFrame).CornerRadius = UDim.new(0, 9)
local stageStroke = addBorderStroke(stageFrame, Color3.fromRGB(156, 163, 175), 2)

local stageGrad = Instance.new("UIGradient")
stageGrad.Color = ColorSequence.new(Color3.fromRGB(60, 66, 82), Color3.fromRGB(18, 18, 26))
stageGrad.Rotation = 90
stageGrad.Parent = stageFrame

local inspectorVP = Instance.new("ViewportFrame")
inspectorVP.Name = "InspectorViewport3D"
inspectorVP.Size = UDim2.new(1, 0, 1, 0)
inspectorVP.BackgroundTransparency = 1
inspectorVP.ZIndex = 15
inspectorVP.Parent = stageFrame

-- Píldora de rareza en esquina superior izquierda del escenario 3D
local rarityPill = Instance.new("Frame")
rarityPill.Size = UDim2.new(0, 108, 0, 24)
rarityPill.Position = UDim2.new(0, 8, 0, 8)
rarityPill.BackgroundColor3 = Color3.fromRGB(75, 85, 99)
rarityPill.BorderSizePixel = 0
rarityPill.ZIndex = 17
rarityPill.Parent = stageFrame
Instance.new("UICorner", rarityPill).CornerRadius = UDim.new(0, 6)
addBorderStroke(rarityPill, Color3.fromRGB(10, 10, 14), 1.8)

local rarityLbl = Instance.new("TextLabel")
rarityLbl.Size = UDim2.new(1, 0, 1, 0)
rarityLbl.BackgroundTransparency = 1
rarityLbl.Font = Enum.Font.FredokaOne
rarityLbl.TextSize = 13
rarityLbl.TextColor3 = Color3.fromRGB(255, 252, 244)
rarityLbl.Text = "COMÚN"
rarityLbl.ZIndex = 18
rarityLbl.Parent = rarityPill
addTextStroke(rarityLbl, 1.4)

-- Contenedor vertical limpio (CERO solapamientos en cualquier resolución)
local detailsScroll = Instance.new("ScrollingFrame")
detailsScroll.Name = "InspectorDetailsScroll"
detailsScroll.Size = UDim2.new(1, -16, 0.71, -66)
detailsScroll.Position = UDim2.new(0, 8, 0.29, 10)
detailsScroll.BackgroundTransparency = 1
detailsScroll.BorderSizePixel = 0
detailsScroll.ScrollBarThickness = 4
detailsScroll.ScrollBarImageColor3 = Color3.fromRGB(235, 182, 58)
detailsScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
detailsScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
detailsScroll.ZIndex = 14
detailsScroll.Parent = inspectorBox

local detailsLayout = Instance.new("UIListLayout")
detailsLayout.FillDirection = Enum.FillDirection.Vertical
detailsLayout.SortOrder = Enum.SortOrder.LayoutOrder
detailsLayout.Padding = UDim.new(0, 5)
detailsLayout.Parent = detailsScroll

-- Nombre grande del ítem seleccionado
local inspNameLbl = Instance.new("TextLabel")
inspNameLbl.LayoutOrder = 1
inspNameLbl.Size = UDim2.new(1, -6, 0, 24)
inspNameLbl.BackgroundTransparency = 1
inspNameLbl.TextXAlignment = Enum.TextXAlignment.Left
inspNameLbl.Font = Enum.Font.Fondamento
inspNameLbl.TextSize = 20
inspNameLbl.TextColor3 = Color3.fromRGB(255, 236, 178)
inspNameLbl.TextTruncate = Enum.TextTruncate.AtEnd
inspNameLbl.Text = "Estoque Colonial"
inspNameLbl.ZIndex = 15
inspNameLbl.Parent = detailsScroll
addTextStroke(inspNameLbl, 1.8)

-- Contenedor de barras visuales de estadísticas (3 filas compactas sin solapamiento)
local statsContainer = Instance.new("Frame")
statsContainer.Name = "VisualStatBars"
statsContainer.LayoutOrder = 2
statsContainer.Size = UDim2.new(1, -6, 0, 0)
statsContainer.AutomaticSize = Enum.AutomaticSize.Y
statsContainer.BackgroundTransparency = 1
statsContainer.ZIndex = 15
statsContainer.Parent = detailsScroll

local statsList = Instance.new("UIListLayout")
statsList.FillDirection = Enum.FillDirection.Vertical
statsList.SortOrder = Enum.SortOrder.LayoutOrder
statsList.Padding = UDim.new(0, 4)
statsList.Parent = statsContainer

type StatBarUI = {
	Row: Frame,
	Title: TextLabel,
	Val: TextLabel,
	Fill: Frame,
	Grad: UIGradient,
}

local statBars: { StatBarUI } = {}
for i = 1, 3 do
	local row = Instance.new("Frame")
	row.LayoutOrder = i
	row.Size = UDim2.new(1, 0, 0, 20)
	row.BackgroundTransparency = 1
	row.ZIndex = 15
	row.Parent = statsContainer

	local tLbl = Instance.new("TextLabel")
	tLbl.Size = UDim2.new(0.40, 0, 1, 0)
	tLbl.BackgroundTransparency = 1
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.Font = Enum.Font.FredokaOne
	tLbl.TextSize = 12
	tLbl.TextColor3 = Color3.fromRGB(235, 230, 224)
	tLbl.Text = "DAÑO"
	tLbl.ZIndex = 16
	tLbl.Parent = row
	addTextStroke(tLbl, 1.3)

	local track = Instance.new("Frame")
	track.Size = UDim2.new(0.60, 0, 0, 16)
	track.Position = UDim2.new(0.40, 0, 0.5, -8)
	track.BackgroundColor3 = Color3.fromRGB(26, 24, 34)
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.ZIndex = 16
	track.Parent = row
	Instance.new("UICorner", track).CornerRadius = UDim.new(0, 5)
	addBorderStroke(track, Color3.fromRGB(10, 10, 14), 1.5)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(0.5, 0, 1, 0)
	fill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	fill.BorderSizePixel = 0
	fill.ZIndex = 17
	fill.Parent = track
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 4)

	local fGrad = Instance.new("UIGradient")
	fGrad.Color = ColorSequence.new(Color3.fromRGB(239, 68, 68), Color3.fromRGB(153, 27, 27))
	fGrad.Rotation = 90
	fGrad.Parent = fill

	local vLbl = Instance.new("TextLabel")
	vLbl.Size = UDim2.new(1, -8, 1, 0)
	vLbl.Position = UDim2.new(0, 4, 0, 0)
	vLbl.BackgroundTransparency = 1
	vLbl.TextXAlignment = Enum.TextXAlignment.Right
	vLbl.Font = Enum.Font.FredokaOne
	vLbl.TextSize = 11
	vLbl.TextColor3 = Color3.fromRGB(255, 252, 246)
	vLbl.Text = "18"
	vLbl.ZIndex = 18
	vLbl.Parent = track
	addTextStroke(vLbl, 1.3)

	table.insert(statBars, { Row = row, Title = tLbl, Val = vLbl, Fill = fill, Grad = fGrad })
end

-- Descripción corta / pasiva (debajo de la Forja para no tapar el botón de mejora)
local descLbl = Instance.new("TextLabel")
descLbl.LayoutOrder = 4
descLbl.Size = UDim2.new(1, -6, 0, 0)
descLbl.AutomaticSize = Enum.AutomaticSize.Y
descLbl.BackgroundColor3 = Color3.fromRGB(22, 20, 30)
descLbl.BorderSizePixel = 0
descLbl.TextXAlignment = Enum.TextXAlignment.Left
descLbl.TextYAlignment = Enum.TextYAlignment.Top
descLbl.Font = Enum.Font.GothamMedium
descLbl.TextSize = 11
descLbl.TextWrapped = true
descLbl.TextColor3 = Color3.fromRGB(218, 214, 224)
descLbl.Text = "Ropera española de cazoleta brillante y hoja afilada."
descLbl.ZIndex = 15
descLbl.Parent = detailsScroll
Instance.new("UICorner", descLbl).CornerRadius = UDim.new(0, 7)
addBorderStroke(descLbl, Color3.fromRGB(48, 44, 62), 1.4)
local dPad = Instance.new("UIPadding")
dPad.PaddingTop = UDim.new(0, 5)
dPad.PaddingBottom = UDim.new(0, 5)
dPad.PaddingLeft = UDim.new(0, 8)
dPad.PaddingRight = UDim.new(0, 8)
dPad.Parent = descLbl

-- Nota discreta informativa: las mejoras 1.0 -> 5.0 son exclusivas de las Tiendas de Armas y Armaduras
local shopHintLbl = Instance.new("TextLabel")
shopHintLbl.Name = "ShopForgeHint"
shopHintLbl.LayoutOrder = 3
shopHintLbl.Size = UDim2.new(1, -6, 0, 26)
shopHintLbl.BackgroundColor3 = Color3.fromRGB(22, 20, 30)
shopHintLbl.BorderSizePixel = 0
shopHintLbl.Font = Enum.Font.GothamMedium
shopHintLbl.TextSize = 11
shopHintLbl.TextColor3 = Color3.fromRGB(230, 198, 122)
shopHintLbl.Text = "Mejora y Ascensión (1.0 → 5.0) en las Tiendas de Armas / Armaduras"
shopHintLbl.Visible = false
shopHintLbl.ZIndex = 15
shopHintLbl.Parent = detailsScroll
Instance.new("UICorner", shopHintLbl).CornerRadius = UDim.new(0, 6)

-- Botón gigante inferior con relieve 3D (EQUIPAR / EQUIPADO / USAR)
local currentActionFn: (() -> ())? = nil
local actionBtn = create3DButton(
	inspectorBox,
	"InspectorActionBtn",
	UDim2.new(1, -20, 0, 42),
	UDim2.new(0, 10, 1, -50),
	Color3.fromRGB(245, 184, 48),
	Color3.fromRGB(184, 118, 18),
	Color3.fromRGB(102, 62, 10),
	"EQUIPAR",
	18,
	16,
	function()
		if currentActionFn then
			currentActionFn()
		end
	end
)

-- ============================================================================
-- ESTADO DE DATOS + ROTACIÓN 3D EFICIENTE (SOLO MIENTRAS panel.Visible == true)
-- ============================================================================
local invData: { [string]: any } = {
	Coins = 100,
	Level = 1,
	EquippedWeapon = "EstoqueColonial",
	EquippedArmor = "PeregrinoParamo",
	OwnedWeapons = { "EstoqueColonial" },
	OwnedArmors = { "PeregrinoParamo" },
	WeaponLevels = { EstoqueColonial = { Tier = 1, Sub = 0 } },
	ArmorLevels = { PeregrinoParamo = { Tier = 1, Sub = 0 } },
	KeyItems = { LlaveBasilica = false },
	HasLanternKey = false,
	Potions = { minor_heal = 0, andean_fury = 0 },
	Materials = { Plata = 0, Constelacion = 0 },
}

local function getWeaponLevel(weaponId: string): CombatBalanceConfig.WeaponLevel
	local wlMap = if type(invData.WeaponLevels) == "table" then invData.WeaponLevels else {}
	return CombatBalanceConfig.NormalizeWeaponLevel(wlMap[weaponId])
end

local function getArmorLevel(armorId: string): CombatBalanceConfig.WeaponLevel
	local alMap = if type(invData.ArmorLevels) == "table" then invData.ArmorLevels else {}
	return CombatBalanceConfig.NormalizeEquipmentLevel(alMap[armorId])
end

local inspectorModel: Model? = nil
local inspectorBaseCF: CFrame = CFrame.new()
local spinAngle = 0.0

RunService.RenderStepped:Connect(function(dt: number)
	if not panel.Visible or not inspectorModel or not inspectorModel.Parent then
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
	TweenService:Create(sb.Fill, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.new(math.clamp(ratio, 0.06, 1), 0, 1, 0),
	}):Play()
end

local function resolveWeaponRarity(wDef: WeaponConfig.WeaponDef): RarityKey
	if wDef.IsRobux then
		return "Celestial"
	elseif wDef.Rarity == "Legendary" then
		return "Legendary"
	elseif wDef.Rarity == "Rare" then
		return "Rare"
	end
	return "Common"
end

local function inspectItem(tab: TabKey, itemId: string)
	selectedItemId = itemId
	local theme: RarityTheme = RARITY_THEMES.Common
	local previewModel: Model? = nil
	local tiltDiagonal = false

	if tab == "Weapons" then
		local wDef = WeaponConfig.Get(itemId)
		local wl = getWeaponLevel(itemId)
		local eff = CombatBalanceConfig.ComputeEffectiveWeaponStats(wDef, wl.Tier, wl.Sub)

		theme = RARITY_THEMES[resolveWeaponRarity(wDef)]
		local lvlTag = if eff.IsMax then " [MÁX 5.0]" else ("  Nvl " .. eff.LevelLabel)
		inspNameLbl.Text = wDef.DisplayName .. lvlTag
		descLbl.Text = wDef.Description .. "  •  " .. wDef.SubstatSummary

		local critPct = eff.CritChance * 100
		setStatBar(1, true, "DAÑO", eff.Damage / 95, tostring(eff.Damage), Color3.fromRGB(239, 68, 68), Color3.fromRGB(165, 28, 28))
		setStatBar(2, true, "CRÍTICO", critPct / 35, string.format("%.1f%%", critPct), Color3.fromRGB(245, 185, 38), Color3.fromRGB(168, 102, 14))
		setStatBar(3, true, "VELOCIDAD", eff.AttackSpeed / 1.65, string.format("%.3fx", eff.AttackSpeed), Color3.fromRGB(56, 189, 248), Color3.fromRGB(29, 78, 216))

		shopHintLbl.Text = "Mejora armas (1.0 → 5.0) en La Forja del Cazador"
		shopHintLbl.Visible = true

		local isEq = (tostring(invData.EquippedWeapon or "EstoqueColonial") == itemId)
		if isEq then
			currentActionFn = nil
			actionBtn.SetTheme(Color3.fromRGB(48, 128, 86), Color3.fromRGB(30, 82, 54), Color3.fromRGB(18, 48, 32), "EQUIPADO", false)
		else
			currentActionFn = function()
				Remotes.Get("EquipItem"):FireServer({ Kind = "Weapon", ItemId = itemId })
			end
			actionBtn.SetTheme(Color3.fromRGB(246, 188, 48), Color3.fromRGB(184, 118, 18), Color3.fromRGB(102, 62, 10), "EQUIPAR ARMA", true)
		end

		previewModel = cloneRealWeaponModel(itemId)
		tiltDiagonal = true
	elseif tab == "Armors" then
		local aDef = ARMOR_CATALOG[itemId] or ARMOR_CATALOG.PeregrinoParamo
		local al = getArmorLevel(itemId)
		local effA = CombatBalanceConfig.ComputeEffectiveArmorStats(
			{ MaxHPBonus = aDef.BonusHP, DefenseBonus = aDef.BonusDefPct / 100 },
			al.Tier,
			al.Sub
		)
		theme = RARITY_THEMES[aDef.Rarity]
		local lvlTag = if effA.IsMax then " [MÁX 5.0]" else ("  Nvl " .. effA.LevelLabel)
		inspNameLbl.Text = aDef.Name .. lvlTag
		descLbl.Text = aDef.Description

		setStatBar(1, true, "VIDA EXTRA", math.max(0.08, effA.MaxHPBonus / 340), "+" .. tostring(effA.MaxHPBonus) .. " HP", Color3.fromRGB(239, 68, 68), Color3.fromRGB(165, 28, 28))
		setStatBar(2, true, "DEFENSA", math.max(0.08, (effA.DefenseBonus * 100) / 36), string.format("+%.1f%%", effA.DefenseBonus * 100), Color3.fromRGB(59, 130, 246), Color3.fromRGB(30, 64, 175))
		setStatBar(3, false, "", 0, "", Color3.new(), Color3.new())

		shopHintLbl.Text = "Mejora armaduras (1.0 → 5.0) en la Tienda de Armaduras"
		shopHintLbl.Visible = true

		local isEq = (tostring(invData.EquippedArmor or "PeregrinoParamo") == itemId)
		if isEq then
			currentActionFn = nil
			actionBtn.SetTheme(Color3.fromRGB(48, 128, 86), Color3.fromRGB(30, 82, 54), Color3.fromRGB(18, 48, 32), "EQUIPADO", false)
		else
			currentActionFn = function()
				Remotes.Get("EquipItem"):FireServer({ Kind = "Armor", ItemId = itemId })
			end
			actionBtn.SetTheme(Color3.fromRGB(246, 188, 48), Color3.fromRGB(184, 118, 18), Color3.fromRGB(102, 62, 10), "EQUIPAR ARMADURA", true)
		end

		previewModel = buildProceduralArmorModel(aDef)
	elseif tab == "Potions" then
		shopHintLbl.Visible = false
		local pDef = POTION_CATALOG[1]
		for _, p in ipairs(POTION_CATALOG) do
			if p.Id == itemId then pDef = p break end
		end
		theme = RARITY_THEMES[pDef.Rarity]
		local pots = if type(invData.Potions) == "table" then invData.Potions else {}
		local qty = tonumber(pots[pDef.Id]) or 0

		inspNameLbl.Text = pDef.Name
		descLbl.Text = pDef.Description
		setStatBar(1, true, pDef.PowerLabel, pDef.PowerValue / pDef.PowerMax, pDef.PowerText, Color3.fromRGB(239, 68, 68), Color3.fromRGB(165, 28, 28))
		setStatBar(2, true, "EN MOCHILA", math.min(1, qty / 10), "x" .. tostring(qty), Color3.fromRGB(34, 197, 94), Color3.fromRGB(21, 128, 61))
		setStatBar(3, false, "", 0, "", Color3.new(), Color3.new())

		if qty > 0 then
			currentActionFn = function()
				Remotes.Get("EquipItem"):FireServer({ Kind = "Potion", ItemId = pDef.Id })
			end
			actionBtn.SetTheme(Color3.fromRGB(34, 197, 94), Color3.fromRGB(21, 128, 61), Color3.fromRGB(12, 74, 36), "USAR POCIÓN", true)
		else
			currentActionFn = nil
			actionBtn.SetTheme(Color3.fromRGB(72, 72, 86), Color3.fromRGB(48, 48, 60), Color3.fromRGB(28, 28, 38), "SIN EXISTENCIAS", false)
		end

		previewModel = buildProceduralPotionModel(pDef)
	else
		shopHintLbl.Visible = false
		local mDef = MATERIAL_CATALOG[1]
		for _, m in ipairs(MATERIAL_CATALOG) do
			if m.Id == itemId then mDef = m break end
		end
		theme = RARITY_THEMES[mDef.Rarity]
		local mats = if type(invData.Materials) == "table" then invData.Materials else {}
		local qty = 0
		if mDef.Id == "LlaveBasilica" then
			local hasKey = invData.HasLanternKey == true
				or (type(invData.KeyItems) == "table" and invData.KeyItems.LlaveBasilica == true)
				or player:GetAttribute("HasLanternKey") == true
				or player:GetAttribute("HasBasilicaKey") == true
			qty = if hasKey then 1 else 0
		else
			qty = tonumber(mats[mDef.Id]) or 0
		end

		inspNameLbl.Text = mDef.Name
		descLbl.Text = mDef.Description .. "  •  Origen: " .. mDef.SourceText
		setStatBar(1, true, "CANTIDAD", math.min(1, qty / (if mDef.Id == "LlaveBasilica" then 1 else 10)), "x" .. tostring(qty), Color3.fromRGB(245, 185, 38), Color3.fromRGB(168, 102, 14))
		setStatBar(2, true, if mDef.Id == "LlaveBasilica" then "OBJETO CLAVE" else "RANGO FORJA", 0.85, theme.Label, theme.Top, theme.Bottom)
		setStatBar(3, false, "", 0, "", Color3.new(), Color3.new())

		currentActionFn = nil
		local btnTxt = if mDef.Id == "LlaveBasilica" then (if qty > 0 then "LLAVE EN POSESIÓN" else "BLOQUEADA") else "USAR EN TIENDAS"
		actionBtn.SetTheme(Color3.fromRGB(78, 72, 92), Color3.fromRGB(50, 46, 62), Color3.fromRGB(28, 26, 38), btnTxt, false)

		previewModel = buildProceduralMaterialModel(mDef)
	end

	-- Aplicar colores de rareza al inspector y montar modelo giratorio
	rarityPill.BackgroundColor3 = theme.Top
	rarityLbl.Text = theme.Label
	stageGrad.Color = ColorSequence.new(theme.Top, theme.Bottom)
	stageStroke.Color = theme.Border
	inspectorStroke.Color = theme.Border

	inspectorModel = nil
	spinAngle = 0
	if previewModel then
		local mounted = mountModelInViewport(inspectorVP, previewModel, theme.Light, tiltDiagonal)
		inspectorModel = mounted
		inspectorBaseCF = mounted:GetPivot()
	else
		inspectorVP:ClearAllChildren()
	end
end

-- ============================================================================
-- CONSTRUCCIÓN DE TARJETAS VISUALES 3D EN LA CUADRÍCULA
-- ============================================================================
local cardStrokesById: { [string]: { Stroke: UIStroke, BaseColor: Color3 } } = {}

local function highlightSelectedCard()
	for id, info in pairs(cardStrokesById) do
		if id == selectedItemId then
			info.Stroke.Color = Color3.fromRGB(255, 224, 92)
			info.Stroke.Thickness = 3.2
		else
			info.Stroke.Color = info.BaseColor
			info.Stroke.Thickness = 2.0
		end
	end
end

local function createItemCard(
	order: number,
	itemId: string,
	shortTitle: string,
	theme: RarityTheme,
	isEquipped: boolean,
	qtyCount: number?,
	previewModel: Model?,
	tiltDiagonal: boolean,
	levelBadgeText: string?
)
	local card = Instance.new("TextButton")
	card.Name = "Card_" .. itemId
	card.LayoutOrder = order
	card.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	card.BorderSizePixel = 0
	card.AutoButtonColor = false
	card.ClipsDescendants = true
	card.Text = ""
	card.ZIndex = 15
	card.Parent = gridScroll
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)

	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(theme.Top, theme.Bottom)
	grad.Rotation = 90
	grad.Parent = card

	local stroke = addBorderStroke(card, theme.Border, 2.0)
	cardStrokesById[itemId] = { Stroke = stroke, BaseColor = theme.Border }

	-- Viewport 3D dentro de la tarjeta
	local vp = Instance.new("ViewportFrame")
	vp.Name = "ItemViewport3D"
	vp.Size = UDim2.new(1, -6, 1, -28)
	vp.Position = UDim2.new(0, 3, 0, 3)
	vp.BackgroundTransparency = 1
	vp.ZIndex = 16
	vp.Parent = card
	if previewModel then
		mountModelInViewport(vp, previewModel, theme.Light, tiltDiagonal)
	end

	-- Franja inferior oscura con nombre corto
	local nameBar = Instance.new("Frame")
	nameBar.Size = UDim2.new(1, 0, 0, 28)
	nameBar.Position = UDim2.new(0, 0, 1, -28)
	nameBar.BackgroundColor3 = Color3.fromRGB(10, 10, 16)
	nameBar.BackgroundTransparency = 0.22
	nameBar.BorderSizePixel = 0
	nameBar.ZIndex = 17
	nameBar.Parent = card

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, -8, 1, 0)
	nameLbl.Position = UDim2.new(0, 4, 0, 0)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.FredokaOne
	nameLbl.TextSize = 13
	nameLbl.TextColor3 = Color3.fromRGB(252, 248, 238)
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl.Text = shortTitle
	nameLbl.ZIndex = 18
	nameLbl.Parent = nameBar
	addTextStroke(nameLbl, 1.4)

	-- Insignia de nivel de forja arriba a la izquierda (armas: Nvl 1.0 .. MÁX 5.0)
	if levelBadgeText and levelBadgeText ~= "" then
		local isMax = string.find(levelBadgeText, "5.0", 1, true) ~= nil
		local lBadge = Instance.new("TextLabel")
		lBadge.Size = UDim2.new(0, if isMax then 52 else 36, 0, 18)
		lBadge.Position = UDim2.new(0, 4, 0, 4)
		lBadge.BackgroundColor3 = if isMax then Color3.fromRGB(218, 152, 24) else Color3.fromRGB(16, 16, 24)
		lBadge.BackgroundTransparency = if isMax then 0 else 0.14
		lBadge.BorderSizePixel = 0
		lBadge.Font = Enum.Font.FredokaOne
		lBadge.TextSize = 10
		lBadge.TextColor3 = if isMax then Color3.fromRGB(255, 252, 232) else Color3.fromRGB(255, 224, 112)
		lBadge.Text = levelBadgeText
		lBadge.ZIndex = 19
		lBadge.Parent = card
		Instance.new("UICorner", lBadge).CornerRadius = UDim.new(0, 5)
		addBorderStroke(lBadge, Color3.fromRGB(10, 10, 14), 1.4)
		addTextStroke(lBadge, 1.2)
	end

	-- Insignia EQUIPADO arriba a la derecha
	if isEquipped then
		local eqBadge = Instance.new("TextLabel")
		eqBadge.Size = UDim2.new(0, 68, 0, 18)
		eqBadge.Position = UDim2.new(1, -72, 0, 4)
		eqBadge.BackgroundColor3 = Color3.fromRGB(34, 197, 94)
		eqBadge.BorderSizePixel = 0
		eqBadge.Font = Enum.Font.FredokaOne
		eqBadge.TextSize = 10
		eqBadge.TextColor3 = Color3.fromRGB(255, 255, 255)
		eqBadge.Text = "EQUIPADO"
		eqBadge.ZIndex = 19
		eqBadge.Parent = card
		Instance.new("UICorner", eqBadge).CornerRadius = UDim.new(0, 5)
		addBorderStroke(eqBadge, Color3.fromRGB(10, 10, 14), 1.4)
		addTextStroke(eqBadge, 1.2)
	end

	-- Insignia de cantidad xN abajo a la derecha (pociones y materiales)
	if qtyCount ~= nil then
		local qtyBadge = Instance.new("TextLabel")
		qtyBadge.Size = UDim2.new(0, 34, 0, 18)
		qtyBadge.Position = UDim2.new(1, -38, 1, -48)
		qtyBadge.BackgroundColor3 = Color3.fromRGB(16, 16, 24)
		qtyBadge.BackgroundTransparency = 0.12
		qtyBadge.BorderSizePixel = 0
		qtyBadge.Font = Enum.Font.FredokaOne
		qtyBadge.TextSize = 12
		qtyBadge.TextColor3 = if qtyCount > 0 then Color3.fromRGB(255, 224, 98) else Color3.fromRGB(150, 148, 160)
		qtyBadge.Text = "x" .. tostring(qtyCount)
		qtyBadge.ZIndex = 19
		qtyBadge.Parent = card
		Instance.new("UICorner", qtyBadge).CornerRadius = UDim.new(0, 5)
		addBorderStroke(qtyBadge, Color3.fromRGB(10, 10, 14), 1.4)
		addTextStroke(qtyBadge, 1.2)
	end

	card.MouseButton1Click:Connect(function()
		inspectItem(activeTab, itemId)
		highlightSelectedCard()
	end)
end

renderAll = function()
	headerCoinsLbl.Text = formatNumber(tonumber(invData.Coins) or 0)

	for _, c in ipairs(gridScroll:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	table.clear(cardStrokesById)

	local firstId: string? = nil

	if activeTab == "Weapons" then
		local eqW = tostring(invData.EquippedWeapon or "EstoqueColonial")
		local ownedW = if type(invData.OwnedWeapons) == "table" then invData.OwnedWeapons else { "EstoqueColonial" }
		for i, wId in ipairs(ownedW) do
			local idStr = tostring(wId)
			local wDef = WeaponConfig.Get(idStr)
			local theme = RARITY_THEMES[resolveWeaponRarity(wDef)]
			if not firstId then firstId = idStr end
			if idStr == eqW and selectedItemId == "" then
				selectedItemId = idStr
			end
			local shortName = string.gsub(wDef.DisplayName, " de la ", " ")
			local wl = getWeaponLevel(idStr)
			local badgeTxt = if wl.Tier >= 5 then "MÁX 5.0" else CombatBalanceConfig.FormatWeaponLevel(wl.Tier, wl.Sub)
			createItemCard(i, idStr, shortName, theme, idStr == eqW, nil, cloneRealWeaponModel(idStr), true, badgeTxt)
		end
	elseif activeTab == "Armors" then
		local eqA = tostring(invData.EquippedArmor or "PeregrinoParamo")
		local ownedA = if type(invData.OwnedArmors) == "table" then invData.OwnedArmors else { "PeregrinoParamo" }
		for i, aId in ipairs(ownedA) do
			local idStr = tostring(aId)
			local aDef = ARMOR_CATALOG[idStr] or ARMOR_CATALOG.PeregrinoParamo
			local theme = RARITY_THEMES[aDef.Rarity]
			if not firstId then firstId = idStr end
			if idStr == eqA and selectedItemId == "" then
				selectedItemId = idStr
			end
			local al = getArmorLevel(idStr)
			local badgeTxt = if al.Tier >= 5 then "MÁX 5.0" else CombatBalanceConfig.FormatEquipmentLevel(al.Tier, al.Sub)
			createItemCard(i, idStr, aDef.ShortName, theme, idStr == eqA, nil, buildProceduralArmorModel(aDef), false, badgeTxt)
		end
	elseif activeTab == "Potions" then
		local pots = if type(invData.Potions) == "table" then invData.Potions else {}
		for i, pDef in ipairs(POTION_CATALOG) do
			local qty = tonumber(pots[pDef.Id]) or 0
			if not firstId then firstId = pDef.Id end
			createItemCard(i, pDef.Id, pDef.ShortName, RARITY_THEMES[pDef.Rarity], false, qty, buildProceduralPotionModel(pDef), false)
		end
	else
		local mats = if type(invData.Materials) == "table" then invData.Materials else {}
		for i, mDef in ipairs(MATERIAL_CATALOG) do
			local qty = 0
			if mDef.Id == "LlaveBasilica" then
				local hasKey = invData.HasLanternKey == true
					or (type(invData.KeyItems) == "table" and invData.KeyItems.LlaveBasilica == true)
					or player:GetAttribute("HasLanternKey") == true
					or player:GetAttribute("HasBasilicaKey") == true
				qty = if hasKey then 1 else 0
			else
				qty = tonumber(mats[mDef.Id]) or 0
			end
			if not firstId then firstId = mDef.Id end
			createItemCard(i, mDef.Id, mDef.ShortName, RARITY_THEMES[mDef.Rarity], false, qty, buildProceduralMaterialModel(mDef), false)
		end
	end

	if selectedItemId == "" or not cardStrokesById[selectedItemId] then
		selectedItemId = firstId or ""
	end
	if selectedItemId ~= "" then
		inspectItem(activeTab, selectedItemId)
		highlightSelectedCard()
	end
end

-- Sincronización en tiempo real con DataStoreManager vía InventoryUpdate + leaderstats.Coins
Remotes.Get("InventoryUpdate").OnClientEvent:Connect(function(payload: any)
	if type(payload) == "table" then
		invData = payload
		renderAll()
	end
end)

task.spawn(function()
	local ls = player:WaitForChild("leaderstats", 10)
	local cVal = ls and ls:WaitForChild("Coins", 5)
	if cVal and cVal:IsA("IntValue") then
		invData.Coins = cVal.Value
		headerCoinsLbl.Text = formatNumber(cVal.Value)
		cVal.Changed:Connect(function(v: number)
			invData.Coins = v
			headerCoinsLbl.Text = formatNumber(v)
		end)
	end
end)

-- Render inicial con datos base
renderAll()

-- ============================================================================
-- SINCRONIZACIÓN BIDIRECCIONAL CON ActiveMenuPanel + TECLA [B]
-- ============================================================================
local openTween: Tween? = nil
local function applyPanelVisibility(show: boolean)
	if show then
		renderAll()
		panel.Visible = true
		if openTween then openTween:Cancel() end
		panelScale.Scale = 0.92
		openTween = TweenService:Create(panelScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1,
		})
		openTween:Play()
	else
		panel.Visible = false
	end
end

local function syncFromAttribute()
	local isInv = (tostring(player:GetAttribute("ActiveMenuPanel") or "") == "Inventory")
	if panel.Visible ~= isInv then
		applyPanelVisibility(isInv)
	end
end

player:GetAttributeChangedSignal("ActiveMenuPanel"):Connect(syncFromAttribute)
syncFromAttribute()

UserInputService.InputBegan:Connect(function(input: InputObject)
	if UserInputService:GetFocusedTextBox() or player:GetAttribute("TitleScreenActive") == true then
		return
	end
	if input.KeyCode == Enum.KeyCode.B then
		local active = tostring(player:GetAttribute("ActiveMenuPanel") or "")
		player:SetAttribute("ActiveMenuPanel", if active == "Inventory" then "" else "Inventory")
	elseif input.KeyCode == Enum.KeyCode.Escape and panel.Visible then
		player:SetAttribute("ActiveMenuPanel", "")
	end
end)
