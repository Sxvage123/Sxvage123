--!strict
-- The big moment: a full-grown blob trembles, smashes its fence, hops away and leaps into the sky.
-- Then a new tiny one drops into the pen, the fence is whole again and a new trophy shines.
-- Everyone near sees it; its owner's camera watches. The server already did the real work.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BlobPose = require(script.Parent.BlobPose)
local BlobView = require(script.Parent.BlobView)
local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local Cutscene = require(script.Parent.Cutscene)
local Dust = require(script.Parent.Dust)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local PenView = require(script.Parent.PenView)
local Pool = require(script.Parent.Pool)
local Rig = require(ReplicatedStorage.Shared.Models.Rig)
local Shake = require(script.Parent.Shake)
local Signal = require(ReplicatedStorage.Shared.Signal)
local State = require(script.Parent.Parent.State)

local BreakOutView = {}

BreakOutView.watchingChanged = Signal.new() -- (watching) our own blob's show

BreakOutView.smashed = Signal.new() -- (pen) the fence just flew apart

local Settings = ClientConfig.BreakOut
local PLANK = "Plank"
local HOPS_AT = Settings.SwellSeconds
local LEAP_AT = HOPS_AT + Settings.Hops * Settings.HopSeconds
local GONE_AT = LEAP_AT + Settings.LeapSeconds
local LANDS_AT = GONE_AT + Settings.DropSeconds
local SECONDS = LANDS_AT + Settings.LingerSeconds

type Plank = { Rig: Rig.Rig?, From: Vector3, Speed: Vector3, Turn: number, Spin: number }
type Show = {
	Pen: number,
	Since: number,
	Blob: BlobView.Taken?,
	Stage: "Swell" | "Hop" | "Gone" | "Landed",
	Hops: number,
	Planks: { Plank },
}
local shows: { Show } = {}
local watching = false
local random = Random.new()

function BreakOutView.isWatching(): boolean
	return watching
end

