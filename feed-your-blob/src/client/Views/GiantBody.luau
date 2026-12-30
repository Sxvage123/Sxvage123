--!strict
-- The giant himself: breathing, snoring, waking up, looking at people, and one long rubbery arm.
-- GiantView tells him his mood and what to slam; everything here is just how that looks.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Models = require(ReplicatedStorage.Shared.Models)
local Pool = require(script.Parent.Pool)
local Rig = require(ReplicatedStorage.Shared.Models.Rig)
local Signal = require(ReplicatedStorage.Shared.Signal)

local GiantBody = {}

export type Mood = "Asleep" | "Stirring" | "Awake"
-- One slam. `Aim` lies flat in the circle with its front pointing away from him, `Wait` is where the
-- hand hovers before it drops, and `Elbow` keeps the arm out of the furniture.
export type Swing = { Aim: CFrame, Wait: CFrame, Elbow: Vector3?, HitAt: number }

local Settings = ClientConfig.Giant
local ROOT = LayoutConfig.Giant
-- Arm pieces are modeled this long.
local PIECE = 10
local CEILING = 140

GiantBody.breathed = Signal.new() -- (mood) he starts to breathe in
GiantBody.Names = { "Giant", "GiantHead", "GiantSleeve", "GiantElbow", "GiantForearm", "GiantHand", "GiantLeftHand", "Snore", "Dust" }

type Look = { [string]: number }
type Body = {
	Main: Rig.Rig,
	Head: Rig.Rig,
	Sleeve: Rig.Rig,
	Elbow: Rig.Rig,
	Forearm: Rig.Rig,
	Hand: Rig.Rig,
	LeftHand: Rig.Rig,
	Snores: { Rig.Rig },
}
local body: Body?

local mood: Mood = "Asleep"
local moodSince = -math.huge
local look: Look = table.clone(Settings.Moods.Asleep) :: any
local breath = 0
local yaw, pitch = 0, 0
local lookAt: Vector3?
local swing: Swing?
-- Where the hand was when the current swing began, so it never jumps.
local swingFrom, swingBegan = CFrame.identity, 0

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function resting(rest: any): CFrame
	return ROOT
		* CFrame.new(rest.Position)
		* CFrame.Angles(0, math.rad(rest.Outward), 0)
		* CFrame.Angles(-math.rad(rest.Tip), 0, 0)
		* CFrame.Angles(0, math.rad(rest.Inward), 0)
end
local REST_HAND, REST_LEFT = resting(Settings.RestHand), resting(Settings.LeftHand)
local SHOULDER, REST_ELBOW = ROOT * Settings.Shoulder, ROOT * Settings.RestElbow
local NECK = ROOT * CFrame.new(Settings.Neck)
local hand = REST_HAND

-- Planning a slam ----------------------------------------------------------------------------------

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Turns a circle around its own middle so its front points along `way`.
local function facing(circle: CFrame, way: Vector3): CFrame
	local here = circle:VectorToObjectSpace(way)
	return circle * CFrame.Angles(0, math.atan2(-here.X, -here.Z), 0)
end

function GiantBody.plan(circle: CFrame, hitAt: number): Swing
	local center = circle.Position
	if not LayoutConfig.isCovered(center) then
		local aim = facing(circle, flat(center - SHOULDER))
		return { Aim = aim, Wait = aim + Vector3.new(0, Settings.HandHeight, 0), Elbow = nil, HitAt = hitAt }
	end
	-- Something is overhead. Find a side where the arm fits, nearest to him first.
	local sides = { flat(SHOULDER - center).Unit, Vector3.zAxis, -Vector3.zAxis, Vector3.xAxis }
	for _, side in sides do
		local elbow = center + side * 50 + Vector3.new(0, 55, 0)
		local wait = center + side * Settings.HandReach + Vector3.new(0, 5, 0)
		if LayoutConfig.isClear(center + Vector3.new(0, 5, 0), elbow) and LayoutConfig.isClear(center + Vector3.new(0, 5, 0), wait) then
			local aim = facing(circle, -side)
			return { Aim = aim, Wait = aim.Rotation + wait, Elbow = elbow, HitAt = hitAt }
		end
	end
	-- Far under the table: down between his belly and the table, then along the floor.
	local gap = ROOT * Vector3.new(0, 0, -28)
	local elbow = Vector3.new(gap.X, center.Y + 36, math.clamp(center.Z, gap.Z - 26, gap.Z + 26))
	local aim = facing(circle, flat(center - elbow))
	local back = flat(elbow - center).Unit * Settings.HandReach + Vector3.new(0, 5, 0)
	return { Aim = aim, Wait = aim + back, Elbow = elbow, HitAt = hitAt }
