--!strict
-- Sets up a warm, bright day. Only on this device, and it never changes afterwards.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Settings = require(ReplicatedStorage.Shared.Config.ClientConfig).Light

local Light = {}

-- Roblox places the sun from the time and the latitude, and does not say how. So try a day's worth of
-- both and keep the pair that puts the sun closest to where we want it.
function Light.aim(wanted: Vector3): number
	local goal = wanted.Unit
	local best, worst = -math.huge, math.huge
	local bestTime, bestLatitude = Settings.ClockTime, 0
	for halfHour = 14, 34 do
		for latitude = -80, 80, 5 do
			Lighting.ClockTime, Lighting.GeographicLatitude = halfHour / 2, latitude
			local match = Lighting:GetSunDirection():Dot(goal)
			worst = math.min(worst, match)
			if match > best then
				best, bestTime, bestLatitude = match, halfHour / 2, latitude
			end
		end
	end
	-- If nothing we tried made a difference, a plain sunny afternoon will do.
	if best - worst < 0.01 then
		bestTime, bestLatitude = Settings.ClockTime, 0
	end
	Lighting.ClockTime, Lighting.GeographicLatitude = bestTime, bestLatitude
	return best
end

function Light.start()
	for name, value in Settings.Settings :: { [string]: any } do
		(Lighting :: any)[name] = value
	end
	Light.aim(Settings.SunFrom)
end

return Light
