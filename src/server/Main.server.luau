--!strict
-- Main.server.luau — Punto de entrada blindado (StaticWorld + LanternPlacer + CombatService + EnemyService)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local GameLoop = require(script.Parent:WaitForChild("GameLoop"))
local LanternPlacer = require(script.Parent:WaitForChild("LanternPlacer"))
local CombatService = require(script.Parent:WaitForChild("CombatService"))
local EnemyService = require(script.Parent:WaitForChild("EnemyService"))
local BasilicaPortalService = require(script.Parent:WaitForChild("Services"):WaitForChild("BasilicaPortalService"))
local LightingSetup = require(script.Parent:WaitForChild("Services"):WaitForChild("LightingSetup"))
local VendorService = require(script.Parent:WaitForChild("Services"):WaitForChild("VendorService"))
local BossService = require(script.Parent:WaitForChild("Services"):WaitForChild("BossService"))
local VolcanoService = require(script.Parent:WaitForChild("Services"):WaitForChild("VolcanoService"))
local ProgressionService = require(script.Parent:WaitForChild("Services"):WaitForChild("ProgressionService"))
local MiniBossService = require(script.Parent:WaitForChild("Services"):WaitForChild("MiniBossService"))
local EliteEnemyService = require(script.Parent:WaitForChild("Services"):WaitForChild("EliteEnemyService"))
local QuestService = require(script.Parent:WaitForChild("Services"):WaitForChild("QuestService"))
local ArmorService = require(script.Parent:WaitForChild("Services"):WaitForChild("ArmorService"))
local PlayerDataService = require(script.Parent:WaitForChild("Services"):WaitForChild("PlayerDataService"))
local IncaGuardianService = require(script.Parent:WaitForChild("Services"):WaitForChild("IncaGuardianService"))
local DoorDialogueService = require(script.Parent:WaitForChild("Services"):WaitForChild("DoorDialogueService"))
local ChimborazoGuardianService = require(script.Parent:WaitForChild("Services"):WaitForChild("ChimborazoGuardianService"))
local EnemyRewardService = require(script.Parent:WaitForChild("Services"):WaitForChild("EnemyRewardService"))
local ForgeService = require(script.Parent:WaitForChild("Services"):WaitForChild("ForgeService"))
local ShowcaseService = require(script.Parent:WaitForChild("Services"):WaitForChild("ShowcaseService"))
local MonetizationService = require(script.Parent:WaitForChild("Services"):WaitForChild("MonetizationService"))
local ChestAndTempleService = require(script.Parent:WaitForChild("Services"):WaitForChild("ChestAndTempleService"))
local SupayTempleBossService = require(script.Parent:WaitForChild("Services"):WaitForChild("SupayTempleBossService"))
local DailyRouletteService = require(script.Parent:WaitForChild("Services"):WaitForChild("DailyRouletteService"))

print("=== [Cazadores Andinos] Iniciando Escena Base Blindada ===")

-- 1. Inicializar RemoteEvents e iluminación nocturna andina legible
Remotes.InitServer()

local function safeRun(label: string, fn: () -> ())
	local ok, err = pcall(fn)
	if not ok then
		warn(string.format("[Main] Error en %s: %s", label, tostring(err)))
	end
end

safeRun("LightingSetup.Apply", LightingSetup.Apply)

-- 2. Proteger Workspace.StaticWorld (Basílica) y limpiar montaña trasera
safeRun("GameLoop.ProtectStaticWorld", GameLoop.ProtectStaticWorld)
safeRun("GameLoop.RemoveRearMountainBackdrop", GameLoop.RemoveRearMountainBackdrop)

-- 3. Eliminar farolas viejas de bloques y colocar ColonialLantern de Blender sobre el suelo
safeRun("LanternPlacer.PlacePlazaLanterns", LanternPlacer.PlacePlazaLanterns)

-- 4. Inicializar mercaderes en Workspace.Vendors (ProximityPrompt + tiendas + pociones)
safeRun("VendorService.Init", VendorService.Init)