end

-- Where the hand is `since` seconds after landing (negative before). It touches down at exactly 0.
function GiantBody.handAt(plan: Swing, since: number, from: CFrame, beganSince: number): CFrame
	local drop, wind = Settings.HandDropSeconds, Settings.HandWindUpSeconds
	local away = plan.Wait.Position - plan.Aim.Position
	-- Pulls back a little further just before it comes down.
	local function pulledBack(t: number): CFrame
		return plan.Aim + away * (1 + 0.18 * smooth(t))
	end
	if since < -drop then
		local travel = smooth((since - beganSince) / Settings.HandTravelSeconds)
		return from:Lerp(pulledBack((since + drop + wind) / wind), travel)
	elseif since < 0 then
		return plan.Aim + away * 1.18 * (-since / drop) ^ 0.7
	elseif since <= Settings.HandRestSeconds then
		return plan.Aim
	end
	local back = smooth((since - Settings.HandRestSeconds) / Settings.HandReturnSeconds)
	local lift = if plan.Elbow then 0 else math.sin(back * math.pi) * 14
	return plan.Aim:Lerp(REST_HAND, back) + Vector3.new(0, lift, 0)
end

local function isOver(plan: Swing, now: number): boolean
	return now - plan.HitAt > Settings.HandRestSeconds + Settings.HandReturnSeconds
end

function GiantBody.swing(plan: Swing, now: number)
	swing, swingFrom, swingBegan = plan, hand, now
	lookAt = plan.Aim.Position
end

-- He fell asleep, or someone sang to him: the hand goes home from wherever it is.
function GiantBody.relax(now: number)
	if swing and now < swing.HitAt then
		swing = nil
		swingFrom, swingBegan = hand, now
	end
	lookAt = nil
end

function GiantBody.setMood(new: Mood, now: number)
	if new ~= mood then
		mood, moodSince = new, now
	end
end

-- Drawing ------------------------------------------------------------------------------------------

local function placePiece(rig: Rig.Rig, from: Vector3, to: Vector3)
	local length = math.max(0.1, (to - from).Magnitude)
	rig:place(CFrame.lookAt(from, to), 1, Vector3.new(1, 1, length / PIECE))
end

local function drawArm(it: Body, elbowPlan: Vector3?)
	local wrist = hand * Settings.Wrist
	-- 0 when the hand lies on his belly, 1 when it is out in the room.
	local out = smooth((wrist - REST_HAND * Settings.Wrist).Magnitude / 45)
	local reach = (wrist - SHOULDER).Magnitude
	-- The elbow points up and out to his side, so the arm never hides his face.
	local high = (SHOULDER + wrist) / 2 + Vector3.new(0, 8 + reach * 0.14, 0) + ROOT.RightVector * Settings.ElbowOut
	local bent = elbowPlan or Vector3.new(high.X, math.min(high.Y, CEILING), high.Z)
	local elbow = REST_ELBOW:Lerp(bent, out)
	placePiece(it.Sleeve, SHOULDER, elbow)
	placePiece(it.Forearm, elbow, wrist)
	it.Elbow:place(CFrame.lookAt(elbow, wrist))
end

