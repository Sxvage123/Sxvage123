--!nonstrict
-- Whole servers of pretend people, playing real trips. These numbers are how the game feels.
-- See tools/giant-sim.luau for the full table.
local Bots = require("../engine/bots")

return function(test, expect)
	local function per(result, style, key)
		local total, count = 0, 0
		for _, bot in result.bots do
			if bot.style == style then
				total += bot[key]
				count += 1
			end
		end
		return total / count / 12 * 10
	end
	local function show(result)
		return string.format("%.1f wakes per 10 min, awake %d%%, stirring %d%%", result.perTen, result.awake * 100, result.stirring * 100)
	end
	local function play(styles) return Bots.play(styles, 12) end

	test("six careful players are never woken up on, and still make plenty of trips", function()
		local result = play({ "Careful", "Careful", "Careful", "Careful", "Careful", "Careful" })
		expect.equal(result.wakes, 0, show(result))
		expect.truthy(result.stirring < 0.4, show(result))
		expect.truthy(per(result, "Careful", "trips") >= 7, `only {per(result, "Careful", "trips")} trips`)
		result.world:assertClean()
	end)

	test("one careless player alone wakes him now and then", function()
		local result = play({ "Careless" })
		expect.truthy(result.perTen >= 2 and result.perTen <= 9, show(result))
		result.world:assertClean()
	end)

	test("six careless players wake him often, but he sleeps most of the time", function()
		local result = play({ "Careless", "Careless", "Careless", "Careless", "Careless", "Careless" })
		expect.truthy(result.perTen >= 8 and result.perTen <= 15, show(result))
		expect.truthy(result.awake < 0.4, show(result))
		expect.truthy(per(result, "Careless", "caught") > 0.3, "being careless must cost something")
		expect.truthy(per(result, "Careless", "trips") > 8, "and still be playable")
		result.world:assertClean()
	end)

	test("one careless player does not ruin it for five careful ones", function()
		local result = play({ "Careful", "Careful", "Careless", "Careful", "Careful", "Careful" })
		expect.truthy(result.perTen <= 6, show(result))
		expect.truthy(per(result, "Careful", "caught") <= 0.4, `careful players caught {per(result, "Careful", "caught")} times`)
		expect.truthy(per(result, "Careful", "trips") >= 5, `only {per(result, "Careful", "trips")} trips`)
		result.world:assertClean()
	end)

	test("a mixed server is lively without being stressful", function()
		local result = play({ "Normal", "Careful", "Normal", "Careless", "Normal", "Normal" })
		expect.truthy(result.perTen <= 9 and result.awake < 0.25, show(result))
		expect.truthy(per(result, "Normal", "trips") >= 7, `only {per(result, "Normal", "trips")} trips`)
		result.world:assertClean()
	end)
end
