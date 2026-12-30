--!strict
-- Everything that only changes how the game looks and feels on a player's own screen.
return {
	Food = {
		-- Beyond this, food is not drawn at all. Beyond the second one it holds still.
		ViewDistance = 170,
		AnimateDistance = 70,
		HoverHeight = 0.6,
		HoverAmount = 0.35,
		HoverSpeed = 2.2,
		SwayDegrees = 22,
		SwaySpeed = 1.1,
		TargetScale = 1.14,
	},

	Carry = {
		-- Carried food is shrunk so its longest side is at most this.
		MaxLength = 2.8,
		-- Food follows like pets: to the sides first and low down, so the camera behind the player
		-- still sees the avatar and the way ahead. Right and back, in studs, for a normal avatar.
		Places = {
			{ 3, 1.8 },
			{ -3, 1.8 },
			{ 4.4, 4.9 },
			{ -4.4, 4.9 },
			{ 1.5, 5.4 },
			{ -1.5, 5.4 },
			{ 6.2, 1.6 },
			{ -6.2, 1.6 },
			{ 0, 8.2 },
		},
		-- Height of the middle of the food compared to the middle of the avatar.
		Height = -0.9,
		FollowSpeed = 11,
		-- Each piece reacts a little later than the one before, so they bob along in a wave.
		SlowerEach = 0.9,
		-- After a teleport, food just appears in place.
		SnapDistance = 60,
	},

	Feeding = {
		FlySeconds = 0.4,
		Stagger = 0.09,
		ArcHeight = 7,
	},

	Blob = {
		-- Part of the way to the next size is shown right away, so every bite is visible. The rest
		-- comes as one jump when it sizes up.
		GrowthShown = 0.65,
		GrowSpeed = 5,
		BreathSpeed = 1.7,
		BreathAmount = 0.018,
		BlinkSeconds = 0.16,
		BlinkEveryMin = 2.2,
		BlinkEveryMax = 5.5,
		LidClosedDegrees = 128,
		LidSleepyDegrees = 0,
		GulpSeconds = 0.35,
		GulpAmount = 0.16,
		AnimateDistance = 160,
	},

	Giant = {
		-- The hand drops at the very end of the warning, rests, then lifts away.
		HandDropSeconds = 0.22,
		HandRestSeconds = 0.35,
		HandLiftSeconds = 0.45,
		HandHeight = 60,
		HandReach = 40,
		MarkHeight = 5,
		-- Warn a little outside the circle too.
		DangerMargin = 1,
	},

	Caught = { FadeInSeconds = 0.25, HoldSeconds = 0.5, FadeOutSeconds = 0.5 },

	-- How long to believe our own guess before asking what the server says.
	PredictionSeconds = 3,

	Colors = {
		Ink = { 43, 33, 64 },
		Paper = { 255, 250, 240 },
		Coin = { 255, 201, 60 },
		Growth = { 126, 217, 87 },
		Danger = { 255, 60, 60 },
		Asleep = { 116, 160, 255 },
		Grab = { 255, 176, 46 },
		Feed = { 87, 209, 99 },
		Sprint = { 63, 169, 245 },
		Sneak = { 155, 107, 255 },
		Drop = { 255, 107, 107 },
		Off = { 122, 116, 140 },
		NoiseLow = { 126, 217, 87 },
		NoiseMid = { 255, 201, 60 },
		NoiseHigh = { 255, 82, 82 },
	},
}
