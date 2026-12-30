--!strict
-- Sunny in the yard, on tiptoes in the house, and running when he wakes up. All pieces fade into each
-- other, and one nobody hears is paused.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Interaction = require(script.Parent.Parent.Interaction)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local SoundConfig = require(ReplicatedStorage.Shared.Config.SoundConfig)
local Sounds = require(script.Parent.Sounds)
local State = require(script.Parent.Parent.State)

local Music = {}

type Track = { Sound: Sound, Level: number, Drawn: number }
local tracks: { [string]: Track } = {}

function Music.mood(): string
	local here = Interaction.myPosition()
	local inside = here ~= nil and LayoutConfig.isInside(here)
	local phase = State.giant.Phase
	if phase == "Awake" then
		return if inside then "Awake" else "YardAwake"
	elseif not inside then
		return "Yard"
	end
	return if phase == "Stirring" then "Stirring" else "House"
end

function Music.level(name: string): number
	return if tracks[name] then tracks[name].Level else 0
end

function Music.tick(delta: number)
	local goals = SoundConfig.Music[Music.mood()]
	local step = delta / SoundConfig.MusicFadeSeconds
	for name, track in tracks do
		local goal = goals[name]
		if track.Level < goal then
			track.Level = math.min(goal, track.Level + step)
		elseif track.Level > goal then
			track.Level = math.max(goal, track.Level - step)
		end
		if track.Drawn ~= track.Level then
			track.Drawn = track.Level
			track.Sound.Volume = track.Level * SoundConfig.Sounds[name].Volume
			-- Playing again goes on where it stopped.
			local shouldPlay = track.Level > 0
			if track.Sound.Playing ~= shouldPlay then
				track.Sound.Playing = shouldPlay
			end
		end
	end
end

function Music.start()
	local group = Sounds.group("Music", SoundConfig.MusicVolume)
	for name in SoundConfig.Music.Yard do
		local sound = Sounds.make(name, group)
		if sound then
			sound.Looped = true
			sound.Volume = 0
			sound.Parent = group
			tracks[name] = { Sound = sound, Level = 0, Drawn = 0 }
		end
	end
end

return Music
