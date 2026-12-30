--!nonstrict
local roblox = require("@lune/roblox")
local Play = require("../engine/play")
local Vector3 = roblox.Vector3

return function(test, expect)
	local mod, as, actor, pen, stand, give, hud, shopId = Play.mod, Play.as, Play.actor, Play.pen, Play.stand, Play.give, Play.hud, Play.shopId
	local INSIDE = Vector3.new(0, 0, 60)

	local function server(options)
		options = options or {}
		if options.shop == nil then options.shop = true end
		return Play.server(options)
	end
	local function join(world, options)
		options = options or {}
		if options.runClient == nil then options.runClient = false end
		return Play.join(world, options)
	end
	local function service(world, name) return world:asServer(function() return world:requireModule(world.server.Services[name]) end) end
	local function dataOf(world, player) return world.PlayerData.get(player) end
	local function ask(world, player, name, ...) world:fire(player, world.Remotes.get(name), ...) end
	local function buy(world, player, item) return world:buyProduct(player, shopId(world, item)) end
	local function pass(world, player, item) world:buyPass(player, shopId(world, item)) end
	local function passes(world, ...)
		local owned = {}
		for _, item in { ... } do owned[shopId(world, item)] = true end
		return owned
	end
	local function owed(world, player, item) return dataOf(world, player).Owed[item] or 0 end
	-- How often the giant was sent to sleep, and woken, by someone's name.
	local function listen(world)
		local heard = { Lullaby = {}, WakeGiant = {} }
		local Giant = service(world, "GiantService")
		world:asServer(function()
			local lullaby = Giant.lullaby
			Giant.lullaby = function(seconds, by)
				table.insert(heard.Lullaby, by)
				expect.equal(seconds, 60)
				return lullaby(seconds, by)
			end
			Giant.woke:connect(function(by) if by then table.insert(heard.WakeGiant, by) end end)
		end)
		return heard
	end
	local function phase(world) return service(world, "GiantService").phase() end
	local function saved(stores, id) return stores.Players_Live[`Player_{id}`].Data end
	local function last(world, player, name)
		local list = world:received(player, name)
		return if #list > 0 then { table.unpack(list[#list]) } else {}
	end
	local function shown(world, player, name)
		local item = hud(player, name)
		return item ~= nil and world:isShown(item)
	end
	local function pop(player) return if hud(player, "Pop").Visible then hud(player, "Pop").Words.Text else nil end
	local function wearing(world, viewer, owner, name)
		return #Play.modelsNamed(world, viewer, name)
	end

	-- Products: paid means you get it, once ------------------------------------------------------------
	test("a lullaby puts the giant to sleep at once, everyone hears who paid, and it is gone afterwards", function()
		local stores = {}
		local world = server({ stores = stores })
		local player, friend = join(world, { userId = 7, name = "Ava" }), join(world, { runClient = true })
		local heard = listen(world)
		stand(world, player, INSIDE)
		world:asServer(function() service(world, "GiantService").wake() end)
		expect.equal(phase(world), "Awake")
		local receipt = buy(world, player, "Lullaby")
		world:step(0.7)
		expect.equal(receipt.Answer, "PurchaseGranted")
		expect.equal(phase(world), "Asleep", "even an awake giant falls asleep")
		expect.same(heard.Lullaby, { "Ava" })
		expect.truthy(pop(friend):find("Ava sang a lullaby"), pop(friend))
		expect.equal(owed(world, player, "Lullaby"), 0)
		expect.equal(#world.account.unpaid, 0)
		expect.same(last(world, player, "Bought"), { "Lullaby", false })
		world:step(1)
		expect.equal(saved(stores, 7).Owed.Lullaby, nil, "used up in the save too")
		expect.equal(#saved(stores, 7).Receipts, 1)
		world:step(70)
		expect.equal(#heard.Lullaby, 1, "once")
		world:assertClean()
	end)

	test("the same receipt again and again gives nothing more", function()
		local world = server()
		local player = join(world)
		local heard = listen(world)
		local receipt = buy(world, player, "Lullaby")
		world:step(1)
		for _ = 1, 3 do
			receipt.Answer = nil
			world:deliver(receipt)
			world:step(1)
			expect.equal(receipt.Answer, "PurchaseGranted", "Roblox must hear that it is done")
		end
		-- Both at the very same moment.
		world:deliver(receipt)
		world:deliver(receipt)
		world:step(65)
		expect.equal(#heard.Lullaby, 1)
		expect.equal(owed(world, player, "Lullaby"), 0)
	end)

	test("the same receipt twice at the same moment, before the first is stored, still counts once", function()
		local world = server()
		local player = join(world)
		local heard = listen(world)
		local receipt = buy(world, player, "Lullaby")
		world:deliver(receipt)
		world:step(130)
		expect.equal(#heard.Lullaby, 1)
	end)

	test("two lullabies in a row are two full minutes", function()
		local world = server()
		local player, friend = join(world, { name = "Ava" }), join(world, { name = "Milo" })
		local heard = listen(world)
		buy(world, player, "Lullaby")
		buy(world, friend, "Lullaby")
		world:step(1)
		expect.same(heard.Lullaby, { "Ava" })
		expect.equal(owed(world, friend, "Lullaby"), 1, "waiting its turn")
		expect.same(last(world, friend, "Bought"), { "Lullaby", true })
		expect.equal(last(world, friend, "Me")[1].Owed.Lullaby, 1, "and the screen can say so")
		world:step(57)
		expect.equal(#heard.Lullaby, 1)
		world:step(4)
		expect.same(heard.Lullaby, { "Ava", "Milo" })
		expect.equal(owed(world, friend, "Lullaby"), 0)
	end)

	test("someone who pays for three lullabies gets all three, also after leaving in between", function()
		local stores = {}
		local world = server({ stores = stores })
		local player = join(world, { userId = 7 })
		local heard = listen(world)
		for _ = 1, 3 do buy(world, player, "Lullaby") end
		world:step(1)
		expect.equal(owed(world, player, "Lullaby"), 2)
		world:step(61)
		expect.equal(#heard.Lullaby, 2)
		world:leave(player)
		world:step(65)
		expect.equal(#heard.Lullaby, 2, "nobody is here to enjoy it")
		player = join(world, { userId = 7 })
		world:step(80)
		expect.equal(#heard.Lullaby, 3)
		expect.equal(owed(world, player, "Lullaby"), 0)
	end)

	test("waking the giant says who did it, then rests for five minutes", function()
		local world = server()
		local player, friend = join(world, { name = "Ava" }), join(world, { runClient = true })
		local heard = listen(world)
		stand(world, friend, INSIDE)
		ask(world, player, "Purchase", "WakeGiant")
		world:step(0.2)
		expect.equal(world.prompts[1].product, shopId(world, "WakeGiant"), "Roblox's own window opens")
		buy(world, player, "WakeGiant")
		world:step(0.7)
		expect.equal(phase(world), "Awake")
		expect.equal(pop(friend), "Ava woke the giant!")
		expect.near(mod(world, friend, "State").wakeReadyAt - world:service("Workspace"):GetServerTimeNow(), 300, 2)
		-- Nobody can even start to buy it again.
		for _, wait in { 5, 60, 220 } do
			world:step(wait)
			ask(world, friend, "Purchase", "WakeGiant")
			world:step(0.2)
			expect.equal(#world.prompts, 1, `not after {wait} more seconds`)
			expect.truthy(last(world, friend, "Refused")[2] == "Cooldown" or last(world, friend, "Refused")[2] == "Awake")
		end
		world:step(20)
		stand(world, friend, INSIDE)
		ask(world, friend, "Purchase", "WakeGiant")
		world:step(0.2)
		expect.equal(#world.prompts, 2, "five minutes later it is open again")
		expect.equal(#heard.WakeGiant, 1)
	end)

	test("paying for a wake-up that makes no sense right now keeps it safe until it does", function()
		-- Each case: what is going on, how to end it, and what the shop says meanwhile.
		local cases = {
			Lullaby = { Reason = "Lullaby", Start = function(world, friend) buy(world, friend, "Lullaby") end, Wait = 62 },
			Awake = { Reason = "Awake", Start = function(world) world:asServer(function() service(world, "GiantService").wake() end) end, Wait = 40 },
			Empty = { Reason = "NobodyIn", Start = function(world, friend) stand(world, friend, pen(world, friend).Spawn) end, Wait = 3, End = function(world, friend) stand(world, friend, INSIDE) end },
			Cooldown = { Reason = "Cooldown", Start = function(world, friend) buy(world, friend, "WakeGiant") world:step(45) end, Wait = 262 },
		}
		for name, case in cases do
			local world = server()
			local player, friend = join(world, { name = "Ava" }), join(world, { name = "Milo" })
			local heard = listen(world)
			stand(world, friend, INSIDE)
			case.Start(world, friend)
			world:step(1)
			stand(world, player, pen(world, player).Spawn)
			ask(world, player, "Purchase", "WakeGiant")
			world:step(0.2)
			expect.equal(#world.prompts, 0, `{name}: the window should not open`)
			expect.equal(last(world, player, "Refused")[2], case.Reason, name)
			-- They had the window open already.
			local receipt = buy(world, player, "WakeGiant")
			world:step(1)
			expect.equal(receipt.Answer, "PurchaseGranted", name)
			expect.falsy(table.find(heard.WakeGiant, "Ava"), `{name}: not yet`)
			expect.equal(owed(world, player, "WakeGiant"), 1, name)
			expect.same(last(world, player, "Bought"), { "WakeGiant", true }, name)
			if case.End then case.End(world, friend) end
			world:step(case.Wait)
			expect.truthy(table.find(heard.WakeGiant, "Ava"), `{name}: it must happen in the end`)
			expect.equal(owed(world, player, "WakeGiant"), 0, name)
			world:step(20)
			expect.equal(#heard.WakeGiant, if name == "Cooldown" then 2 else 1, `{name}: once`)
			world:assertClean()
		end
	end)

	test("two players who pay at the same moment both get theirs, one after the other", function()
		local world = server()
		local player, friend = join(world, { name = "Ava" }), join(world, { name = "Milo" })
		local heard = listen(world)
		stand(world, friend, INSIDE)
		buy(world, player, "WakeGiant")
		buy(world, friend, "WakeGiant")
		world:step(1)
		expect.same(heard.WakeGiant, { "Ava" })
		world:step(290)
		expect.equal(#heard.WakeGiant, 1)
		stand(world, friend, INSIDE)
		world:step(12)
		expect.same(heard.WakeGiant, { "Ava", "Milo" })
	end)

	test("a wake-up in line behind a sleeping giant does not hold up someone's lullaby", function()
		local world = server()
		local player, friend = join(world, { name = "Ava" }), join(world, { name = "Milo" })
		local heard = listen(world)
		buy(world, player, "WakeGiant") -- the house is empty, so it waits
		world:step(1)
		buy(world, friend, "Lullaby")
		world:step(1)
		expect.same(heard.Lullaby, { "Milo" })
		expect.equal(owed(world, player, "WakeGiant"), 1)
	end)

	-- Nothing gets lost ----------------------------------------------------------------------------------
	test("leaving right after paying loses nothing, whatever the moment", function()
		for _, moment in { 0, 0.05, 0.1, 0.15, 0.25, 0.4 } do
			local stores, account = {}, { passes = {}, unpaid = {} }
			local one = server({ stores = stores, account = account, dataStoreDelay = 0.2 })
			local player = join(one, { userId = 7 })
			local first = listen(one)
			-- Someone else's lullaby is running, so this one has to wait.
			buy(one, join(one), "Lullaby")
			one:step(1)
			buy(one, player, "Lullaby")
			one:step(moment)
			one:leave(player)
			one:step(5)
			expect.equal(#first.Lullaby, 1)
			one:assertClean()

			local two = server({ stores = stores, account = account, jobId = "two" })
			local second = listen(two)
			local again = join(two, { userId = 7, name = "Ava" })
			two:step(5)
			expect.equal(#second.Lullaby, 0, "first let them look around")
			two:step(15)
			expect.same(second.Lullaby, { "Ava" }, `left {moment} seconds after paying`)
			expect.equal(#account.unpaid, 0)
			two:step(90)
			expect.equal(#second.Lullaby, 1, "and only once")
			expect.equal(owed(two, again, "Lullaby"), 0)
			two:assertClean()
		end
	end)

	test("when a server crashes during a purchase, the next one makes it good", function()
		for _, moment in { 0, 0.05, 0.15, 0.3, 1 } do
			local stores, account = {}, { passes = {}, unpaid = {} }
			local one = server({ stores = stores, account = account, dataStoreDelay = 0.2 })
			local player = join(one, { userId = 7 })
			buy(one, player, "WakeGiant") -- nobody is inside: it waits
			one:step(moment)
			-- The server is gone. No goodbye, no last save.
			local two = server({ stores = stores, account = account, jobId = "two", epoch = one.epoch + 100 })
			local heard = listen(two)
			local again = join(two, { userId = 7, name = "Ava" })
			local friend = join(two)
			stand(two, friend, INSIDE)
			two:step(25)
			expect.same(heard.WakeGiant, { "Ava" }, `crashed {moment} seconds after paying`)
			expect.equal(#account.unpaid, 0)
			expect.equal(owed(two, again, "WakeGiant"), 0)
		end
	end)

	test("while Roblox cannot save, a purchase works at once but is not called done", function()
		local world = server()
		local player = join(world)
		local heard = listen(world)
		local broken = true
		world.dataStoreFailure = function() return broken end
		local receipt = buy(world, player, "Lullaby")
		world:step(2)
		expect.equal(#heard.Lullaby, 1, "they get what they paid for")
		expect.equal(receipt.Answer, nil, "but Roblox has to wait")
		broken = false
		world:step(8)
		expect.equal(receipt.Answer, "PurchaseGranted")
		world:step(65)
		expect.equal(#heard.Lullaby, 1, "without a second one")

		-- And if it stays broken, Roblox asks again another time.
		broken = true
		local second = buy(world, player, "Lullaby")
		world:step(60)
		expect.equal(second.Answer, "NotProcessedYet")
		broken = false
		world:deliver(second)
		world:step(65)
		expect.equal(second.Answer, "PurchaseGranted")
		expect.equal(#heard.Lullaby, 2)
	end)

	test("a save that was written but reported as failed does not double anything", function()
		local world = server()
		local player = join(world)
		local heard = listen(world)
		world.dataStoreFailure = function() return "after" end
		local receipt = buy(world, player, "Lullaby")
		world:step(8)
		world.dataStoreFailure = nil
		world:step(70)
		expect.equal(receipt.Answer, "PurchaseGranted")
		expect.equal(#heard.Lullaby, 1)
	end)

	test("a receipt that arrives while the save is still loading waits for it", function()
		local account = { passes = {}, unpaid = {} }
		local world = server({ account = account, dataStoreDelay = 4 })
		local heard = listen(world)
		table.insert(account.unpaid, { PlayerId = 7, ProductId = shopId(world, "Lullaby"), PurchaseId = "from-before" })
		local player = world:join({ userId = 7 })
		world:step(2)
		expect.falsy(dataOf(world, player), "still loading")
		world:step(20)
		expect.equal(#account.unpaid, 0)
		expect.equal(#heard.Lullaby, 1)
	end)

	test("practice mode sells nothing, and a payment from before is kept for a better day", function()
		local account = { passes = {}, unpaid = {} }
		local world = server({ account = account, unpublished = true })
		local player = join(world, { runClient = true })
		expect.equal(player:GetAttribute("SaveStatus"), "Practice")
		for _, item in { "Lullaby", "StarterPack", "ChefHat" } do
			ask(world, player, "Purchase", item)
			world:step(0.2)
			expect.equal(last(world, player, "Refused")[2], "NotSaving", item)
		end
		expect.equal(#world.prompts, 0)
		expect.equal(pop(player), "Shop is closed in practice mode")
		local receipt = buy(world, player, "Lullaby")
		world:step(5)
		expect.equal(receipt.Answer, "NotProcessedYet")
		expect.equal(#account.unpaid, 1)
		expect.equal(dataOf(world, player).Owed.Lullaby, nil)
	end)

	test("a product nobody knows is never waved through", function()
		local world = server()
		local player = join(world)
		local receipt = world:buyProduct(player, 999)
		world:step(1)
		expect.equal(receipt.Answer, "NotProcessedYet")
		expect.truthy(table.concat(world.warnings, "\n"):find("999"), "and the owner can read about it")
		expect.equal(next(dataOf(world, player).Owed), nil)
		-- A pass is not a product, even with the same number.
		expect.equal(world:asServer(function() return world:requireModule(world.shared.Logic.Shop).find("Product", shopId(world, "ChefHat")) end), nil)
	end)

	test("nonsense opens no windows and dresses no blobs", function()
		local world = server()
		local player = join(world)
		for _, junk in { 5, true, {}, "", "Coins", "PartyHat", "lullaby", 0 / 0, { "Lullaby" }, string.rep("x", 5000) } do
			ask(world, player, "Purchase", junk)
			ask(world, player, "Wear", junk, true)
			ask(world, player, "Wear", junk)
			world:step(0.4)
		end
		ask(world, player, "Purchase")
		ask(world, player, "Wear")
		ask(world, player, "Wear", "ChefHat", true)
		world:step(0.3)
		expect.equal(#world.prompts, 0)
		expect.same(dataOf(world, player).Wear, { Hat = "", Skin = "" }, "a hat they do not own stays in the shop")
		world:assertClean()
	end)

	-- Passes ---------------------------------------------------------------------------------------------
	test("a pass bought in the game works at once", function()
		local world = server()
		local player = join(world, { runClient = true })
		local friend = join(world, { runClient = true })
		give(world, player, { Growth = 420 })
		local income, slots = mod(world, player, "State").me.Income, mod(world, player, "State").me.Slots
		ask(world, player, "Purchase", "MoreSlots")
		world:step(0.2)
		expect.equal(world.prompts[1].pass, shopId(world, "MoreSlots"))
		pass(world, player, "MoreSlots")
		pass(world, player, "DoubleCoins")
		pass(world, player, "ChefHat")
		world:step(2)
		local me = mod(world, player, "State").me
		expect.equal(me.Slots, slots + 2)
		expect.equal(me.Income, income * 2)
		expect.equal(#Play.modelsNamed(world, friend, "Hat_Chef"), 1, "others see the hat")
		-- The two extra slots really hold food.
		for _ = 1, 3 do
			local spot = Play.goTo(world, player, "Floor")
			ask(world, player, "Grab", spot)
			world:step(0.3)
		end
		expect.equal(#actor(world, player).Carry, 3)
		-- And the coins really come twice as fast.
		local before = dataOf(world, player).Coins
		world:step(10)
		expect.near(dataOf(world, player).Coins - before, income * 2 * 10, income * 4)
		ask(world, player, "Purchase", "MoreSlots")
		world:step(0.2)
		expect.equal(last(world, player, "Refused")[2], "Owned", "nobody pays twice")
		world:assertClean()
	end)

	test("closing Roblox's window without buying gives nothing", function()
		local world = server()
		local player = join(world)
		world.instances.eventOf(world:service("MarketplaceService"), "PromptGamePassPurchaseFinished"):fire(player, shopId(world, "DoubleCoins"), false)
		world:step(0.3)
		expect.falsy(actor(world, player).Owned.DoubleCoins)
	end)

	test("passes from an earlier visit are there again, also when Roblox answers late", function()
		local world = server()
		world.marketFailure = true
		local player = join(world, { passes = passes(world, "MoreSlots", "DoubleCoins") })
		world:step(8)
		expect.equal(actor(world, player).Owned.MoreSlots, nil, "nobody knows yet")
		expect.equal(last(world, player, "Me")[1].Slots, 1)
		world.marketFailure = nil
		world:step(30)
		expect.equal(last(world, player, "Me")[1].Slots, 3)
		expect.equal(last(world, player, "Me")[1].Income, 2)
		expect.equal(actor(world, player).Owned.ChefHat, false)
		world:assertClean()
	end)

	test("the starter pack gives its coins once in a lifetime, and its hat every visit", function()
		local stores, account = {}, { passes = {}, unpaid = {} }
		local one = server({ stores = stores, account = account })
		one:asServer(function() service(one, "BlobService").payday = function() end end)
		local player = join(one, { userId = 7 })
		pass(one, player, "StarterPack")
		pass(one, player, "StarterPack")
		one:step(1)
		expect.equal(dataOf(one, player).Coins, 1000)
		expect.equal(dataOf(one, player).Wear.Hat, "PartyHat", "worn right away")
		one:leave(player)
		one:step(2)
		for visit = 2, 3 do
			local world = server({ stores = stores, account = account, jobId = `visit{visit}` })
			world:asServer(function() service(world, "BlobService").payday = function() end end)
			local again = join(world, { userId = 7 })
			world:step(2)
			expect.equal(dataOf(world, again).Coins, 1000, `visit {visit}`)
			expect.equal(last(world, again, "Pen") and world:asServer(function() return world:requireModule(world.shared.Logic.Shop).worn("Hat", dataOf(world, again).Wear, actor(world, again).Owned) end), "PartyHat")
			world:leave(again)
			world:step(2)
		end
	end)

	test("a starter pack bought on Roblox's website pays out at the next visit, even in a bad moment", function()
		local stores = {}
		local world = server({ stores = stores })
		world:asServer(function() service(world, "BlobService").payday = function() end end)
		-- The save takes longer than the question about the pass.
		world.options.dataStoreDelay = 1
		local player = join(world, { userId = 7, passes = passes(world, "StarterPack") })
		world:step(3)
		expect.equal(dataOf(world, player).Coins, 1000)
		world:step(2)
		expect.equal(saved(stores, 7).Given.StarterPack, 1)
		expect.equal(saved(stores, 7).Coins, 1000, "both in the same save")

		local practice = server({ unpublished = true })
		local other = join(practice, { passes = passes(practice, "StarterPack") })
		practice:step(1)
		expect.truthy(dataOf(practice, other).Coins < 100, "in practice mode the coins would be lost, so they wait")
	end)

	test("2x coins also counts for the time away, whoever answers first", function()
		for _, order in { "pass first", "save first" } do
			local stores, account = {}, { passes = {}, unpaid = {} }
			local one = server({ stores = stores, account = account })
			local player = join(one, { userId = 7 })
			give(one, player, { Growth = 15_000 })
			one:leave(player)
			one:step(2)
			local two = server({ stores = stores, account = account, jobId = "two", epoch = one.epoch + 1800, dataStoreDelay = if order == "pass first" then 1 else 0.01 })
			two:asServer(function() service(two, "BlobService").payday = function() end end)
			local before = saved(stores, 7).Coins
			local again = two:join({ userId = 7, passes = passes(two, "DoubleCoins") })
			two:step(3)
			local away = actor(two, again).Away
			expect.near(away.Coins, 1800 * 500 * 0.5 * 2, 20_000, order)
			expect.near(dataOf(two, again).Coins - before, away.Coins, 1, order)
			expect.near(last(two, again, "Me")[1].Away.Coins, away.Coins, 1, `{order}: and the welcome says so`)
		end
	end)

	-- Hats -------------------------------------------------------------------------------------------------
	test("every hat and skin shows on every form, follows the blob, and comes off again", function()
		local world = server()
		local player, friend = join(world), join(world, { runClient = true })
		local config = world:asServer(function() return world:requireModule(world.shared.Config.ShopConfig) end)
		local forms = world:asServer(function() return world:requireModule(world.shared.Config.BlobConfig) end).Forms
		for _, item in config.Items do actor(world, player).Owned[item.Id] = true end
		local BlobView = mod(world, friend, "Views/BlobView")
		local function body() return as(world, friend, function() return BlobView.get(actor(world, player).Pen) end) end
		for index, id in config.Styles do
			local look = config.Looks[id]
			for turn, form in forms do
				give(world, player, { Form = form.Id, Growth = if (index + turn) % 2 == 0 then 5 else 9000 })
				ask(world, player, "Wear", id, true)
				world:step(1.5)
				local where = `{id} on {form.Id}`
				local blob = body()
				if look.Model then
					local extra = blob.Extras[look.Slot]
					expect.truthy(extra and extra.Rig, `{where} is missing`)
					expect.equal(extra.Name, look.Model)
					local rig = extra.Rig
					expect.near(rig.Scale, blob.Body.Scale, 0.0001, where)
					expect.near((rig.Stretch - blob.Body.Stretch).Magnitude, 0, 0.0001, `{where} does not squash along`)
					local up = if look.Face or look.Slot == "Skin" then 0 else form.HatUp or 0
					expect.near(rig.CFrame.Y - blob.Body.CFrame.Y, up * rig.Scale * rig.Stretch.Y, 0.001, `{where} floats`)
					expect.equal(#Play.modelsNamed(world, friend, look.Model), 1, where)
				end
				if form.AddOn then expect.equal(#Play.modelsNamed(world, friend, form.AddOn), 1, `{where} hides what makes it special`) end
				ask(world, player, "Wear", id, false)
				world:step(0.4)
				if look.Model then expect.equal(#Play.modelsNamed(world, friend, look.Model), 0, `{where} stays on`) end
			end
		end
		world:assertClean()
	end)

	test("one hat and one skin at a time; colors come and go with the skin", function()
		local world = server()
		local player, friend = join(world), join(world, { runClient = true })
		for _, item in { "ChefHat", "Sunglasses", "Sprinkles", "Rainbow" } do actor(world, player).Owned[item] = true end
		local function color() return Play.modelsNamed(world, friend, "Blob")[1].Body.Color end
		world:step(1)
		local plain = color()
		for _, id in { "ChefHat", "Sprinkles", "Sunglasses" } do ask(world, player, "Wear", id, true) end
		world:step(1.5)
		expect.same(dataOf(world, player).Wear, { Hat = "Sunglasses", Skin = "Sprinkles" })
		expect.equal(#Play.modelsNamed(world, friend, "Hat_Chef"), 0)
		expect.equal(#Play.modelsNamed(world, friend, "Hat_Sunglasses"), 1)
		expect.falsy(color() == plain, "pink")
		ask(world, player, "Wear", "ChefHat", false)
		world:step(0.5)
		expect.equal(dataOf(world, player).Wear.Hat, "Sunglasses", "taking off a hat they do not wear changes nothing")
		ask(world, player, "Wear", "Rainbow", true)
		world:step(1)
		local first = color()
		world:step(1.5)
		expect.falsy(color() == first, "the rainbow moves")
		expect.equal(#Play.modelsNamed(world, friend, "Skin_Sprinkles"), 0)
		ask(world, player, "Wear", "Rainbow", false)
		world:step(1)
		expect.equal(color(), plain)
	end)

	test("the hat is still on after rejoining, for late joiners too, and never without its pass", function()
		local stores, account = {}, { passes = {}, unpaid = {} }
		local one = server({ stores = stores, account = account })
		local player = join(one, { userId = 7 })
		pass(one, player, "PropellerCap")
		one:step(1)
		local late = join(one, { runClient = true })
		one:step(1.5)
		expect.equal(#Play.modelsNamed(one, late, "Hat_Propeller"), 1, "late joiners see it")
		one:leave(player)
		one:step(2)
		expect.equal(#Play.modelsNamed(one, late, "Hat_Propeller"), 0, "gone with its blob")

		local two = server({ stores = stores, account = account, jobId = "two" })
		local viewer = join(two, { runClient = true })
		join(two, { userId = 7 })
		two:step(2)
		expect.equal(#Play.modelsNamed(two, viewer, "Hat_Propeller"), 1, "still on")

		-- They got their Robux back.
		account.passes[7] = {}
		local three = server({ stores = stores, account = account, jobId = "three", epoch = two.epoch + 500 })
		local other = join(three, { runClient = true })
		join(three, { userId = 7 })
		three:step(2)
		expect.equal(#Play.modelsNamed(three, other, "Hat_Propeller"), 0)
	end)

	test("the hat flies away with its blob, and the new tiny one wears it too", function()
		local world = server()
		local player, friend = join(world), join(world, { runClient = true })
		actor(world, player).Owned.ChefHat = true
		give(world, player, { Growth = 15_000 })
		ask(world, player, "Wear", "ChefHat", true)
		stand(world, player, pen(world, player).Spawn)
		world:step(2)
		local hat = Play.modelsNamed(world, friend, "Hat_Chef")[1].Hat
		local low = hat.Position.Y
		ask(world, player, "BreakOut")
		local top = low
		for _ = 1, 40 do
			world:step(0.1)
			top = math.max(top, hat.Position.Y)
		end
		expect.truthy(top > low + 15, `it flies along, from {low} to {top}`)
		world:step(4)
		local hats = Play.modelsNamed(world, friend, "Hat_Chef")
		expect.equal(#hats, 1)
		expect.truthy(hats[1].Hat.Size.Y < hat.Size.Y + 0.01 and hats[1].Hat.Size.Y < 3, "tiny now")
		world:assertClean()
	end)

	-- The window ---------------------------------------------------------------------------------------------
	test("with every ID at 0 there is no shop at all", function()
		local world = server({ shop = false })
		local player = join(world, { runClient = true })
		expect.equal(hud(player, "OpenShop"), nil)
		world:keyDown(player, "P")
		expect.falsy(player.PlayerGui.Hud.Window.Visible)
		ask(world, player, "Purchase", "Lullaby")
		world:step(0.3)
		expect.equal(#world.prompts, 0)
		expect.equal(next(actor(world, player).Owned), nil, "and Roblox is asked nothing")
		world:assertClean()
	end)

	test("only items with an ID are for sale, on whichever page they are", function()
		local world = server({ shop = false })
		local player = world:join({})
		local context = world.clients[player].context
		for _, where in { world.serverContext, context } do
			world:asContext(where, function() world:requireModule(world.shared.Logic.Shop).item("ChefHat").RobloxId = 55 end)
		end
		world:runScripts(world.client, "LocalScript", context)
		world:setScreen(player, "Phone")
		world:step(1.5)
		world:tap(player, "OpenShop")
		world:step(0.3)
		expect.truthy(shown(world, player, "GetChefHat"), "straight to the page that has something")
		expect.falsy(shown(world, player, "TabBoosts"), "no need to choose a page")
		for _, id in { "GetSunglasses", "GetPartyHat", "GetLullaby" } do expect.falsy(shown(world, player, id), id) end
	end)

	test("the whole way through the window: open, buy, wear, take off", function()
		local world = server()
		world.prices[shopId(world, "ChefHat")] = 61
		local player = join(world, { runClient = true, screen = "Phone" })
		Play.watch(world)
		world:step(60)
		expect.falsy(player.PlayerGui.Hud.Window.Visible, "nothing opens by itself")
		expect.equal(#world.prompts, 0)
		world:tap(player, "OpenShop")
		world:step(0.3)
		expect.truthy(hud(player, "GetMoreSlots").Face.Words.Text:find("199"), "the planned price until Roblox says otherwise")
		world:tap(player, "TabStyles")
		world:step(0.3)
		expect.falsy(shown(world, player, "GetMoreSlots"))
		expect.falsy(shown(world, player, "GetPartyHat"), "that one comes with the starter pack")
		local button = hud(player, "GetChefHat").Face.Words
		expect.truthy(button.Text:find("61"), `Roblox's own price counts, not {button.Text}`)
		world:tap(player, "GetChefHat")
		world:tap(player, "GetChefHat")
		world:tap(player, "GetSunglasses")
		world:step(0.3)
		expect.equal(#world.prompts, 1, "one window, not three")
		world:step(2)
		world:tap(player, "GetSunglasses")
		world:step(0.3)
		expect.equal(#world.prompts, 2, "they changed their mind, so ask for something else")
		pass(world, player, "ChefHat")
		world:step(2)
		expect.equal(pop(player), "Thank you! Have fun!")
		expect.equal(button.Text, "Take off")
		world:tap(player, "GetChefHat")
		world:step(0.5)
		expect.equal(button.Text, "Wear")
		expect.equal(dataOf(world, player).Wear.Hat, "")
		world:tap(player, "GetChefHat")
		world:step(0.5)
		expect.equal(dataOf(world, player).Wear.Hat, "ChefHat")
		pass(world, player, "StarterPack")
		world:step(0.5)
		expect.truthy(shown(world, player, "GetPartyHat"), "now it is theirs")
		world:tap(player, "TabBoosts")
		world:step(0.3)
		expect.equal(hud(player, "GetStarterPack").Face.Words.Text, "YOURS!")
		world:tap(player, "GetStarterPack")
		world:step(2)
		expect.equal(#world.prompts, 2)
		world:assertClean()
	end)

	test("the wake and lullaby buttons say why they are closed", function()
		local world = server()
		local player, friend = join(world, { runClient = true, screen = "Phone" }), join(world)
		world:tap(player, "OpenShop")
		local wake, lullaby = hud(player, "GetWakeGiant").Face.Words, hud(player, "GetLullaby").Face.Words
		local function text(label) world:step(0.5) return label.Text end
		expect.truthy(text(wake):find("75") and text(lullaby):find("35"))
		stand(world, friend, INSIDE)
		buy(world, friend, "WakeGiant")
		expect.equal(text(wake), "Awake!")
		expect.truthy(text(lullaby):find("35"), "now more than ever")
		world:step(25)
		expect.truthy(text(wake):match("^4:%d%d$"), text(wake))
		buy(world, friend, "Lullaby")
		expect.equal(text(lullaby), "Zzz...")
		buy(world, player, "Lullaby")
		world:step(0.6)
		expect.equal(pop(player), "Your lullaby is next!")
		local kept = hud(player, "Lullaby").Picture.Kept
		expect.truthy(world:isShown(kept))
		expect.equal(kept.Count.Text, "x1")
		world:step(130)
		expect.falsy(world:isShown(kept))
		expect.truthy(text(lullaby):find("35"))
		-- Someone who joins now sees the same clock.
		local late = join(world, { runClient = true })
		expect.near(mod(world, late, "State").wakeReadyAt, mod(world, player, "State").wakeReadyAt, 0.01)
		world:step(140)
		expect.truthy(text(wake):find("75"), text(wake))
	end)

	test("keys and gamepad open the shop, and a gamepad can use all of it", function()
		local world = server()
		local player = join(world, { runClient = true, screen = "Console" })
		world:keyDown(player, "DPadDown")
		world:step(0.3)
		expect.truthy(shown(world, player, "GetStarterPack"))
		local selected = as(world, player, function() return world:service("GuiService").SelectedObject end)
		expect.equal(selected, hud(player, "GetStarterPack"))
		expect.truthy(hud(player, "TabStyles").Selectable)
		world:keyDown(player, "ButtonB")
		expect.falsy(player.PlayerGui.Hud.Window.Visible)
		world:keyDown(player, "P")
		expect.truthy(player.PlayerGui.Hud.Window.Visible)
	end)

	test("Robux items never touch an avatar", function()
		-- The fake Roblox stops the game the moment anything about an avatar is changed. Buy it all.
		local world = server()
		local player = join(world, { runClient = true })
		stand(world, player, INSIDE)
		local config = world:asServer(function() return world:requireModule(world.shared.Config.ShopConfig) end)
		for _, item in config.Items do
			if item.Kind == "Pass" then pass(world, player, item.Id) else buy(world, player, item.Id) end
			world:step(1)
		end
		world:step(80)
		for _, child in player.Character:GetDescendants() do
			expect.falsy(child.Name:find("Hat_") or child.Name:find("Skin_"), child.Name)
		end
		world:assertClean()
	end)
end
