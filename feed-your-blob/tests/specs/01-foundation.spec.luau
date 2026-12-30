--!nonstrict
local roblox = require("@lune/roblox")
local World = require("../engine/world")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

return function(test, expect)
	test("the real game boots on the server and on clients", function()
		local world = World.new():boot()
		world:join({ runClient = true })
		world:join({ runClient = true, rig = "R6" })
		world:step(1)
		expect.equal(table.concat(world.logs, "|"), "Feed Your Blob: server ready|Feed Your Blob: client ready|Feed Your Blob: client ready")
		world:assertClean()
	end)

	test("a misspelled property is caught", function()
		local world = World.new()
		local part = world.environment.Instance.new("Part")
		expect.throws(function()
			part.Anchord = true
		end, "Anchord is not a valid member of Part")
		expect.throws(function()
			part.Anchored = "yes"
		end, "bool")
		expect.throws(function()
			world.environment.Instance.new("Prat")
		end, "Unable to create")
	end)

	test("AVATAR GUARD: every way of changing a player's look is blocked", function()
		for _, rig in { "R6", "R15" } do
			local world = World.new()
			local player = world:join({ rig = rig })
			local character = player.Character
			local new = world.environment.Instance.new
			local blocked = {
				function() new("Part").Parent = character end,
				function() new("Highlight").Parent = character.Head end,
				function() character:ScaleTo(0.2) end,
				function() character.Head.Transparency = 1 end,
				function() character.TheirFavoriteHat:Destroy() end,
				function() character.Humanoid.HipHeight = 9 end,
				function() character.Humanoid.JumpPower = 90 end,
				function() character.Head.Name = "Bighead" end,
				function() new("WeldConstraint").Part0 = character.HumanoidRootPart end,
				function() new("Highlight").Adornee = character end,
				function() character:SetAttribute("Tiny", true) end,
				function() character.Head:PivotTo(CFrame.new(0, 50, 0)) end,
			}
			for index, attempt in blocked do
				local ok, err = pcall(attempt)
				expect.falsy(ok, `{rig}: attempt {index} was allowed`)
				expect.truthy(tostring(err):find("AVATAR TOUCHED"), `{rig}: attempt {index} failed for another reason: {err}`)
			end
			character.Humanoid.WalkSpeed = 8
			character:PivotTo(CFrame.new(10, 3, 0))
			expect.equal(character.HumanoidRootPart.Position, Vector3.new(10, 3, 0))
		end
	end)

	test("the clock runs waits, delays and cancels in order", function()
		local world = World.new()
		local order = {}
		world:asServer(function()
			world.task.delay(2, table.insert, order, "delay 2")
			local cancelled = world.task.delay(1, table.insert, order, "never")
			world.task.spawn(function()
				world.task.wait(1)
				table.insert(order, "wait 1")
				world.task.cancel(cancelled)
				world.task.wait(2)
				table.insert(order, "wait 3")
			end)
			table.insert(order, "now")
		end)
		-- "never" was queued first for the same moment, so stop just before it.
		world:step(0.5)
		expect.equal(table.concat(order, ","), "now")
		world:step(3)
		expect.equal(order[#order], "wait 3")
		expect.near(world.scheduler.now, 3.5)
	end)

	test("remotes carry data only, and reach only the right client", function()
		local world = World.new({ lag = 0.2 }):boot()
		local a, b = world:join(), world:join()
		local remote = world:service("ReplicatedStorage").Remotes.Grab
		local got = {}
		world:asServer(function()
			remote.OnServerEvent:Connect(function(player, payload)
				table.insert(got, { player = player, payload = payload })
			end)
		end)
		local heardA, heardB = 0, 0
		world:asContext(world.clients[a].context, function()
			remote.OnClientEvent:Connect(function() heardA += 1 end)
		end)
		world:asContext(world.clients[b].context, function()
			remote.OnClientEvent:Connect(function() heardB += 1 end)
		end)
		local sent = { list = { 1, 2 }, fn = function() end }
		world:fire(a, remote, sent)
		sent.list[1] = 99
		expect.equal(#got, 0, "lag was ignored")
		world:step(0.3)
		expect.equal(got[1].player, a)
		expect.equal(got[1].payload.list[1], 1, "the server saw later edits")
		expect.equal(got[1].payload.fn, nil)
		world:asServer(function() remote:FireClient(b, "hi") end)
		world:step(0.3)
		expect.equal(heardA, 0)
		expect.equal(heardB, 1)
		world:assertClean()
	end)

	test("DataStores copy data, reject bad data and can fail on demand", function()
		local world = World.new()
		local result = {}
		world:asServer(function()
			world.task.spawn(function()
				local store = world:service("DataStoreService"):GetDataStore("Test")
				local value = { coins = 5 }
				store:SetAsync("a", value)
				value.coins = 99
				result.loaded = store:GetAsync("a").coins
				result.nan = pcall(store.SetAsync, store, "a", { coins = 0 / 0 })
				result.vector = pcall(store.SetAsync, store, "a", { at = Vector3.zero })
				world.dataStoreFailure = function() return true end
				result.outage = pcall(store.GetAsync, store, "a")
			end)
		end)
		world:step(2)
		expect.equal(result.loaded, 5)
		expect.equal(result.nan, false)
		expect.equal(result.vector, false)
		expect.equal(result.outage, false)
		world:assertClean()
	end)

	test("walking uses the humanoid's real speed", function()
		local world = World.new()
		local player = world:join()
		local start = world.scheduler.now
		expect.truthy(world:walkTo(player, Vector3.new(32, 3, 0)))
		expect.near(world.scheduler.now - start, 2, 0.1)
	end)

	test("background errors are reported, never swallowed", function()
		local world = World.new()
		world:asServer(function()
			world.task.delay(1, function() error("boom") end)
		end)
		world:step(2)
		expect.throws(function() world:assertClean() end, "boom")
	end)
end
