--!strict
-- Decides where a new player should go next: the nearest good food, or home to the blob. It only
-- decides; GuideView draws the arrows. Over once they brought food from the countertop.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actions = require(script.Parent.Actions)
local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local Economy = require(ReplicatedStorage.Shared.Logic.Economy)
local FoodConfig = require(ReplicatedStorage.Shared.Config.FoodConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Interaction = require(script.Parent.Interaction)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Route = require(ReplicatedStorage.Shared.Logic.Route)
local State = require(script.Parent.State)

local Guide = {}

export type Goal = { Kind: "Food" | "Home", Spot: number?, At: Vector3 }

Guide.goal = nil :: Goal?
Guide.path = {} :: { Vector3 }

local Settings = ClientConfig.Guide
local Steps = GameConfig.Tutorial.Steps
local FIRST_BITE = table.find(Steps, "FirstBite") :: number

function Guide.isOn(): boolean
	local me = State.me
	return me ~= nil and me.Trophies == 0 and me.Tutorial > 0 and me.Tutorial < #Steps
end

-- Still on the way to the very first bite.
function Guide.isFirstTrip(): boolean
	local me = State.me
	return Guide.isOn() and (me :: State.Me).Tutorial < FIRST_BITE
end

-- Roughly how far it is to walk. Exact would be slow for this many places.
local function howFar(from: Vector3, to: Vector3): number
	local door = LayoutConfig.Door.Center
	if to.Y > 12 and from.Y < 12 then
		return howFar(from, Route.RampFoot) + (Route.RampTop - to).Magnitude
	elseif from.Z > door.Z and to.Z < door.Z then
		return (from - door).Magnitude + (door - to).Magnitude
	end
	return (from - to).Magnitude
end

local function bestFood(from: Vector3): number?
	local me = State.me :: State.Me
	local room = if Economy.isRoomUnlocked(GameConfig.Tutorial.NextRoom, Economy.sizeFor(me.Growth)) then GameConfig.Tutorial.NextRoom else "Floor"
	local current = Guide.goal and Guide.goal.Spot
	local best, bestCost = nil :: number?, math.huge
	for spot, place in LayoutConfig.Spots do
		local food = State.foods[spot] or 0
		if place.Room ~= room or food == 0 or Actions.isTaking(spot) then
			continue
		end
		local cost = howFar(from, place.Position)
		if me.Growth == 0 and FoodConfig.List[food].Id ~= Settings.FirstFood then
			-- That is what the blob is dreaming of.
			cost += Settings.OtherFoodCost
		end
		if spot == current then
			-- An arrow that keeps jumping around is no help.
			cost -= Settings.StickToIt
		end
		if cost < bestCost then
			best, bestCost = spot, cost
		end
	end
	return best
end

local function decide(from: Vector3): Goal?
	local me = State.me :: State.Me
	local carrying = #Actions.carrying()
	local spot = if Actions.freeSlots() > 0 then bestFood(from) else nil
	if spot then
		local at = LayoutConfig.Spots[spot].Position
		-- With food in hand, only if there is more right here.
		if carrying == 0 or howFar(from, at) < Settings.OneMoreStuds then
			return { Kind = "Food", Spot = spot, At = at }
		end
	end
	return if carrying > 0 then { Kind = "Home", At = LayoutConfig.Pens[me.Pen].Spawn } else nil
end

function Guide.refresh()
	local from = Interaction.myPosition()
	if not from or not Guide.isOn() then
		Guide.goal, Guide.path = nil, {}
		return
	end
	local goal = decide(from)
	Guide.goal = goal
	if goal then
		local ground = LayoutConfig.groundUnder(from)
		Guide.path = Route.find(if ground then ground.Position else from, goal.At)
		if goal.Kind == "Home" then
			-- All the way to the bowl, so the arrows last until the button lights up.
			local pen = LayoutConfig.Pens[(State.me :: State.Me).Pen]
			table.insert(Guide.path, pen.Center + (pen.Spawn - pen.Center).Unit * LayoutConfig.PenBowl.Distance)
		end
	else
		Guide.path = {}
	end
end

function Guide.start()
	Actions.carryChanged:connect(Guide.refresh)
	task.spawn(function()
		while true do
			Guide.refresh()
			task.wait(Settings.LookEvery)
		end
	end)
end

return Guide
