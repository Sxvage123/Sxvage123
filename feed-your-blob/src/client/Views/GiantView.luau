--!strict
-- The giant as players see him: his mood, the circle that shows where his hand will land, and the
-- hand itself. The circle is honest: when it is full, the hand is there.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Interaction = require(script.Parent.Parent.Interaction)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Pool = require(script.Parent.Pool)
local Rig = require(ReplicatedStorage.Shared.Models.Rig)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Slam = require(ReplicatedStorage.Shared.Logic.Slam)
local State = require(script.Parent.Parent.State)

local GiantView = {}

-- "Move" while this player stands where the hand is about to land, "Stop" while they are running
-- straight into such a place, or nil.
GiantView.danger = nil :: string?
GiantView.dangerChanged = Signal.new() -- (danger)
GiantView.landed = Signal.new() -- (circle)

local Settings, Rules = ClientConfig.Giant, GameConfig.Giant
local WARNING = "Warning"

type Hit = {
	Circle: CFrame,
	HitAt: number,
	-- Where the hand comes from: above, or from his side when something is overhead.
	From: Vector3,
	Rig: Rig.Rig?,
	Hand: BasePart?,
	Landed: boolean,
	Live: boolean,
}
local slams: { Hit } = {}

local MOODS = { Asleep = "💤", Stirring = "👀", Awake = "😡" }

-- Stand-ins until the real giant is modeled.
local function standInMood(): TextLabel
	local body = nil
	for _, solid in LayoutConfig.Solids do
		if solid.Name == "Giant" then
			body = solid
		end
	end
	assert(body, "LayoutConfig has no Giant")
	local anchor = Instance.new("Part")
	anchor.Name = "GiantMood"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.CFrame = CFrame.new((body.Min + body.Max) / 2) + Vector3.new(0, (body.Max.Y - body.Min.Y) / 2 + 12, 0)
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromScale(30, 30)
	board.LightInfluence = 0
	board.MaxDistance = 600
	board.Parent = anchor
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.TextScaled = true
	label.Text = MOODS.Asleep
	label.Parent = board
	anchor.Parent = Pool.folder()
	return label
end

local function standInHand(): BasePart
	local hand = Instance.new("Part")
	hand.Name = "Hand"
	hand.Anchored = true
	hand.CanCollide = false
	hand.CanQuery = false
	hand.CanTouch = false
	hand.Size = Vector3.new(Rules.SlamRadius * 1.7, 5, Rules.SlamRadius * 1.9)
	hand.Color = Color3.fromRGB(233, 178, 140)
	hand.Material = Enum.Material.SmoothPlastic
	CollectionService:AddTag(hand, "Placeholder")
	return hand
end

local function finish(slam: Hit)
	slam.Live = false
	if slam.Rig then
		Pool.giveBack(WARNING, slam.Rig)
		slam.Rig = nil
	end
	if slam.Hand then
		slam.Hand:Destroy()
		slam.Hand = nil
	end
end

local function begin(circle: CFrame, hitAt: number)
	local from = circle.UpVector * Settings.HandHeight
	if LayoutConfig.isCovered(circle.Position) then
		local toGiant = Vector3.new(-1, 0.15, 0)
		from = toGiant * Settings.HandReach
	end
	local slam: Hit = {
		Circle = circle,
		HitAt = hitAt,
		From = from,
		Rig = nil,
		Hand = nil,
		Landed = false,
		Live = true,
	}
	table.insert(slams, slam)
	Pool.borrow(WARNING, function()
		return slam.Live and not slam.Landed
	end, function(rig)
		slam.Rig = rig
		rig.Model.Parent = Pool.folder()
	end)
end

local function drawWarning(slam: Hit, left: number, now: number)
	local rig = slam.Rig
	if not rig then
		return
	end
	local full = math.clamp(1 - left / Rules.WarningSeconds, 0.05, 1)
	-- The "!" floats over the middle and bounces faster as time runs out.
	local bounce = math.abs(math.sin(now * (5 + 6 * full))) * 1.2
	rig.Turns.Mark = CFrame.new(0, Settings.MarkHeight + bounce, 0)
	-- Just above the ground, so the two surfaces do not fight.
	rig:place(slam.Circle * CFrame.new(0, 0.1, 0), 1)
	rig:stretchPart("Fill", Vector3.new(full, 1, full))
end

-- Where the hand is, `since` seconds after landing (negative before).
local function drawHand(slam: Hit, since: number)
	local away
	if since < 0 then
		away = (-since / Settings.HandDropSeconds) ^ 0.7
	else
		away = math.clamp((since - Settings.HandRestSeconds) / Settings.HandLiftSeconds, 0, 1) ^ 2
	end
	local hand = slam.Hand or standInHand()
	if not slam.Hand then
		slam.Hand = hand
		hand.Parent = Pool.folder()
	end
	local rest = slam.Circle * CFrame.new(0, hand.Size.Y / 2, 0)
	hand.CFrame = rest + slam.From * away
end

function GiantView.slamCount(): number
	return #slams
end

function GiantView.start()
	local mood = standInMood()
	State.giantChanged:connect(function()
		mood.Text = MOODS[State.giant.Phase]
		-- Back to sleep, maybe thanks to a lullaby: hands that have not landed yet are called off.
		if State.giant.Phase ~= "Awake" then
			for index = #slams, 1, -1 do
				if not slams[index].Landed then
					finish(slams[index])
					table.remove(slams, index)
				end
			end
		end
	end)
	State.slam:connect(begin)

	local before: Vector3?
	local velocity = Vector3.zero
	RunService.PreRender:Connect(function(delta)
		local now = workspace:GetServerTimeNow()
		local me = Interaction.myPosition()
		if me and before and delta > 0 then
			velocity = velocity:Lerp((me - before) / delta, math.min(1, delta * 10))
		end
		before = me
		local danger: string? = nil
		for index = #slams, 1, -1 do
			local slam = slams[index]
			local left = slam.HitAt - now
			if left > 0 then
				drawWarning(slam, left, now)
				if me and Slam.reaches(slam.Circle, me, Rules.SlamRadius + Settings.DangerMargin) then
					danger = "Move"
				elseif me and not danger and Slam.reaches(slam.Circle, me + velocity * left, Rules.HitRadius) then
					danger = "Stop"
				end
			elseif not slam.Landed then
				slam.Landed = true
				if slam.Rig then
					Pool.giveBack(WARNING, slam.Rig)
					slam.Rig = nil
				end
				GiantView.landed:fire(slam.Circle)
			end
			if left <= Settings.HandDropSeconds then
				drawHand(slam, -left)
			end
			if -left > Settings.HandRestSeconds + Settings.HandLiftSeconds then
				finish(slam)
				table.remove(slams, index)
			end
		end
		if danger ~= GiantView.danger then
			GiantView.danger = danger
			GiantView.dangerChanged:fire(danger)
		end
	end)
end

return GiantView
