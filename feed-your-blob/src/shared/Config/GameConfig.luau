--!strict
-- Every tunable number that is not about one food or one blob form.
return {
	MaxPlayers = 6,
	-- Screens count coins up by themselves; this corrects any drift.
	CoinSyncSeconds = 15,

	Movement = {
		-- Speeds in studs per second. "Noise" is per second while actually moving.
		Sneak = { Speed = 8, Noise = 0 },
		Walk = { Speed = 16, Noise = 1 },
		Sprint = { Speed = 26, Noise = 4 },
		HeavySpeedMultiplier = 0.75,
		HeavyNoiseMultiplier = 2,
		-- Slower than this counts as standing still, so tiny physics jitters are silent.
		MovingThreshold = 1.5,
	},

	Noise = {
		Max = 100,
		StirAt = 50,
		DropFood = 10,
		KnockPot = 20,
		DecayPerSecond = 3,
	},

	Giant = {
		AwakeSeconds = 15,
		GraceSeconds = 20,
		SlamEvery = 2.5,
		WarningSeconds = 1.5,
		SlamRadius = 14,
		-- How far back "loudest player" looks.
		LoudnessMemorySeconds = 10,
	},

	Carry = {
		StartSlots = 1,
		-- Measured flat along the ground, plus a height limit so nobody grabs through a shelf.
		-- Buttons light up a little earlier than the server's limit, to allow for lag.
		GrabDistance = 14,
		GrabPromptDistance = 11,
		GrabHeight = 14,
		-- Reaches past the fence to where players arrive home, so running home is enough.
		FeedDistance = 34,
		FeedPromptDistance = 31,
		FeedHeight = 24,
		RequestsPerSecond = 12,
	},

	-- Catches teleport cheats: nobody covers ground faster than this between two actions.
	AntiCheat = {
		MaxSpeedMultiplier = 1.6,
		SlackStuds = 25,
	},

	Upgrades = {
		-- Cost of each level, in order.
		CarrySlots = { 100, 750, 5_000, 30_000, 150_000 },
		SoftShoes = { 200, 1_000, 6_000, 35_000, 175_000 },
		BiggerPen = { 2_000, 20_000, 100_000 },
		SoftShoesNoiseCutPerLevel = 0.1,
	},

	Offline = {
		-- Hours that count while away, for pen levels 0, 1, 2 and 3.
		HoursByPenLevel = { 1, 2, 4, 8 },
		IncomeMultiplier = 0.5,
		-- Shorter absences are ignored so rejoining is not a popup.
		MinimumSeconds = 60,
	},

	Saving = {
		-- Roblox allows about 20 saves per player per minute. This uses 3.
		AutosaveSeconds = 20,
		-- A server that has not saved for this long has crashed, so its lock can be taken.
		-- This is also the longest wait for a player whose server crashed.
		StaleSeconds = 50,
		-- Pauses between tries when Roblox's save service fails.
		LoadRetries = { 1, 2, 4, 8 },
		ReleaseRetries = { 0.5, 1, 2, 4, 6, 6 },
		LockedRetrySeconds = 3,
		-- Roblox closes a server 30 seconds after asking it to stop.
		ShutdownSeconds = 27,
		ReceiptsKept = 200,
	},

	Trophy = {
		IncomeBonus = 0.25,
	},

	Rooms = {
		-- Growth ranges are the design targets; the tests hold every food to them.
		{ Id = "Floor", Name = "Kitchen Floor", UnlockSize = 1, GrowthMin = 3, GrowthMax = 5 },
		{ Id = "Counter", Name = "Countertop", UnlockSize = 3, GrowthMin = 10, GrowthMax = 20 },
		{ Id = "Fridge", Name = "Fridge", UnlockSize = 5, GrowthMin = 40, GrowthMax = 80 },
		{ Id = "Table", Name = "Giant's Table", UnlockSize = 8, GrowthMin = 150, GrowthMax = 400 },
	},
}
