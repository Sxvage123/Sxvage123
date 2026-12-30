--!nonstrict
local roblox = require("@lune/roblox")
local Play = require("../engine/play")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

return function(test, expect)
	local mod, as, actor, pen, stand, give, goTo, hud = Play.mod, Play.as, Play.actor, Play.pen, Play.stand, Play.give, Play.goTo, Play.hud
	local BODIES = { { "R6", 1 }, { "R15", 0.6 }, { "R15", 1 }, { "R15", 2 }, { "R6", 2 } }

	local function server(options)
		local world = Play.server(options)
		local function load(at) return world:asServer(function() return world:requireModule(at) end) end
		world.Giant = load(world.server.Services.GiantService)
		world.NoiseService = load(world.server.Services.NoiseService)
		world.Noise = load(world.shared.Logic.Noise)
		world.slams, world.caught = {}, {}
		world:asServer(function()
			world.Giant.caught:connect(function(who, foods) table.insert(world.caught, { who = who, foods = foods }) end)
		end)
		return world
	end
	local function join(world, options)
		options = options or {}
		options.runClient = options.runClient or false
		return Play.join(world, options)
	end
	local function setMode(world, player, mode) world:fire(player, world.Remotes.get("SetMode"), mode) end
	local function wake(world) expect.truthy(world:asServer(function() return world.Giant.wake() end), "he should wake") end
	local function lastSlam(world, player)
		local list = world:received(player, "Slam")
		return if #list > 0 then list[#list] else nil
	end
	local function phases(world, player)
		local names = {}
		for _, message in world:received(player, "Giant") do table.insert(names, message[1].Phase) end
		return table.concat(names, " ")
	end
	-- Runs in small circles at the player's real speed, making noise the honest way.
	local paths = setmetatable({}, { __mode = "k" })
	local function pace(world, players, seconds)
		-- Goes on where the last call stopped, unless the player was moved in between.
		for _, player in players do
			local path, here = paths[player], world:position(player)
			if not path or (path.at - here).Magnitude > 1 then
				paths[player] = { center = here - Vector3.new(6, 0, 0), angle = 0, at = here }
			end
		end
		for _ = 1, math.floor(seconds * 10) do
			for _, player in players do
				local path = paths[player]
				path.angle += player.Character.Humanoid.WalkSpeed * 0.1 / 6
				path.at = path.center + Vector3.new(math.cos(path.angle) * 6, 0, math.sin(path.angle) * 6)
				world:teleport(player, path.at)
			end
			world:step(0.1, 1 / 20)
		end
	end
	local function fill(world, player, count, name)
		local index
		for at, food in world.Food.List do if food.Id == name then index = at end end
		world:asServer(function()
			for _ = 1, count do table.insert(actor(world, player).Carry, { Food = index, Spot = 1 }) end
			world.Broadcast.carry(actor(world, player))
		end)
	end
	-- Makes someone interesting to the giant without waiting for them to run around.
	local function loud(world, player, amount)
		world:asServer(function() world.NoiseService.bang(actor(world, player), world:position(player), amount or 30) end)
	end

	test("what a move really sounds like is decided by speed, not by what the player claims", function()
		local world = server()
		local Noise, move = world.Noise, world.Game.Movement
		for _, heavy in { false, true } do
			local slow = if heavy then move.HeavySpeedMultiplier else 1
			for _, mode in { "Sneak", "Walk", "Sprint" } do
				expect.equal(Noise.trueMode(mode, 0, heavy), nil)
				expect.equal(Noise.trueMode(mode, 1, heavy), nil)
				-- Honest movement, with positions arriving up to 20% off.
				for _, jitter in { 0.8, 1, 1.2 } do expect.equal(Noise.trueMode(mode, move[mode].Speed * slow * jitter, heavy), mode) end
			end
			expect.equal(Noise.trueMode("Sneak", 16 * slow, heavy), "Walk")
			expect.equal(Noise.trueMode("Sneak", 26 * slow, heavy), "Sprint")
			expect.equal(Noise.trueMode("Walk", 26 * slow, heavy), "Sprint")
			expect.equal(Noise.trueMode("Sneak", 5000, heavy), "Sprint")
		end
		expect.equal(Noise.trueMode("Sneak", 0 / 0, false), nil)
	end)

	test("six people sneaking with heavy food for five minutes never make a sound", function()
		local world = server()
		local players = {}
		for index = 1, 6 do
			players[index] = join(world)
			give(world, players[index], { Growth = 2600 })
			fill(world, players[index], 1, "Burger")
			setMode(world, players[index], "Sneak")
			stand(world, players[index], Vector3.new(index * 14 - 50, 0, 60))
		end
		local loudest = 0
		for _ = 1, 30 do
			pace(world, players, 10)
			loudest = math.max(loudest, world.Giant.level())
		end
		expect.equal(loudest, 0)
		expect.equal(phases(world, players[1]), "", "his mood never changed")
		world:assertClean()
	end)

	test("standing still is silent, and nothing outside the house counts", function()
		local world = server()
		local player = join(world)
		setMode(world, player, "Sprint")
		stand(world, player, Vector3.new(0, 0, 60))
		world:step(20)
		expect.equal(world.Giant.level(), 0)
		stand(world, player, Vector3.new(0, 0, 160))
		pace(world, { player }, 40)
		expect.equal(world.Giant.level(), 0)
		stand(world, player, Vector3.new(0, 0, 60))
		pace(world, { player }, 10)
		expect.truthy(world.Giant.level() > 15)
		world:assertClean()
	end)

	test("a cheater who says they are sneaking while running is just as loud, and gets picked", function()
		local levels = {}
		for index, claim in { "Sprint", "Sneak" } do
			local world = server()
			local player = join(world)
			stand(world, player, Vector3.new(0, 0, 60))
			setMode(world, player, claim)
			world:step(0.2)
			world.instances.asHarness(function() player.Character.Humanoid.WalkSpeed = 26 end)
			pace(world, { player }, 12)
			levels[index] = world.Giant.level()
			if claim == "Sneak" then
				local picked = world:asServer(world.NoiseService.pickLoudest)
				expect.equal(picked and picked.Player, player)
			end
		end
		expect.truthy(levels[1] > 20)
		expect.near(levels[2], levels[1], 3)
	end)

	test("soft shoes and heavy food change the noise", function()
		local function measure(shoes, food)
			local world = server()
			local player = join(world)
			world.PlayerData.get(player).Upgrades.SoftShoes = shoes
			if food then fill(world, player, 1, food) end
			stand(world, player, Vector3.new(0, 0, 60))
			setMode(world, player, "Sprint")
			world:step(0.1)
			pace(world, { player }, 8)
			return world.Giant.level() + 8 * world.Game.Noise.DecayPerSecond
		end
		local plain = measure(0)
		expect.near(measure(5) / plain, 0.5, 0.06)
		expect.near(measure(0, "Burger") / plain, 2, 0.15)
	end)

	test("dropping food is loud inside, silent outside, and spamming it does not work", function()
		local world = server()
		local player = join(world)
		give(world, player, { Growth = 160, CarrySlots = 5 })
		fill(world, player, 5, "Cookie")
		world:fire(player, world.Remotes.get("Drop"))
		world:step(1)
		expect.equal(world.Giant.level(), 0, "outside")
		stand(world, player, Vector3.new(0, 0, 60))
		for _ = 1, 4 do
			world:fire(player, world.Remotes.get("Drop"))
			world:step(0.2)
		end
		world:step(0.4)
		expect.equal(#actor(world, player).Carry, 0)
		expect.near(world.Giant.level(), world.Game.Noise.DropFood, 6, "only the first counts")
		local highest = 0
		for _ = 1, 100 do
			fill(world, player, 1, "Cookie")
			world:fire(player, world.Remotes.get("Drop"))
			world:step(0.6)
			highest = math.max(highest, world.Giant.level())
		end
		expect.truthy(highest < world.Game.Noise.StirAt, `spamming drops reached {highest}`)
		world:assertClean()
	end)

	test("sprinting makes him stir, then wake, then sleep deeply before he can be bothered again", function()
		local world = server({ lag = 0.1 })
		local player, rules = join(world, { runClient = true }), world.Game
		stand(world, player, Vector3.new(0, 0, 60))
		setMode(world, player, "Sprint")
		local wokeAt, stirAt
		for _ = 1, 600 do
			pace(world, { player }, 0.2)
			if not stirAt and world.Giant.phase() == "Stirring" then stirAt = world.scheduler.now end
			if world.Giant.phase() == "Awake" then wokeAt = world.scheduler.now break end
		end
		expect.truthy(stirAt and wokeAt and wokeAt - stirAt > 5, "there must be time to react to the stirring")
		world:step(0.2)
		local State = mod(world, player, "State")
		expect.equal(State.giant.Phase, "Awake")
		expect.near(State.giant.Ends - world:service("Workspace"):GetServerTimeNow(), rules.Giant.AwakeSeconds, 0.5)
		local slept
		for _ = 1, 100 do
			-- Keep moving out of the way so somebody stays in the house.
			stand(world, player, Vector3.new(if world.scheduler.now % 2 < 1 then -40 else 40, 0, 60))
			if world.Giant.phase() == "Asleep" then slept = world.scheduler.now break end
		end
		expect.near(slept - wokeAt, rules.Giant.AwakeSeconds, 1)
		world:step(0.2)
		pace(world, { player }, rules.Giant.GraceSeconds - 3)
		expect.equal(world.Giant.level(), 0, "deep sleep ignores everything")
		pace(world, { player }, 12)
		expect.truthy(world.Giant.level() > 10)
		expect.equal(phases(world, player):gsub("Asleep Asleep", "Asleep"), "Asleep Stirring Awake Asleep")
		world:assertClean()
	end)

	test("keeping quiet together calms him down quickly", function()
		local world = server()
		local player = join(world)
		stand(world, player, Vector3.new(0, 0, 60))
		setMode(world, player, "Sprint")
		while world.Giant.phase() ~= "Stirring" do pace(world, { player }, 0.5) end
		setMode(world, player, "Sneak")
		pace(world, { player }, 9)
		expect.equal(world.Giant.phase(), "Asleep")
	end)

	test("standing still in the circle costs only the food you carry, for every kind of body", function()
		for _, body in BODIES do
			local world = server({ lag = 0.1 })
			local player = join(world, { rig = body[1], scale = body[2] })
			give(world, player, { Growth = 420, Coins = 777, CarrySlots = 2 })
			fill(world, player, 3, "Cookie")
			stand(world, player, Vector3.new(0, 0, 60))
			world:step(5)
			local coins = world.PlayerData.get(player).Coins
			wake(world)
			loud(world, player)
			world:step(8)
			expect.equal(#world.caught, 1, `{body[1]} x{body[2]}`)
			expect.equal(#world.caught[1].foods, 3)
			expect.equal(#actor(world, player).Carry, 0)
			local home = world:position(player) - pen(world, player).Spawn
			expect.truthy(Vector3.new(home.X, 0, home.Z).Magnitude < 3, "sent home")
			expect.equal(player.Character.Humanoid.Health, 100, "never hurt")
			local data = world.PlayerData.get(player)
			expect.equal(data.Blob.Growth, 420)
			expect.truthy(data.Coins >= coins)
			expect.equal(#world:received(player, "Caught"), 1)
			world:assertClean()
		end
	end)

	-- A real person: sees the circle late, needs half a second, then goes the best way out.
	local function escapes(world, player, position, options)
		local lag, reaction = options.lag, options.reaction
		stand(world, player, position)
		world:asServer(function() world.Giant.lullaby(0) end)
		world:step(world.Game.Giant.SafeOnEntrySeconds + 0.3)
		local before, caughtBefore = #world:received(player, "Slam"), #world.caught
		wake(world)
		world:step(world.Game.Giant.WakeUpSeconds - 0.3)
		loud(world, player, 30)
		for _ = 1, 40 do
			if #world:received(player, "Slam") > before then break end
			world:step(0.05)
		end
		expect.equal(#world:received(player, "Slam"), before + 1, `no slam at {position}`)
		local circle = lastSlam(world, player)[1]
		world:step(lag * 2 + reaction)
		-- Try all directions like someone looking at the screen would, and take one that is open.
		local here, best, bestDistance = world:position(player), nil, 0
		for angle = 0, 330, 30 do
			local way = Vector3.new(math.cos(math.rad(angle)), 0, math.sin(math.rad(angle)))
			local reached = world.Layout.walkFrom(here, way * 16)
			local offset = circle:PointToObjectSpace(reached.Position)
			local distance = math.sqrt(offset.X ^ 2 + offset.Z ^ 2)
			if distance > bestDistance then best, bestDistance = way, distance end
		end
		local speed, traveled = options.speed, 0
		for _ = 1, 26 do
			traveled += speed * 0.05
			local ground = world.Layout.walkFrom(here, best * traveled)
			world:teleport(player, ground.Position + Vector3.new(0, 3, 0))
			world:step(0.05)
		end
		world:step(0.5)
		return #world.caught == caughtBefore, bestDistance
	end

	test("every slam can be dodged by walking, on every floor, even with lag and slow reactions", function()
		local world = server()
		local player = join(world)
		give(world, player, { Growth = 2600 })
		local places = {}
		for index, spot in world.Layout.Spots do if index % 3 == 0 then table.insert(places, spot.Position) end end
		for _, route in world.Layout.Routes do for _, point in route do table.insert(places, point) end end
		table.insert(places, Vector3.new(118, 28, 0)) -- halfway up the ramp
		table.insert(places, Vector3.new(20, 60, -43)) -- the bridge
		table.insert(places, Vector3.new(-128, 0, 98)) -- a corner
		table.insert(places, Vector3.new(128, 0, 98))
		for _, position in places do
			local inside = world.Layout.isInside(position)
			if inside then
				expect.truthy(escapes(world, player, position, { lag = 0.1, reaction = 0.55, speed = 16 }), `caught while walking away from {position}`)
			end
		end
		world:assertClean()
	end)

	test("heavy food and small or huge bodies can still walk out in time", function()
		for _, body in BODIES do
			local world = server()
			local player = join(world, { rig = body[1], scale = body[2] })
			for _, position in { Vector3.new(0, 0, 60), Vector3.new(58, 56, -66), Vector3.new(-8, 64, 12) } do
				expect.truthy(escapes(world, player, position, { lag = 0.12, reaction = 0.5, speed = 12 }), `{body[1]} x{body[2]} at {position}`)
			end
			-- And someone who barely reacts is caught, so the test above means something.
			expect.falsy(escapes(world, player, Vector3.new(0, 0, 60), { lag = 0.1, reaction = 2.3, speed = 12 }))
			world:assertClean()
		end
	end)

	test("he aims where runners are heading, and stopping is enough", function()
		local caught = { run = 0, stop = 0 }
		for _, plan in { "run", "stop" } do
			for try = 1, 12 do
				local world = server()
				local player = join(world)
				setMode(world, player, "Walk")
				stand(world, player, Vector3.new(-60, 0, 70))
				world:step(4.2)
				wake(world)
				world:step(world.Game.Giant.WakeUpSeconds - 1 + try * 0.02)
				loud(world, player)
				local x, slamAt = -60, nil
				for _ = 1, 90 do
					local slam = lastSlam(world, player)
					if slam and not slamAt then slamAt = world.scheduler.now end
					local reacting = slamAt and world.scheduler.now - slamAt > 0.7
					if not (plan == "stop" and reacting) then x += 16 * 0.05 end
					world:teleport(player, Vector3.new(x, 3, 70))
					world:step(0.05)
					if slamAt and world.scheduler.now - slamAt > 2.8 then break end
				end
				caught[plan] += math.min(1, #world.caught)
			end
		end
		expect.truthy(caught.run >= 9, `running on without looking should not work, but only {caught.run} of 12 were caught`)
		expect.equal(caught.stop, 0)
	end)

	test("a slam reaches exactly what the circle shows, on that floor only", function()
		local world = server()
		local Slam = world:asServer(function() return world:requireModule(world.shared.Logic.Slam) end)
		local rules = world.Game.Giant
		expect.truthy(rules.HitRadius < rules.SlamRadius, "the edge of the circle must forgive")
		expect.truthy(rules.WarningSeconds < rules.SlamEvery, "one slam at a time")
		local floor, counter = CFrame.new(0, 0, 0), CFrame.new(0, 56, -70)
		expect.truthy(Slam.reaches(floor, Vector3.new(0, 3, 0), 10))
		expect.truthy(Slam.reaches(floor, Vector3.new(9.9, 3, 0), 10))
		expect.falsy(Slam.reaches(floor, Vector3.new(10.1, 3, 0), 10))
		expect.falsy(Slam.reaches(floor, Vector3.new(8, 3, 8), 10))
		-- The highest jump of the tallest avatar still counts as being there.
		expect.truthy(Slam.reaches(floor, Vector3.new(0, 6 + 7.2, 0), 10))
		expect.falsy(Slam.reaches(floor, Vector3.new(0, 67, 0), 10), "on the table above")
		expect.falsy(Slam.reaches(counter, Vector3.new(0, 3, -60), 100), "on the floor below")
		expect.falsy(Slam.reaches(CFrame.new(0, 0, 98), Vector3.new(0, 3, 103), 10), "outside the door")
		local cup = world.Layout.Hideouts[1].Position
		expect.falsy(Slam.reaches(CFrame.new(cup), cup + Vector3.new(0, 3, 0), 10), "under a cup")
	end)

	test("jumping out just as the hand lands counts as escaping", function()
		local world = server()
		local player = join(world)
		stand(world, player, Vector3.new(0, 0, 60))
		world:step(5)
		wake(world)
		loud(world, player)
		local landed = false
		world:asServer(function() world.Giant.slammed:connect(function() landed = true end) end)
		for _ = 1, 300 do
			world:step(0.02)
			if landed then break end
		end
		expect.truthy(landed)
		stand(world, player, Vector3.new(11.5, 0, 60))
		world:step(1)
		expect.equal(#world.caught, 0)
	end)

	test("he forgets old noise, and does not waste slams on people in hiding", function()
		local world = server()
		local player = join(world)
		stand(world, player, Vector3.new(0, 0, 60))
		world:step(4.5)
		loud(world, player, 30)
		world:step(25)
		wake(world)
		world:step(12)
		expect.equal(#world:received(player, "Slam"), 0, "that noise was half a minute ago")
		world:step(3)
		stand(world, player, world.Layout.Hideouts[1].Position)
		world:step(25)
		wake(world)
		loud(world, player, 60)
		world:step(6)
		expect.equal(#world:received(player, "Slam"), 0, "hidden")
	end)

	test("hiding spots are safe, and other floors and people outside are too", function()
		local world = server()
		local target, hidden, above, outside, near = join(world), join(world), join(world), join(world), join(world)
		give(world, above, { Growth = 2600 })
		local cup = world.Layout.Hideouts[2].Position
		stand(world, hidden, cup)
		stand(world, target, cup + Vector3.new(7.5, 0, 0))
		stand(world, near, cup + Vector3.new(7.5, 0, 6))
		stand(world, above, Vector3.new(38, 64, 22)) -- on the table, right above
		stand(world, outside, Vector3.new(0, 0, 103))
		world:step(5)
		wake(world)
		for _, player in { target, hidden, above, outside } do loud(world, player, if player == target then 60 else 20) end
		world:step(5.5)
		local who = {}
		for _, entry in world.caught do who[entry.who.Player] = true end
		expect.truthy(who[target], "the loud one")
		expect.truthy(who[near], "someone else who stayed in the circle")
		expect.falsy(who[hidden], "under the cup")
		expect.falsy(who[above], "one floor up")
		expect.falsy(who[outside], "in the yard")
		world:step(14)
		expect.falsy(#world.caught > 0 and table.find(world.caught, hidden))
		for _, entry in world.caught do expect.truthy(entry.who.Player ~= hidden and entry.who.Player ~= outside) end
		world:assertClean()
	end)

	test("he leaves new arrivals alone, moves between loud players, and ignores the quiet", function()
		local world = server()
		local a, b, quiet = join(world), join(world), join(world)
		stand(world, a, Vector3.new(-60, 0, 60))
		stand(world, b, Vector3.new(60, 0, 60))
		stand(world, quiet, Vector3.new(0, 0, 10))
		world:step(5)
		wake(world)
		loud(world, a, 40)
		loud(world, b, 30)
		local aimedAt = {}
		local x = { [a] = -60, [b] = 60 }
		for _ = 1, 130 do
			-- Both keep dodging back and forth, making noise.
			for player, center in x do
				local swing = math.sin(world.scheduler.now * 1.4) * 22
				world:teleport(player, Vector3.new(center + swing, 3, 60))
			end
			world:step(0.1, 1 / 20)
		end
		for _, message in world:received(quiet, "Slam") do
			local position = message[1].Position
			table.insert(aimedAt, if position.X < 0 then "a" else "b")
			expect.truthy((position - Vector3.new(0, 0, 10)).Magnitude > 20, "the quiet one was targeted")
		end
		expect.truthy(#aimedAt >= 4, `only {#aimedAt} slams in one waking`)
		expect.truthy(table.find(aimedAt, "a") and table.find(aimedAt, "b"), table.concat(aimedAt, " "))

		local fresh = server()
		local newcomer = join(fresh)
		stand(fresh, newcomer, Vector3.new(0, 0, 160))
		local other = join(fresh)
		stand(fresh, other, Vector3.new(80, 0, 60))
		fresh:step(5)
		wake(fresh)
		fresh:step(1.5)
		stand(fresh, newcomer, Vector3.new(0, 0, 60))
		loud(fresh, newcomer, 90)
		fresh:step(3)
		expect.equal(#fresh:received(newcomer, "Slam"), 0, "just walked in")
		fresh:step(3)
		expect.truthy(#fresh:received(newcomer, "Slam") >= 1)
	end)

	test("leaving, dying or a lullaby in the middle of a slam breaks nothing", function()
		for _, twist in { "leave", "die", "lullaby", "leaveWhileCaught", "respawnWhileCaught", "loseCharacter" } do
			local world = server()
			local player, friend = join(world), join(world, { runClient = true })
			fill(world, player, 1, "Cookie")
			stand(world, player, Vector3.new(0, 0, 60))
			stand(world, friend, Vector3.new(80, 0, 60))
			world:step(5)
			wake(world)
			loud(world, player)
			world:step(world.Game.Giant.WakeUpSeconds + 1)
			expect.truthy(lastSlam(world, friend), twist)
			local rest = world.Game.Giant.WarningSeconds + world.Game.Giant.LagGraceSeconds - 1
			if twist == "leave" then world:leave(player)
			elseif twist == "die" then world:kill(player)
			elseif twist == "lullaby" then
				world:asServer(function() world.Giant.lullaby(60, "Sam") end)
				world:step(0.1)
				expect.equal(mod(world, friend, "Views/GiantView").slamCount(), 0, "the circle goes away")
			elseif twist == "loseCharacter" then
				world.instances.asHarness(function()
					world.instances.data[player].props.Character:Destroy()
					world.instances.data[player].props.Character = nil
				end)
			else
				world:step(rest + 0.1)
				expect.equal(#world.caught, 1)
				if twist == "leaveWhileCaught" then world:leave(player) else world:spawnCharacter(player) end
			end
			world:step(12)
			if twist == "die" or twist == "lullaby" or twist == "leave" then expect.equal(#world.caught, 0, twist) end
			if twist == "lullaby" then expect.equal(#actor(world, player).Carry, 1) end
			world:step(20)
			world:assertClean()
		end
	end)

	test("he gives up early when the house is empty", function()
		local world = server()
		local player = join(world)
		stand(world, player, Vector3.new(0, 0, 60))
		world:step(1)
		wake(world)
		world:step(1)
		stand(world, player, Vector3.new(0, 0, 160))
		world:step(world.Game.Giant.EmptyHouseSeconds + 1)
		expect.equal(world.Giant.phase(), "Asleep")
	end)

	test("shop hooks: lullaby and wake follow clear rules and say who did it", function()
		local world = server()
		local player = join(world, { runClient = true })
		stand(world, player, Vector3.new(0, 0, 60))
		local function call(name, ...) local args = { ... } return world:asServer(function() return world.Giant[name](table.unpack(args)) end) end
		expect.truthy(call("canWake"))
		expect.truthy(call("wake", "Kim"))
		world:step(0.2)
		expect.equal(hud(player, "Pop").Words.Text, "Kim woke the giant!")
		expect.falsy(call("canWake"))
		expect.falsy(call("wake", "Lee"), "already awake")
		call("lullaby", 60, "Lee")
		world:step(0.2)
		expect.equal(hud(player, "Pop").Words.Text, "Lee sang a lullaby. Zzz...")
		expect.falsy(call("wake", "Kim"), "not during a lullaby")
		call("lullaby", 5)
		setMode(world, player, "Sprint")
		pace(world, { player }, 50)
		expect.equal(world.Giant.level(), 0, "a short nap must not cut a long one short")
		pace(world, { player }, 15)
		expect.truthy(world.Giant.level() > 5)
		expect.truthy(call("canWake"))
		world:assertClean()
	end)

	test("late joiners know his mood at once", function()
		local world = server()
		local first = join(world)
		stand(world, first, Vector3.new(0, 0, 60))
		wake(world)
		world:step(1)
		local late = join(world, { runClient = true })
		expect.equal(mod(world, late, "State").giant.Phase, "Awake")
		expect.equal(mod(world, late, "State").noise, 100)
		expect.equal(hud(late, "Noise").Words.Text, "The giant is awake! Wait here")
	end)

	test("the meter says what is going on in words", function()
		local world = server()
		local player = join(world, { runClient = true, screen = "SmallPhone" })
		world:step(0.3)
		expect.falsy(world:isShown(hud(player, "Noise")), "hidden outside")
		stand(world, player, Vector3.new(0, 0, 60))
		expect.equal(hud(player, "Noise").Words.Text, "Zzz... he's asleep")
		setMode(world, player, "Sprint")
		while world.Giant.phase() ~= "Stirring" do pace(world, { player }, 0.5) end
		world:step(0.2)
		expect.equal(hud(player, "Noise").Words.Text, "He's stirring... SNEAK!")
		wake(world)
		world:step(0.2)
		expect.truthy(hud(player, "Noise").Words.Text:find("^HE'S AWAKE! Dodge his hand! 1%d$"))
		stand(world, player, Vector3.new(0, 0, 160))
		world:step(4)
		expect.falsy(world:isShown(hud(player, "Noise")))
		stand(world, player, Vector3.new(0, 0, 60))
		expect.truthy(hud(player, "Noise").Words.Text:find("^Deep sleep"))
		world:assertClean()
	end)

	test("the circle, the hand and the warning words tell the truth", function()
		for _, lag in { 0, 0.15 } do
			local world = server({ lag = lag })
			local player, watcher = join(world, { runClient = true, screen = "Phone" }), join(world, { runClient = true })
			local GiantView = mod(world, player, "Views/GiantView")
			stand(world, player, Vector3.new(0, 0, 60))
			stand(world, watcher, Vector3.new(80, 0, 60))
			world:step(5)
			local landedAt, circleAt
			as(world, player, function() GiantView.landed:connect(function(circle) landedAt, circleAt = world.scheduler.now, circle end) end)
			local serverHit
			world:asServer(function() world.Giant.slammed:connect(function() serverHit = serverHit or world.scheduler.now end) end)
			wake(world)
			loud(world, player)
			world:step(world.Game.Giant.WakeUpSeconds + 1.2)
			expect.truthy(world:isShown(hud(player, "Move")))
			expect.equal(hud(player, "Move").Words.Text, "MOVE!")
			expect.truthy(world:isShown(player.PlayerGui.Cover.Edge))
			expect.falsy(world:isShown(hud(watcher, "Move")))
			local visuals = Play.visuals(world, player)
			local warning = visuals:FindFirstChild("Warning")
			expect.truthy(warning, "the circle is drawn")
			expect.near(warning.Ring.Size.X, world.Game.Giant.SlamRadius * 2, 0.5, "the ring is the real size")
			local small = warning.Fill.Size.X
			world:step(0.5)
			expect.truthy(warning.Fill.Size.X > small * 1.2, "it fills up")
			world:step(1)
			expect.near(landedAt, serverHit, 0.06, "the hand lands on screen when the server says so")
			expect.truthy((circleAt.Position - Vector3.new(0, 0, 60)).Magnitude < 1)
			expect.truthy(visuals:FindFirstChild("Hand"))
			expect.falsy(visuals:FindFirstChild("Warning"))
			world:step(0.6)
			expect.truthy(player.PlayerGui.Cover.Dark.Visible, "the caught player's screen goes dark")
			expect.falsy(watcher.PlayerGui.Cover.Dark.Visible)
			world:step(2)
			expect.falsy(player.PlayerGui.Cover.Dark.Visible, "and comes back")
			expect.falsy(world:isShown(hud(player, "Move")))
			world:step(14)
			expect.equal(GiantView.slamCount(), 0)
			expect.falsy(visuals:FindFirstChild("Hand"))
			world:assertClean()
		end
	end)

	test("running into a circle says STOP, hiding says nothing", function()
		local world = server()
		local player = join(world, { runClient = true })
		stand(world, player, Vector3.new(-60, 0, 70))
		world:step(5)
		local hitAt = world:service("Workspace"):GetServerTimeNow() + 2.2
		world:asServer(function() world.Broadcast.slam(CFrame.new(-24, 0, 70), hitAt) end)
		local x, words = -60, {}
		for _ = 1, 40 do
			x += 16 * 0.05
			world:teleport(player, Vector3.new(x, 3, 70))
			world:step(0.05)
			if world:isShown(hud(player, "Move")) then words[hud(player, "Move").Words.Text] = true end
		end
		expect.truthy(words["STOP!"])
		world:step(3)
		local cup = world.Layout.Hideouts[1].Position
		stand(world, player, cup)
		world:asServer(function() world.Broadcast.slam(CFrame.new(cup), world:service("Workspace"):GetServerTimeNow() + 2.2) end)
		world:step(1)
		expect.falsy(world:isShown(hud(player, "Move")))
	end)

	test("hiding spots are clear of food, furniture and usual paths", function()
		local world = server()
		local Layout = world.Layout
		for index, spot in Layout.Hideouts do
			expect.near(Layout.groundUnder(spot.Position + Vector3.new(0, 1, 0)).Position.Y, spot.Position.Y, 0.01)
			for at, food in Layout.Spots do
				local away = food.Position - spot.Position
				expect.truthy(math.abs(away.Y) > 10 or Vector3.new(away.X, 0, away.Z).Magnitude > spot.Radius + 4, `hideout {index} covers food spot {at}`)
			end
			for _, solid in Layout.Solids do
				local overlap = spot.Position.X + spot.Radius > solid.Min.X and spot.Position.X - spot.Radius < solid.Max.X
					and spot.Position.Z + spot.Radius > solid.Min.Z and spot.Position.Z - spot.Radius < solid.Max.Z
					and spot.Position.Y + 1 < solid.Max.Y and spot.Position.Y + spot.Height > solid.Min.Y
				expect.falsy(overlap, `hideout {index} is inside {solid.Name}`)
			end
			for name, route in Layout.Routes do
				for step = 2, #route do
					for share = 0, 1, 0.05 do
						local point = route[step - 1]:Lerp(route[step], share)
						expect.falsy(Layout.isHidden(point), `hideout {index} blocks the way to the {name}`)
					end
				end
			end
			-- The way in is open.
			local out = Layout.walkFrom(spot.Position + spot.Open * (spot.Radius + 1), spot.Open * 8)
			expect.truthy((out.Position - spot.Position).Magnitude > spot.Radius + 7, `hideout {index} opens into something`)
		end
	end)

	test("the ground is found on every floor, and walking ahead stops at walls and edges", function()
		local world = server()
		local Layout = world.Layout
		for _, spot in Layout.Spots do
			expect.near(Layout.groundUnder(spot.Position + Vector3.new(0, 3, 0)).Position.Y, spot.Position.Y, 0.01)
		end
		local ramp = Layout.groundUnder(Vector3.new(118, 31, 0))
		expect.near(ramp.Position.Y, 28, 0.1)
		expect.truthy(ramp.UpVector.Z > 0.3 and ramp.UpVector.Y > 0.85, "the circle lies flat on the ramp")
		expect.equal(Layout.groundUnder(Vector3.new(0, 50, 900)), nil)
		local edge = Layout.walkFrom(Vector3.new(0, 59, -70), Vector3.new(0, 0, 40)).Position
		expect.truthy(edge.Z <= -56 and edge.Y == 56, `went over the edge of the counter: {edge}`)
		local wall = Layout.walkFrom(Vector3.new(0, 3, 0), Vector3.new(0, 0, -90)).Position
		expect.truthy(wall.Z >= -56 and wall.Y == 0, `went through the counter: {wall}`)
		local up = Layout.walkFrom(Vector3.new(118, 3, 50), Vector3.new(0, 0, -100)).Position
		expect.truthy(up.Y > 40, `did not follow the ramp up: {up}`)
		expect.truthy(Layout.isCovered(Vector3.new(0, 0, 0)), "under the table")
		expect.falsy(Layout.isCovered(Vector3.new(0, 0, 60)))
		expect.falsy(Layout.isCovered(Vector3.new(0, 64, 0)))
	end)
end
