--!strict
-- AudioBoot.client.luau — Inicializa SoundController, EnemyVFXController y DeathCinematicController

local SoundController = require(script.Parent:WaitForChild("Controllers"):WaitForChild("SoundController"))
local EnemyVFXController = require(script.Parent:WaitForChild("Controllers"):WaitForChild("EnemyVFXController"))
local DeathCinematicController = require(script.Parent:WaitForChild("Controllers"):WaitForChild("DeathCinematicController"))
SoundController.Init()
EnemyVFXController.Init()
DeathCinematicController.Init()
