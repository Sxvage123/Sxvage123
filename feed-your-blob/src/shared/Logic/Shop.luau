--!strict
-- Looks things up in the shop's list. Pure: no Roblox objects, no clock.
local ShopConfig = require(script.Parent.Parent.Config.ShopConfig)

export type Item = ShopConfig.Item
export type Look = ShopConfig.Look

local Shop = {}

local byId: { [string]: Item } = {}
for _, item in ShopConfig.Items do
	byId[item.Id] = item
end

function Shop.item(id: any): Item?
	return if type(id) == "string" then byId[id] else nil
end

function Shop.look(id: any): Look?
	return if type(id) == "string" then ShopConfig.Looks[id] else nil
end

-- An item nobody created on Roblox yet is hidden.
function Shop.isForSale(item: Item): boolean
	return item.RobloxId > 0
end

function Shop.isOpen(): boolean
	for _, item in ShopConfig.Items do
		if Shop.isForSale(item) then
			return true
		end
	end
	return false
end

function Shop.find(kind: string, robloxId: number): Item?
	for _, item in ShopConfig.Items do
		if item.Kind == kind and item.RobloxId == robloxId and Shop.isForSale(item) then
			return item
		end
	end
	return nil
end

-- The look someone chose for a slot, if they (still) own it.
function Shop.worn(slot: string, wear: { [string]: string }, owned: { [string]: boolean }): string?
	local id = wear[slot]
	local look = Shop.look(id)
	return if look and look.Slot == slot and owned[look.Item] then id else nil
end

function Shop.extraSlots(owned: { [string]: boolean }): number
	return if owned.MoreSlots then byId.MoreSlots.Slots or 0 else 0
end

return Shop
