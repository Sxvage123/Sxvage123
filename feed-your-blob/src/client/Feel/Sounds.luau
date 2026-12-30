--!strict
-- Plays sounds. Nothing in here can fail or pile up: a sound that is missing is simply not heard,
-- and there are never more than a few at once.
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Pool = require(script.Parent.Parent.Views.Pool)
local SoundConfig = require(ReplicatedStorage.Shared.Config.SoundConfig)
local SoundLengths = require(ReplicatedStorage.Shared.Config.SoundLengths)

local Sounds = {}

local STAND_IN_SECONDS = 0.5

type Voice = { Sound: Sound, Place: Attachment?, EndsAt: number }
type Kit = { Entry: SoundConfig.Entry, Voices: { Voice }, LastAt: number, Seconds: number }
local kits: { [string]: Kit } = {}
local important: { [string]: boolean } = {}
for _, name in SoundConfig.Important do
	important[name] = true
end

-- One invisible block in the middle of the world. Sounds from a place hang on it by their own hook.
local speakers: Part?
local effects: SoundGroup?
local random = Random.new()

function Sounds.idOf(name: string): string?
	local entry = SoundConfig.Sounds[name]
	return if entry.SoundId > 0 then `rbxassetid://{entry.SoundId}` else entry.StandIn
end

function Sounds.group(name: string, volume: number): SoundGroup
	local group = Instance.new("SoundGroup")
	group.Name = name
	group.Volume = volume
	group.Parent = SoundService
	return group
end

function Sounds.make(name: string, group: SoundGroup?): Sound?
	local id = Sounds.idOf(name)
	if not id then
		return nil
	end
	local entry = SoundConfig.Sounds[name]
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = id
	sound.Volume = entry.Volume
	sound.SoundGroup = group
	if entry.Far then
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = entry.Near or 20
		sound.RollOffMaxDistance = entry.Far
	end
	return sound
end

local function busyVoices(now: number): number
	local count = 0
	for _, kit in kits do
		for _, voice in kit.Voices do
			if voice.EndsAt > now then
				count += 1
			end
		end
	end
	return count
end

-- A voice that is free, a new one, or the one that has been going the longest.
local function pick(name: string, kit: Kit, now: number): Voice?
	local oldest: Voice?
	for _, voice in kit.Voices do
		if voice.EndsAt <= now then
			return voice
		elseif not oldest or voice.EndsAt < oldest.EndsAt then
			oldest = voice
		end
	end
	if #kit.Voices >= (kit.Entry.AtOnce or 1) then
		return oldest
	end
	local sound = Sounds.make(name, effects)
	if not sound then
		return nil
	end
	local place: Attachment?
	if kit.Entry.Far then
		local hook = Instance.new("Attachment")
		hook.Name = name
		hook.Parent = speakers
		sound.Parent = hook
		place = hook
	else
		sound.Parent = SoundService
	end
	local voice: Voice = { Sound = sound, Place = place, EndsAt = 0 }
	table.insert(kit.Voices, voice)
	return voice
end

-- `at` is where it comes from, for sounds with a place. `pitch` 1 is normal, 2 twice as high.
function Sounds.play(name: string, at: Vector3?, pitch: number?)
	local kit = kits[name]
	if not kit then
		return
	end
	local now = os.clock()
	if now - kit.LastAt < (kit.Entry.Gap or 0.05) then
		return
	end
	if not important[name] and busyVoices(now) >= SoundConfig.MaxAtOnce then
		return
	end
	if at and kit.Entry.Far then
		-- Nobody would hear it from here.
		local camera = workspace.CurrentCamera
		if camera and (camera.CFrame.Position - at).Magnitude > kit.Entry.Far then
			return
		end
	end
	local voice = pick(name, kit, now)
	if not voice then
		return
	end
	kit.LastAt = now
	local spread = kit.Entry.Spread or 0
	local speed = (pitch or 1) * (1 + random:NextNumber(-spread, spread))
	if voice.Place and at then
		voice.Place.Position = at
	end
	voice.EndsAt = now + kit.Seconds / speed
	voice.Sound.PlaybackSpeed = speed
	voice.Sound:Play()
end

-- Cuts it off, such as the snoring when something wakes him.
function Sounds.stop(name: string)
	local kit = kits[name]
	if kit then
		for _, voice in kit.Voices do
			if voice.EndsAt > os.clock() then
				voice.EndsAt = 0
				voice.Sound:Stop()
			end
		end
	end
end

function Sounds.start()
	local block = Instance.new("Part")
	block.Name = "Speakers"
	block.Anchored = true
	block.CanCollide = false
	block.CanTouch = false
	block.CanQuery = false
	block.CastShadow = false
	block.Transparency = 1
	block.Size = Vector3.one
	block.CFrame = CFrame.identity
	block.Parent = Pool.folder()
	speakers = block
	effects = Sounds.group("Effects", SoundConfig.EffectsVolume)

	local ids = {}
	for name, entry in SoundConfig.Sounds do
		local id = Sounds.idOf(name)
		-- Music plays itself.
		if id then
			table.insert(ids, id)
			if not SoundConfig.Music.Yard[name] then
				local seconds = if entry.SoundId > 0 then (SoundLengths :: any)[name] else STAND_IN_SECONDS
				kits[name] = { Entry = entry, Voices = {}, LastAt = -math.huge, Seconds = seconds or 1 }
			end
		end
	end
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(ids)
		end)
	end)
end

return Sounds
