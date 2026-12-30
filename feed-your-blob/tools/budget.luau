--!nonstrict
-- Prints how many things change on one player's screen per frame. Usage: lune run tools/budget [lines]
local process = require("@lune/process")
local Budget = require("../tests/engine/budget")
local Play = require("../tests/engine/play")

local lines = tonumber(process.args[1]) or 0
local world, me = Budget.server()
for _, place in Budget.places do
	Play.stand(world, me, place.At(world, me))
	if place.Awake then
		world:asServer(function() world:requireModule(world.server.Services.GiantService).wake() end)
	end
	world:step(1.5)
	local total, same, list = Budget.measure(world, me)
	print(string.format("%-30s %6.1f sets per frame, %6.1f of them for nothing", place.Name, total, same))
	for index = 1, math.min(lines, #list) do
		print(string.format("      %6.1f (%5.1f same)  %s", list[index].Sets, list[index].Same, list[index].Name))
	end
end
