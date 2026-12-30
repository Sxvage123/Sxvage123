--!nonstrict
local roblox = require("@lune/roblox")
local World = require("../engine/world")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

return function(test, expect)
	local function server(options)
		local world = World.new(options):boot()
		local function load(at) return world:asServer(function() return world:requireModule(at) end) end
		world.Layout = load(world.shared.Config.LayoutConfig)
		world.Food = load(world.shared.Config.FoodConfig)
		world.Game = load(world.shared.Config.GameConfig)
		world.Remotes = load(world.shared.Remotes)
		world.PlayerData = load(world.server.Data)
		world.Actors = load(world.server.Services.Actors)
		world.FoodService = load(world.server.Services.FoodService)
		return world
	end
	local function send(world, player, name, ...) world:fire(player, world.Remotes.get(name), ...) end
	local function join(world, options)
		local player = world:join(options)
		world:step(1)
		send(world, player, "Hello")
		world:step(0.1)
		return player
	end
	local function data(world, player) return world.PlayerData.get(player) end
	local function actor(world, player) return world.Actors.get(player) end
	local function pen(world, player) return world.Layout.Pens[actor(world, player).Pen] end
	local function last(world, player, name)
		local list = world:received(player, name)
		return list[#list]
	end
	local function up(position) return position + Vector3.new(0, 3, 0) end
	-- Puts someone somewhere without it counting as cheating, for tests about something else.
	local function place(world, player, position)
		world:teleport(player, up(position))
		world.Actors.forgetTravel(actor(world, player))
	end
	local function nearestSpot(world, player, room)
		local best, bestDistance
		for index, spot in world.Layout.Spots do
			if spot.Room == room and world:asServer(function() return world.FoodService.foodAt(index) end) then
				local distance = (spot.Position - world:position(player)).Magnitude
				if not best or distance < bestDistance then best, bestDistance = index, distance end
			end
		end
		return best
	end
	local function grabNearest(world, player, room)
		local spot = nearestSpot(world, player, room)
		place(world, player, world.Layout.Spots[spot].Position)
		send(world, player, "Grab", spot)
		world:step(0.1)
		return spot
	end
	-- Walks in through the door, takes `count` foods, walks home and feeds, like a real player.
	local function realTrip(world, player, room, count)
		local home, route = up(pen(world, player).Spawn), world.Layout.Routes[room]
		for _, point in route do expect.truthy(world:walkTo(player, up(point)), `could not reach {room}`) end
		for _ = 1, count do
			local spot = nearestSpot(world, player, room)
			world:walkTo(player, up(world.Layout.Spots[spot].Position))
			send(world, player, "Grab", spot)
			world:step(0.2)
		end
		local held = #actor(world, player).Carry
		for index = #route, 1, -1 do world:walkTo(player, up(route[index])) end
		world:walkTo(player, home)
		send(world, player, "Feed")
		world:step(0.2)
		return held
	end

	test("a new player walks in, grabs food, walks home, feeds, grows and earns", function()
		for _, rig in { "R6", "R15" } do
			for _, scale in { 0.6, 1, 2 } do
				local world = server({ lag = 0.15 })
				local player = join(world, { rig = rig, scale = scale })
				expect.near((world:position(player) - pen(world, player).Spawn).Magnitude, 0, 12, "they start at their own pen")
				expect.equal(realTrip(world, player, "Floor", 1), 1)
				local mine = data(world, player)
				expect.truthy(mine.Blob.Growth >= 3)
				local me = last(world, player, "Me")[1]
				expect.equal(me.Growth, mine.Blob.Growth)
				expect.equal(me.Income, 2, "one bite must reach size 2")
				local fed = last(world, player, "Fed")
				expect.equal(fed[1], actor(world, player).Pen)
				expect.equal(#fed[2], 1)
				expect.equal(fed[3], 0)
				expect.equal(#world:received(player, "Refused"), 0, "an honest trip must never be refused")
				local before = mine.Coins
				world:step(60)
				expect.near(mine.Coins - before, 120, 3)
				world:assertClean()
			end
		end
	end)

	test("six players make real trips to every room for ten minutes without one refusal", function()
		local world = server({ lag = 0.1 })
		local rooms = { "Floor", "Counter", "Fridge", "Table", "Floor", "Counter" }
		local players = {}
		for index, room in rooms do
			local player = join(world, {})
			local mine = data(world, player)
			mine.Blob.Growth, mine.Upgrades.CarrySlots = 2500, index - 1
			players[index] = player
			world:asServer(function()
				world.task.spawn(function()
					-- The same walk as realTrip, but side by side with everyone else.
					local route, home = world.Layout.Routes[room], up(pen(world, player).Spawn)
					local function walk(target)
						while (target - world:position(player)).Magnitude > 1 do
							local here = world:position(player)
							local stride = player.Character.Humanoid.WalkSpeed / 10
							world:teleport(player, here + (target - here).Unit * math.min(stride, (target - here).Magnitude))
							world.task.wait(0.1)
						end
					end
					local trips = 0
					while world.scheduler.now < 560 do
						for _, point in route do walk(up(point)) end
						for _ = 1, index do
							local spot = nearestSpot(world, player, room)
							expect.truthy(spot, `{room} ran out of food`)
							walk(up(world.Layout.Spots[spot].Position))
							world:asContext(world.clients[player].context, function() world.Remotes.get("Grab"):FireServer(spot) end)
							world.task.wait(0.3)
						end
						-- Hop off the edge and run straight out.
						local down = world:position(player)
						world:teleport(player, Vector3.new(down.X, 3, down.Z))
						walk(up(route[1]))
						walk(home)
						world:asContext(world.clients[player].context, function() world.Remotes.get("Feed"):FireServer() end)
						world.task.wait(0.3)
						expect.equal(#actor(world, player).Carry, 0)
						trips += 1
					end
					player:SetAttribute("Trips", trips)
				end)
			end)
		end
		world:step(660, 0.1)
		world:assertClean()
		for index, player in players do
			expect.truthy((player:GetAttribute("Trips") or 0) >= 5, `player {index} only managed {player:GetAttribute("Trips")} trips`)
			for _, refusal in world:received(player, "Refused") do
				-- Someone was faster, or was faster every time and they came home with nothing.
				expect.truthy(refusal[2] == "Gone" or refusal[2] == "Empty", `an honest player was refused: {refusal[2]}`)
			end
		end
	end)

	test("two players grab the same food in the same moment: exactly one gets it", function()
		local world = server()
		local a, b = join(world), join(world)
		local spot = 1
		place(world, a, world.Layout.Spots[spot].Position)
		place(world, b, world.Layout.Spots[spot].Position)
		send(world, a, "Grab", spot)
		send(world, b, "Grab", spot)
		world:step(0.1)
		expect.equal(#actor(world, a).Carry + #actor(world, b).Carry, 1)
		expect.equal(last(world, b, "Refused")[2], "Gone")
		expect.equal(last(world, b, "Food")[2], 0, "everyone sees the spot go empty")
	end)

	test("eaten food comes back after 8 to 15 seconds, and only once", function()
		local world = server()
		local player = join(world)
		data(world, player).Upgrades.CarrySlots = 5
		for _ = 1, 6 do grabNearest(world, player, "Floor") end
		local taken, back = {}, {}
		local started = world.scheduler.now
		for index, item in actor(world, player).Carry do taken[index] = item.Spot end
		expect.equal(#taken, 6)
		while world.scheduler.now - started < 20 do
			world:step(0.25)
			for _, spot in taken do
				if not back[spot] and world:asServer(function() return world.FoodService.foodAt(spot) end) then
					back[spot] = world.scheduler.now - started
					expect.truthy(back[spot] >= 7 and back[spot] <= 15.5, `came back after {back[spot]}s`)
				end
			end
		end
		local count = 0
		for _ in back do count += 1 end
		expect.equal(count, 6)
	end)

	test("each room serves its own foods, in the right proportions", function()
		local gold, onTable = 0, 0
		for _ = 1, 60 do
			local world = server()
			for index, spot in world.Layout.Spots do
				local food = world:asServer(function() return world.FoodService.foodAt(index) end)
				expect.equal(food.Room, spot.Room)
				if spot.Room == "Table" then
					onTable += 1
					if food.Id == "GoldenEgg" then gold += 1 end
				end
			end
		end
		expect.near(gold / onTable, 0.05, 0.03, "golden eggs are the rare one in twenty")
	end)

	test("leaving while carrying: the pen is freed, others are told, the food returns", function()
		local world = server()
		local leaver, watcher = join(world), join(world)
		local spot = grabNearest(world, leaver, "Floor")
		local penIndex = actor(world, leaver).Pen
		expect.equal(last(world, watcher, "Carry")[1], penIndex)
		expect.equal(#last(world, watcher, "Carry")[2], 1)
		world:leave(leaver)
		world:step(20)
		expect.equal(last(world, watcher, "Pen")[1], penIndex)
		expect.equal(last(world, watcher, "Pen")[2], nil)
		expect.truthy(world:asServer(function() return world.FoodService.foodAt(spot) end))
		world:assertClean()
	end)

	test("dying or resetting while carrying: empty hands, home pen, normal speed", function()
		local world = server()
		local player = join(world)
		data(world, player).Blob.Growth = 2500
		repeat
			grabNearest(world, player, "Table")
			local item = actor(world, player).Carry[1]
			local heavy = world.Food.List[item.Food].Heavy
			if not heavy then send(world, player, "Drop") world:step(1) end
		until heavy
		send(world, player, "SetMode", "Sprint")
		world:step(0.1)
		expect.near(player.Character.Humanoid.WalkSpeed, 26 * 0.75)
		local spot = nearestSpot(world, player, "Table")
		place(world, player, world.Layout.Spots[spot].Position)
		world:kill(player)
		world:step(0.1)
		expect.equal(#actor(world, player).Carry, 0)
		expect.equal(#last(world, player, "Carry")[2], 0)
		send(world, player, "Grab", spot)
		world:step(0.1)
		expect.equal(#actor(world, player).Carry, 0, "the dead cannot steal")
		world:step(8)
		expect.near((world:position(player) - pen(world, player).Spawn).Magnitude, 0, 12)
		expect.equal(player.Character.Humanoid.WalkSpeed, 26, "still sprinting, no longer slowed")
		-- A reset swaps the avatar without Died ever firing.
		grabNearest(world, player, "Floor")
		expect.equal(#actor(world, player).Carry, 1)
		world:spawnCharacter(player)
		world:step(1)
		expect.equal(#actor(world, player).Carry, 0)
		world:assertClean()
	end)

	test("if Roblox spawns someone in the wrong place, they are taken home", function()
		for _, rig in { "R6", "R15" } do
			for _, scale in { 0.6, 1, 2.5 } do
				local world = server()
				local player = join(world, { rig = rig, scale = scale, ignoreRespawnLocation = true })
				world:step(1)
				local here = world:position(player)
				expect.near((Vector3.new(here.X, 0, here.Z) - pen(world, player).Spawn).Magnitude, 0, 1)
				expect.truthy(here.Y >= 3 * scale, `{rig} at {scale}x would be stuck in the ground`)
				expect.truthy(here.Y <= 3 * scale + 3, "and they should not fall from the sky")
			end
		end
	end)

	test("six players get six pens; a freed pen is reused; a seventh is turned away kindly", function()
		local world = server()
		local players, seen = {}, {}
		for index = 1, 6 do
			players[index] = join(world)
			local mine = actor(world, players[index]).Pen
			expect.falsy(seen[mine], "two players share a pen")
			seen[mine] = true
		end
		local extra = world:join()
		world:step(1)
		expect.truthy(world.kicked[extra]:find("full"))
		local freed = actor(world, players[3]).Pen
		data(world, players[3]).Blob.Growth = 500
		world:leave(players[3])
		local newcomer = join(world)
		expect.equal(actor(world, newcomer).Pen, freed)
		expect.equal(last(world, players[1], "Pen")[2].Growth, 0, "the newcomer must not inherit the old blob")
		world:assertClean()
	end)

	test("someone who joins late sees everything that is going on", function()
		local world = server()
		local early = join(world)
		data(world, early).Blob.Growth = 160
		grabNearest(world, early, "Floor")
		local late = join(world)
		local text = last(world, late, "AllFood")[1]
		expect.equal(#text, #world.Layout.Spots)
		local empty = 0
		for index = 1, #text do
			local food = world:asServer(function() return world.FoodService.foodAt(index) end)
			expect.equal(text:byte(index), food and table.find(world.Food.List, food) or 0)
			if not food then empty += 1 end
		end
		expect.equal(empty, 1)
		local pens = {}
		for _, message in world:received(late, "Pen") do pens[message[1]] = message[2] end
		expect.equal(pens[actor(world, early).Pen].Growth, 160)
		expect.equal(pens[actor(world, early).Pen].UserId, early.UserId)
		expect.equal(last(world, late, "Carry")[1], actor(world, early).Pen)
	end)

	test("CHEAT: grabbing from far away, through the counter, or from a locked room", function()
		local world = server()
		local player = join(world)
		local here = world.Layout.Spots[1].Position
		local function try(position, spot)
			place(world, player, position)
			send(world, player, "Grab", spot)
			world:step(0.2)
			expect.equal(#actor(world, player).Carry, 0)
			return last(world, player, "Refused")[2]
		end
		expect.equal(try(here + Vector3.new(15, 0, 0), 1), "TooFar")
		expect.equal(try(here + Vector3.new(0, 30, 0), 1), "TooFar")
		local counter
		for index, spot in world.Layout.Spots do if spot.Room == "Counter" then counter = index break end end
		local above = world.Layout.Spots[counter].Position
		expect.equal(try(above, counter), "Locked")
		data(world, player).Blob.Growth = 15
		expect.equal(try(Vector3.new(above.X, 0, above.Z), counter), "TooFar", "from the floor, through the counter")
		place(world, player, above)
		send(world, player, "Grab", counter)
		world:step(0.1)
		expect.equal(#actor(world, player).Carry, 1)
	end)

	test("CHEAT: nonsense arguments do nothing at all", function()
		local world = server()
		local player = join(world)
		place(world, player, world.Layout.Spots[1].Position)
		local nonsense = { 0 / 0, math.huge, -1, 0, 1.5, 1e9, "1", "", true, {}, { 1 }, Vector3.new(1, 1, 1), player, string.rep("x", 5000) }
		for _, value in nonsense do
			for _, name in { "Grab", "SetMode", "Feed", "Hello" } do
				send(world, player, name, value)
				world:step(0.2)
			end
		end
		send(world, player, "Grab", nil)
		send(world, player, "SetMode", nil)
		world:step(1)
		expect.equal(#actor(world, player).Carry, 0)
		expect.equal(actor(world, player).Mode, "Walk")
		expect.equal(data(world, player).Blob.Growth, 0)
		world:assertClean()
	end)

	test("CHEAT: a broken position (NaN or infinite) is never near anything", function()
		local world = server()
		local player = join(world)
		for _, bad in { 0 / 0, math.huge, -math.huge } do
			world.instances.asHarness(function() player.Character.HumanoidRootPart.CFrame = CFrame.new(bad, bad, bad) end)
			send(world, player, "Grab", 1)
			send(world, player, "Feed")
			world:step(0.5)
			expect.equal(#actor(world, player).Carry, 0)
		end
	end)

	test("CHEAT: spam is cut off, and honest play still works afterwards", function()
		local world = server()
		local player = join(world)
		place(world, player, world.Layout.Spots[1].Position + Vector3.new(100, 0, 0))
		local before = #world:received(player, "Refused")
		for _ = 1, 1000 do send(world, player, "Grab", 1) end
		world:step(0.1)
		expect.truthy(#world:received(player, "Refused") - before <= 13)
		for _ = 1, 200 do send(world, player, "Hello") end
		world:step(1)
		expect.equal(#world:received(player, "AllFood"), 1, "Hello is answered once in a while, not on demand")
		world:step(2)
		grabNearest(world, player, "Floor")
		expect.equal(#actor(world, player).Carry, 1)
	end)

	test("CHEAT: carrying more than the slots allow", function()
		local world = server()
		local player = join(world)
		grabNearest(world, player, "Floor")
		grabNearest(world, player, "Floor")
		expect.equal(#actor(world, player).Carry, 1)
		expect.equal(last(world, player, "Refused")[2], "Full")
		data(world, player).Upgrades.CarrySlots = 1
		grabNearest(world, player, "Floor")
		expect.equal(#actor(world, player).Carry, 2)
	end)

	test("CHEAT: feeding empty-handed, twice, from far away, or at someone else's pen", function()
		local world = server()
		local player, other = join(world), join(world)
		send(world, player, "Feed")
		world:step(0.1)
		expect.equal(last(world, player, "Refused")[2], "Empty")
		grabNearest(world, player, "Floor")
		place(world, player, pen(world, other).Center)
		send(world, player, "Feed")
		world:step(0.1)
		expect.equal(last(world, player, "Refused")[2], "TooFar")
		expect.equal(data(world, player).Blob.Growth + data(world, other).Blob.Growth, 0)
		place(world, player, pen(world, player).Spawn)
		send(world, player, "Feed")
		send(world, player, "Feed")
		world:step(0.1)
		local growth = data(world, player).Blob.Growth
		expect.truthy(growth >= 3 and growth <= 5, `fed twice: {growth}`)
	end)

	test("CHEAT: teleporting between the food and the pen", function()
		local world = server()
		local player = join(world)
		grabNearest(world, player, "Floor")
		world:teleport(player, up(pen(world, player).Spawn))
		send(world, player, "Feed")
		world:step(0.1)
		expect.equal(last(world, player, "Refused")[2], "TooFast")
		expect.equal(data(world, player).Blob.Growth, 0)
		-- Not punished forever: once enough time has passed, it counts.
		world:step(6)
		send(world, player, "Feed")
		world:step(0.1)
		expect.truthy(data(world, player).Blob.Growth > 0)
	end)

	test("nothing can be taken before the save has loaded", function()
		local world = server({ dataStoreDelay = 3 })
		local player = world:join()
		world:step(0.5)
		world:teleport(player, up(world.Layout.Spots[1].Position))
		send(world, player, "Hello")
		send(world, player, "Grab", 1)
		world:step(0.2)
		expect.equal(#actor(world, player).Carry, 0)
		expect.equal(#world:received(player, "Me"), 0)
		world:step(4)
		expect.equal(#world:received(player, "Me"), 1, "their numbers arrive by themselves once loaded")
		send(world, player, "Grab", 1)
		world:step(0.2)
		expect.equal(#actor(world, player).Carry, 1)
	end)

	test("a practice blob is fully playable when saving is down", function()
		local world = server()
		world.dataStoreFailure = function() return true end
		local player = join(world)
		world:step(30)
		expect.equal(player:GetAttribute("SaveStatus"), "Practice")
		expect.equal(realTrip(world, player, "Floor", 1), 1)
		expect.truthy(data(world, player).Blob.Growth >= 3)
		world:assertClean()
	end)

	test("sneak, walk and sprint set only the speed; heavy food slows you down", function()
		local world = server()
		local player = join(world)
		local humanoid = player.Character.Humanoid
		for mode, speed in { Sneak = 8, Sprint = 26, Walk = 16 } do
			send(world, player, "SetMode", mode)
			world:step(0.1)
			expect.equal(humanoid.WalkSpeed, speed)
		end
		send(world, player, "SetMode", "Fly")
		world:step(0.1)
		expect.equal(humanoid.WalkSpeed, 16)
	end)

	test("feeding or dropping heavy food gives your speed back", function()
		for _, action in { "Feed", "Drop" } do
			local world = server()
			local player = join(world)
			actor(world, player).Carry = { { Food = 16, Spot = 1 } }
			send(world, player, "SetMode", "Walk")
			world:step(0.1)
			expect.equal(player.Character.Humanoid.WalkSpeed, 12)
			send(world, player, action)
			world:step(0.1)
			expect.equal(player.Character.Humanoid.WalkSpeed, 16, action)
		end
	end)

	test("dropping frees a slot, tells everyone, and the food is gone from your hands", function()
		local world = server()
		local player = join(world)
		local heard
		world:asServer(function()
			world:requireModule(world.server.Services.CarryService).dropped:connect(function(who, position) heard = { who, position } end)
		end)
		grabNearest(world, player, "Floor")
		send(world, player, "Drop")
		send(world, player, "Drop")
		world:step(0.1)
		expect.equal(#actor(world, player).Carry, 0)
		expect.equal(#last(world, player, "Carry")[2], 0)
		expect.equal(heard[1].Player, player)
	end)

	test("growth, form and coins survive leaving and coming back", function()
		local world = server()
		local player = join(world, { userId = 50 })
		local mine = data(world, player)
		mine.Blob.Growth, mine.Blob.Eaten.Fire = 140, 60
		place(world, player, world.Layout.Spots[1].Position)
		mine.Coins = 100
		actor(world, player).Carry = { { Food = 7, Spot = 1 } }
		place(world, player, pen(world, player).Spawn)
		send(world, player, "Feed")
		world:step(1)
		expect.equal(mine.Blob.Growth, 154)
		expect.equal(mine.Blob.Form, "Fire")
		world:leave(player)
		world:step(2)
		player = join(world, { userId = 50 })
		expect.equal(data(world, player).Blob.Form, "Fire")
		expect.equal(last(world, player, "Me")[1].Form, "Fire")
		expect.truthy(data(world, player).Coins >= 100)
	end)

	test("coins counted on screen match the server's", function()
		local world = server()
		local player = join(world)
		data(world, player).Blob.Growth = 400
		world:step(16)
		local message = last(world, player, "Me")[1]
		local at = world.scheduler.now
		world:step(12)
		local shown = message.Coins + message.Income * (world.scheduler.now - at)
		expect.near(shown, data(world, player).Coins, message.Income * 16)
	end)

	test("traffic stays small: a quiet full server and a busy one", function()
		local world = server()
		local players = {}
		for index = 1, 6 do players[index] = join(world) end
		local function size(value)
			if type(value) == "table" then
				local total = 2
				for key, item in value do total += size(key) + size(item) end
				return total
			end
			return if type(value) == "string" then #value + 2 elseif type(value) == "boolean" then 1 else 9
		end
		local function bytes()
			local total = 0
			for _, message in world.clients[players[1]].received do total += size(message.args) + 5 end
			return total
		end
		local before = bytes()
		world:step(60)
		expect.truthy((bytes() - before) / 60 < 60, `quiet: {(bytes() - before) / 60} bytes a second`)
		before = bytes()
		for _ = 1, 20 do
			for _, player in players do grabNearest(world, player, "Floor") end
			world:step(2)
			for _, player in players do place(world, player, pen(world, player).Spawn) send(world, player, "Feed") end
			world:step(2.4)
		end
		expect.truthy((bytes() - before) / 100 < 2000, `busy: {(bytes() - before) / 100} bytes a second`)
		world:assertClean()
	end)

	-- The map itself ---------------------------------------------------------------------------------

	test("MAP: every food sits on top of something solid, inside the house, with room around it", function()
		local Layout = server().Layout
		for index, spot in Layout.Spots do
			local p, supported = spot.Position, false
			expect.truthy(Layout.isInside(p), `spot {index}`)
			for _, solid in Layout.Solids do
				local min, max = solid.Min, solid.Max
				local over = p.X > min.X + 4 and p.X < max.X - 4 and p.Z > min.Z + 4 and p.Z < max.Z - 4
				if over and math.abs(max.Y - p.Y) < 0.01 then supported = true end
				-- Nothing solid in the space the food and the player need.
				local inside = p.X > min.X - 3 and p.X < max.X + 3 and p.Z > min.Z - 3 and p.Z < max.Z + 3
				expect.falsy(inside and min.Y < p.Y + 12 and max.Y > p.Y + 0.5, `spot {index} is inside {solid.Name}`)
			end
			expect.truthy(supported, `spot {index} in {spot.Room} is floating`)
			for other = index + 1, #Layout.Spots do
				expect.truthy((Layout.Spots[other].Position - p).Magnitude >= 15, `spots {index} and {other} are too close`)
			end
		end
	end)

	test("MAP: pens are fair, do not touch, and are big enough for the biggest blob", function()
		local world = server()
		local Layout = world.Layout
		expect.equal(#Layout.Pens, world.Game.MaxPlayers)
		local first = (Layout.Pens[1].Spawn - Layout.Door.Center).Magnitude
		for index, one in Layout.Pens do
			expect.near((one.Spawn - Layout.Door.Center).Magnitude, first, 6, "every pen should be equally far from the door")
			expect.falsy(Layout.isInside(one.Spawn), "waiting at home must be silent")
			for other = index + 1, #Layout.Pens do
				expect.truthy((one.Center - Layout.Pens[other].Center).Magnitude > Layout.PenRadius * 2, `pens {index} and {other} overlap`)
			end
			for _, solid in Layout.Solids do
				if solid.Max.Y > 1 then
					local x = math.clamp(one.Center.X, solid.Min.X, solid.Max.X)
					local z = math.clamp(one.Center.Z, solid.Min.Z, solid.Max.Z)
					expect.truthy((Vector3.new(x, 0, z) - one.Center).Magnitude > Layout.PenRadius, `pen {index} touches {solid.Name}`)
				end
			end
		end
		-- The blob model is 12.7 wide and 10 tall at scale 1, and stands 30 studs tall when full grown.
		expect.truthy(30 / 10.05 * 12.7 / 2 < Layout.PenRadius)
		local carry = world.Game.Carry
		expect.truthy((Layout.Pens[1].Spawn - Layout.Pens[1].Center).Magnitude < carry.FeedPromptDistance, "arriving home must be close enough to feed")
		expect.truthy(carry.FeedPromptDistance < carry.FeedDistance and carry.GrabPromptDistance < carry.GrabDistance)
	end)

	test("MAP: the first food is close to the door, big avatars fit, and ramps can be climbed", function()
		local Layout = server().Layout
		local close = 0
		for _, spot in Layout.Spots do
			if spot.Room == "Floor" and (spot.Position - Layout.Door.Center).Magnitude <= 60 then close += 1 end
		end
		expect.truthy(close >= 6, `only {close} foods near the door`)
		expect.truthy(Layout.Door.Width >= 12 and Layout.Door.Height >= 14)
		for _, ramp in Layout.Ramps do
			local flat = Vector3.new(ramp.To.X - ramp.From.X, 0, ramp.To.Z - ramp.From.Z).Magnitude
			local slope = math.deg(math.atan2(math.abs(ramp.To.Y - ramp.From.Y), flat))
			expect.truthy(slope <= 35, `{ramp.Name} is {slope} degrees steep`)
			expect.truthy(ramp.Width >= 12, ramp.Name)
		end
	end)

	test("MAP: the server builds it all, and it stays loaded on slow phones", function()
		local world = server()
		local map = world:service("Workspace").Map
		expect.equal(map.ModelStreamingMode.Name, "Persistent")
		expect.equal(#map:GetChildren(), #world.Layout.Solids + #world.Layout.Ramps + (1 + #world.Layout.penBlocks(world.Layout.Pens[1])) * #world.Layout.Pens + #world.Layout.hideoutWalls(world.Layout.Hideouts[1]) * #world.Layout.Hideouts)
		local ramp, wanted = map.CounterRamp, world.Layout.Ramps[1]
		-- Both ends of the ramp's top surface must be exactly where the layout says.
		for sign, point in { [-1] = wanted.To, [1] = wanted.From } do
			local top = (ramp.CFrame * CFrame.new(0, ramp.Size.Y / 2, sign * ramp.Size.Z / 2)).Position
			expect.near((top - point).Magnitude, 0, 0.05)
		end
		for _, spawn in map:GetChildren() do
			if spawn.ClassName == "SpawnLocation" then
				expect.equal(spawn.Duration, 0, "a spawn shield would appear on the avatar")
				expect.equal(spawn.Transparency, 1)
			end
		end
	end)
end
