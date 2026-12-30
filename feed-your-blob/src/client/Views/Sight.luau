--!strict
-- What the camera can see, roughly. Things behind it do not need to breathe sixty times a second.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Settings = require(ReplicatedStorage.Shared.Config.ClientConfig).Sight

local Sight = {}

local COS = math.cos(math.rad(Settings.HalfDegrees))

-- False only for something that is certainly out of the picture. `radius` is how big it is.
function Sight.sees(at: Vector3, radius: number): boolean
	local camera = workspace.CurrentCamera
	if not camera then
		return true
	end
	local offset = at - camera.CFrame.Position
	local away = offset.Magnitude
	return away <= radius * 2 or camera.CFrame.LookVector:Dot(offset) + radius >= away * COS
end

return Sight
