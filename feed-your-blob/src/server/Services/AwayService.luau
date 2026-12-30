--!strict
-- Pays for the time someone was away, once, the moment their save is open.
--
-- The time comes from Roblox's servers, never from the player's device. Every save writes a new
-- "last seen" together with the coins: if a server crashes before saving, neither happened, and the
-- next visit pays for the whole time instead.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actors = require(script.Parent.Actors)
local Economy = require(ReplicatedStorage.Shared.Logic.Economy)
local PlayerData = require(script.Parent.Parent.Data)

local AwayService = {}

function AwayService.pay(player: Player, data: PlayerData.Data)
	local before = data.LastSeen
	-- A brand new player was never away. Neither was a practice blob.
	if before <= 0 then
		return
	end
	local away = os.time() - before
	local actor = Actors.get(player)
	local double = actor ~= nil and actor.Owned.DoubleCoins == true
	local income = Economy.incomePerSecond(data.Blob, data.Trophies, double)
	local coins = Economy.offlineEarnings(away, data.Upgrades.BiggerPen, income)
	if coins <= 0 then
		return
	end
	data.Coins += coins
	if actor then
		-- BlobService tells the player about their save in this same moment, including this.
		local most = Economy.offlineHours(data.Upgrades.BiggerPen) * 3600
		actor.Away = { Coins = coins, Seconds = math.min(away, most), Full = away >= most }
	end
end

-- Roblox needs a moment to say who has the 2x coins pass. When that comes after the pay, the other
-- half follows.
function AwayService.double(actor: Actors.Actor)
	local data = PlayerData.get(actor.Player)
	if data and actor.Away then
		data.Coins += actor.Away.Coins
		actor.Away.Coins *= 2
	end
end

function AwayService.start()
	PlayerData.onReady(AwayService.pay)
end

return AwayService
