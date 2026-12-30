--!nonstrict
-- Pretend people who play real trips on the real server, to measure how the game feels before
-- anyone has played it. They react late, like humans, and see everything a little delayed.
local roblox = require("@lune/roblox")
local Play = require("./play")
local Vector3 = roblox.Vector3

local Bots = {}

-- in, out: chance to sprint on the way in and out. heed: chance to quiet down when he stirs.
-- reaction: seconds to notice a warning circle. miss: chance to not notice it at all.
Bots.Styles = {
	Careful = { In = 0, Out = 0.1, Heed = 1, Reaction = 0.45, Miss = 0.02, Sneaky = true },
	Normal = { In = 0.3, Out = 0.5, Heed = 0.6, Reaction = 0.55, Miss = 0.1 },
	Careless = { In = 1, Out = 1, Heed = 0, Reaction = 0.7, Miss = 0.3, Drops = 0.3 },
}
local FRAME = 1 / 10

function Bots.start(world, player, styleName, room, options)
	options = options or {}
	local style = Bots.Styles[styleName]
	local actor = Play.actor(world, player)
	local remotes, task = world.Remotes, world.task
	local lag = options.lag or 0.1
	local bot = { player = player, style = styleName, trips = 0, caught = 0, slams = 0, dodged = 0, tripSeconds = 0, moving = 0 }
	local seed = player.UserId * 7919 + 13
	local function roll()
		seed = (seed * 16807) % 2147483647
		return seed / 2147483647
	end
	local mode = "Walk"
	local function setMode(new)
		if mode ~= new then
			mode = new
			world:fire(player, remotes.get("SetMode"), new)
		end
	end
	local circle, noticeAt
	Play.as(world, player, function()
		remotes.get("Slam").OnClientEvent:Connect(function(at)
			circle, noticeAt = at, if roll() < style.Miss then math.huge else world.scheduler.now + lag * 2 + style.Reaction
			local offset = at:PointToObjectSpace(world:position(player))
			if offset.X ^ 2 + offset.Z ^ 2 < 12 ^ 2 and math.abs(offset.Y) < 14 then bot.slams += 1 end
			local mine = at
			task.delay(world.Game.Giant.WarningSeconds + 0.5, function() if circle == mine then circle = nil end end)
		end)
		remotes.get("Caught").OnClientEvent:Connect(function(pen)
			if pen == actor.Pen then
				bot.caught += 1
				bot.wasCaught = true
			end
		end)
	end)
	local function phase()
		local list = world:received(player, "Giant")
		return if #list > 0 then list[#list][1].Phase else "Asleep"
	end
	local heeding = false
	-- Walks in a straight line. Returns false if the giant ended this trip.
	local function walk(target, wish)
		target += Vector3.new(0, 3, 0)
		while true do
			if bot.wasCaught or not player.Parent or not player.Character then return false end
			local here = world:position(player)
			local now = phase()
			if now == "Asleep" then heeding = false end
			if now ~= "Asleep" and not heeding and roll() < style.Heed * FRAME * 2 then heeding = true end
			local step = target - here
			if circle and world.scheduler.now >= noticeAt then
				local offset = here - circle.Position
				local flat = Vector3.new(offset.X, 0, offset.Z)
				local toward = offset + (if step.Magnitude > 0 then step.Unit * 8 else step)
				if math.abs(offset.Y) < 16 and flat.Magnitude >= 13 and Vector3.new(toward.X, 0, toward.Z).Magnitude < 13 then
					-- It is right in front of them: stop and let it land.
					task.wait(FRAME)
					continue
				end
				if flat.Magnitude < 13 and math.abs(offset.Y) < 16 then
					-- Straight out, whichever way is closest.
					setMode("Sprint")
					step = if flat.Magnitude > 0.5 then flat.Unit * 20 else Vector3.new(20, 0, 0)
					step = if world.Layout.isInside(here + step) then step else Vector3.new(-step.Z, 0, step.X)
				end
			elseif now == "Awake" then
				setMode(if style.Sneaky then "Sneak" else "Walk")
			elseif heeding then
				setMode("Sneak")
			else
				setMode(wish)
			end
			local stride = player.Character.Humanoid.WalkSpeed * FRAME
			bot.moving += FRAME
			if step.Magnitude <= stride then
				world:teleport(player, target)
				task.wait(FRAME)
				return true
			end
			world:teleport(player, here + step.Unit * stride)
			task.wait(FRAME)
		end
	end
	local function spotIn()
		local open = {}
		for index, spot in world.Layout.Spots do
			if spot.Room == room and world.FoodService.foodAt(index) then table.insert(open, index) end
		end
		return open[math.max(1, math.ceil(roll() * #open))]
	end
	local function trip()
		local route = world.Layout.Routes[room]
		local wishIn = if roll() < style.In then "Sprint" else "Walk"
		local wishOut = if roll() < style.Out then "Sprint" else "Walk"
		for _, point in route do
			if not walk(point, wishIn) then return end
		end
		for _ = 1, options.slots or 2 do
			local spot = spotIn()
			if spot then
				if not walk(world.Layout.Spots[spot].Position, if style.Sneaky then "Walk" else wishIn) then return end
				world:fire(player, remotes.get("Grab"), spot)
				task.wait(0.4 + roll() * 0.8)
				if style.Drops and roll() < style.Drops then world:fire(player, remotes.get("Drop")) end
			end
		end
		for index = #route, 1, -1 do
			if not walk(route[index], wishOut) then return end
		end
		if not walk(world.Layout.Pens[actor.Pen].Spawn, wishOut) then return end
		world:fire(player, remotes.get("Feed"))
		bot.trips += 1
	end
	world:asServer(function()
		task.spawn(function()
			task.wait(roll() * 8)
			while player.Parent do
				local began = world.scheduler.now
				trip()
				if bot.wasCaught then
					task.wait(1.5)
					bot.wasCaught = false
				else
					bot.tripSeconds += world.scheduler.now - began
				end
				task.wait(1 + roll() * 3)
			end
		end)
	end)
	return bot
end

-- Lets a group play and counts what happened. `styles` is a list of style names.
function Bots.play(styles, minutes, options)
	options = options or {}
	local world = Play.server({ lag = options.lag or 0.1 })
	local Giant = world:asServer(function() return world:requireModule(world.server.Services.GiantService) end)
	for path, value in options.tune or {} do
		local group, key = path:match("(%w+)%.(%w+)")
		assert(world.Game[group][key] ~= nil, path)
		world.Game[group][key] = value
	end
	local result = { wakes = 0, awake = 0, stirring = 0, bots = {}, world = world }
	world:asServer(function()
		Giant.woke:connect(function() result.wakes += 1 end)
	end)
	local rooms = options.rooms or { "Floor", "Counter", "Fridge", "Table" }
	for index, style in styles do
		local player = Play.join(world, { runClient = false })
		Play.give(world, player, { Growth = 2500 + index, CarrySlots = 5 })
		result.bots[index] = Bots.start(world, player, style, rooms[(index - 1) % #rooms + 1], options)
	end
	local seconds = minutes * 60
	for _ = 1, seconds * 2 do
		world:step(0.5, 1 / 20)
		local phase = Giant.phase()
		if phase == "Awake" then result.awake += 0.5 elseif phase == "Stirring" then result.stirring += 0.5 end
	end
	result.awake /= seconds
	result.stirring /= seconds
	result.perTen = result.wakes / minutes * 10
	return result
end

return Bots
