--!strict
-- What this player wants to do. Everything shows up on screen at once, before the server answers,
-- and is quietly taken back if the server says no or never replies.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local Economy = require(ReplicatedStorage.Shared.Logic.Economy)
local FoodConfig = require(ReplicatedStorage.Shared.Config.FoodConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local State = require(script.Parent.State)

type Pending = { Spot: number, Food: number }
export type Mode = "Sneak" | "Walk" | "Sprint"

local Actions = {}

Actions.mode = "Walk" :: Mode
Actions.modeChanged = Signal.new() -- (mode)
Actions.carryChanged = Signal.new() -- () what we show in our own hands changed
Actions.feeding = Signal.new() -- (foods) we just threw these to the blob
Actions.refused = Signal.new() -- (request, reason, spot) worth telling the player about

local pending: { Pending } = {}
local feedAt = nil :: number?
local MODE_GAP_SECONDS = 0.12
local modeSent, modeQueued = "Walk", false

-- Food on this spot is already on its way to our hands.
function Actions.isTaking(spot: number): boolean
	for _, item in pending do
		if item.Spot == spot then
			return true
		end
	end
	return false
end

-- What our hands look like right now: what the server knows, plus what we just grabbed.
function Actions.carrying(): { number }
	if feedAt then
		return {}
	end
	local pen = State.myPen()
	local foods = if pen then table.clone(State.carry[pen] or {}) else {}
	for _, item in pending do
		table.insert(foods, item.Food)
	end
	return foods
end

function Actions.freeSlots(): number
	local me = State.me
	return if me then me.Slots - #Actions.carrying() else 0
end

function Actions.updateSpeed()
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local heavy = false
	for _, food in Actions.carrying() do
		heavy = heavy or FoodConfig.List[food].Heavy
	end
	humanoid.WalkSpeed = Economy.speedFor(Actions.mode, heavy)
end

local function changed()
	Actions.updateSpeed()
	Actions.carryChanged:fire()
end

local function forget(item: Pending): boolean
	local index = table.find(pending, item)
	if index then
		table.remove(pending, index)
		State.foodChanged:fire(item.Spot)
		changed()
	end
	return index ~= nil
end

function Actions.grab(spot: number)
	local food = State.foods[spot]
	if not food or food == 0 or Actions.isTaking(spot) or Actions.freeSlots() <= 0 then
		return
	end
	local item = { Spot = spot, Food = food }
	table.insert(pending, item)
	Remotes.get("Grab"):FireServer(spot)
	State.foodChanged:fire(spot)
	changed()
	task.delay(ClientConfig.PredictionSeconds, forget, item)
end

function Actions.feed()
	local foods = Actions.carrying()
	if feedAt or #foods == 0 then
		return
	end
	local now = os.clock()
	feedAt = now
	Remotes.get("Feed"):FireServer()
	Actions.feeding:fire(foods)
	changed()
	task.delay(ClientConfig.PredictionSeconds, function()
		if feedAt == now then
			feedAt = nil
			changed()
		end
	end)
end

function Actions.drop()
	if #Actions.carrying() > 0 and not feedAt then
		Remotes.get("Drop"):FireServer()
	end
end

-- Holding and letting go quickly must not flood the server, but the last choice always arrives.
local function sendMode()
	if modeQueued then
		return
	end
	modeQueued = true
	task.delay(MODE_GAP_SECONDS, function()
		modeQueued = false
		if modeSent ~= Actions.mode then
			modeSent = Actions.mode
			Remotes.get("SetMode"):FireServer(Actions.mode)
		end
	end)
end

function Actions.setMode(mode: Mode)
	if Actions.mode == mode then
		return
	end
	Actions.mode = mode
	Actions.updateSpeed()
	Actions.modeChanged:fire(mode)
	sendMode()
end

-- For on-screen buttons: tap to switch on, tap again to go back to walking.
function Actions.toggleMode(mode: Mode)
	Actions.setMode(if Actions.mode == mode then "Walk" else mode)
end

function Actions.start()
	State.carryChanged:connect(function(pen: number, before: number)
		if pen ~= State.myPen() then
			return
		end
		-- The server answers grabs in the order we sent them.
		local now = #(State.carry[pen] or {})
		for _ = 1, now - before do
			local item = table.remove(pending, 1)
			if item then
				State.foodChanged:fire(item.Spot)
			end
		end
		if now == 0 then
			feedAt = nil
		end
		changed()
	end)
	State.refused:connect(function(request: string, reason: string, spot: number?)
		if request == "Grab" then
			for _, item in pending do
				if item.Spot == spot or spot == nil then
					forget(item)
					break
				end
			end
		elseif request == "Feed" then
			feedAt = nil
			changed()
		end
		Actions.refused:fire(request, reason, spot)
	end)
	State.meChanged:connect(function()
		Actions.updateSpeed()
	end)
end

return Actions
