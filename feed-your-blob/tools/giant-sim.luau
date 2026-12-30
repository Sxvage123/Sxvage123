--!nonstrict
-- Prints how often the giant wakes and how many people he catches, for different kinds of groups.
-- Usage: lune run tools/giant-sim [minutes] [Noise.DecayPerSecond=2 ...]
local process = require("@lune/process")
local Bots = require("../tests/engine/bots")

local minutes = tonumber(process.args[1]) or 30
local tune = {}
for index = 2, #process.args do
	local path, value = process.args[index]:match("^([%w.]+)=([%d.]+)$")
	tune[path] = tonumber(value)
end
local function many(style, count) return table.create(count, style) end
local groups = {
	{ "1 careful", many("Careful", 1) },
	{ "1 normal", many("Normal", 1) },
	{ "1 careless", many("Careless", 1) },
	{ "3 normal", many("Normal", 3) },
	{ "6 careful", many("Careful", 6) },
	{ "6 normal", many("Normal", 6) },
	{ "6 careless", many("Careless", 6) },
	{ "5 careful + 1 careless", { "Careful", "Careful", "Careless", "Careful", "Careful", "Careful" } },
	{ "4 normal + 1 careful + 1 careless", { "Normal", "Careful", "Normal", "Careless", "Normal", "Normal" } },
}
print(string.format("%-34s %10s %7s %8s   trips / caught per player per 10 min", "group", "wakes/10m", "awake", "stirring"))
for _, group in groups do
	local result = Bots.play(group[2], minutes, { tune = tune })
	local styles = {}
	for _, bot in result.bots do
		local s = styles[bot.style] or { count = 0, trips = 0, caught = 0, slams = 0 }
		styles[bot.style] = s
		s.count += 1
		s.trips += bot.trips
		s.caught += bot.caught
		s.slams += bot.slams
	end
	local text = {}
	for style, s in styles do
		local per = s.count * minutes / 10
		table.insert(text, string.format("%s %.1f / %.1f (aimed at %.1f)", style, s.trips / per, s.caught / per, s.slams / per))
	end
	print(string.format("%-34s %10.1f %6.0f%% %7.0f%%   %s", group[1], result.perTen, result.awake * 100, result.stirring * 100, table.concat(text, ", ")))
	result.world:assertClean()
end
