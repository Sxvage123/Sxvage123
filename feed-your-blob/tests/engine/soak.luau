--!nonstrict
-- One long, messy evening on one server. Six people with real screens join, leave in the middle of
-- anything, mash buttons, turn their phones, buy things, get caught and break out, on both kinds of
-- bodies, with lag and lost messages. Cheaters send nonsense and teleport. All the while a second set of
-- books is kept, and after every moment it must match what the server says.
local roblox = require("@lune/roblox")
local Gui = require("./gui")
local Play = require("./play")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local Soak = {}

local TICK = 0.25
local KEYS = { "E", "E", "Q", "U", "B", "P", "LeftShift", "LeftControl", "C", "ButtonX", "ButtonB", "ButtonY", "DPadUp", "DPadDown", "ButtonL2", "ButtonR2" }
local SCREENS = { "SmallPhone", "Phone", "Tablet", "SmallTablet", "Laptop", "Desktop", "Console" }
local REQUESTS = { "Hello", "SetMode", "Grab", "Drop", "Feed", "Buy", "BreakOut", "Purchase", "OpenedShop", "Wear" }
local EVENTS = { "joins", "leaves", "grabs", "feeds", "bites", "drops", "deaths", "caught", "wakes", "breakOuts", "upgrades", "paid", "used", "taps", "keys", "turns", "nonsense", "checks", "looks", "refused" }

local function isNumber(value) return type(value) == "number" and value == value and math.abs(value) < 1e15 end

