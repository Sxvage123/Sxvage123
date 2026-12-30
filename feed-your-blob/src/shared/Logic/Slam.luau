--!strict
-- Who a slam can reach. The server uses it to decide, and the screen uses it to warn, so the two
-- can never disagree.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)

local Slam = {}

-- `circle` lies flat on the ground with +Y pointing up from it. People on other floors, in hiding
-- spots or outside the house are safe.
function Slam.reaches(circle: CFrame, position: Vector3, radius: number): boolean
	local offset = circle:PointToObjectSpace(position)
	return offset.X ^ 2 + offset.Z ^ 2 <= radius ^ 2
		and offset.Y >= -1
		and offset.Y <= GameConfig.Giant.HitHeight
		and LayoutConfig.isInside(position)
		and not LayoutConfig.isHidden(position)
end

return Slam