-- 5. Inicializar combate con HunterSword + registro de contribución de daño (>= 15%)
CombatService.SetOnEnemyDamaged(function(player: Player, enemyModel: Model, damage: number)
	EnemyService.RegisterDamageSource(player, enemyModel)
	EnemyRewardService.RecordDamage(enemyModel, player, damage)
	SupayTempleBossService.RegisterDamage(player, enemyModel, damage)
end)
safeRun("CombatService.Init", CombatService.Init)
safeRun("ForgeService.Init", ForgeService.Init)

-- 6. Spawnear 4 Penitentes en Zona 2 (Plaza) + 8 en Interior de la Basílica + 8 en Catacumbas + Portales
safeRun("EnemyService.SpawnPlazaDemons", EnemyService.SpawnPlazaDemons)
safeRun("EnemyService.SpawnInteriorDemons", EnemyService.SpawnInteriorDemons)
safeRun("EnemyService.SpawnCatacombsDemons", EnemyService.SpawnCatacombsDemons)
safeRun("EnemyService.SpawnCityDemons", EnemyService.SpawnCityDemons)
safeRun("EnemyService.SpawnHiddenCityDemons", EnemyService.SpawnHiddenCityDemons)
safeRun("EnemyService.SpawnRiverAndCaveDemons", EnemyService.SpawnRiverAndCaveDemons)
safeRun("ChestAndTempleService.Init", ChestAndTempleService.Init)
safeRun("SupayTempleBossService.Init", SupayTempleBossService.Init)
safeRun("BossService.Init", BossService.Init)
safeRun("VolcanoService.Init", VolcanoService.Init)
safeRun("ProgressionService.Init", ProgressionService.Init)
safeRun("MiniBossService.Init", MiniBossService.Init)
safeRun("EliteEnemyService.Init", EliteEnemyService.Init)
safeRun("IncaGuardianService.Init", IncaGuardianService.Init)
safeRun("ChimborazoGuardianService.Init", ChimborazoGuardianService.Init)
safeRun("QuestService.Init", QuestService.Init)
safeRun("MonetizationService.Init", MonetizationService.Init)
safeRun("DailyRouletteService.Init", DailyRouletteService.Init)
safeRun("ShowcaseService.Init", ShowcaseService.Init)
safeRun("ArmorService.Init", ArmorService.Init)
safeRun("DoorDialogueService.Init", DoorDialogueService.Init)
safeRun("PlayerDataService.Init", PlayerDataService.Init)
safeRun("BasilicaPortalService.Init", BasilicaPortalService.Init)

-- 6. Ciclo de jugadores
local function onPlayerAdded(player: Player)
	GameLoop.InitPlayer(player)
	ProgressionService.InitPlayer(player)
	ArmorService.InitPlayer(player)

	-- Cargar datos desde DataStoreManager/PlayerDataAPI y restaurar equipamiento + pociones
	task.spawn(function()
		PlayerDataService.LoadPlayer(player)
		if not player.Parent then
			return
		end
		DailyRouletteService.SyncPlayerAttribute(player)
		if player.Character then
			CombatService.ApplyEquippedLoadout(player)
			VendorService.RestoreSavedPotions(player)
		end
	end)

	player.CharacterAdded:Connect(function()
		task.wait(0.2)
		if not player.Parent then
			return
		end
		CombatService.ApplyEquippedLoadout(player)
		VendorService.RestoreSavedPotions(player)
	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, p)
end

Players.PlayerRemoving:Connect(function(player: Player)
	PlayerDataService.SaveAndUnload(player)
	CombatService.CleanupPlayer(player)
	GameLoop.CleanupPlayer(player)
	ProgressionService.CleanupPlayer(player)
	QuestService.CleanupPlayer(player)
	ArmorService.CleanupPlayer(player)
end)

print("=== [Cazadores Andinos] Escena Base operativa: Basílica + Faroles + 3 Penitentes ===")
