--!nonstrict
local roblox = require("@lune/roblox")
local Play = require("../engine/play")
local Gui = require("../engine/gui")
local Vector3 = roblox.Vector3

return function(test, expect)
	local mod, as, actor, pen, stand, give, hud, join = Play.mod, Play.as, Play.actor, Play.pen, Play.stand, Play.give, Play.hud, Play.join
	local JOINED, FOOD, BITE, UPGRADE, OPEN, DONE = 1, 2, 3, 4, 5, 6

	local function server(options)
		options = options or {}
		if options.shop == nil then options.shop = true end
		return Play.server(options)
	end
	local function guide(world, player) return mod(world, player, "Guide") end
	local function cutscene(world, player) return mod(world, player, "Views/Cutscene") end
	local function step(world, player) return world.PlayerData.get(player).Tutorial end
	local function growth(world, player) return world.PlayerData.get(player).Blob.Growth end
	local function feet(player) return player.Character.HumanoidRootPart.Position - Vector3.new(0, 3, 0) end
	local function hand(world, player)
		local item = hud(player, "Hand")
		return if item.Visible then item else nil
	end
	-- How far apart two boxes on the screen are.
	local function gap(a, b)
		local at, size, to, wide = a.AbsolutePosition, a.AbsoluteSize, b.AbsolutePosition, b.AbsoluteSize
		local x = math.max(0, at.X - (to.X + wide.X), to.X - (at.X + size.X))
		local y = math.max(0, at.Y - (to.Y + wide.Y), to.Y - (at.Y + size.Y))
		return math.max(x, y)
	end
	local function funnel(world, player)
		local steps = {}
		for _, entry in world.analytics do
			if entry.kind == "onboarding" and (not player or entry.player == player) then table.insert(steps, entry.args[1]) end
		end
		return steps
	end
	local function custom(world, name)
		local list = {}
		for _, entry in world.analytics do
			if entry.kind == "custom" and entry.args[1] == name then table.insert(list, entry) end
		end
		return list
	end
	-- The arrows this player sees on the floor, nearest first.
	local function chevrons(world, player)
		local list = {}
		for _, model in Play.modelsNamed(world, player, "Chevron") do
			table.insert(list, model.Chevron.CFrame)
		end
		local here = feet(player)
		table.sort(list, function(a, b) return (a.Position - here).Magnitude < (b.Position - here).Magnitude end)
		return list
	end
	local function skipHello(world, player)
		world:step(6)
		expect.equal(cutscene(world, player).eye, nil)
	end

	-- A child who reads nothing. They go where the nearest floor arrow points, press the button when
	-- the hand or the light says so, and do nothing else. Returns the seconds until `isDone`.
	-- `onlyArrow`: takes just the food under the big arrow, not everything on the way.
	local function followArrows(world, player, limit, isDone, onlyArrow)
		local since = world.scheduler.now
		local SPEED, TICK = 16, 0.1
		while not isDone() do
			local now = world.scheduler.now - since
			if now > limit then
				error(`still not there after {limit} seconds: step {step(world, player)}, at {feet(player)}, growth {growth(world, player)}, goal {guide(world, player).goal and guide(world, player).goal.Kind}`, 2)
			end
			local aim = mod(world, player, "Interaction").target
			local target, goal = aim.Kind, guide(world, player).goal
			if onlyArrow and target == "Grab" and (not goal or goal.Spot ~= aim.Spot) then target = "None" end
			local pointing = hand(world, player)
			if pointing and gap(pointing, hud(player, "OpenUpgrades")) < 25 then
				world:tap(player, "OpenUpgrades")
			elseif pointing and player.PlayerGui.Hud.Window.Visible then
				world:tap(player, "BuyCarrySlots")
				world:step(0.4)
				world:tap(player, "Close")
			elseif target == "Grab" or target == "Feed" then
				world:tap(player, "Main")
				world:step(0.2)
			elseif not cutscene(world, player).eye then
				local arrows = chevrons(world, player)
				if arrows[1] then
					local way = arrows[1].LookVector
					-- Toward the arrow, and on in its direction.
					local to = arrows[1].Position + way * 4 - feet(player)
					local flat = Vector3.new(to.X, 0, to.Z).Unit * SPEED * TICK
					local at = feet(player) + flat
					local ground = world.Layout.groundUnder(at + Vector3.new(0, 3, 0))
					expect.truthy(ground, `the arrows lead into nothing at {at}`)
					for _, solid in world.Layout.Solids do
						local low, high = solid.Min, solid.Max
						local inside = at.X > low.X and at.X < high.X and at.Z > low.Z and at.Z < high.Z and low.Y < ground.Position.Y + 4 and high.Y > ground.Position.Y + 2
						expect.falsy(inside, `the arrows lead into {solid.Name} at {at}`)
					end
					world:walkTo(player, ground.Position + Vector3.new(0, 3, 0))
					continue
				end
			end
			world:step(TICK)
		end
		return world.scheduler.now - since
	end

	-- The way there ----------------------------------------------------------------------------------------
	test("a new player who only follows the arrows feeds the blob within a minute and gets the countertop within five", function()
		for _, seed in { 1, 2, 3 } do
			local world = server()
			for _ = 1, seed - 1 do join(world, { runClient = false }) end
			local player = world:join({ runClient = true, screen = "Phone" })
			local fed = followArrows(world, player, 60, function() return world.PlayerData.get(player) ~= nil and growth(world, player) > 0 end)
			expect.truthy(fed < 45, `the first bite took {fed} seconds`)
			expect.equal(step(world, player), BITE)
			local open = followArrows(world, player, 300 - fed, function() return step(world, player) >= OPEN end)
			local done = followArrows(world, player, 180, function() return step(world, player) >= DONE end, true)
			expect.truthy(world.PlayerData.get(player).Upgrades.CarrySlots == 1, "they bought the second slot on the way")
			expect.falsy(guide(world, player).isOn(), "now they know their way around")
			world:step(0.3)
			expect.equal(#Play.modelsNamed(world, player, "Arrow"), 1, "the usual arrow over the blob, because they carry food")
			expect.same(funnel(world, player), { 1, 2, 3, 4, 5, 6 })
			print(`      new player {seed}: first bite after {math.round(fed)} s, countertop after {math.round(fed + open)} s, first food from it after {math.round(fed + open + done)} s`)
			world:assertClean()
		end
	end)

	test("the way is found from everywhere, around walls, furniture, pots and pens", function()
		local world = server()
		local Route = world:asServer(function() return world:requireModule(world.shared.Logic.Route) end)
		local Layout = world.Layout
		local places = {}
		for _, one in Layout.Pens do table.insert(places, one.Spawn) end
		for _, spot in Layout.Spots do
			if spot.Room == "Floor" or spot.Room == "Counter" then table.insert(places, spot.Position) end
		end
		local count = 0
		for a, from in places do
			for b, to in places do
				-- A third of them is plenty, and quicker.
				if a == b or (a + b) % 3 ~= 0 then continue end
				count += 1
				local path = Route.find(from, to)
				expect.equal(path[1], from)
				expect.equal(path[#path], to)
				local where = `{from} to {to}`
				expect.truthy(#path <= 16, `{where} has {#path} corners`)
				for studs = 0, Route.length(path), 4 do
					local at, way = Route.along(path, studs)
					expect.near(way.Magnitude, 1, 0.001)
					local ground = Layout.groundUnder(at + Vector3.new(0, 3, 0))
					expect.truthy(ground and math.abs(ground.Position.Y - at.Y) < 3.2, `{where}: nothing to stand on at {at}`)
					for _, solid in Layout.Solids do
						local low, high = solid.Min, solid.Max
						expect.falsy(at.X > low.X and at.X < high.X and at.Z > low.Z and at.Z < high.Z and low.Y < at.Y + 4 and high.Y > at.Y + 3.2, `{where} goes through {solid.Name} at {at}`)
					end
					for _, pot in Layout.Pots do
						expect.truthy((pot - at).Magnitude > 2.4, `{where} kicks over a pot at {at}`)
					end
					for index, one in Layout.Pens do
						expect.truthy((one.Center - at).Magnitude > Layout.PenRadius, `{where} goes through pen {index}`)
					end
				end
			end
		end
		expect.truthy(count > 500, `only {count} ways`)
	end)

	test("odd places still give a way home: inside a pen, on the ramp, in the air, in a corner", function()
		local world = server()
		local Route = world:asServer(function() return world:requireModule(world.shared.Logic.Route) end)
		local home = world.Layout.Pens[2].Spawn
		for _, from in {
			world.Layout.Pens[5].Center, Vector3.new(118, 28, 0), Vector3.new(118, 54, -54), Vector3.new(0, 64, 0), Vector3.new(-129, 0, -20),
			Vector3.new(0, 40, 80), Vector3.new(-100, 28, -60), Vector3.new(-100, 0, 62), Vector3.new(169, 0, 249), Vector3.new(400, 0, 900), Vector3.new(0, 0, 103),
		} do
			local path = Route.find(from, home)
			expect.equal(path[#path], home)
			expect.truthy(#path >= 2 and #path < 18, tostring(from))
			for _, corner in path do expect.truthy(corner == corner, tostring(from)) end
		end
		expect.equal(Route.along({ home, home }, 1), nil, "standing on the goal")
	end)

	test("the arrow hangs over a french fry, and stays there until it is gone", function()
		local world = server()
		local player = join(world)
		skipHello(world, player)
		local first = guide(world, player).goal
		expect.equal(first.Kind, "Food")
		expect.equal(Play.foodName(world, first.Spot), "Food_Fry")
		local arrow = Play.modelsNamed(world, player, "Arrow")
		expect.equal(#arrow, 1, "one arrow, not also one over the blob")
		local at = arrow[1].Arrow.Position
		expect.near(at.X, first.At.X, 1)
		expect.near(at.Z, first.At.Z, 1)
		expect.truthy(at.Y > first.At.Y + 4)
		-- Walking around does not make it jump to another fry.
		for _, spot in { Vector3.new(0, 0, 110), Vector3.new(10, 0, 100), Vector3.new(-10, 0, 100) } do
			stand(world, player, spot)
			world:step(0.5)
			expect.equal(guide(world, player).goal.Spot, first.Spot)
		end
		-- Not even with another fry a few steps closer.
		local tried = false
		for spot, place in world.Layout.Spots do
			local offset = place.Position - first.At
			if place.Room == "Floor" and spot ~= first.Spot and Play.foodName(world, spot) == "Food_Fry" and offset.Magnitude > 16 and offset.Magnitude < 60 then
				tried = true
				stand(world, player, first.At + offset * (0.5 + 5 / offset.Magnitude))
				world:step(0.5)
				expect.equal(guide(world, player).goal.Spot, first.Spot, "it jumped to a closer one")
				break
			end
		end
		expect.truthy(tried)
		-- Someone else is faster.
		local thief = join(world, { runClient = false })
		stand(world, thief, first.At)
		world:fire(thief, world.Remotes.get("Grab"), first.Spot)
		world:step(0.6)
		local second = guide(world, player).goal
		expect.truthy(second and second.Spot ~= first.Spot, "point at another one")
		expect.truthy(world.Layout.Spots[second.Spot].Room == "Floor")
	end)

	test("when every fry is gone, other food will do, and with nothing left the arrows wait", function()
		local world = server()
		local player = join(world)
		skipHello(world, player)
		local FoodService = world.FoodService
		local function takeAll(name)
			world:asServer(function()
				for spot, place in world.Layout.Spots do
					local food = FoodService.foodAt(spot)
					if place.Room == "Floor" and food and (not name or food.Id == name) then FoodService.take(spot) end
				end
			end)
			world:step(0.6)
		end
		takeAll("Fry")
		local goal = guide(world, player).goal
		expect.truthy(goal and Play.foodName(world, goal.Spot) ~= "Food_Fry")
		takeAll()
		expect.equal(guide(world, player).goal, nil)
		expect.equal(#chevrons(world, player), 0)
		world:step(20)
		expect.truthy(guide(world, player).goal, "food grew back")
		world:assertClean()
	end)

	test("with food in hand everything points home, in the color of the pen", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		skipHello(world, player)
		local yellow = Play.modelsNamed(world, player, "Chevron")[1].Chevron.Color
		stand(world, player, guide(world, player).goal.At)
		world:tap(player, "Main")
		world:step(0.5)
		local goal = guide(world, player).goal
		expect.equal(goal.Kind, "Home")
		expect.equal(goal.At, pen(world, player).Spawn)
		expect.falsy(Play.modelsNamed(world, player, "Chevron")[1].Chevron.Color == yellow)
		local arrow = Play.modelsNamed(world, player, "Arrow")
		expect.equal(#arrow, 1)
		expect.near((arrow[1].Arrow.Position - pen(world, player).Center).Magnitude, 6, 6, "over the blob now")
	end)

	test("with a second slot the arrow shows more food nearby first, but never sends anyone back into the house", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 5, CarrySlots = 1 })
		skipHello(world, player)
		stand(world, player, guide(world, player).goal.At)
		world:tap(player, "Main")
		world:step(0.5)
		expect.equal(guide(world, player).goal.Kind, "Food", "there is room for one more")
		stand(world, player, Vector3.new(0, 0, 150))
		world:step(0.5)
		expect.equal(guide(world, player).goal.Kind, "Home")
	end)

	-- The crying blob ------------------------------------------------------------------------------------------
	test("a blob that never ate cries, everyone sees it, and one bite makes it jump for joy", function()
		local world = server()
		local player, friend = join(world, { screen = "Phone" }), join(world)
		give(world, friend, { Growth = 60 })
		skipHello(world, player)
		for _, viewer in { player, friend } do
			expect.equal(#Play.modelsNamed(world, viewer, "SadFace"), 1)
			expect.equal(#Play.modelsNamed(world, viewer, "Tear"), 8)
			expect.equal(#Play.modelsNamed(world, viewer, "Bubble"), 1)
		end
		local BlobView = mod(world, friend, "Views/BlobView")
		local blob = as(world, friend, function() return BlobView.get(actor(world, player).Pen) end)
		expect.equal(blob.Body.Parts.Mouth.Transparency, 1, "its happy mouth is hidden")
		local bubble = Play.modelsNamed(world, friend, "Bubble")[1].Bubble
		expect.truthy(bubble.Position.Y > 6 and (bubble.Position - pen(world, player).Center).Magnitude < 14)
		-- Tears fall, and never through the floor.
		for _ = 1, 20 do
			world:step(0.07)
			for _, tear in Play.modelsNamed(world, friend, "Tear") do
				expect.truthy(tear.Tear.Position.Y > -0.4, `a tear at {tear.Tear.Position.Y}`)
			end
		end
		local spot = guide(world, player).goal.Spot
		stand(world, player, world.Layout.Spots[spot].Position)
		world:tap(player, "Main")
		world:step(0.3)
		stand(world, player, pen(world, player).Spawn)
		world:tap(player, "Main")
		local top = 0
		for _ = 1, 30 do
			world:step(0.1)
			top = math.max(top, blob.Body.CFrame.Position.Y)
		end
		expect.equal(growth(world, player), 3)
		expect.truthy(top > 2.5, `it only got {top} high`)
		expect.equal(blob.Body.Parts.Mouth.Transparency, 0)
		for _, name in { "SadFace", "Tear", "Bubble" } do expect.equal(#Play.modelsNamed(world, friend, name), 0, name) end
		expect.near(blob.Body.CFrame.Position.Y, 0, 0.01, "back on the ground")
		world:assertClean()
	end)

	test("a second blob does not cry, and a recycled blob gets its smile back", function()
		local world = server()
		local friend = join(world)
		local player = join(world, { runClient = false })
		world:step(1)
		expect.equal(#Play.modelsNamed(world, friend, "SadFace"), 2)
		world:leave(player)
		world:step(0.5)
		expect.equal(#Play.modelsNamed(world, friend, "SadFace"), 1)
		expect.equal(#Play.modelsNamed(world, friend, "Tear"), 8)
		local other = join(world, { runClient = false })
		give(world, other, { Trophies = 1 })
		world:step(1)
		expect.equal(#Play.modelsNamed(world, friend, "SadFace"), 1, "size 1 again, but it knows food is coming")
		for _, model in Play.modelsNamed(world, friend, "Blob") do
			local isSad = (model.Body.Position - pen(world, friend).Center).Magnitude < 10
			expect.equal(model.Mouth.Transparency, if isSad then 1 else 0)
		end
	end)

	-- The camera -------------------------------------------------------------------------------------------------
	test("the game opens on the crying blob, turns to the house, and gives the camera back", function()
		local world = server()
		local player = world:join({ runClient = true, screen = "Phone" })
		local seen, closest = false, math.huge
		local last
		for _ = 1, 100 do
			world:step(0.1)
			local eye = as(world, player, function() return cutscene(world, player).eye end)
			for _, name in { "CoinPill", "OpenShop", "Main", "Sneak" } do
				if seen or eye then expect.equal(world:isShown(hud(player, name)), eye == nil, `{name} is in the way, or gone for good`) end
			end
			if eye then
				seen = true
				closest = math.min(closest, (eye - pen(world, player).Center).Magnitude)
				last = as(world, player, function() return world:service("Workspace").CurrentCamera.CFrame end)
			end
		end
		expect.truthy(seen and closest < 15, `the camera got no closer than {closest}`)
		local door = world.Layout.Door.Center
		local way = Vector3.new(door.X - feet(player).X, 0, door.Z - feet(player).Z).Unit
		expect.truthy(last.LookVector:Dot(way) > 0.8, "it ends looking at the house")
		expect.equal(as(world, player, function() return world:service("Workspace").CurrentCamera.CameraType.Name end), "Custom")
		expect.equal(cutscene(world, player).eye, nil)
	end)

	test("whoever runs off right away gets the camera back at once, looking at the house", function()
		local world = server()
		local player = world:join({ runClient = true })
		repeat world:step(0.05) until cutscene(world, player).eye
		world:step(0.8)
		expect.truthy(cutscene(world, player).eye)
		local seen
		as(world, player, function()
			local module = cutscene(world, player)
			world:service("Workspace").CurrentCamera:GetPropertyChangedSignal("CFrame"):Connect(function() if module.eye then seen = world:service("Workspace").CurrentCamera.CFrame end end)
		end)
		world:walkTo(player, world:position(player) + Vector3.new(0, 0, -9))
		world:step(0.05)
		expect.equal(cutscene(world, player).eye, nil)
		local view = as(world, player, function() return world:service("Workspace").CurrentCamera end)
		expect.equal(view.CameraType.Name, "Custom")
		local door = world.Layout.Door.Center
		expect.truthy(seen.LookVector:Dot((Vector3.new(door.X, 0, door.Z) - feet(player)).Unit) > 0.8)
		world:step(4)
		expect.equal(cutscene(world, player).eye, nil, "and it does not come back")
	end)

	local function reachCounter(world, player)
		give(world, player, { Growth = 13 })
		stand(world, player, pen(world, player).Spawn)
		world:asServer(function() world.PlayerData.get(player).Tutorial = BITE table.insert(actor(world, player).Carry, { Food = 2, Spot = 1 }) world.Broadcast.carry(actor(world, player)) end)
		world:step(0.3)
		world:fire(player, world.Remotes.get("Feed"))
		world:step(0.3)
		expect.equal(step(world, player), OPEN)
	end
	local function panned(world, player, seconds)
		local far = 0
		for _ = 1, seconds * 10 do
			world:step(0.1)
			local eye = cutscene(world, player).eye
			if eye and eye.Z < 90 then far += 0.1 end
		end
		return far
	end

	test("the countertop opens with one short look at it, with the food in the picture", function()
		local world = server()
		local player = join(world)
		skipHello(world, player)
		reachCounter(world, player)
		local seconds, food = 0, 0
		for _ = 1, 80 do
			world:step(0.1)
			local eye = cutscene(world, player).eye
			if eye then
				seconds += 0.1
				for _, solid in world.Layout.Solids do
					expect.falsy(eye.X > solid.Min.X and eye.X < solid.Max.X and eye.Y > solid.Min.Y and eye.Y < solid.Max.Y and eye.Z > solid.Min.Z and eye.Z < solid.Max.Z, `the camera is inside {solid.Name}`)
				end
				local count = 0
				for _, model in Play.visuals(world, player):GetChildren() do
					if model.Name:find("^Food_") and model:FindFirstChildWhichIsA("BasePart").Position.Y > 50 then count += 1 end
				end
				food = math.max(food, count)
			end
		end
		expect.near(seconds, 3.8, 0.5)
		expect.truthy(food >= 6, `only {food} foods in the picture`)
		expect.equal(as(world, player, function() return world:service("Workspace").CurrentCamera.CameraType.Name end), "Custom")
		local goal = guide(world, player).goal
		expect.equal(world.Layout.Spots[goal.Spot].Room, "Counter", "and now the arrows go up there")
		-- Shrinking back is impossible, but a second blob passes size 3 again.
		give(world, player, { Growth = 0, Trophies = 1 })
		expect.equal(guide(world, player).goal, nil, "whoever has a trophy knows the way")
		give(world, player, { Growth = 20, Tutorial = OPEN })
		expect.equal(panned(world, player, 6), 0, "only the first time")
	end)

	test("no camera tricks for people who asked for less motion", function()
		local world = server()
		local player = world:join({ runClient = false })
		world:asContext(world.clients[player].context, function() world.instances.asHarness(function() world:service("GuiService").ReducedMotionEnabled = true end) end)
		world:runScripts(world.client, "LocalScript", world.clients[player].context)
		for _ = 1, 60 do
			world:step(0.1)
			expect.equal(cutscene(world, player).eye, nil)
		end
		reachCounter(world, player)
		expect.equal(panned(world, player, 8), 0)
		expect.equal(world.Layout.Spots[guide(world, player).goal.Spot].Room, "Counter", "the arrows are enough")
	end)

	test("no look around while the giant is awake, and it ends at once when he wakes up", function()
		local world = server()
		local player, friend = join(world), join(world, { runClient = false })
		skipHello(world, player)
		local Giant = world:asServer(function() return world:requireModule(world.server.Services.GiantService) end)
		stand(world, friend, Vector3.new(0, 0, 60))
		world:asServer(function() Giant.wake() end)
		world:step(0.2)
		reachCounter(world, player)
		world:step(4)
		expect.equal(cutscene(world, player).eye, nil, "he is awake")

		local other = server()
		player, friend = join(other), join(other, { runClient = false })
		skipHello(other, player)
		Giant = other:asServer(function() return other:requireModule(other.server.Services.GiantService) end)
		reachCounter(other, player)
		stand(other, friend, Vector3.new(0, 0, 60))
		repeat other:step(0.1) until cutscene(other, player).eye
		other:step(0.5)
		other:asServer(function() Giant.wake() end)
		other:step(0.3)
		expect.equal(cutscene(other, player).eye, nil)
		expect.equal(as(other, player, function() return other:service("Workspace").CurrentCamera.CameraType.Name end), "Custom")
		other:step(3)
		expect.equal(cutscene(other, player).eye, nil)
	end)

	-- The hand ------------------------------------------------------------------------------------------------------
	test("the hand points at the right button on every screen, and taps go through it", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		skipHello(world, player)
		expect.equal(hand(world, player), nil, "nothing to press yet")
		stand(world, player, guide(world, player).goal.At)
		for name, screen in Gui.Screens do
			world:setScreen(player, name)
			world:step(0.3)
			local button = hud(player, if screen.Input == "Touch" then "Main" else "Prompt")
			expect.truthy(hand(world, player), name)
			expect.truthy(gap(hand(world, player), button) < 22, `{name}: the hand is {gap(hand(world, player), button)} away`)
		end
		expect.equal(hud(player, "Hand").Active, false)
		world:setScreen(player, "Phone")
		world:tap(player, "Main")
		world:step(0.3)
		expect.equal(#actor(world, player).Carry, 1)
		stand(world, player, Vector3.new(0, 0, 80))
		world:step(0.3)
		expect.equal(hand(world, player), nil, "with full hands another food is not the thing to do")
		world:assertClean()
	end)

	test("the second slot: the hand shows the button, then the card, and never comes back", function()
		local world = server()
		local player = join(world, { screen = "SmallPhone" })
		give(world, player, { Growth = 5 })
		world:asServer(function() world.PlayerData.get(player).Tutorial = BITE end)
		skipHello(world, player)
		expect.equal(hand(world, player), nil, "too expensive")
		give(world, player, { Coins = 100 })
		expect.truthy(gap(hand(world, player), hud(player, "OpenUpgrades")) < 22)
		world:tap(player, "OpenUpgrades")
		world:step(0.3)
		expect.truthy(gap(hand(world, player), hud(player, "BuyCarrySlots")) < 22)
		local button, hands = hud(player, "BuyCarrySlots"), hand(world, player)
		expect.truthy(hands.AbsolutePosition.X + hands.AbsoluteSize.X <= button.AbsolutePosition.X + 1, "it does not cover the price")
		expect.truthy(hands.AbsolutePosition.X >= 0, "and it is all on the screen")
		world:tap(player, "BuyCarrySlots")
		world:step(0.5)
		expect.equal(world.PlayerData.get(player).Upgrades.CarrySlots, 1)
		expect.equal(step(world, player), UPGRADE)
		expect.equal(hand(world, player), nil)
		world:tap(player, "Close")
		give(world, player, { Coins = 100_000 })
		world:step(3)
		expect.equal(hand(world, player), nil, "once")
	end)

	test("whoever ignores the hand, or closes the window, is left alone", function()
		for _, way in { "ignore", "close" } do
			local world = server()
			local player = join(world, { screen = "Phone" })
			give(world, player, { Growth = 5 })
			world:asServer(function() world.PlayerData.get(player).Tutorial = BITE end)
			skipHello(world, player)
			give(world, player, { Coins = 100 })
			expect.truthy(hand(world, player))
			if way == "ignore" then
				world:step(15)
			else
				world:tap(player, "OpenUpgrades")
				world:step(0.3)
				world:tap(player, "Close")
				world:step(0.3)
			end
			for _ = 1, 20 do
				expect.equal(hand(world, player), nil, way)
				world:step(0.5)
			end
		end
	end)

	test("no shop, no sale and no window opens by itself in the first five minutes", function()
		local world = server()
		local player = world:join({ runClient = true, screen = "Phone" })
		for second = 1, 300 do
			world:step(1)
			if second == 60 then give(world, player, { Growth = 20, Coins = 5000, Tutorial = BITE }) end
			expect.falsy(player.PlayerGui.Hud.Window.Visible, `a window after {second} seconds`)
		end
		expect.equal(#world.prompts, 0)
	end)

	-- Steps and the save --------------------------------------------------------------------------------------------
	test("steps in any order only go up, and each is counted once", function()
		local world = server()
		local player = join(world, { runClient = false })
		expect.equal(step(world, player), JOINED)
		expect.same(funnel(world), { 1 })
		-- Someone gave them a lot of food at once: straight past several steps.
		give(world, player, { Growth = 0 })
		world:asServer(function() actor(world, player).Carry = { { Food = 8, Spot = 1 } } end)
		stand(world, player, pen(world, player).Spawn)
		world:fire(player, world.Remotes.get("Feed"))
		world:step(0.3)
		expect.equal(step(world, player), OPEN)
		expect.same(funnel(world), { 1, 2, 3, 4, 5 })
		-- What they skipped comes later, and changes nothing.
		give(world, player, { Coins = 1000 })
		world:fire(player, world.Remotes.get("Buy"), "CarrySlots", 1)
		world:step(0.3)
		Play.goTo(world, player, "Floor")
		world:fire(player, world.Remotes.get("Grab"), Play.spotIn(world, "Floor"))
		world:step(0.3)
		expect.equal(step(world, player), OPEN)
		local spot = Play.goTo(world, player, "Counter")
		world:fire(player, world.Remotes.get("Grab"), spot)
		world:step(0.3)
		expect.equal(step(world, player), DONE)
		expect.same(funnel(world), { 1, 2, 3, 4, 5, 6 })
		local names = {}
		for _, entry in world.analytics do if entry.kind == "onboarding" then table.insert(names, entry.args[2]) end end
		expect.same(names, world.Game.Tutorial.Steps)
	end)

	test("leaving at every step and coming back picks up where they were", function()
		local stores, logged = {}, {}
		for index = JOINED, DONE do
			local world = server({ stores = stores, jobId = `visit{index}`, epoch = 1_800_000_000 + index * 1000 })
			local player = join(world, { userId = 7, screen = "Phone" })
			world:step(5)
			expect.equal(step(world, player), index == JOINED and JOINED or index - 1, `visit {index}`)
			expect.equal(guide(world, player).isOn(), true)
			as(world, player, function() mod(world, player, "Hud").closeWindow() end)
			local room = if index > OPEN then "Counter" else "Floor"
			expect.equal(world.Layout.Spots[guide(world, player).goal.Spot].Room, room, `visit {index}`)
			expect.equal(#Play.modelsNamed(world, player, "SadFace"), if index <= BITE then 1 else 0, `visit {index}`)
			if index == FOOD then
				stand(world, player, guide(world, player).goal.At)
				world:tap(player, "Main")
			elseif index == BITE then
				world:asServer(function() actor(world, player).Carry = { { Food = 2, Spot = 1 } } end)
				stand(world, player, pen(world, player).Spawn)
				world:fire(player, world.Remotes.get("Feed"))
			elseif index == UPGRADE then
				give(world, player, { Coins = 500 })
				world:fire(player, world.Remotes.get("Buy"), "CarrySlots", 1)
			elseif index == OPEN then
				give(world, player, { Growth = 14 })
				world:asServer(function() actor(world, player).Carry = { { Food = 2, Spot = 1 } } end)
				stand(world, player, pen(world, player).Spawn)
				world:fire(player, world.Remotes.get("Feed"))
			elseif index == DONE then
				local spot = Play.goTo(world, player, "Counter")
				world:fire(player, world.Remotes.get("Grab"), spot)
			end
			world:step(0.5)
			expect.equal(step(world, player), index)
			for _, one in funnel(world) do table.insert(logged, one) end
			world:leave(player)
			world:step(2)
			world:assertClean()
		end
		expect.same(logged, { 1, 2, 3, 4, 5, 6 }, "each step once, over six visits")
	end)

	test("someone who played before never sees any of it", function()
		local cases = { { Growth = 420, Trophies = 0 }, { Growth = 0, Trophies = 2 }, { Growth = 9000, Trophies = 1 } }
		for index, case in cases do
			local stores = {}
			local one = server({ stores = stores })
			local player = join(one, { userId = 7, runClient = false })
			give(one, player, { Growth = case.Growth, Trophies = case.Trophies, Coins = 5000, CarrySlots = 2 })
			one:asServer(function() one.PlayerData.get(player).Tutorial = 0 end)
			one:leave(player)
			one:step(2)
			local two = server({ stores = stores, jobId = "two" })
			player = join(two, { userId = 7 })
			for _ = 1, 60 do
				two:step(0.1)
				expect.equal(cutscene(two, player).eye, nil, `case {index}`)
				expect.equal(guide(two, player).goal, nil)
				expect.equal(hand(two, player), nil)
			end
			expect.equal(#Play.modelsNamed(two, player, "SadFace"), 0)
			expect.equal(#funnel(two), 0, "and does not count as new")
			-- The usual arrows over the blob and on the path still work.
			expect.equal(#Play.modelsNamed(two, player, "Arrow"), 1)
			expect.equal(#chevrons(two, player), 5)
		end
	end)

	test("two new players side by side each get their own arrows", function()
		local world = server()
		local one, two = join(world, { screen = "Phone" }), join(world, { screen = "Phone" })
		skipHello(world, one)
		local function busy(player) return function() return growth(world, player) > 0 end end
		followArrows(world, one, 60, busy(one))
		expect.equal(step(world, two), JOINED, "only the first one moved on")
		expect.equal(guide(world, two).goal.Kind, "Food")
		followArrows(world, two, 60, busy(two))
		expect.same(funnel(world, one), { 1, 2, 3 })
		expect.same(funnel(world, two), { 1, 2, 3 })
		world:assertClean()
	end)

	test("the guide works with lag, lost messages, and in practice mode", function()
		for _, options in { { lag = 0.35 }, { unpublished = true } } do
			local world = server(options)
			local player = world:join({ runClient = true, screen = "Phone" })
			world:step(2)
			followArrows(world, player, 70, function() return growth(world, player) > 0 end)
			expect.truthy(step(world, player) >= BITE)
			if options.unpublished then
				expect.equal(#funnel(world), 0, "a practice blob would be counted again every time")
			end
			world:assertClean()
		end
	end)

	test("the giant waking up in the middle does not confuse the guide", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		skipHello(world, player)
		stand(world, player, guide(world, player).goal.At)
		expect.truthy(hand(world, player))
		local Giant = world:asServer(function() return world:requireModule(world.server.Services.GiantService) end)
		world:asServer(function() Giant.wake() end)
		world:step(0.3)
		expect.equal(hand(world, player), nil, "first watch out")
		stand(world, player, pen(world, player).Spawn)
		world:step(17)
		expect.truthy(guide(world, player).goal, "and then on")
		followArrows(world, player, 60, function() return growth(world, player) > 0 end)
	end)

	-- Numbers for the dashboard -----------------------------------------------------------------------------------------
	test("the dashboard hears what happens in the game, and nothing about who it was", function()
		local world = server()
		local player = join(world, { name = "Ava", userId = 777, screen = "Phone" })
		local Giant = world:asServer(function() return world:requireModule(world.server.Services.GiantService) end)
		give(world, player, { Growth = 420, Coins = 1000, Tutorial = OPEN })
		world:step(1)
		world:fire(player, world.Remotes.get("Buy"), "CarrySlots", 1)
		world:step(0.3)
		world:asServer(function() actor(world, player).Carry = { { Food = 16, Spot = 1 }, { Food = 16, Spot = 1 } } end)
		stand(world, player, pen(world, player).Spawn)
		world:fire(player, world.Remotes.get("Feed"))
		world:step(0.3)
		local size = custom(world, "SizeUp")
		expect.equal(#size, 1)
		expect.equal(size[1].args[2], 7)
		give(world, player, { Growth = 15_000 })
		world:fire(player, world.Remotes.get("BreakOut"))
		world:step(0.5)
		expect.equal(custom(world, "BrokeOut")[1].args[2], 1)
		stand(world, player, Vector3.new(0, 0, 60))
		world:asServer(function() Giant.wake() end)
		world:step(0.2)
		expect.equal(#custom(world, "GiantWoke"), 1)
		stand(world, player, pen(world, player).Spawn)
		world:step(12)
		world:tap(player, "OpenShop")
		world:step(0.2)
		expect.equal(#custom(world, "ShopOpened"), 1)
		world:buyPass(player, Play.shopId(world, "StarterPack"))
		world:step(0.3)
		expect.equal(custom(world, "Sold")[1].args[2], 49)
		world:leave(player)
		world:step(1)

		local flows, spent, earned = {}, 0, 0
		for _, entry in world.analytics do
			if entry.kind == "economy" then
				local flow, currency, amount, balance, kind, what = table.unpack(entry.args)
				expect.equal(currency, "Coins")
				expect.truthy(amount >= 1 and amount % 1 == 0 and balance >= 0 and balance % 1 == 0)
				expect.equal(type(kind), "string")
				flows[what] = true
				if flow.Name == "Sink" then spent += amount else earned += amount end
			end
			for _, value in entry.args do
				local text = tostring(value)
				if type(value) == "table" then
					for key, field in value do
						expect.truthy(tostring(key):find("^CustomField0[123]$"), "Roblox ignores any other field")
						expect.equal(type(field), "string")
						text ..= field
					end
				end
				expect.falsy(text:find("Ava") or text:find("777"), `something personal: {text}`)
			end
		end
		expect.equal(spent, 100)
		expect.truthy(earned >= 1000 and flows.Blob and flows.StarterPack and flows["CarrySlots 1"])
	end)

	test("opening and closing the shop all day is counted now and then", function()
		local world = server()
		local player = join(world, { runClient = false })
		for _ = 1, 100 do
			world:fire(player, world.Remotes.get("OpenedShop"), "junk")
			world:step(0.2)
		end
		expect.equal(#custom(world, "ShopOpened"), 1)
		world:step(31)
		world:fire(player, world.Remotes.get("OpenedShop"))
		world:step(0.2)
		expect.equal(#custom(world, "ShopOpened"), 2)
	end)

	test("a broken dashboard does no harm, and a busy one is not flooded", function()
		local world = server()
		world.analyticsFailure = true
		local player = join(world, { runClient = false })
		give(world, player, { Growth = 0, Coins = 500 })
		world:fire(player, world.Remotes.get("Buy"), "CarrySlots", 1)
		world:step(0.3)
		expect.equal(world.PlayerData.get(player).Upgrades.CarrySlots, 1)
		expect.equal(step(world, player), UPGRADE)
		world:assertClean()
		world.analyticsFailure = nil
		local BlobService = world:asServer(function() return world:requireModule(world.server.Services.BlobService) end)
		world:step(61)
		local before = #world.analytics
		world:asServer(function()
			for _ = 1, 1000 do BlobService.sizedUp:fire(actor(world, player), 1, 2, "Plain") end
		end)
		expect.truthy(#world.analytics - before <= 100, `{#world.analytics - before} at once`)
		world:step(61)
		world:asServer(function() BlobService.sizedUp:fire(actor(world, player), 1, 2, "Plain") end)
		expect.truthy(#world.analytics > before + 99, "a new minute")
	end)
end
