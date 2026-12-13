--!strict
-- DemonAnimator.luau — Puente compatible hacia ReplicatedStorage.Shared.ProceduralAnimator (Motor6D.C0 60 FPS)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProceduralAnimator = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ProceduralAnimator"))

local DemonAnimator = {}

function DemonAnimator.RigAndRegister(demonModel: Model, root: BasePart, visual: Instance): { string }
	return ProceduralAnimator.RigAndRegisterEnemy(demonModel, root, visual)
end

function DemonAnimator.TriggerAttack(demonModel: Model, attackType: ProceduralAnimator.AttackType?)
	ProceduralAnimator.TriggerAttack(demonModel, attackType)
end

function DemonAnimator.TriggerHitReaction(demonModel: Model)
	ProceduralAnimator.TriggerHitReaction(demonModel)
end

function DemonAnimator.TriggerParryStun(demonModel: Model, duration: number?)
	ProceduralAnimator.TriggerParryStun(demonModel, duration)
end

function DemonAnimator.TriggerVictoryPose(demonModel: Model, duration: number?)
	ProceduralAnimator.TriggerVictoryPose(demonModel, duration)
end

function DemonAnimator.TriggerDeathCollapse(demonModel: Model)
	ProceduralAnimator.TriggerDeathCollapse(demonModel)
end

return DemonAnimator
