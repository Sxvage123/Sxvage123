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
		-- Food jumps into the trail, long and thin on the way up, flat when it arrives.
		PopSeconds = 0.38,
		PopHop = 2.6,
		PopStretch = 0.38,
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

	-- Things outside this angle from the middle of the picture count as unseen (a wide phone shows about
	-- 57 to each side). They move only a few times per second.
	Sight = { HalfDegrees = 72, UnseenEvery = 0.25 },

	-- Crumbs and "+3" at every bite.
	Bites = {
		SeeDistance = 150,
		Crumbs = 9,
		CrumbsOthers = 4,
		CrumbSize = 1.1,
		Colors = {
			Plain = Color3.fromRGB(255, 205, 96),
			Toxic = Color3.fromRGB(126, 224, 92),
			Fire = Color3.fromRGB(255, 122, 48),
			Frost = Color3.fromRGB(150, 224, 255),
			Gold = Color3.fromRGB(255, 226, 84),
		},
		Seconds = 1.1,
		FadeAt = 0.7,
		Rise = 6,
		TextSize = 36,
		TextColor = Color3.fromRGB(255, 255, 255),
		EdgeColor = Color3.fromRGB(43, 33, 64),
	},

	-- Buttons and boxes on the screen that wobble when something happens to them.
	Bounce = { Stiffness = 420, Damping = 20 },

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
		-- Blobs further away than this breathe a little less smoothly. Nobody can tell.
		CalmDistance = 60,
		CalmEvery = 1 / 25,
		PropellerSpeed = 7,
		-- Trips around the color wheel per second.
		RainbowSpeed = 0.12,
	},

	Giant = {
		-- The hand flies over the circle and waits there, drops at the very end of the warning, rests,
		-- then goes back to his belly.
		HandTravelSeconds = 1.1,
		HandWindUpSeconds = 0.5,
		HandDropSeconds = 0.22,
		HandRestSeconds = 0.4,
		HandReturnSeconds = 1.3,
		HandHeight = 46,
		-- Under tables it slides in from the side instead, from this far away.
		HandReach = 38,
		MarkHeight = 5,
		-- The circle lights up this long before the hand is there.
		LastSeconds = 0.4,
		-- No word from the server after this long: he missed.
		DodgeWaitSeconds = 0.4,
		-- Warn a little outside the circle too.
		DangerMargin = 1,

		-- In the model's own space: where his neck, right shoulder, resting right elbow, resting right
		-- hand and his left hand are. X is his right, -Z is forward. Must match art/giant.py.
		Neck = Vector3.new(0, 85, -3),
		Shoulder = Vector3.new(14, 77, 0),
		RestElbow = Vector3.new(24.5, 58, 0),
		-- Hands lie on the belly: tipped up, turned inward, turned out to the side, in degrees.
		RestHand = { Position = Vector3.new(8.5, 61, -21), Tip = 74, Inward = 58, Outward = -16 },
		LeftHand = { Position = Vector3.new(-8.5, 55, -21.5), Tip = 74, Inward = -58, Outward = 16 },
		ElbowOut = 26,
		-- Middle of the wrist, from the middle of the palm.
		Wrist = Vector3.new(0, 4.3, 6),
		-- Between the eyes, from the neck.
		Eyes = Vector3.new(0, 24, -12),
		-- Mouth, from the neck. Snores come out here.
		Mouth = Vector3.new(0, 7, -21),

		-- His face in each mood, in degrees and studs. Lids: 0 is wide open, 118 is shut.
		Moods = {
			Asleep = { Pitch = 14, Roll = 13, LidL = 118, LidR = 118, BrowTilt = -8, BrowLift = 0, Jaw = 7 },
			Stirring = { Pitch = 6, Roll = 5, LidL = 72, LidR = 118, BrowTilt = -14, BrowLift = 2.2, Jaw = 2 },
			Awake = { Pitch = 4, Roll = 0, LidL = 8, LidR = 8, BrowTilt = 20, BrowLift = -0.6, Jaw = 9 },
		},
		-- How fast his face changes. Waking up is a snap, dozing off is slow.
		MoodSpeed = { Asleep = 1.6, Stirring = 4, Awake = 11 },
		BreathSeconds = { Asleep = 4, Stirring = 3, Awake = 1.6 },
		-- Belly swell and head bob with every breath.
		BreathSwell = 0.035,
		BreathBob = 1.1,
		BubbleSize = 3.6,
		-- The roar when he wakes up.
		RoarSeconds = 1.1,
		RoarJaw = 24,
		-- How far the neck and the eyes turn, in degrees.
		HeadTurn = 65,
		HeadNod = 32,
		EyeTurn = 32,
		LookSpeed = 5,
		SnoreEvery = 1.35,
		SnoreSeconds = 4,
		DustSeconds = 0.55,
	},

	-- The whole view jolts a little when his hand lands nearby. Off for people who ask for less motion.
	Shake = { Seconds = 0.35, Studs = 0.55, Degrees = 0.9, NearDistance = 20, FarDistance = 130, PerSecond = 34 },

	-- The red glow around the screen: how much of the screen it covers, how strong it gets, breaths per
	-- second, and how long "PHEW!" stays.
	Alarm = { GlowDepth = 0.13, GlowStrength = 0.7, BreathSlow = 0.7, BreathFast = 1.9, PhewSeconds = 0.9 },

	Caught = { FadeInSeconds = 0.25, HoldSeconds = 0.5, FadeOutSeconds = 0.5 },

	Light = {
		-- Where the sun stands, seen from the middle of the room: high, over the door and to the right,
		-- so it shines on the cabinets, the counter and the giant's face.
		SunFrom = Vector3.new(0.45, 1, 0.6),
		-- Only used if the search for that spot fails.
		ClockTime = 13,
		Settings = {
			Brightness = 2,
			Ambient = Color3.fromRGB(142, 130, 146),
			OutdoorAmbient = Color3.fromRGB(156, 148, 160),
			ColorShift_Top = Color3.fromRGB(34, 24, 8),
			EnvironmentDiffuseScale = 0.35,
			EnvironmentSpecularScale = 0.25,
			ExposureCompensation = 0.1,
			ShadowSoftness = 0.4,
			GlobalShadows = true,
		},
	},

	Kitchen = {
		-- One Blender mesh each, named Kitchen_<name>. The nearest is built first.
		Pieces = {
			"Floor",
			"WallNorth",
			"WallWest",
			"WallEast",
			"WallSouth",
			"FrontDoor",
			"Window",
			"Hills",
			"Counter",
			"Sink",
			"Stove",
			"Fridge",
			"FridgeDoor",
			"Table",
			"Tablecloth",
			"Ruler",
			"CuttingBoard",
			"Beams",
			"Lamp",
		},
		-- These would only keep the sun out of the room, or cost phones time for nothing.
		NoShadow = {
			Kitchen_Floor = true,
			Kitchen_WallNorth = true,
			Kitchen_WallWest = true,
			Kitchen_WallEast = true,
			Kitchen_WallSouth = true,
			Kitchen_FrontDoor = true,
			Kitchen_Window = true,
			Kitchen_Hills = true,
			Kitchen_Beams = true,
			Kitchen_Lamp = true,
			Yard_Ground = true,
			Yard_House = true,
			Yard_Meadow = true,
			Flowers = true,
			WallTools = true,
		},
		Lamps = {
			{
				Piece = "Fridge",
				Position = Vector3.new(-95, 112, -72),
				Range = 60,
				Brightness = 0.9,
				Color = Color3.fromRGB(255, 246, 214),
			},
			{
				Piece = "Fridge",
				Position = Vector3.new(-95, 48, -66),
				Range = 46,
				Brightness = 0.9,
				Color = Color3.fromRGB(255, 246, 214),
			},
		},
		-- A plain block hides inside every solid thing. It stops the camera, and it is what players see
		-- for the first moments, before the real model is ready. Longest matching name wins.
		CoreColors = {
			Kitchen = Color3.fromRGB(245, 222, 190),
			Wall = Color3.fromRGB(255, 226, 168),
			Counter = Color3.fromRGB(142, 194, 160),
			CounterRamp = Color3.fromRGB(255, 208, 96),
			Fridge = Color3.fromRGB(242, 112, 93),
			FridgeShelf = Color3.fromRGB(197, 230, 242),
			FridgeDrawer = Color3.fromRGB(213, 237, 246),
			Table = Color3.fromRGB(217, 154, 95),
			TableTop = Color3.fromRGB(194, 224, 245),
			TableBridge = Color3.fromRGB(240, 198, 140),
			Yard = Color3.fromRGB(135, 202, 100),
			Hedge = Color3.fromRGB(95, 176, 90),
			Books = Color3.fromRGB(90, 169, 230),
			Crate = Color3.fromRGB(240, 198, 140),
			Hideout = Color3.fromRGB(242, 112, 93),
			Pen = Color3.fromRGB(217, 154, 95),
		},
		-- How far a core stays inside: this share of the thing's thinnest side, up to a limit in studs.
		CoreInset = { Share = 0.3, Most = 3.6, Ends = 0.6 },
	},

	Hideouts = {
		-- The edge of the way in glows in the first color. When you are safe inside it turns into the second.
		Color = Color3.fromRGB(255, 222, 96),
		SafeColor = Color3.fromRGB(104, 235, 130),
		PulseSeconds = 1.6,
		PulseAmount = 0.35,
		GlowEvery = 0.1,
		-- While you are inside, your own cup turns to glass on your screen so you can still see yourself.
		SeeThrough = 0.72,
		FadeSpeed = 9,
		-- The green arrow over the nearest one while he is awake.
		ArrowOver = 14,
		ArrowScale = 1.5,
		ArrowHop = 2.4,
		ArrowSpeed = 5,
	},

	Pots = {
		FallSeconds = 0.55,
		-- Lying on its side: how far it tips, how far it slides, and how high its middle is then.
		TipDegrees = 98,
		Slide = 3.4,
		Lift = 2.1,
		HopHeight = 1.6,
		GetUpSeconds = 0.4,
	},

	Pens = {
		-- One color each, from west to east. Easy to tell apart, also for people who see fewer colors.
		Colors = {
			Color3.fromRGB(240, 92, 104),
			Color3.fromRGB(255, 150, 62),
			Color3.fromRGB(255, 216, 84),
			Color3.fromRGB(92, 200, 120),
			Color3.fromRGB(84, 164, 240),
			Color3.fromRGB(168, 112, 240),
		},
		Empty = Color3.fromRGB(196, 200, 190),
		Won = Color3.fromRGB(255, 196, 46),
		NotWon = Color3.fromRGB(150, 148, 160),
		FreeText = "Free pen",
		MyText = "YOUR BLOB",
		-- The arrow over your own blob.
		ArrowColor = Color3.fromRGB(255, 214, 64),
		ArrowScale = 1.5,
		ArrowOver = 3,
		ArrowHop = 2.2,
		ArrowSpeed = 3.2,
		-- Arrows on the path between the door and your pen. They run toward your blob while you carry
		-- food, and toward the house while your hands are empty.
		PathArrows = 5,
		PathFrom = 27,
		PathTo = 62,
		PathSpeed = 5,
		PathDistance = 150,
	},

	-- Shows new players the way, with pictures and arrows only.
	Guide = {
		LookEvery = 0.25,
		-- What a hungry new blob dreams of. Any other food counts as this many studs further away.
		FirstFood = "Fry",
		OtherFoodCost = 60,
		-- Stay with one food unless another is this much closer.
		StickToIt = 20,
		-- With room for one more, only point at food this close.
		OneMoreStuds = 45,
		-- The bouncing arrow over the food. It grows with the distance, so it is easy to see from afar.
		ArrowOver = 5.2,
		ArrowNear = 0.8,
		ArrowFar = 2.6,
		ArrowFarStuds = 110,
		-- Arrows on the floor, running ahead of the player's feet.
		Chevrons = 7,
		ChevronGap = 7,
		ChevronFrom = 5,
		ChevronStopBefore = 4,
		ChevronSpeed = 9,
		ChevronScale = 1,
		-- A hand that points at one button. The upgrade hand leaves by itself.
		UpgradeSeconds = 14,
		HandSize = 62,
		HandHop = 11,
		HandSpeed = 6,
		-- The very first thing a new player sees: their crying blob up close, then the camera turns
		-- around to the house and leaves them looking the right way.
		HelloSeconds = 3.6,
		HelloTurnAt = 2.1,
		HelloGlideSeconds = 0.6,
		HelloFrom = Vector3.new(-2.6, 4.4, -11.5),
		HelloLook = Vector3.new(-1.2, 5, 0),
		HelloBehind = 14,
		HelloAbove = 7,
		HelloPatienceSeconds = 12,
		HelloWalkedStuds = 6,
		-- When the countertop opens: a look at the ramp, then up to the food. The camera starts at the
		-- first place and glides to the second.
		PanWaitSeconds = 1.8,
		PanPatienceSeconds = 8,
		PanSeconds = 3.8,
		PanFrom = Vector3.new(72, 26, 66),
		PanFromLook = Vector3.new(118, 14, 20),
		PanTo = Vector3.new(64, 82, -12),
		PanToLook = Vector3.new(70, 56, -80),
	},

	-- A blob that never ate: it wails, sobs, and dreams of a fry.
	Crying = {
		SobSpeed = 9,
		SobAmount = 0.035,
		LidDegrees = 40,
		-- Tears per eye, how long each takes, and how it flies: out, down and forward on a 10 stud blob.
		Tears = 4,
		TearSeconds = 0.95,
		TearOut = 3.4,
		TearUp = 1.4,
		TearDown = 6.2,
		TearScale = 0.95,
		-- The thought bubble has the same size over any blob, and always faces the camera.
		BubbleScale = 1.3,
		BubbleSide = 4.6,
		BubbleUp = 4.3,
		BubbleBob = 0.25,
		DreamScale = 0.42,
		-- The happy jumps after the first bite.
		Jumps = 2,
		JumpSeconds = 0.5,
		JumpHeight = 3.2,
	},

	-- The show when a blob breaks out: it trembles and swells, smashes its fence, hops away and leaps
	-- into the sky. Then the new one drops in.
	BreakOut = {
		SwellSeconds = 1.3,
		SwellAmount = 0.16,
		TrembleStuds = 0.5,
		Hops = 2,
		HopSeconds = 0.55,
		HopLength = 26,
		HopHeight = 15,
		LeapSeconds = 0.95,
		LeapLength = 260,
		LeapHeight = 170,
		Planks = 14,
		PlankSpeedOut = 26,
		PlankSpeedUp = 44,
		PlankGravity = 90,
		PlankSpin = 7,
		DropSeconds = 0.45,
		DropHeight = 34,
		-- Its owner's camera watches from here: this far toward the house, to the side, and up.
		CameraBack = 58,
		CameraSide = 20,
		CameraUp = 20,
		CameraMoveSeconds = 0.5,
		-- After the new blob lands.
		LingerSeconds = 0.9,
		PlankColors = {
			Color3.fromRGB(226, 170, 104),
			Color3.fromRGB(255, 246, 232),
			Color3.fromRGB(255, 120, 150),
			Color3.fromRGB(255, 201, 60),
		},
	},

	-- Little 3D pictures in windows: which models, what the camera looks at and from which side, and
	-- how much of it must fit.
	Pictures = {
		Blob = { Models = { "Blob" }, LookAt = Vector3.new(0, 5.6, 0), Half = 6.6, From = Vector3.new(0.35, 0.22, -1) },
		-- With room for a hat on top of the flames.
		Style = { Models = { "Blob" }, LookAt = Vector3.new(0, 8.1, 0), Half = 9.3, From = Vector3.new(0.35, 0.22, -1) },
		Giant = { Models = { "GiantHead" }, LookAt = Vector3.new(0, 25, -8), Half = 29, From = Vector3.new(0.25, 0.1, -1) },
		PartyHat = { Models = { "Hat_Party" }, LookAt = Vector3.new(0.2, 11, 0), Half = 4.1, From = Vector3.new(0.3, 0.25, -1) },
		Slippers = { Models = { "Slippers" }, LookAt = Vector3.new(0, 1.2, 0), Half = 3, From = Vector3.new(0.7, 0.6, -1) },
		Pen = { Models = {}, LookAt = Vector3.new(0, 0, 0), Half = 15, From = Vector3.new(0.12, 0.62, -1) },
	},

	Upgrades = {
		{ Id = "CarrySlots", Title = "Carry more", Words = "foods at once" },
		{ Id = "SoftShoes", Title = "Soft shoes", Words = "quieter steps" },
		{ Id = "BiggerPen", Title = "Bigger pen", Words = "of coins while away" },
	},

	-- How long to believe our own guess before asking what the server says.
	PredictionSeconds = 3,
	-- Roblox's own purchase window takes about this long to open.
	PurchaseSeconds = 1.5,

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
		Header = { 124, 92, 230 },
		Card = { 255, 255, 255 },
		Quiet = { 126, 114, 152 },
		Empty = { 226, 220, 234 },
		CantBuy = { 176, 170, 190 },
		Trophy = { 255, 214, 96 },
		NoiseLow = { 126, 217, 87 },
		NoiseMid = { 255, 201, 60 },
		NoiseHigh = { 255, 82, 82 },
	},
}
