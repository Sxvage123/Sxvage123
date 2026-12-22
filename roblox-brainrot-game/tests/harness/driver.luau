--!nocheck
-- Boots the real server in a mock world and plays it like a client would: prompts, remotes, position and attributes.
return function(host, T, Mock)
	local Vector3, CFrame = T.globals.Vector3, T.globals.CFrame
	local D = {}

	local function flat(v)
		return Vector3.new(v.X, 0, v.Z)
	end
	function D.count(t)
		local n = 0
		for _ in t do
			n += 1
		end
		return n
	end

	-- options: config (overrides), prices/incomes (one value for every character), mutations (keep the real odds),
	-- events (keep the real interval), plus everything Mock.new takes.
	function D.boot(options)
		options = options or {}
		options.compile = host.compile
		options.seed = options.seed or host.seed
		local W = Mock.new(options)
		W.mountSources(host.files)
		local shared = W.service("ReplicatedStorage"):FindFirstChild("Shared")
		W.config = W.require(shared:FindFirstChild("Config"))
		W.characters = W.require(shared:FindFirstChild("Characters"))
		W.shared = shared
		if not options.events then
			W.config.EventInterval = 1e9
		end
		if not options.mutations then
			for _, m in W.config.Mutations do
				m.chance = 0
			end
		end
		for key, value in options.config or {} do
			assert(W.config[key] ~= nil, `Config.{key} does not exist`)
			W.config[key] = value
		end
		for _, c in W.characters.List do
			c.price = options.prices or c.price
			c.income = options.incomes or c.income
		end
		W.clients = {}
		W.onSent = function(player, name, args)
			local c = W.clients[player]
			if c then
				if name == "State" then
					c.state = args[1]
				elseif name == "Notify" then
					table.insert(c.notices, tostring(args[1]))
				end
			end
		end
		W.runServerScripts()
		W.sleep(0.2)
		W.map = W.require(W.service("ServerScriptService"):FindFirstChild("Server"):FindFirstChild("MapBuilder")).build()
		W.remotes = W.service("ReplicatedStorage"):FindFirstChild("Remotes")
		assert(#W.errors == 0, W.errors[1])
		return W
	end

	function D.brainrots(W)
		return W.service("Workspace"):FindFirstChild("Brainrots"):GetChildren()
	end
	-- Characters owned by userId, optionally only those in `state`.
	function D.owned(W, userId, state)
		local out = {}
		for _, m in D.brainrots(W) do
			if m:GetAttribute("OwnerUserId") == userId and (state == nil or m:GetAttribute("State") == state) then
				table.insert(out, m)
			end
		end
		return out
	end
	function D.waitUntil(W, seconds, test)
		local stop = W.clock + seconds
		while W.clock < stop do
			local result = test()
			if result then
				return result
			end
			W.sleep(0.1)
		end
		return test()
	end

	-- Client ----------------------------------------------------------------------------------------
	local Client = {}
	Client.__index = Client

	function D.join(W, userId, name)
		local c = setmetatable({ W = W, userId = userId, name = name or `P{userId}`, notices = {}, state = nil }, Client)
		c:connect(W)
		return c
	end
	-- Joins and waits until the server has loaded the save and the character stands in its base.
	function D.joinReady(W, userId, name)
		local c = D.join(W, userId, name)
		assert(D.waitUntil(W, 60, function()
			return c.state ~= nil and c:root() ~= nil
		end), `player {userId} never became ready (kicked: {tostring(W.kickReason(c.player))}, last warning: {tostring(W.warnings[#W.warnings])})`)
		W.sleep(0.5)
		return c
	end
	function Client.connect(c, W)
		c.W = W
		W.addPlayer(c.userId, c.name, function(player)
			c.player = player
			W.clients[player] = c
		end)
	end
	-- Leaves (if still here) and comes back after `away` seconds as a new Player with the same user id.
	function Client.rejoin(c, W, away)
		if c:online() then
			c.W.removePlayer(c.player)
		end
		c.W.clients[c.player] = nil
		c.state = nil
		W.sleep(away)
		c:connect(W)
	end
	function Client.online(c)
		return c.player.Parent ~= nil
	end
	function Client.root(c)
		local character = c.player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		return if humanoid and humanoid.Health > 0 then character:FindFirstChild("HumanoidRootPart") else nil
	end
	function Client.plot(c)
		return c.W.map.plots[c.player:GetAttribute("PlotIndex")]
	end
	function Client.fire(c, remote, ...)
		c.W.fireOn(c.W.remotes:FindFirstChild(remote), "OnServerEvent", c.player, ...)
	end
	function Client.teleport(c, position, lookAt)
		if c:root() then
			c.player.Character:PivotTo(if lookAt then CFrame.lookAt(position, position + flat(lookAt - position)) else CFrame.new(position))
		end
	end
	-- Hip height above the plot floor, over the given point.
	function Client.above(c, plot, position)
		local floor = plot.shield.Position.Y - plot.shield.Size.Y / 2
		return Vector3.new(position.X, floor + 3, position.Z)
	end
	-- Walks in a straight line at the humanoid's speed. False if it died, left or took too long.
	function Client.walk(c, target)
		local W, started = c.W, c.W.clock
		while c:root() and W.clock - started < 60 do
			local root = c:root()
			local speed = c.player.Character:FindFirstChildOfClass("Humanoid").WalkSpeed
			local delta = target - root.Position
			local step = speed * W.dt
			if delta.Magnitude <= step then
				c:teleport(target)
				return true
			end
			if step > 0 then
				local at = root.Position + delta.Unit * step
				c:teleport(at, at + delta)
			end
			W.sleep(W.dt)
		end
		return false
	end
	local function outside(plot)
		return plot.shield.Position + flat(plot.shield.Position - plot.zone.Position).Unit * 8
	end
	-- Out of the base it stands in (if any), then in through its own entrance.
	function Client.walkHome(c, from)
		local home = c:plot()
		if from and not c:walk(c:above(from, outside(from))) then
			return false
		end
		return c:walk(c:above(home, outside(home))) and c:walk(c:above(home, home.zone.Position))
	end
	function Client.goHome(c)
		c:teleport(c:above(c:plot(), c:plot().zone.Position))
	end
	function Client.standOn(c, pad)
		c:teleport(c:above(c:plot(), pad.Position))
	end
	function Client.lock(c)
		c:standOn(c:plot().lockPart)
		c.W.sleep(0.3)
	end
	-- Next to a character, on the side of the plot's centre when it stands in a base.
	function Client.approach(c, model, plot)
		local at = model.PrimaryPart.Position
		if plot then
			local inward = flat(plot.zone.Position - at)
			local side = if inward.Magnitude > 0.5 then inward.Unit else Vector3.xAxis
			c:teleport(c:above(plot, at + side * 3), at)
		else
			c:teleport(at + Vector3.new(3, 1, 0), at)
		end
	end
	function D.prompt(model, action)
		local root = model.PrimaryPart
		for _, child in if root then root:GetChildren() else {} do
			if child.ClassName == "ProximityPrompt" and string.sub(child.ActionText, 1, #action) == action then
				return child
			end
		end
		return nil
	end
	-- Holds a prompt as the engine would: it needs to exist, be enabled and in range for the whole time.
	function Client.hold(c, model, action, plot, holdFor)
		local W = c.W
		local prompt = D.prompt(model, action)
		if not prompt or not prompt.Enabled or not c:root() then
			return false
		end
		c:approach(model, plot)
		W.fireOn(prompt, "PromptButtonHoldBegan", c.player)
		local stop = W.clock + (holdFor or prompt.HoldDuration)
		while true do
			if not prompt.Parent or not prompt.Enabled or not c:root() or not model.Parent then
				return false
			end
			local distance = (c:root().Position - prompt.Parent.Position).Magnitude
			if distance > prompt.MaxActivationDistance + 2 then -- the approach leaves some slack
				W.fireOn(prompt, "PromptButtonHoldEnded", c.player)
				return false
			end
			if W.clock >= stop - 1e-9 then
				break
			end
			W.sleep(W.dt)
			if not plot and model.Parent and c:root() then
				c:approach(model) -- keep up with the belt
			end
		end
		W.fireOn(prompt, "PromptButtonHoldEnded", c.player)
		W.fireOn(prompt, "Triggered", c.player)
		W.sleep(W.dt) -- with deferred signals the server reacts at the end of the frame
		return true
	end
	-- What an exploit client can do: fire the prompt from anywhere, without holding it.
	function Client.forceTrigger(c, model, action)
		local prompt = D.prompt(model, action)
		if prompt then
			c.W.fireOn(prompt, "Triggered", c.player)
		end
		return prompt ~= nil
	end
	function D.beltCharacter(W, test)
		return D.waitUntil(W, 60, function()
			for _, m in D.brainrots(W) do
				if m:GetAttribute("State") == "Belt" and (not test or test(m)) then
					return m
				end
			end
			return nil
		end)
	end
	-- Buys the next belt character and waits until it stands on its pedestal. Returns the model.
	function Client.buy(c, test)
		local W = c.W
		local before = #D.owned(W, c.userId)
		local model = D.beltCharacter(W, test)
		assert(model, "nothing suitable on the belt")
		assert(c:hold(model, "Buy"), "could not hold the Buy prompt")
		assert(#D.owned(W, c.userId) == before + 1, `purchase refused: {tostring(c.notices[#c.notices])}`)
		assert(D.waitUntil(W, 60, function()
			return #D.owned(W, c.userId, "Placed") == before + 1
		end), "the purchase never reached its pedestal")
		c:goHome()
		W.sleep(0.3)
		return model
	end
	-- Grabs a placed character out of `victim`'s base. True if it is now being carried.
	function Client.grab(c, model, victim)
		c:hold(model, "Steal", victim:plot())
		return c.player:GetAttribute("Carrying") ~= nil
	end
	function Client.die(c)
		if c:root() then
			c.player.Character:FindFirstChildOfClass("Humanoid").Health = 0
		end
	end
	function Client.units(c)
		return D.count(c.state.inventory)
	end

	-- Structural rules that must hold at every instant.
	function D.checkWorld(W)
		local seen, carried, carriers = {}, 0, 0
		for _, m in D.brainrots(W) do
			local state, owner, slot = m:GetAttribute("State"), m:GetAttribute("OwnerUserId"), m:GetAttribute("SlotIndex")
			assert(m.PrimaryPart and m.PrimaryPart.Parent == m, "a character has lost its Root")
			assert(W.characters.ById[m:GetAttribute("CharacterId")], "bad CharacterId attribute")
			assert(W.config.Mutations[m:GetAttribute("Mutation")], "bad Mutation attribute")
			if state == "Belt" then
				assert(owner == 0 and slot == 0, "a belt character has an owner")
			else
				assert(state == "Walking" or state == "Placed" or state == "Carried", `bad State attribute {tostring(state)}`)
				assert(owner ~= 0 and slot >= 1 and slot <= W.config.MaxSlots, "an owned character has no owner or slot")
				local key = `{owner}/{slot}`
				assert(not seen[key], `two characters in slot {key}`)
				seen[key] = m
				carried += if state == "Carried" then 1 else 0
			end
		end
		for _, player in W.service("Players"):GetPlayers() do
			carriers += if player:GetAttribute("Carrying") then 1 else 0
		end
		assert(carried == carriers, `{carried} characters are carried by {carriers} players`)
		return seen
	end
	-- With nothing in motion, what each client was told must match what stands in the world.
	function D.checkSettled(W)
		W.sleep(0.3)
		local seen = D.checkWorld(W)
		local told = 0
		for _, c in W.clients do
			if c:online() and c.state then
				for slot, entry in c.state.inventory do
					told += 1
					local m = seen[`{c.userId}/{slot}`]
					assert(m, `player {c.userId} was told about slot {slot}, but nothing stands there`)
					assert(m:GetAttribute("CharacterId") == entry.id and m:GetAttribute("Mutation") == entry.mutation, "slot holds something else")
					local spot = c:plot().slots[tonumber(slot)]
					local feet = m.PrimaryPart.Position - Vector3.new(0, m.PrimaryPart.Size.Y / 2, 0)
					assert(m:GetAttribute("State") ~= "Placed" or (feet - spot.Position).Magnitude < 0.05, "a placed character is not on its pedestal")
				end
			end
		end
		assert(told == D.count(seen), `{D.count(seen)} owned characters stand in the world, clients know of {told}`)
		return told
	end
	return D
end
