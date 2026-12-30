--!strict
-- A little picture of a food, showing its best side.
local FoodPose = require(script.Parent.Parent.Views.FoodPose)
local Picture = require(script.Parent.Picture)

local FoodIcon = {}

local made: { [number]: ViewportFrame } = {}

local function build(food: number): ViewportFrame
	local pose = FoodPose.get(food)
	local frame = Picture.new({
		Key = pose.Name,
		Models = { pose.Name },
		Place = CFrame.new(0, pose.Lift - pose.Middle, 0) * pose.Tilt,
		LookAt = Vector3.zero,
		-- Models face -Z, so the camera sits on that side, a little above.
		From = Vector3.new(0, 0.3, -1),
		Half = pose.Length * 0.6,
	})
	frame.Name = "Icon"
	return frame
end

function FoodIcon.new(food: number): ViewportFrame
	local first = made[food]
	if not first then
		first = build(food)
		made[food] = first
		return first
	end
	-- One of each kind is enough until two are shown at once.
	return if first.Parent then build(food) else first
end

return FoodIcon
