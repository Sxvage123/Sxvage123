--!strict
-- Borrows the camera for a few seconds and always gives it back. Only the picture moves: the
-- player's avatar and controls are not touched.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Signal = require(ReplicatedStorage.Shared.Signal)

local Cutscene = {}

local STEP = "Cutscene"
local running = 0

-- Where the camera is during a show. Food that is only drawn nearby has to be there too.
Cutscene.eye = nil :: Vector3?
Cutscene.changed = Signal.new() -- (); a show started or ended

local function setEye(eye: Vector3?)
	local wasOn = Cutscene.eye ~= nil
	Cutscene.eye = eye
	if wasOn ~= (eye ~= nil) then
		Cutscene.changed:fire()
	end
end

local function giveBack()
	RunService:UnbindFromRenderStep(STEP)
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
	end
	setEye(nil)
end

-- `shot` says where the camera is, `seconds` after the start. It glides there from wherever it was.
-- With 0 it cuts there at once. If `shot` also returns true, that was the last picture. People who
-- asked for less motion keep their own view.
function Cutscene.play(seconds: number, glideSeconds: number, shot: (number) -> (CFrame, boolean?))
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
			local wanted, isLast = shot(now)
			if isLast then
				view.CFrame = wanted
				giveBack()
				return
			end
			view.CameraType = Enum.CameraType.Scriptable
			local glide = if glideSeconds > 0 then math.clamp(now / glideSeconds, 0, 1) else 1
			local seen = from:Lerp(wanted, glide * glide * (3 - 2 * glide))
			view.CFrame = seen
			setEye(seen.Position)
		end
	end)
	-- In case drawing stops while the phone is asleep or the window is hidden.
	task.delay(seconds + 1, function()
		if running == mine and workspace.CurrentCamera then
			giveBack()
		end
	end)
end

-- Ends a show early, for example when there is danger.
function Cutscene.stop()
	if Cutscene.eye then
		running += 1
		giveBack()
	end
end

return Cutscene
