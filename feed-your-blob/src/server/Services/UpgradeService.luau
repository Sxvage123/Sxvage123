--!strict
-- Upgrades bought with coins. The coins and the level sit in the same save, so one can never be
-- stored without the other.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actors = require(script.Parent.Actors)
local BlobService = require(script.Parent.BlobService)
local Broadcast = require(script.Parent.Broadcast)
local Economy = require(ReplicatedStorage.Shared.Logic.Economy)
local PlayerData = require(script.Parent.Parent.Data)
local Signal = require(ReplicatedStorage.Shared.Signal)

local UpgradeService = {}

UpgradeService.bought = Signal.new() -- (actor, upgrade, level, cost)

-- `level` is what the player wants it to become, and only the very next one can be bought. So a double
-- tap or a repeated message costs nothing. Returns why not, or nil when it worked.
function UpgradeService.buy(actor: Actors.Actor, upgrade: any, level: any): string?
	local data = PlayerData.get(actor.Player)
	if not data or type(upgrade) ~= "string" or type(level) ~= "number" then
		return "Invalid"
	end
	local levels = data.Upgrades :: any
	local now = levels[upgrade]
	if type(now) ~= "number" then
		return "Invalid"
	end
	local cost = Economy.upgradeCost(upgrade, now)
	if not cost or level ~= now + 1 then
		return "Invalid"
	end
	BlobService.payday()
	if data.Coins < cost then
		return "Poor"
	end
	data.Coins -= cost
	levels[upgrade] = level
	Broadcast.me(actor.Player)
	Broadcast.pen(actor)
	UpgradeService.bought:fire(actor, upgrade, level, cost)
	return nil
end

return UpgradeService
