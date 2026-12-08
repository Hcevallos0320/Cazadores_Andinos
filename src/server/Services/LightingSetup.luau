--!strict
-- LightingSetup.luau — Noche Andina con Luz de Luna Llena legible (cero negros absolutos)
-- Idéntico a default.project.json y fix_lighting_and_gate.luau para que al dar Play nunca se oscurezca.

local Lighting = game:GetService("Lighting")

local LightingSetup = {}

function LightingSetup.Apply()
	-- Eliminar/desactivar cualquier ColorCorrectionEffect viejo que oscurezca o suba el contraste
	for _, child in ipairs(Lighting:GetChildren()) do
		if child:IsA("ColorCorrectionEffect") then
			child.Enabled = false
			child.Brightness = 0
			child.Contrast = 0
			child.Saturation = 0
		end
	end

	Lighting.ClockTime = 21.5
	Lighting.Brightness = 2.6
	Lighting.Ambient = Color3.fromRGB(85, 95, 120)
	Lighting.OutdoorAmbient = Color3.fromRGB(105, 120, 150)
	Lighting.ColorShift_Top = Color3.fromRGB(130, 155, 210)
	Lighting.ColorShift_Bottom = Color3.fromRGB(56, 64, 86)
	Lighting.EnvironmentDiffuseScale = 0.85
	Lighting.EnvironmentSpecularScale = 0.7
	Lighting.ExposureCompensation = 0.35
	Lighting.GlobalShadows = true

	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmo then
		atmo = Instance.new("Atmosphere")
		atmo.Name = "Atmosphere"
		atmo.Parent = Lighting
	end
	atmo.Density = 0.22
	atmo.Offset = 0.35
	atmo.Color = Color3.fromRGB(70, 90, 130)
	atmo.Decay = Color3.fromRGB(35, 45, 70)
	atmo.Glare = 0.12
	atmo.Haze = 1.3
end

return LightingSetup
