--!strict
-- Steal, carry, return, deliver.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Characters = require(Shared:WaitForChild("Characters"))
local PlayerData = require(script.Parent.PlayerData)
local Remotes = require(script.Parent.Remotes)
local State = require(script.Parent.State)
local Items = require(script.Parent.Items)

type Item = State.Item
type Session = State.Session

local Stealing = {}

local function clearCarry(thief: Session)
	local item = thief.carrying
	if item then
		item.thief = nil
	end
	thief.carrying = nil
	thief.carrySlot = nil
	thief.carryCharacter = nil
	thief.dirty = true
	thief.player:SetAttribute("Carrying", nil)
	State.applySpeed(thief)
end

local function steal(player: Player, item: Item)
	local thief = State.getReady(player)
	local owner = item.owner
	if not thief or not owner or item.gone or item.state ~= "Placed" or owner == thief then
		return
	end
	if not owner.ready or owner.closed or thief.carrying or State.isStunned(thief) then
		return
	end
	-- Exploit clients can trigger a prompt without holding it.
	local started = item.holdStarts[player]
	item.holdStarts[player] = nil
	if not started or os.clock() - started < Config.StealHoldTime * 0.75 then
		return
	end
	if State.isLocked(owner) then
		Remotes.notify(player, "That base is shielded.", "bad")
		return
	end
	local root = State.aliveRoot(player)
	-- Being inside the base stops grabs through the walls.
	if not root or not Items.inReach(item, root) or not State.inPart(owner.plot.zone, root.Position, 2) then
		return
	end
	local slot = State.freeSlot(thief)
	if not slot then
		Remotes.notify(player, "You have no free slot for that.", "bad")
		return
	end

	item.state = "Carried"
	item.thief = thief
	thief.carrying = item
	thief.carrySlot = slot
	thief.carryCharacter = player.Character
	thief.carryFrom = root.Position
	thief.carryStart = os.clock()
	thief.dirty = true
	player:SetAttribute("Carrying", item.id)
	State.applySpeed(thief)
	Items.carry(item, root)

	local name = Characters.ById[item.id].name
	Remotes.notify(player, `Get {name} back to your base!`, "info")
	Remotes.notify(owner.player, `{player.DisplayName} is stealing your {name}! Slap them!`, "bad")
	Remotes.fx("steal", root.Position, { id = item.id, userId = player.UserId })
end

-- Ends a theft in progress and stands the item back on its owner's pedestal.
function Stealing.cancel(thief: Session, thiefText: string?, ownerText: string?)
	local item = thief.carrying
	if not item then
		return
	end
	clearCarry(thief)
	local owner = item.owner
	Items.place(item)
	if thiefText and not thief.closed then
		Remotes.notify(thief.player, thiefText, "bad")
	end
	if owner and ownerText and not owner.closed then
		Remotes.notify(owner.player, ownerText, "good")
	end
end

-- Cancels every theft of this session's items.
function Stealing.cancelAgainst(owner: Session, thiefText: string)
	for _, item in owner.items do
		if item.thief then
			Stealing.cancel(item.thief, thiefText, nil)
		end
	end
end

local function deliver(thief: Session, item: Item, position: Vector3)
	local owner = item.owner :: Session
	local oldSlot, newSlot = item.slot :: number, thief.carrySlot :: number
	clearCarry(thief)

	owner.items[oldSlot] = nil
	owner.dirty = true
	thief.items[newSlot] = item
	item.owner = thief
	item.slot = newSlot

	-- The two saves are separate keys, so write the loser first. Until that lands, the thief's
	-- snapshot leaves the item out (see State.openHolds) and a crash cannot duplicate it.
	local ownerProfile, thiefProfile = owner.profile, thief.profile
	item.holds = State.openHolds(thief, item)
	if ownerProfile and thiefProfile then
		ownerProfile.revision += 1
		local revision = ownerProfile.revision
		table.insert(item.holds, { profile = ownerProfile, revision = revision })
		PlayerData.track(function()
			PlayerData.flush(ownerProfile, revision)
			PlayerData.flush(thiefProfile)
		end)
	end

	Items.place(item)
	State.discover(thief, item.id)
	local name = Characters.ById[item.id].name
	Remotes.notify(thief.player, `You stole {name}!`, "good")
	Remotes.notify(owner.player, `{thief.player.DisplayName} got away with your {name}.`, "bad")
	Remotes.fx("steal", position, { id = item.id, userId = thief.player.UserId, delivered = true })
end

function Stealing.step()
	for player, thief in State.sessions do
		local item = thief.carrying
		if not item then
			continue
		end
		local root = State.aliveRoot(player)
		-- A respawned character must not inherit the carry: it spawns inside its own zone.
		if not root or player.Character ~= thief.carryCharacter then
			Stealing.cancel(thief, "You dropped it!", "Your brainrot came back!")
			continue
		end
		if State.inPart(thief.plot.zone, root.Position, 0) then
			-- Teleporting home does not help: the trip must have taken a plausible time.
			local distance = (root.Position - thief.carryFrom).Magnitude
			if os.clock() - thief.carryStart >= distance / (Config.CarrySpeed * 1.5) then
				deliver(thief, item, root.Position)
			end
		end
	end
end

function Stealing.init()
	Items.onSteal = steal
end

return Stealing
