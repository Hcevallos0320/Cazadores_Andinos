--!strict
-- GameLoop.luau — Protección de Workspace.StaticWorld (Basílica) y estado de jugadores

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local GameLoop = {}

type PlayerStats = {
	Coins: number,
	Kills: number,
}

local playerStats: { [Player]: PlayerStats } = {}

local function styleBasilicaIfUncolored(basilica: Instance)
	local map: { [string]: { Color: Color3, Mat: Enum.Material } } = {
		Basilica_PlinthAndStairs = { Color = Color3.fromRGB(68, 66, 70), Mat = Enum.Material.Cobblestone },
		Basilica_MainFacade = { Color = Color3.fromRGB(138, 130, 118), Mat = Enum.Material.Sandstone },
		Basilica_Tower_Left = { Color = Color3.fromRGB(146, 138, 124), Mat = Enum.Material.Sandstone },
		Basilica_Tower_Right = { Color = Color3.fromRGB(146, 138, 124), Mat = Enum.Material.Sandstone },
		Basilica_NaveAndButtresses = { Color = Color3.fromRGB(122, 116, 108), Mat = Enum.Material.Slate },
		Basilica_CentralTower = { Color = Color3.fromRGB(49, 70, 75), Mat = Enum.Material.Metal },
		Basilica_WindowsEmissive = { Color = Color3.fromRGB(212, 147, 62), Mat = Enum.Material.Neon },
		Basilica_GargoylesAndDetails = { Color = Color3.fromRGB(155, 125, 72), Mat = Enum.Material.Metal },
	}
	for _, d in ipairs(basilica:GetDescendants()) do
		if d:IsA("BasePart") and not d:FindFirstChildOfClass("SurfaceAppearance") then
			local key = d.Name
			if not map[key] and d.Parent then
				key = d.Parent.Name
			end
			local st = map[key]
			if st then
				d.Color = st.Color
				d.Material = st.Mat
			else
				d.Color = Color3.fromRGB(138, 130, 118)
				d.Material = Enum.Material.Sandstone
			end
		end
	end
end

-- Centra, orienta de frente hacia el SpawnLocation (+Z) y despeja los laterales junto a 01_Basilica
function GameLoop.AlignBasilicaToPlaza(basilica: Model)
	local plaza = Workspace:FindFirstChild("World") and Workspace.World:FindFirstChild("PlazaColonial")
	local centerX = 0.0
	local fountainZ = 0.0
	if plaza then
		local fountain = plaza:FindFirstChild("Fuente_Colonial", true)
			or plaza:FindFirstChild("Fuente_Base", true)
			or plaza:FindFirstChild("Espejo_Agua_Colonial", true)
		if fountain and fountain:IsA("BasePart") then
			centerX = fountain.Position.X
			fountainZ = fountain.Position.Z
		end

		-- Despejar bloques/fachadas laterales que invaden la zona norte junto a la Basílica (Z < -36)
		for _, child in ipairs(plaza:GetChildren()) do
			local lower = string.lower(child.Name)
			local isProtected = string.find(lower, "suelo", 1, true)
				or string.find(lower, "pavimento", 1, true)
				or string.find(lower, "fuente", 1, true)
				or string.find(lower, "spawn", 1, true)
				or string.find(lower, "adoquin", 1, true)
				or string.find(lower, "piso", 1, true)
				or string.find(lower, "base", 1, true)
			if not isProtected then
				local posZ: number? = nil
				if child:IsA("BasePart") then
					posZ = child.Position.Z
				elseif child:IsA("Model") then
					local cCF = child:GetBoundingBox()
					posZ = cCF.Position.Z
				end
				-- Eliminar muros/techos de fondo o casas laterales que estorban frente/junto a la Basílica
				if string.find(lower, "iglesia", 1, true) or string.find(lower, "fachada_norte", 1, true) or (posZ and posZ < -42) then
					child:Destroy()
				end
			end
		end
	end

	-- Escalar a ~215 studs de altura monumental si llegó en metros (~65 studs)
	local _, rawSize = basilica:GetBoundingBox()
	if rawSize.Y > 5 and rawSize.Y < 130 then
		basilica:ScaleTo(215.0 / rawSize.Y)
	end

	-- Auto-detectar si la fachada principal (torres gemelas) está dando la espalda (-Z) y rotar 180° hacia +Z (SpawnLocation)
	local preCF = basilica:GetBoundingBox()
	local facade = basilica:FindFirstChild("Basilica_MainFacade", true)
		or basilica:FindFirstChild("Basilica_Tower_Left", true)
	if facade then
		local facadeZ: number? = nil
		if facade:IsA("BasePart") then
			facadeZ = facade.Position.Z
		elseif facade:IsA("Model") then
			facadeZ = facade:GetBoundingBox().Position.Z
		end
		if facadeZ and facadeZ < preCF.Position.Z then
			local piv = basilica:GetPivot()
			basilica:PivotTo(CFrame.new(piv.Position) * CFrame.Angles(0, math.pi, 0) * (piv - piv.Position))
		end
	end

	-- Calcular BoundingBox real y alinear: centro exacto X = centerX, base MinY = 0.0, frente frontal MaxZ = fountainZ - 54
	local bCF, bSize = basilica:GetBoundingBox()
	local minY = bCF.Position.Y - (bSize.Y * 0.5)
	local frontMaxZ = bCF.Position.Z + (bSize.Z * 0.5)
	local desiredFrontZ = fountainZ - 54.0 -- Deja ~42 studs despejados entre la fuente (Z=-12) y el primer escalón

	local offset = Vector3.new(centerX - bCF.Position.X, 0.0 - minY, desiredFrontZ - frontMaxZ)
	basilica:PivotTo(basilica:GetPivot() + offset)
