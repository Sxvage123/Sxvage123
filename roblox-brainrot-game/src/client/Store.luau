--!strict
-- Latest server state plus change listeners.
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))

export type Item = { id: string, mutation: string }
export type State = {
	cash: number,
	pending: number,
	rebirths: number,
	slots: number,
	rebirthCost: number,
	inventory: { [string]: Item },
	index: { [string]: boolean },
	lockedUntil: number,
	lockReadyAt: number,
	carrying: string?,
	plotIndex: number,
}

local Store = {}

Store.ready = false
Store.state = {
	cash = 0,
	pending = 0,
	rebirths = 0,
	slots = Config.BaseSlots,
	rebirthCost = Config.RebirthBaseCost,
	inventory = {},
	index = {},
	lockedUntil = 0,
	lockReadyAt = 0,
	carrying = nil,
	plotIndex = 0,
} :: State

local listeners: { (State, State, boolean) -> () } = {}

-- fn(new, old, isFirst)
function Store.onChange(fn: (State, State, boolean) -> ())
	table.insert(listeners, fn)
end

local function num(value: any, fallback: number): number
	return if type(value) == "number" and value == value then value else fallback
end

function Store.set(raw: any)
	if type(raw) ~= "table" then
		return
	end
	local old = Store.state
	local inventory: { [string]: Item } = {}
	for slot, item in if type(raw.inventory) == "table" then raw.inventory else {} do
		if type(item) == "table" and type(item.id) == "string" then
			inventory[tostring(slot)] = { id = item.id, mutation = item.mutation or "Normal" }
		end
	end
	local new: State = {
		cash = num(raw.cash, old.cash),
		pending = num(raw.pending, 0),
		rebirths = num(raw.rebirths, old.rebirths),
		slots = num(raw.slots, old.slots),
		rebirthCost = num(raw.rebirthCost, old.rebirthCost),
		inventory = inventory,
		index = if type(raw.index) == "table" then raw.index else old.index,
		lockedUntil = num(raw.lockedUntil, 0),
		lockReadyAt = num(raw.lockReadyAt, 0),
		carrying = if type(raw.carrying) == "string" and raw.carrying ~= "" then raw.carrying else nil,
		plotIndex = num(raw.plotIndex, old.plotIndex),
	}
	local first = not Store.ready
	Store.ready = true
	Store.state = new
	for _, fn in listeners do
		task.spawn(fn, new, old, first)
	end
end

function Store.count(map: { [string]: any }): number
	local total = 0
	for _ in map do
		total += 1
	end
	return total
end

return Store
