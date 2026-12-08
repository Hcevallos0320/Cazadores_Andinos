--!strict
-- tools/studio/fix_basilica_doors.luau
-- Corrección quirúrgica: centra matemáticamente y redondea (arco semicircular con Cylinder) los 3 portones
-- de madera de 01_Basilica usando las proporciones exactas de tools/blender/build_01_basilica.py.
-- NO toca el terreno, río, tiendas ni luces.

local Workspace = game:GetService("Workspace")

local staticWorld = Workspace:FindFirstChild("StaticWorld") or Workspace
local oldDoors = staticWorld:FindFirstChild("BasilicaDoors") or Workspace:FindFirstChild("BasilicaDoors", true)
if oldDoors then
	oldDoors:Destroy()
end

local basilica = staticWorld:FindFirstChild("01_Basilica") or Workspace:FindFirstChild("01_Basilica", true)
assert(basilica and basilica:IsA("Model"), "[FixDoors] No se encontró 01_Basilica en Workspace.")

local facade = basilica:FindFirstChild("Basilica_MainFacade", true)
local fCF: CFrame, fSz: Vector3
if facade and facade:IsA("Model") then
	fCF, fSz = facade:GetBoundingBox()
elseif facade and facade:IsA("BasePart") then
	fCF, fSz = facade.CFrame, facade.Size
else
	fCF, fSz = basilica:GetBoundingBox()
end

local centerX = fCF.Position.X
local baseY = fCF.Position.Y - fSz.Y * 0.5
local frontZ = fCF.Position.Z + fSz.Z * 0.5

local doors = Instance.new("Model")
doors.Name = "BasilicaDoors"
doors.Parent = staticWorld

local woodCol = Color3.fromRGB(72, 42, 24)
local trimWood = Color3.fromRGB(46, 26, 15)
local bronze = Color3.fromRGB(155, 125, 72)
local iron = Color3.fromRGB(34, 36, 42)

local function makePart(name: string, size: Vector3, cf: CFrame, col: Color3, mat: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = col
	p.Material = mat
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = doors
	return p
end

local function buildArchedDoor(tag: string, xPos: number, zPos: number, doorW: number, rectH: number)
	local depth = 1.5
	local archRadius = doorW * 0.5
	local totalH = rectH + archRadius

	-- 1. Cuerpo inferior rectangular de madera colonial café oscuro
	makePart(tag .. "_Body", Vector3.new(doorW, rectH, depth), CFrame.new(xPos, baseY + rectH * 0.5, zPos), woodCol, Enum.Material.WoodPlanks)

	-- 2. Remate superior semicircular redondeado (Cylinder rotado 90° en Y -> cara circular al frente +Z)
	makePart(
		tag .. "_ArchTop",
		Vector3.new(depth, doorW, doorW),
		CFrame.new(xPos, baseY + rectH, zPos) * CFrame.Angles(0, math.rad(90), 0),
		woodCol,
		Enum.Material.WoodPlanks,
		Enum.PartType.Cylinder
	)

	-- 3. Línea divisoria central oscura de doble hoja hasta la cima del arco
	makePart(
		tag .. "_CenterDivider",
		Vector3.new(0.55, totalH - 0.3, depth + 0.25),
		CFrame.new(xPos, baseY + (totalH - 0.3) * 0.5, zPos + 0.08),
		trimWood,
		Enum.Material.Wood
	)

	-- 4. Bandas horizontales de hierro forjado dentro del tramo rectangular
	for _, frac in ipairs({ 0.22, 0.58, 0.90 }) do
		makePart(
			tag .. "_IronBand",
			Vector3.new(doorW - 0.6, 0.52, depth + 0.2),
			CFrame.new(xPos, baseY + rectH * frac, zPos + 0.06),
			iron,
			Enum.Material.Metal
		)
	end

	-- 5. Placas y manijas simétricas de bronce envejecido en ambas hojas
	local handleOff = doorW * 0.14
	for _, side in ipairs({ -1, 1 }) do
		makePart(tag .. "_BronzePlate", Vector3.new(1.0, 1.9, 0.3), CFrame.new(xPos + side * handleOff, baseY + rectH * 0.45, zPos + depth * 0.5 + 0.12), bronze, Enum.Material.Metal)
		makePart(tag .. "_BronzeHandle", Vector3.new(0.85, 0.85, 0.45), CFrame.new(xPos + side * handleOff, baseY + rectH * 0.42, zPos + depth * 0.5 + 0.34), bronze, Enum.Material.Metal, Enum.PartType.Ball)
	end
end

-- Proporciones exactas de tools/blender/build_01_basilica.py respecto a Basilica_MainFacade:
--   Ancho fachada = 20.0 | Portales laterales en X = ±7.6 (0.380 * W)
--   Ancho central = 4.05 (0.202 * W) | Ancho lateral = 2.88 (0.144 * W)
--   Profundidad al ras dentro del nicho: central = frontZ - 0.225 * D | laterales = frontZ - 0.175 * D
local sideOffsetX = fSz.X * 0.380
local centerW = fSz.X * 0.202
local sideW = fSz.X * 0.144
local centerRectH = fSz.Y * 0.122
local sideRectH = fSz.Y * 0.105
local centerZ = frontZ - fSz.Z * 0.225
local sideZ = frontZ - fSz.Z * 0.175

buildArchedDoor("BasilicaDoor_Center", centerX, centerZ, centerW, centerRectH)
buildArchedDoor("BasilicaDoor_Left", centerX - sideOffsetX, sideZ, sideW, sideRectH)
buildArchedDoor("BasilicaDoor_Right", centerX + sideOffsetX, sideZ, sideW, sideRectH)

print(
	string.format(
		"[FixDoors] 3 portones arqueados centrados: Central X=%.1f (W=%.1f) | Laterales X=±%.1f (W=%.1f) | Z=%.1f/%.1f",
		centerX,
		centerW,
		sideOffsetX,
		sideW,
		centerZ,
		sideZ
	)
)