-- How far left and down a place is from straight ahead, in degrees.
local function bearing(place: Vector3): (number, number)
	local way = (NECK * CFrame.new(Settings.Eyes)):PointToObjectSpace(place)
	return math.deg(math.atan2(-way.X, -way.Z)), math.deg(math.atan2(-way.Y, math.sqrt(way.X ^ 2 + way.Z ^ 2)))
end

local function drawHead(it: Body, now: number, swell: number)
	local rig = it.Head
	local jaw = look.Jaw
	local eyeYaw, eyePitch = 0, 0
	local twitch = 0
	if mood == "Asleep" then
		jaw += 5 * swell
	elseif mood == "Stirring" then
		-- One eye wanders around the room, and the brows cannot sit still.
		eyeYaw = Settings.EyeTurn * math.sin(now * 1.7) * 0.8
		eyePitch = 12 + 8 * math.sin(now * 2.9)
		twitch = math.max(0, math.sin(now * 7)) * 1.2
	else
		local since = now - moodSince
		if since < Settings.RoarSeconds then
			jaw += Settings.RoarJaw * math.sin(since / Settings.RoarSeconds * math.pi)
		end
		local wantYaw, wantPitch = 0, 12
		if lookAt then
			wantYaw, wantPitch = bearing(lookAt)
		else
			wantYaw = 45 * math.sin(now * 1.1)
		end
		-- The eyes do what the neck cannot.
		eyeYaw = math.clamp(wantYaw - yaw, -Settings.EyeTurn, Settings.EyeTurn)
		eyePitch = math.clamp(wantPitch - pitch - look.Pitch, -Settings.EyeTurn, Settings.EyeTurn)
	end
	for letter, side in { L = -1, R = 1 } do
		rig.Turns["Lid" .. letter] = CFrame.Angles(-math.rad(look["Lid" .. letter]), 0, 0)
		rig.Turns["Eye" .. letter] = CFrame.Angles(0, math.rad(eyeYaw), 0) * CFrame.Angles(-math.rad(eyePitch), 0, 0)
		local lift = look.BrowLift + (if side == -1 then twitch else -twitch * 0.5)
		rig.Turns["Brow" .. letter] = CFrame.new(0, lift, 0) * CFrame.Angles(0, 0, math.rad(side * look.BrowTilt))
	end
	rig.Turns.Jaw = CFrame.Angles(-math.rad(jaw), 0, 0)
	-- The bubble on his nose fills up as he breathes out, and pops when anything disturbs him.
	local bubble = if mood == "Asleep" and look.LidL > 110 then Settings.BubbleSize * (0.3 + 0.7 * (1 - swell)) else 0
	local part = rig.Parts.Bubble
	if part then
		part.Transparency = if bubble > 0 then 0.35 else 1
	end
	rig.Turns.Bubble = CFrame.new(0, -bubble * 1.1, 0)
	local bob = Settings.BreathBob * swell
	rig:place(
		NECK
			* CFrame.new(0, bob, 0)
			* CFrame.Angles(0, math.rad(yaw), 0)
			* CFrame.Angles(-math.rad(look.Pitch + pitch - bob * 2), 0, 0)
			* CFrame.Angles(0, 0, math.rad(look.Roll))
	)
	rig:stretchPart("Bubble", Vector3.one * math.max(0.01, bubble))
end

local function drawSnores(it: Body, now: number)
	local mouth = NECK * Settings.Mouth
	for index, rig in it.Snores do
		local age = (now + index * Settings.SnoreEvery) % Settings.SnoreSeconds / Settings.SnoreSeconds
		local shown = mood == "Asleep" and look.LidL > 110
		rig:show(if shown then Pool.folder() else nil)
		if shown then
			local size = 0.6 + 1.7 * age
			-- Fades by shrinking at the very end.
			size *= 1 - smooth((age - 0.85) / 0.15)
			local drift = Vector3.new(6 + 14 * age, 4 + 34 * age, 9 + math.sin(age * 9 + index) * 3)
			local sway = CFrame.Angles(0, 0, math.sin(age * 7 + index) * 0.3)
			rig:place(CFrame.lookAlong(mouth + drift, ROOT.LookVector) * sway, math.max(0.05, size))
		end
	end
