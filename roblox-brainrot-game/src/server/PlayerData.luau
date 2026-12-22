--!strict
-- DataStore access with session locking. Knows nothing about gameplay: a profile's `snapshot`
-- callback supplies the table to save.
--
-- Stored document: { version, data, lastSeen, session = { id, t }?, releasedBy? }
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any

local VERSION = 1
local LOCK_EXPIRY = math.max(300, Config.AutosaveInterval * 3 + 30) -- a lock this stale belongs to a dead server
local LOCK_ATTEMPTS = 10
local LOCK_RETRY_DELAY = 5
local ERROR_ATTEMPTS = 5
local MIN_WRITE_GAP = 6 -- seconds between routine writes to one key

export type Profile = {
	userId: number,
	key: string,
	sessionId: string,
	persistent: boolean, -- false: Studio without API access; nothing is ever written
	snapshot: (() -> any)?,
	onLost: (() -> ())?,
	revision: number, -- bumped when an item leaves this inventory
	savedRevision: number, -- newest revision known to be on disk
	busy: boolean,
	lastWrite: number,
	released: boolean,
	lost: boolean,
}

local PlayerData = {}
PlayerData.closing = false

local pendingOps = 0
local store: DataStore? = nil

local function getStore(): DataStore
	if not store then
		store = DataStoreService:GetDataStore(Config.DataStoreName)
	end
	return store :: DataStore
end

local function userIds(userId: number): { number }
	-- Studio test clients have negative ids, which are not valid tags.
	return if userId > 0 then { userId } else {}
end

-- Runs fn in the background; shutdown waits for it.
function PlayerData.track(fn: () -> ())
	pendingOps += 1
	task.spawn(function()
		local ok, err = pcall(fn)
		pendingOps -= 1
		if not ok then
			warn("[PlayerData] background task failed: " .. tostring(err))
		end
	end)
end

function PlayerData.waitForPending(timeout: number)
	local deadline = os.clock() + timeout
	while pendingOps > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
	if pendingOps > 0 then
		warn(`[PlayerData] shutdown with {pendingOps} unfinished operations`)
	end
end

-- Returns profile, data (nil for a new player), lastSeen, or nil + reason.
-- `cancelled` is polled between attempts so that leaving players stop retrying.
function PlayerData.load(userId: number, cancelled: () -> boolean): (Profile?, any, number?, string?)
	local profile: Profile = {
		userId = userId,
		key = "u_" .. tostring(userId),
		sessionId = HttpService:GenerateGUID(false),
		persistent = true,
		snapshot = nil,
		onLost = nil,
		revision = 0,
		savedRevision = 0,
		busy = false,
		lastWrite = 0,
		released = false,
		lost = false,
	}

	local lockTries, errorTries = 0, 0
	local reason = "cancelled"
	while not cancelled() do
		local outcome = "none"
		local doc: any = nil
		local ok, err = pcall(function()
			getStore():UpdateAsync(profile.key, function(old: any)
				outcome, doc = "none", nil
				if old == nil then
					old = { version = VERSION }
				elseif type(old) ~= "table" or (tonumber(old.version) or 0) > VERSION then
					outcome = "unreadable"
					return nil
				end
				local held = old.session
				if
					type(held) == "table"
					and held.id ~= profile.sessionId
					and os.time() - (tonumber(held.t) or 0) < LOCK_EXPIRY
				then
					outcome = "locked"
					return nil
				end
				-- data and lastSeen are left alone: if this server dies, nothing has been lost.
				old.session = { id = profile.sessionId, t = os.time() }
				outcome, doc = "ok", old
				return old, userIds(userId)
			end)
		end)

		if ok and outcome == "ok" then
			profile.lastWrite = os.clock()
			return profile, doc.data, tonumber(doc.lastSeen), nil
		elseif ok and outcome == "unreadable" then
			reason = "unreadable"
			break
		elseif ok then
			reason = "locked"
			lockTries += 1
			if lockTries >= LOCK_ATTEMPTS then
				break
			end
			task.wait(LOCK_RETRY_DELAY)
		else
			reason = "error"
			errorTries += 1
			warn(`[PlayerData] load {userId} failed ({errorTries}): {tostring(err)}`)
			if RunService:IsStudio() or errorTries >= ERROR_ATTEMPTS then
				break
			end
			task.wait(2 ^ errorTries)
		end
	end

	if errorTries > 0 then
		-- A request that reported an error may still have taken the lock.
		PlayerData.track(function()
			for attempt = 1, ERROR_ATTEMPTS do
				local ok = pcall(function()
					getStore():UpdateAsync(profile.key, function(old: any)
						if type(old) ~= "table" or type(old.session) ~= "table" or old.session.id ~= profile.sessionId then
							return nil
						end
						old.session = nil
						return old, userIds(userId)
					end)
				end)
				if ok then
					break
				end
				task.wait(2 ^ attempt)
			end
		end)
	end

	if RunService:IsStudio() and reason ~= "cancelled" then
		warn("[PlayerData] Studio: playing with an UNSAVED profile (" .. reason .. ")")
		profile.persistent = false
		return profile, nil, nil, "unsaved"
	end
	return nil, nil, nil, reason
