--!strict
-- Every sound in the game. All of them are our own, made by audio/make.py; the files are in audio/out.
-- To switch one on: upload its file, then put its number in SoundId. docs/SOUND-GUIDE.md shows how.
-- A sound with SoundId = 0 stays quiet, or uses its StandIn: a little sound that is part of Roblox.
local SNAP, SPLAT = "rbxasset://sounds/snap.mp3", "rbxasset://sounds/splat.mp3"

export type Entry = {
	SoundId: number,
	StandIn: string?,
	Volume: number,
	-- Each time a little higher or lower, so it never gets boring. 0.05 is about half a note.
	Spread: number?,
	-- How many of these can sound at the same moment, and the shortest time between two.
	AtOnce: number?,
	Gap: number?,
	-- For sounds that come from a place: full volume up to Near studs, gone after Far studs.
	Near: number?,
	Far: number?,
}

local Sounds: { [string]: Entry } = {
	-- Buttons
	Tap = { SoundId = 0, Volume = 0.35, Spread = 0.03, AtOnce = 2, Gap = 0.03 },
	No = { SoundId = 0, Volume = 0.5, AtOnce = 1, Gap = 0.25 },
	Buy = { SoundId = 0, Volume = 0.7, AtOnce = 2 },
	Coins = { SoundId = 0, Volume = 0.6, AtOnce = 1 },
	-- Food
	Grab = { SoundId = 0, StandIn = SNAP, Volume = 0.7, Spread = 0.03, AtOnce = 3, Gap = 0.03 },
	Drop = { SoundId = 0, Volume = 0.5, Spread = 0.04, AtOnce = 1 },
	Gulp = { SoundId = 0, StandIn = SPLAT, Volume = 0.8, Spread = 0.03, AtOnce = 4, Gap = 0.04, Near = 25, Far = 140 },
	-- Blobs
	SizeUp = { SoundId = 0, Volume = 0.8, AtOnce = 1 },
	Happy = { SoundId = 0, Volume = 0.8, Spread = 0.05, AtOnce = 2, Near = 25, Far = 130 },
	Cry = { SoundId = 0, Volume = 0.45, Spread = 0.05, AtOnce = 1, Near = 12, Far = 70 },
	BreakOut = { SoundId = 0, Volume = 1, AtOnce = 1, Near = 60, Far = 400 },
	-- The giant
	Snore = { SoundId = 0, Volume = 0.55, AtOnce = 1, Near = 60, Far = 260 },
	Growl = { SoundId = 0, Volume = 1, AtOnce = 1, Near = 120, Far = 600 },
	Sneeze = { SoundId = 0, Volume = 1, AtOnce = 1, Near = 120, Far = 600 },
	Whoosh = { SoundId = 0, Volume = 0.8, AtOnce = 2, Near = 30, Far = 170 },
	Slam = { SoundId = 0, Volume = 1, AtOnce = 2, Near = 40, Far = 260 },
	Alert = { SoundId = 0, Volume = 0.6, AtOnce = 1, Gap = 0.4 },
	Caught = { SoundId = 0, Volume = 0.8, AtOnce = 1 },
	Phew = { SoundId = 0, Volume = 0.7, AtOnce = 1, Gap = 0.5 },
	Pot = { SoundId = 0, Volume = 0.8, Spread = 0.08, AtOnce = 2, Near = 25, Far = 200 },
	-- Music. Volume is how loud it is when it plays alone.
	MusicYard = { SoundId = 0, Volume = 0.3 },
	MusicHouse = { SoundId = 0, Volume = 0.3 },
	MusicDanger = { SoundId = 0, Volume = 0.42 },
}

return {
	Sounds = Sounds,
	-- Never more than this many at the same moment, apart from the music.
	MaxAtOnce = 12,
	-- These always get through, even when it is busy.
	Important = { "Alert", "Slam", "Growl", "SizeUp", "Caught", "BreakOut" },
	EffectsVolume = 1,
	MusicVolume = 1,
	-- How loud each piece of music is, from 0 to 1, in each situation.
	Music = {
		Yard = { MusicYard = 1, MusicHouse = 0, MusicDanger = 0 },
		YardAwake = { MusicYard = 0.25, MusicHouse = 0, MusicDanger = 0.3 },
		House = { MusicYard = 0, MusicHouse = 1, MusicDanger = 0 },
		Stirring = { MusicYard = 0, MusicHouse = 0.35, MusicDanger = 0.35 },
		Awake = { MusicYard = 0, MusicHouse = 0, MusicDanger = 1 },
	},
	-- Seconds to get from silent to full, or back.
	MusicFadeSeconds = 1.2,

	-- Every gulp in a row is a little higher, up to this many.
	GulpSteps = 6,
	GulpStep = 0.07,
	GulpRowSeconds = 1,
	-- How often a crying blob sobs, in seconds.
	CryEverySeconds = 3.4,

	-- Little buzzes in the phone or the gamepad. Players can also turn these off in Roblox's settings.
	Buzz = {
		Enabled = true,
		Types = { Light = "UIClick", Good = "UINotification", Thump = "GameplayCollision", Boom = "GameplayExplosion" },
		-- The heartbeat while he stirs: seconds between beats, at the start and just before he wakes.
		HeartSlow = 1.15,
		HeartFast = 0.5,
		HeartGap = 0.16,
		-- How near the hand has to land for a big and a small buzz.
		BoomDistance = 45,
		ThumpDistance = 120,
	},
}
