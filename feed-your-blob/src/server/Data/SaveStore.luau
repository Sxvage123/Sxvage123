--!strict
-- Saves one table per key, safely, on top of a Roblox DataStore.
--
-- Rules that keep players' progress safe:
--   * Only one server may use a save at a time. The save carries a lock with the owner's ID and
--     the time of its last write. A lock that has gone quiet belongs to a crashed server.
--   * Every write first checks that the lock is still ours. If not, nothing is written.
--   * A save that cannot be read or understood is never written over.
--   * Roblox can report a failure for a write that actually worked, so every step can be repeated.
local HttpService = game:GetService("HttpService")

local SaveStore = {}
SaveStore.__index = SaveStore

local Session = {}
Session.__index = Session

export type Options = {
	version: number,
	migrations: { [number]: (any) -> () },
	-- Repairs data in place and returns what was wrong.
	clean: (data: any, fallback: any?) -> { string },
	staleSeconds: number,
	lockedRetrySeconds: number,
	loadRetries: { number },
	releaseRetries: { number },
}

type StoreData = { store: GlobalDataStore, options: Options }
export type SaveStore = typeof(setmetatable({} :: StoreData, SaveStore))

type SessionData = {
	Data: any,
	_store: SaveStore,
	_key: string,
	_userIds: { number },
	_id: string,
	_state: "open" | "closing" | "closed" | "lost",
	_busy: boolean,
	_waiting: { thread },
	_good: any,
}
export type Session = typeof(setmetatable({} :: SessionData, Session))

-- "offline": Roblox's save service failed. "locked": another server is still using the save.
-- "newer": written by a newer version of the game. "damaged": could not be understood.
export type LoadProblem = "offline" | "locked" | "newer" | "damaged" | "cancelled"

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = deepCopy(item)
	end
	return copy
end

function SaveStore.new(store: GlobalDataStore, options: Options): SaveStore
	return setmetatable({ store = store, options = options }, SaveStore)
end

-- Turns whatever was stored into usable data, or says why it cannot.
function SaveStore._open(self: SaveStore, record: any): (any, LoadProblem?)
	local options = self.options
	if record == nil then
		local fresh = {}
		options.clean(fresh)
		return { Version = options.version, Data = fresh }, nil
	end
	if type(record) ~= "table" or type(record.Version) ~= "number" or type(record.Data) ~= "table" then
		return nil, "damaged"
	end
	if record.Version > options.version then
		return nil, "newer"
	end
	local before = deepCopy(record.Data)
	while record.Version < options.version do
		local migrate = options.migrations[record.Version]
		if not migrate or not pcall(migrate, record.Data) then
			return nil, "damaged"
		end
		record.Version += 1
	end
	local problems = options.clean(record.Data)
	if #problems > 0 then
		warn(`[Save] Repaired a save: {table.concat(problems, "; ")}`)
		-- Keep the original, so support can put back anything the repair got wrong.
		record.Damaged = before
	end
	return record, nil
end

