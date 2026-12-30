--!strict
-- Little pots standing around the kitchen. Walk or run into one and it clangs. Sneaking past is safe.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actors = require(script.Parent.Actors)
local Broadcast = require(script.Parent.Broadcast)
local CarryService = require(script.Parent.CarryService)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Noise = require(ReplicatedStorage.Shared.Logic.Noise)
local NoiseService = require(script.Parent.NoiseService)
local Signal = require(ReplicatedStorage.Shared.Signal)

local PotService = {}

PotService.knocked = Signal.new() -- (actor, pot)

local Rules = GameConfig.Pots
local downAt: { [number]: number } = {}
local seen = setmetatable({} :: { [Actors.Actor]: Vector3 }, { __mode = "k" })

local function flat(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
end

-- The closest someone came to a place while going straight from one point to another.
local function closest(from: Vector3, to: Vector3, place: Vector3): number
	local way = flat(to - from)
	local length = way:Dot(way)
	local share = if length > 0 then math.clamp(flat(place - from):Dot(way) / length, 0, 1) else 0
	return flat(from + way * share - place).Magnitude
end

local function isSameFloor(position: Vector3, pot: Vector3): boolean
	return math.abs(position.Y - pot.Y - 3) < Rules.Height
end

local function knock(actor: Actors.Actor, index: number, way: Vector3)
	downAt[index] = os.clock()
	Broadcast.pot(index, way.Unit)
	NoiseService.bang(actor, LayoutConfig.Pots[index], GameConfig.Noise.KnockPot)
	PotService.knocked:fire(actor, index)
end

local function checkPlayer(actor: Actors.Actor, here: Vector3, before: Vector3, seconds: number)
	local way = flat(here - before)
	local speed = way.Magnitude / seconds
	-- Faster than anyone can run means they were moved, for example taken home.
	if speed > GameConfig.Movement.Sprint.Speed * Rules.TeleportFactor then
		return
	end
	local mode = Noise.trueMode(actor.Mode, speed, CarryService.hasHeavy(actor))
	if not mode or mode == "Sneak" then
		return
	end
	for index, pot in LayoutConfig.Pots do
		if not downAt[index] and isSameFloor(here, pot) and closest(before, here, pot) <= Rules.Radius then
			knock(actor, index, way)
		end
	end
end

local function pickUp()
	for index, since in downAt do
		local pot = LayoutConfig.Pots[index]
		local ready = os.clock() - since >= Rules.DownSeconds
		for actor in seen do
			local here = Actors.position(actor)
			if here and isSameFloor(here, pot) and flat(here - pot).Magnitude < Rules.ClearDistance then
				ready = false
			end
		end
		if ready then
			downAt[index] = nil
			Broadcast.pot(index, nil)
		end
	end
end

function PotService.isDown(index: number): boolean
	return downAt[index] ~= nil
end

function PotService.start()
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(Rules.CheckSeconds)
			local now = os.clock()
			for _, actor in Actors.all() do
				local here, before = Actors.position(actor), seen[actor]
				seen[actor] = here :: any
				if here and before then
					checkPlayer(actor, here, before, now - last)
				end
			end
			pickUp()
			last = now
		end
	end)
end

return PotService
