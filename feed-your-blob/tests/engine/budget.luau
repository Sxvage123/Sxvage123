--!nonstrict
-- Counts how much one player's screen changes per frame, with a full server and a lot going on.
local roblox = require("@lune/roblox")
local Play = require("./play")
local Vector3 = roblox.Vector3

local Budget = {}

local FRAMES = 60

-- Six players: big blobs in every form with hats, everyone carrying food.
function Budget.server()
	local world = Play.server({ shop = true })
	local me = Play.join(world, { screen = "Phone" })
	local forms = { "Fire", "Frost", "Gold", "Toxic", "Plain", "Fire" }
	local players = { me }
	for index = 2, 6 do players[index] = Play.join(world, { runClient = false }) end
	for index, player in players do
		Play.give(world, player, { Growth = 900 * index, Form = forms[index], CarrySlots = 3, Trophies = 3, Coins = 5000 })
		world:asServer(function()
			for food = 1, 4 do table.insert(world.Actors.get(player).Carry, { Food = food, Spot = 1 }) end
			world.Broadcast.carry(world.Actors.get(player))
		end)
		if index > 1 then Play.stand(world, player, Vector3.new(index * 6 - 20, 0, 70)) end
	end
	world:step(4)
	return world, me, players
end

-- Sets per frame in total, how many of those changed nothing, and the list from big to small.
function Budget.measure(world, player)
	local sets = {}
	world.instances.sets = sets
	for _ = 1, FRAMES do world:step(1 / 60) end
	world.instances.sets = nil
	local total, same, list = 0, 0, {}
	for name, entry in sets do
		total += entry.Sets
		same += entry.Same
		table.insert(list, { Name = name, Sets = entry.Sets / FRAMES, Same = entry.Same / FRAMES })
	end
	table.sort(list, function(a, b) return a.Sets > b.Sets end)
	return total / FRAMES, same / FRAMES, list
end

Budget.places = {
	{ Name = "at home, by the blobs", At = function(world, player) return Play.pen(world, player).Spawn end },
	{ Name = "in the kitchen", At = function() return Vector3.new(20, 0, 60) end },
	{ Name = "on the countertop", At = function() return Vector3.new(60, 56, -70) end },
	{ Name = "in the kitchen, giant awake", At = function() return Vector3.new(20, 0, 60) end, Awake = true },
}

return Budget
