--!strict
-- CombatController.luau — Controlador modular de habilidades especiales (Q/E/R), Dash con Ctrl y helpers de combate

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))

local CombatController = {}
local initialized = false
local dodgeCallback: (() -> ())? = nil

function CombatController.SetDodgeHandler(fn: () -> ())
	dodgeCallback = fn
end

function CombatController.CastSkill(key: "Q" | "E" | "R")
	local plr = Players.LocalPlayer
	-- No ejecutar ni reproducir ningún sonido si la habilidad está en Nivel 0 (no comprada)
	local skillLvl = tonumber(plr:GetAttribute("SkillLevel_" .. key)) or 0
	if skillLvl <= 0 then
		return
	end
	local stam = tonumber(plr:GetAttribute("Stamina")) or 100
	if stam < 20 then
		return
	end
	Remotes.Get("CastSkill"):FireServer(key)
	SoundController.PlaySFX("SwordSwing", key == "E" and 0.78 or 1.12)
end

function CombatController.Init()
	if initialized then
		return
	end
	initialized = true

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Q then
			CombatController.CastSkill("Q")
		elseif input.KeyCode == Enum.KeyCode.E then
			-- Si no hay un ProximityPrompt activo cerca, lanza Golpe Sísmico Andino
			CombatController.CastSkill("E")
		elseif input.KeyCode == Enum.KeyCode.R then
			CombatController.CastSkill("R")
		elseif input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.RightControl then
			if dodgeCallback then
				dodgeCallback()
			end
		end
	end)
end

return CombatController
