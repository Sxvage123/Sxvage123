--!nonstrict
local roblox = require("@lune/roblox")
local Gui = require("../engine/gui")
local Play = require("../engine/play")
local Vector3 = roblox.Vector3

return function(test, expect)
	local server, mod, as, join, actor, pen, stand, give, goTo, hud, visuals, modelsNamed = Play.server, Play.mod, Play.as, Play.join, Play.actor, Play.pen, Play.stand, Play.give, Play.goTo, Play.hud, Play.visuals, Play.modelsNamed

	local function apart(a, b)
		return a.X + a.W <= b.X + 0.5 or b.X + b.W <= a.X + 0.5 or a.Y + a.H <= b.Y + 0.5 or b.Y + b.H <= a.Y + 0.5
	end
	local function roundApart(a, b)
		local dx, dy = (a.X + a.W / 2) - (b.X + b.W / 2), (a.Y + a.H / 2) - (b.Y + b.H / 2)
		return math.sqrt(dx * dx + dy * dy) >= (a.W + b.W) / 2
	end

	test("nothing overlaps on any screen, even in the busiest moment", function()
		-- Real devices, plus odd sizes in between.
		for width = 568, 2600, 254 do
			for _, shape in { 1.34, 1.6, 1.78, 2.2 } do
				local height = math.floor(width / shape)
				if height >= 320 then
					Gui.Screens[`Odd{width}x{height}`] = { Width = width, Height = height, Top = 58, Left = if shape > 2 then 44 else 0, Right = if shape > 2 then 44 else 0, Bottom = if shape > 2 then 21 else 0, Input = "Touch" }
				end
			end
		end
		local world = server()
		local player = join(world, { screen = "Phone" })
		give(world, player, { Growth = 5900, Coins = 987654321, CarrySlots = 5 })
		world:asServer(function() world:requireModule(world.server.Services.GiantService).wake() end)
		stand(world, player, Vector3.new(0, 0, 60))
		world:asServer(function() player:SetAttribute("SaveStatus", "Practice") end)
		world:asServer(function()
			for food = 1, 5 do table.insert(actor(world, player).Carry, { Food = food, Spot = 1 }) end
			world.Broadcast.carry(actor(world, player))
		end)
		local checked = 0
		for name, screen in Gui.Screens do
			world:setScreen(player, name)
			as(world, player, function() mod(world, player, "Hud").pop("Hands full! Feed your blob first") end)
			local boxes, buttons = {}, {}
			for _, item in world:screenshot(player) do
				local id = item.Instance.Name
				local parent = item.Instance.Parent.Name
				local inside = item.X >= screen.Left - 1 and item.Y >= screen.Top - 1 and item.X + item.W <= screen.Width - screen.Right + 1 and item.Y + item.H <= screen.Height - screen.Bottom + 1
				if parent == "Touch" then
					buttons[id] = item
					expect.truthy(inside, `{name}: the {id} button is off the screen`)
					expect.truthy(item.W >= 40, `{name}: the {id} button is only {item.W} pixels wide`)
				elseif table.find({ "CoinPill", "Bar", "Noise", "Saving", "Pop", "Slots", "Prompt", "Hints" }, id) then
					boxes[id] = item
					if id ~= "Pop" then expect.truthy(inside, `{name}: {id} is off the screen`) end
				end
			end
			for a, one in boxes do
				for b, two in boxes do
					if a ~= b then expect.truthy(apart(one, two), `{name}: {a} covers {b}`) end
				end
			end
			if screen.Input == "Touch" then
				local jump = player.PlayerGui.TouchGui:FindFirstChild("JumpButton", true)
				local jumpBox = { X = jump.AbsolutePosition.X, Y = jump.AbsolutePosition.Y + screen.Top, W = jump.AbsoluteSize.X, H = jump.AbsoluteSize.Y }
				local across = screen.Width - screen.Left - screen.Right
				local thumb = { X = screen.Left, Y = screen.Top + (screen.Height - screen.Top - screen.Bottom) / 3, W = across * 0.4, H = screen.Height }
				local reach = jumpBox.W * 3.2
				for a, one in buttons do
					expect.truthy(roundApart(one, jumpBox), `{name}: {a} covers the jump button`)
					expect.truthy(apart(one, thumb), `{name}: {a} is where the left thumb goes`)
					local dx, dy = one.X + one.W / 2 - jumpBox.X - jumpBox.W / 2, one.Y + one.H / 2 - jumpBox.Y - jumpBox.H / 2
					expect.truthy(math.sqrt(dx * dx + dy * dy) < reach, `{name}: {a} is too far for the thumb`)
					for b, two in buttons do
						if a ~= b then expect.truthy(roundApart(one, two), `{name}: {a} covers {b}`) end
					end
					for b, two in boxes do
						if b ~= "Pop" then expect.truthy(apart(one, two), `{name}: {a} covers {b}`) end
					end
				end
				expect.truthy(apart(boxes.Slots, thumb), `{name}: the carry slots are under the left thumb`)
				checked += 1
			end
		end
		expect.truthy(checked > 20)
		for name in Gui.Screens do
			if name:find("^Odd") then Gui.Screens[name] = nil end
		end
		world:assertClean()
	end)

	test("our buttons follow Roblox's jump button if it moves", function()
		local world = server()
		local player = join(world, { screen = "Phone" })
		local before = hud(player, "Main").AbsolutePosition
		local jump = player.PlayerGui.TouchGui:FindFirstChild("JumpButton", true)
		world.instances.asHarness(function() jump.Position -= roblox.UDim2.fromOffset(60, 40) end)
		world.instances.data[jump].propertySignals.AbsolutePosition:fire()
		local after = hud(player, "Main").AbsolutePosition
		expect.near(before.X - after.X, 60, 0.5)
		expect.near(before.Y - after.Y, 40, 0.5)
	end)

	test("a lost hello is sent again", function()
		local world = server()
		world.loseMessage = function() return true end
		local player = join(world)
		expect.falsy(mod(world, player, "State").me)
		world.loseMessage = nil
		world:step(12)
		expect.truthy(mod(world, player, "State").me)
		expect.equal(hud(player, "Size").Text, "Size 1")
		world:assertClean()
	end)

	test("the game still works when no real model can be built", function()
		local world = server({ meshBudget = 0 })
		local player = join(world, { screen = "Phone" })
		goTo(world, player, "Floor")
		world:step(1)
		expect.truthy(mod(world, player, "Views/FoodView").shownCount() > 10, "gray blocks stand in for the food")
		world:tap(player, "Main")
		world:step(0.3)
		stand(world, player, pen(world, player).Spawn)
		world:tap(player, "Main")
		world:step(1)
		expect.truthy(world.PlayerData.get(player).Blob.Growth > 0)
	end)

	test("food shows its best side and never sinks into the floor", function()
		local world = server()
		local player = join(world)
		give(world, player, { Growth = 7000 })
		local FoodPose = mod(world, player, "Views/FoodPose")
		for index, info in world.Food.List do
			local pose = as(world, player, function() return FoodPose.get(index) end)
			if (info.Lean or 0) > 30 then
				expect.truthy((pose.Tilt * Vector3.yAxis).Z < -0.5, `{info.Id} must show its top, not its bottom`)
			end
		end
		for _, room in { "Floor", "Counter", "Fridge", "Table" } do
			goTo(world, player, room)
			for _ = 1, 20 do
				world:step(0.11)
				for _, model in visuals(world, player):GetChildren() do
					if model.Name:find("^Food_") then
						for _, part in model:GetChildren() do
							local lowest, nearest = math.huge, math.huge
							for x = -0.5, 0.5 do for y = -0.5, 0.5 do for z = -0.5, 0.5 do
								lowest = math.min(lowest, (part.CFrame * (part.Size * Vector3.new(x, y, z))).Y)
							end end end
							local ground = 0
							for _, spot in world.Layout.Spots do
								local away = (spot.Position - part.Position).Magnitude
								if away < nearest then nearest, ground = away, spot.Position.Y end
							end
							if nearest < 14 then expect.truthy(lowest > ground, `{model.Name} sinks {ground - lowest} studs into the {room}`) end
						end
					end
				end
			end
		end
		world:assertClean()
	end)

	test("whenever the button lights up, the server says yes", function()
		local world = server()
		local player = join(world, { runClient = true })
		give(world, player, { Growth = 7000, CarrySlots = 5 })
		local Interaction, Actions = mod(world, player, "Interaction"), mod(world, player, "Actions")
		local seed = 7
		local function roll(low, high)
			seed = (seed * 16807) % 2147483647
			return low + (high - low) * seed / 2147483647
		end
		local grabs, feeds = 0, 0
		for _ = 1, 160 do
			local spot = world.Layout.Spots[math.floor(roll(1, #world.Layout.Spots + 0.999))]
			local aim = if roll(0, 1) < 0.75 then spot.Position else pen(world, player).Center
			stand(world, player, aim + Vector3.new(roll(-32, 32), roll(0, 10), roll(-32, 32)))
			local target = as(world, player, function() Interaction.refresh() return Interaction.target end)
			local held = #actor(world, player).Carry
			as(world, player, Interaction.press)
			world:step(0.15)
			if target.Kind == "Grab" then
				grabs += 1
				expect.equal(#actor(world, player).Carry, held + 1, "the server must agree with a lit Grab button")
			elseif target.Kind == "Feed" then
				feeds += 1
				expect.equal(#actor(world, player).Carry, 0, "the server must agree with a lit Feed button")
			end
			expect.equal(#as(world, player, Actions.carrying), #actor(world, player).Carry)
		end
		expect.truthy(grabs > 15 and feeds > 3, `only {grabs} grabs and {feeds} feeds were tried`)
		expect.equal(#world:received(player, "Refused"), 0)
		world:assertClean()
	end)

	test("far food is not drawn, and hours of play do not pile up objects", function()
		local world = server()
		local player, friend = join(world), join(world)
		give(world, player, { Growth = 7000, CarrySlots = 3 })
		local FoodView = mod(world, player, "Views/FoodView")
		stand(world, player, Vector3.new(0, 0, 420))
		world:step(0.5)
		expect.equal(FoodView.shownCount(), 0, "food far away is not drawn")
		local function lap()
			for _, room in { "Floor", "Counter", "Fridge", "Table" } do
				goTo(world, player, room)
				world:keyDown(player, "E")
				world:step(0.4)
			end
			stand(world, player, pen(world, player).Spawn)
			world:keyDown(player, "E")
			world:step(1.5)
		end
		for _ = 1, 4 do lap() end
		stand(world, player, Vector3.new(0, 0, 420))
		world:step(1)
		local shown = #visuals(world, player):GetChildren()
		local before = world.instances.count
		for _ = 1, 12 do lap() end
		stand(world, player, Vector3.new(0, 0, 420))
		world:step(1)
		expect.equal(#visuals(world, player):GetChildren(), shown)
		local made = world.instances.count - before
		-- Kinds of food that show up for the first time are new (about 40 to 60 objects). Forgetting to
		-- reuse even one food per grab would make at least 2 objects for each of the 48 grabs.
		expect.truthy(made < 96, `{made} new objects were made during 12 more trips`)
		world:assertClean()
	end)

	test("six players with real screens play for a while without a single error", function()
		local world = server({ lag = 0.08 })
		local players = {}
		for index, look in { { "R6", 1, "Phone" }, { "R15", 0.6, "SmallPhone" }, { "R15", 2, "Tablet" }, { "R6", 2, "Laptop" }, { "R15", 1, "Desktop" }, { "R15", 1.3, "Console" } } do
			players[index] = join(world, { rig = look[1], scale = look[2], screen = look[3] })
			give(world, players[index], { Growth = ({ 0, 20, 160, 420, 2600, 14000 })[index], CarrySlots = index - 1 })
		end
		local rooms = { "Floor", "Counter", "Fridge", "Fridge", "Table", "Table" }
		for lap = 1, 3 do
			for index, player in players do
				goTo(world, player, rooms[index])
				as(world, player, mod(world, player, "Interaction").press)
			end
			world:step(1)
			if lap == 2 then
				world:kill(players[3])
				world:leave(players[6])
				players[6] = nil
				world:step(6)
			end
			for _, player in players do
				stand(world, player, pen(world, player).Spawn)
				as(world, player, mod(world, player, "Interaction").press)
			end
			world:step(2)
		end
		for _, player in players do
			expect.equal(#modelsNamed(world, player, "Blob"), 5)
			expect.equal(#as(world, player, mod(world, player, "Actions").carrying), 0)
		end
		world:assertClean()
	end)
end
