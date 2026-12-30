--!strict
-- The little pots that clang. The server says when one falls and when it stands again.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Pool = require(script.Parent.Pool)
local Rig = require(ReplicatedStorage.Shared.Models.Rig)
local State = require(script.Parent.Parent.State)

local PotView = {}

local Settings = ClientConfig.Pots
type Pot = {
	Rig: Rig.Rig?,
	-- Which way it lies, or lay last.
	Way: Vector3,
	-- 0 stands, 1 lies on its side.
	Down: number,
	Goal: number,
	Drawn: number,
}
local pots: { [number]: Pot } = {}

local function pose(index: number, pot: Pot)
	local rig = pot.Rig
	if not rig or pot.Drawn == pot.Down then
		return
	end
	pot.Drawn = pot.Down
	local place = LayoutConfig.Pots[index]
	local base = CFrame.new(place) * CFrame.Angles(0, index * 1.7, 0)
	-- Falls fast at the end, with a small hop, and slides a bit.
	local fall = pot.Down * pot.Down
	local hop = math.sin(pot.Down * math.pi) * Settings.HopHeight
	local move = pot.Way * Settings.Slide * pot.Down + Vector3.new(0, Settings.Lift * fall + hop, 0)
	local axis = Vector3.yAxis:Cross(pot.Way)
	local turn = CFrame.fromAxisAngle(axis, math.rad(Settings.TipDegrees) * fall)
	rig:place((turn * base.Rotation) + place + move)
end

function PotView.isDown(index: number): boolean
	return pots[index] ~= nil and pots[index].Goal == 1
end

function PotView.start()
	for index in LayoutConfig.Pots do
		local pot: Pot = { Rig = nil, Way = Vector3.zAxis, Down = 0, Goal = 0, Drawn = -1 }
		pots[index] = pot
		Pool.borrow("SmallPot", function()
			return true
		end, function(rig)
			pot.Rig = rig
			pose(index, pot)
			rig.Model.Parent = Pool.folder()
		end)
	end
	State.potChanged:connect(function(index: number)
		local pot = pots[index]
		if pot then
			local way = State.pots[index]
			pot.Way = way or pot.Way
			pot.Goal = if way then 1 else 0
		end
	end)
	RunService.PreRender:Connect(function(delta)
		for index, pot in pots do
			if pot.Down < pot.Goal then
				pot.Down = math.min(1, pot.Down + delta / Settings.FallSeconds)
			elseif pot.Down > pot.Goal then
				pot.Down = math.max(0, pot.Down - delta / Settings.GetUpSeconds)
			end
			pose(index, pot)
		end
	end)
end

return PotView