end

-- mode: "save" keeps the lock, "release" saves and unlocks, "abandon" only unlocks.
-- The caller must have checked `busy` with no yield in between.
local function write(profile: Profile, mode: string): boolean
	profile.busy = true
	local revision = profile.revision
	local data: any = nil
	if mode ~= "abandon" then
		local ok, result = pcall(profile.snapshot :: any)
		if not ok or type(result) ~= "table" then
			warn(`[PlayerData] snapshot {profile.userId} failed: {tostring(result)}`)
			-- Unlock with the previous save intact rather than write something broken.
			if mode == "save" then
				profile.busy = false
				return false
			end
			mode = "abandon"
		else
			data = result
		end
	end

	local success = false
	for attempt = 1, ERROR_ATTEMPTS do
		local outcome = "none"
		local ok, err = pcall(function()
			getStore():UpdateAsync(profile.key, function(old: any)
				outcome = "lost"
				if type(old) ~= "table" then
					return nil
				end
				if type(old.session) ~= "table" then
					-- An earlier attempt reported an error but did go through.
					if mode ~= "save" and old.releasedBy == profile.sessionId then
						outcome = "ok"
					end
					return nil
				end
				if old.session.id ~= profile.sessionId then
					return nil
				end
				outcome = "ok"
				if mode ~= "abandon" then
					old.version = VERSION
					old.data = data
					old.lastSeen = os.time()
				end
				if mode == "save" then
					old.session = { id = profile.sessionId, t = os.time() }
				else
					old.session = nil
					old.releasedBy = profile.sessionId
				end
				return old, userIds(profile.userId)
			end)
		end)
		if ok then
			success = outcome == "ok"
			if not success then
				profile.lost = true
			end
			break
		end
		warn(`[PlayerData] {mode} {profile.userId} failed ({attempt}): {tostring(err)}`)
		if attempt < ERROR_ATTEMPTS then
			task.wait(if PlayerData.closing then 1 else 2 ^ (attempt - 1))
		end
	end

	profile.lastWrite = os.clock()
	if success and mode ~= "abandon" then
		profile.savedRevision = math.max(profile.savedRevision, revision)
	end
	if mode ~= "save" then
		profile.released = true
	end
	profile.busy = false

	if profile.lost and mode == "save" then
		warn(`[PlayerData] session lock for {profile.userId} was taken by another server`)
		if profile.onLost then
			task.spawn(profile.onLost :: any)
		end
	end
	return success
end

-- Routine save. With `revision`, skips the write if that revision is already on disk.
function PlayerData.flush(profile: Profile, revision: number?): boolean
	if not profile.persistent then
		return true
	end
	while
		not (profile.released or profile.lost)
		and (profile.busy or (not PlayerData.closing and os.clock() - profile.lastWrite < MIN_WRITE_GAP))
	do
		if revision and profile.savedRevision >= revision then
			return true
		end
		task.wait(0.1)
	end
	if revision and profile.savedRevision >= revision then
		return true
	end
	if profile.released or profile.lost or not profile.snapshot then
		return false
	end
	return write(profile, "save")
end

local function finish(profile: Profile, mode: string)
	if not profile.persistent then
		return
	end
	while profile.busy do
		task.wait(0.1)
	end
	if not (profile.released or profile.lost) then
		write(profile, mode)
	end
end

function PlayerData.release(profile: Profile)
	finish(profile, "release")
end

function PlayerData.abandon(profile: Profile)
	finish(profile, "abandon")
end

return PlayerData