-- options: seed, minutes, people, cheaters, lag, lose (chance that a request never arrives),
-- hiccups (chance that Roblox's save service says no), start (how big each blob is at first), frame, log
function Soak.run(options)
	local seed = options.seed or 1
	local function roll()
		seed = (seed * 16807) % 2147483647
		return seed / 2147483647
	end
	for _ = 1, 5 do roll() end
	local function chance(share) return roll() < share end
	local function pick(list) return list[math.max(1, math.ceil(roll() * #list))] end

	local world = Play.server({ lag = options.lag or 0.08, shop = true, sounds = true })
	local count, problems = {}, {}
	for _, name in EVENTS do count[name] = 0 end
	local function problem(text)
		if #problems < 20 then
			table.insert(problems, `[{math.floor(world.scheduler.now)}s] {text}`)
			if options.log then options.log("  PROBLEM " .. problems[#problems]) end
		end
	end
	local function service(name) return world:asServer(function() return world:requireModule(world.server.Services[name]) end) end
	local function logic(name) return world:asServer(function() return world:requireModule(world.shared.Logic[name]) end) end
	local Actors, Food, Layout = world.Actors, world.Food, world.Layout
	local Carry, Blob, Giant, Upgrade, Foods, Away = service("CarryService"), service("BlobService"), service("GiantService"), service("UpgradeService"), world.FoodService, service("AwayService")
	local Economy, Shop = logic("Economy"), logic("Shop")
	local remotes = world.Remotes
	if options.lose then
		local loses = {}
		for _, name in REQUESTS do loses[name] = name ~= "Hello" end
		world.loseMessage = function(name) return loses[name] and chance(options.lose) end
	end

	if options.hiccups then
		world.dataStoreFailure = function() return chance(options.hiccups) end
	end

	-- The second set of books, by user, because that is who owns a save.
	local books = {}
	local function bookOf(player)
		local id = player.UserId
		books[id] = books[id] or { Paid = {}, Used = {}, Hand = {}, Name = player.Name }
		return books[id]
	end
	-- Growth, levels and trophies may only change in the places that are watched below.
	local function note(player)
		local data, book = world.PlayerData.get(player), bookOf(player)
		if data then
			book.Data, book.Growth, book.Trophies = data, data.Blob.Growth, data.Trophies
			book.Upgrades, book.Coins = table.clone(data.Upgrades), data.Coins
		end
		return data, book
	end
	local function slotsOf(actor, data) return Economy.carrySlots(data.Upgrades.CarrySlots, Shop.extraSlots(actor.Owned)) end
	local function foodsIn(actor)
		local list = {}
		for index, item in actor.Carry do list[index] = item.Food end
		return list
	end
	local function sameList(a, b)
		if #a ~= #b then return false end
		for index, value in a do if b[index] ~= value then return false end end
		return true
	end

	world:asServer(function()
		local grab = Carry.grab
		Carry.grab = function(actor, spot)
			local before, held = if type(spot) == "number" then Foods.foodAt(spot) else nil, #actor.Carry
			local why = grab(actor, spot)
			if why then
				count.refused += 1
				if #actor.Carry ~= held then problem(`{actor.Player.Name} was told no, and still got food`) end
				return why
			end
			count.grabs += 1
			local data = world.PlayerData.get(actor.Player)
			if not before then problem(`{actor.Player.Name} grabbed food that was not there`) end
			if Foods.foodAt(spot) then problem(`the food on spot {spot} is still there after a grab`) end
			if #actor.Carry ~= held + 1 or #actor.Carry > slotsOf(actor, data) then problem(`{actor.Player.Name} carries {#actor.Carry} of {slotsOf(actor, data)}`) end
			local away = world:position(actor.Player) - Layout.Spots[spot].Position
			if not (Vector3.new(away.X, 0, away.Z).Magnitude < 25) then problem(`{actor.Player.Name} grabbed from {away.Magnitude} studs away`) end
			return nil
		end
		local feed = Blob.feed
		Blob.feed = function(actor)
			local data, book = world.PlayerData.get(actor.Player), bookOf(actor.Player)
			local hand, before = foodsIn(actor), data and data.Blob.Growth
			local why = feed(actor)
			if why then return why end
			local sum = 0
			for _, food in hand do sum += Food.List[food].Growth end
			count.feeds += 1
			count.bites += #hand
			if #hand == 0 or #actor.Carry > 0 then problem("fed nothing, or kept what was fed") end
			if data.Blob.Growth ~= before + sum then problem(`{actor.Player.Name} fed {sum}, but grew {data.Blob.Growth - before}`) end
			book.Growth = data.Blob.Growth
			return nil
		end
		local breakOut = Blob.breakOut
		Blob.breakOut = function(actor)
			local data, book = world.PlayerData.get(actor.Player), bookOf(actor.Player)
			local before = data and data.Blob.Growth
			local why = breakOut(actor)
			if why then return why end
			count.breakOuts += 1
			if Economy.sizeFor(before) < Economy.MaxSize then problem("a small blob broke out") end
			book.Growth, book.Trophies = 0, book.Trophies + 1
			return nil
		end
		local buy = Upgrade.buy
		Upgrade.buy = function(actor, upgrade, level)
			Blob.payday()
			local data, book = world.PlayerData.get(actor.Player), bookOf(actor.Player)
			local before = data and data.Coins
			local why = buy(actor, upgrade, level)
			if why then return why end
			count.upgrades += 1
			local cost = Economy.upgradeCost(upgrade, level - 1)
			if math.abs(before - data.Coins - cost) > 1e-6 then problem(`{upgrade} {level} cost {before - data.Coins} instead of {cost}`) end
			book.Upgrades[upgrade] += 1
			book.Coins -= cost
			return nil
		end
		local double = Away.double
		Away.double = function(actor)
			local data, book = world.PlayerData.get(actor.Player), bookOf(actor.Player)
			local before = data and data.Coins
			double(actor)
			if data and book.Coins then book.Coins += data.Coins - before end
		end
		local function using(item, name)
			for _, book in books do
				if book.Name == name then
					book.Used[item] = (book.Used[item] or 0) + 1
					count.used += 1
				end
			end
		end
		local lullaby, wake = Giant.lullaby, Giant.wake
		Giant.lullaby = function(seconds, by) using("Lullaby", by) return lullaby(seconds, by) end
		Giant.wake = function(by) using("WakeGiant", by) return wake(by) end
		Giant.woke:connect(function() count.wakes += 1 end)
		Carry.dropped:connect(function() count.drops += 1 end)
	end)

	local isLoud = false
	-- People ---------------------------------------------------------------------------------------
	local people = {}
	local function newPerson(index, isCheater)
		return {
			Id = 1000 + index, Name = `P{1000 + index}`, IsCheater = isCheater,
			Rig = if index % 2 == 0 then "R6" else "R15", Scale = pick({ 0.7, 1, 1, 1.4 }),
			BackAt = roll() * 5, Held = {}, Goal = nil,
		}
	end
	for index = 1, options.people or 6 do people[index] = newPerson(index, false) end
	for index = 1, options.cheaters or 0 do table.insert(people, newPerson(50 + index, true)) end

	local START = { 0, 0, 14, 420, 1500, 2600, 14990, 14990 }
	local function arrive(person)
		count.joins += 1
		local passes = {}
		if chance(0.2) then passes[Play.shopId(world, "MoreSlots")] = true end
		if chance(0.2) then passes[Play.shopId(world, "DoubleCoins")] = true end
		person.Player = world:join({
			userId = person.Id, name = person.Name, rig = person.Rig, scale = person.Scale, runClient = not person.IsCheater,
			screen = pick(SCREENS), passes = world.account.passes[person.Id] or passes,
		})
		person.Goal, person.Held, person.JoinedAt, person.IsNew = nil, {}, world.scheduler.now, true
		person.GreedyUntil = world.scheduler.now + 14
	end
	local function leave(person)
		count.leaves += 1
		local player = person.Player
		local data, book = note(player)
		world:leave(player)
		person.Player = nil
		person.BackAt = world.scheduler.now + 4 + roll() * 25 + (if options.hiccups then 20 else 0)
		-- Whatever happened must be in the cloud before they are back.
		person.CheckSave = if data then world.scheduler.now + (if options.hiccups then 23 else 3.5) else nil
		person.LastData = data
		table.clear(book.Hand)
	end
	local function checkSave(person)
		person.CheckSave = nil
		local saved, data = world.stores.Players_Live and world.stores.Players_Live[`Player_{person.Id}`], person.LastData
		saved = saved and saved.Data
		if not saved then return problem(`{person.Name} has no save after leaving`) end
		if saved.Blob.Growth ~= data.Blob.Growth or saved.Trophies ~= data.Trophies then problem(`{person.Name} left with {data.Blob.Growth}, but {saved.Blob.Growth} was saved`) end
		if math.abs(saved.Coins - data.Coins) > 1e-3 then problem(`{person.Name} left with {data.Coins} coins, but {saved.Coins} were saved`) end
		for name, level in data.Upgrades do if saved.Upgrades[name] ~= level then problem(`{person.Name}'s {name} was not saved`) end end
		for name, owed in data.Owed do if saved.Owed[name] ~= owed then problem(`{person.Name}'s {name} was not saved`) end end
	end

	-- Moves everybody a little every frame, at the speed their body really has.
	table.insert(world.scheduler.steps, function(delta)
		for _, person in people do
			local player = person.Player
			local character = player and player.Character
			local goal = person.Goal
			if character and goal and not person.IsCheater and character.Humanoid.Health > 0 then
				local here = world:position(player)
				local offset = goal.At + Vector3.new(0, 3, 0) - here
				local stride = character.Humanoid.WalkSpeed * delta
				world:teleport(player, if offset.Magnitude <= stride then goal.At + Vector3.new(0, 3, 0) else here + offset.Unit * stride)
				goal.IsThere = offset.Magnitude <= stride
			end
		end
	end)

	local function place()
		local house = Layout.House
		return Vector3.new(house.Min.X + roll() * (house.Max.X - house.Min.X), pick({ 0, 56, 64 }), house.Min.Z + roll() * (house.Max.Z - house.Min.Z))
	end
	local function decide(person, actor, data)
		local growth = data and data.Blob.Growth or 0
		local full = data and #actor.Carry >= slotsOf(actor, data)
		if full or chance(if #actor.Carry > 0 then 0.35 else 0.08) or Economy.sizeFor(growth) >= Economy.MaxSize then
			return { At = Layout.Pens[actor.Pen].Spawn, Press = true }
		elseif chance(0.05) then
			return { At = pick(Layout.Hideouts).Position }
		elseif chance(0.05) then
			return { At = place() }
		end
		local open = {}
		for index, spot in Layout.Spots do
			if Economy.isRoomUnlocked(spot.Room, Economy.sizeFor(growth)) and Foods.foodAt(index) then table.insert(open, spot) end
		end
		-- Mostly what is near, or an evening is over before anyone gets anywhere.
		local here, best, away = world:position(person.Player), nil, math.huge
		for _ = 1, 4 do
			local spot = pick(open)
			if spot and (spot.Position - here).Magnitude < away then best, away = spot, (spot.Position - here).Magnitude end
		end
		return if best then { At = best.Position, Press = true } else { At = place() }
	end
	local function tapAnything(person)
		local list = {}
		for _, object in person.Player.PlayerGui:GetDescendants() do
			if object:IsA("GuiButton") and object.Name ~= "JumpButton" and world:isShown(object) then table.insert(list, object.Name) end
		end
		local name = pick(list)
		if name and pcall(world.tap, world, person.Player, name) then count.taps += 1 end
	end
	local function press(person)
		local key = pick({ "E", "ButtonX" })
		world:keyDown(person.Player, key)
		world:keyUp(person.Player, key)
	end
	local function act(person)
		local player = person.Player
		local actor, data = Actors.get(player), world.PlayerData.get(player)
		if not actor or not player.Character then return end
		if data and person.IsNew then
			-- Some know the game already, and some are one bite away from the big moment.
			person.IsNew = false
			local growth = if options.start then options.start[table.find(people, person)] or 0 else pick(START)
			if growth > data.Blob.Growth then
				world:asServer(function()
					data.Blob.Growth, data.Coins = growth, growth * 2
					data.Tutorial = #world.Game.Tutorial.Steps
					world.Broadcast.pen(actor)
					world.Broadcast.me(player)
				end)
			end
			note(player)
		end
		if chance(TICK / 260) then return leave(person) end
		if chance(TICK / 200) and player.Character.Humanoid.Health > 0 then
			count.deaths += 1
			person.Goal = nil
			return world:kill(player)
		end
		local goal = person.Goal
		if not goal or goal.IsThere then
			if goal and goal.Press then press(person) end
			person.Goal = decide(person, actor, data)
		end
		if chance(0.07) then
			count.keys += 1
			local key = pick(KEYS)
			world:keyDown(player, key, chance(0.1))
			table.insert(person.Held, key)
		end
		-- Some minutes everybody is in a hurry, and the giant hears it.
		if isLoud and #person.Held == 0 and chance(0.5) then
			world:keyDown(player, "LeftShift")
			table.insert(person.Held, "LeftShift")
		end
		if Play.mod(world, player, "Hud").openWindow() == "BreakOut" and chance(0.5) then pcall(world.tap, world, player, "Go") end
		if #person.Held > 0 and chance(if isLoud then 0.05 else 0.3) then world:keyUp(player, table.remove(person.Held, 1)) end
		if chance(0.02) then world:loseFocus(player) end
		if chance(0.06) then tapAnything(person) end
		if chance(TICK / 40) then
			count.turns += 1
			world:setScreen(player, pick(SCREENS))
		end
	end

	-- Cheaters -------------------------------------------------------------------------------------
	local function junk(depth)
		local kind = math.ceil(roll() * 12)
		if kind == 1 then return nil
		elseif kind == 2 then return 0 / 0
		elseif kind == 3 then return pick({ math.huge, -math.huge, 1e308, -1, 0, 0.5, 1e15, 2 ^ 53 })
		elseif kind <= 5 then return math.ceil(roll() * (#Layout.Spots + 3))
		elseif kind == 6 then return pick({ "", "Walk", "Sprint", "Sneak", "CarrySlots", "SoftShoes", "BiggerPen", "__index", "SoftShoesNoiseCutPerLevel", string.rep("x", 5000) })
		elseif kind == 7 then return pick({ "Lullaby", "WakeGiant", "MoreSlots", "StarterPack", "PartyHat", "Rainbow", "ChefHat" })
		elseif kind == 8 then return chance(0.5)
		elseif kind == 9 then return Vector3.new(roll() * 100, 0 / 0, 0)
		elseif kind == 10 then return world:service("Workspace")
		elseif kind == 11 and (depth or 0) < 3 then return if chance(0.5) then { junk((depth or 0) + 1) } else { Spot = junk((depth or 0) + 1) }
		end
		return math.floor(roll() * 7)
	end
	local function cheat(person)
		local player = person.Player
		if not player.Character then return end
		if person.IsNew and world.PlayerData.get(player) then
			person.IsNew = false
			note(player)
		end
		if chance(TICK / 200) then return leave(person) end
		-- Sometimes just greedy: more and more food, whether there is room for it or not.
		if chance(0.03) then person.GreedyUntil = world.scheduler.now + 12 end
		if world.scheduler.now < (person.GreedyUntil or 0) then
			local best, here = nil, person.GreedyAt or Vector3.new(0, 0, 60)
			for index, spot in Layout.Spots do
				local away = (spot.Position - here).Magnitude
				if spot.Room == "Floor" and Foods.foodAt(index) and (not best or away < best.Away) then best = { Away = away, Spot = index, At = spot.Position } end
			end
			if best then
				person.GreedyAt = best.At
				world:teleport(player, best.At + Vector3.new(0, 3, 0))
				world:fire(player, remotes.get("Grab"), best.Spot)
			end
			return
		end
		if chance(0.3) then
			local spot = pick(Layout.Spots).Position
			local actor = Actors.get(player)
			world:teleport(player, pick({ spot, spot, spot, actor and Layout.Pens[actor.Pen].Spawn or spot, Vector3.new(1e9, -1e9, 5), Vector3.new(0 / 0, 0 / 0, 0 / 0), place() }))
		end
		for _ = 1, if chance(0.02) then 400 else math.floor(roll() * 12) do
			count.nonsense += 1
			local first, second = junk(), junk()
			world:fire(player, remotes.get(pick(REQUESTS)), first, second)
		end
	end

	-- Money ----------------------------------------------------------------------------------------
	local asked = 0
	local function answerPrompts()
		while asked < #world.prompts do
			asked += 1
			local prompt = world.prompts[asked]
			if prompt.player.Parent and chance(0.6) then
				local book = bookOf(prompt.player)
				count.paid += 1
				if prompt.product then
					for _, name in { "Lullaby", "WakeGiant" } do
						if Play.shopId(world, name) == prompt.product then book.Paid[name] = (book.Paid[name] or 0) + 1 end
					end
					world:buyProduct(prompt.player, prompt.product)
				else
					world:buyPass(prompt.player, prompt.pass)
				end
			end
		end
	end

	-- Checks ---------------------------------------------------------------------------------------
	local function check(elapsed)
		count.checks += 1
		for index, text in world.scheduler.errors do
			problem(text)
			world.scheduler.errors[index] = nil
		end
		for player, actor in Actors.all() do
			local data, book = world.PlayerData.get(player), bookOf(player)
			if not player.Parent then problem(`{player.Name} is gone, but still on the list`) end
			if not data or not book.Growth then continue end
			for name, value in { Coins = data.Coins, Growth = data.Blob.Growth, Trophies = data.Trophies, Tutorial = data.Tutorial } do
				if not isNumber(value) or value < 0 then problem(`{player.Name}: {name} is {value}`) end
			end
			if data.Blob.Growth ~= book.Growth then
				problem(`{player.Name}: growth is {data.Blob.Growth}, but the books say {book.Growth}`)
				book.Growth = data.Blob.Growth
			end
			if data.Trophies ~= book.Trophies then problem(`{player.Name}: {data.Trophies} trophies, but the books say {book.Trophies}`) end
			for name, level in data.Upgrades do
				if level ~= book.Upgrades[name] or level > Economy.maxLevel(name) then problem(`{player.Name}: {name} is {level}, but the books say {book.Upgrades[name]}`) end
			end
			-- The starter pack, once.
			if data.Given.StarterPack and not book.Pack then
				book.Pack = true
				book.Coins += Shop.item("StarterPack").Coins
			end
			local rate = Economy.incomePerSecond(data.Blob, math.max(data.Trophies, book.Trophies), true)
			book.Rate = math.max(rate, book.LastRate or 0)
			book.LastRate = rate
			if data.Coins < book.Coins - 1e-6 then problem(`{player.Name} lost {book.Coins - data.Coins} coins`) end
			if data.Coins > book.Coins + book.Rate * (elapsed + 1.2) + 1e-6 then problem(`{player.Name} got {data.Coins - book.Coins} coins out of nowhere`) end
			book.Coins = data.Coins
			if #actor.Carry > slotsOf(actor, data) then problem(`{player.Name} carries {#actor.Carry}`) end
			for item, paid in book.Paid do
				local unpaid = 0
				for _, receipt in world.account.unpaid do
					-- One that is already in the save's own list was given. Only Roblox does not know it yet.
					local isMine = receipt.PlayerId == player.UserId and receipt.ProductId == Play.shopId(world, item)
					if isMine and not table.find(data.Receipts, receipt.PurchaseId) then unpaid += 1 end
				end
				if paid ~= unpaid + (book.Used[item] or 0) + (data.Owed[item] or 0) then
					problem(`{player.Name} paid for {paid} {item}, used {book.Used[item] or 0}, still has {data.Owed[item] or 0}`)
					book.Paid[item] = unpaid + (book.Used[item] or 0) + (data.Owed[item] or 0)
				end
			end
		end
	end

	local most = { drawn = 0, screen = 0, queue = 0, server = 0 }
	-- Compares every screen with the server. Returns what is wrong.
	local function inspect(lose)
		local list = {}
		local function say(text) table.insert(list, text) end
		for _, person in people do
			local player = person.Player
			local actor = player and Actors.get(player)
			if not actor or person.IsCheater or world.scheduler.now - person.JoinedAt < 12 then continue end
			local mine = `{person.Name}'s screen`
			local function mod(path) return Play.mod(world, player, path) end
			local State, Actions, FoodView, CarryView, Cutscene, BlobView = mod("State"), mod("Actions"), mod("Views/FoodView"), mod("Views/CarryView"), mod("Views/Cutscene"), mod("Views/BlobView")
			local data, me = world.PlayerData.get(player), State.me
			if not data or not me then say(`{mine} never heard about its own blob`) continue end
			if me.Growth ~= data.Blob.Growth or me.Trophies ~= data.Trophies or me.Form ~= data.Blob.Form then say(`{mine} shows {me.Growth}, but it is {data.Blob.Growth}`) end
			Play.as(world, player, function()
				if math.abs(State.coinsNow() - data.Coins) > me.Income * 2.5 + 1 then say(`{mine} shows {State.coinsNow()} coins, but there are {data.Coins}`) end
			end)
			for spot in Layout.Spots do
				local food = Foods.foodAt(spot)
				local index = if food then table.find(Food.List, food) else 0
				if State.foods[spot] ~= index then say(`{mine} is wrong about spot {spot}`) end
			end
			local trails, dreams, present = 0, 0, {}
			for _, other in Actors.all() do
				present[other.Pen] = true
				if not sameList(State.carry[other.Pen] or {}, foodsIn(other)) then say(`{mine} is wrong about what {other.Player.Name} carries`) end
				trails += #CarryView.trail(other.Pen)
				if #CarryView.trail(other.Pen) ~= #other.Carry then say(`{mine} shows {#CarryView.trail(other.Pen)} foods behind {other.Player.Name}, who has {#other.Carry}`) end
				local info, theirs = State.pens[other.Pen], world.PlayerData.get(other.Player)
				if not info or info.UserId ~= other.Player.UserId or (theirs and info.Growth ~= theirs.Blob.Growth) then say(`{mine} is wrong about pen {other.Pen}`) end
				if info and info.Growth == 0 and (info.Trophies or 0) == 0 then dreams += 1 end
			end
			for pen in Layout.Pens do
				if not present[pen] and (State.pens[pen] or BlobView.get(pen) or State.carry[pen] or #CarryView.trail(pen) > 0) then say(`{mine} still has someone in empty pen {pen}`) end
			end
			if not sameList(Actions.carrying(), foodsIn(actor)) then say(`{mine} thinks it carries something else`) end
			if State.giant.Phase ~= Giant.phase() then say(`{mine} thinks the giant is {State.giant.Phase}`) end
			local humanoid = player.Character and player.Character.Humanoid
			if humanoid and humanoid.Health > 0 and not lose then
				local speed = Economy.speedFor(Actions.mode, Carry.hasHeavy(actor))
				if actor.Mode ~= Actions.mode or math.abs(humanoid.WalkSpeed - speed) > 1e-3 then say(`{person.Name} walks {humanoid.WalkSpeed} in {actor.Mode}, but presses {Actions.mode}`) end
			end
			if not Cutscene.eye then
				local camera = Play.as(world, player, function() return world:service("Workspace").CurrentCamera end)
				if camera.CameraType.Name ~= "Custom" then say(`{person.Name}'s camera is stuck`) end
			end
			if mod("Interaction").enabled == (mod("Hud").openWindow() ~= nil or Cutscene.eye ~= nil) and not mod("Views/BreakOutView").isWatching() then say(`{person.Name}'s big button is {mod("Interaction").enabled}`) end
			-- No show is longer than the pause before this look.
			if mod("Views/BreakOutView").isWatching() then say(`{person.Name} is still watching a break out`) end
			local hud, isCalm = player.PlayerGui.Hud, Cutscene.eye == nil and mod("Hud").openWindow() == nil and not mod("Views/BreakOutView").isWatching()
			for name, wanted in {
				Slots = isCalm, OpenBook = Cutscene.eye == nil and not mod("Views/BreakOutView").isWatching(), Window = mod("Hud").openWindow() ~= nil,
				Touch = isCalm and world.clients[player].screen.Input == "Touch", Hints = isCalm and world.clients[player].screen.Input ~= "Touch",
			} do
				if world:isShown(hud:FindFirstChild(name, true)) ~= wanted then say(`{mine}: {name} should {if wanted then "" else "not "}be there`) end
			end
			if player.PlayerGui.Cover.Dark.Visible then say(`{mine} stays dark`) end
			if player.PlayerGui.Cover.Edge.Visible and mod("Views/GiantView").danger ~= "Move" then say(`{mine} still warns about a hand`) end
			-- Nothing left over from earlier, and everything in its place.
			local drawn = Play.visuals(world, player):GetChildren()
			local foods, blobs, wanted = 0, 0, 0
			for _, info in State.pens do if info.Growth then wanted += 1 end end
			for _, model in drawn do
				if model.Name:find("^Food_") then foods += 1 end
				if model.Name == "Blob" then
					blobs += 1
					local at, isHome = model:GetPivot().Position, false
					at = if model:FindFirstChild("Body") then model.Body.Position else at
					for _, pen in Layout.Pens do
						isHome = isHome or (Vector3.new(pen.Center.X, 0, pen.Center.Z) - Vector3.new(at.X, 0, at.Z)).Magnitude < 12
					end
					if not isHome then say(`{mine} has a blob at {at}`) end
				end
			end
			if blobs ~= wanted then say(`{mine} shows {blobs} blobs, but should show {wanted}`) end
			if foods > FoodView.shownCount() + trails + dreams then say(`{mine} shows {foods} foods, but should show {FoodView.shownCount()} + {trails} + {dreams}`) end
			most.drawn = math.max(most.drawn, #Play.visuals(world, player):GetDescendants())
			most.screen = math.max(most.screen, #player.PlayerGui:GetDescendants())
		end
		return list
	end

	-- Everybody lets go for a moment. Then every screen must show exactly what the server knows.
	local function look()
		count.looks += 1
		local lose = world.loseMessage
		world.loseMessage = nil
		-- Somebody often chooses this very moment to leave.
		local someone = pick(people)
		if someone.Player and chance(0.6) then leave(someone) end
		for _, person in people do
			person.Goal = nil
			if person.Player then
				for _, key in person.Held do if not person.IsCheater then world:keyUp(person.Player, key) end end
				person.Held = {}
			end
		end
		world:step(9, options.frame or 1 / 15)
		world.loseMessage = lose
		-- A message may still be on its way, so only what is wrong twice is wrong.
		local list = inspect(lose)
		if #list > 0 then
			world:step(0.4, options.frame or 1 / 15)
			list = inspect(lose)
		end
		for _, text in list do problem(text) end
		most.queue = math.max(most.queue, #world.scheduler.queue)
	end

	-- The evening ----------------------------------------------------------------------------------
	local function everything()
		local names = {}
		for _, thing in world.game:GetDescendants() do
			if thing.Parent == world.game then continue end
			local name = `{thing.ClassName} {thing.Name} in {thing.Parent.Name}`
			names[name] = (names[name] or 0) + 1
		end
		return names
	end
	local empty = everything()
	local quietQueue = #world.scheduler.queue
	local ends, lookAt = world.scheduler.now + options.minutes * 60, 60
	local caughtSeen = 0
	world:asServer(function()
		local caught = world.Broadcast.caught
		world.Broadcast.caught = function(...) caughtSeen += 1 return caught(...) end
	end)
	while world.scheduler.now < ends and #problems < 20 do
		local before = world.scheduler.now
		for _, person in people do
			if not person.Player then
				if person.CheckSave and world.scheduler.now >= person.CheckSave then checkSave(person) end
				if world.scheduler.now >= person.BackAt then arrive(person) end
			elseif person.IsCheater then
				cheat(person)
			else
				act(person)
			end
			if person.Player and not person.Player.Parent then person.Player, person.BackAt = nil, world.scheduler.now + 10 end
		end
		answerPrompts()
		world:step(TICK, options.frame or 1 / 15)
		check(world.scheduler.now - before)
		if world.scheduler.now >= lookAt then
			local since = world.scheduler.now
			look()
			check(world.scheduler.now - since)
			lookAt = world.scheduler.now + 60 + roll() * 60
			isLoud = chance(0.6)
			if options.log then options.log(string.format("  %3d min: %d joins, %d grabs, %d bites, %d caught, %d break outs", world.scheduler.now // 60, count.joins, count.grabs, count.bites, caughtSeen, count.breakOuts)) end
		end
	end
	count.caught = caughtSeen
	-- Everyone goes home, and the server must be as empty as it was.
	for _, person in people do if person.Player then leave(person) end end
	world.dataStoreFailure = nil
	world:step(60, 1 / 10)
	for _, person in people do if person.CheckSave then checkSave(person) end end
	check(60)
	local left = 0
	for name, times in everything() do
		local more = times - (empty[name] or 0)
		if more > 0 then
			left += more
			problem(`left behind on the empty server: {more} x {name}`)
		end
	end
	if #world.scheduler.queue > quietQueue + #Layout.Spots + 40 then problem(`{#world.scheduler.queue} things are still waiting to happen (it was {quietQueue})`) end
	return { problems = problems, count = count, most = most, world = world, left = left, queue = { quietQueue, #world.scheduler.queue } }
end

return Soak
