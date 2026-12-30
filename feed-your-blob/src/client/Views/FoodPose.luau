--!strict
-- How to hold each food so it looks good: tipped toward the viewer, and never through the floor.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FoodConfig = require(ReplicatedStorage.Shared.Config.FoodConfig)
local Models = require(ReplicatedStorage.Shared.Models)

export type Pose = { Name: string, Tilt: CFrame, Lift: number, Middle: number, Length: number }

local FoodPose = {}

local poses: { [number]: Pose } = {}

function FoodPose.get(food: number): Pose
	local known = poses[food]
	if known then
		return known
	end
	local info = FoodConfig.List[food]
	local name = `Food_{info.Id}`
	-- Models face -Z, so tipping them forward shows the viewer the top.
	local tilt = CFrame.Angles(-math.rad(info.Lean or 0), 0, 0) * CFrame.Angles(0, 0, math.rad(info.Roll or 0))
	local lowest, highest = math.huge, -math.huge
	for _, part in Models.info(name) or {} do
		local middle = part.Offset + part.Center
		for x = -0.5, 0.5 do
			for y = -0.5, 0.5 do
				for z = -0.5, 0.5 do
					local corner = tilt * (middle + part.Size * Vector3.new(x, y, z))
					lowest, highest = math.min(lowest, corner.Y), math.max(highest, corner.Y)
				end
			end
		end
	end
	if lowest == math.huge then
		lowest, highest = 0, 0
	end
	local pose = {
		Name = name,
		Tilt = tilt,
		Lift = -lowest,
		Middle = (highest - lowest) / 2,
		Length = info.Length,
	}
	poses[food] = pose
	return pose
end

return FoodPose
