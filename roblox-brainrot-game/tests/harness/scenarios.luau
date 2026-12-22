--!nocheck
-- One entry per rule in CONTRACT.md. Expected numbers come from Config, so balance changes do not break these.
return function(host, T, Mock, D)
	local Vector3 = T.globals.Vector3
	local S = {}
	local function scenario(name, run)
		table.insert(S, { name, run })
	end
	local function eq(got, want, what)
		if got ~= want then
			error(`{what}: expected {tostring(want)}, got {tostring(got)}`, 2)
		end
	end
	local RICH = { StartingCash = 1000000 }
	-- Two players; the first owns `n` characters. No income, so cash only moves when somebody trades.
	local function pair(options, n)
		options.incomes = options.incomes or 0
		options.prices = options.prices or 1000
		options.config = options.config or RICH
		local W = D.boot(options)
		local a, b = D.joinReady(W, 101, "Ann"), D.joinReady(W, 102, "Bob")
		local model
		for _ = 1, n or 1 do
			model = a:buy()
		end
		return W, a, b, model
	end
	-- A second server using the same saves.
	local function nextServer(W, options)
		options = options or {}
		options.cloud = W.cloud
		options.epoch = W.epoch + W.clock + (options.after or 60)
		options.jobId = options.jobId or "job-later"
		options.incomes, options.prices, options.config = options.incomes or 0, options.prices or 1000, options.config or RICH
		return D.boot(options)
	end
	local function total(...)
		local n = 0
		for _, c in { ... } do
			n += c:units()
		end
		return n
	end

	scenario("boot: map, state and spawn", function()
		local W = D.boot()
		eq(#W.map.plots, W.config.MaxPlayers, "plots")
		local c = D.joinReady(W, 101, "Ann")
		local s = c.state
		eq(s.cash, W.config.StartingCash, "starting cash")
		eq(s.slots, W.config.BaseSlots, "slots")
		eq(s.rebirths, 0, "rebirths")
		eq(s.rebirthCost, W.config.RebirthBaseCost, "rebirth cost")
		eq(c:units(), 0, "inventory")
		eq(s.plotIndex, c.player:GetAttribute("PlotIndex"), "plotIndex")
		assert((c:root().Position - c:plot().spawn.Position).Magnitude < 1, "did not spawn at the base")
		c:die()
		W.sleep(W.service("Players").RespawnTime + 1)
		assert(c:root() and (c:root().Position - c:plot().spawn.Position).Magnitude < 1, "did not respawn at the base")
	end)

	scenario("format: numbers and times", function()
		local W = D.boot()
		local F = W.require(W.shared:FindFirstChild("Format"))
		for input, want in { [0] = "0", [999] = "999", [1000] = "1K", [1254321] = "1.25M", [999999] = "999K", [5e9] = "5B" } do
			eq(F.short(input), want, `short({input})`)
		end
		eq(F.time(65), "1:05", "time(65)")
		eq(F.time(0), "0:00", "time(0)")
	end)

	scenario("characters: every model and mutation follows the contract", function()
		local W = D.boot()
		local build = W.require(W.shared:FindFirstChild("CharacterBuilder")).build
		local wrongCount = {}
		local function check(model, id, mutation, minParts)
			local root, parts = model.PrimaryPart, 0
			eq(model.Name, id, "model name")
			assert(root and root.Name == "Root" and root.Anchored and root.Transparency == 1, `{id}: bad Root`)
			eq(model:GetAttribute("CharacterId"), id, "CharacterId")
			eq(model:GetAttribute("Mutation"), mutation, "Mutation")
			local welded = {}
			for _, d in model:GetDescendants() do
				if d.ClassName == "WeldConstraint" or d.ClassName == "Weld" then
					welded[d.Part0], welded[d.Part1] = true, true
				end
			end
			local lowest, highest = math.huge, -math.huge
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") and d ~= root then
					parts += 1
					assert(not d.Anchored and d.Massless and not d.CanCollide, `{id}.{d.Name}: must be unanchored, massless and not collide`)
					assert(welded[d], `{id}.{d.Name}: not welded`)
					lowest, highest = math.min(lowest, d.Position.Y), math.max(highest, d.Position.Y)
				end
			end
			if parts < minParts or parts > (if mutation == "Glitched" then 51 else 45) then
				table.insert(wrongCount, `{id} {mutation}: {parts}`)
			end
			local feet = root.Position.Y - root.Size.Y / 2
			local tall = if W.characters.ById[id].rarity == "Cosmic" then 8 else 5
			assert(lowest >= feet - 0.1, `{id}: a part's centre is below its feet`)
			assert(highest <= feet + tall * 1.4, `{id}: {highest - feet} studs tall, meant to be about {tall}`)
		end
		for _, c in W.characters.List do
			for mutation in W.config.Mutations do
				check(build(c.id, mutation), c.id, mutation, 15)
			end
		end
		-- An imported Blender model replaces the built one.
		local new = W.newForTest
		local folder = W.service("ReplicatedStorage"):FindFirstChild("BrainrotModels")
		local import = new("Model", "Sockodile")
		for i = 1, 3 do
			local mesh = new("MeshPart", `Mesh{i}`)
			mesh.Size = Vector3.new(20, 10, 20)
			mesh.Position = Vector3.new(500, i * 10, -40)
			mesh.Anchored = true
			mesh.Parent = import
		end
		import.Parent = folder
		local mesh = new("MeshPart", "OctoDJ")
		mesh.Size = Vector3.new(1, 2, 1)
		mesh.Parent = folder
		check(build("Sockodile", "Golden"), "Sockodile", "Golden", 1)
		check(build("OctoDJ"), "OctoDJ", "Normal", 1)
		assert(#wrongCount == 0, `part count outside 15 to 45: {table.concat(wrongCount, ", ")}`)
	end)

	scenario("belt: spawns, moves at the set speed and cleans up", function()
		local W = D.boot()
		local first = D.beltCharacter(W)
		local from, at = first.PrimaryPart.Position, W.clock
		W.sleep(4)
		local speed = (first.PrimaryPart.Position - from).Magnitude / (W.clock - at)
		assert(math.abs(speed - W.config.ConveyorSpeed) < 0.5, `belt speed is {speed}`)
		W.sleep(120)
		local length = (W.map.conveyorEnd.Position - W.map.conveyorStart.Position).Magnitude
		local expected = length / W.config.ConveyorSpeed / W.config.SpawnInterval
		local count = #D.brainrots(W)
		assert(math.abs(count - expected) <= 2, `{count} characters on the belt, expected about {expected}`)
		D.checkWorld(W)
	end)

	scenario("buy: charged once, walks home, earns, collects", function()
		local W = D.boot({ config = RICH })
		local c = D.joinReady(W, 101, "Ann")
		local model = c:buy()
		local def = W.characters.ById[model:GetAttribute("CharacterId")]
		eq(c.state.cash, RICH.StartingCash - def.price, "cash after buying")
		eq(c:units(), 1, "inventory")
		assert(c.state.index[def.id], "not in the index")
		D.checkSettled(W)
		local before, at = c.state.pending, W.clock
		W.sleep(20)
		local earned, want = c.state.pending - before, def.income * (W.clock - at)
		assert(math.abs(earned - want) <= def.income * 1.5, `earned {earned} in 20 s, expected about {want}`)
		local cash, pending = c.state.cash, c.state.pending
		c:standOn(c:plot().collectPart)
		W.sleep(0.5)
		assert(c.state.cash >= cash + math.floor(pending) and c.state.pending < pending, "the pad did not collect")
		c:goHome()
		W.sleep(5)
		cash = c.state.cash
		c:fire("Collect")
		W.sleep(0.3)
		assert(c.state.cash > cash, "the Collect remote did not collect")
		c:teleport(W.map.lobbySpawn.Position)
		W.sleep(5)
		cash = c.state.cash
		c:fire("Collect")
		W.sleep(0.3)
		eq(c.state.cash, cash, "collecting from the lobby")
	end)

	for _, deferred in { false, true } do
		scenario(`buy: two buyers and two clicks in one frame{if deferred then " (deferred signals)" else ""}`, function()
			local W, a, b = pair({ deferredSignals = deferred }, 0)
			local model = D.beltCharacter(W)
			a:approach(model)
			b:approach(model)
			local prompt = D.prompt(model, "Buy")
			for _, c in { a, b, a, b } do
				W.fireOn(prompt, "Triggered", c.player)
			end
			W.sleep(30)
			eq(total(a, b), 1, "characters bought")
			eq(a.state.cash + b.state.cash, 2 * RICH.StartingCash - 1000, "cash of both players")
			D.checkSettled(W)
		end)
	end

	scenario("buy: too poor, too far, base full", function()
		local W = D.boot({ prices = 1000, incomes = 0, config = { StartingCash = 2500, BaseSlots = 1 } })
		local c = D.joinReady(W, 101, "Ann")
		local far = D.beltCharacter(W)
		c:goHome()
		c:forceTrigger(far, "Buy")
		W.sleep(0.3)
		eq(c.state.cash, 2500, "cash after an out-of-range buy")
		c:buy()
		local notices = #c.notices
		c:hold(D.beltCharacter(W), "Buy")
		W.sleep(0.3)
		eq(c.state.cash, 1500, "cash after buying with a full base")
		assert(#c.notices > notices, "no notice about the full base")
		eq(c:units(), 1, "inventory")

		W = D.boot()
		c = D.joinReady(W, 101, "Ann")
		local cash = c.state.cash
		local dear = D.beltCharacter(W, function(m)
			return W.characters.ById[m:GetAttribute("CharacterId")].price > cash
		end)
		c:hold(dear, "Buy")
		W.sleep(0.3)
		eq(c:units(), 0, "bought without enough cash")
		eq(c.state.cash, cash, "charged without enough cash")
	end)

	scenario("broke: a player with nothing can still buy", function()
		local W = D.boot({ config = { StartingCash = 0 } })
		local c = D.joinReady(W, 101, "Ann")
		W.sleep(3)
		local cheapest = math.huge
		for _, def in W.characters.List do
			cheapest = math.min(cheapest, def.price)
		end
		assert(c.state.cash >= cheapest, `stuck with {c.state.cash} cash`)
	end)

	scenario("steal: carried home, changes hands once", function()
		local W, a, b, model = pair({})
		assert(b:grab(model, a), "could not steal")
		eq(model:GetAttribute("State"), "Carried", "State")
		eq(b.player.Character:FindFirstChildOfClass("Humanoid").WalkSpeed, W.config.CarrySpeed, "carry speed")
		W.sleep(0.2)
		eq(b.state.carrying, model:GetAttribute("CharacterId"), "state.carrying")
		-- The owner cannot cash in what is being carried off.
		a:goHome()
		a:fire("Sell", 1)
		W.sleep(0.3)
		eq(a.state.cash, RICH.StartingCash - 1000, "owner's cash")
		local offset = model.PrimaryPart.Position - b:root().Position
		assert(b:walkHome(a:plot()), "never got home")
		assert(offset.Magnitude < 12, "the character is not with its thief")
		W.sleep(1)
		eq(b:units(), 1, "thief's inventory")
		eq(a:units(), 0, "owner's inventory")
		eq(b.player:GetAttribute("Carrying"), nil, "Carrying")
		eq(b.state.carrying, nil, "state.carrying")
		eq(b.player.Character:FindFirstChildOfClass("Humanoid").WalkSpeed, W.config.WalkSpeed, "walk speed")
		D.checkSettled(W)
	end)

	scenario("steal: refused with a full base, twice at once, or your own", function()
		local W, a, b = pair({ config = { StartingCash = 1000000, BaseSlots = 1 } })
		b:buy()
		local mine = D.owned(W, a.userId)[1]
		assert(not b:grab(mine, a), "stole with a full base")
		assert(not a:grab(mine, a), "stole from itself")
		local W2, x, y, model = pair({ deferredSignals = true }, 2)
		local z = D.joinReady(W2, 103, "Cat")
		y:approach(model, x:plot())
		z:approach(model, x:plot())
		local prompt = D.prompt(model, "Steal")
		W2.fireOn(prompt, "PromptButtonHoldBegan", y.player)
		W2.fireOn(prompt, "PromptButtonHoldBegan", z.player)
		W2.sleep(W2.config.StealHoldTime + 0.1)
		W2.fireOn(prompt, "Triggered", y.player)
		W2.fireOn(prompt, "Triggered", z.player)
		W2.sleep(0.1)
		D.checkWorld(W2)
		eq(#D.owned(W2, x.userId, "Carried"), 1, "carried characters")
		local other = D.owned(W2, x.userId, "Placed")[1]
		assert(not y:hold(other, "Nothing"), "unexpected prompt")
		y:hold(other, "Steal", x:plot())
		eq(#D.owned(W2, x.userId, "Carried"), 1, "one thief took two")
	end)

	scenario("steal: slapped, killed or gone, it returns to its owner", function()
		local W, a, b, model = pair({})
		local function returned(how)
			W.sleep(0.3)
			eq(model:GetAttribute("State"), "Placed", `{how}: State`)
			eq(model:GetAttribute("OwnerUserId"), a.userId, `{how}: owner`)
			eq(a:units(), 1, `{how}: owner's inventory`)
			D.checkSettled(W)
		end
		assert(b:grab(model, a), "could not steal")
		a:teleport(b:root().Position + Vector3.new(W.config.SlapRange * 4, 0, 0), b:root().Position)
		a:fire("Slap")
		W.sleep(W.config.SlapCooldown + 0.1)
		assert(b.player:GetAttribute("Carrying"), "slapped from far away")
		a:teleport(b:root().Position + Vector3.new(4, 0, 0), b:root().Position)
		a:fire("Slap")
		W.sleep(0.1)
		eq(b.player:GetAttribute("Carrying"), nil, "slap: Carrying")
		eq(b.player:GetAttribute("Stunned"), true, "Stunned")
		returned("slap")
		W.sleep(W.config.StunTime + 0.5)
		assert(not b.player:GetAttribute("Stunned"), "still stunned")

		assert(b:grab(model, a), "could not steal again after a slap")
		b:die()
		W.sleep(0.2)
		eq(b.player:GetAttribute("Carrying"), nil, "death: Carrying")
		returned("death")
		W.sleep(8) -- respawning inside the own base must not deliver anything
		eq(b:units(), 0, "delivered by respawning")

		assert(b:grab(model, a), "could not steal again after dying")
		W.removePlayer(b.player)
		returned("leaving")
	end)

	scenario("steal: the owner leaves, the save still has it", function()
		local W, a, b, model = pair({})
		assert(b:grab(model, a), "could not steal")
		W.removePlayer(a.player)
		W.sleep(0.2)
		eq(b.player:GetAttribute("Carrying"), nil, "Carrying")
		b:goHome()
		W.sleep(10)
		eq(b:units(), 0, "thief's inventory")
		a = D.joinReady(W, 101, "Ann")
		eq(a:units(), 1, "owner's inventory after rejoining")
		D.checkSettled(W)
	end)

	scenario("steal: teleporting home or skipping the hold does not work", function()
		local W, a, b, model = pair({})
		b:approach(model, a:plot())
		b:forceTrigger(model, "Steal")
		eq(b.player:GetAttribute("Carrying"), nil, "stole without holding")
		b:goHome()
		W.fireOn(D.prompt(model, "Steal"), "PromptButtonHoldBegan", b.player)
		W.sleep(W.config.StealHoldTime + 0.1)
		b:forceTrigger(model, "Steal")
		eq(b.player:GetAttribute("Carrying"), nil, "stole from across the map")
		assert(b:grab(model, a), "could not steal")
		b:goHome()
		W.sleep(0.3)
		eq(b:units(), 0, "delivered instantly by teleporting")
	end)

	scenario("lock: blocks thieves, ejects them, expires and cools down", function()
		local W, a, b, model = pair({})
		local C, plot = W.config, a:plot()
		b:approach(model, plot)
		a:lock()
		a:goHome()
		W.sleep(0.2)
		assert(plot.shield.CanCollide and plot.shield.Transparency < 1, "the shield is not up")
		assert(math.abs(a.state.lockedUntil - (W.epoch + W.clock) - C.LockDuration) < 1, "lockedUntil is wrong")
		assert((b:root().Position - model.PrimaryPart.Position).Magnitude > 12, "the intruder was not thrown out")
		assert(not b:grab(model, a), "stole through the shield")
		b:goHome()
		W.sleep(C.LockDuration - 2)
		assert(plot.shield.CanCollide, "the shield dropped early")
		W.sleep(3)
		assert(not plot.shield.CanCollide, "the shield never dropped")
		a:lock()
		a:goHome()
		assert(not plot.shield.CanCollide, "locked again during the cooldown")
		assert(b:grab(model, a), "could not steal once the shield was down")
		b:die()
		W.sleep(C.LockCooldown)
		a:lock()
		assert(plot.shield.CanCollide, "could not lock after the cooldown")
		D.checkSettled(W)
	end)

	scenario("sell: half price, once, only yours, only from home", function()
		local W, a, b, model = pair({}, 2)
		local start = RICH.StartingCash - 2000
		b:approach(model, a:plot())
		b:hold(model, "Sell", a:plot())
		b:fire("Sell", 1)
		a:teleport(W.map.lobbySpawn.Position)
		a:fire("Sell", 1)
		W.sleep(0.5)
		eq(a.state.cash, start, "cash before selling")
		eq(b.state.cash, RICH.StartingCash, "cash of a player who sold nothing")
		a:goHome()
		a:fire("Sell", 1)
		a:fire("Sell", 1)
		W.sleep(0.5)
		a:fire("Sell", 1)
		W.sleep(0.5)
		eq(a.state.cash, start + 1000 * W.config.SellFraction, "cash after selling slot 1")
		eq(a:units(), 1, "inventory")
		assert(a:hold(D.owned(W, a.userId)[1], "Sell", a:plot()), "no Sell prompt")
		W.sleep(0.3)
		eq(a.state.cash, start + 2000 * W.config.SellFraction, "cash after selling both")
		eq(D.checkSettled(W), 0, "owned characters")
	end)

	scenario("rebirth: needs the cash, wipes, keeps the index", function()
		local W = D.boot({ prices = 1000, incomes = 0, config = { StartingCash = 50000, RebirthBaseCost = 50000 } })
		local c = D.joinReady(W, 101, "Ann")
		local id = c:buy():GetAttribute("CharacterId")
		c:fire("Rebirth")
		W.sleep(1.5)
		eq(c.state.rebirths, 0, "rebirth without enough cash")
		c:fire("Sell", 1)
		W.sleep(0.5)
		W.config.RebirthBaseCost = 1000
		c:buy()
		c:fire("Rebirth")
		c:fire("Rebirth")
		W.sleep(1.5)
		eq(c.state.rebirths, 1, "rebirths")
		eq(c:units(), 0, "inventory")
		eq(c.state.cash, W.config.StartingCash, "cash")
		eq(c.state.pending, 0, "pending")
		eq(c.state.slots, W.config.BaseSlots + W.config.SlotsPerRebirth, "slots")
		eq(c.state.rebirthCost, 1000 * W.config.RebirthCostGrowth, "next cost")
		assert(c.state.index[id], "the index was lost")
		D.checkSettled(W)
	end)

	scenario("rebirth: during a theft, by either side", function()
		local W, a, b, model = pair({})
		assert(b:grab(model, a), "could not steal")
		a:fire("Rebirth")
		W.sleep(0.3)
		eq(a.state.rebirths, 1, "owner's rebirths")
		eq(total(a, b), 0, "characters left after the owner rebirthed")
		eq(b.player:GetAttribute("Carrying"), nil, "Carrying")
		b:goHome()
		W.sleep(10)
		eq(D.checkSettled(W), 0, "owned characters")
		model = a:buy()
		assert(b:grab(model, a), "could not steal")
		b:fire("Rebirth")
		W.sleep(0.3)
		eq(b.state.rebirths, 1, "thief's rebirths")
		eq(a:units(), 1, "owner's inventory after the thief rebirthed")
		eq(D.checkSettled(W), 1, "owned characters")
	end)

	scenario("save: everything survives a restart", function()
		local W = D.boot({ config = RICH, mutations = true })
		local c = D.joinReady(W, 101, "Ann")
		for _ = 1, 3 do
			c:buy()
		end
		W.sleep(5)
		local before = c.state
		W.shutdown()
		local W2 = nextServer(W, { mutations = true })
		c = D.joinReady(W2, 101, "Ann")
		eq(c.state.cash, before.cash, "cash")
		assert(c.state.pending >= before.pending, "pending was lost")
		eq(D.count(c.state.index), D.count(before.index), "index")
		eq(c:units(), 3, "inventory")
		for slot, entry in before.inventory do
			local now = c.state.inventory[slot]
			assert(now and now.id == entry.id and now.mutation == entry.mutation, `slot {slot} changed`)
		end
		D.checkSettled(W2)
	end)

	scenario("save: leaving while a purchase is still walking", function()
		local W, a = pair({}, 0)
		assert(a:hold(D.beltCharacter(W), "Buy"), "could not buy")
		W.sleep(0.5)
		W.removePlayer(a.player)
		W.sleep(5)
		a = D.joinReady(W, 101, "Ann")
		eq(a:units(), 1, "inventory")
		eq(a.state.cash, RICH.StartingCash - 1000, "cash")
		D.checkSettled(W)
	end)

	scenario("save: a failed load never overwrites the save", function()
		local W = pair({})
		W.shutdown()
		for _, heal in { 20, 200 } do -- while the server still retries, and long after it gave up
			local W2 = nextServer(W)
			W2.expectSaveTrouble = true
			W2.cloud.fail = function()
				return true
			end
			local c = D.join(W2, 101, "Ann")
			W2.sleep(heal)
			W2.cloud.fail = nil
			W2.sleep(W2.config.AutosaveInterval * 2)
			if c:online() then
				W2.removePlayer(c.player)
			end
			W2.shutdown()
			local W3 = nextServer(W2, { after = 1000 })
			local again = D.joinReady(W3, 101, "Ann")
			eq(again:units(), 1, "inventory after a failed load")
			eq(again.state.cash, RICH.StartingCash - 1000, "cash after a failed load")
			W3.shutdown()
			W.epoch += 10000
		end
	end)

	scenario("save: flaky service, lost replies", function()
		local W, a = pair({}, 0)
		W.expectSaveTrouble = true
		local n = 0
		W.cloud.fail = function()
			n += 1
			return if n % 3 == 0 then nil elseif n % 3 == 1 then "lostReply" else true
		end
		a:buy()
		W.shutdown()
		W.cloud.fail = nil
		local W2 = nextServer(W)
		a = D.joinReady(W2, 101, "Ann")
		eq(a:units(), 1, "inventory")
		eq(a.state.cash, RICH.StartingCash - 1000, "cash")
	end)

	scenario("save: leaving during a load whose reply was lost leaves no lock behind", function()
		local W = D.boot()
		W.expectSaveTrouble = true
		W.cloud.fail = function()
			return "lostReply" -- the lock is taken, but the server is told the request failed
		end
		local c = D.join(W, 101, "Ann")
		W.sleep(1)
		W.cloud.fail = nil
		W.removePlayer(c.player)
		W.sleep(10)
		D.joinReady(W, 101, "Ann")
	end)

	scenario("save: a crashed server's lock expires", function()
		local W = pair({})
		W.sleep(W.config.AutosaveInterval + 10) -- autosaved, then the server vanishes without a shutdown
		local W2 = nextServer(W, { after = 3600 })
		eq(D.joinReady(W2, 101, "Ann"):units(), 1, "inventory after a crash")
	end)

	scenario("save: the same player on two servers", function()
		local W, a = pair({})
		local W2 = nextServer(W, { after = 0 })
		W2.expectSaveTrouble = true
		local ghost = D.join(W2, 101, "Ann")
		W2.sleep(20)
		assert(ghost.state == nil, "loaded while another server holds the save")
		W2.sleep(100)
		W2.shutdown()
		a:buy()
		W.shutdown()
		local W3 = nextServer(W, { after = 1000 })
		eq(D.joinReady(W3, 101, "Ann"):units(), 2, "inventory")
	end)

	scenario("save: Studio without API access is playable", function()
		for _, mode in { "noaccess", "unpublished" } do
			local cloud = Mock.newCloud()
			cloud.mode = mode
			local W = D.boot({ cloud = cloud, studio = true, prices = 10 })
			W.expectSaveTrouble = true
			local c = D.joinReady(W, -1, "Player1") -- Studio's test players have negative ids
			c:buy()
			W.sleep(W.config.AutosaveInterval * 2)
			W.shutdown()
			eq(D.count(cloud.data), 0, "stores written")
		end
	end)

	scenario("save: a crash after a theft never duplicates", function()
		for i = 0, 6 do
			local W, a, b, model = pair({ seed = host.seed + i })
			assert(b:grab(model, a) and b:walkHome(a:plot()), "could not steal")
			W.sleep(i * 1.7) -- and the server dies here
			local W2 = nextServer(W, { after = 7200 })
			local units = total(D.joinReady(W2, 101, "Ann"), D.joinReady(W2, 102, "Bob"))
			assert(units <= 1, `{units} copies after a crash {i * 1.7} s after the theft`)
		end
	end)

	scenario("save: a stolen character is not saved twice while the victim's save fails", function()
		for _, thiefLeaves in { true, false } do
			local W, a, b, model = pair({})
			W.expectSaveTrouble = true
			W.sleep(W.config.AutosaveInterval + 10) -- the victim's save holds the character
			assert(b:grab(model, a), "could not steal")
			W.cloud.fail = function(_, key)
				return string.find(key, "101", 1, true) ~= nil
			end
			assert(b:walkHome(a:plot()), "never got home")
			eq(b:units(), 1, "thief's inventory")
			W.sleep(1)
			if thiefLeaves then
				W.removePlayer(b.player)
			end
			W.sleep(W.config.AutosaveInterval + 10) -- and then the server dies
			W.cloud.fail = nil
			local W2 = nextServer(W, { after = 7200 })
			eq(total(D.joinReady(W2, 101, "Ann"), D.joinReady(W2, 102, "Bob")), 1, "copies")
		end
	end)

	scenario("offline: pays the reduced rate up to the cap", function()
		local W, a = pair({ incomes = 10 })
		W.sleep(5)
		W.shutdown()
		local C = W.config
		local saved = a.state.pending
		local W2 = nextServer(W, { incomes = 10, after = 1000 })
		local c = D.joinReady(W2, 101, "Ann")
		local gain, want = c.state.pending - saved, 1000 * 10 * C.OfflineRate
		assert(math.abs(gain - want) < 150, `offline gain {gain}, expected about {want}`)
		saved = c.state.pending
		W2.shutdown()
		local W3 = nextServer(W2, { incomes = 10, after = C.OfflineMaxSeconds * 10 })
		gain, want = D.joinReady(W3, 101, "Ann").state.pending - saved, C.OfflineMaxSeconds * 10 * C.OfflineRate
		assert(math.abs(gain - want) < 150, `capped offline gain {gain}, expected about {want}`)
	end)

	scenario("events: announced, applied and ended", function()
		local W = D.boot({ events = true })
		local C, workspace = W.config, W.service("Workspace")
		local seen = {}
		for _ = 1, 12 do
			assert(D.waitUntil(W, C.EventInterval + 20, function()
				return workspace:GetAttribute("EventId")
			end), "no event")
			local id = workspace:GetAttribute("EventId")
			seen[id] = true
			local left = workspace:GetAttribute("EventEndsAt") - (W.epoch + W.clock)
			assert(math.abs(left - C.EventDuration) < 1, `EventEndsAt is {left} s away`)
			W.sleep(C.EventDuration + 2)
			eq(workspace:GetAttribute("EventId"), nil, "EventId after the event")
		end
		for id in seen do
			local known = false
			for _, event in C.Events do
				known = known or event.id == id
			end
			assert(known, `unknown event {id}`)
		end
		assert(D.count(seen) >= 3, "the same events keep repeating")
	end)

	scenario("server full: one player too many, then a base frees up", function()
		local W = D.boot()
		local all, plots = {}, {}
		for i = 1, W.config.MaxPlayers do
			all[i] = D.joinReady(W, 200 + i)
			local index = all[i].player:GetAttribute("PlotIndex")
			assert(not plots[index], "two players share a base")
			plots[index] = true
		end
		local extra = D.join(W, 300)
		W.sleep(5)
		assert(not extra:online(), "no base, but still here")
		W.removePlayer(all[3].player)
		W.sleep(5)
		D.joinReady(W, 301)
		D.checkSettled(W)
	end)

	local JUNK = { 0, -1, 1.5, 1e308, math.huge, -math.huge, 0 / 0, "1", "", string.rep("x", 5000), true, false }
	scenario("remotes: junk arguments and spam change nothing", function()
		local W, a, b = pair({ config = { StartingCash = 1000000, RebirthBaseCost = 1e12 } })
		a:goHome()
		W.sleep(1)
		local cash = a.state.cash
		local values = table.clone(JUNK)
		for _, v in { {}, { 1 }, { slot = 1 }, a.player, Vector3.one, W.service("Workspace") } do
			table.insert(values, v)
		end
		for _, remote in { "Sell", "Slap", "Rebirth", "Collect" } do
			for _, v in values do
				a:fire(remote, v, v)
				W.sleep(0.25)
			end
		end
		a:fire("Sell")
		for _ = 1, 500 do
			a:fire("Slap")
			a:fire("Rebirth")
			a:fire("Collect")
			a:fire("Sell", 99)
		end
		W.sleep(1)
		eq(a.state.cash, cash, "cash")
		eq(a:units(), 1, "inventory")
		eq(a.state.rebirths, 0, "rebirths")
		-- Before the save has loaded, nothing may work either.
		W.cloud.latency = 5
		local late = D.join(W, 103)
		W.sleep(0.5)
		for _, remote in { "Sell", "Slap", "Rebirth", "Collect" } do
			late:fire(remote, 1)
		end
		eq(late.state, nil, "state before loading")
		W.cloud.latency = 0.1
		D.checkSettled(W)
	end)

	-- Random play. Every character costs 1000 and earns nothing, so cash proves how many exist:
	-- spent = 1000 * bought - 500 * sold, and owned = bought - sold.
	local function fuzz(name, options)
		scenario(`fuzz: {name}`, function()
			local START, players = 1000000, 4
			local cloud = Mock.newCloud()
			local config = { StartingCash = START, RebirthBaseCost = 1e12, LockDuration = 6, LockCooldown = 10 }
			local W = D.boot({ prices = 1000, incomes = 0, config = config, cloud = cloud, dt = 0.05, deferredSignals = options.deferred })
			if options.flaky then
				W.expectSaveTrouble = true
				local n = 0
				cloud.fail = function()
					n += 1
					return if n % 7 == 0 then true elseif n % 11 == 0 then "lostReply" else nil
				end
			end
			local bots, running, busy = {}, true, players
			local counts = { grabbed = 0, delivered = 0 }
			local actions = { "buy", "buy", "buy", "steal", "steal", "steal", "steal", "slap", "slap", "slap", "lock", "die", "junk", "wander" }
			for _, extra in { if options.sell then "sell" else nil, if options.leave then "leave" else nil } do
				table.insert(actions, extra)
			end
			if options.leave then
				table.insert(actions, "leave")
			end
			local act = {}
			function act.buy(c)
				local belt = {}
				for _, m in D.brainrots(W) do
					if m:GetAttribute("State") == "Belt" then
						table.insert(belt, m)
					end
				end
				-- Bases must never fill up for good, or nobody could steal any more.
				if #belt > 0 and #D.owned(W, c.userId) < W.config.BaseSlots / 2 then
					c:hold(belt[W.randomInt(1, #belt)], "Buy")
				end
			end
			function act.steal(c)
				local victim = bots[W.randomInt(1, players)]
				if victim == c or not victim:online() or not victim:plot() then
					return
				end
				local placed = D.owned(W, victim.userId, "Placed")
				local from = victim:plot()
				local model = placed[W.randomInt(1, math.max(1, #placed))]
				if model and c:hold(model, "Steal", from) and c:online() and c.player:GetAttribute("Carrying") then
					counts.grabbed += 1
					if c:walkHome(from) then
						W.sleep(0.3)
						if model.Parent and model:GetAttribute("OwnerUserId") == c.userId then
							counts.delivered += 1
						end
					end
				end
			end
			function act.slap(c)
				local target
				for _, other in bots do
					if other ~= c and other:online() and other:root() and (not target or other.player:GetAttribute("Carrying")) then
						target = other
					end
				end
				if target then
					local at = target:root().Position
					c:teleport(at + Vector3.new(3, 0, 0), at)
					c:fire("Slap")
				end
			end
			function act.lock(c)
				c:lock()
			end
			function act.die(c)
				c:die()
				W.sleep(6)
			end
			function act.sell(c)
				if c:plot() then
					c:goHome()
					c:fire("Sell", W.randomInt(1, 4))
				end
			end
			function act.junk(c)
				c:fire("Sell", JUNK[W.randomInt(1, #JUNK)])
				c:fire("Collect", JUNK[W.randomInt(1, #JUNK)])
				for _, m in D.brainrots(W) do
					c:forceTrigger(m, "Steal")
					c:forceTrigger(m, "Buy")
				end
			end
			function act.wander(c)
				if c:plot() then
					c:goHome()
				end
			end
			function act.leave(c)
				c:rejoin(W, W.random() * 8)
				W.sleep(W.random() * 3)
			end
			for i = 1, players do
				bots[i] = D.joinReady(W, 400 + i)
			end
			for _, c in bots do
				W.task.spawn(function()
					while running do
						if not c:online() then -- kicked, for example because a load failed
							act.leave(c)
						end
						local action = actions[W.randomInt(1, #actions)]
						counts[action] = (counts[action] or 0) + 1
						if action == "leave" or c:root() then
							act[action](c)
						end
						W.sleep(W.random() * 0.8)
					end
					busy -= 1
				end)
			end
			local stop = W.clock + host.fuzz
			while W.clock < stop do
				W.sleep(0.25)
				D.checkWorld(W)
			end
			running = false
			assert(D.waitUntil(W, 120, function()
				return busy == 0
			end), `a bot is stuck: {tostring(W.errors[1])}`)
			cloud.fail = nil
			local function settle(world)
				W = world
				for _, c in bots do
					if c.W ~= world or not c:online() then
						c:rejoin(world, 0.1)
					end
				end
				W.sleep(90) -- walkers arrive, saves load
				for _, c in bots do
					assert(c.state, `player {c.userId} never loaded: {tostring(W.kickReason(c.player))}`)
					if c.player:GetAttribute("Carrying") then
						c:die()
					end
				end
				W.sleep(10)
				local cash = 0
				for _, c in bots do
					cash += c.state.cash
				end
				return D.checkSettled(W), cash
			end
			local units, cash = settle(W)
			local sold = (START * players - cash - 1000 * units) / 500
			if options.sell then
				assert(sold >= 0 and sold % 1 == 0 and sold <= (counts.sell or 0), `{units} characters exist but the cash implies {sold} sales in {counts.sell} attempts`)
			else
				eq((START * players - cash) / 1000, units, "characters owned (got: bought)")
			end
			W.shutdown()
			local W2 = D.boot({ prices = 1000, incomes = 0, config = config, cloud = cloud, epoch = W.epoch + W.clock + 1000, jobId = "job-2" })
			local units2, cash2 = settle(W2)
			eq(units2, units, "characters after a restart")
			eq(cash2, cash, "cash after a restart")
			host.print(`      {counts.grabbed} grabs, {counts.delivered} deliveries, {units} characters at the end`)
			assert(counts.delivered >= host.fuzz / 100, `the fuzz did too little: {counts.grabbed} grabs, {counts.delivered} deliveries, {units} characters`)
		end)
	end
	fuzz("buy and steal", {})
	fuzz("with selling", { sell = true })
	fuzz("with leaving and rejoining", { sell = true, leave = true })
	fuzz("with a flaky DataStore", { leave = true, flaky = true })
	fuzz("deferred signals", { sell = true, leave = true, deferred = true })

	return S
end
