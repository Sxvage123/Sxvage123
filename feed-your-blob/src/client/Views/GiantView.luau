--!strict
-- What the giant does to you: the circle that shows where his hand will land, the thump when it
-- does, and whether you are in danger. The circle is honest: when it is full, the hand is there.
-- GiantBody draws the giant himself.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local Dust = require(script.Parent.Dust)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GiantBody = require(script.Parent.GiantBody)
local Interaction = require(script.Parent.Parent.Interaction)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Pool = require(script.Parent.Pool)
local Rig = require(ReplicatedStorage.Shared.Models.Rig)
local Shake = require(script.Parent.Shake)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Slam = require(ReplicatedStorage.Shared.Logic.Slam)
local State = require(script.Parent.Parent.State)

local GiantView = {}

-- "Move" while this player stands where the hand is about to land, "Stop" while they are running
-- straight into such a place, "Safe" while they hide from him, or nil.
GiantView.danger = nil :: string?
GiantView.dangerChanged = Signal.new() -- (danger)
GiantView.landed = Signal.new() -- (circle)
GiantView.dodged = Signal.new() -- () the hand came for us and missed

local Settings, Rules = ClientConfig.Giant, GameConfig.Giant
local WARNING = "Warning"

type Hit = {
	Circle: CFrame,
	HitAt: number,
	-- The same circle, turned so the handprint matches the hand.
	Aim: CFrame,
	Rig: Rig.Rig?,
	Live: boolean,
	-- We stood in this one at some point.
	Threat: boolean,
}
local slams: { Hit } = {}
-- When he caught us last, in server time.
local caughtAt = -math.huge

local function finish(index: number)
	local slam = table.remove(slams, index) :: Hit
	slam.Live = false
	if slam.Rig then
		slam.Rig.Parts.Fill.Material = Enum.Material.SmoothPlastic
		Pool.giveBack(WARNING, slam.Rig)
	end
end

local function begin(circle: CFrame, hitAt: number)
	local plan = GiantBody.plan(circle, hitAt)
	GiantBody.swing(plan, workspace:GetServerTimeNow())
	local slam: Hit = { Circle = circle, HitAt = hitAt, Aim = plan.Aim, Rig = nil, Live = true, Threat = false }
	table.insert(slams, slam)
	Pool.borrow(WARNING, function()
		return slam.Live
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
	rig:place(slam.Aim * CFrame.new(0, 0.1, 0), 1)
	rig:stretchPart("Fill", Vector3.new(full, 1, full))
	-- It lights up: now is the last moment to jump away.
	if left < Settings.LastSeconds then
		rig.Parts.Fill.Material = Enum.Material.Neon
	end
end

function GiantView.slamCount(): number
	return #slams
end

function GiantView.start()
	GiantBody.start()
	State.giantChanged:connect(function()
		local now = workspace:GetServerTimeNow()
		GiantBody.setMood(State.giant.Phase, now)
		-- Back to sleep, maybe thanks to a lullaby: a hand that has not landed yet is called off.
		if State.giant.Phase ~= "Awake" then
			GiantBody.relax(now)
			for index = #slams, 1, -1 do
				finish(index)
			end
		end
	end)
	State.slam:connect(begin)
	State.caught:connect(function(pen: number)
		if pen == State.myPen() then
			caughtAt = workspace:GetServerTimeNow()
		end
	end)
	Shake.start()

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
					slam.Threat = true
				elseif me and not danger and Slam.reaches(slam.Circle, me + velocity * left, Rules.HitRadius) then
					danger = "Stop"
				end
			else
				finish(index)
				Dust.puff(slam.Aim)
				Shake.from(slam.Circle.Position)
				GiantView.landed:fire(slam.Circle)
				if slam.Threat then
					-- The server says so if he got us, a moment later.
					task.delay(Settings.DodgeWaitSeconds, function()
						if slam.HitAt > caughtAt and State.giant.Phase == "Awake" then
							GiantView.dodged:fire()
						end
					end)
				end
			end
		end
		if not danger and me and State.giant.Phase == "Awake" and LayoutConfig.isHidden(me) then
			danger = "Safe"
		end
		GiantBody.update(delta, now)
		if danger ~= GiantView.danger then
			GiantView.danger = danger
			GiantView.dangerChanged:fire(danger)
		end
	end)
end

return GiantView
