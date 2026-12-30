--!strict
-- Sizes that bounce: push one and it wobbles back to normal. Costs nothing while everything is still.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Settings = require(ReplicatedStorage.Shared.Config.ClientConfig).Bounce

export type Spring = { push: (value: number) -> (), rest: (value: number) -> () }

local Spring = {}

type Moving = { Value: number, Speed: number, Rest: number, Apply: (number) -> () }
local moving: { [Moving]: boolean } = {}
local isRunning = false

local function run()
	if isRunning then
		return
	end
	isRunning = true
	RunService.PreRender:Connect(function(delta)
		-- Slow phones take bigger steps, but never so big that it flies apart.
		local step = math.min(delta, 1 / 20) / 2
		for it in moving do
			for _ = 1, 2 do
				it.Speed += ((it.Rest - it.Value) * Settings.Stiffness - it.Speed * Settings.Damping) * step
				it.Value += it.Speed * step
			end
			if math.abs(it.Value - it.Rest) < 0.002 and math.abs(it.Speed) < 0.05 then
				it.Value, it.Speed = it.Rest, 0
				moving[it] = nil
			end
			it.Apply(it.Value)
		end
	end)
end

-- `apply` gets the size, where 1 is normal.
function Spring.new(apply: (number) -> ()): Spring
	run()
	local it: Moving = { Value = 1, Speed = 0, Rest = 1, Apply = apply }
	return {
		-- Jumps to this size at once and wobbles back.
		push = function(value: number)
			it.Value, it.Speed = value, 0
			moving[it] = true
			apply(value)
		end,
		-- Where it comes to rest from now on, such as a little smaller while a finger is on it.
		rest = function(value: number)
			it.Rest = value
			moving[it] = true
		end,
	}
end

return Spring
