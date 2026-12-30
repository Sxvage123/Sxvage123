--!strict
-- Borrows the camera for a few seconds and always gives it back. Only the picture moves: the
-- player's avatar and controls are not touched.
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")

local Cutscene = {}

local STEP = "Cutscene"
local running = 0

local function giveBack()
	RunService:UnbindFromRenderStep(STEP)
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
	end
end

-- `shot` says where the camera is, `seconds` after the start. It glides there from wherever it was.
-- People who asked for less motion keep their own view.
function Cutscene.play(seconds: number, glideSeconds: number, shot: (number) -> CFrame)
	local camera = workspace.CurrentCamera
	if not camera or GuiService.ReducedMotionEnabled then
		return
	end
	if running > 0 then
		giveBack()
	end
	running += 1
	local mine = running
	local since, from = os.clock(), camera.CFrame
	RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value, function()
		local now = os.clock() - since
		local view = workspace.CurrentCamera
		if now >= seconds then
			giveBack()
		elseif view then
			view.CameraType = Enum.CameraType.Scriptable
			local glide = math.clamp(now / glideSeconds, 0, 1)
			view.CFrame = from:Lerp(shot(now), glide * glide * (3 - 2 * glide))
		end
	end)
	-- In case drawing stops while the phone is asleep or the window is hidden.
	task.delay(seconds + 1, function()
		if running == mine and workspace.CurrentCamera then
			giveBack()
		end
	end)
end

return Cutscene
