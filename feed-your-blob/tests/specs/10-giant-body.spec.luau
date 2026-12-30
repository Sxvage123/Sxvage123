--!nonstrict
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Play = require("../engine/play")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

return function(test, expect)
	local mod, stand = Play.mod, Play.stand

	local function server(options)
		local world = Play.server(options)
		world.Giant = world:asServer(function() return world:requireModule(world.server.Services.GiantService) end)
		return world
	end
	local function join(world, options)
		options = options or {}
		options.runClient = true
		local player = Play.join(world, options)
		stand(world, player, Vector3.new(0, 0, 60))
		return player
	end
	local function clock(world) return world:service("Workspace"):GetServerTimeNow() end
	local function piece(world, player, model, part) return Play.visuals(world, player):FindFirstChild(model)[part or model] end
	local function slam(world, at, seconds)
		local ground = world.Layout.groundUnder(at + Vector3.new(0, 3, 0))
		world:asServer(function() world.Broadcast.slam(ground, clock(world) + (seconds or 2.2)) end)
		return ground
	end
	local function setMood(world, phase, ends)
		world:asServer(function() world.Broadcast.giant({ Phase = phase, Ends = ends and clock(world) + ends }) end)
	end
	-- How far a lid is turned, in degrees. 0 is wide open.
	local function lid(world, player, letter)
		local rig, head = piece(world, player, "GiantHead", "Lid" .. letter), piece(world, player, "GiantHead", "Head")
		local up = head.CFrame:VectorToObjectSpace(rig.CFrame.UpVector)
		return math.deg(math.acos(math.clamp(up.Y, -1, 1)))
	end
	local PLACES = {
		Vector3.new(0, 0, 60), Vector3.new(112, 0, 90), Vector3.new(-120, 0, 90), Vector3.new(60, 0, -36), Vector3.new(-8, 64, 12),
		Vector3.new(-66, 64, -20), Vector3.new(38, 56, -72), Vector3.new(125, 56, -95), Vector3.new(-95, 56, -76), Vector3.new(-95, 28, -40),
		Vector3.new(-95, 28, -84), Vector3.new(-16, 0, 6), Vector3.new(-40, 0, 14), Vector3.new(34, 0, 0), Vector3.new(118, 28, 0), Vector3.new(118, 0, 0), Vector3.new(-50, 0, -40),
	}

	test("his face shows his mood without any words", function()
		local world = server()
		local player = join(world)
		world:step(2)
		expect.truthy(lid(world, player, "L") > 110 and lid(world, player, "R") > 110, "both eyes shut")
		expect.truthy(piece(world, player, "GiantHead", "Bubble").Transparency < 1, "a bubble on his nose")
		expect.truthy(Play.visuals(world, player):FindFirstChild("Snore"), "Zs")
		setMood(world, "Stirring")
		world:step(2)
		expect.truthy(lid(world, player, "L") < 85 and lid(world, player, "R") > 110, "one eye half open")
		expect.equal(piece(world, player, "GiantHead", "Bubble").Transparency, 1)
		expect.falsy(Play.visuals(world, player):FindFirstChild("Snore"))
		setMood(world, "Awake", 15)
		world:step(0.5)
		expect.truthy(lid(world, player, "L") < 25 and lid(world, player, "R") < 25, "wide awake within half a second")
		setMood(world, "Asleep")
		world:step(1)
		expect.truthy(lid(world, player, "L") > 40, "dozing off")
		world:step(4)
		expect.truthy(lid(world, player, "L") > 110 and Play.visuals(world, player):FindFirstChild("Snore"), "asleep again")
		world:assertClean()
	end)

	test("he breathes: his belly, head and hands move a little, all the time", function()
		local world = server()
		local player = join(world)
		world:step(1)
		local widest, narrowest, highest, lowest = 0, math.huge, -math.huge, math.huge
		for _ = 1, 60 do
			world:step(0.1)
			local belly, head = piece(world, player, "Giant", "Body"), piece(world, player, "GiantHead", "Head")
			widest, narrowest = math.max(widest, belly.Size.X), math.min(narrowest, belly.Size.X)
			highest, lowest = math.max(highest, head.Position.Y), math.min(lowest, head.Position.Y)
		end
		expect.truthy(widest / narrowest > 1.02 and widest / narrowest < 1.08, `belly {widest / narrowest}`)
		expect.truthy(highest - lowest > 0.5 and highest - lowest < 3)
	end)

	test("late joiners find him awake if he is awake", function()
		local world = server()
		local first = join(world)
		world:step(1)
		world:asServer(function() world.Giant.wake() end)
		world:step(2)
		local late = join(world)
		world:step(0.7)
		expect.truthy(lid(world, late, "L") < 25)
		expect.truthy(lid(world, first, "L") < 25)
	end)

	test("the hand is in the circle exactly when the server says, everywhere in the house, with any lag", function()
		for _, lag in { 0, 0.15, 0.4 } do
			local world = server({ lag = lag })
			local player = join(world)
			setMood(world, "Awake", 1000)
			world:step(1)
			local GiantBody = mod(world, player, "Views/GiantBody")
			for _, place in PLACES do
				local ground = slam(world, place)
				world:step(2.2 - 0.35)
				local before = (GiantBody.hand().Position - ground.Position).Magnitude
				expect.truthy(before > 25, `the hand is already at {place}`)
				world:step(0.35 + 0.02)
				expect.near((GiantBody.hand().Position - ground.Position).Magnitude, 0, 0.1, `lag {lag}, {place}`)
				local palm = piece(world, player, "GiantHand", "Hand")
				expect.truthy(palm.CFrame.UpVector:Dot(ground.UpVector) > 0.999, "the palm lies flat on the ground")
				-- Nothing of the hand may stick far out of the circle that players saw.
				local reach = world.Game.Giant.SlamRadius
				expect.truthy(palm.Size.X / 2 < reach and palm.Size.Z / 2 < reach + 1.5, `hand is {palm.Size}`)
				world:step(0.8)
			end
			world:assertClean()
		end
	end)

	test("the hand and arm never jump, not even when slams follow each other or he falls asleep", function()
		local world = server({ lag = 0.1 })
		local player = join(world)
		setMood(world, "Awake", 1000)
		world:step(1)
		local GiantBody = mod(world, player, "Views/GiantBody")
		local last = GiantBody.hand().Position
		local function watch(seconds)
			for _ = 1, seconds * 60 do
				world:step(1 / 60)
				local now = GiantBody.hand().Position
				-- The drop itself is the fastest thing he does: 60 studs in a fifth of a second.
				expect.truthy((now - last).Magnitude < 9, `the hand jumped {(now - last).Magnitude} studs`)
				last = now
			end
		end
		local function breathes()
			local least, most = math.huge, -math.huge
			for _ = 1, 40 do
				world:step(0.1)
				local x = GiantBody.hand().Position.X
				least, most = math.min(least, x), math.max(most, x)
			end
			expect.truthy(most - least > 0.8, "a resting hand goes up and down with his belly")
			last = GiantBody.hand().Position
		end
		for _, place in PLACES do
			slam(world, place)
			watch(3)
		end
		watch(2)
		breathes()
		slam(world, PLACES[1])
		watch(1.6)
		setMood(world, "Asleep", 20)
		watch(2)
		local rest = GiantBody.hand().Position
		watch(4)
		expect.truthy((GiantBody.hand().Position - rest).Magnitude < 3, "back on his belly")
		breathes()
		world:assertClean()
	end)

	test("the arm always connects shoulder, elbow and hand", function()
		local world = server()
		local player = join(world)
		setMood(world, "Awake", 1000)
		world:step(1)
		local palm = piece(world, player, "GiantHand", "Hand")
		local Settings = Play.as(world, player, function() return world:requireModule(world.shared.Config.ClientConfig) end).Giant
		local shoulder = world.Layout.Giant * Settings.Shoulder
		local function ends(name)
			local part = piece(world, player, name, name:gsub("Giant", ""))
			return part.CFrame * Vector3.new(0, 0, part.Size.Z / 2), part.CFrame * Vector3.new(0, 0, -part.Size.Z / 2)
		end
		local onHand = palm.CFrame:PointToObjectSpace(mod(world, player, "Views/GiantBody").hand() * Settings.Wrist)
		expect.truthy(onHand.Z > palm.Size.Z * 0.15 and onHand.Z < palm.Size.Z / 2, "the wrist is at the back of the hand")
		for _, place in PLACES do
			slam(world, place)
			for _ = 1, 10 do
				world:step(0.3)
				local a, b = ends("GiantSleeve")
				local c, d = ends("GiantForearm")
				local wrist = mod(world, player, "Views/GiantBody").hand() * Settings.Wrist
				expect.truthy((a - shoulder).Magnitude < 1, "shoulder")
				expect.truthy((b - c).Magnitude < 1, "elbow")
				expect.truthy((d - wrist).Magnitude < 1, `wrist {(d - wrist).Magnitude}`)
			end
		end
	end)

	test("under tables and in the fridge the hand comes from a side with room for it", function()
		local world = server()
		local player = join(world)
		local GiantBody, Layout = mod(world, player, "Views/GiantBody"), world.Layout
		local sides = 0
		for _, place in PLACES do
			local ground = Layout.groundUnder(place + Vector3.new(0, 3, 0))
			local plan = GiantBody.plan(ground, 0)
			local away = plan.Wait.Position - plan.Aim.Position
			if Layout.isCovered(ground.Position) then
				sides += 1
				expect.truthy(math.abs(away.Y) < 10, `the hand would come through the ceiling at {place}`)
				expect.truthy(plan.Elbow, "needs a planned elbow")
				-- Either there is room for the whole forearm, or it comes along the floor from his feet.
				local clear = Layout.isClear(plan.Aim.Position + Vector3.new(0, 5, 0), plan.Elbow)
				expect.truthy(clear or math.abs(plan.Elbow.X + 72) < 1, `the arm goes through furniture at {place}`)
			else
				expect.truthy(away.Y > 40 and Vector3.new(away.X, 0, away.Z).Magnitude < 1)
			end
		end
		expect.truthy(sides >= 5, `only {sides} covered places`)
		expect.truthy(Layout.isCovered(Vector3.new(118, 0, 0)), "under the ramp")
		expect.falsy(Layout.isCovered(Vector3.new(118, 28, 0)), "on the ramp")
		expect.falsy(Layout.isCovered(Vector3.new(100, 0, 0)), "next to the ramp")
		-- The arm must not go through the table top for places it can reach around.
		local plan = GiantBody.plan(Layout.groundUnder(Vector3.new(0, 3, 30)), 0)
		expect.truthy(Layout.isClear(plan.Aim.Position + Vector3.new(0, 5, 0), plan.Elbow))
		expect.falsy(Layout.isClear(Vector3.new(0, 50, 0), Vector3.new(0, 80, 0)), "through the table")
		expect.truthy(Layout.isClear(Vector3.new(0, 10, 0), Vector3.new(0, 50, 0)))
	end)

	test("his eyes and head turn toward the place he is about to hit", function()
		local world = server()
		local player = join(world)
		setMood(world, "Awake", 1000)
		world:step(1.5)
		for _, place in PLACES do
			slam(world, place)
			world:step(1.4)
			local eye = piece(world, player, "GiantHead", "EyeL")
			local way = place - eye.Position
			local angle = math.deg(math.acos(math.clamp(eye.CFrame.LookVector:Dot(way.Unit), -1, 1)))
			expect.truthy(angle < 30, `looking {math.round(angle)} degrees past {place}`)
			world:step(1.6)
		end
	end)

	test("the invisible blocks fit his real body", function()
		local world = server()
		local player = join(world)
		world:step(1)
		local solids = {}
		for _, solid in world.Layout.Solids do if solid.Name:find("^Giant") then table.insert(solids, solid) end end
		expect.equal(#solids, 3)
		local function inside(point, slack)
			for _, solid in solids do
				local low, high = solid.Min - Vector3.one * slack, solid.Max + Vector3.one * slack
				if point.X > low.X and point.X < high.X and point.Y > low.Y and point.Y < high.Y and point.Z > low.Z and point.Z < high.Z then return true end
			end
			return false
		end
		-- Everything of his that players can reach must be inside a block.
		for _, name in { "Chair", "Legs", "Slippers" } do
			local part = piece(world, player, "Giant", name)
			for x = -1, 1, 2 do for z = -1, 1, 2 do
				local corner = part.CFrame * Vector3.new(x * part.Size.X / 2, -part.Size.Y / 2 + 1, z * part.Size.Z / 2)
				expect.truthy(inside(corner, 1.5), `{name} sticks out at {corner}`)
			end end
		end
		for _, height in { 15, 30, 44 } do
			for _, side in { -9, 9 } do
				expect.truthy(inside(world.Layout.Giant * Vector3.new(side, height, -34), 0), `you could walk through his shin at {height}`)
			end
		end
		-- And no block is much bigger than what you see.
		local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
		for _, name in { "Chair", "Legs", "Slippers", "Body" } do
			local part = piece(world, player, "Giant", name)
			low, high = low:Min(part.Position - Vector3.new(part.Size.Z, part.Size.Y, part.Size.X) / 2), high:Max(part.Position + Vector3.new(part.Size.Z, part.Size.Y, part.Size.X) / 2)
		end
		for _, solid in solids do
			expect.truthy(solid.Min.X > low.X - 2 and solid.Max.X < high.X + 2 and solid.Min.Z > low.Z - 2 and solid.Max.Z < high.Z + 2, solid.Name)
			local block = world:service("Workspace").Map[solid.Name]
			expect.equal(block.Transparency, 1)
			expect.truthy(block.CanCollide)
		end
	end)

	test("the camera only shakes near the hand, stops by itself, and respects reduced motion", function()
		local world = server()
		local player = join(world)
		local Shake = mod(world, player, "Views/Shake")
		expect.equal(Shake.strengthAt(5), 1)
		expect.equal(Shake.strengthAt(500), 0)
		setMood(world, "Awake", 1000)
		world:step(0.5)
		local function biggest(at)
			slam(world, at, 1)
			world:step(1)
			local most = 0
			for _ = 1, 20 do
				world:step(1 / 60)
				most = math.max(most, Play.as(world, player, function() return Shake.offset(world.scheduler.now).Position.Magnitude end))
			end
			world:step(0.3)
			expect.equal(Play.as(world, player, function() return Shake.offset(world.scheduler.now) end), CFrame.identity)
			return most
		end
		local near, far = biggest(Vector3.new(0, 0, 60)), biggest(Vector3.new(118, 56, -90))
		expect.truthy(near > 0.2 and near < 1, `near {near}`)
		expect.truthy(far < near / 2, `far {far}`)
		world.instances.asHarness(function() world:service("GuiService").ReducedMotionEnabled = true end)
		expect.equal(biggest(Vector3.new(0, 0, 60)), 0)
	end)

	test("a long night with him leaves nothing behind", function()
		local world = server()
		local player = join(world)
		world:step(2)
		local function night()
			for round = 1, 3 do
				setMood(world, "Stirring")
				world:step(1)
				setMood(world, "Awake", 15)
				world:step(1)
				for index = 1, 4 do slam(world, PLACES[index + round]) world:step(3) end
				setMood(world, "Asleep", 20)
				world:step(6)
			end
		end
		night()
		local shown, made = #Play.visuals(world, player):GetDescendants(), world.instances.count
		for _ = 1, 4 do night() end
		expect.near(#Play.visuals(world, player):GetDescendants(), shown, 6, "objects on screen")
		expect.truthy(world.instances.count - made < 40, `{world.instances.count - made} new objects in 48 slams`)
		world:assertClean()
	end)

	test("the giant and his effects stay within the budget for phones", function()
		local total = 0
		for _, batch in { "Giant", "Effects" } do
			for name, parts in serde.decode("json", fs.readFile(`art/out/{batch}.json`)) do
				for part, info in parts do
					local triangles = #info.corners / 3
					expect.truthy(triangles <= 6000, `{name}.{part} has {triangles}`)
					total += triangles
				end
			end
		end
		expect.truthy(total <= 42000, `{total} triangles together`)
	end)

	test("slams still warn and hit before his model has loaded, or if it never does", function()
		local world = server()
		world.meshMode = "denied"
		local player = join(world)
		world:asServer(function() world.Giant.wake() end)
		world:asServer(function()
			world:requireModule(world.server.Services.NoiseService).bang(world.Actors.get(player), world:position(player), 30)
		end)
		world:step(8)
		expect.truthy(#world:received(player, "Slam") >= 1)
		expect.truthy(#world:received(player, "Caught") >= 1)
		-- Same thing while nothing is built yet.
		local GiantBody = mod(world, player, "Views/GiantBody")
		local built = GiantBody.isBuilt()
		expect.truthy(built, "gray stand-ins at least")
		expect.truthy(world:service("CollectionService"):HasTag(piece(world, player, "GiantHead", "Head"), "Placeholder"))
		world:assertClean()
	end)
end