-- Loads and locks a save. Pauses until it works or there is no point in trying longer.
-- `stillWanted` lets the caller cancel, for example when the player has left.
-- `onLocked` runs once if another server still holds the save, so the wait can be explained.
function SaveStore.load(
	self: SaveStore,
	key: string,
	userIds: { number },
	stillWanted: (() -> boolean)?,
	onLocked: (() -> ())?
): (Session?, LoadProblem?)
	local options = self.options
	local id = HttpService:GenerateGUID(false)
	local failures = 0
	local lockedUntil = nil :: number?
	while true do
		if stillWanted and not stillWanted() then
			return nil, "cancelled"
		end
		local record: any, problem: LoadProblem?
		local ok, message = pcall(function()
			-- Roblox may run this function several times, so it only ever looks at its input.
			self.store:UpdateAsync(key, function(old: any)
				record, problem = nil, nil
				local lock = type(old) == "table" and old.Lock
				if type(lock) == "table" and lock.Id ~= id then
					local quiet = os.time() - (tonumber(lock.Time) or 0)
					if quiet < options.staleSeconds then
						problem = "locked"
						return nil
					end
				end
				record, problem = self:_open(old)
				if not record then
					return nil
				end
				record.Lock = { Id = id, Time = os.time() }
				record.Last = id
				return record, userIds
			end)
		end)
		if ok and record then
			local session: Session = setmetatable({
				Data = record.Data,
				_store = self,
				_key = key,
				_userIds = userIds,
				_id = id,
				_state = "open" :: any,
				_busy = false,
				_waiting = {},
				_good = deepCopy(record.Data),
			}, Session)
			return session, nil
		elseif ok and problem == "locked" then
			-- Outlast one full quiet period: by then the lock is either released or stale.
			local now = os.time()
			if not lockedUntil then
				lockedUntil = now + options.staleSeconds + options.lockedRetrySeconds * 2
				if onLocked then
					onLocked()
				end
			elseif now >= lockedUntil then
				return nil, "locked"
			end
			task.wait(options.lockedRetrySeconds)
		elseif ok then
			return nil, problem or "damaged"
		else
			failures += 1
			local pause = options.loadRetries[failures]
			if not pause then
				warn(`[Save] Could not load {key}: {message}`)
				return nil, "offline"
			end
			task.wait(pause)
		end
	end
end

function Session.isOpen(self: Session): boolean
	return self._state == "open"
end

-- True when another server took the save over. Nothing here will ever be written again.
function Session.isLost(self: Session): boolean
	return self._state == "lost"
end

-- One write. Writes for the same save never overlap: the next one waits its turn.
function Session._write(self: Session, release: boolean): boolean
	while self._busy do
		table.insert(self._waiting, coroutine.running())
		coroutine.yield()
	end
	if self._state == "closed" or self._state == "lost" then
		return false
	end
	self._busy = true
	local options = self._store.options
	-- A bug elsewhere must not poison the save, so impossible values go back to the last good ones.
	local problems = options.clean(self.Data, self._good)
	if #problems > 0 then
		warn(`[Save] Refused to save bad values for {self._key}: {table.concat(problems, "; ")}`)
	end
	self.Data.LastSeen = os.time()
	local snapshot = deepCopy(self.Data)

	local result: "saved" | "lost" = "lost"
	local ok, message = pcall(function()
		self._store.store:UpdateAsync(self._key, function(old: any)
			local lock = type(old) == "table" and old.Lock
			if type(lock) == "table" and lock.Id == self._id then
				old.Version = options.version
				old.Data = snapshot
				old.Lock = if release then nil else { Id = self._id, Time = os.time() }
				old.Last = self._id
				result = "saved"
				return old, self._userIds
			end
			-- Our release worked earlier, but Roblox reported it as failed.
			local alreadyDone = release and type(old) == "table" and not lock and old.Last == self._id
			result = if alreadyDone then "saved" else "lost"
			return nil
		end)
	end)

	if ok and result == "saved" then
		self._good = snapshot
		if release then
			self._state = "closed"
		end
	elseif ok then
		self._state = "lost"
		warn(`[Save] {self._key} is now used by another server. Nothing more will be saved here.`)
	else
		warn(`[Save] Could not save {self._key}: {message}`)
	end

	self._busy = false
	local waiting = self._waiting
	self._waiting = {}
	for _, thread in waiting do
		task.spawn(thread)
	end
	return ok and result == "saved"
end

-- True only when everything in Data right now is safely stored.
function Session.save(self: Session): boolean
	if self._state ~= "open" then
		return false
	end
	return self:_write(false)
end

-- The final save. Unlocks the save so the player's next server can open it right away.
function Session.release(self: Session): boolean
	if self._state ~= "open" then
		return self._state == "closed"
	end
	self._state = "closing"
	if self:_write(true) then
		return true
	end
	for _, pause in self._store.options.releaseRetries do
		if self._state == "lost" then
			return false
		end
		task.wait(pause)
		if self:_write(true) then
			return true
		end
	end
	if self._state ~= "lost" then
		warn(`[Save] Gave up on the final save of {self._key}. The last autosave still counts.`)
		self._state = "closed"
	end
	return false
end

return SaveStore
