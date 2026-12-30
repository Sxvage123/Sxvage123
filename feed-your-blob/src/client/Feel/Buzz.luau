--!strict
-- Small buzzes in the phone or the gamepad. Most tablets and computers have nothing to buzz with, and
-- then nothing happens.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Settings = require(ReplicatedStorage.Shared.Config.SoundConfig).Buzz

local Buzz = {}

export type Kind = "Light" | "Good" | "Thump" | "Boom"

local effects: { [string]: any } = {}
local works = true

function Buzz.play(kind: Kind)
	if not Settings.Enabled or not works then
		return
	end
	-- Old versions of Roblox do not know these. One failure is enough to stop trying.
	works = pcall(function()
		local effect = effects[kind]
		if not effect then
			effect = Instance.new("HapticEffect") :: any
			effect.Name = `Buzz{kind}`
			effect.Type = (Enum :: any).HapticEffectType[Settings.Types[kind]]
			effect.Parent = workspace
			effects[kind] = effect
		end
		effect:Play()
	end)
end

return Buzz
