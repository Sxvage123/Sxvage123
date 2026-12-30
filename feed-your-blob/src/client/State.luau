--!strict
-- What the server has told us, and nothing else. Views read from here and listen for changes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)

export type Me = {
	Pen: number,
	Coins: number,
	Income: number,
	Growth: number,
	Form: string,
	Slots: number,
	Mode: string,
	Trophies: number,
	Upgrades: { [string]: number },
	-- How many blobs of each form broke out.
	Book: { [string]: number },
	-- What was earned before this visit.
	Away: { Coins: number, Seconds: number, Full: boolean }?,
	-- Game passes. Missing means Roblox did not answer yet.
	Owned: { [string]: boolean },
	-- Paid for and not used yet.
	Owed: { [string]: number },
	Wear: { [string]: string },
	-- The last of GameConfig.Tutorial.Steps they reached.
	Tutorial: number,
}
export type Pen = {
	UserId: number,
	Name: string,
	Growth: number?,
	Form: string?,
	Trophies: number?,
	Level: number?,
	Hat: string?,
	Skin: string?,
}

local State = {}

State.me = nil :: Me?
State.pens = {} :: { [number]: Pen }
State.foods = {} :: { [number]: number }
State.carry = {} :: { [number]: { number } }
-- The spot that was emptied most recently: where food in someone's new trail came from.
State.lastTaken = nil :: number?

export type Giant = { Phase: "Asleep" | "Stirring" | "Awake", Ends: number?, By: string? }
State.giant = { Phase = "Asleep" } :: Giant
State.noise = 0
-- Pots that were knocked over, and which way they fell.
State.pots = {} :: { [number]: Vector3 }

-- When the giant can be woken for Robux again, in server time.
State.wakeReadyAt = 0

State.meChanged = Signal.new()
State.penChanged = Signal.new() -- (pen)
State.foodChanged = Signal.new() -- (spot)
State.carryChanged = Signal.new() -- (pen, countBefore)
State.fed = Signal.new() -- (pen, foods, growthBefore, growthAfter)
State.brokeOut = Signal.new() -- (pen, form, growth)
State.bought = Signal.new() -- (item, waiting)
State.refused = Signal.new() -- (request, reason, spot)
State.giantChanged = Signal.new() -- (phaseBefore)
State.noiseChanged = Signal.new()
State.slam = Signal.new() -- (circle, hitAt) hitAt is server time
State.potChanged = Signal.new() -- (pot)
State.caught = Signal.new() -- (pen, foods)

local HELLO_RETRY_SECONDS = 6
local meAt = 0

function State.myPen(): number?
	return State.me and State.me.Pen
end

-- Coins tick up here between messages from the server.
function State.coinsNow(): number
	local me = State.me
	return if me then me.Coins + me.Income * (os.clock() - meAt) else 0
end

function State.start()
	local function on(name: string, handler: (...any) -> ())
		Remotes.get(name).OnClientEvent:Connect(handler)
	end
	on("Me", function(me)
		State.me = me
		meAt = os.clock()
		State.meChanged:fire()
	end)
	on("Pen", function(pen, info)
		State.pens[pen] = info
		if not info and State.carry[pen] then
			State.carry[pen] = nil
			State.carryChanged:fire(pen, 0)
		end
		State.penChanged:fire(pen)
	end)
	on("Food", function(spot, food)
		State.foods[spot] = food
		if food == 0 then
			State.lastTaken = spot
		end
		State.foodChanged:fire(spot)
	end)
	on("AllFood", function(text)
		for spot = 1, #text do
			State.foods[spot] = string.byte(text, spot)
			State.foodChanged:fire(spot)
		end
	end)
	on("Carry", function(pen, foods)
		local before = #(State.carry[pen] or {})
		State.carry[pen] = foods
		State.carryChanged:fire(pen, before)
	end)
	on("Fed", function(pen, foods, before, after)
		State.fed:fire(pen, foods, before, after)
	end)
	on("BrokeOut", function(pen, form, growth)
		State.brokeOut:fire(pen, form, growth)
	end)
	on("Giant", function(giant)
		local before = State.giant.Phase
		State.giant = giant
		State.giantChanged:fire(before)
	end)
	on("Noise", function(level)
		State.noise = level
		State.noiseChanged:fire()
	end)
	on("Slam", function(circle, hitAt)
		State.slam:fire(circle, hitAt)
	end)
	on("Pot", function(pot, way)
		State.pots[pot] = way
		State.potChanged:fire(pot)
	end)
	on("Caught", function(pen, foods)
		State.caught:fire(pen, foods)
	end)
	on("Bought", function(item, waiting)
		State.bought:fire(item, waiting)
	end)
	on("WakeReady", function(at)
		State.wakeReadyAt = at
	end)
	on("Refused", function(request, reason, spot)
		State.refused:fire(request, reason, spot)
	end)

	-- Everything is listening now. Ask again if the answer gets lost.
	task.spawn(function()
		while #State.foods == 0 do
			Remotes.get("Hello"):FireServer()
			task.wait(HELLO_RETRY_SECONDS)
		end
	end)
end

return State
