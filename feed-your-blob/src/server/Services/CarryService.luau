--!strict
-- Grabbing, carrying, dropping, and how fast that lets you move. Carried food is only a list here.
-- Players see it float behind them; nothing is ever attached to an avatar.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actors = require(script.Parent.Actors)
local Broadcast = require(script.Parent.Broadcast)
local Economy = require(ReplicatedStorage.Shared.Logic.Economy)
local FoodConfig = require(ReplicatedStorage.Shared.Config.FoodConfig)
local FoodService = require(script.Parent.FoodService)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local PenService = require(script.Parent.PenService)
local PlayerData = require(script.Parent.Parent.Data)
local Shop = require(ReplicatedStorage.Shared.Logic.Shop)
local Signal = require(ReplicatedStorage.Shared.Signal)

local CarryService = {}

CarryService.grabbed = Signal.new() -- (actor, food)
CarryService.dropped = Signal.new() -- (actor, position)

function CarryService.hasHeavy(actor: Actors.Actor): boolean
	for _, item in actor.Carry do
		if FoodConfig.List[item.Food].Heavy then
			return true
		end
	end
	return false
end

function CarryService.updateSpeed(actor: Actors.Actor)
	local humanoid = Actors.humanoid(actor)
	if humanoid then
		humanoid.WalkSpeed = Economy.speedFor(actor.Mode, CarryService.hasHeavy(actor))
	end
end

-- Takes everything they carry and returns it. Used for feeding, dying and being caught.
function CarryService.empty(actor: Actors.Actor): { number }
	local foods = {}
	for index, item in actor.Carry do
		foods[index] = item.Food
	end
	if #foods > 0 then
		table.clear(actor.Carry)
		CarryService.updateSpeed(actor)
		Broadcast.carry(actor)
	end
	return foods
end

function CarryService.setMode(actor: Actors.Actor, mode: any)
	if mode ~= "Sneak" and mode ~= "Walk" and mode ~= "Sprint" then
		return
	end
	actor.Mode = mode
	CarryService.updateSpeed(actor)
end

-- Returns why not, or nil when it worked.
function CarryService.grab(actor: Actors.Actor, spot: any): string?
	local data = PlayerData.get(actor.Player)
	local place = type(spot) == "number" and LayoutConfig.Spots[spot]
	if not data or not place then
		return "Invalid"
	end
	if not Economy.isRoomUnlocked(place.Room, Economy.sizeFor(data.Blob.Growth)) then
		return "Locked"
	end
	if #actor.Carry >= Economy.carrySlots(data.Upgrades.CarrySlots, Shop.extraSlots(actor.Owned)) then
		return "Full"
	end
	local limits = GameConfig.Carry
	if not Actors.isNear(actor, place.Position, limits.GrabDistance, limits.GrabHeight) then
		return "TooFar"
	end
	if not Actors.traveledFairly(actor) then
		return "TooFast"
	end
	local food = FoodService.take(spot)
	if not food then
		return "Gone"
	end
	table.insert(actor.Carry, { Food = food, Spot = spot })
	Actors.markSeen(actor)
	CarryService.updateSpeed(actor)
	Broadcast.carry(actor)
	CarryService.grabbed:fire(actor, food)
	return nil
end

function CarryService.drop(actor: Actors.Actor)
	local position = Actors.position(actor)
	if not position or #actor.Carry == 0 then
		return
	end
	table.remove(actor.Carry)
	CarryService.updateSpeed(actor)
	Broadcast.carry(actor)
	CarryService.dropped:fire(actor, position)
end

function CarryService.start()
	PenService.characterReady:connect(function(actor: Actors.Actor, humanoid: Humanoid)
		-- A new body starts with empty hands.
		CarryService.empty(actor)
		CarryService.updateSpeed(actor)
		humanoid.Died:Once(function()
			CarryService.empty(actor)
		end)
	end)
end

return CarryService
