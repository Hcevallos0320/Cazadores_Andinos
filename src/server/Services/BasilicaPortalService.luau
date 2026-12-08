--!strict
-- BasilicaPortalService.luau — Portal interactivo Exterior <-> Workspace.BasilicaInteriorChamber
-- Incluye ProximityPrompt en portón exterior (MaxActivationDistance = 14), portón interior de salida,
-- marcador en CatacombsGateTrigger y parpadeo orgánico de velas.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local BasilicaPortalService = {}
local teleportDebounce: { [Player]: number } = {}

local function getChamber(): Instance?
	return Workspace:FindFirstChild("BasilicaInteriorChamber") or Workspace:FindFirstChild("BasilicaInteriorZone")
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

local function teleportWithFade(player: Player, targetCF: CFrame, entering: boolean, titleText: string)
	local now = os.clock()
	if now - (teleportDebounce[player] or 0) < 1.5 then
		return
	end
	teleportDebounce[player] = now

	Remotes.Get("BasilicaTransition"):FireClient(player, {
		Entering = entering,
		Title = titleText,
	})

	task.delay(0.42, function()
		pcall(function()
			player:RequestStreamAroundAsync(targetCF.Position, 3)
		end)
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and root.Parent then
			root.AssemblyLinearVelocity = Vector3.zero
			char:PivotTo(targetCF)
		end
	end)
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
		enterPrompt.Parent = extAnchor

		enterPrompt.Triggered:Connect(function(player: Player)
			local ch = getChamber()
			local spawnMarker = ch and ch:FindFirstChild("InteriorEntranceSpawn") :: BasePart?
			if spawnMarker then
				teleportWithFade(player, spawnMarker.CFrame, true, "LA BASÍLICA DEL VOTO NACIONAL — NAVE CENTRAL")
			else
				Remotes.Get("VendorNotify"):FireClient(player, {
					Text = "Ejecuta SetupBasilicaInterior en Studio para montar el interior.",
					Success = false,
				})
			end
		end)
	end

	-- 2. Portón Interior de Salida -> "Salir a la Plaza" + Catacumbas + Parpadeo de Velas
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
			exitPrompt.Parent = exitAnchor

			exitPrompt.Triggered:Connect(function(player: Player)
				teleportWithFade(player, extReturnCF, false, "PLAZA DE LA BASÍLICA")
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
			catPrompt.ActionText = "Descender a las Catacumbas — Guarida del Jefe (Próximamente)"
			catPrompt.KeyboardKeyCode = Enum.KeyCode.E
			catPrompt.HoldDuration = 0
			catPrompt.MaxActivationDistance = 12
			catPrompt.RequiresLineOfSight = false
			catPrompt.Parent = catTrigger

			catPrompt.Triggered:Connect(function(player: Player)
				Remotes.Get("VendorNotify"):FireClient(player, {
					Text = "El sello de las Catacumbas aún palpita... La Guarida del Jefe se abrirá pronto.",
					Success = true,
				})
			end)
		end

		startCandleFlicker(chamber)
		print("[BasilicaPortalService] Portal Exterior <-> BasilicaInteriorChamber activo (MaxActivationDistance = 14).")
	end
end

return BasilicaPortalService
