--!nonstrict
local World = require("../engine/world")

return function(test, expect)
	local world = World.new():boot()
	local function load(path)
		return world:asServer(function()
			local at = world.shared
			for name in path:gmatch("[^/]+") do
				at = at[name]
			end
			return world:requireModule(at)
		end)
	end
	local Economy, Format = load("Logic/Economy"), load("Logic/Format")
	local Game, Food, BlobConfig = load("Config/GameConfig"), load("Config/FoodConfig"), load("Config/BlobConfig")

	test("config is consistent", function()
		for index = 2, #BlobConfig.Sizes do
			local now, before = BlobConfig.Sizes[index], BlobConfig.Sizes[index - 1]
			expect.truthy(now.Growth > before.Growth and now.Income > before.Income and now.Scale > before.Scale, `size {index}`)
		end
		for _, kind in { "CarrySlots", "SoftShoes", "BiggerPen" } do
			for level = 2, #Game.Upgrades[kind] do
				expect.truthy(Game.Upgrades[kind][level] > Game.Upgrades[kind][level - 1], kind)
			end
		end
		local rooms, seen, forms = {}, {}, {}
		for _, room in Game.Rooms do rooms[room.Id] = { room = room, count = 0 } end
		for _, form in BlobConfig.Forms do forms[form.Id] = true end
		expect.equal(#Food.List, 16)
		for _, food in Food.List do
			local entry = rooms[food.Room]
			expect.truthy(entry, `{food.Id} has no room`)
			entry.count += 1
			expect.falsy(seen[food.Id], `duplicate {food.Id}`)
			seen[food.Id] = true
			expect.truthy(food.Growth >= entry.room.GrowthMin and food.Growth <= entry.room.GrowthMax, `{food.Id} growth is outside its room's range`)
			expect.truthy(food.Length > 0 and food.Weight > 0)
			if food.Type then expect.truthy(forms[food.Type], `{food.Type} has no form`) end
		end
		for id, entry in rooms do expect.equal(entry.count, 4, id) end
		-- Every form except Plain must be reachable through some food.
		for id in forms do
			local reachable = id == "Plain"
			for _, food in Food.List do reachable = reachable or food.Type == id end
			expect.truthy(reachable, `{id} can never happen`)
		end
		expect.equal(#Game.Offline.HoursByPenLevel, #Game.Upgrades.BiggerPen + 1)
	end)

	test("golden eggs are about 5% of table food", function()
		local total, egg = 0, 0
		for _, food in Food.List do
			if food.Room == "Table" then
				total += food.Weight
				if food.Id == "GoldenEgg" then egg = food.Weight end
			end
		end
		expect.near(egg / total, 0.05, 0.005)
	end)

	test("the very first bite of any floor food reaches size 2", function()
		for _, food in Food.List do
			if food.Room == "Floor" then
				local result = Economy.feed(Economy.newBlob(), food.Id)
				expect.equal(result.SizeAfter, 2, food.Id)
			end
		end
	end)

	test("sizes change exactly on the threshold", function()
		for index, stage in BlobConfig.Sizes do
			expect.equal(Economy.sizeFor(stage.Growth), index)
			if index > 1 then expect.equal(Economy.sizeFor(stage.Growth - 1), index - 1) end
		end
		expect.equal(Economy.sizeFor(1e12), 10)
		expect.equal(Economy.progress(0), 0)
		expect.near(Economy.progress(9), 0.5)
		expect.equal(Economy.progress(1e12), 1)
	end)

	test("forms follow the most-eaten type, with fair ties", function()
		expect.equal(Economy.formFor({}), "Plain")
		expect.equal(Economy.formFor({ Fire = 28, Toxic = 10 }), "Fire")
		expect.equal(Economy.formFor({ Fire = 10, Toxic = 10 }), "Fire", "ties go to the rarer form")
		expect.equal(Economy.formFor({ Gold = 5, Frost = 5, Fire = 5 }), "Gold")
		expect.equal(Economy.formFor({ Nonsense = 999 }), "Plain")
	end)

	test("form only changes on a size-up from size 5", function()
		local blob = Economy.newBlob()
		for _ = 1, 3 do Economy.feed(blob, "MoldyCheese") end
		expect.equal(blob.Form, "Plain", "size 3 is too small to change")
		while Economy.sizeFor(blob.Growth) < 5 do Economy.feed(blob, "Chili") end
		expect.equal(blob.Form, "Fire")
		Economy.feed(blob, "IceCream")
		Economy.feed(blob, "IceCream")
		Economy.feed(blob, "IceCream")
		expect.equal(blob.Form, "Fire", "no size-up yet, so no change")
		while Economy.sizeFor(blob.Growth) < 6 do Economy.feed(blob, "IceCream") end
		expect.equal(blob.Form, "Frost")
	end)

	test("feeding junk changes nothing", function()
		local blob = Economy.newBlob()
		expect.equal(Economy.feed(blob, "Sock"), nil)
		expect.equal(blob.Growth, 0)
	end)

	test("income stacks form, trophies and the 2x pass", function()
		local blob = { Growth = 150, Form = "Fire", Eaten = {} }
		expect.near(Economy.incomePerSecond(blob, 0, false), 18.75)
		expect.near(Economy.incomePerSecond(blob, 2, false), 28.125)
		expect.near(Economy.incomePerSecond(blob, 2, true), 56.25)
		blob.Form = "SomethingOld"
		expect.near(Economy.incomePerSecond(blob, 0, false), 15, nil, "unknown forms count as Plain")
	end)

	test("rooms unlock at the right size", function()
		expect.truthy(Economy.isRoomUnlocked("Floor", 1))
		expect.falsy(Economy.isRoomUnlocked("Counter", 2))
		expect.truthy(Economy.isRoomUnlocked("Counter", 3))
		expect.falsy(Economy.isRoomUnlocked("Table", 7))
		expect.falsy(Economy.isRoomUnlocked("Attic", 10))
	end)

	test("upgrades cost what they should and then stop", function()
		expect.equal(Economy.upgradeCost("CarrySlots", 0), 100)
		expect.equal(Economy.upgradeCost("CarrySlots", 4), 150000)
		expect.equal(Economy.upgradeCost("CarrySlots", 5), nil)
		expect.equal(Economy.upgradeCost("SoftShoesNoiseCutPerLevel", 0), nil)
		expect.equal(Economy.upgradeCost("Nope", 0), nil)
		expect.equal(Economy.carrySlots(5, 2), 8)
	end)

	test("noise: sneaking is silent, one walker is safe, one sprinter is not", function()
		local decay = Game.Noise.DecayPerSecond
		expect.equal(Economy.movementNoise("Sneak", true, 0), 0)
		expect.truthy(Economy.movementNoise("Walk", true, 0) < decay)
		expect.truthy(Economy.movementNoise("Sprint", false, 0) > decay)
		expect.truthy(6 * Economy.movementNoise("Walk", false, 0) > decay, "a full server walking should matter")
		expect.near(Economy.movementNoise("Sprint", true, 5), 4)
		expect.equal(Economy.speedFor("Sprint", true), 19.5)
	end)

	test("offline earnings are capped, halved and never negative", function()
		expect.equal(Economy.offlineEarnings(30, 0, 100), 0)
		expect.equal(Economy.offlineEarnings(600, 0, 10), 3000)
		expect.equal(Economy.offlineEarnings(1e9, 0, 10), 18000)
		expect.equal(Economy.offlineEarnings(1e9, 3, 10), 144000)
		expect.equal(Economy.offlineEarnings(1e9, 99, 10), 144000)
		expect.equal(Economy.offlineEarnings(-500, 3, 10), 0)
		expect.equal(Economy.offlineEarnings(0 / 0, 3, 10), 0)
	end)

	test("numbers fit on small screens and never round up", function()
		local cases = { [0] = "0", [999] = "999", [1000] = "1K", [1999] = "1.9K", [35000] = "35K", [999999] = "999K", [4550000] = "4.5M", [-1500] = "-1.5K" }
		for value, want in cases do expect.equal(Format.short(value), want) end
		expect.equal(Format.short(0 / 0), "0")
		expect.equal(Format.time(59), "59s")
		expect.equal(Format.time(61), "1m 1s")
		expect.equal(Format.time(7260), "2h 1m")
	end)

	-- Seconds for a round trip, measured on the real map: walk in along the usual route, then hop
	-- down and run straight back out. People also stop, look around and sneak, so add 40%.
	local function tripTimes()
		local Layout = load("Config/LayoutConfig")
		local walk = Game.Movement.Walk.Speed
		local yard = Layout.PenDistance - Game.Carry.FeedDistance
		local trips = {}
		for room, points in Layout.Routes do
			local inward = yard
			for index = 2, #points do inward += (points[index] - points[index - 1]).Magnitude end
			local last, door = points[#points], points[1]
			local outward = yard + math.sqrt((last.X - door.X) ^ 2 + (last.Z - door.Z) ^ 2) + last.Y / 4
			trips[room] = (inward + outward) / walk * 1.4
		end
		print(string.format("      trips: floor %.0fs, counter %.0fs, fridge %.0fs, table %.0fs", trips.Floor, trips.Counter, trips.Fridge, trips.Table))
		expect.truthy(trips.Floor < 35 and trips.Table < 95, "trips are too long")
		return trips
	end

	-- Whole-game pacing, played by 240 pretend players of different skill.
	test("pacing: 240 simulated players", function()
		local TRIP = tripTimes()
		local pools = {}
		for _, food in Food.List do
			pools[food.Room] = pools[food.Room] or {}
			table.insert(pools[food.Room], food)
		end
		local function pick(rng, room)
			local total = 0
			for _, food in pools[room] do total += food.Weight end
			local roll = rng() * total
			for _, food in pools[room] do
				roll -= food.Weight
				if roll <= 0 then return food end
			end
			return pools[room][1]
		end
		local function play(seed, skill)
			local state = seed * 7919 + 17
			local function rng()
				state = (state * 1103515245 + 12345) % 2147483648
				return state / 2147483648
			end
			local blob, clock, coins, slotLevel, secondSlotAt = Economy.newBlob(), 0, 0, 0, nil
			while Economy.sizeFor(blob.Growth) < Economy.MaxSize do
				local size = Economy.sizeFor(blob.Growth)
				local room = "Floor"
				for _, candidate in Game.Rooms do
					if Economy.isRoomUnlocked(candidate.Id, size) then room = candidate.Id end
				end
				local slots = Economy.carrySlots(slotLevel, 0)
				local trip = (TRIP[room] + slots * 5) * skill.slow
				clock += trip
				coins += trip * Economy.incomePerSecond(blob, 0, false)
				if rng() > skill.caught or room == "Floor" and clock < 120 then
					for _ = 1, slots do Economy.feed(blob, pick(rng, room).Id) end
				end
				local cost = Economy.upgradeCost("CarrySlots", slotLevel)
				if cost and coins >= cost then
					coins -= cost
					slotLevel += 1
					secondSlotAt = secondSlotAt or clock
				end
			end
			return clock / 60, secondSlotAt / 60
		end
		local skills = {
			{ name = "high", slow = 1, caught = 0.05 },
			{ name = "average", slow = 1.25, caught = 0.15 },
			{ name = "low", slow = 1.6, caught = 0.3 },
		}
		local medians = {}
		for _, skill in skills do
			local finish, slot = {}, {}
			for seed = 1, 80 do
				local minutes, slotMinutes = play(seed, skill)
				table.insert(finish, minutes)
				table.insert(slot, slotMinutes)
			end
			table.sort(finish)
			table.sort(slot)
			medians[skill.name] = finish[40]
			print(string.format("      %-8s breakout %d min (range %d-%d), second slot at %.1f min", skill.name, finish[40], finish[4], finish[77], slot[40]))
			expect.truthy(slot[40] < 3.5, `{skill.name}: second slot takes too long`)
		end
		expect.truthy(medians.average >= 45 and medians.average <= 70, `average breakout is {medians.average} minutes`)
		expect.truthy(medians.low <= 110, `low skill breakout is {medians.low} minutes`)
	end)
end
