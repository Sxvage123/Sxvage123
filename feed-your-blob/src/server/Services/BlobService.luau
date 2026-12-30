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

function BlobService.start()
	PlayerData.onReady(function(player)
		local actor = Actors.get(player)
		if actor then
			Broadcast.pen(actor)
			Broadcast.me(player)
		end
	end)
	local sinceCoins, sinceSync = 0, 0
	RunService.Heartbeat:Connect(function(delta)
		sinceCoins += delta
		sinceSync += delta
		if sinceCoins < 1 then
			return
		end
		local elapsed = sinceCoins
		sinceCoins = 0
		local sync = sinceSync >= GameConfig.CoinSyncSeconds
		if sync then
			sinceSync = 0
		end
		for player in Actors.all() do
			local data = PlayerData.get(player)
			if data then
				data.Coins += elapsed * Economy.incomePerSecond(data.Blob, data.Trophies, false)
				if sync then
					Broadcast.me(player)
				end
			end
		end
	end)
end

return BlobService
