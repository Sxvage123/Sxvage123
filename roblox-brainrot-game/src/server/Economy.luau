--!strict
-- Selling and rebirthing.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Characters = require(Shared:WaitForChild("Characters"))
local Format = require(Shared:WaitForChild("Format")) :: any
local PlayerData = require(script.Parent.PlayerData)
local Remotes = require(script.Parent.Remotes)
local State = require(script.Parent.State)
local Items = require(script.Parent.Items)
local Stealing = require(script.Parent.Stealing)
local Bases = require(script.Parent.Bases)

type Item = State.Item
type Session = State.Session

local Economy = {}

local function sell(session: Session, item: Item)
	local slot = item.slot
	-- Only pedestal items: one that is walking or being stolen cannot be cashed in.
	if item.gone or item.state ~= "Placed" or item.owner ~= session or not slot or session.items[slot] ~= item then
		return
	end
	session.items[slot] = nil
	local price = State.sellPrice(item)
	State.addCash(session, price)
	Items.destroy(item)
	Remotes.notify(session.player, `Sold {Characters.ById[item.id].name} for ${Format.short(price)}.`, "good")
end

function Economy.sellSlot(player: Player, slot: any)
	local session = State.getReady(player)
	if not session or type(slot) ~= "number" or not State.allow(session, "sell", 0.2) then
		return
	end
	local item = session.items[slot]
	if not item then
		return
	end
	if not State.nearOwnBase(session) then
		Remotes.notify(player, "Go back to your base to sell.", "bad")
		return
	end
	if item.state ~= "Placed" then
		Remotes.notify(player, "That one isn't on its pedestal.", "bad")
		return
	end
	sell(session, item)
end

function Economy.rebirth(player: Player)
	local session = State.getReady(player)
	if not session or not State.allow(session, "rebirth", 1) then
		return
	end
	local cost = State.rebirthCost(session)
	if session.cash < cost then
		Remotes.notify(player, "Rebirth costs $" .. Format.short(cost) .. ".", "bad")
		return
	end

	-- Settle thefts in both directions first, so no thief is left holding a wiped item.
	Stealing.cancel(session, "You dropped it to rebirth.", "Your brainrot came back!")
	Stealing.cancelAgainst(session, "Its owner rebirthed and it vanished!")
	local old = session.items
	session.items = {}
	for _, item in old do
		Items.destroy(item)
	end
	session.cash = Config.StartingCash
	session.pending = 0
	session.rebirths += 1
	session.dirty = true

	Bases.showSlots(session.plot, State.slotCount(session))

	local profile = session.profile
	if profile then
		PlayerData.track(function()
			PlayerData.flush(profile)
		end)
	end

	local root = State.aliveRoot(player)
	if root then
		Remotes.fx("rebirth", root.Position, { userId = player.UserId, rebirths = session.rebirths })
	end
	Remotes.notifyAll(`{player.DisplayName} reached rebirth {session.rebirths}!`, "epic")
end

function Economy.init()
	Items.onSell = function(player: Player, item: Item)
		local session = State.getReady(player)
		local root = State.aliveRoot(player)
		if session and root and Items.inReach(item, root) then
			sell(session, item)
		end
	end
end

return Economy
