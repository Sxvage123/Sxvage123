--!strict
-- Feeding, growing and earning.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Actors = require(script.Parent.Actors)
local Broadcast = require(script.Parent.Broadcast)
local CarryService = require(script.Parent.CarryService)
local Economy = require(ReplicatedStorage.Shared.Logic.Economy)
local FoodConfig = require(ReplicatedStorage.Shared.Config.FoodConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local PlayerData = require(script.Parent.Parent.Data)
local Signal = require(ReplicatedStorage.Shared.Signal)

local BlobService = {}

BlobService.sizedUp = Signal.new() -- (actor, sizeBefore, sizeAfter, form)
BlobService.brokeOut = Signal.new() -- (actor, form, trophies)

-- Coins each player's blob earned since someone last looked. Only for the dashboard.
BlobService.earned = setmetatable({}, { __mode = "k" }) :: any

local paidAt = os.clock()

-- Pays everyone for the time since the last payday. Call it before checking what someone can afford,
-- because their screen counts coins up smoothly.
function BlobService.payday()
	local now = os.clock()
	local elapsed = now - paidAt
	paidAt = now
	for player, actor in Actors.all() do
		local data = PlayerData.get(player)
		if data then
			local double = actor.Owned.DoubleCoins == true
			local pay = elapsed * Economy.incomePerSecond(data.Blob, data.Trophies, double)
			data.Coins += pay
			BlobService.earned[player] = (BlobService.earned[player] or 0) + pay
		end
	end
end

-- Returns why not, or nil when it worked.
function BlobService.feed(actor: Actors.Actor): string?
	local data = PlayerData.get(actor.Player)
	if not data then
		return "Invalid"
	end
	if #actor.Carry == 0 then
		return "Empty"
	end
	local limits, pen = GameConfig.Carry, LayoutConfig.Pens[actor.Pen]
	if not Actors.isNear(actor, pen.Center, limits.FeedDistance, limits.FeedHeight) then
		return "TooFar"
	end
	if not Actors.traveledFairly(actor) then
		return "TooFast"
	end
	Actors.markSeen(actor)

	local before = data.Blob.Growth
	local foods = CarryService.empty(actor)
	for _, food in foods do
		Economy.feed(data.Blob, FoodConfig.List[food].Id)
	end
	Broadcast.fed(actor, foods, before, data.Blob.Growth)
	Broadcast.pen(actor)
	Broadcast.me(actor.Player)

	local sizeBefore, sizeAfter = Economy.sizeFor(before), Economy.sizeFor(data.Blob.Growth)
	if sizeAfter > sizeBefore then
		BlobService.sizedUp:fire(actor, sizeBefore, sizeAfter, data.Blob.Form)
	end
	return nil
end

-- Swaps a full-grown blob for a trophy and a new tiny one. Returns why not, or nil when it worked.
function BlobService.breakOut(actor: Actors.Actor): string?
	local data = PlayerData.get(actor.Player)
	if not data then
		return "Invalid"
	end
	-- Food still in hand would make the new blob huge at once. It goes to the old one first.
	if #actor.Carry > 0 then
		return "HandsFull"
	end
	local limits, pen = GameConfig.Carry, LayoutConfig.Pens[actor.Pen]
	if not Actors.isNear(actor, pen.Center, limits.FeedDistance, limits.FeedHeight) then
		return "TooFar"
	end
	BlobService.payday()
	local growth = data.Blob.Growth
	local form = Economy.breakOut(data)
	if not form then
		return "TooSmall"
	end
	Broadcast.brokeOut(actor, form, growth)
	Broadcast.pen(actor)
	Broadcast.me(actor.Player)
	BlobService.brokeOut:fire(actor, form, data.Trophies)
	-- An hour of work deserves a save right now.
	task.spawn(PlayerData.save, actor.Player)
	return nil
end

function BlobService.start()
	PlayerData.onReady(function(player)
		local actor = Actors.get(player)
		if actor then
			Broadcast.pen(actor)
			Broadcast.me(player)
		end
	end)
	paidAt = os.clock()
	local sinceSync = 0
	RunService.Heartbeat:Connect(function(delta)
		sinceSync += delta
		if os.clock() - paidAt >= 1 then
			BlobService.payday()
		end
		if sinceSync >= GameConfig.CoinSyncSeconds then
			sinceSync = 0
			BlobService.payday()
			for player in Actors.all() do
				Broadcast.me(player)
			end
		end
	end)
end

return BlobService
