--!strict
-- Only sounds that ship with the engine. A missing file just stays silent.
local SoundService = game:GetService("SoundService")
local Settings = require(script.Parent.Settings)

type Def = { file: string, speed: number, volume: number }

local DEFS: { [string]: Def } = {
	click = { file = "clickfast.wav", speed = 1.1, volume = 0.5 },
	open = { file = "snap.mp3", speed = 1.2, volume = 0.4 },
	ping = { file = "electronicpingshort.wav", speed = 1, volume = 0.5 },
	bad = { file = "bass.wav", speed = 0.8, volume = 0.6 },
	swing = { file = "swordslash.wav", speed = 1.2, volume = 0.45 },
	slap = { file = "splat.wav", speed = 1.15, volume = 0.9 },
	steal = { file = "unsheath.wav", speed = 1.1, volume = 0.6 },
}

local folder = Instance.new("Folder")
folder.Name = "RotRushSounds"
folder.Parent = SoundService

local pool: { [string]: Sound } = {}

local Sounds = {}

function Sounds.play(name: string, speedMul: number?, volumeMul: number?)
	if not Settings.Sound then
		return
	end
	local def = DEFS[name]
	local volume = if def then def.volume * (volumeMul or 1) else 0
	if volume <= 0.01 then
		return
	end
	pcall(function()
		local sound = pool[name]
		if not sound then
			sound = Instance.new("Sound")
			sound.Name = name
			sound.SoundId = "rbxasset://sounds/" .. def.file
			sound.Parent = folder
			pool[name] = sound
		end
		sound.PlaybackSpeed = def.speed * (speedMul or 1)
		sound.Volume = volume
		SoundService:PlayLocalSound(sound)
	end)
end

-- A little ascending jingle made out of one ping.
function Sounds.jingle(pitches: { number }, gap: number, volumeMul: number?)
	task.spawn(function()
		for _, pitch in pitches do
			Sounds.play("ping", pitch, volumeMul)
			task.wait(gap)
		end
	end)
end

return Sounds
