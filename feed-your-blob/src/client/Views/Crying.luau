--!strict
-- What floats around a blob that never ate anything: tears, and a thought bubble with a french fry.
-- The wailing face itself is worn by BlobView, like a hat.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local FoodConfig = require(ReplicatedStorage.Shared.Config.FoodConfig)
local FoodPose = require(script.Parent.FoodPose)
local Pool = require(script.Parent.Pool)
local Rig = require(ReplicatedStorage.Shared.Models.Rig)

local Crying = {}

local Settings = ClientConfig.Crying
-- Where tears leave the eyes, on a 10 stud blob.
local EYE = Vector3.new(2.7, 5, -4.9)

type Show = { Tears: { Rig.Rig }, Bubble: Rig.Rig?, Dream: Rig.Rig? }
local shows: { [number]: Show } = {}

local dreamOf = 0
for index, food in FoodConfig.List do
	if food.Id == ClientConfig.Guide.FirstFood then
		dreamOf = index
	end
end

-- They show up once they are in their place.
local function borrow(pen: number, show: Show, name: string, use: (Rig.Rig) -> ())
	Pool.borrow(name, function()
		return shows[pen] == show
	end, use)
end

local function begin(pen: number): Show
	local show: Show = { Tears = {}, Bubble = nil, Dream = nil }
	shows[pen] = show
	for _ = 1, Settings.Tears * 2 do
		borrow(pen, show, "Tear", function(rig)
			table.insert(show.Tears, rig)
		end)
	end
	borrow(pen, show, "Bubble", function(rig)
		show.Bubble = rig
	end)
	borrow(pen, show, FoodPose.get(dreamOf).Name, function(rig)
		show.Dream = rig
	end)
	return show
end

function Crying.stop(pen: number)
	local show = shows[pen]
	if not show then
		return
	end
	shows[pen] = nil
	for _, rig in show.Tears do
		Pool.giveBack("Tear", rig)
	end
	if show.Bubble then
		Pool.giveBack("Bubble", show.Bubble)
	end
	if show.Dream then
		Pool.giveBack(FoodPose.get(dreamOf).Name, show.Dream)
	end
end

function Crying.place(pen: number, at: CFrame, scale: number, now: number)
	local show = shows[pen] or begin(pen)
	for index, rig in show.Tears do
		local side = if index % 2 == 0 then 1 else -1
		-- One after the other, left and right a little out of step.
		local t = (now / Settings.TearSeconds + math.floor((index - 1) / 2) / Settings.Tears + side * 0.1) % 1
		local out = Vector3.new(
			side * (EYE.X + Settings.TearOut * t),
			EYE.Y + Settings.TearUp * t - Settings.TearDown * t * t,
			EYE.Z - 0.7 * t
		)
		-- Pops up, and is gone when it reaches the ground.
		local size = math.min(1, t * 6, (1 - t) * 5)
		rig:place(at * CFrame.new(out * scale), scale * Settings.TearScale * math.max(0.05, size))
		rig:show(Pool.folder())
	end

	local camera = workspace.CurrentCamera
	local bubble = show.Bubble
	if not camera or not bubble then
		return
	end
	local head = at.Position + Vector3.new(0, 10 * scale, 0)
	local eye = camera.CFrame.Position
	local flat = Vector3.new(eye.X, head.Y, eye.Z)
	local facing = if (flat - head).Magnitude > 0.5 then CFrame.lookAt(head, flat) else at
	local size = Settings.BubbleScale
	local bob = math.sin(now * 2) * Settings.BubbleBob
	-- To the right of the blob for whoever looks at it, so the little puffs lead back to its head.
	local cloud = facing * CFrame.new(-Settings.BubbleSide * size, Settings.BubbleUp * size + bob, 0)
	bubble:place(cloud, size)
	bubble:show(Pool.folder())
	if show.Dream then
		local look, small = FoodPose.get(dreamOf), size * Settings.DreamScale
		local up = CFrame.new(0, (look.Lift - look.Middle) * small + 0.2 * size, -1.5 * size)
		show.Dream:place(cloud * up * look.Tilt, small)
		show.Dream:show(Pool.folder())
	end
end

return Crying
