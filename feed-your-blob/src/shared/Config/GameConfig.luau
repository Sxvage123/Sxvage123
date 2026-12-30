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
		StirAt = 60,
		-- Once stirring, he only settles below this, so his mood does not flicker.
		CalmAt = 35,
		DropFood = 10,
		KnockPot = 20,
		-- One player's bangs count at most this often, so spamming them cannot wake him alone.
		BangGapSeconds = 4,
		-- How fast the meter falls on its own, and while people are in the house but keeping quiet.
		-- Sneaking together calms him quickly, so it always feels worth it.
		DecayPerSecond = 1.2,
		CalmDecayPerSecond = 5,
		QuietBelow = 0.4,
		-- Bigger groups are judged more gently: total noise is divided by 1 + this per extra player.
		GroupEase = 0.5,
		-- How often movement is measured.
		ListenSeconds = 0.25,
		-- Moving this much faster than a mode allows counts as the next louder mode, whatever the
		-- player's device claims. Generous, because positions arrive in small jumps.
		SpeedTolerance = 1.35,
	},

	-- Little pots that clang when someone walks or runs into them.
	Pots = {
		Radius = 2.4,
		-- Someone this much higher or lower is on another floor, or jumping over it.
		Height = 4.5,
		CheckSeconds = 0.1,
		-- It gets up by itself once nobody is this close.
		DownSeconds = 20,
		ClearDistance = 8,
		TeleportFactor = 2.5,
	},

	Giant = {
		AwakeSeconds = 15,
		GraceSeconds = 20,
		-- Opening his eyes takes this long, so nobody is attacked out of nowhere.
		WakeUpSeconds = 2,
		SlamEvery = 3,
		-- Time to react (about half a second), plus lag, plus walking out from the very middle.
		WarningSeconds = 2.2,
		-- He aims where people are heading: between this much and all of the way they would get before
		-- the hand lands. That makes one simple rule: run on without looking and you are caught, stop
		-- or turn and you are safe. Below 0.8 runners slip out in front.
		LeadMin = 0.8,
		LeadMax = 1,
		-- What the warning circle shows, and the slightly smaller part that really hits.
		SlamRadius = 12,
		HitRadius = 10.5,
		-- How far above the ground of the circle a hit can reach.
		HitHeight = 14,
		-- To be caught you must still be there this long after the hand lands. Players see
		-- themselves escape a moment before the server does.
		LagGraceSeconds = 0.2,
		-- How far back "loudest player" looks.
		LoudnessMemorySeconds = 10,
		-- Quieter than this over that time (one walking step or so), and he does not know you exist.
		LoudnessToNotice = 0.75,
		-- He does not pick on someone who only just walked in.
		SafeOnEntrySeconds = 4,
		-- With nobody left to look for, he gives up early.
		EmptyHouseSeconds = 3,
		-- The caught player's screen goes dark before they are moved home.
		CaughtPauseSeconds = 0.35,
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
		-- Cost of each level, in order. The last shoes and pen are goals for the third and fourth blob:
		-- cheaper, and everything would be bought within an hour, leaving nothing to earn coins for.
		CarrySlots = { 100, 750, 5_000, 30_000, 150_000 },
		SoftShoes = { 200, 1_000, 6_000, 35_000, 750_000 },
		BiggerPen = { 2_000, 20_000, 1_000_000 },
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

	-- A new player's first steps, in order. The save remembers the last one reached.
	Tutorial = {
		Steps = { "Joined", "FirstFood", "FirstBite", "FirstUpgrade", "CounterOpen", "CounterFood" },
		-- Where the guide leads once the first room is small news.
		NextRoom = "Counter",
	},

	Analytics = {
		-- Roblox accepts 120 messages a minute from a server, plus 20 per player. This stays below.
		PerMinute = 100,
		-- Coins earned are added up and reported together.
		CoinsEverySeconds = 180,
		-- Someone who opens and closes the shop all the time counts once in this long.
		ShopGapSeconds = 30,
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
