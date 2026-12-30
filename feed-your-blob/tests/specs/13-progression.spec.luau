--!nonstrict
local roblox = require("@lune/roblox")
local Gui = require("../engine/gui")
local Play = require("../engine/play")
local Vector3 = roblox.Vector3

return function(test, expect)
	local server, mod, as, join, actor, pen, stand, give, goTo, hud = Play.server, Play.mod, Play.as, Play.join, Play.actor, Play.pen, Play.stand, Play.give, Play.goTo, Play.hud
	local BIG = 15_000

	local function dataOf(world, player) return world.PlayerData.get(player) end
	local function service(world, name) return world:asServer(function() return world:requireModule(world.server.Services[name]) end) end
	local function economy(world) return world:asServer(function() return world:requireModule(world.shared.Logic.Economy) end) end
	local function home(world, player) stand(world, player, pen(world, player).Spawn) end
	-- Straight to the server, the way a cheater's device would.
	local function ask(world, player, name, ...) world:fire(player, world.Remotes.get(name), ...) end
	local function open(player) return player.PlayerGui.Hud.Window.Visible and player.PlayerGui.Hud.Window end
	local function shown(world, player, name)
		local item = hud(player, name)
		return item ~= nil and world:isShown(item)
	end
	local function saved(stores, id) return stores.Players_Live and stores.Players_Live[`Player_{id}`] end
	-- Stops coins from trickling in, so sums are exact.
	local function freeze(world) world:asServer(function() service(world, "BlobService").payday = function() end end) end
	local function coins(world, player) return dataOf(world, player).Coins end

	-- Upgrades ---------------------------------------------------------------------------------------
	test("every upgrade costs exactly its price, one level at a time, until MAX", function()
		local world = server()
		local player = join(world, { runClient = false })
		freeze(world)
		for _, kind in { "CarrySlots", "SoftShoes", "BiggerPen" } do
			for level, cost in world.Game.Upgrades[kind] do
				give(world, player, { Coins = cost + 7 })
				ask(world, player, "Buy", kind, level)
				world:step(0.1)
				expect.equal(dataOf(world, player).Upgrades[kind], level, kind)
				expect.equal(coins(world, player), 7, `{kind} {level} costs {cost}`)
			end
			give(world, player, { Coins = 1e9 })
			local top = #world.Game.Upgrades[kind]
			ask(world, player, "Buy", kind, top + 1)
			world:step(0.1)
			expect.equal(dataOf(world, player).Upgrades[kind], top, "nothing beyond MAX")
			expect.equal(coins(world, player), 1e9, "and it costs nothing to try")
		end
		world:assertClean()
	end)

	test("one coin short is too little", function()
		local world = server()
		local player = join(world, { runClient = false })
		freeze(world)
		give(world, player, { Coins = 99.99 })
		ask(world, player, "Buy", "CarrySlots", 1)
		world:step(0.1)
		expect.equal(dataOf(world, player).Upgrades.CarrySlots, 0)
		expect.near(coins(world, player), 99.99)
		local refused = world:received(player, "Refused")
		expect.equal(refused[#refused][2], "Poor")
	end)

	test("asking twice for the same level pays once", function()
		local world = server()
		local player = join(world, { runClient = false })
		freeze(world)
		give(world, player, { Coins = 100_000 })
		for _ = 1, 5 do ask(world, player, "Buy", "CarrySlots", 1) end
		world:step(0.2)
		expect.equal(dataOf(world, player).Upgrades.CarrySlots, 1)
		expect.equal(coins(world, player), 99_900)
	end)

	test("nonsense buys nothing and breaks nothing", function()
		local world = server()
		local player = join(world, { runClient = false })
		freeze(world)
		give(world, player, { Coins = 1e9 })
		local before = table.clone(dataOf(world, player).Upgrades)
		local tries = {
			{}, { "CarrySlots" }, { "CarrySlots", 0 }, { "CarrySlots", -1 }, { "CarrySlots", 2 }, { "CarrySlots", 5 }, { "CarrySlots", 0.5 }, { "CarrySlots", 1.5 },
			{ "CarrySlots", 0 / 0 }, { "CarrySlots", math.huge }, { "CarrySlots", "1" }, { "CarrySlots", {} }, { "SoftShoesNoiseCutPerLevel", 1 }, { "Coins", 1 }, { "", 1 },
			{ 5, 1 }, { { "CarrySlots" }, 1 }, { true, true }, { "carryslots", 1 },
		}
		for _, try in tries do
			ask(world, player, "Buy", table.unpack(try))
			world:step(0.2)
		end
		for kind, level in before do expect.equal(dataOf(world, player).Upgrades[kind], level, kind) end
		expect.equal(coins(world, player), 1e9)
		world:assertClean()
	end)

	test("upgrades work the moment they are bought", function()
		local world = server()
		local player = join(world)
		local friend = join(world)
		give(world, player, { Coins = 1e6 })
		as(world, player, function() for _, kind in { "CarrySlots", "SoftShoes", "BiggerPen" } do mod(world, player, "Actions").buy(kind) end end)
		world:step(0.5)
		expect.equal(mod(world, player, "State").me.Slots, 2)
		expect.truthy(hud(player, "Slot2"), "the second slot shows up")
		local spot = goTo(world, player, "Floor")
		as(world, player, function() mod(world, player, "Actions").grab(spot) end)
		world:step(0.3)
		local second = goTo(world, player, "Floor", spot)
		as(world, player, function() mod(world, player, "Actions").grab(second) end)
		world:step(0.3)
		expect.equal(#actor(world, player).Carry, 2, "and it can be used")
		expect.equal(mod(world, friend, "State").pens[actor(world, player).Pen].Level, 1, "others see the new fence")
		world:step(1)
		expect.equal(#Play.modelsNamed(world, friend, "Pen_1"), 1)
		world:assertClean()
	end)

	test("buying while the save is still loading does nothing", function()
		local world = server()
		world.dataStoreFailure = function() return true end
		local player = world:join({ runClient = false })
		world:step(0.2)
		expect.falsy(dataOf(world, player), "still loading")
		ask(world, player, "Buy", "CarrySlots", 1)
		ask(world, player, "BreakOut")
		world:step(0.5)
		world.dataStoreFailure = nil
		world:step(10)
		expect.equal(dataOf(world, player).Upgrades.CarrySlots, 0)
		expect.equal(dataOf(world, player).Trophies, 0)
	end)

	test("practice mode plays the same, and nothing of it is ever stored", function()
		local stores = {}
		local world = server({ stores = stores })
		world.dataStoreFailure = function() return true end
		local player = join(world, { userId = 7 })
		world:step(25)
		expect.equal(player:GetAttribute("SaveStatus"), "Practice")
		world.dataStoreFailure = nil
		give(world, player, { Growth = BIG, Coins = 1e6 })
		as(world, player, function() mod(world, player, "Actions").buy("BiggerPen") end)
		home(world, player)
		ask(world, player, "BreakOut")
		world:step(40)
		expect.equal(dataOf(world, player).Upgrades.BiggerPen, 1)
		expect.equal(dataOf(world, player).Trophies, 1)
		expect.equal(actor(world, player).Away, nil, "a practice blob was never away")
		world:leave(player)
		world:step(5)
		expect.equal(saved(stores, 7), nil)
	end)

	-- The upgrade window -----------------------------------------------------------------------------
	test("the upgrade window says what you get and only lights up what you can pay", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		expect.falsy(hud(player, "OpenUpgrades").Dot.Visible, "nothing to buy yet")
		give(world, player, { Coins = 150 })
		expect.truthy(hud(player, "OpenUpgrades").Dot.Visible, "the red dot shows")
		world:tap(player, "OpenUpgrades")
		expect.truthy(open(player))
		local green = as(world, player, function() return mod(world, player, "Hud/Ui").color("Feed") end)
		local function button(kind) return hud(player, `Buy{kind}`) end
		expect.equal(button("CarrySlots").Face.Words.Text, "100")
		expect.equal(button("CarrySlots").Face.BackgroundColor3, green)
		expect.truthy(button("SoftShoes").Face.BackgroundColor3 ~= green, "200 is too much")
		expect.equal(hud(player, "Window").Upgrades.CarrySlots.Change.Text, "1 » 2")
		expect.equal(hud(player, "Window").Upgrades.SoftShoes.Change.Text, "0% » 10%")
		expect.equal(hud(player, "Window").Upgrades.BiggerPen.Change.Text, "1h » 2h")

		world:tap(player, "BuySoftShoes")
		world:step(0.2)
		expect.truthy(hud(player, "Pop").Words.Text:find("more coins"), "it says what is missing")
		expect.equal(dataOf(world, player).Upgrades.SoftShoes, 0)
		world:tap(player, "BuyCarrySlots")
		world:step(0.3)
		expect.equal(dataOf(world, player).Upgrades.CarrySlots, 1)
		expect.equal(hud(player, "Window").Upgrades.CarrySlots.Change.Text, "2 » 3")
		expect.equal(button("CarrySlots").Face.Words.Text, "750")
		expect.falsy(hud(player, "OpenUpgrades").Dot.Visible, "the dot goes away")

		give(world, player, { CarrySlots = 5, SoftShoes = 5, BiggerPen = 3, Coins = 1e9 })
		for _, kind in { "CarrySlots", "SoftShoes", "BiggerPen" } do
			expect.equal(button(kind).Face.Words.Text, "MAX")
			world:tap(player, `Buy{kind}`)
		end
		expect.equal(hud(player, "Window").Upgrades.CarrySlots.Change.Text, "6")
		expect.falsy(hud(player, "OpenUpgrades").Dot.Visible, "nothing left to buy")
		world:assertClean()
	end)

	test("with lag: coins drop at once, tapping twice buys once, and a lost answer gives them back", function()
		local world = server({ lag = 0.3 })
		local player = join(world, { screen = "Phone" })
		give(world, player, { Coins = 900 })
		world:step(1)
		world:tap(player, "OpenUpgrades")
		world:step(0.5)
		world:tap(player, "BuyCarrySlots")
		world:step(0.12)
		expect.truthy(tonumber(hud(player, "Coins").Text) < 850, "the coins are gone on screen right away")
		expect.equal(hud(player, "BuyCarrySlots").Face.Words.Text, "...")
		world:tap(player, "BuyCarrySlots")
		world:tap(player, "BuyCarrySlots")
		world:step(1.5)
		expect.equal(dataOf(world, player).Upgrades.CarrySlots, 1)
		expect.truthy(coins(world, player) > 795, "paid once")
		expect.equal(#world:received(player, "Refused"), 0, "the server was only asked once")

		world.loseMessage = function(name) return name == "Buy" end
		world:tap(player, "BuySoftShoes")
		world:step(1)
		expect.equal(hud(player, "BuySoftShoes").Face.Words.Text, "...")
		world:step(4)
		world.loseMessage = nil
		expect.equal(hud(player, "BuySoftShoes").Face.Words.Text, "200", "it can be tried again")
		expect.truthy(tonumber(hud(player, "Coins").Text) > 795, "and the coins are back")
		world:tap(player, "BuySoftShoes")
		world:step(1.5)
		expect.equal(dataOf(world, player).Upgrades.SoftShoes, 1)
		world:assertClean()
	end)

	test("whenever a price is green, the server says yes", function()
		local world = server({ lag = 0.1 })
		local player = join(world, { screen = "Laptop" })
		give(world, player, { Growth = 400, Coins = 0 })
		local Actions = mod(world, player, "Actions")
		local bought = 0
		for _ = 1, 400 do
			world:step(0.25)
			local kind = as(world, player, function()
				for _, name in { "CarrySlots", "SoftShoes", "BiggerPen" } do if Actions.canBuy(name) then return name end end
				return nil
			end)
			if kind then
				local before = dataOf(world, player).Upgrades[kind]
				as(world, player, function() Actions.buy(kind) end)
				world:step(0.4)
				expect.equal(dataOf(world, player).Upgrades[kind], before + 1, `{kind} was green`)
				bought += 1
			end
		end
		expect.truthy(bought >= 4, `only bought {bought}`)
		expect.equal(#world:received(player, "Refused"), 0)
	end)

	-- Windows ----------------------------------------------------------------------------------------
	local ALL = { "Upgrades", "Book", "BreakOut", "Away", "Shop", "Shop styles" }

	test("every window fits on every screen, with buttons big enough for a thumb", function()
		local world = server({ shop = true })
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 15_300, Coins = 123_456, Trophies = 3 })
		world:asServer(function()
			actor(world, player).Away = { Coins = 28_812_345, Seconds = 3600, Full = true }
			world.Broadcast.me(player)
		end)
		-- The fullest shop: the party hat has a card too.
		actor(world, player).Owned.StarterPack = true
		world:asServer(function() world.Broadcast.me(player) end)
		world:step(0.5)
		expect.equal(hud(player, "Title").Text, "Welcome back!")
		for name, screen in Gui.Screens do
			world:setScreen(player, name)
			for _, window in ALL do
				as(world, player, function()
					local Hud = mod(world, player, "Hud")
					Hud.closeWindow()
					Hud.toggle(window:split(" ")[1])
				end)
				if window:find("Shop") then world:tap(player, if window == "Shop" then "TabBoosts" else "TabStyles") end
				world:step(0.15)
				if window == "Shop styles" then expect.truthy(shown(world, player, "GetPartyHat")) end
				local items = world:screenshot(player)
				local frame, topBar
				for _, item in items do
					if item.Instance.Name == "Window" then frame = item elseif item.Instance.Name == "CoinPill" then topBar = item end
				end
				local where = `{window} on {name}`
				expect.truthy(frame.X >= screen.Left and frame.X + frame.W <= screen.Width - screen.Right, `{where} is too wide`)
				expect.truthy(frame.Y >= screen.Top and frame.Y + frame.H <= screen.Height - screen.Bottom + 1, `{where} is too tall`)
				expect.truthy(frame.Y >= topBar.Y + topBar.H, `{where} covers the coins`)
				expect.truthy(frame.W * frame.H > 0.2 * screen.Width * screen.Height, `{where} is tiny`)
				for _, item in items do
					local object = item.Instance
					if object:FindFirstAncestor("Window") then
						if object:IsA("TextButton") then
							expect.truthy(item.W >= 38 and item.H >= 34, `{where}: {object.Name} is only {item.W} x {item.H}`)
							expect.truthy(item.X >= 0 and item.X + item.W <= screen.Width and item.Y >= screen.Top - 6, `{where}: {object.Name} leaves the screen`)
						elseif object:IsA("TextLabel") and object.Text ~= "" and item.W > 0 then
							expect.truthy(object.TextSize * item.Scale >= 9.5, `{where}: "{object.Text}" is too small to read`)
						end
						if not object:FindFirstAncestor("Close") and object.Name ~= "Close" and object.Name ~= "Dot" then
							expect.truthy(item.X >= frame.X - 1 and item.X + item.W <= frame.X + frame.W + 1 and item.Y + item.H <= frame.Y + frame.H + 1, `{where}: {object.Name} sticks out`)
						end
					end
				end
				if screen.Input == "Touch" then
					for _, button in { "Main", "Sprint", "Slots" } do expect.falsy(shown(world, player, button), `{where}: {button} is in the way`) end
				end
			end
		end
		as(world, player, function() mod(world, player, "Hud").closeWindow() end)
		world:assertClean()
	end)

	test("the menu buttons never sit on anything else", function()
		local world = server({ shop = true })
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 5900, Coins = 987654321, CarrySlots = 5, Trophies = 12 })
		for name, screen in Gui.Screens do
			world:setScreen(player, name)
			world:step(0.1)
			local boxes = {}
			for _, item in world:screenshot(player) do
				if table.find({ "CoinPill", "Bar", "Slots", "Hints", "OpenUpgrades", "OpenBook", "OpenShop" }, item.Instance.Name) then boxes[item.Instance.Name] = item end
			end
			for a, one in boxes do
				expect.truthy(one.X >= screen.Left and one.Y >= screen.Top and one.Y + one.H <= screen.Height - screen.Bottom + 1, `{name}: {a} is off the screen`)
				for b, two in boxes do
					if a ~= b then
						expect.truthy(one.X + one.W <= two.X + 0.5 or two.X + two.W <= one.X + 0.5 or one.Y + one.H <= two.Y + 0.5 or two.Y + two.H <= one.Y + 0.5, `{name}: {a} covers {b}`)
					end
				end
			end
			expect.truthy(boxes.OpenShop, name)
			expect.truthy(boxes.OpenUpgrades.W >= 44, `{name}: the button is too small`)
			if screen.Input == "Touch" then
				local top = screen.Top + (screen.Height - screen.Top - screen.Bottom) / 3
				expect.truthy(boxes.OpenBook.Y + boxes.OpenBook.H <= top, `{name}: the menu is where the thumb goes`)
			else
				expect.truthy(boxes.OpenUpgrades.Y > screen.Height * 0.6, `{name}: Roblox's chat is at the top left`)
			end
		end
	end)

	test("one window at a time, closed by X, a tap outside, the same key, or danger", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		world:tap(player, "OpenUpgrades")
		world:tap(player, "OpenBook")
		local window = hud(player, "Window")
		expect.truthy(window.Book.Visible and not window.Upgrades.Visible)
		world:tap(player, "Close")
		expect.falsy(open(player))
		world:keyDown(player, "U")
		expect.truthy(window.Upgrades.Visible and open(player))
		world:keyDown(player, "U")
		expect.falsy(open(player))
		world:keyDown(player, "B")
		expect.truthy(open(player))
		world.instances.eventOf(hud(player, "Outside"), "Activated"):fireTo(nil, {})
		expect.falsy(open(player))
		world:keyDown(player, "ButtonY")
		expect.truthy(open(player))
		world:keyDown(player, "ButtonB")
		expect.falsy(open(player), "B closes")
		world:keyDown(player, "U", true)
		expect.falsy(open(player), "typing in chat does not open windows")

		-- The hand is coming: the window gets out of the way and cannot come back until it is over.
		stand(world, player, Vector3.new(0, 0, 60))
		world:tap(player, "OpenUpgrades")
		expect.truthy(open(player))
		world:asServer(function()
			world.Broadcast.giant({ Phase = "Awake", Ends = world:service("Workspace"):GetServerTimeNow() + 15 })
			world.Broadcast.slam(world.Layout.groundUnder(Vector3.new(0, 3, 60)), world:service("Workspace"):GetServerTimeNow() + 2.2)
		end)
		world:step(0.3)
		expect.falsy(open(player))
		expect.truthy(shown(world, player, "Move"))
		world:keyDown(player, "U")
		expect.falsy(open(player))
		world:step(4)
		world:keyDown(player, "U")
		expect.truthy(open(player))
		world:asServer(function() world.Broadcast.caught(actor(world, player), {}) end)
		world:step(0.2)
		expect.falsy(open(player), "being caught closes it too")
		world:assertClean()
	end)

	test("shopping while hidden is fine, and SAFE does not cover the window", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		stand(world, player, world.Layout.Hideouts[1].Position)
		world:asServer(function() world.Broadcast.giant({ Phase = "Awake", Ends = world:service("Workspace"):GetServerTimeNow() + 15 }) end)
		world:step(0.3)
		expect.equal(hud(player, "Move").Words.Text, "SAFE!")
		expect.truthy(shown(world, player, "Move"))
		world:tap(player, "OpenUpgrades")
		expect.truthy(open(player))
		expect.falsy(shown(world, player, "Move"))
		world:tap(player, "Close")
		expect.truthy(shown(world, player, "Move"))
	end)

	test("behind a window nothing gets grabbed", function()
		local world = server()
		local player = join(world, { screen = "Laptop" })
		goTo(world, player, "Floor")
		world:keyDown(player, "U")
		world:keyDown(player, "E")
		world:step(0.3)
		expect.equal(#actor(world, player).Carry, 0)
		world:keyDown(player, "U")
		world:keyDown(player, "E")
		world:step(0.3)
		expect.equal(#actor(world, player).Carry, 1)
	end)

	test("a gamepad has something to press in every window, and lets go afterwards", function()
		local world = server()
		local player = join(world, { screen = "Console" })
		give(world, player, { Growth = BIG, Coins = 250 })
		local Service = world:service("GuiService")
		world:keyDown(player, "ButtonY")
		expect.equal(Service.SelectedObject and Service.SelectedObject.Name, "BuyCarrySlots")
		world:keyDown(player, "ButtonB")
		expect.equal(Service.SelectedObject, nil)
		home(world, player)
		world:keyDown(player, "ButtonX")
		expect.equal(Service.SelectedObject and Service.SelectedObject.Name, "Go")
		world:setScreen(player, "Laptop")
		expect.equal(Service.SelectedObject, nil, "a mouse needs no selection")
	end)

	-- Breaking out -----------------------------------------------------------------------------------
	test("breaking out swaps a full-grown blob for a trophy, and keeps everything else", function()
		local stores = {}
		local world = server({ stores = stores })
		local player = join(world, { runClient = false, userId = 7 })
		local friend = join(world)
		freeze(world)
		give(world, player, { Growth = 15_250, Form = "Fire", Coins = 4321, CarrySlots = 2, SoftShoes = 1, BiggerPen = 1, Trophies = 1, Book = { Fire = 1, Toxic = 2 } })
		dataOf(world, player).Blob.Eaten.Fire = 900
		home(world, player)
		ask(world, player, "BreakOut")
		world:step(1.5)
		local mine = dataOf(world, player)
		expect.equal(mine.Trophies, 2)
		expect.equal(mine.Book.Fire, 2)
		expect.equal(mine.Book.Toxic, 2)
		expect.equal(mine.Blob.Growth, 0)
		expect.equal(mine.Blob.Form, "Plain")
		expect.equal(next(mine.Blob.Eaten), nil, "the new blob has not eaten anything")
		expect.equal(mine.Coins, 4321)
		expect.equal(mine.Upgrades.CarrySlots, 2)
		expect.equal(mine.Upgrades.SoftShoes, 1)
		expect.equal(mine.Upgrades.BiggerPen, 1)
		expect.near(economy(world).incomePerSecond(mine.Blob, mine.Trophies, false), 1.5)
		expect.equal(saved(stores, 7).Data.Trophies, 2, "an hour of work is saved right away")
		expect.equal(saved(stores, 7).Data.Blob.Growth, 0)
		local info = mod(world, friend, "State").pens[actor(world, player).Pen]
		expect.equal(info.Trophies, 2)
		expect.equal(info.Growth, 0)
		world:assertClean()
	end)

	test("no breaking out too early, too far away, with full hands, or twice", function()
		local world = server()
		local player = join(world, { runClient = false })
		local function try(why)
			ask(world, player, "BreakOut")
			world:step(0.2)
			local refused = world:received(player, "Refused")
			expect.equal(refused[#refused] and refused[#refused][2], why)
		end
		give(world, player, { Growth = 14_999 })
		home(world, player)
		try("TooSmall")
		give(world, player, { Growth = BIG })
		stand(world, player, Vector3.new(0, 0, 60))
		try("TooFar")
		home(world, player)
		world:asServer(function() table.insert(actor(world, player).Carry, { Food = 13, Spot = 1 }) end)
		try("HandsFull")
		expect.equal(dataOf(world, player).Blob.Growth, BIG)
		expect.equal(dataOf(world, player).Trophies, 0)
		world:asServer(function() table.clear(actor(world, player).Carry) end)
		for _ = 1, 4 do ask(world, player, "BreakOut") end
		world:step(0.3)
		expect.equal(dataOf(world, player).Trophies, 1, "four taps, one trophy")
	end)

	test("leaving in the same moment keeps the trophy", function()
		local stores = {}
		local one = server({ stores = stores, jobId = "one" })
		local player = join(one, { runClient = false, userId = 7 })
		give(one, player, { Growth = BIG, Form = "Gold" })
		home(one, player)
		ask(one, player, "BreakOut")
		one:leave(player)
		one:step(3)
		one:assertClean()
		local two = server({ stores = stores, jobId = "two" })
		local again = join(two, { runClient = false, userId = 7 })
		expect.equal(dataOf(two, again).Trophies, 1)
		expect.equal(dataOf(two, again).Book.Gold, 1)
		expect.equal(dataOf(two, again).Blob.Growth, 0)
	end)

	test("the button asks first, and says what happens", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 14_990, Form = "Frost" })
		home(world, player)
		expect.falsy(hud(player, "Main").Words.Text == "BREAK!")
		give(world, player, { Growth = 15_010 })
		expect.equal(hud(player, "Main").Words.Text, "BREAK!")
		expect.equal(hud(player, "ToGo").Text, "BREAK OUT!")
		world:tap(player, "Main")
		expect.equal(hud(player, "Title").Text, "Break out?")
		expect.truthy(hud(player, "Window").BreakOut.Trophy.Words.Text:find("25%%"))
		expect.truthy(hud(player, "Window").BreakOut.Book.Words.Text:find("Frost"))
		world:tap(player, "NotYet")
		world:step(1)
		expect.equal(dataOf(world, player).Trophies, 0, "nothing happened")
		expect.falsy(open(player))
		world:tap(player, "Main")
		world:tap(player, "Go")
		world:step(1)
		expect.equal(dataOf(world, player).Trophies, 1)
		expect.falsy(open(player))
		-- Food in hand comes first.
		world:step(6)
		give(world, player, { Growth = BIG })
		world:asServer(function()
			table.insert(actor(world, player).Carry, { Food = 1, Spot = 1 })
			world.Broadcast.carry(actor(world, player))
		end)
		world:step(0.3)
		expect.equal(hud(player, "Main").Words.Text, "FEED")
		world:assertClean()
	end)

	test("the show: everyone sees it, the camera comes back, and nothing is left behind", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		local friend = join(world)
		give(world, player, { Growth = 15_300, Form = "Frost", Trophies = 1 })
		home(world, player)
		world:step(10)
		local mine = actor(world, player).Pen
		local function camera(who) return as(world, who, function() return world:service("Workspace").CurrentCamera end) end
		-- Snore bubbles come and go by themselves.
		local function count(who)
			local names = {}
			for _, model in Play.visuals(world, who):GetChildren() do
				if model.Name ~= "Snore" then names[model.Name] = (names[model.Name] or 0) + 1 end
			end
			return names
		end
		local function blobView(who) return as(world, who, function() return mod(world, who, "Views/BlobView").get(mine) end) end
		local pieces = count(friend)
		as(world, player, function() mod(world, player, "Actions").breakOut() end)
		world:step(0.4)
		expect.equal(camera(player).CameraType.Name, "Scriptable")
		expect.equal(camera(friend).CameraType.Name, "Custom", "only its owner's camera moves")
		for _, name in { "Main", "CoinPill", "OpenBook", "Slots" } do expect.falsy(shown(world, player, name), `{name} is in the way of the show`) end
		expect.equal(#Play.modelsNamed(world, player, "Arrow"), 0, "no arrow in front of it either")
		for _, who in { player, friend } do
			expect.equal(as(world, who, function() return mod(world, who, "Views/PenView").trophiesLit(mine) end), 1, "the new trophy is still a secret")
			expect.equal(#Play.modelsNamed(world, who, "FrostCrystals"), 1, "the old blob is still there")
			expect.equal(blobView(who).Body.Model.Parent, nil, "the new one waits")
		end
		world:step(1.4)
		expect.truthy(#Play.modelsNamed(world, friend, "Plank") >= 10, "planks fly")
		local fences = 0
		for _, model in Play.visuals(world, friend):GetChildren() do if model.Name:match("^Pen_%d") then fences += 1 end end
		expect.equal(fences, 5, "one fence is gone")
		local highest = 0
		for _ = 1, 40 do
			world:step(0.1)
			for _, model in Play.modelsNamed(world, friend, "FrostCrystals") do highest = math.max(highest, model:FindFirstChildWhichIsA("BasePart").Position.Y) end
		end
		expect.truthy(highest > 60, `it only got {highest} high`)
		for _, who in { player, friend } do
			expect.equal(#Play.modelsNamed(world, who, "Plank"), 0)
			expect.equal(#Play.modelsNamed(world, who, "FrostCrystals"), 0)
			expect.equal(as(world, who, function() return mod(world, who, "Views/PenView").trophiesLit(mine) end), 2)
			local blob = blobView(who)
			expect.near(blob.Height, 3, 0.2)
			local body = blob.Body.Parts.Body
			expect.truthy(body.Position.Y < 3 and (body.Position - pen(world, player).Center).Magnitude < 4, "the tiny one sits in the pen")
			expect.truthy(blob.Body.Model.Parent)
		end
		expect.equal(camera(player).CameraType.Name, "Custom")
		for _, name in { "Main", "CoinPill", "OpenBook", "Slots" } do expect.truthy(shown(world, player, name), name) end
		expect.equal(#Play.modelsNamed(world, player, "Arrow"), 1)
		local after = count(friend)
		pieces.FrostCrystals = nil
		for name, number in after do expect.equal(number, pieces[name] or 0, `{name} left behind`) end
		for name, number in pieces do expect.equal(after[name] or 0, number, `{name} is missing`) end
		expect.truthy(#world:received(friend, "BrokeOut") == 1)
		world:assertClean()
	end)

	test("a crown that is still being built does not show up after its blob is gone", function()
		local world = server()
		local player, friend = join(world, { runClient = false }), join(world)
		give(world, player, { Growth = BIG })
		world:asServer(function()
			dataOf(world, player).Blob.Form = "Gold"
			world.Broadcast.pen(actor(world, player))
		end)
		local BlobView = mod(world, friend, "Views/BlobView")
		local mine = actor(world, player).Pen
		local taken
		for _ = 1, 50 do
			world:step(1 / 60)
			local extra = as(world, friend, function() return BlobView.get(mine).Extras.Form end)
			if extra and extra.Name == "GoldCrown" then
				taken = as(world, friend, function() return BlobView.takeOver(mine) end)
				break
			end
		end
		expect.truthy(taken and taken.Extras.Form and not taken.Extras.Form.Rig, "caught it in the middle")
		as(world, friend, function() BlobView.giveBack(taken) end)
		world:step(3)
		expect.equal(#Play.modelsNamed(world, friend, "GoldCrown"), 0)
	end)

	test("the camera stays put for people who asked for less motion", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		world:step(5)
		world.instances.asHarness(function() world.instances.data[world:service("GuiService")].props.ReducedMotionEnabled = true end)
		give(world, player, { Growth = BIG })
		home(world, player)
		as(world, player, function() mod(world, player, "Actions").breakOut() end)
		for _ = 1, 12 do
			world:step(0.5)
			expect.equal(as(world, player, function() return world:service("Workspace").CurrentCamera.CameraType.Name end), "Custom")
		end
		expect.equal(dataOf(world, player).Trophies, 1)
		expect.truthy(shown(world, player, "Main"), "and the buttons come back")
	end)

	test("leaving, dying or joining in the middle of the show breaks nothing", function()
		local world = server()
		local friend = join(world)
		for _, moment in { 0.3, 1.6, 2.6, 3.9 } do
			local player = join(world)
			give(world, player, { Growth = BIG, Form = "Gold" })
			home(world, player)
			world:step(0.5)
			as(world, player, function() mod(world, player, "Actions").breakOut() end)
			world:step(moment)
			local late = join(world)
			if moment < 2 then world:kill(player) world:step(0.2) end
			world:leave(player)
			world:step(6)
			for _, name in { "Plank", "GoldCrown" } do expect.equal(#Play.modelsNamed(world, friend, name), 0, name) end
			local fences = 0
			for _, model in Play.visuals(world, friend):GetChildren() do if model.Name:match("^Pen_%d") then fences += 1 end end
			expect.equal(fences, 6, "all fences stand again")
			world:leave(late)
			world:step(0.5)
			world:assertClean()
		end
	end)

	test("breaking out while the last bite is still flying", function()
		local world = server({ lag = 0.2 })
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 14_990 })
		home(world, player)
		world:asServer(function()
			for _ = 1, 4 do table.insert(actor(world, player).Carry, { Food = 13, Spot = 1 }) end
			world.Broadcast.carry(actor(world, player))
		end)
		world:step(0.6)
		as(world, player, function() mod(world, player, "Actions").feed() end)
		world:step(0.45)
		as(world, player, function() mod(world, player, "Actions").breakOut() end)
		world:step(8)
		expect.equal(dataOf(world, player).Trophies, 1)
		expect.equal(dataOf(world, player).Blob.Growth, 0, "the last bites went to the old blob")
		world:assertClean()
	end)

	test("a lost break out can be tried again", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = BIG })
		home(world, player)
		world.loseMessage = function(name) return name == "BreakOut" end
		world:tap(player, "Main")
		world:tap(player, "Go")
		world:step(4)
		world.loseMessage = nil
		expect.equal(dataOf(world, player).Trophies, 0)
		expect.truthy(shown(world, player, "Main"))
		world:tap(player, "Main")
		world:tap(player, "Go")
		world:step(1)
		expect.equal(dataOf(world, player).Trophies, 1)
	end)

	-- Forms and the book -----------------------------------------------------------------------------
	test("players hear when their blob changes, and one message never swallows the next", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 140 })
		dataOf(world, player).Blob.Eaten.Fire = 70
		home(world, player)
		world:asServer(function()
			table.insert(actor(world, player).Carry, { Food = 7, Spot = 1 })
			world.Broadcast.carry(actor(world, player))
		end)
		world:step(4)
		world:tap(player, "Main")
		world:step(0.5)
		expect.equal(dataOf(world, player).Blob.Form, "Fire")
		expect.truthy(hud(player, "Pop").Words.Text:find("Fridge unlocked"), hud(player, "Pop").Words.Text)
		world:step(2.4)
		expect.truthy(hud(player, "Pop").Words.Text:find("Fire Blob"), hud(player, "Pop").Words.Text)
		expect.truthy(hud(player, "Pop").Visible)
		world:step(3)
		expect.falsy(hud(player, "Pop").Visible)
	end)

	test("the book shows what you found and hints at the rest", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 500, Form = "Fire", Trophies = 3, Book = { Toxic = 2, Gold = 1 } })
		world:tap(player, "OpenBook")
		world:step(1)
		expect.equal(hud(player, "Title").Text, "Blob book 2/5")
		local book = hud(player, "Window").Book
		local function dark(form) return book[form].Back.Picture.ImageColor3.G < 0.3 end
		local hints = { Plain = "Crumb", Toxic = "MoldyCheese", Fire = "Chili", Frost = "IceCream", Gold = "GoldenEgg" }
		for form, food in hints do
			local found, mine = form == "Toxic" or form == "Gold", form == "Fire"
			expect.equal(dark(form), not found and not mine, form)
			expect.equal(book[form].Food.Visible, not found and not mine, form)
			expect.equal(book[form].Food.Icon:GetAttribute("Picture"), `Food_{food}`, "the right food")
			expect.equal(book[form]:FindFirstChild("Name").Text, if found or mine then form else "???")
		end
		expect.truthy(book.Toxic.Count.Text:find("2"))
		expect.truthy(book.Fire.Now.Visible and not book.Toxic.Now.Visible)
		expect.equal(hud(player, "Trophies").Text, "🏆3")
		world:assertClean()
	end)

	-- Pay for time away ------------------------------------------------------------------------------
	-- Leaves with a size 4 blob (8 coins per second), comes back `away` seconds later.
	local function comeBack(away, options)
		options = options or {}
		local stores = {}
		local one = server({ stores = stores, jobId = "one" })
		local player = join(one, { runClient = false, userId = 7 })
		freeze(one)
		give(one, player, { Growth = 50, Coins = 1000, BiggerPen = options.Level, Trophies = options.Trophies })
		one:leave(player)
		one:step(2)
		one:assertClean()
		local two = server({ stores = stores, jobId = "two" })
		freeze(two)
		local now = two:asServer(function() return two.environment.os.time() end)
		saved(stores, 7).Data.LastSeen = now - away
		local again = two:join({ userId = 7, runClient = options.Client, screen = "Phone" })
		two:step(options.Wait or 1.5)
		return two, again, stores
	end

	test("time away pays half, to the second, up to what the pen allows", function()
		for _, case in {
			{ 0, 0, 0 }, { 59, 0, 0 }, { 60, 0, 240 }, { 61, 0, 244 }, { 3599, 0, 14396 }, { 3600, 0, 14400 }, { 3601, 0, 14400 }, { 1e8, 0, 14400 },
			{ 7200, 1, 28800 }, { 1e6, 1, 28800 }, { 14400, 2, 57600 }, { 1e6, 2, 57600 }, { 28800, 3, 115200 }, { 1e6, 3, 115200 }, { -5000, 3, 0 },
		} do
			local world, player = comeBack(case[1], { Level = case[2] })
			expect.equal(dataOf(world, player).Coins - 1000, case[3], `{case[1]} seconds with pen level {case[2]}`)
			world:assertClean()
		end
		local world, player = comeBack(100, { Trophies = 2 })
		expect.equal(dataOf(world, player).Coins - 1000, 600, "trophies count while away too")
	end)

	test("time away is never paid twice", function()
		-- Rejoining at once.
		local world, player, stores = comeBack(3600)
		expect.equal(dataOf(world, player).Coins, 15400)
		world:leave(player)
		world:step(2)
		player = world:join({ userId = 7 })
		world:step(1.5)
		expect.equal(dataOf(world, player).Coins, 15400)
		expect.equal(actor(world, player).Away, nil)

		-- A crash before the first save: the next server pays instead, and only once.
		local crashed
		crashed, player, stores = comeBack(3600)
		local before = saved(stores, 7).Data
		expect.equal(before.Coins, 1000, "not stored yet")
		local after = server({ stores = stores, jobId = "three" })
		freeze(after)
		saved(stores, 7).Lock = nil
		local again = after:join({ userId = 7 })
		after:step(1.5)
		expect.equal(dataOf(after, again).Coins, 15400)

		-- A crash after it: it is already in the save.
		crashed, player, stores = comeBack(3600, { Wait = 25 })
		expect.equal(saved(stores, 7).Data.Coins, 15400)
		expect.truthy(saved(stores, 7).Data.LastSeen > 1e6)
	end)

	test("a new player gets no welcome back", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		expect.equal(actor(world, player).Away, nil)
		expect.falsy(open(player))
		expect.truthy(coins(world, player) < 5)
	end)

	test("the welcome back card shows once, with the right numbers", function()
		local world, player = comeBack(3600, { Client = true })
		expect.truthy(open(player))
		expect.equal(hud(player, "Title").Text, "Welcome back!")
		expect.equal(hud(player, "Amount").Text, "+14.4K")
		expect.truthy(hud(player, "Tip").Text:find("Bigger pen"), "they hit the limit")
		world:tap(player, "Yay")
		expect.falsy(open(player))
		give(world, player, { Coins = 5 })
		world:step(20)
		expect.falsy(open(player), "never again this visit")
		world:assertClean()
		world, player = comeBack(600, { Client = true })
		expect.equal(hud(player, "Tip").Text, "", "no limit was hit")
		world, player = comeBack(1e6, { Client = true, Level = 3 })
		expect.equal(hud(player, "Tip").Text, "", "there is no bigger pen")
	end)

	-- The whole way ----------------------------------------------------------------------------------
	test("from nothing to a second blob, through the real buttons, and back again tomorrow", function()
		local stores = {}
		local one = server({ stores = stores, jobId = "one" })
		local player = join(one, { screen = "Phone", userId = 7 })
		local Actions, State = mod(one, player, "Actions"), mod(one, player, "State")
		local Economy = economy(one)
		local rooms = { "Floor", "Counter", "Fridge", "Table" }
		local sizes, trips = {}, 0
		while State.me.Trophies == 0 do
			trips += 1
			expect.truthy(trips < 250, "this takes forever")
			local size = Economy.sizeFor(State.me.Growth)
			sizes[size] = true
			local room = "Floor"
			for index, name in rooms do if Economy.isRoomUnlocked(name, size) then room = rooms[index] end end
			local last
			for _ = 1, State.me.Slots do
				last = goTo(one, player, room, last)
				if shown(one, player, "Main") then one:tap(player, "Main") end
				one:step(0.1)
			end
			home(one, player)
			one:step(0.2)
			one:tap(player, "Main")
			-- A real trip takes much longer; the blob earns in the meantime.
			one:step(12)
			if hud(player, "OpenUpgrades").Dot.Visible then
				one:tap(player, "OpenUpgrades")
				for _, kind in { "CarrySlots", "SoftShoes", "BiggerPen" } do
					if as(one, player, function() return Actions.canBuy(kind) end) then one:tap(player, `Buy{kind}`) one:step(0.2) end
				end
				one:tap(player, "Close")
			end
			if hud(player, "Main").Words.Text == "BREAK!" then
				one:tap(player, "Main")
				one:tap(player, "Go")
				one:step(6)
			end
		end
		for size = 1, 10 do expect.truthy(sizes[size] or size == 10, `never was size {size}`) end
		local mine = dataOf(one, player)
		expect.equal(mine.Trophies, 1)
		expect.truthy(mine.Upgrades.CarrySlots >= 2, "bought upgrades on the way")
		-- And the second blob eats.
		goTo(one, player, "Floor")
		one:tap(player, "Main")
		one:step(0.2)
		home(one, player)
		one:tap(player, "Main")
		one:step(1)
		expect.truthy(mine.Blob.Growth >= 3 and mine.Blob.Growth <= 5)
		local before = { Coins = mine.Coins, Growth = mine.Blob.Growth, Slots = mine.Upgrades.CarrySlots, Shoes = mine.Upgrades.SoftShoes, Pen = mine.Upgrades.BiggerPen }
		local form = next(mine.Book)
		one:leave(player)
		one:step(3)
		one:assertClean()

		local two = server({ stores = stores, jobId = "two" })
		freeze(two)
		saved(stores, 7).Data.LastSeen = two:asServer(function() return two.environment.os.time() end) - 24 * 3600
		local again = join(two, { screen = "Phone", userId = 7 })
		local now = dataOf(two, again)
		local income = 2 * 1.25
		local hours = two.Game.Offline.HoursByPenLevel[before.Pen + 1]
		expect.near(now.Coins, before.Coins + math.floor(hours * 3600 * income * 0.5), 1e-3)
		expect.equal(now.Blob.Growth, before.Growth)
		expect.equal(now.Upgrades.CarrySlots, before.Slots)
		expect.equal(now.Upgrades.SoftShoes, before.Shoes)
		expect.equal(now.Upgrades.BiggerPen, before.Pen)
		expect.equal(now.Trophies, 1)
		expect.equal(now.Book[form], 1)
		expect.equal(hud(again, "Trophies").Text, "🏆1")
		two:assertClean()
	end)
end
