--!strict
-- Works out what the one big button would do right now: grab the nearest food, feed the blob, or
-- let a full-grown blob break out, or nothing, and why.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actions = require(script.Parent.Actions)
local Economy = require(ReplicatedStorage.Shared.Logic.Economy)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Signal = require(ReplicatedStorage.Shared.Signal)
local State = require(script.Parent.State)

export type Target = {
	Kind: "Grab" | "Feed" | "BreakOut" | "Full" | "Locked" | "None",
	Spot: number?,
	Food: number?,
	-- The blob size that opens the room, when Kind is "Locked".
	NeedsSize: number?,
}

local Interaction = {}

local NONE: Target = { Kind = "None" }
Interaction.target = NONE
Interaction.changed = Signal.new() -- (target)
Interaction.askedToBreakOut = Signal.new()
-- Off while a window is open, so nobody grabs things by accident behind it.
Interaction.enabled = true

local LOOK_EVERY = 0.1

function Interaction.myPosition(): Vector3?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function find(): Target
	local here, me = Interaction.myPosition(), State.me
	if not here or not me then
		return NONE
	end
	local limits = GameConfig.Carry
	local home = LayoutConfig.Pens[me.Pen].Center - here
	if home.X ^ 2 + home.Z ^ 2 <= limits.FeedPromptDistance ^ 2 and math.abs(home.Y) <= limits.FeedHeight then
		if #Actions.carrying() > 0 then
			return { Kind = "Feed" }
		elseif Actions.isReadyToBreakOut() then
			return { Kind = "BreakOut" }
		end
	end
	local best, bestDistance = nil :: number?, limits.GrabPromptDistance ^ 2
	for spot, place in LayoutConfig.Spots do
		local away = place.Position - here
		local distance = away.X ^ 2 + away.Z ^ 2
		if distance <= bestDistance and math.abs(away.Y) <= limits.GrabHeight then
			if (State.foods[spot] or 0) > 0 and not Actions.isTaking(spot) then
				best, bestDistance = spot, distance
			end
		end
	end
	if not best then
		return NONE
	end
	local room = LayoutConfig.Spots[best].Room
	if not Economy.isRoomUnlocked(room, Economy.sizeFor(me.Growth)) then
		for _, info in GameConfig.Rooms do
			if info.Id == room then
				return { Kind = "Locked", Spot = best, Food = State.foods[best], NeedsSize = info.UnlockSize }
			end
		end
	end
	return { Kind = if Actions.freeSlots() > 0 then "Grab" else "Full", Spot = best, Food = State.foods[best] }
end

function Interaction.refresh()
	local target, before = find(), Interaction.target
	if target.Kind ~= before.Kind or target.Spot ~= before.Spot or target.Food ~= before.Food then
		Interaction.target = target
		Interaction.changed:fire(target)
	end
end

-- The big button, the E key and the gamepad all end up here.
function Interaction.press()
	if not Interaction.enabled then
		return
	end
	Interaction.refresh()
	local target = Interaction.target
	if target.Kind == "BreakOut" then
		Interaction.askedToBreakOut:fire()
	elseif target.Kind == "Grab" and target.Spot then
		Actions.grab(target.Spot)
	elseif target.Kind == "Feed" then
		Actions.feed()
	elseif target.Kind ~= "None" then
		Actions.refused:fire("Grab", target.Kind, target.Spot)
	end
	Interaction.refresh()
end

function Interaction.start()
	Actions.carryChanged:connect(Interaction.refresh)
	task.spawn(function()
		while true do
			Interaction.refresh()
			task.wait(LOOK_EVERY)
		end
	end)
end

return Interaction
