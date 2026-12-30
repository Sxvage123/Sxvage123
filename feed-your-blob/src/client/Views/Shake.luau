--!strict
-- A short jolt of the camera when something heavy lands nearby. Only the picture moves: the player's
-- avatar and controls are not touched, and Roblox's camera is back to normal by the next frame.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Settings = require(ReplicatedStorage.Shared.Config.ClientConfig).Shake

local Shake = {}

local strength, endsAt = 0, 0

-- 0 far away, 1 right next to it.
function Shake.strengthAt(distance: number): number
	return 1 - math.clamp((distance - Settings.NearDistance) / (Settings.FarDistance - Settings.NearDistance), 0, 1)
end

function Shake.from(position: Vector3)
	local camera = workspace.CurrentCamera
	if not camera or GuiService.ReducedMotionEnabled then
		return
	end
	strength = Shake.strengthAt((camera.CFrame.Position - position).Magnitude)
	endsAt = os.clock() + Settings.Seconds
end

-- How far the view is off right now.
function Shake.offset(now: number): CFrame
	local left = (endsAt - now) / Settings.Seconds
	if left <= 0 then
		return CFrame.identity
	end
	local amount = strength * left ^ 2
	local phase = now * Settings.PerSecond
	return CFrame.new(math.sin(phase * 1.3) * Settings.Studs * 0.4 * amount, math.sin(phase) * Settings.Studs * amount, 0)
		* CFrame.Angles(0, 0, math.rad(math.sin(phase * 0.9) * Settings.Degrees * amount))
end

function Shake.start()
	RunService:BindToRenderStep("Shake", Enum.RenderPriority.Camera.Value + 1, function()
		local camera = workspace.CurrentCamera
		if camera and os.clock() < endsAt then
			camera.CFrame *= Shake.offset(os.clock())
		end
	end)
end

return Shake
