--!nonstrict
-- Things that were found broken in the big bug hunt, and a short version of the long, messy evening that
-- found them (tools/soak.luau plays a longer one).
local roblox = require("@lune/roblox")
local Play = require("../engine/play")
local Soak = require("../engine/soak")
local Vector3 = roblox.Vector3

return function(test, expect)
	local mod, stand, give, shopId = Play.mod, Play.stand, Play.give, Play.shopId

	-- Where every blob on this player's screen really is.
	local function blobs(world, viewer)
		local list = {}
		for _, model in Play.modelsNamed(world, viewer, "Blob") do table.insert(list, model.Body.Position) end
		return list
	end
	local function flat(a, b) return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude end

	test("the blob of someone who joins while you are far away stands in its pen, not in the kitchen", function()
		local world = Play.server()
		local me = Play.join(world)
		give(world, me, { Growth = 420 })
		stand(world, me, Vector3.new(-95, 56, -70))
		local other = Play.join(world, { runClient = false })
		world:step(3)
		local home, found = Play.pen(world, other).Center, false
		for _, at in blobs(world, me) do
			expect.truthy(at.Z > 100, `there is a blob in the kitchen, at {at}`)
			found = found or flat(at, home) < 5
		end
		expect.truthy(found, "the new blob is nowhere near its pen")
		world:assertClean()
	end)

	test("what someone paid for keeps its place in line when the one in front leaves", function()
		local world = Play.server({ shop = true })
		local people = {}
		for index = 1, 3 do people[index] = Play.join(world, { runClient = false }) end
		local first, second, third = table.unpack(people)
		local function owed(player) return world.PlayerData.get(player).Owed.WakeGiant or 0 end
		-- Nobody is in the house, so waking him would be a waste. All three wait in line.
		for _, player in people do
			world:buyProduct(player, shopId(world, "WakeGiant"))
			world:step(0.2)
			expect.equal(owed(player), 1)
		end
		-- In one and the same moment the first one leaves and somebody goes in.
		world:leave(first)
		world:teleport(second, Vector3.new(0, 3, 60))
		world:step(1)
		expect.equal(owed(second), 0, "it was the second one's turn")
		expect.equal(owed(third), 1)
		-- He can be woken again after a while.
		for _ = 1, 64 do
			world:step(5, 1 / 10)
			world:teleport(second, Vector3.new(0, 3, 60))
		end
		expect.equal(owed(third), 0, "the third one paid, and was forgotten")
		world:assertClean()
	end)

	test("tears and thought bubbles of a far away blob are not left lying around", function()
		local world = Play.server()
		local me = Play.join(world)
		give(world, me, { Growth = 420 })
		stand(world, me, Vector3.new(-95, 56, -70))
		Play.join(world, { runClient = false })
		world:step(3)
		for _, name in { "Tear", "Bubble", "SadFace", "Food_Fry" } do
			for _, model in Play.modelsNamed(world, me, name) do
				local part = model:GetChildren()[1]
				expect.truthy(name == "Food_Fry" and part.Position.Z < 95 or part.Position.Z > 100, `{name} is at {part.Position}`)
			end
		end
		world:assertClean()
	end)

	test("a new hat goes on the blob's head even when nobody is near", function()
		local world = Play.server({ shop = true })
		local me = Play.join(world)
		give(world, me, { Growth = 420 })
		local other = Play.join(world, { runClient = false })
		give(world, other, { Growth = 420 })
		stand(world, me, Vector3.new(-95, 56, -70))
		world:step(2)
		world:buyPass(other, shopId(world, "ChefHat"))
		world:step(2)
		local hats = Play.modelsNamed(world, me, "Hat_Chef")
		expect.equal(#hats, 1)
		local at = hats[1]:GetChildren()[1].Position
		expect.truthy(flat(at, Play.pen(world, other).Center) < 5, `the hat is at {at}`)
		world:assertClean()
	end)

	test("food behind someone is only drawn while their avatar is there", function()
		local world = Play.server()
		local me, other = Play.join(world), Play.join(world, { runClient = false })
		local spot = Play.goTo(world, other, "Floor")
		stand(world, me, world.Layout.Spots[spot].Position)
		world:fire(other, world.Remotes.get("Grab"), spot)
		world:step(1)
		local trail = Play.as(world, me, function() return mod(world, me, "Views/CarryView").trail(Play.actor(world, other).Pen) end)
		expect.equal(#trail, 1)
		expect.truthy(trail[1].Rig.Model.Parent, "it floats behind them")
		-- Roblox takes far away avatars out of the world on small phones.
		local character = other.Character
		world.instances.asHarness(function() character.Parent = nil character.HumanoidRootPart.Parent = nil end)
		world:step(0.5)
		expect.falsy(trail[1].Rig.Model.Parent, "food hangs in the air with nobody there")
		world:assertClean()
	end)

	test("the giant shows up in one piece, never as a pile in the middle of the kitchen", function()
		local world = Play.server()
		local me = world:join({ runClient = true })
		local seen = 0
		for _ = 1, 90 do
			world:step(1 / 30)
			for _, name in { "Giant", "GiantHead", "GiantHand", "GiantLeftHand", "GiantForearm", "GiantSleeve", "GiantElbow" } do
				for _, model in Play.modelsNamed(world, me, name) do
					seen += 1
					local at = model:GetChildren()[1].Position
					expect.truthy(at.X < -40, `{name} is at {at}`)
				end
			end
		end
		expect.truthy(seen > 100, "there was no giant")
		world:assertClean()
	end)

	-- Short, but still a bit of everything. `lune run tools/soak 45 7` plays a whole evening.
	test("three people who press everything and a cheater cannot break anything in a few minutes", function()
		local result = Soak.run({ minutes = 4, seed = 5, people = 3, cheaters = 1, lose = 0.3, lag = 0.1, start = { 14990, 420, 0 } })
		expect.equal(#result.problems, 0, table.concat(result.problems, "\n"))
		for name, least in { joins = 4, grabs = 6, feeds = 1, taps = 20, keys = 30, nonsense = 1000, looks = 2 } do
			expect.truthy(result.count[name] >= least, `only {result.count[name]} {name}: this evening was too quiet to prove anything`)
		end
	end)
end
