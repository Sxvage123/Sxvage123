--!strict
-- Listens to everyone in the house: how loud it is right now, and who has been the loudest lately.
-- Only what the server can see counts. Clients never report noise.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actors = require(script.Parent.Actors)
local CarryService = require(script.Parent.CarryService)
local Economy = require(ReplicatedStorage.Shared.Logic.Economy)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Noise = require(ReplicatedStorage.Shared.Logic.Noise)
local PlayerData = require(script.Parent.Parent.Data)

local NoiseService = {}

type Ear = {
	-- Where they were at the last measurement. nil when they were not in the house.
	Position: Vector3?,
	-- Studs per second, flat along the ground.
	Velocity: Vector3,
	EnteredAt: number,
	-- Recent noise. Fades with time.
	Loudness: number,
	BangAt: number,
}
-- Weak keys, so players who left are forgotten on their own.
local ears = setmetatable({} :: { [Actors.Actor]: Ear }, { __mode = "k" })
local bangs = 0

local function earFor(actor: Actors.Actor): Ear
	local ear = ears[actor]
	if not ear then
		ear = { Position = nil, Velocity = Vector3.zero, EnteredAt = 0, Loudness = 0, BangAt = -math.huge }
		ears[actor] = ear
	end
	return ear
end

local function shoes(actor: Actors.Actor): number
	local data = PlayerData.get(actor.Player)
	return if data then data.Upgrades.SoftShoes else 0
end

-- Measures the last `seconds`. Returns noise per second, sudden noise, and players in the house.
function NoiseService.listen(seconds: number): (number, number, number)
	local total, inside = 0, 0
	local fade = math.exp(-seconds * 2 / GameConfig.Giant.LoudnessMemorySeconds)
	for _, ear in ears do
		ear.Loudness *= fade
	end
	for _, actor in Actors.all() do
		local ear = earFor(actor)
		local here = Actors.position(actor)
		if not here or not LayoutConfig.isInside(here) then
			ear.Position = nil
			continue
		end
		inside += 1
		local before = ear.Position
		ear.Position = here
		if not before then
			ear.EnteredAt, ear.Velocity = os.clock(), Vector3.zero
			continue
		end
		-- Only sideways movement: falling is quiet.
		ear.Velocity = Vector3.new(here.X - before.X, 0, here.Z - before.Z) / seconds
		local speed = ear.Velocity.Magnitude
		local heavy = CarryService.hasHeavy(actor)
		local mode = Noise.trueMode(actor.Mode, speed, heavy)
		if mode then
			local noise = Economy.movementNoise(mode, heavy, shoes(actor))
			ear.Loudness += noise * seconds
			total += noise
		end
	end
	local sudden = bangs
	bangs = 0
	return Noise.together(total, inside), sudden, inside
end

-- One sudden noise, such as dropped food. Soft shoes do not help with those.
function NoiseService.bang(actor: Actors.Actor, position: Vector3, amount: number)
	local ear, now = earFor(actor), os.clock()
	if LayoutConfig.isInside(position) and now - ear.BangAt >= GameConfig.Noise.BangGapSeconds then
		ear.BangAt = now
		ear.Loudness += amount
		bangs += amount
	end
end

-- Who the giant would go for right now, where they are and how they are moving. Being picked makes them less interesting, so he
-- moves on to someone else who is also being loud.
function NoiseService.pickLoudest(): (Actors.Actor?, Vector3, Vector3)
	local best, bestLoudness = nil :: Actors.Actor?, GameConfig.Giant.LoudnessToNotice
	local where = Vector3.zero
	for actor, ear in ears do
		local here = Actors.position(actor)
		if
			ear.Loudness >= bestLoudness
			and here
			and LayoutConfig.isInside(here)
			and not LayoutConfig.isHidden(here)
			and os.clock() - ear.EnteredAt >= GameConfig.Giant.SafeOnEntrySeconds
		then
			best, bestLoudness, where = actor, ear.Loudness, here
		end
	end
	if not best then
		return nil, where, where
	end
	ears[best].Loudness /= 2
	return best, where, ears[best].Velocity
end

-- After being caught or a nap, everyone starts fresh.
function NoiseService.forget(actor: Actors.Actor?)
	if actor then
		ears[actor] = nil
	else
		table.clear(ears)
		bangs = 0
	end
end

function NoiseService.start()
	CarryService.dropped:connect(function(actor: Actors.Actor, position: Vector3)
		NoiseService.bang(actor, position, GameConfig.Noise.DropFood)
	end)
end

return NoiseService
