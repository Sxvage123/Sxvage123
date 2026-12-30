--!nonstrict
local World = require("../engine/world")

return function(test, expect)
	local KEY = "Player_7"

	-- A server with its own ID. Pass `stores` to share cloud data with another server.
	local function server(stores, options)
		options = options or {}
		options.stores, options.jobId = stores, options.jobId or "server"
		-- Only the saving system runs, so nothing else changes the numbers.
		local world = World.new(options):boot(true)
		world.PlayerData = world:asServer(function() return world:requireModule(world.server.Data) end)
		world:asServer(function() world.PlayerData.start() end)
		return world
	end
	local function data(world, player) return world.PlayerData.get(player) end
	local function saved(stores) return stores.Players_Live and stores.Players_Live[KEY] end
	-- Runs something on the server that may pause, and returns its result.
	local function call(world, fn, seconds)
		local result
		world:asServer(function() world.task.spawn(function() result = fn() end) end)
		world:step(seconds or 2)
		world:assertClean()
		return result
	end
	local function together(seconds, ...)
		for _ = 1, seconds * 10 do
			for _, world in { ... } do world:step(0.1) end
		end
	end
	local function join(world, wait)
		local player = world:join({ userId = 7 })
		world:step(wait or 1)
		return player
	end

	test("a new player starts from nothing, and their progress is there next time", function()
		local stores = {}
		local one = server(stores)
		local player = join(one)
		expect.equal(player:GetAttribute("SaveStatus"), "Ready")
		local mine = data(one, player)
		expect.equal(mine.Coins, 0)
		expect.equal(mine.Blob.Form, "Plain")
		mine.Coins, mine.Blob.Growth, mine.Blob.Eaten.Fire, mine.Book.Gold = 512.5, 90, 28, 1
		one:leave(player)
		one:step(1)
		one:assertClean()
		expect.equal(saved(stores).Lock, nil, "leaving must unlock the save")

		local two = server(stores, { jobId = "two" })
		local again = data(two, join(two))
		expect.equal(again.Coins, 512.5)
		expect.equal(again.Blob.Growth, 90)
		expect.equal(again.Blob.Eaten.Fire, 28)
		expect.equal(again.Book.Gold, 1)
		expect.truthy(again.LastSeen > 0)
	end)

	test("a crash loses at most one autosave, and the next server gets in once the lock is stale", function()
		local stores = {}
		local one = server(stores)
		local player = join(one)
		data(one, player).Coins = 100
		one:step(31)
		expect.equal(saved(stores).Data.Coins, 100, "autosave should have run")
		data(one, player).Coins = 130
		-- The server dies here: it is simply never stepped again.

		local two = server(stores, { epoch = one.epoch + 32 })
		local rejoined = join(two, 5)
		expect.equal(rejoined:GetAttribute("SaveStatus"), "Loading", "the lock is still fresh")
		expect.equal(rejoined:GetAttribute("SaveProblem"), "locked", "the screen needs to explain the wait")
		two:step(50)
		expect.equal(rejoined:GetAttribute("SaveStatus"), "Ready", "nobody should wait longer than a minute")
		expect.equal(rejoined:GetAttribute("SaveProblem"), nil)
		expect.equal(data(two, rejoined).Coins, 100)
		two:assertClean()
	end)

	test("two servers fighting over one player: the live one wins and nothing is overwritten", function()
		local stores = {}
		local one, two = server(stores), server(stores, { jobId = "two" })
		local first = join(one)
		data(one, first).Coins = 50
		local second = two:join({ userId = 7 })
		together(40, one, two)
		expect.equal(second:GetAttribute("SaveStatus"), "Loading", "the first server still owns it")
		-- The first server lets go; the second one picks up exactly where it stopped.
		one:leave(first)
		together(8, one, two)
		expect.equal(second:GetAttribute("SaveStatus"), "Ready")
		expect.equal(data(two, second).Coins, 50)
	end)

	test("a frozen server that wakes up later cannot overwrite newer progress", function()
		local stores = {}
		local one = server(stores)
		local first = join(one)
		data(one, first).Coins = 10
		one:step(31)
		local two = server(stores, { epoch = one.epoch + 300 })
		local second = join(two)
		expect.equal(second:GetAttribute("SaveStatus"), "Ready")
		data(two, second).Coins = 9999
		two:step(31)
		data(one, first).Coins = 11
		one:step(40)
		expect.equal(saved(stores).Data.Coins, 9999)
		expect.truthy(one.kicked and one.kicked[first], "they should be told instead of playing for nothing")
		two:step(31)
		expect.equal(saved(stores).Lock.Id, stores.Players_Live[KEY].Last)
	end)

	test("a write that lands between our read and our write is noticed", function()
		local stores = {}
		local one = server(stores)
		local player = join(one)
		data(one, player).Coins = 77
		local meddled = false
		one.beforeCommit = function(key)
			if not meddled then
				meddled = true
				stores.Players_Live[key] = { Version = 1, Data = { Coins = 5000 }, Lock = { Id = "other", Time = one.epoch + 9999 }, Last = "other" }
			end
		end
		one:step(31)
		expect.equal(saved(stores).Data.Coins, 5000)
	end)

	test("outage while joining: practice blob, a clear reason, and the real save is untouched", function()
		local stores = { Players_Live = { [KEY] = { Version = 1, Data = { Coins = 4321 } } } }
		local world = server(stores)
		world.dataStoreFailure = function() return true end
		local player = join(world, 40)
		expect.equal(player:GetAttribute("SaveStatus"), "Practice")
		expect.equal(player:GetAttribute("SaveProblem"), "offline")
		expect.equal(data(world, player).Coins, 0)
		data(world, player).Coins = 1
		-- Even when saving comes back, practice progress must not replace the real thing.
		world.dataStoreFailure = nil
		world:step(120)
		world:leave(player)
		world:step(5)
		expect.equal(saved(stores).Data.Coins, 4321)
		expect.equal(saved(stores).Lock, nil)
	end)

	test("a short hiccup while joining is invisible", function()
		local world = server({})
		local tries = 0
		world.dataStoreFailure = function() tries += 1 return tries <= 2 end
		expect.equal(join(world, 6):GetAttribute("SaveStatus"), "Ready")
	end)

	test("outage in the middle of play loses nothing once it ends, even past the stale time", function()
		local stores = {}
		local world = server(stores)
		local player = join(world)
		world.dataStoreFailure = function() return true end
		data(world, player).Coins = 600
		world:step(200)
		world.dataStoreFailure = nil
		world:step(31)
		expect.equal(saved(stores).Data.Coins, 600)
		expect.equal(world.kicked, nil)
	end)

	test("outage while leaving is retried until it works", function()
		local stores = {}
		local world = server(stores)
		local player = join(world)
		data(world, player).Coins = 88
		world.dataStoreFailure = function() return true end
		world:leave(player)
		world:step(5)
		world.dataStoreFailure = nil
		world:step(8)
		expect.equal(saved(stores).Data.Coins, 88)
		expect.equal(saved(stores).Lock, nil)
	end)

	test("writes that work but are reported as failed do not confuse anything", function()
		for _, lucky in { 1, 2, 3 } do
			local stores = {}
			local world = server(stores)
			local count = 0
			world.dataStoreFailure = function() count += 1 return count <= lucky and "after" end
			local player = join(world, 12)
			expect.equal(player:GetAttribute("SaveStatus"), "Ready", `load, {lucky} false failures`)
			data(world, player).Coins = 5
			count = 0
			world:leave(player)
			world:step(12)
			expect.equal(saved(stores).Data.Coins, 5)
			expect.equal(saved(stores).Lock, nil)
			for _, warning in world.warnings do expect.falsy(warning:find("another server"), warning) end
		end
	end)

	test("shutdown with a full server saves everyone inside the time limit, in any order", function()
		for _, playersLeave in { "first", "last", "never" } do
			local stores = {}
			local world = server(stores, { dataStoreDelay = 1.5 })
			local players = {}
			for id = 1, 6 do players[id] = world:join({ userId = id }) end
			world:step(5)
			for id, player in players do data(world, player).Coins = id * 10 end
			local late = world:join({ userId = 99 })
			world:step(0.5)
			local attempts = 0
			world.dataStoreFailure = function() attempts += 1 return attempts <= 8 end
			expect.truthy(world:close(playersLeave), "shutdown ran out of time")
			for id = 1, 6 do
				expect.equal(stores.Players_Live[`Player_{id}`].Data.Coins, id * 10)
				expect.equal(stores.Players_Live[`Player_{id}`].Lock, nil)
			end
			local lateSave = stores.Players_Live.Player_99
			expect.falsy(lateSave and lateSave.Lock, "someone who was still loading must not stay locked")
			expect.truthy(late)
			world:assertClean()
		end
	end)

	test("a total outage during shutdown still finishes before Roblox pulls the plug", function()
		local world = server({})
		join(world)
		world.dataStoreFailure = function() return true end
		expect.truthy(world:close())
	end)

	test("leaving and rejoining the same server at once keeps everything", function()
		local world = server({}, { dataStoreDelay = 0.8 })
		local player = join(world, 3)
		for round = 1, 5 do
			data(world, player).Coins += 10
			world:leave(player)
			-- One save plus one load. Any slower means it waited on its own lock.
			player = join(world, 2.2)
			expect.equal(player:GetAttribute("SaveStatus"), "Ready")
			expect.equal(data(world, player).Coins, round * 10)
		end
	end)

	test("rejoining waits for a slow final save instead of tripping over its lock", function()
		local stores, delay = {}, 0.1
		local world = server(stores, { dataStoreDelay = function() return delay end })
		local player = join(world)
		data(world, player).Coins = 3
		delay = 1
		world:leave(player)
		delay = 0.1
		player = join(world, 1.4)
		expect.equal(player:GetAttribute("SaveStatus"), "Ready")
		expect.equal(data(world, player).Coins, 3)
	end)

	test("leaving before the save has loaded unlocks it again", function()
		local stores = {}
		local world = server(stores, { dataStoreDelay = 2 })
		local player = join(world, 0.5)
		world:leave(player)
		world:step(6)
		expect.equal(saved(stores).Lock, nil)
		expect.equal(next(saved(stores).Data.Receipts), nil)
	end)

	test("leaving while waiting for a lock stops asking for it", function()
		local stores = { Players_Live = {} }
		local world = server(stores)
		stores.Players_Live[KEY] = { Version = 1, Data = {}, Lock = { Id = "other", Time = world.epoch }, Last = "other" }
		local player = join(world, 5)
		world:leave(player)
		world:step(4)
		local before = #world.storeCalls
		world:step(200)
		expect.equal(#world.storeCalls, before)
		expect.equal(saved(stores).Lock.Id, "other")
	end)

	test("shutting down while the only player is still loading leaves no lock behind", function()
		local stores = {}
		local world = server(stores, { dataStoreDelay = 2 })
		join(world, 0.5)
		expect.truthy(world:close("never"))
		expect.equal(saved(stores).Lock, nil)
	end)

	test("a slow old save cannot land on top of a newer one", function()
		local stores, delay = {}, 0.1
		local world = server(stores, { dataStoreDelay = function() return delay end })
		local player = join(world)
		data(world, player).Coins = 1
		delay = 6
		world:asServer(function() world.task.spawn(world.PlayerData.save, player) end)
		delay = 0.1
		data(world, player).Coins = 2
		expect.equal(call(world, function() return world.PlayerData.save(player) end, 10), true)
		expect.equal(saved(stores).Data.Coins, 2)
	end)

	test("damaged and newer saves are never touched", function()
		local cases = {
			damaged = { "just text", { Version = 1 }, { Data = {} }, { Version = "x", Data = {} } },
			newer = { { Version = 99, Data = { Coins = 5, Gems = 3 } } },
		}
		for reason, list in cases do
			for _, bad in list do
				local stores = { Players_Live = { [KEY] = bad } }
				local world = server(stores)
				local player = join(world, 3)
				expect.equal(player:GetAttribute("SaveStatus"), "Practice")
				expect.equal(player:GetAttribute("SaveProblem"), reason)
				world:step(60)
				world:leave(player)
				world:step(3)
				expect.truthy(saved(stores) == bad, `{reason} save was changed`)
			end
		end
	end)

	test("impossible values are repaired one by one, and the original is kept", function()
		local stores = { Players_Live = { [KEY] = { Version = 1, Data = {
			Coins = -5, Trophies = 2, Blob = { Growth = 1e300, Form = "Banana", Eaten = { Fire = 10, Toxic = "lots" } },
			Upgrades = "none", Receipts = { "a", 7, "b" }, Extra = "from a later update",
		} } } }
		local world = server(stores)
		local mine = data(world, join(world))
		expect.equal(mine.Coins, 0)
		expect.equal(mine.Trophies, 2)
		expect.equal(mine.Blob.Growth, 0)
		expect.equal(mine.Blob.Form, "Plain")
		expect.equal(mine.Blob.Eaten.Fire, 10)
		expect.equal(mine.Blob.Eaten.Toxic, nil)
		expect.equal(mine.Upgrades.CarrySlots, 0)
		expect.equal(table.concat(mine.Receipts, ","), "a,b")
		expect.equal(mine.Extra, "from a later update")
		expect.equal(saved(stores).Damaged.Coins, -5)
	end)

	test("a bug that makes coins NaN cannot poison the save", function()
		local stores = {}
		local world = server(stores)
		local player = join(world)
		data(world, player).Coins = 250
		world:step(31)
		data(world, player).Coins = 0 / 0
		data(world, player).Blob.Growth = 40
		world:step(31)
		expect.equal(saved(stores).Data.Coins, 250)
		expect.equal(saved(stores).Data.Blob.Growth, 40)
		expect.equal(data(world, player).Coins, 250)
		expect.truthy(world.warnings[1]:find("Coins"))
	end)

	test("old versions are migrated step by step, and a failed migration changes nothing", function()
		local stores = { Players_Live = { [KEY] = { Version = 1, Data = { Money = 40 } } } }
		local world = server(stores)
		local SaveStore = world:asServer(function() return world:requireModule(world.server.Data.SaveStore) end)
		local store = world:asServer(function() return world:service("DataStoreService"):GetDataStore("Players_Live") end)
		local options = {
			version = 3, clean = function() return {} end, staleSeconds = 90, lockedRetrySeconds = 1, loadRetries = {}, releaseRetries = {},
			migrations = {
				[1] = function(old) old.Coins, old.Money = old.Money, nil end,
				[2] = function() error("broken") end,
			},
		}
		local problem = call(world, function() return select(2, SaveStore.new(store, options):load(KEY, { 7 })) end)
		expect.equal(problem, "damaged")
		expect.equal(saved(stores).Version, 1)
		options.migrations[2] = function(old) old.Coins *= 10 end
		local session = call(world, function() return (SaveStore.new(store, options):load(KEY, { 7 })) end)
		expect.equal(session.Data.Coins, 400)
		expect.equal(saved(stores).Version, 3)
	end)

	test("a purchase and its receipt are saved together, once", function()
		local stores = {}
		local world = server(stores)
		local player = join(world)
		local function buy(id)
			return call(world, function()
				return world.PlayerData.grantPurchase(player, id, function(mine) mine.Coins += 1000 end)
			end)
		end
		expect.equal(buy("receipt-1"), true)
		expect.equal(saved(stores).Data.Coins, 1000)
		expect.equal(saved(stores).Data.Receipts[1], "receipt-1")
		expect.equal(buy("receipt-1"), true, "asked again: already given, so just say yes")
		expect.equal(data(world, player).Coins, 1000)

		-- Saving fails: do not tell Roblox it is done, and do not give it twice on the next try.
		world.dataStoreFailure = function() return true end
		expect.equal(buy("receipt-2"), false)
		world.dataStoreFailure = nil
		expect.equal(buy("receipt-2"), true)
		expect.equal(saved(stores).Data.Coins, 2000)

		-- Asked twice at the very same moment.
		call(world, function()
			for _ = 1, 2 do
				world.task.spawn(world.PlayerData.grantPurchase, player, "receipt-3", function(mine) mine.Coins += 1000 end)
			end
		end)
		expect.equal(saved(stores).Data.Coins, 3000)
	end)

	test("leaving in the middle of a purchase neither loses it nor gives it twice", function()
		local stores = {}
		local world = server(stores, { dataStoreDelay = 0.5 })
		local player = join(world, 2)
		local function grant(mine) mine.Coins += 1000 end
		world:asServer(function() world.task.spawn(world.PlayerData.grantPurchase, player, "r", grant) end)
		world:step(0.1)
		world:leave(player)
		world:step(5)
		player = join(world, 3)
		expect.equal(call(world, function() return world.PlayerData.grantPurchase(player, "r", grant) end), true)
		expect.equal(saved(stores).Data.Coins, 1000)
	end)

	test("nobody pays in practice mode, while loading, or for a purchase that breaks", function()
		local world = server({})
		world.dataStoreFailure = function() return true end
		local player = world:join({ userId = 7 })
		local function buy() return world.PlayerData.grantPurchase(player, "r", function() end) end
		expect.equal(call(world, buy, 0.5), false)
		world:step(40)
		expect.equal(player:GetAttribute("SaveStatus"), "Practice")
		expect.equal(call(world, buy, 0.5), false)
		expect.equal(world.PlayerData.isSaving(player), false)

		local other = server({})
		local buyer = join(other)
		expect.equal(call(other, function() return other.PlayerData.grantPurchase(buyer, "r", function() error("oops") end) end), false)
		expect.equal(#data(other, buyer).Receipts, 0)
	end)

	test("the receipt list stays short", function()
		local world = server({})
		local player = join(world)
		for index = 1, 230 do table.insert(data(world, player).Receipts, `old-{index}`) end
		call(world, function() return world.PlayerData.grantPurchase(player, "new", function() end) end)
		local receipts = data(world, player).Receipts
		expect.equal(#receipts, 200)
		expect.equal(receipts[200], "new")
	end)

	test("Studio: an unpublished place is playable at once, and tests never touch live saves", function()
		local unpublished = server({}, { isStudio = true, unpublished = true })
		local player = join(unpublished, 0.2)
		expect.equal(player:GetAttribute("SaveStatus"), "Practice")
		expect.truthy(data(unpublished, player))

		local stores = { Players_Live = { [KEY] = { Version = 1, Data = { Coins = 9 } } } }
		local studio = server(stores, { isStudio = true })
		expect.equal(data(studio, join(studio)).Coins, 0)
		expect.equal(saved(stores).Lock, nil)
		expect.truthy(stores.Players_Studio[KEY])
	end)

	test("other services hear about ready and leaving players, and get the last word", function()
		local stores = {}
		local world = server(stores)
		local ready = 0
		world:asServer(function()
			world.PlayerData.onReady(function() ready += 1 end)
			world.PlayerData.onLeaving(function(_, mine) mine.Coins += 7 end)
			world.PlayerData.onLeaving(function() error("a broken listener") end)
		end)
		local player = join(world)
		world:asServer(function() world.PlayerData.onReady(function() ready += 10 end) end)
		expect.equal(ready, 11)
		world:leave(player)
		world:step(1)
		expect.equal(saved(stores).Data.Coins, 7)
	end)

	test("a full server stays far under Roblox's request limits", function()
		local world = server({})
		for id = 1, 6 do world:join({ userId = id }) end
		world:step(600)
		local perMinute = #world.storeCalls / 10
		-- Writes allowed: 300 + 20 per player each minute, shared by every server.
		expect.truthy(perMinute <= 6 * 20 * 0.2, `{perMinute} requests a minute`)
	end)

	test("nothing about avatars is ever saved", function()
		local stores = {}
		local world = server(stores)
		join(world, 40)
		local function scan(value)
			for key, item in value do
				local name = tostring(key):lower()
				for _, word in { "avatar", "character", "scale", "rig", "shirt", "accessor", "body" } do
					expect.falsy(name:find(word), `saved a field called {key}`)
				end
				if type(item) == "table" then scan(item) end
			end
		end
		scan(saved(stores))
	end)
end
