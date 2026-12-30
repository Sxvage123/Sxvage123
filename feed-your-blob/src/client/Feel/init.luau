--!strict
-- Connects what happens in the game to what you hear and feel. The views draw, this answers.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actions = require(script.Parent.Actions)
local BlobPose = require(script.Parent.Views.BlobPose)
local BreakOutView = require(script.Parent.Views.BreakOutView)
local Buzz = require(script.Buzz)
local CarryView = require(script.Parent.Views.CarryView)
local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local Economy = require(ReplicatedStorage.Shared.Logic.Economy)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GiantBody = require(script.Parent.Views.GiantBody)
local GiantView = require(script.Parent.Views.GiantView)
local HideoutView = require(script.Parent.Views.HideoutView)
local Interaction = require(script.Parent.Interaction)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Music = require(script.Music)
local SoundConfig = require(ReplicatedStorage.Shared.Config.SoundConfig)
local SoundLengths = require(ReplicatedStorage.Shared.Config.SoundLengths)
local Sounds = require(script.Sounds)
local State = require(script.Parent.State)

local Feel = {}

local TICK = 0.1

local function food()
	Actions.grabbed:connect(function()
		-- One note higher for every piece already in your hands.
		Sounds.play("Grab", nil, 1 + 0.08 * (#Actions.carrying() - 1))
		Buzz.play("Light")
	end)
	Actions.dropped:connect(function()
		Sounds.play("Drop")
	end)

	local rows: { [number]: { At: number, Count: number } } = {}
	CarryView.swallowed:connect(function(pen: number)
		local now = os.clock()
		local row = rows[pen]
		if not row or now - row.At > SoundConfig.GulpRowSeconds then
			row = { At = now, Count = 0 }
			rows[pen] = row
		end
		row.At = now
		local step = math.min(row.Count, SoundConfig.GulpSteps)
		row.Count += 1
		Sounds.play("Gulp", BlobPose.place(pen).Position, 1 + step * SoundConfig.GulpStep)
		if pen == State.myPen() then
			Buzz.play("Thump")
		end
	end)
	State.fed:connect(function(pen: number, foods: { number }, before: number, after: number)
		local isMine = pen == State.myPen()
		-- When the last piece has landed.
		local landed = ClientConfig.Feeding.FlySeconds + (#foods - 1) * ClientConfig.Feeding.Stagger
		task.delay(landed, function()
			if isMine and Economy.sizeFor(after) > Economy.sizeFor(before) then
				Sounds.play("SizeUp")
				Buzz.play("Good")
			elseif before == 0 then
				Sounds.play("Happy", BlobPose.place(pen).Position)
			end
		end)
	end)
end

local function money()
	local function paid()
		Sounds.play("Buy")
		Buzz.play("Good")
	end
	Actions.bought:connect(paid)
	State.bought:connect(paid)
	local wasGreeted = false
	State.meChanged:connect(function()
		if not wasGreeted then
			wasGreeted = true
			if (State.me :: State.Me).Away then
				Sounds.play("Coins")
			end
		end
	end)
	BreakOutView.smashed:connect(function(pen: number)
		Sounds.play("BreakOut", LayoutConfig.Pens[pen].Center)
		if pen == State.myPen() then
			Buzz.play("Boom")
		end
	end)
end

local function isInside(): boolean
	local here = Interaction.myPosition()
	return here ~= nil and LayoutConfig.isInside(here)
end

local function giant()
	GiantBody.breathed:connect(function(mood: string)
		if mood == "Asleep" then
			Sounds.play("Snore", GiantBody.mouth())
		end
	end)
	State.giantChanged:connect(function(before: string)
		local now = State.giant
		if now.Phase ~= "Asleep" then
			Sounds.stop("Snore")
		end
		if now.Phase == "Awake" and before ~= "Awake" then
			-- Somebody paid to tickle his nose, or it was just too loud.
			Sounds.play(if now.By then "Sneeze" else "Growl", GiantBody.mouth())
			Buzz.play("Boom")
		elseif before == "Awake" and now.Phase ~= "Awake" and isInside() then
			Sounds.play("Phew")
		end
	end)
	State.slam:connect(function(circle: CFrame, hitAt: number)
		-- So that it is loudest when the hand is there.
		task.delay(hitAt - workspace:GetServerTimeNow() - SoundLengths.Whoosh, function()
			if State.giant.Phase == "Awake" then
				Sounds.play("Whoosh", circle.Position)
			end
		end)
	end)
	GiantView.landed:connect(function(circle: CFrame)
		Sounds.play("Slam", circle.Position)
		local here = Interaction.myPosition()
		local away = if here then (here - circle.Position).Magnitude else math.huge
		if away < SoundConfig.Buzz.BoomDistance then
			Buzz.play("Boom")
		elseif away < SoundConfig.Buzz.ThumpDistance then
			Buzz.play("Thump")
		end
	end)
	GiantView.dangerChanged:connect(function(danger: string?)
		if danger == "Move" or danger == "Stop" then
			Sounds.play("Alert")
			Buzz.play("Light")
		end
	end)
	GiantView.dodged:connect(function()
		Sounds.play("Phew")
	end)
	State.caught:connect(function(pen: number)
		if pen == State.myPen() then
			Sounds.play("Caught")
		end
	end)
	State.potChanged:connect(function(pot: number)
		if State.pots[pot] then
			Sounds.play("Pot", LayoutConfig.Pots[pot])
		end
	end)
end

-- Two soft beats, closer and closer together the louder it gets.
local heartAt = 0
local function heartbeat(now: number)
	local isHunted = State.giant.Phase ~= "Asleep" and HideoutView.inside == nil and isInside()
	if not isHunted or now < heartAt then
		return
	end
	local Settings, Noise = SoundConfig.Buzz, GameConfig.Noise
	local fear = if State.giant.Phase == "Awake"
		then 1
		else math.clamp((State.noise - Noise.StirAt) / (Noise.Max - Noise.StirAt), 0, 1)
	heartAt = now + Settings.HeartSlow + (Settings.HeartFast - Settings.HeartSlow) * fear
	Buzz.play("Light")
	task.delay(Settings.HeartGap, Buzz.play, "Light")
end

-- The nearest blob that never ate anything can be heard.
local cryAt = 0
local function cry(now: number)
	if now < cryAt then
		return
	end
	cryAt = now + SoundConfig.CryEverySeconds
	local here = Interaction.myPosition()
	local nearest, away = nil :: Vector3?, SoundConfig.Sounds.Cry.Far :: number
	for pen, info in State.pens do
		if here and info.Growth == 0 and (info.Trophies or 0) == 0 then
			local place = LayoutConfig.Pens[pen].Center
			if (place - here).Magnitude < away then
				nearest, away = place, (place - here).Magnitude
			end
		end
	end
	if nearest then
		Sounds.play("Cry", nearest)
	end
end

function Feel.start()
	Sounds.start()
	Music.start()
	food()
	money()
	giant()
	task.spawn(function()
		while true do
			local now = os.clock()
			Music.tick(TICK)
			heartbeat(now)
			cry(now)
			task.wait(TICK)
		end
	end)
end

return Feel
