--!strict
-- RateLimiter: limits how many requests each player may send.
-- Every bucket refills at a steady rate and allows short bursts.

type Bucket = { Tokens: number, UpdatedAt: number }

local RateLimiter = {}

local playerBuckets: { [Player]: { [string]: Bucket } } = {}

function RateLimiter.Allow(
	player: Player,
	bucketName: string,
	sustainedRate: number,
	burstCapacity: number,
	now: number
): boolean
	local buckets = playerBuckets[player]
	if buckets == nil then
		buckets = {}
		playerBuckets[player] = buckets
	end
	local bucket = buckets[bucketName]
	if bucket == nil then
		bucket = { Tokens = burstCapacity, UpdatedAt = now }
		buckets[bucketName] = bucket
	end

	local elapsed = math.max(0, now - bucket.UpdatedAt)
	bucket.Tokens = math.min(burstCapacity, bucket.Tokens + elapsed * sustainedRate)
	bucket.UpdatedAt = now
	if bucket.Tokens < 1 then
		return false
	end
	bucket.Tokens -= 1
	return true
end

function RateLimiter.RemovePlayer(player: Player)
	playerBuckets[player] = nil
end

return table.freeze(RateLimiter)
