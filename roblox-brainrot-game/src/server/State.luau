--!strict
-- Live session registry, shared types and pure helpers.
--
-- Ownership invariant: an item is in exactly one session's `items` table from purchase onwards.
-- A stolen item stays in the victim's table (state "Carried") until the thief delivers it.
-- Every transition is a single non-yielding step, so handlers cannot interleave.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Characters = require(Shared:WaitForChild("Characters"))
local PlayerData = require(script.Parent.PlayerData)
local Remotes = require(script.Parent.Remotes)

export type Plot = {
	index: number,
	model: Model,
	spawn: CFrame,
	slots: { CFrame },
	slotParts: { BasePart },
	collectPart: BasePart,
	lockPart: BasePart,
	shield: BasePart,
	zone: BasePart,
	sign: TextLabel,
	cashLabel: TextLabel,
	lockLabel: TextLabel,
}

-- The item may not be saved for its new owner until `profile` has saved `revision` without it.
export type Hold = { profile: PlayerData.Profile, revision: number }

export type Item = {
	id: string,
	mutation: string,
	state: string, -- Belt | Walking | Placed | Carried
	owner: Session?,
	slot: number?,
	thief: Session?,
	holds: { Hold },
	gone: boolean,
	model: Model?,
	root: BasePart?,
	partCount: number,
	conns: { RBXScriptConnection },
	holdStarts: { [Player]: number },
	dist: number, -- belt progress
	path: { Vector3 }, -- remaining waypoints while walking
}

export type Session = {
	player: Player,
	plot: Plot,
	profile: PlayerData.Profile?,
	ready: boolean,
	closed: boolean,
	cash: number,
	pending: number,
	rebirths: number,
	index: { [string]: boolean },
	items: { [number]: Item },
	carrying: Item?,
	carrySlot: number?,
	carryCharacter: Model?,
	carryFrom: Vector3,
	carryStart: number,
	lockedUntil: number,
	lockReadyAt: number,
	shieldUp: boolean,
	stunnedUntil: number,
	slapImmuneUntil: number,
	lastCollectFx: number,
	nextSave: number,
	dirty: boolean,
	calls: { [string]: number },
	conns: { RBXScriptConnection },
	charConns: { RBXScriptConnection },
	cashStat: IntValue?,
	rebirthStat: IntValue?,
}

local MAX_CASH = 1e15

local State = {}
State.sessions = {} :: { [Player]: Session }
State.event = nil :: any -- active entry of Config.Events, set by Events

function State.new(player: Player, plot: Plot): Session
	local session: Session = {
		player = player,
		plot = plot,
		profile = nil,
		ready = false,
		closed = false,
		cash = Config.StartingCash,
		pending = 0,
		rebirths = 0,
		index = {},
		items = {},
		carrying = nil,
		carrySlot = nil,
		carryCharacter = nil,
		carryFrom = Vector3.zero,
		carryStart = 0,
		lockedUntil = 0,
		lockReadyAt = 0,
		shieldUp = false,
		stunnedUntil = 0,
		slapImmuneUntil = 0,
		lastCollectFx = 0,
		nextSave = os.clock() + Config.AutosaveInterval,
		dirty = false,
		calls = {},
		conns = {},
		charConns = {},
		cashStat = nil,
		rebirthStat = nil,
	}
	State.sessions[player] = session
	return session
end

-- Only returns sessions whose data is loaded and whose player is still here.
function State.getReady(player: Player): Session?
	local session = State.sessions[player]
	if session and session.ready and not session.closed then
		return session
	end
	return nil
end

-- Per-player rate limit for remotes.
function State.allow(session: Session, key: string, interval: number): boolean
	local now = os.clock()
	if now - (session.calls[key] or -math.huge) < interval then
		return false
	end
	session.calls[key] = now
	return true
end

function State.disconnectAll(conns: { RBXScriptConnection })
	for _, conn in conns do
		conn:Disconnect()
	end
	table.clear(conns)
end

-- World ------------------------------------------------------------------------------------------