end

function GiantBody.update(delta: number, now: number)
	local it = body
	-- His face eases toward the mood he is in.
	local ease = 1 - math.exp(-delta * Settings.MoodSpeed[mood])
	for key, want in Settings.Moods[mood] :: any do
		look[key] += (want - look[key]) * ease
	end
	local wantYaw, wantPitch = 0, 0
	if mood == "Awake" and lookAt then
		local toYaw, toPitch = bearing(lookAt)
		wantYaw = math.clamp(toYaw, -Settings.HeadTurn, Settings.HeadTurn)
		-- He looks down with his eyes first, then his head.
		wantPitch = math.clamp(toPitch - 14, 0, Settings.HeadNod)
	elseif mood == "Awake" then
		wantYaw = 25 * math.sin(now * 1.1)
	end
	local turn = 1 - math.exp(-delta * Settings.LookSpeed)
	yaw += (wantYaw - yaw) * turn
	pitch += (wantPitch - pitch) * turn

	if swing and isOver(swing, now) then
		swing = nil
		swingFrom, swingBegan = REST_HAND, -math.huge
	end
	local breathed = breath + delta / Settings.BreathSeconds[mood]
	breath = breathed % 1
	if breathed >= 1 then
		GiantBody.breathed:fire(mood)
	end
	-- In for a third of the time, out slowly.
	local swell = if breath < 0.35 then smooth(breath / 0.35) else 1 - smooth((breath - 0.35) / 0.65)
	local onBelly = ROOT.LookVector * swell * 1.2
	if swing then
		hand = GiantBody.handAt(swing, now - swing.HitAt, swingFrom, swingBegan - swing.HitAt)
	else
		hand = swingFrom:Lerp(REST_HAND + onBelly, smooth((now - swingBegan) / Settings.HandReturnSeconds))
	end
	if not it then
		return
	end
	it.Main:stretchPart("Body", Vector3.new(1 + Settings.BreathSwell * swell, 1, 1 + Settings.BreathSwell * 1.5 * swell))
	it.LeftHand:place(REST_LEFT + onBelly)
	local squash = if swing then math.clamp(1 - math.abs(now - swing.HitAt - 0.06) / 0.06, 0, 1) else 0
	it.Hand:place(hand, 1, Vector3.new(1 + 0.08 * squash, 1 - 0.25 * squash, 1 + 0.08 * squash))
	drawArm(it, swing and swing.Elbow)
	drawHead(it, now, swell)
	drawSnores(it, now)
end

function GiantBody.mouth(): Vector3
	return NECK * Settings.Mouth
end

-- For tests and other views.
function GiantBody.hand(): CFrame
	return hand
end

function GiantBody.isBuilt(): boolean
	return body ~= nil
end

-- Building may take a moment on slow devices. Everything else already works without him.
function GiantBody.start()
	hand, swingFrom, swingBegan = REST_HAND, REST_HAND, -math.huge
	task.spawn(function()
		local pieces: { Rig.Rig } = {}
		local function build(name: string): Rig.Rig
			local rig = Models.build(name)
			table.insert(pieces, rig)
			return rig
		end
		local made: Body = {
			Main = build("Giant"),
			Head = build("GiantHead"),
			Sleeve = build("GiantSleeve"),
			Elbow = build("GiantElbow"),
			Forearm = build("GiantForearm"),
			Hand = build("GiantHand"),
			LeftHand = build("GiantLeftHand"),
			Snores = { build("Snore"), build("Snore"), build("Snore") },
		}
		made.Main:place(ROOT)
		body = made
		-- All at once and in place, or his arm would lie on the floor until his head is ready.
		GiantBody.update(0, workspace:GetServerTimeNow())
		for _, rig in pieces do
			rig:show(Pool.folder())
		end
	end)
end

return GiantBody