local function smash(show: Show)
	local center = LayoutConfig.Pens[show.Pen].Center
	PenView.setShow(show.Pen, "Smashed")
	Dust.puff(CFrame.new(center), 1.7)
	Shake.from(center)
	local info = State.pens[show.Pen]
	local level = info and info.Level or 0
	local color = Settings.PlankColors[math.clamp(level + 1, 1, #Settings.PlankColors)]
	local radius = LayoutConfig.PenRadius
	for index = 1, Settings.Planks do
		local angle = index / Settings.Planks * math.pi * 2
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local plank: Plank = {
			Rig = nil,
			From = center + out * radius + Vector3.new(0, 2, 0),
			Speed = out * Settings.PlankSpeedOut * random:NextNumber(0.6, 1.3)
				+ Vector3.new(0, Settings.PlankSpeedUp * random:NextNumber(0.6, 1.15), 0),
			Turn = angle,
			Spin = Settings.PlankSpin * random:NextNumber(0.6, 1.4) * (if index % 2 == 0 then 1 else -1),
		}
		show.Planks[index] = plank
		Pool.borrow(PLANK, function()
			return show.Stage ~= "Landed"
		end, function(rig)
			plank.Rig = rig
			rig:tint(color)
			rig.Model.Parent = Pool.folder()
		end)
	end
end

local function drawPlanks(show: Show, now: number)
	local age = now - HOPS_AT
	for _, plank in show.Planks do
		if plank.Rig then
			local rise = plank.Speed.Y
			local drop = Settings.PlankGravity
			-- When it is back on the ground, and lies there.
			local ground = (rise + math.sqrt(rise * rise + 2 * drop * plank.From.Y)) / drop
			local t = math.min(age, ground)
			local at = plank.From + plank.Speed * t - Vector3.new(0, drop * t * t / 2, 0)
			local turn = if age < ground then CFrame.Angles(plank.Spin * t, 0, plank.Spin * t * 0.6) else CFrame.identity
			local left = math.clamp((LANDS_AT - now) / 0.3, 0.01, 1)
			plank.Rig:place(CFrame.new(at.X, math.max(at.Y, 0.36), at.Z) * CFrame.Angles(0, plank.Turn, 0) * turn, left)
		end
	end
end

-- Where the old blob is, `now` seconds into the show, which hop it is on, and how big it looks.
local function flight(pen: number, now: number): (CFrame, number, number)
	local place = LayoutConfig.Pens[pen]
	local away = ((place.Center - place.Spawn) * Vector3.new(1, 0, 1)).Unit
	local home = BlobPose.place(pen)
	if now < HOPS_AT then
		local grown = now / Settings.SwellSeconds
		local wild = math.sin(now * 55) * Settings.TrembleStuds * grown
		return home * CFrame.new(wild, 0, 0), 0, 1 + Settings.SwellAmount * grown
	elseif now < LEAP_AT then
		local hops = (now - HOPS_AT) / Settings.HopSeconds
		local part = hops % 1
		local up = 4 * part * (1 - part) * Settings.HopHeight
		return home + away * hops * Settings.HopLength + Vector3.new(0, up, 0), math.floor(hops) + 1, 1
	end
	local part = math.min(1, (now - LEAP_AT) / Settings.LeapSeconds)
	local out = Settings.Hops * Settings.HopLength + part * Settings.LeapLength
	local at = home + away * out + Vector3.new(0, math.sin(part * math.pi / 2) * Settings.LeapHeight, 0)
	return at * CFrame.Angles(0, part * math.pi * 5, 0), Settings.Hops + 1, 1 - 0.9 * part ^ 1.5
end

local function cameraShot(pen: number): (number) -> CFrame
	local place = LayoutConfig.Pens[pen]
	local toward = ((place.Spawn - place.Center) * Vector3.new(1, 0, 1)).Unit
	-- To the side that is nearer to the middle of the yard, where nothing is in the way.
	local side = toward:Cross(Vector3.yAxis) * (if place.Center.X > 0 then -1 else 1)
	local from = place.Center
		+ toward * Settings.CameraBack
		+ side * Settings.CameraSide
		+ Vector3.new(0, Settings.CameraUp, 0)
	return function(now)
		local target = place.Center + Vector3.new(0, 11, 0)
		if now > HOPS_AT and now < GONE_AT then
			target = flight(pen, now).Position + Vector3.new(0, 11, 0)
		elseif now >= GONE_AT then
			-- Back down to where the new one is about to land.
			local back = math.clamp((now - GONE_AT) / Settings.DropSeconds, 0, 1)
			target = (flight(pen, GONE_AT).Position):Lerp(place.Center + Vector3.new(0, 5, 0), back)
		end
		return CFrame.lookAt(from, target)
	end
end

local function finish(show: Show)
	for _, plank in show.Planks do
		if plank.Rig then
			Pool.giveBack(PLANK, plank.Rig)
			plank.Rig = nil
		end
	end
end

local function begin(pen: number)
	local taken = BlobView.takeOver(pen)
	if not taken then
		return
	end
	local now = os.clock()
	table.insert(shows, { Pen = pen, Since = now, Blob = taken, Stage = "Swell" :: "Swell", Hops = 0, Planks = {} })
	BlobView.expect(pen, now + GONE_AT)
	PenView.setShow(pen, "Before")
	if pen == State.myPen() then
		watching = true
		BreakOutView.watchingChanged:fire(true)
		Cutscene.play(SECONDS, Settings.CameraMoveSeconds, cameraShot(pen))
		task.delay(SECONDS, function()
			watching = false
			BreakOutView.watchingChanged:fire(false)
		end)
	end
end

local function update(show: Show, now: number): boolean
	if show.Stage == "Swell" and now >= HOPS_AT then
		show.Stage = "Hop"
		smash(show)
		BreakOutView.smashed:fire(show.Pen)
	end
	local blob = show.Blob
	if blob then
		if now >= GONE_AT then
			show.Blob = nil
			show.Stage = "Gone"
			BlobView.giveBack(blob)
		else
			local at, hop, size = flight(show.Pen, now)
			if hop > show.Hops then
				-- Every landing shakes the yard. The first hop starts with the smash itself.
				if show.Hops > 0 then
					Dust.puff(CFrame.new(at.Position * Vector3.new(1, 0, 1)), 1.2)
					Shake.from(at.Position)
				end
				show.Hops = hop
			end
			local part = if hop > 0 and hop <= Settings.Hops then (now - HOPS_AT) / Settings.HopSeconds % 1 else 0.5
			-- Long and thin in the air, flat when it touches the ground.
			local up = if hop == 0 then 1 else 0.86 + 0.3 * math.sin(part * math.pi)
			BlobView.pose(blob, at, size, Vector3.new(2 - up, up, 2 - up))
		end
	end
	drawPlanks(show, now)
	if show.Stage == "Gone" and now >= LANDS_AT then
		show.Stage = "Landed"
		Dust.puff(CFrame.new(LayoutConfig.Pens[show.Pen].Center), 0.6)
		PenView.setShow(show.Pen, nil)
		finish(show)
		return true
	end
	return false
end

function BreakOutView.start()
	State.brokeOut:connect(begin)
	RunService.PreRender:Connect(function()
		for index = #shows, 1, -1 do
			local show = shows[index]
			if update(show, os.clock() - show.Since) then
				table.remove(shows, index)
			end
		end
	end)
end

return BreakOutView
