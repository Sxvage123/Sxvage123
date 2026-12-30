--!strict
-- What the giant does about the noise: sleep, stir, wake up, slam, and go back to sleep.
-- He never hurts anyone. Being caught costs the food in your hands and a trip home, nothing else.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Actors = require(script.Parent.Actors)
local Broadcast = require(script.Parent.Broadcast)
local CarryService = require(script.Parent.CarryService)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Noise = require(ReplicatedStorage.Shared.Logic.Noise)
local NoiseService = require(script.Parent.NoiseService)
local PenService = require(script.Parent.PenService)
local Signal = require(ReplicatedStorage.Shared.Signal)
local Slam = require(ReplicatedStorage.Shared.Logic.Slam)

export type Phase = "Asleep" | "Stirring" | "Awake"

local GiantService = {}

GiantService.woke = Signal.new() -- (by) a player's name if someone woke him on purpose
GiantService.slept = Signal.new() -- ()
GiantService.slammed = Signal.new() -- (circle) the hand landed
GiantService.caught = Signal.new() -- (actor, foods)

local Settings = GameConfig.Giant
local random = Random.new()

local phase: Phase = "Asleep"
local level = 0
local levelTold = -1
-- Noise does not count until then: after he falls asleep, or during a lullaby.
local quietUntil = 0
local awakeUntil = 0
local emptySince = nil :: number?
-- Goes up every time he falls asleep, so a slam that was on its way knows it was called off.
local nap = 0

local function setPhase(new: Phase, ends: number?, by: string?)
	phase = new
	local left = if ends then ends - os.clock() else nil
	Broadcast.giant({
		Phase = new,
		-- Clients have their own clocks, so times are sent as server time.
		Ends = if left then workspace:GetServerTimeNow() + left else nil,
		By = by,
	})
end

function GiantService.phase(): Phase
	return phase
end

function GiantService.level(): number
	return level
end

local function isUnder(actor: Actors.Actor, circle: CFrame): boolean
	local here = Actors.position(actor)
	return here ~= nil and Slam.reaches(circle, here, Settings.HitRadius)
end

local function catch(actor: Actors.Actor)
	local foods = CarryService.empty(actor)
	NoiseService.forget(actor)
	Broadcast.caught(actor, foods)
	GiantService.caught:fire(actor, foods)
	task.wait(Settings.CaughtPauseSeconds)
	-- They may have left in the meantime.
	if Actors.get(actor.Player) == actor then
		PenService.sendHome(actor)
	end
end

local function slam(circle: CFrame, thisNap: number)
	Broadcast.slam(circle, workspace:GetServerTimeNow() + Settings.WarningSeconds)
	task.wait(Settings.WarningSeconds)
	if nap ~= thisNap then
		return
	end
	GiantService.slammed:fire(circle)
	local under = {}
	for _, actor in Actors.all() do
		if isUnder(actor, circle) then
			table.insert(under, actor)
		end
	end
	task.wait(Settings.LagGraceSeconds)
	for _, actor in under do
		if Actors.get(actor.Player) == actor and isUnder(actor, circle) then
			task.spawn(catch, actor)
		end
	end
end

local function fallAsleep(quietSeconds: number, by: string?)
	nap += 1
	level = 0
	quietUntil = os.clock() + quietSeconds
	emptySince = nil
	NoiseService.forget()
	setPhase("Asleep", quietUntil, by)
	GiantService.slept:fire()
end

-- Where to hit someone: ahead of them if they are moving, up to the first wall or edge.
local function aim(here: Vector3, velocity: Vector3): CFrame?
	local lead = random:NextNumber(Settings.LeadMin, Settings.LeadMax) * Settings.WarningSeconds
	return LayoutConfig.walkFrom(here, velocity * lead)
end

local function beAwake(thisNap: number)
	task.wait(Settings.WakeUpSeconds)
	local slamTime = Settings.WarningSeconds + Settings.LagGraceSeconds
	while nap == thisNap and os.clock() + slamTime <= awakeUntil do
		local target, where, velocity = NoiseService.pickLoudest()
		local circle = if target then aim(where, velocity) else nil
		if circle then
			task.spawn(slam, circle, thisNap)
			task.wait(Settings.SlamEvery)
		else
			-- Everyone is quiet, hidden or gone. He keeps looking around.
			task.wait(GameConfig.Noise.ListenSeconds)
		end
	end
end

local function wakeUp(by: string?)
	level = GameConfig.Noise.Max
	awakeUntil = os.clock() + Settings.AwakeSeconds
	emptySince = nil
	setPhase("Awake", awakeUntil, by)
	GiantService.woke:fire(by)
	task.spawn(beAwake, nap)
end

local function tick(seconds: number)
	local rate, bangs, inside = NoiseService.listen(seconds)
	local now = os.clock()
	if phase == "Awake" then
		if inside > 0 then
			emptySince = nil
		else
			emptySince = emptySince or now
		end
		local alone = emptySince and now - emptySince >= Settings.EmptyHouseSeconds
		if now >= awakeUntil or alone then
			fallAsleep(Settings.GraceSeconds)
		end
	elseif now >= quietUntil then
		level = Noise.advance(level, rate, bangs, inside, seconds)
		if level >= GameConfig.Noise.Max then
			wakeUp()
		elseif phase == "Asleep" and level >= GameConfig.Noise.StirAt then
			setPhase("Stirring")
		elseif phase == "Stirring" and level < GameConfig.Noise.CalmAt then
			setPhase("Asleep")
		end
	end
	local shown = math.floor(level + 0.5)
	if shown ~= levelTold then
		levelTold = shown
		Broadcast.noise(shown)
	end
end

-- For the shop ------------------------------------------------------------------------------------

-- Puts him to sleep for a while, awake or not. A longer nap that is already running wins.
function GiantService.lullaby(seconds: number, by: string?)
	fallAsleep(math.max(seconds, quietUntil - os.clock()), by)
end

-- False while he is awake or in a deep sleep. Nothing is used up then.
function GiantService.canWake(): boolean
	return phase ~= "Awake" and os.clock() >= quietUntil
end

function GiantService.wake(by: string?): boolean
	if not GiantService.canWake() then
		return false
	end
	wakeUp(by)
	return true
end

function GiantService.start()
	NoiseService.start()
	setPhase("Asleep")
	local since = 0
	RunService.Heartbeat:Connect(function(delta)
		since += delta
		if since >= GameConfig.Noise.ListenSeconds then
			local seconds = since
			since = 0
			tick(seconds)
		end
	end)
end

return GiantService
