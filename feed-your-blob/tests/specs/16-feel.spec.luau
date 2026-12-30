--!nonstrict
-- How every touch feels: what you hear, what buzzes, what bounces, and what it costs per frame.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local Play = require("../engine/play")
local Budget = require("../engine/budget")
local Vector3 = roblox.Vector3

return function(test, expect)
	local mod, as, actor, pen, stand, give, hud, join = Play.mod, Play.as, Play.actor, Play.pen, Play.stand, Play.give, Play.hud, Play.join

	local function server(options)
		options = options or {}
		if options.sounds == nil then options.sounds = true end
		return Play.server(options)
	end
	-- What this player heard since the last `forget`, without the music, snoring and crying.
	local BACKGROUND = { Snore = true, Cry = true }
	local function forget(world) table.clear(world.heard) table.clear(world.felt) end
	local function heard(world, player, name)
		local list = {}
		for _, entry in world.heard do
			if entry.Player == player and (if name then entry.Name == name else not BACKGROUND[entry.Name]) then table.insert(list, entry) end
		end
		return list
	end
	local function names(world, player)
		local list = {}
		for _, entry in heard(world, player) do table.insert(list, entry.Name) end
		return table.concat(list, " ")
	end
	local function felt(world, player)
		local list = {}
		for _, entry in world.felt do
			if entry.Player == player then table.insert(list, entry.Type) end
		end
		return table.concat(list, " ")
	end
	local function carry(world, player, foods)
		world:asServer(function()
			for _, food in foods do table.insert(actor(world, player).Carry, { Food = food, Spot = 1 }) end
			world.Broadcast.carry(actor(world, player))
		end)
		world:step(0.6)
	end
	local function wake(world, by)
		world:asServer(function() world:requireModule(world.server.Services.GiantService).wake(by) end)
	end
	local function music(world, player, name) return as(world, player, function() return mod(world, player, "Feel/Music").level(name) end) end
	local function stirring(world, noise)
		world:asServer(function()
			world.Broadcast.noise(noise)
			world.Broadcast.giant({ Phase = "Stirring" })
		end)
	end
	-- A hand that lands there after this long, without the giant really hunting anybody.
	local function slam(world, at, seconds)
		world:asServer(function()
			world.Broadcast.slam(world.Layout.groundUnder(at + Vector3.new(0, 3, 0)), world:service("Workspace"):GetServerTimeNow() + seconds)
		end)
	end
	-- Awake, but he does not aim at anybody by himself.
	local function pretendAwake(world, by)
		world:asServer(function() world.Broadcast.giant({ Phase = "Awake", Ends = world:service("Workspace"):GetServerTimeNow() + 15, By = by }) end)
		world:step(0.1)
	end
	local function onScreen(world, player, gui, name)
		for _, item in world:screenshot(player) do
			if item.Instance.Name == name then return item.Instance end
		end
		return nil
	end

	-- The list itself ------------------------------------------------------------------------------

	test("every sound in the list has a file with the right length, and every file is in the list", function()
		local world = server()
		local Config = world:asServer(function() return world:requireModule(world.shared.Config.SoundConfig) end)
		local Lengths = world:asServer(function() return world:requireModule(world.shared.Config.SoundLengths) end)
		local files = {}
		for _, file in fs.readDir("audio/out") do
			local name = file:match("^(%w+)%.ogg$")
			if name then
				files[name] = true
				expect.truthy(Config.Sounds[name], `{name} is not in SoundConfig`)
			end
		end
		for name, entry in Config.Sounds do
			expect.truthy(files[name], `no file for {name}`)
			expect.truthy(Lengths[name] and Lengths[name] > 0.02, `no length for {name}`)
			expect.truthy(entry.Volume > 0 and entry.Volume <= 1, `{name} has a strange volume`)
			expect.equal(entry.Far == nil, entry.Near == nil, name)
			if entry.Far then expect.truthy(entry.Far > entry.Near * 2, name) end
		end
		for _, name in Config.Important do expect.truthy(Config.Sounds[name], name) end
		for mood, levels in Config.Music do
			for track, level in levels do
				expect.truthy(Config.Sounds[track], track)
				expect.truthy(level >= 0 and level <= 1, mood)
			end
			for track in Config.Music.Yard do expect.truthy(levels[track], `{mood} says nothing about {track}`) end
		end
		-- The snoring is exactly one breath long.
		local Client = world:asServer(function() return world:requireModule(world.shared.Config.ClientConfig) end)
		expect.near(Lengths.Snore, Client.Giant.BreathSeconds.Asleep, 0.02)
	end)

	test("every sound name used in the code exists", function()
		local world = server()
		local Config = world:asServer(function() return world:requireModule(world.shared.Config.SoundConfig) end)
		local used = {}
		local function visit(folder)
			for _, name in fs.readDir(folder) do
				local at = `{folder}/{name}`
				if fs.isDir(at) then visit(at) else
					for call in fs.readFile(at):gmatch("Sounds%.%a+%b()") do
						for word in call:gmatch('"(%a+)"') do used[word] = true end
					end
				end
			end
		end
		visit("src/client")
		for name in used do
			if name ~= "Effects" and name ~= "Music" and name ~= "Awake" then expect.truthy(Config.Sounds[name], name) end
		end
		for name in Config.Sounds do
			expect.truthy(used[name] or Config.Music.Yard[name], `{name} is never played`)
		end
	end)

	test("the shipped game has no numbers yet: it stays quiet, or uses sounds that are part of Roblox", function()
		local world = server({ sounds = false })
		local player = join(world, { screen = "Phone" })
		stand(world, player, pen(world, player).Spawn)
		carry(world, player, { 1, 2 })
		world:tap(player, "Main")
		world:step(2)
		wake(world)
		world:step(3)
		for _, entry in world.heard do
			expect.truthy(entry.Sound.SoundId:find("^rbxasset://sounds/%a+%.mp3$"), entry.Sound.SoundId)
		end
		expect.equal(#heard(world, player, "Gulp"), 2)
		for _, instance in world:service("SoundService"):GetDescendants() do
			if instance.ClassName == "Sound" then expect.truthy(#instance.SoundId > 0, instance.Name) end
		end
		world:assertClean()
	end)

	-- One thing, one sound -------------------------------------------------------------------------

	test("grabbing: one sound and one light tap, at the same moment as the finger", function()
		local world = server({ lag = 0.2 })
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 20, CarrySlots = 3 })
		Play.goTo(world, player, "Floor")
		world:step(0.5)
		forget(world)
		world:tap(player, "Main")
		-- Before the server can even have heard of it.
		expect.equal(names(world, player), "Grab")
		expect.equal(felt(world, player), "UIClick")
		world:step(2)
		expect.equal(names(world, player), "Grab")
	end)

	test("each piece you grab sounds a little higher than the last", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 20, CarrySlots = 5 })
		forget(world)
		for _ = 1, 4 do
			Play.goTo(world, player, "Floor")
			world:tap(player, "Main")
			world:step(0.6)
		end
		local list = heard(world, player, "Grab")
		expect.equal(#list, 4)
		-- The random part is smaller than two steps.
		expect.truthy(list[3].Pitch > list[1].Pitch)
		expect.truthy(list[4].Pitch > list[2].Pitch)
	end)

	test("a grab the server refuses, and one with full hands, do not cheer", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 20 })
		carry(world, player, { 1, 2 })
		Play.goTo(world, player, "Floor")
		forget(world)
		world:tap(player, "Main")
		world:step(1)
		expect.equal(#heard(world, player, "Grab"), 0)
		expect.equal(#heard(world, player, "No"), 1)
	end)

	test("dropping makes one soft sound, and only when something was dropped", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 20 })
		stand(world, player, Vector3.new(30, 0, 160))
		forget(world)
		as(world, player, function() mod(world, player, "Actions").drop() end)
		world:step(0.5)
		expect.equal(names(world, player), "")
		carry(world, player, { 1 })
		as(world, player, function() mod(world, player, "Actions").drop() end)
		world:step(0.5)
		expect.equal(names(world, player), "Drop")
	end)

	test("feeding: one gulp and one thump per piece, each higher, then the fanfare once", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 148, CarrySlots = 3 })
		carry(world, player, { 4, 4, 4, 4 })
		stand(world, player, pen(world, player).Spawn)
		world:step(1)
		forget(world)
		world:tap(player, "Main")
		world:step(3)
		expect.equal(names(world, player), "Gulp Gulp Gulp Gulp SizeUp")
		local gulps = heard(world, player, "Gulp")
		expect.truthy(gulps[4].Pitch > gulps[1].Pitch + 0.1)
		expect.truthy(gulps[1].Pitch > 0.9 and gulps[4].Pitch < 1.5)
		expect.near(gulps[1].Place.X, pen(world, player).Center.X, 0.1)
		expect.equal(felt(world, player), "GameplayCollision GameplayCollision GameplayCollision GameplayCollision UINotification")
		-- A bite that does not reach a new size has no fanfare, and the notes start low again.
		carry(world, player, { 1 })
		forget(world)
		world:tap(player, "Main")
		world:step(2)
		expect.equal(names(world, player), "Gulp")
		expect.truthy(heard(world, player)[1].Pitch < 1.05)
	end)

	test("the first bite ever is a happy one, with no fanfare on top", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		carry(world, player, { 1 })
		stand(world, player, pen(world, player).Spawn)
		forget(world)
		world:tap(player, "Main")
		world:step(3)
		expect.equal(#heard(world, player, "Gulp"), 1)
		expect.equal(#heard(world, player, "Happy") + #heard(world, player, "SizeUp"), 1)
	end)

	test("other players hear the gulps from the right pen, but nothing buzzes for them", function()
		local world = server()
		local player, friend = join(world, { screen = "Phone" }), join(world, { screen = "Phone" })
		give(world, player, { Growth = 148 })
		give(world, friend, { Growth = 30 })
		carry(world, player, { 4, 4 })
		stand(world, player, pen(world, player).Spawn)
		stand(world, friend, pen(world, player).Spawn + Vector3.new(6, 0, 0))
		world:step(1)
		forget(world)
		world:tap(player, "Main")
		world:step(3)
		expect.equal(names(world, friend), "Gulp Gulp")
		expect.near(heard(world, friend)[1].Place.X, pen(world, player).Center.X, 0.1)
		expect.equal(felt(world, friend), "")
	end)

	test("buying, being too poor and tapping around each have their own sound", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 20, Coins = 60 })
		stand(world, player, Vector3.new(40, 0, 200))
		forget(world)
		world:tap(player, "OpenUpgrades")
		world:step(0.5)
		expect.equal(names(world, player), "Tap")
		forget(world)
		local row = hud(player, "SoftShoes") or hud(player, "CarrySlots")
		expect.truthy(row)
		as(world, player, function() mod(world, player, "Actions").buy("CarrySlots") end)
		world:step(1)
		expect.equal(#heard(world, player, "Buy") + #heard(world, player, "No"), 1)
	end)

	test("a fence that flies apart booms once, for everyone near it", function()
		local world = server()
		local player, friend = join(world, { screen = "Phone" }), join(world, { screen = "Phone" })
		give(world, player, { Growth = 16000, Form = "Fire" })
		give(world, friend, { Growth = 30 })
		stand(world, player, pen(world, player).Spawn)
		stand(world, friend, pen(world, player).Spawn + Vector3.new(6, 0, 0))
		forget(world)
		as(world, player, function() mod(world, player, "Actions").breakOut() end)
		world:step(6)
		expect.equal(#heard(world, player, "BreakOut"), 1)
		expect.equal(#heard(world, friend, "BreakOut"), 1)
		expect.truthy(felt(world, player):find("GameplayExplosion"))
		expect.equal(felt(world, friend), "")
	end)

	-- The giant ------------------------------------------------------------------------------------

	test("he snores once per breath while he sleeps, and stops in the middle when something wakes him", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 20 })
		stand(world, player, Vector3.new(20, 0, 60))
		forget(world)
		world:step(12.2)
		local snores = heard(world, player, "Snore")
		expect.truthy(#snores == 3 or #snores == 4, #snores)
		expect.near(snores[2].At - snores[1].At, 4, 0.05)
		expect.truthy(snores[1].Place.Y > 60)
		while #heard(world, player, "Snore") == #snores do world:step(0.1) end
		world:step(1)
		local before = world.instances.data[snores[1].Sound].stops or 0
		wake(world)
		world:step(0.2)
		expect.equal(world.instances.data[snores[1].Sound].stops, before + 1)
		forget(world)
		world:step(6)
		expect.equal(#heard(world, player, "Snore"), 0)
	end)

	test("waking up growls once; when somebody paid for it he sneezes instead", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 20 })
		forget(world)
		pretendAwake(world)
		world:step(1)
		-- The server saying it again changes nothing.
		pretendAwake(world)
		world:step(1)
		expect.equal(#heard(world, player, "Growl"), 1)
		expect.equal(#heard(world, player, "Sneeze"), 0)
		world:asServer(function() world.Broadcast.giant({ Phase = "Asleep" }) end)
		world:step(1)
		forget(world)
		pretendAwake(world, "Milo")
		world:step(1)
		expect.equal(#heard(world, player, "Growl"), 0)
		expect.equal(#heard(world, player, "Sneeze"), 1)
	end)

	test("a hand: the whoosh ends when the slam begins, and the buzz is bigger the nearer it lands", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 20 })
		stand(world, player, Vector3.new(20, 0, 60))
		pretendAwake(world)
		world:step(2)
		local Lengths = as(world, player, function() return world:requireModule(world.shared.Config.SoundLengths) end)
		for _, case in { { 30, "GameplayExplosion" }, { 80, "GameplayCollision" }, { 135, nil } } do
			forget(world)
			slam(world, Vector3.new(20 - case[1] * 0.8, 0, 60 - case[1] * 0.6), 2)
			world:step(3)
			local whoosh, hit = heard(world, player, "Whoosh"), heard(world, player, "Slam")
			expect.equal(#whoosh, 1)
			expect.equal(#hit, 1)
			expect.near(hit[1].At - whoosh[1].At, Lengths.Whoosh, 0.05)
			local text = felt(world, player):gsub("UIClick ?", ""):gsub(" $", "")
			expect.equal(text, case[2] or "")
		end
	end)

	test("PHEW! after a near miss, but not when he got you, and not when you were never in danger", function()
		local world = server({ lag = 0.15 })
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 20 })
		local function round(at, leave, caught)
			stand(world, player, at)
			world:asServer(function() world.Broadcast.giant({ Phase = "Asleep" }) end)
			world:step(1)
			pretendAwake(world)
			world:step(1)
			slam(world, Vector3.new(20, 0, 60), 2)
			world:step(1)
			expect.equal(hud(player, "Move").Visible, at.X == 20)
			forget(world)
			if leave then stand(world, player, Vector3.new(50, 0, 80)) end
			world:step(0.98)
			if caught then world:asServer(function() world.Broadcast.caught(actor(world, player), {}) end) end
			local words = nil
			for _ = 1, 20 do
				world:step(0.05)
				if hud(player, "Move").Visible and hud(player, "Move").Words.Text == "PHEW!" then words = "PHEW!" end
			end
			world:step(2)
			expect.falsy(hud(player, "Move").Visible)
			return words, #heard(world, player, "Phew")
		end
		local words, sounds = round(Vector3.new(20, 0, 60), true, false)
		expect.equal(words, "PHEW!")
		expect.equal(sounds, 1)
		words, sounds = round(Vector3.new(20, 0, 60), false, true)
		expect.equal(words, nil)
		expect.equal(sounds, 0)
		words, sounds = round(Vector3.new(70, 0, 80), false, false)
		expect.equal(words, nil)
		expect.equal(sounds, 0)
	end)

	test("the warning lights up only at the very end, and a used circle starts dark again", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 20 })
		stand(world, player, Vector3.new(50, 0, 80))
		pretendAwake(world)
		for _ = 1, 3 do
			slam(world, Vector3.new(20, 0, 60), 2)
			world:step(1.4)
			local circle = Play.modelsNamed(world, player, "Warning")[1]
			expect.equal(circle.Fill.Material.Name, "SmoothPlastic")
			world:step(0.4)
			expect.equal(circle.Fill.Material.Name, "Neon")
			world:step(1)
			expect.equal(#Play.modelsNamed(world, player, "Warning"), 0)
		end
	end)

	test("a caught player hears it once, a pot clangs from where it stands", function()
		local world = server()
		local player, friend = join(world, { screen = "Phone" }), join(world, { screen = "Phone" })
		give(world, player, { Growth = 20 })
		give(world, friend, { Growth = 20 })
		stand(world, friend, Vector3.new(10, 0, 70))
		stand(world, player, Vector3.new(10, 0, 70))
		forget(world)
		world:asServer(function() world.Broadcast.caught(actor(world, player), {}) end)
		world:step(1)
		expect.equal(#heard(world, player, "Caught"), 1)
		expect.equal(#heard(world, friend, "Caught"), 0)
		world:walkTo(player, world.Layout.Pots[1])
		world:step(0.5)
		local pots = heard(world, player, "Pot")
		expect.equal(#pots, 1)
		expect.near(pots[1].Place.X, world.Layout.Pots[1].X, 0.1)
		-- It gets up again without a sound.
		stand(world, player, Vector3.new(60, 0, 80))
		forget(world)
		world:asServer(function() world.Broadcast.pot(1, nil) end)
		world:step(2)
		expect.equal(#heard(world, player, "Pot"), 0)
	end)

	test("the heart beats in pairs while he stirs, faster when it gets louder, and never at home or in hiding", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 20 })
		local function beats(at, noise)
			stand(world, player, at)
			forget(world)
			local count = 0
			for _ = 1, 20 do
				stirring(world, noise)
				world:step(0.25)
			end
			for _, entry in world.felt do count += 1 end
			return count
		end
		local inside = Vector3.new(20, 0, 60)
		local calm, wild = beats(inside, 62), beats(inside, 98)
		expect.truthy(calm >= 6 and calm <= 12, calm)
		expect.truthy(wild >= 16 and wild <= 24, wild)
		expect.equal(beats(pen(world, player).Spawn, 98), 0)
		local cup = world.Layout.Hideouts[2]
		expect.equal(beats(cup.Position, 98), 0)
	end)

	test("one crying blob nearby can be heard, and stops for good at the first bite", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		local friend = join(world, { screen = "Phone" })
		stand(world, player, pen(world, player).Spawn)
		forget(world)
		world:step(10)
		local cries = heard(world, player, "Cry")
		expect.truthy(#cries >= 2 and #cries <= 4, #cries)
		expect.near(cries[1].Place.X, pen(world, player).Center.X, 0.1)
		stand(world, player, Vector3.new(0, 0, 20))
		forget(world)
		world:step(10)
		expect.equal(#heard(world, player, "Cry"), 0)
		-- Back at both pens, which are full now.
		give(world, player, { Growth = 3 })
		give(world, friend, { Growth = 3 })
		stand(world, player, pen(world, player).Spawn)
		forget(world)
		world:step(10)
		expect.equal(#heard(world, player, "Cry"), 0)
	end)

	-- Music ----------------------------------------------------------------------------------------

	test("music: sunny outside, quiet inside, wild when he wakes, and never two at full volume", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 20 })
		stand(world, player, pen(world, player).Spawn)
		world:step(3)
		local function levels() return music(world, player, "MusicYard"), music(world, player, "MusicHouse"), music(world, player, "MusicDanger") end
		expect.same({ levels() }, { 1, 0, 0 })
		stand(world, player, Vector3.new(20, 0, 60))
		local halfway = music(world, player, "MusicHouse")
		expect.truthy(halfway > 0.1 and halfway < 0.6, halfway)
		for _ = 1, 30 do
			world:step(0.1)
			local a, b, c = levels()
			expect.truthy(a + b + c <= 1.25, `{a} {b} {c}`)
		end
		expect.same({ levels() }, { 0, 1, 0 })
		stirring(world, 70)
		world:step(1.3)
		expect.truthy(select(2, levels()) < 0.5)
		expect.truthy(select(3, levels()) > 0.2)
		pretendAwake(world)
		world:step(2)
		expect.same({ levels() }, { 0, 0, 1 })
		-- Silent pieces do not play along for nothing.
		local playing = 0
		for _, sound in world:service("SoundService"):GetDescendants() do
			if sound.ClassName == "Sound" and sound.Looped and sound.Playing then playing += 1 end
		end
		expect.equal(playing, 1)
		world:asServer(function() world.Broadcast.giant({ Phase = "Asleep" }) end)
		stand(world, player, pen(world, player).Spawn)
		world:step(3)
		expect.same({ levels() }, { 1, 0, 0 })
	end)

	-- When it gets crazy ---------------------------------------------------------------------------

	test("two hundred events in one second: a handful of sounds, and no more than allowed at once", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 20 })
		stand(world, player, Vector3.new(20, 0, 60))
		local Sounds = mod(world, player, "Feel/Sounds")
		local Config = as(world, player, function() return world:requireModule(world.shared.Config.SoundConfig) end)
		local all = {}
		for name in Config.Sounds do
			if not Config.Music.Yard[name] then table.insert(all, name) end
		end
		table.sort(all)
		local made = 0
		for index = 1, 200 do
			as(world, player, function() Sounds.play(all[index % #all + 1], Vector3.new(20, 0, 50), 1) end)
			world:step(0.005, 0.005)
		end
		local place = world:service("SoundService")
		for _, sound in place:GetDescendants() do if sound.ClassName == "Sound" and not sound.Looped then made += 1 end end
		for _, sound in Play.visuals(world, player):GetDescendants() do if sound.ClassName == "Sound" then made += 1 end end
		-- Never more objects than the list allows, however long this goes on.
		local allowed = 0
		for name, entry in Config.Sounds do if not Config.Music.Yard[name] then allowed += entry.AtOnce or 1 end end
		expect.truthy(made <= allowed, `{made} of {allowed}`)
		local before = made
		for index = 1, 200 do
			as(world, player, function() Sounds.play(all[index % #all + 1], Vector3.new(20, 0, 50), 1) end)
			world:step(0.02)
		end
		made = 0
		for _, sound in place:GetDescendants() do if sound.ClassName == "Sound" and not sound.Looped then made += 1 end end
		for _, sound in Play.visuals(world, player):GetDescendants() do if sound.ClassName == "Sound" then made += 1 end end
		expect.truthy(made <= allowed and made >= before)
		world:assertClean()
	end)

	test("when it is busy small sounds wait, but the warning always gets through", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 20 })
		stand(world, player, Vector3.new(20, 0, 60))
		local Sounds = mod(world, player, "Feel/Sounds")
		as(world, player, function()
			for _, name in { "BreakOut", "Growl", "Sneeze", "SizeUp", "Buy", "Coins", "Caught", "Phew", "Happy", "Pot", "Cry", "Snore", "Drop" } do
				Sounds.play(name, Vector3.new(20, 0, 50))
			end
			forget(world)
			Sounds.play("Grab")
			Sounds.play("Alert")
		end)
		expect.equal(names(world, player), "Alert")
	end)

	test("the same sound twice in the same moment is one sound, and far away ones are not even started", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 20 })
		stand(world, player, Vector3.new(20, 0, 60))
		local Sounds = mod(world, player, "Feel/Sounds")
		forget(world)
		as(world, player, function()
			Sounds.play("Gulp", Vector3.new(20, 0, 50))
			Sounds.play("Gulp", Vector3.new(20, 0, 50))
			Sounds.play("Happy", Vector3.new(20, 0, 250))
			Sounds.play("Nonsense")
		end)
		expect.equal(names(world, player), "Gulp")
	end)

	test("a phone without a motor, and an old Roblox, are simply still", function()
		local world = server()
		world.noHaptics = true
		world.preloadFails = true
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 148 })
		carry(world, player, { 4, 4 })
		stand(world, player, pen(world, player).Spawn)
		world:tap(player, "Main")
		world:step(3)
		expect.equal(#world.felt, 0)
		expect.truthy(#heard(world, player, "Gulp") == 2)
		world:assertClean()
	end)

	test("leaving in the middle of a feast or a hunt breaks nothing for the others", function()
		local world = server()
		local player, friend = join(world, { screen = "Phone" }), join(world, { screen = "Phone" })
		give(world, player, { Growth = 148, CarrySlots = 3 })
		give(world, friend, { Growth = 30 })
		carry(world, player, { 4, 4, 4, 4 })
		stand(world, player, pen(world, player).Spawn)
		stand(world, friend, pen(world, player).Spawn)
		world:tap(player, "Main")
		world:step(0.5)
		world:leave(player)
		world:step(2)
		wake(world)
		world:step(1)
		world:assertClean()
		expect.truthy(#heard(world, friend) > 0)
	end)

	-- What you see ---------------------------------------------------------------------------------

	test("bites: crumbs in the food's color, and one number that counts up and goes away", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 210, CarrySlots = 3 })
		carry(world, player, { 1, 1, 1 })
		stand(world, player, pen(world, player).Spawn)
		world:step(1)
		world:tap(player, "Main")
		local gui
		for _, instance in Play.visuals(world, player):GetDescendants() do
			if instance.Name == "Bite" and instance.Parent.Parent and instance.ClassName == "BillboardGui" and instance.Enabled then gui = instance end
		end
		expect.equal(gui, nil)
		local texts, last = {}, nil
		for _ = 1, 70 do
			world:step(0.05)
			for _, instance in Play.visuals(world, player):GetDescendants() do
				if instance.ClassName == "BillboardGui" and instance.Name == "Bite" and instance.Enabled then
					local text = instance.Words.Text
					if text ~= last then table.insert(texts, text) last = text end
					expect.truthy(instance.Words.TextSize >= 30 and instance.Words.TextSize < 60)
				end
			end
		end
		-- Somebody at the other end of the kitchen does not pay for any of this.
		stand(world, player, Vector3.new(0, 0, -30))
		as(world, player, function() mod(world, player, "Views/CarryView").swallowed:fire(actor(world, player).Pen, 1) end)
		world:step(0.05)
		for _, instance in Play.visuals(world, player):GetDescendants() do
			if instance.ClassName == "BillboardGui" and instance.Name == "Bite" then expect.falsy(instance.Enabled) end
		end
		stand(world, player, pen(world, player).Spawn)
		local one = world.Food.List[1].Growth
		expect.same(texts, { `+{one}`, `+{one * 2}`, `+{one * 3}` })
		local emitted, still = 0, 0
		for _, instance in Play.visuals(world, player):GetDescendants() do
			if instance.ClassName == "ParticleEmitter" and instance.Name == "Crumbs" then emitted += world.instances.data[instance].emitted or 0 end
			if instance.Name == "Bite" and instance.Enabled then still += 1 end
		end
		expect.truthy(emitted >= 15 and emitted <= 60, emitted)
		expect.equal(still, 0)
		-- The next meal counts from zero.
		carry(world, player, { 1 })
		world:tap(player, "Main")
		world:step(0.8)
		for _, instance in Play.visuals(world, player):GetDescendants() do
			if instance.ClassName == "BillboardGui" and instance.Name == "Bite" and instance.Enabled then last = instance.Words.Text end
		end
		expect.equal(last, `+{one}`)
	end)

	test("the red glow grows with the noise, breathes, stays steady with Reduce Motion, and is gone outside", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 20 })
		stand(world, player, Vector3.new(20, 0, 60))
		local function strength(noise)
			local low, high = 1, 0
			for _ = 1, 40 do
				world:asServer(function() world.Broadcast.noise(noise) end)
				world:step(0.05)
				local glow = onScreen(world, player, "Heat", "Glow")
				local now = if glow then 1 - glow.BackgroundTransparency else 0
				low, high = math.min(low, now), math.max(high, now)
			end
			return low, high
		end
		local _, quiet = strength(20)
		expect.equal(quiet, 0)
		local _, some = strength(45)
		local low, much = strength(90)
		expect.truthy(some > 0 and much > some * 1.5, `{some} {much}`)
		expect.truthy(much - low > 0.05)
		expect.truthy(much <= 0.75)
		world.instances.asHarness(function() world:service("GuiService").ReducedMotionEnabled = true end)
		world:step(0.1)
		low, much = strength(90)
		expect.near(low, much, 0.001)
		-- It never hides a button: it is behind all of them.
		expect.truthy(player.PlayerGui.Heat.DisplayOrder < player.PlayerGui.Hud.DisplayOrder)
		stand(world, player, pen(world, player).Spawn)
		_, much = strength(90)
		world:step(0.2)
		expect.equal(onScreen(world, player, "Heat", "Glow"), nil)
	end)

	test("while he is awake a green arrow shows the nearest hiding spot, and the guide's arrows step aside", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		stand(world, player, Vector3.new(30, 0, 60))
		local function green()
			for _, model in Play.modelsNamed(world, player, "Arrow") do
				if model.Arrow.Color.G > 0.9 and model.Arrow.Color.R < 0.5 then return model.Arrow end
			end
			return nil
		end
		world:step(0.5)
		expect.equal(green(), nil)
		expect.truthy(#Play.modelsNamed(world, player, "Chevron") > 0)
		pretendAwake(world)
		local mug = world.Layout.Hideouts[2]
		expect.truthy(green())
		expect.near(green().Position.X, mug.Position.X, 2)
		expect.near(green().Position.Z, mug.Position.Z, 2)
		expect.equal(#Play.modelsNamed(world, player, "Chevron"), 0)
		stand(world, player, Vector3.new(-90, 0, 50))
		expect.near(green().Position.X, world.Layout.Hideouts[1].Position.X, 2)
		stand(world, player, world.Layout.Hideouts[1].Position)
		expect.equal(green(), nil)
		world:asServer(function() world.Broadcast.giant({ Phase = "Asleep" }) end)
		stand(world, player, Vector3.new(30, 0, 60))
		expect.equal(green(), nil)
		expect.truthy(#Play.modelsNamed(world, player, "Chevron") > 0)
	end)

	test("buttons, slots and boxes bounce and come back to exactly their size", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 20, CarrySlots = 3 })
		Play.goTo(world, player, "Floor")
		world:step(1)
		local main, slot = hud(player, "Main"), hud(player, "Slot1")
		local size, wide = main.AbsoluteSize.X, slot.AbsoluteSize.X
		world.instances.eventOf(main, "InputBegan"):fireTo(nil, { UserInputType = roblox.Enum.UserInputType.Touch })
		expect.truthy(main.AbsoluteSize.X < size * 0.92, "the button gives way at once")
		world:step(1)
		expect.near(main.AbsoluteSize.X, size * 0.9, size * 0.01)
		world.instances.eventOf(main, "InputEnded"):fireTo(nil, { UserInputType = roblox.Enum.UserInputType.Touch })
		local biggest = 0
		for _ = 1, 30 do
			world:step(1 / 60)
			biggest = math.max(biggest, main.AbsoluteSize.X)
		end
		expect.truthy(biggest > size * 1.005 and biggest < size * 1.15, "it swings a little past its size")
		world:step(1.5)
		expect.near(main.AbsoluteSize.X, size, 0.01 * size + 5)
		expect.near(slot.AbsoluteSize.X, wide, 0.01)
	end)

	test("a very slow phone cannot make the bounces fly apart", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		local Spring = mod(world, player, "Hud/Spring")
		local sizes = {}
		as(world, player, function()
			Spring.new(function(size) table.insert(sizes, size) end).push(1.3)
		end)
		world:step(4, 0.25)
		for _, size in sizes do expect.truthy(size > 0.7 and size < 1.31, size) end
		expect.equal(sizes[#sizes], 1)
		local count = #sizes
		world:step(1)
		expect.equal(#sizes, count)
	end)

	test("the size bar runs smoothly to where it belongs, also through a new size", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 60 })
		stand(world, player, pen(world, player).Spawn)
		world:step(1)
		local fill = hud(player, "Fill")
		local before = fill.Size.X.Scale
		give(world, player, { Growth = 100 })
		world:step(1)
		local after = fill.Size.X.Scale
		expect.truthy(after > before)
		give(world, player, { Growth = 170 })
		world:step(2)
		expect.truthy(fill.Size.X.Scale < after, "starts over at the new size")
		-- What a player who joins now would see.
		local growth = 170
		expect.near(fill.Size.X.Scale, math.max(0.08, (growth - 150) / (400 - 150)), 0.01)
		-- A new little blob after a breakout: straight to the start, no party.
		world:asServer(function()
			world.PlayerData.get(player).Blob.Growth = 0
			world.Broadcast.me(player)
		end)
		for _ = 1, 10 do
			world:step(0.05)
			expect.truthy(fill.Size.X.Scale <= math.max(0.08, 20 / 250) + 0.01, fill.Size.X.Scale)
		end
	end)

	test("a big sum of coins counts up in a moment, and spending shows at once", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 20, Coins = 100 })
		world:step(1)
		local words = hud(player, "Coins")
		give(world, player, { Coins = 9000 })
		local seen = {}
		for _ = 1, 20 do
			world:step(0.1)
			seen[words.Text] = true
		end
		local steps = 0
		for _ in seen do steps += 1 end
		expect.truthy(steps >= 1)
		expect.equal(words.Text, "9K")
		give(world, player, { Coins = 50 })
		world:step(0.2)
		expect.truthy(tonumber(words.Text) and tonumber(words.Text) < 60, words.Text)
	end)

	-- Smooth on a cheap phone ----------------------------------------------------------------------

	test("budget: with six players nothing changes more than it needs to, wherever you are", function()
		local world, player = Budget.server()
		for _, place in Budget.places do
			stand(world, player, place.At(world, player))
			if place.Awake then wake(world) end
			world:step(1.5)
			local total, same, list = Budget.measure(world, player)
			expect.truthy(total <= 125, `{place.Name}: {total} changes per frame`)
			-- A hunt may waste a few, but nothing calm does.
			expect.truthy(same <= (if place.Awake then 9 else 4), `{place.Name}: {same} for nothing, first {list[1].Name}`)
		end
		world:assertClean()
	end)

	test("food behind your back lies still, and the glow of the hiding spots changes ten times a second", function()
		-- Alone, so that nobody's carried food gets counted.
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 20 })
		stand(world, player, Vector3.new(0, 0, 84))
		local function count(facing, word)
			local here = player.Character.HumanoidRootPart.Position
			world.instances.asHarness(function() player.Character:PivotTo(roblox.CFrame.lookAt(here, here + facing)) end)
			world:step(0.5)
			local _, _, list = Budget.measure(world, player)
			local sum = 0
			for _, entry in list do
				if entry.Name:find(word) then sum += entry.Sets end
			end
			return sum
		end
		local toward, away = count(Vector3.new(0, 0, -10), "^Food_.*CFrame$"), count(Vector3.new(0, 0, 10), "^Food_.*CFrame$")
		expect.truthy(toward > 6, toward)
		expect.truthy(away < toward * 0.6, `{away} of {toward}`)
		local glow = count(Vector3.new(0, 0, -10), "Glow%.Color$")
		expect.truthy(glow > 0.5 and glow < #world.Layout.Hideouts * 0.25, glow)
	end)

	test("blobs behind you slow down, but one that eats is always drawn in full", function()
		local world, player = Budget.server()
		local home = pen(world, player)
		stand(world, player, home.Spawn)
		local function face(at)
			local here = player.Character.HumanoidRootPart.Position
			world.instances.asHarness(function() player.Character:PivotTo(roblox.CFrame.lookAt(here, Vector3.new(at.X, here.Y, at.Z))) end)
			world:step(0.2)
		end
		local BlobView = mod(world, player, "Views/BlobView")
		local mine = actor(world, player).Pen
		local function moves(frames)
			local count, last = 0, nil
			for _ = 1, frames or 60 do
				world:step(1 / 60)
				local now = BlobView.get(mine).Body.Parts.Body.CFrame
				if now ~= last then count += 1 last = now end
			end
			return count
		end
		face(home.Center)
		expect.truthy(moves() >= 55)
		-- Standing with the back to it, the camera sees the other way.
		stand(world, player, home.Spawn + (home.Spawn - home.Center).Unit * 45)
		face(home.Spawn + (home.Spawn - home.Center).Unit * 200)
		local behind = moves()
		expect.truthy(behind >= 2 and behind <= 8, behind)
		-- A bite lands while nobody is looking: ready before anyone turns around.
		as(world, player, function() mod(world, player, "Views/CarryView").swallowed:fire(mine, 1) end)
		local eating = moves(18)
		expect.truthy(eating >= 16, eating)
	end)
end
