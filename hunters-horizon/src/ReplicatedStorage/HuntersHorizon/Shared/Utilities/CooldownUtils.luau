--!strict
-- CooldownUtils: tracks when named actions become available again.

export type CooldownKey = string | Instance

export type CooldownTracker = {
	Start: (key: CooldownKey, duration: number, now: number) -> (),
	GetRemaining: (key: CooldownKey, now: number) -> number,
	IsReady: (key: CooldownKey, now: number) -> boolean,
	TryConsume: (key: CooldownKey, duration: number, now: number, tolerance: number) -> boolean,
	Clear: (key: CooldownKey) -> (),
	ClearAll: () -> (),
}

local MAXIMUM_ENTRIES = 32

local CooldownUtils = {}

function CooldownUtils.CreateTracker(): CooldownTracker
	local readyTimes: { [CooldownKey]: number } = {}

	-- Finished entries are dropped so the table can never grow without limit.
	local function removeFinished(now: number)
		local count = 0
		for _ in readyTimes do
			count += 1
		end
		if count < MAXIMUM_ENTRIES then
			return
		end
		for key, readyTime in table.clone(readyTimes) do
			if readyTime <= now then
				readyTimes[key] = nil
			end
		end
	end

	local function getRemaining(key: CooldownKey, now: number): number
		local readyTime = readyTimes[key]
		if readyTime == nil then
			return 0
		end
		return math.max(0, readyTime - now)
	end

	local tracker: CooldownTracker = {
		Start = function(key: CooldownKey, duration: number, now: number)
			removeFinished(now)
			readyTimes[key] = now + duration
		end,

		GetRemaining = getRemaining,

		IsReady = function(key: CooldownKey, now: number): boolean
			return getRemaining(key, now) <= 0
		end,

		-- A slightly early request is accepted, but the next cooldown is counted
		-- from the original ready time. The average rate can never be beaten.
		TryConsume = function(key: CooldownKey, duration: number, now: number, tolerance: number): boolean
			local remaining = getRemaining(key, now)
			if remaining > tolerance then
				return false
			end
			removeFinished(now)
			readyTimes[key] = now + remaining + duration
			return true
		end,

		Clear = function(key: CooldownKey)
			readyTimes[key] = nil
		end,

		ClearAll = function()
			table.clear(readyTimes)
		end,
	}
	return tracker
end

return table.freeze(CooldownUtils)
