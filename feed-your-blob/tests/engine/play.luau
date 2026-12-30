--!nonstrict
-- Shared shortcuts for tests that play the game: join, stand somewhere, press things, look around.
local roblox = require("@lune/roblox")
local World = require("./world")
local Vector3 = roblox.Vector3

local Play = {}

function Play.server(options)
	local world = World.new(options):boot()
	local function load(at) return world:asServer(function() return world:requireModule(at) end) end
	world.Layout = load(world.shared.Config.LayoutConfig)
	world.Food = load(world.shared.Config.FoodConfig)
	world.Game = load(world.shared.Config.GameConfig)
	world.Remotes = load(world.shared.Remotes)
	world.PlayerData = load(world.server.Data)
	world.Actors = load(world.server.Services.Actors)
	world.Broadcast = load(world.server.Services.Broadcast)
	world.FoodService = load(world.server.Services.FoodService)
	return world
end
-- The number of a shop item, in a world with `shop = true`.
function Play.shopId(world, name)
	local Shop = world:asServer(function() return world:requireModule(world.shared.Logic.Shop) end)
	return Shop.item(name).RobloxId
end
-- One of the player's own client modules, such as Play.mod(world, player, "Views/FoodView").
function Play.mod(world, player, path)
	return world:asContext(world.clients[player].context, function()
		local at = world.client
		for name in path:gmatch("[^/]+") do at = at[name] end
		return world:requireModule(at)
	end)
end
function Play.as(world, player, fn) return world:asContext(world.clients[player].context, fn) end
function Play.join(world, options)
	options = options or {}
	if options.runClient == nil then options.runClient = true end
	local player = world:join(options)
	world:step(1.5)
	if options.runClient then
		-- New players first see their crying blob, for a few seconds.
		local Cutscene = Play.mod(world, player, "Views/Cutscene")
		while Cutscene.eye do world:step(0.1) end
	end
	return player
end
function Play.actor(world, player) return world.Actors.get(player) end
function Play.pen(world, player) return world.Layout.Pens[Play.actor(world, player).Pen] end
function Play.stand(world, player, position)
	world:teleport(player, position + Vector3.new(0, 3, 0))
	world.Actors.forgetTravel(Play.actor(world, player))
	world:step(0.3)
end
function Play.give(world, player, changes)
	local data = world.PlayerData.get(player)
	world:asServer(function()
		data.Blob.Growth = changes.Growth or data.Blob.Growth
		data.Blob.Form = changes.Form or data.Blob.Form
		data.Coins = changes.Coins or data.Coins
		data.Upgrades.CarrySlots = changes.CarrySlots or data.Upgrades.CarrySlots
		data.Upgrades.SoftShoes = changes.SoftShoes or data.Upgrades.SoftShoes
		data.Upgrades.BiggerPen = changes.BiggerPen or data.Upgrades.BiggerPen
		data.Trophies = changes.Trophies or data.Trophies
		data.Book = changes.Book or data.Book
		-- Whoever has a blob this big knows their way around, unless a test says otherwise.
		data.Tutorial = changes.Tutorial or (if (changes.Growth or 0) >= 15 then #world.Game.Tutorial.Steps else data.Tutorial)
		world.Broadcast.pen(Play.actor(world, player))
		world.Broadcast.me(player)
	end)
	world:step(0.5)
end
function Play.spotIn(world, room, skip)
	for index, spot in world.Layout.Spots do
		if spot.Room == room and index ~= skip and world:asServer(function() return world.FoodService.foodAt(index) end) then return index end
	end
	return nil
end
function Play.goTo(world, player, room, skip)
	local spot = Play.spotIn(world, room, skip)
	Play.stand(world, player, world.Layout.Spots[spot].Position)
	return spot
end
function Play.hud(player, name) return player.PlayerGui.Hud:FindFirstChild(name, true) end
function Play.visuals(world, player) return Play.as(world, player, Play.mod(world, player, "Views/Pool").folder) end
function Play.modelsNamed(world, player, name)
	local list = {}
	for _, child in Play.visuals(world, player):GetChildren() do
		if child.Name == name then table.insert(list, child) end
	end
	return list
end
function Play.foodName(world, spot) return `Food_{world:asServer(function() return world.FoodService.foodAt(spot) end).Id}` end
function Play.sent(world, name) return world.sent[name] or 0 end
-- Counts what clients ask for, and can swallow it.
function Play.watch(world, ignore)
	world.sent = {}
	for _, name in { "Hello", "SetMode", "Grab", "Drop", "Feed", "Buy", "BreakOut", "Purchase", "Wear" } do
		world.instances.eventOf(world.Remotes.get(name), "OnServerEvent"):Connect(function() world.sent[name] = (world.sent[name] or 0) + 1 end)
	end
end

return Play