end

-- Protege los modelos estáticos importados (como la Basílica en Workspace.StaticWorld)
-- PROHIBIDO destruir o limpiar StaticWorld o ReplicatedStorage.Assets en runtime.
function GameLoop.ProtectStaticWorld()
	local staticWorld = Workspace:FindFirstChild("StaticWorld")
	if not staticWorld then
		local f = Instance.new("Folder")
		f.Name = "StaticWorld"
		f.Parent = Workspace
		staticWorld = f
	end

	-- Buscar 01_Basilica en StaticWorld, Workspace.World o Workspace (sin borrarla jamás)
	local basilica: Instance? = staticWorld:FindFirstChild("01_Basilica")
	local world = Workspace:FindFirstChild("World")
	if not basilica and world then
		basilica = world:FindFirstChild("01_Basilica")
	end
	if not basilica then
		basilica = Workspace:FindFirstChild("01_Basilica")
	end

	if basilica then
		basilica.Parent = staticWorld
		if basilica:IsA("Model") then
			basilica.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
			for _, d in ipairs(basilica:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = true
				end
			end
			GameLoop.AlignBasilicaToPlaza(basilica)
		end

		styleBasilicaIfUncolored(basilica)

		if world then
			local oldBlockChurch = world:FindFirstChild("FachadaIglesia")
			if oldBlockChurch then
				oldBlockChurch:Destroy()
			end
		end
		print("[GameLoop] 01_Basilica centrada en X=0, reculada a 42 studs de la fuente y protegida en Workspace.StaticWorld.")
	else
		warn("[GameLoop] Aviso: Coloca 01_Basilica dentro de Workspace.StaticWorld para protegerla permanentemente.")
	end
end

-- Elimina montañas/siluetas oscuras de fondo detrás de la Basílica sin tocar 01_Basilica, casas ni farolas
function GameLoop.RemoveRearMountainBackdrop(): number
	local removed = 0
	local protectedNames = {
		StaticWorld = true,
		["01_Basilica"] = true,
		PlazaLanterns = true,
		Vendors = true,
		Enemies = true,
		Camera = true,
		Terrain = true,
	}

	local function isMountainKeyword(name: string): boolean
		local l = string.lower(name)
		return string.find(l, "monta", 1, true) ~= nil
			or string.find(l, "pichincha", 1, true) ~= nil
			or string.find(l, "cerro", 1, true) ~= nil
			or string.find(l, "volcan", 1, true) ~= nil
			or string.find(l, "cordillera", 1, true) ~= nil
			or string.find(l, "panecillo", 1, true) ~= nil
			or string.find(l, "mountain", 1, true) ~= nil
			or string.find(l, "backdrop", 1, true) ~= nil
			or string.find(l, "telon", 1, true) ~= nil
			or string.find(l, "silueta", 1, true) ~= nil
			or string.find(l, "fachadaiglesia", 1, true) ~= nil
	end

	local function scanContainer(container: Instance)
		for _, child in ipairs(container:GetChildren()) do
			if protectedNames[child.Name] then
				continue
			end
			if isMountainKeyword(child.Name) then
				child:Destroy()
				removed += 1
				continue
			end
			-- También detectar bloques gigantes oscuros flotando/colocados detrás de la Basílica (Z < -95 y altura > 40)
			if child:IsA("BasePart") then
				if child.Position.Z < -95 and (child.Size.Y > 40 or child.Size.X > 160) then
					child:Destroy()
					removed += 1
				end
			elseif child:IsA("Model") and child.Name ~= "PlazaColonial" and child.Name ~= "01_Basilica" then
				local ok, cf, sz = pcall(function()
					return child:GetBoundingBox()
				end)
				if ok and cf and sz and cf.Position.Z < -115 and (sz.Y > 55 or sz.X > 180) then
					child:Destroy()
					removed += 1
				end
			end
		end
	end

	scanContainer(Workspace)
	local world = Workspace:FindFirstChild("World")
	if world then
		scanContainer(world)
		local plaza = world:FindFirstChild("PlazaColonial")
		if plaza then
			for _, child in ipairs(plaza:GetChildren()) do
				if isMountainKeyword(child.Name) then
					child:Destroy()
					removed += 1
				end
			end
		end
	end

	if removed > 0 then
		print(string.format("[GameLoop] %d estructura(s) de montaña/fondo detrás de la Basílica eliminadas.", removed))
	end
	return removed
end

-- Ordena las 3 tiendas en Workspace.StaticWorld formando el Paseo Comercial Seguro (Z = +82 mirando hacia la plaza)
-- y coloca a los 3 vendedores en Workspace.Vendors justo detrás de su mostrador mirando hacia la puerta.
function GameLoop.ArrangeStarterShopsAndVendors()
	local staticWorld = Workspace:FindFirstChild("StaticWorld")
	if not staticWorld then
		local f = Instance.new("Folder")
		f.Name = "StaticWorld"
		f.Parent = Workspace
		staticWorld = f
	end
	local vendorsFolder = Workspace:FindFirstChild("Vendors")
	if not vendorsFolder then
		local f = Instance.new("Folder")
		f.Name = "Vendors"
		f.Parent = Workspace
		vendorsFolder = f
	end

	local layout = {
		{ Shop = "Shop_Weapons", Vendor = "NPC_WeaponVendor", Type = "Weapons", X = -39.0, Z = 82.0 },
		{ Shop = "Shop_Armor", Vendor = "NPC_ShieldVendor", Type = "Shields", X = 0.0, Z = 82.0 },
		{ Shop = "Shop_Potions", Vendor = "NPC_PotionVendor", Type = "Potions", X = 39.0, Z = 82.0 },
	}

	for _, entry in ipairs(layout) do
		local shop = Workspace:FindFirstChild(entry.Shop, true)
		if shop and shop:IsA("Model") then
			shop.Parent = staticWorld
			shop.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
			for _, d in ipairs(shop:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = true
					d.CanCollide = true
				end
			end

			-- Escalar a tamaño real Roblox (1 m = 3.57 studs -> altura total ~24.2 studs) si llegó en metros (~6.77 studs)
			local _, rawSize = shop:GetBoundingBox()
			if rawSize.Y > 1.0 and rawSize.Y < 14.0 then
				shop:ScaleTo(24.2 / rawSize.Y)
			end

			-- Orientar puerta de frente hacia la plaza (-Z): en Blender el frente es -Y -> en glTF/Roblox es +Z,
			-- así que rotamos 180° en Y para que la puerta mire hacia -Z (hacia el SpawnLocation y la fuente)
			shop:PivotTo(CFrame.new(entry.X, 0, entry.Z) * CFrame.Angles(0, math.pi, 0))
			local sCF, sSize = shop:GetBoundingBox()
			local minY = sCF.Position.Y - sSize.Y * 0.5
			shop:PivotTo(shop:GetPivot() + Vector3.new(entry.X - sCF.Position.X, 0.0 - minY, entry.Z - sCF.Position.Z))

			-- Colocar al vendedor correspondiente justo detrás del mostrador de esta tienda
			local vendor = Workspace:FindFirstChild(entry.Vendor, true)
			if vendor and vendor:IsA("Model") then
				vendor.Parent = vendorsFolder
				vendor:SetAttribute("VendorType", entry.Type)
				vendor.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
				for _, d in ipairs(vendor:GetDescendants()) do
					if d:IsA("BasePart") then
						d.Anchored = true
						d.CanCollide = false
					end
				end

				local _, vRawSize = vendor:GetBoundingBox()
				if vRawSize.Y > 0.5 and vRawSize.Y < 3.5 then
					vendor:ScaleTo(6.1 / vRawSize.Y)
				end

				-- Detrás del mostrador (Z = entry.Z + 9.2 studs) mirando hacia la puerta (-Z)
				local floorY = 0.52
				local floorObj = shop:FindFirstChild("Shop_Floor", true)
				if floorObj and floorObj:IsA("BasePart") then
					floorY = floorObj.Position.Y + floorObj.Size.Y * 0.5
				elseif floorObj and floorObj:IsA("Model") then
					local fCF, fSz = floorObj:GetBoundingBox()
					floorY = fCF.Position.Y + fSz.Y * 0.5
				end

				local targetPos = Vector3.new(entry.X, floorY, entry.Z + 9.2)
				vendor:PivotTo(CFrame.new(targetPos) * CFrame.Angles(0, math.pi, 0))
				local vCF, vSize = vendor:GetBoundingBox()
				local vMinY = vCF.Position.Y - vSize.Y * 0.5
				vendor:PivotTo(vendor:GetPivot() + Vector3.new(0, floorY - vMinY, 0))
			end
		end
	end

	print("[GameLoop] Paseo Comercial Seguro armado: 3 tiendas en StaticWorld + 3 vendedores en Vendors detrás de sus mostradores.")
end

local function syncSessionCoins(player: Player, coins: number, kills: number)
	local api = game:GetService("ServerStorage"):FindFirstChild("PlayerDataAPI")
	local getFn = api and api:FindFirstChild("GetData")
	local syncFn = api and api:FindFirstChild("SyncUI")
	if getFn and getFn:IsA("BindableFunction") then
		local data = getFn:Invoke(player)
		if type(data) == "table" then
			data.Coins = coins
			data.Kills = kills
		end
	end
	if syncFn and syncFn:IsA("BindableFunction") then
		syncFn:Invoke(player)
	end
end

function GameLoop.InitPlayer(player: Player)
	playerStats[player] = {
		Coins = 100,
		Kills = 0,
	}
	Remotes.Get("HUDUpdate"):FireClient(player, {
		Coins = 100,
		Kills = 0,
	})
end

function GameLoop.AddCoins(player: Player, coins: number)
	local stats = playerStats[player]
	if not stats then
		stats = { Coins = 100, Kills = 0 }
		playerStats[player] = stats
	end
	stats.Coins += coins
	syncSessionCoins(player, stats.Coins, stats.Kills)
	Remotes.Get("HUDUpdate"):FireClient(player, {
		Coins = stats.Coins,
		Kills = stats.Kills,
		LastGain = coins,
	})
end

function GameLoop.AddKillReward(player: Player, coins: number)
	local stats = playerStats[player]
	if not stats then
		stats = { Coins = 100, Kills = 0 }
		playerStats[player] = stats
	end
	local finalCoins = coins
	if player:GetAttribute("EquippedArmor") == "Armor_08_ConquistadorReal" then
		finalCoins = math.floor(finalCoins * 1.15 + 0.5)
	end
	if player:GetAttribute("HasPass_DoubleCoins") == true then
		finalCoins *= 2
	end
	stats.Coins += finalCoins
	stats.Kills += 1
	syncSessionCoins(player, stats.Coins, stats.Kills)

	Remotes.Get("HUDUpdate"):FireClient(player, {
		Coins = stats.Coins,
		Kills = stats.Kills,
		LastGain = finalCoins,
	})
end

function GameLoop.SpendCoins(player: Player, amount: number): boolean
	if amount <= 0 then
		return true
	end
	local stats = playerStats[player]
	if not stats or stats.Coins < amount then
		return false
	end
	stats.Coins -= amount
	syncSessionCoins(player, stats.Coins, stats.Kills)
	Remotes.Get("HUDUpdate"):FireClient(player, {
		Coins = stats.Coins,
		Kills = stats.Kills,
	})
	return true
end

function GameLoop.CleanupPlayer(player: Player)
	playerStats[player] = nil
end

function GameLoop.GetStats(player: Player): PlayerStats
	return playerStats[player] or { Coins = 0, Kills = 0 }
end

function GameLoop.ApplySavedStats(player: Player, coins: number, kills: number)
	local safeCoins = math.max(0, math.floor(coins))
	local safeKills = math.max(0, math.floor(kills))
	playerStats[player] = {
		Coins = safeCoins,
		Kills = safeKills,
	}
	Remotes.Get("HUDUpdate"):FireClient(player, {
		Coins = safeCoins,
		Kills = safeKills,
	})
end

return GameLoop