function State.aliveRoot(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	if not character or not character.Parent then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root, humanoid
	end
	return nil, nil
end

function State.inPart(part: BasePart, position: Vector3, margin: number): boolean
	local p = part.CFrame:PointToObjectSpace(position)
	local half = part.Size / 2
	return math.abs(p.X) <= half.X + margin and math.abs(p.Y) <= half.Y + margin and math.abs(p.Z) <= half.Z + margin
end

function State.nearOwnBase(session: Session): boolean
	local root = State.aliveRoot(session.player)
	return root ~= nil and State.inPart(session.plot.zone, root.Position, 12)
end

-- Horizontal unit vector pointing out of the plot through its entrance.
function State.outward(plot: Plot): Vector3
	local d = plot.shield.Position - plot.zone.Position
	local flat = Vector3.new(d.X, 0, d.Z)
	if flat.Magnitude < 0.1 then
		return Vector3.new(plot.spawn.LookVector.X, 0, plot.spawn.LookVector.Z).Unit
	end
	return flat.Unit
end

function State.isStunned(session: Session): boolean
	return os.clock() < session.stunnedUntil
end

function State.isLocked(session: Session): boolean
	return workspace:GetServerTimeNow() < session.lockedUntil
end

function State.applySpeed(session: Session)
	local _, humanoid = State.aliveRoot(session.player)
	if humanoid then
		humanoid.WalkSpeed = if State.isStunned(session)
			then 0
			elseif session.carrying then Config.CarrySpeed
			else Config.WalkSpeed
	end
end

-- Economy ----------------------------------------------------------------------------------------

function State.slotCount(session: Session): number
	return math.min(Config.MaxSlots, Config.BaseSlots + session.rebirths * Config.SlotsPerRebirth)
end

-- A slot promised to a brainrot being carried here counts as taken.
function State.freeSlot(session: Session): number?
	for slot = 1, State.slotCount(session) do
		if not session.items[slot] and session.carrySlot ~= slot then
			return slot
		end
	end
	return nil
end

function State.baseIncome(item: Item): number
	return Characters.ById[item.id].income * Config.Mutations[item.mutation].multiplier
end

function State.incomePerSecond(session: Session): number
	local total = 0
	for _, item in session.items do
		if item.state == "Placed" then
			total += State.baseIncome(item)
		end
	end
	return total * (1 + session.rebirths * Config.RebirthIncomeBonus)
end

function State.eventMultiplier(field: string): number
	local active = State.event
	return if active then active[field] or 1 else 1
end

function State.rebirthCost(session: Session): number
	return Config.RebirthBaseCost * Config.RebirthCostGrowth ^ session.rebirths
end

function State.sellPrice(item: Item): number
	return math.floor(Characters.ById[item.id].price * Config.SellFraction)
end

function State.addCash(session: Session, amount: number)
	session.cash = math.clamp(session.cash + amount, 0, MAX_CASH)
	session.dirty = true
end

function State.addPending(session: Session, amount: number)
	session.pending = math.clamp(session.pending + amount, 0, MAX_CASH)
	session.dirty = true
end

function State.discover(session: Session, id: string)
	-- The client announces new entries itself when it sees the index grow.
	session.index[id] = true
	session.dirty = true
end

-- Persistence ------------------------------------------------------------------------------------

-- Holds that still prevent `item` from being saved for `session`.
function State.openHolds(session: Session, item: Item): { Hold }
	local open: { Hold } = {}
	for _, hold in item.holds do
		local profile = hold.profile
		if profile ~= session.profile and profile.persistent and profile.savedRevision < hold.revision then
			table.insert(open, hold)
		end
	end
	return open
end

function State.snapshot(session: Session): any
	local inventory = {}
	for slot, item in session.items do
		if #State.openHolds(session, item) == 0 then
			table.insert(inventory, { slot = slot, id = item.id, mutation = item.mutation })
		end
	end
	return {
		cash = session.cash,
		pending = session.pending,
		rebirths = session.rebirths,
		index = table.clone(session.index),
		inventory = inventory,
	}
end

-- Final save of a departed session.
function State.finalSave(session: Session)
	local profile = session.profile
	if not profile then
		return
	end
	for _, item in session.items do
		for _, hold in State.openHolds(session, item) do
			PlayerData.flush(hold.profile, hold.revision)
		end
	end
	PlayerData.release(profile)
end

-- Replication ------------------------------------------------------------------------------------

function State.send(session: Session)
	session.dirty = false
	local inventory = {}
	for slot, item in session.items do
		inventory[tostring(slot)] = { id = item.id, mutation = item.mutation }
	end
	Remotes.State:FireClient(session.player, {
		cash = session.cash,
		pending = session.pending,
		rebirths = session.rebirths,
		slots = State.slotCount(session),
		rebirthCost = State.rebirthCost(session),
		inventory = inventory,
		index = session.index,
		lockedUntil = session.lockedUntil,
		lockReadyAt = session.lockReadyAt,
		carrying = if session.carrying then session.carrying.id else nil,
		plotIndex = session.plot.index,
	})
	if session.cashStat then
		session.cashStat.Value = math.floor(session.cash)
	end
	if session.rebirthStat then
		session.rebirthStat.Value = session.rebirths
	end
end

function State.flushDirty()
	for player, session in State.sessions do
		if session.ready and session.dirty and player.Parent == Players then
			State.send(session)
		end
	end
end

return State
