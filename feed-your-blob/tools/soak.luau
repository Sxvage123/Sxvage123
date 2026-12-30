--!nonstrict
-- A long, messy evening with six people and cheaters, to find what is broken.
-- Usage: lune run tools/soak [minutes] [seed] [cheaters]
local process = require("@lune/process")
local Soak = require("../tests/engine/soak")

local minutes, seed, cheaters = tonumber(process.args[1]) or 30, tonumber(process.args[2]) or 1, tonumber(process.args[3]) or 1
local started = os.clock()
-- Every seed is a different kind of evening: lost messages, a slow connection, a moody save service.
local result = Soak.run({
	minutes = minutes,
	seed = seed,
	people = 6 - cheaters,
	cheaters = cheaters,
	lose = if seed % 2 == 0 then 0.03 else nil,
	lag = if seed % 3 == 0 then 0.25 else 0.06,
	hiccups = if seed % 4 == 0 then 0.1 else nil,
	log = print,
})
local parts = {}
for name, times in result.count do table.insert(parts, `{times} {name}`) end
table.sort(parts, function(a, b) return a:match("%a+") < b:match("%a+") end)
print(`Seed {seed}, {minutes} minutes in {math.floor(os.clock() - started)} s: ` .. table.concat(parts, ", "))
print(`Most at once: {result.most.drawn} drawn things, {result.most.screen} on the screen, {result.most.queue} waiting. Left at the end: {result.left}. Waiting: {result.queue[1]} -> {result.queue[2]}`)
if #result.problems > 0 then
	print(`{#result.problems} PROBLEMS`)
	process.exit(1)
end
print("No problems.")
