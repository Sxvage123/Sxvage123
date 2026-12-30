--!nonstrict
-- Hiding spots, pots that clang, blob pens and the yard: what you see is what you bump into, and everyone
-- sees the right names, fences and trophies.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local Measure = require("../engine/measure")
local Play = require("../engine/play")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

return function(test, expect)
	local function server(options) return Play.server(options) end
	local LAYOUT = server().Layout
	local UP, DOWN = Vector3.yAxis, Vector3.new(0, -1, 0)
	local stand, join, give = Play.stand, Play.join, Play.give

	local function serverModule(world, path)
		return world:asServer(function() return world:requireModule(world.server.Services[path]) end)
	end
	local function view(world, player, name) return Play.mod(world, player, `Views/{name}`) end
	local function config(world, player)
		return Play.as(world, player, function() return world:requireModule(world.shared.Config.ClientConfig) end)
	end
	local function noise(world) return serverModule(world, "GiantService").level() end
	-- Moves the way a real player does: many small steps.
	local function walk(world, player, from, to, speed)
		local y = Vector3.new(0, 3, 0)
		world:teleport(player, from + y)
		world.Actors.forgetTravel(Play.actor(world, player))
		world:step(0.2)
		local way = to - from
		for at = 0, way.Magnitude, speed / 30 do
			world:teleport(player, from + way.Unit * at + y)
			world:step(1 / 30)
		end
	end
	local function mode(world, player, wanted)
		Play.as(world, player, function() world.Remotes.get("SetMode"):FireServer(wanted) end)
		world:step(0.2)
	end

	-- Everything a pen is made of, as it stands in the yard.
	local function penParts(index, level)
		local pen = LAYOUT.Pens[index]
		local frame = LAYOUT.penFrame(pen)
		local list = {
			{ Model = `Pen_{level}`, CFrame = frame }, { Model = "PenMat", CFrame = frame }, { Model = "PenSign", CFrame = LAYOUT.penSign(pen) },
			{ Model = "PenBowl", CFrame = frame * CFrame.new(0, 0, -LAYOUT.PenBowl.Distance) },
		}
		for n = 1, 5 do table.insert(list, { Model = "Trophy", CFrame = LAYOUT.penTrophy(pen, n) }) end
		return list
	end
	local function hideoutParts()
		local list = {}
		for _, spot in LAYOUT.Hideouts do table.insert(list, { Model = `Hideout_{spot.Look}`, CFrame = CFrame.lookAlong(spot.Position, spot.Open) }) end
		return list
	end

	-- Hiding ----------------------------------------------------------------------------------------

	test("a cup is exactly as solid as it looks, and its way in is really open", function()
		local scene = Measure.scene(hideoutParts())
		local checked, open = 0, 0
		for index, spot in LAYOUT.Hideouts do
			local walls = LAYOUT.hideoutWalls(spot)
			for degrees = 0, 355, 5 do
				local out = CFrame.Angles(0, math.rad(degrees), 0).LookVector
				for _, height in { 0.7, 3, 6, 7.5 } do
					local from = spot.Position + out * 12 + UP * height
					local seen, solid = scene.look(from, -out, 12), Measure.bump(walls, from, -out, 12)
					-- Right at the edge of the opening one ray may hit and the other just miss.
					local facing = math.deg(math.acos(math.clamp(out:Dot(spot.Open), -1, 1)))
					local edge = math.deg(math.asin(LAYOUT.WayIn.Width / 2 / (spot.Radius + 1.3)))
					if math.abs(facing - edge) < 4 then continue end
					checked += 1
					if facing < edge then
						open += 1
						expect.falsy(seen, `hideout {index} looks closed at {degrees}, height {height}`)
						expect.falsy(solid, `hideout {index} is closed at {degrees}, height {height}`)
					else
						expect.truthy(seen and solid, `hideout {index} has a hole at {degrees}, height {height}: {seen}, {solid}`)
						expect.near(seen, solid, 0.8, `hideout {index} at {degrees}, height {height}`)
					end
				end
				-- From the inside too.
				local inner = spot.Position + UP * 4
				local seen, solid = scene.look(inner, out, 12), Measure.bump(walls, inner, out, 12)
				if seen and solid then expect.near(seen, solid, 0.8, `inside of hideout {index} at {degrees}`) end
			end
			expect.truthy(scene.look(spot.Position + UP * 4, UP, 14), "no lid")
		end
		expect.truthy(checked > 1300 and open > 200, `{checked} {open}`)
	end)

	test("the biggest avatars fit through every way in, and are hidden once they stand inside", function()
		local scene = Measure.scene(hideoutParts())
		-- About 5 wide and 9 tall is as big as Roblox lets avatars get.
		for index, spot in LAYOUT.Hideouts do
			local walls = LAYOUT.hideoutWalls(spot)
			local side = spot.Open:Cross(UP)
			for across = -2.6, 2.6, 0.65 do
				for _, height in { 0.5, 2, 4, 6, 8, 9 } do
					local from = spot.Position + spot.Open * 13 + side * across + UP * height
					expect.falsy(scene.look(from, -spot.Open, 15), `hideout {index} looks too small at {across}, {height}`)
					expect.falsy(Measure.bump(walls, from, -spot.Open, 15), `hideout {index} is too small at {across}, {height}`)
				end
			end
			-- Anywhere a normal avatar (2 wide) fits inside counts as hidden, and nowhere outside does.
			for degrees = 0, 350, 10 do
				local out = CFrame.Angles(0, math.rad(degrees), 0).LookVector
				for r = 0, 12, 0.5 do
					local at = spot.Position + out * r + UP * 3
					local touching = Measure.inBlock(walls, at, 0.9)
					if r < 5.9 then
						expect.truthy(LAYOUT.isHidden(at), `{r} studs from the middle of hideout {index}`)
					elseif r >= spot.Radius + 1 and not touching then
						expect.falsy(LAYOUT.isHidden(at), `outside hideout {index}`)
					end
				end
			end
		end
	end)

	test("your own cup turns to glass while you hide in it, but only on your screen", function()
		local world = server()
		local me, other = join(world), join(world)
		world:step(3)
		local mine, theirs = view(world, me, "HideoutView"), view(world, other, "HideoutView")
		local function shell(player, index)
			local at = world.Layout.Hideouts[index].Position
			for _, model in Play.visuals(world, player):GetChildren() do
				if model.Name:find("^Hideout_") and (model.Shell.Position * Vector3.new(1, 0, 1) - at * Vector3.new(1, 0, 1)).Magnitude < 4 and math.abs(model.Shell.Position.Y - at.Y) < 20 then return model end
			end
			error("no cup")
		end
		local settings = config(world, me).Hideouts
		expect.equal(shell(me, 2).Shell.Transparency, 0)
		for index, spot in world.Layout.Hideouts do
			local toward = shell(me, index).Glow.Position - spot.Position
			expect.truthy(toward:Dot(spot.Open) > 4, `cup {index} is drawn with its back to the way in`)
		end
		stand(world, me, world.Layout.Hideouts[2].Position)
		world:step(1.5)
		expect.equal(mine.inside, 2)
		expect.near(shell(me, 2).Shell.Transparency, settings.SeeThrough, 0.02)
		expect.equal(shell(me, 1).Shell.Transparency, 0)
		expect.equal(shell(me, 2).Glow.Transparency, 0)
		-- The edge turns green for me.
		local glow, yellow = shell(me, 2).Glow.Color, shell(me, 1).Glow.Color
		expect.truthy(glow.G > glow.R and yellow.R > yellow.B + 0.2, `{glow} {yellow}`)
		expect.equal(theirs.inside, nil)
		expect.equal(shell(other, 2).Shell.Transparency, 0, "others would see where I hide")
		stand(world, me, world.Layout.Hideouts[2].Position + world.Layout.Hideouts[2].Open * 12)
		world:step(1.5)
		expect.equal(mine.inside, nil)
		expect.equal(shell(me, 2).Shell.Transparency, 0)
		world:assertClean()
	end)

	test("hiding from the awake giant says SAFE, and he never hits you there", function()
		local world = server()
		local player = join(world)
		stand(world, player, world.Layout.Hideouts[3].Position)
		world:step(1)
		local move = Play.hud(player, "Move")
		expect.falsy(world:isShown(move), "nothing to hide from yet")
		local caught = 0
		world.instances.eventOf(world.Remotes.get("Caught"), "OnClientEvent")
		world:asServer(function() serverModule(world, "GiantService").wake() end)
		world:step(3)
		expect.truthy(world:isShown(move))
		expect.equal(move.Words.Text, "SAFE!")
		-- A hand coming down right on the cup.
		world:asServer(function() world.Broadcast.slam(CFrame.new(world.Layout.Hideouts[3].Position), world:service("Workspace"):GetServerTimeNow() + 1) end)
		world:step(0.5)
		expect.equal(move.Words.Text, "SAFE!")
		world:step(12)
		expect.equal(caught, 0)
		expect.truthy(world.Layout.isHidden(world:position(player)), "he is still there")
		world:step(8)
		expect.falsy(world:isShown(move), "the giant sleeps again")
		world:assertClean()
	end)

	-- Pots ------------------------------------------------------------------------------------------

	test("pots stand next to the usual paths, never on them, and never on food or in the dark", function()
		local rules = server().Game.Pots
		for index, pot in LAYOUT.Pots do
			expect.near(LAYOUT.groundUnder(pot + UP).Position.Y, pot.Y, 0.01, `pot {index} floats`)
			expect.truthy(LAYOUT.isInside(pot), `pot {index}`)
			for at, spot in LAYOUT.Spots do
				if math.abs(spot.Position.Y - pot.Y) < 8 then
					expect.truthy((spot.Position - pot).Magnitude > rules.Radius + 4, `pot {index} is at food spot {at}: {(spot.Position - pot).Magnitude}`)
				end
			end
			for name, route in LAYOUT.Routes do
				for step = 2, #route do
					for share = 0, 1, 0.02 do
						local away = route[step - 1]:Lerp(route[step], share) - pot
						expect.truthy(math.abs(away.Y) > 8 or away.Magnitude > rules.Radius + 1.5, `pot {index} stands on the way to the {name}`)
					end
				end
			end
			for at, spot in LAYOUT.Hideouts do
				expect.truthy(math.abs(spot.Position.Y - pot.Y) > 10 or (spot.Position - pot).Magnitude > spot.Radius + 5, `pot {index} blocks hideout {at}`)
				-- Running for cover should not make things worse.
				local way = spot.Position + spot.Open * 12 - pot
				expect.truthy(math.abs(way.Y) > 10 or way.Magnitude > rules.Radius + 3, `pot {index} stands in front of hideout {at}`)
			end
			for _, solid in LAYOUT.Solids do
				local near = Vector3.new(math.clamp(pot.X, solid.Min.X, solid.Max.X), math.clamp(pot.Y + 1, solid.Min.Y, solid.Max.Y), math.clamp(pot.Z, solid.Min.Z, solid.Max.Z))
				expect.truthy((near - pot - UP).Magnitude > 2.4 or near.Y <= pot.Y, `pot {index} touches {solid.Name}`)
			end
		end
	end)

	test("walking or running into a pot clangs once, for 20 noise, and everyone sees it fall", function()
		for _, how in { { "Walk", 16 }, { "Sprint", 26 } } do
			local world = server()
			local player, watcher = join(world), join(world)
			local pots = serverModule(world, "PotService")
			mode(world, player, how[1])
			local pot = world.Layout.Pots[1]
			local before = noise(world)
			walk(world, player, pot + Vector3.new(-9, 0, 0.5), pot + Vector3.new(9, 0, 0.5), how[2])
			world:step(0.5)
			expect.truthy(pots.isDown(1), how[1])
			expect.falsy(pots.isDown(2))
			local added = noise(world) - before
			expect.truthy(added > 15 and added < 27, `{added} noise from {how[1]}`)
			for _, each in { player, watcher } do
				expect.truthy(view(world, each, "PotView").isDown(1))
				local down = nil
				for _, model in Play.modelsNamed(world, each, "SmallPot") do
					if (model.SmallPot.Position - pot).Magnitude < 6 then down = model.SmallPot end
				end
				expect.truthy(down.CFrame.UpVector.Y < 0.3, "it lies on its side")
				expect.truthy(down.Position.X > pot.X + 1 and down.CFrame.UpVector.X > 0.8, "it falls the way it was pushed")
				expect.truthy(down.Position.Y > pot.Y + 1 and down.Position.Y < pot.Y + 4, `{down.Position}`)
			end
			local first = noise(world)
			walk(world, player, pot + Vector3.new(9, 0, 0.5), pot + Vector3.new(-9, 0, 0.5), how[2])
			expect.truthy(noise(world) - first < 8, "it cannot clang while it lies there")
			world:assertClean()
		end
	end)

	test("sneaking, standing, jumping over, passing by and being moved home do not knock pots", function()
		local world = server()
		local player = join(world)
		local pots = serverModule(world, "PotService")
		local pot = world.Layout.Pots[1]
		mode(world, player, "Sneak")
		walk(world, player, pot + Vector3.new(-8, 0, 0), pot + Vector3.new(8, 0, 0), 8)
		expect.falsy(pots.isDown(1), "sneaking")
		mode(world, player, "Walk")
		stand(world, player, pot)
		world:step(1)
		expect.falsy(pots.isDown(1), "standing")
		walk(world, player, pot + Vector3.new(-8, 0, 4), pot + Vector3.new(8, 0, 4), 16)
		expect.falsy(pots.isDown(1), "passing by")
		stand(world, player, pot + Vector3.new(-8, 6, 0))
		walk(world, player, pot + Vector3.new(-8, 6, 0), pot + Vector3.new(8, 6, 0), 16)
		expect.falsy(pots.isDown(1), "jumping over")
		stand(world, player, pot + Vector3.new(-30, 0, 0))
		world:step(0.5)
		world:teleport(player, pot + Vector3.new(30, 3, 0))
		world:step(0.5)
		expect.falsy(pots.isDown(1), "moved")
		-- On a bad connection people move in big hops. Going right over it still counts.
		walk(world, player, pot + Vector3.new(-30, 0, 12), pot + Vector3.new(-2.8, 0, 0), 24)
		world:step(0.2)
		expect.falsy(pots.isDown(1), "not there yet")
		world:teleport(player, pot + Vector3.new(2.8, 3, 0))
		world:step(0.2)
		expect.truthy(pots.isDown(1), "hopped over it")
		stand(world, player, pot + Vector3.new(-30, 0, 0))
		world:step(world.Game.Pots.DownSeconds + 1)
		expect.falsy(pots.isDown(1))
		-- Saying "sneak" while running does not help.
		mode(world, player, "Sneak")
		walk(world, player, pot + Vector3.new(-9, 0, 0), pot + Vector3.new(9, 0, 0), 20)
		expect.truthy(pots.isDown(1), "the server believed a lie")
		world:assertClean()
	end)

	test("a pot gets up again once nobody is close, and late players see the ones that lie down", function()
		local world = server()
		local player = join(world)
		local pots = serverModule(world, "PotService")
		local pot, rules = world.Layout.Pots[2], world.Game.Pots
		walk(world, player, pot + Vector3.new(0, 0, 9), pot + Vector3.new(0, 0, -4), 16)
		expect.truthy(pots.isDown(2))
		local late = join(world)
		expect.truthy(view(world, late, "PotView").isDown(2), "late players see a different kitchen")
		expect.falsy(view(world, late, "PotView").isDown(1))
		stand(world, player, pot + Vector3.new(0, 0, -5))
		world:step(rules.DownSeconds + 2)
		expect.truthy(pots.isDown(2), "it would jump up under somebody's feet")
		stand(world, player, world.Layout.Hideouts[1].Position)
		world:step(2)
		expect.falsy(pots.isDown(2))
		expect.falsy(view(world, late, "PotView").isDown(2))
		for _, model in Play.modelsNamed(world, late, "SmallPot") do
			if (model.SmallPot.Position - pot).Magnitude < 4 then expect.truthy(model.SmallPot.CFrame.UpVector.Y > 0.99, "it stands") end
		end
		world:assertClean()
	end)

	test("one player running into every pot cannot wake him alone with one round of clangs", function()
		local world = server()
		local player = join(world)
		mode(world, player, "Sprint")
		local before = noise(world)
		for _, index in { 1, 2, 3 } do
			local pot = world.Layout.Pots[index]
			walk(world, player, pot + Vector3.new(-2, 0, 0), pot + Vector3.new(2, 0, 0), 26)
		end
		-- Three clangs within four seconds count once.
		expect.truthy(noise(world) - before < 40, `{noise(world) - before}`)
		world:assertClean()
	end)

	-- Pens ------------------------------------------------------------------------------------------

	local function words(world, player, pen)
		local place, found = world.Layout.penSign(world.Layout.Pens[pen]).Position, nil
		for _, sign in Play.modelsNamed(world, player, "PenSign") do
			if (sign.Board.Position * Vector3.new(1, 0, 1) - place * Vector3.new(1, 0, 1)).Magnitude < 3 then found = sign end
		end
		return found.Board.Words:FindFirstChildWhichIsA("TextLabel").Text, found.Board.Color
	end

	test("every sign shows the right name for everyone, also when players join and leave", function()
		local world = server()
		local anna = join(world, { name = "Anna" })
		local ben = join(world, { name = "Ben" })
		world:step(3)
		local a, b = Play.actor(world, anna).Pen, Play.actor(world, ben).Pen
		local colors = config(world, anna).Pens
		expect.equal(words(world, anna, a), "YOUR BLOB")
		expect.equal(words(world, anna, b), "Ben")
		expect.equal(words(world, ben, a), "Anna")
		expect.equal(words(world, ben, b), "YOUR BLOB")
		for pen = 1, 6 do
			local text, color = words(world, anna, pen)
			if pen == a or pen == b then
				expect.equal(color, colors.Colors[pen])
			else
				expect.equal(text, "Free pen")
				expect.equal(color, colors.Empty)
			end
		end
		world:leave(ben)
		world:step(1)
		expect.equal(words(world, anna, b), "Free pen")
		local cleo = join(world, { name = "Cleo" })
		world:step(3)
		local c = Play.actor(world, cleo).Pen
		expect.equal(words(world, anna, c), "Cleo")
		expect.equal(words(world, cleo, c), "YOUR BLOB")
		expect.equal(words(world, cleo, a), "Anna")
		-- The server may say whose pen it is before it says who we are.
		local State = Play.mod(world, cleo, "State")
		local me = State.me
		Play.as(world, cleo, function()
			State.me = nil
			State.penChanged:fire(c)
		end)
		expect.equal(words(world, cleo, c), "Cleo")
		Play.as(world, cleo, function()
			State.me = me
			State.meChanged:fire()
		end)
		expect.equal(words(world, cleo, c), "YOUR BLOB")
		world:assertClean()
	end)

	test("one arrow bounces over your own blob, however big it is, and nobody else's", function()
		local world = server()
		local me, other = join(world), join(world)
		for _, player in { me, other } do give(world, player, { Tutorial = 6 }) end
		world:step(3)
		for _, growth in { 0, 210, 60000 } do
			give(world, me, { Growth = growth })
			world:step(2)
			for _, player in { me, other } do
				local arrows = Play.modelsNamed(world, player, "Arrow")
				expect.equal(#arrows, 1)
				local tip = arrows[1].Arrow.Position - UP * arrows[1].Arrow.Size.Y / 2
				local center = Play.pen(world, player).Center
				expect.near((tip * Vector3.new(1, 0, 1) - center).Magnitude, 0, 0.5, "over the wrong pen")
				local blob = Play.as(world, player, function() return view(world, player, "BlobPose").height(if player == me then growth else 0) end)
				expect.truthy(tip.Y > blob + 1 and tip.Y < blob + 8, `the arrow is at {tip.Y}, the blob is {blob} tall`)
			end
		end
		world:assertClean()
	end)

	test("arrows on the path lead home with food, and to the house without", function()
		local world = server()
		local player = join(world)
		give(world, player, { Tutorial = 6 })
		world:step(3)
		local pen = Play.pen(world, player)
		local door = world.Layout.Door.Center + Vector3.new(0, 0, 6)
		local way = (pen.Spawn - door).Unit
		local function check(wanted)
			local list = Play.modelsNamed(world, player, "Chevron")
			expect.equal(#list, config(world, player).Pens.PathArrows)
			local before = {}
			for index, model in list do
				local away = model.Chevron.Position - door
				before[index] = away:Dot(way)
				expect.near((away - way * away:Dot(way)).Magnitude, 0, 0.6, "not on the path")
				expect.truthy(away:Dot(way) > 24 and away:Dot(way) < (pen.Spawn - door).Magnitude - 5)
				expect.truthy(model.Chevron.CFrame.LookVector:Dot(way) * wanted > 0.99, "points the wrong way")
				local ground = model.Chevron.Position.Y - model.Chevron.Size.Y / 2
				expect.truthy(ground > 0.1 and ground < 0.3, `at height {ground}`)
			end
			-- Every now and then they all jump back to where they started.
			local forward = 0
			for _ = 1, 10 do
				world:step(0.05)
				for index, model in list do
					local along = (model.Chevron.Position - door):Dot(way)
					if (along - before[index]) * wanted > 0 then forward += 1 end
					before[index] = along
				end
			end
			expect.truthy(forward >= #list * 9, `they run the wrong way: {forward}`)
		end
		check(-1)
		world:asServer(function()
			table.insert(Play.actor(world, player).Carry, { Food = 1 })
			world.Broadcast.carry(Play.actor(world, player))
		end)
		world:step(0.5)
		check(1)
		stand(world, player, Vector3.new(0, 0, 40))
		world:step(0.5)
		expect.equal(#Play.modelsNamed(world, player, "Chevron"), 0, "inside nobody can see them")
		world:assertClean()
	end)

	test("every pen upgrade gets its own fence, and won trophies turn gold for everyone", function()
		local world = server()
		local me, other = join(world), join(world)
		world:step(3)
		local pen = Play.actor(world, me).Pen
		local center = Play.pen(world, me).Center
		local function fence(player)
			local names = {}
			for _, model in Play.visuals(world, player):GetChildren() do
				if model.Name:find("^Pen_%d") and (model.Fence.Position * Vector3.new(1, 0, 1) - center).Magnitude < 12 then table.insert(names, model.Name) end
			end
			return table.concat(names, " ")
		end
		for _, level in { 0, 1, 2, 3, 1 } do
			world:asServer(function()
				world.PlayerData.get(me).Upgrades.BiggerPen = level
				world.Broadcast.pen(Play.actor(world, me))
			end)
			world:step(1.5)
			expect.equal(fence(me), `Pen_{level}`)
			expect.equal(fence(other), `Pen_{level}`)
		end
		for _, count in { 0, 1, 3, 5, 9 } do
			world:asServer(function()
				world.PlayerData.get(me).Trophies = count
				world.Broadcast.pen(Play.actor(world, me))
			end)
			world:step(0.5)
			for _, player in { me, other } do
				expect.equal(view(world, player, "PenView").trophiesLit(pen), math.min(5, count))
			end
		end
		-- They stand in a row on the fence posts, five for each player.
		expect.equal(#Play.modelsNamed(world, me, "Trophy"), 10)
		world:leave(other)
		world:step(0.5)
		expect.equal(#Play.modelsNamed(world, me, "Trophy"), 5)
		world:assertClean()
	end)

	test("the biggest blob fits, and nothing stands between a player and their blob", function()
		local world = server()
		local tallest = 0
		for _, size in world:asServer(function() return world:requireModule(world.shared.Config.BlobConfig) end).Sizes do tallest = math.max(tallest, size.Scale) end
		local info = Measure.library.Blob.Body
		local scale = tallest / info.size[2]
		local wide = math.max(info.size[1], info.size[3]) / 2 * scale
		for index, pen in LAYOUT.Pens do
			for _, block in LAYOUT.penBlocks(pen) do
				local at = block.CFrame:PointToObjectSpace(pen.Center)
				local near = Vector3.new(math.clamp(at.X, -block.Size.X / 2, block.Size.X / 2), 0, math.clamp(at.Z, -block.Size.Z / 2, block.Size.Z / 2))
				local gap = ((at - near) * Vector3.new(1, 0, 1)).Magnitude - wide
				expect.truthy(gap > 0.8, `{block.Name} of pen {index} is {gap} studs from the biggest blob`)
			end
			-- From where you arrive to the blob: only the low bowl, which everyone steps over.
			local blocks = {}
			for _, block in LAYOUT.penBlocks(pen) do
				if block.Name == "PenBowl" then expect.truthy(block.Size.Y <= 1.5) else table.insert(blocks, block) end
			end
			local toward = (pen.Center - pen.Spawn).Unit
			local side = toward:Cross(UP)
			for _, across in { -4, -2, 0, 2, 4 } do
				for _, height in { 1.6, 4, 8 } do
					expect.falsy(Measure.bump(blocks, pen.Spawn + side * across + UP * height, toward, 26), `pen {index} at {across}, {height}`)
				end
			end
			for _, solid in LAYOUT.Solids do
				expect.falsy(solid.Max.Y > 1 and Measure.inBlock({ { CFrame = CFrame.new((solid.Min + solid.Max) / 2), Size = solid.Max - solid.Min } }, pen.Spawn + UP * 3, 3), `{solid.Name} is where pen {index} players arrive`)
			end
		end
	end)

	test("a wide, clear path leads from the door to every pen", function()
		for index, pen in LAYOUT.Pens do
			local door = LAYOUT.Door.Center + Vector3.new(0, 0, 6)
			local way = pen.Spawn - door
			local side = way.Unit:Cross(UP)
			for share = 0, 1, 0.01 do
				for _, across in { -4, 0, 4 } do
					local at = door + Vector3.new(0, 3, 1) + way * share + side * across * math.min(1, 0.4 + share * 4)
					for _, solid in LAYOUT.Solids do
						expect.falsy(solid.Max.Y > 1 and Measure.inBlock({ { CFrame = CFrame.new((solid.Min + solid.Max) / 2), Size = solid.Max - solid.Min } }, at, 0.5), `{solid.Name} stands on the path to pen {index}`)
					end
					for other, one in LAYOUT.Pens do
						expect.falsy(Measure.inBlock(LAYOUT.penBlocks(one), at, 0.5), `pen {other} stands on the path to pen {index}`)
					end
				end
			end
			for _, prop in LAYOUT.Props do
				if prop.Model == "Flowers" then
					local at = (prop.CFrame.Position - door):Dot(way.Unit)
					local off = (prop.CFrame.Position - door - way.Unit * at).Magnitude
					expect.truthy(at < 0 or at > way.Magnitude or off > 6.5, `flowers grow on the path to pen {index}`)
				end
				if prop.Model == "Flowers" then expect.truthy((prop.CFrame.Position - pen.Center).Magnitude > LAYOUT.PenRadius + 3, `flowers grow in pen {index}`) end
			end
		end
	end)

	test("in the yard, too, what you see is what you bump into", function()
		for level = 0, 3 do
			local standing = {}
			for index in LAYOUT.Pens do
				for _, part in penParts(index, level) do table.insert(standing, part) end
			end
			for _, prop in LAYOUT.Props do
				if prop.Model:find("^Yard_") and prop.Model ~= "Yard_Meadow" then table.insert(standing, prop) end
			end
			local scene = Measure.scene(standing)
			local blocks = {}
			for _, pen in LAYOUT.Pens do
				for _, block in LAYOUT.penBlocks(pen) do table.insert(blocks, block) end
			end
			for _, solid in LAYOUT.Solids do
				if not solid.Barrier and solid.Max.Z > 100 then table.insert(blocks, { Name = solid.Name, CFrame = CFrame.new((solid.Min + solid.Max) / 2), Size = solid.Max - solid.Min }) end
			end
			-- Things you see from 0.8 to 8 studs up must be solid. What stands on a fence is out of reach.
			local points = scene.eachPoint(function(point, name)
				if point.Y < 0.8 or point.Y > 8 or point.Z < 107.8 or point.Z > 249 or math.abs(point.X) > 169 then return end
				if Measure.inBlock(blocks, point, 1.1) then return end
				local fence = Measure.inBlock(blocks, Vector3.new(point.X, 2, point.Z), 1.9)
				expect.truthy(fence, `{name} looks solid at {point}, but is not`)
			end)
			expect.truthy(points > 3000, `{points} points`)
			-- And everything solid can be seen: around every fence, sign and bowl.
			for index, pen in LAYOUT.Pens do
				for _, block in LAYOUT.penBlocks(pen) do
					for _, sign in { -1, 1 } do
						local out = if block.Name == "PenFence" then block.CFrame.RightVector * sign else block.CFrame.LookVector * sign
						local middle = block.CFrame.Position
						local height = if block.Name == "PenFence" then { 1.3, 3.3 } elseif block.Name == "PenSign" then { 7.6 } else { 0.6 }
						for _, y in height do
							local from = Vector3.new(middle.X, y, middle.Z) + out * 3.5
							local seen = scene.look(from, -out, 5)
							expect.truthy(seen, `{block.Name} of pen {index} is invisible at look {level}, height {y}`)
						end
					end
				end
			end
			if level == 0 then
				for _, solid in LAYOUT.Solids do
					if not (solid.Name:find("^Hedge") or solid.Name:find("^Arch")) then continue end
					local middle, half = (solid.Min + solid.Max) / 2, (solid.Max - solid.Min) / 2
					for _, out in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
						local side = out:Cross(UP)
						local wide = math.abs(side:Dot(half))
						for share = -0.8, 0.8, 0.2 do
							local from = Vector3.new(middle.X, 3.5, middle.Z) + out * (math.abs(out:Dot(half)) + 2) + side * wide * share * 0.8
							if from.Z < 107 then continue end
							expect.truthy(scene.look(from, -out, 3.6), `{solid.Name} is bigger than it looks at {from}`)
						end
					end
				end
			end
			-- The ground is there, wherever you walk.
			if level == 0 then
				for x = -165, 165, 6.1 do
					for z = 113, 247, 6.1 do
						local distance, name = scene.look(Vector3.new(x, 0.7, z), DOWN, 2)
						if not distance and Measure.inBlock(blocks, Vector3.new(x, 0.7, z), 1.5) then continue end
						expect.truthy(distance and distance < 0.72, `no ground at {x}, {z}: {distance} {name}`)
					end
				end
			end
		end
	end)

	test("the way under the arch and out of the door is open, and the sign can be read from both sides", function()
		local standing = {}
		for _, prop in LAYOUT.Props do if prop.Model:find("^Yard_") and prop.Model ~= "Yard_Meadow" then table.insert(standing, prop) end end
		local look = Measure.scene(standing).look
		for x = -20, 20, 2 do
			for _, y in { 1, 5, 10, 16, 22 } do
				expect.falsy(look(Vector3.new(x, y, 140), Vector3.new(0, 0, -1), 28), `something hangs in the way at {x}, {y}`)
			end
		end
		for x = -13, 13, 2 do
			for _, y in { 1, 5, 12 } do
				local hit, name = look(Vector3.new(x, y, 122), Vector3.new(0, 0, -1), 17)
				expect.falsy(hit, `{name} blocks the door`)
			end
		end
		for _, side in { -1, 1 } do
			expect.equal(select(2, look(Vector3.new(0, 38, 126 + side * 30), Vector3.new(0, 0, -side), 40)), "Yard_Arch")
		end
	end)

	-- Loading ---------------------------------------------------------------------------------------

	test("before any model is ready there are plain cups with a way in, and plain fences", function()
		local world = server()
		world.meshMode = "denied"
		local player = join(world)
		world:step(5)
		local visuals = Play.visuals(world, player)
		local cups = Play.modelsNamed(world, player, "PlainHideout")
		expect.equal(#cups, #LAYOUT.Hideouts)
		expect.equal(#Play.modelsNamed(world, player, "PlainPen"), 6)
		for _, model in visuals:GetChildren() do
			expect.falsy(model.Name:find("^Hideout_") or model.Name:find("^Pen_%d") or model.Name:find("^Yard") or model.Name == "Tree", `{model.Name} is a gray box`)
		end
		for _, name in { "PlainHideout", "PlainPen" } do
			for _, model in Play.modelsNamed(world, player, name) do
				for _, part in model:GetChildren() do
					expect.falsy(part.CanCollide or part.CanTouch or part.CanQuery, part.Name)
					expect.falsy(part.Color == roblox.Color3.fromRGB(163, 162, 165), "gray")
				end
			end
		end
		-- Hiding works all the same, and you can still see yourself.
		stand(world, player, world.Layout.Hideouts[1].Position)
		world:step(1.5)
		expect.equal(view(world, player, "HideoutView").inside, 1)
		local clear = 0
		for _, model in cups do if model:GetChildren()[1].Transparency > 0.5 then clear += 1 end end
		expect.equal(clear, 1)
		world:assertClean()
	end)

	test("the plain ones are gone once the real ones are there", function()
		local world = server()
		local player = world:join({ runClient = true })
		world:step(0.05)
		expect.equal(#Play.modelsNamed(world, player, "PlainHideout"), 6, "cups must be there from the first moment")
		world:step(6)
		expect.equal(#Play.modelsNamed(world, player, "PlainHideout"), 0)
		expect.equal(#Play.modelsNamed(world, player, "PlainPen"), 0)
		for _, spot in LAYOUT.Hideouts do expect.truthy(#Play.modelsNamed(world, player, `Hideout_{spot.Look}`) == 2, spot.Look) end
		expect.equal(#Play.modelsNamed(world, player, "SmallPot"), #LAYOUT.Pots)
		local wanted, there = {}, {}
		for _, prop in LAYOUT.Props do wanted[prop.Model] = (wanted[prop.Model] or 0) + 1 end
		for _, model in Play.visuals(world, player):GetChildren() do there[model.Name] = (there[model.Name] or 0) + 1 end
		for name, count in wanted do expect.equal(there[name], count, name) end
		for _, prop in LAYOUT.Props do
			if prop.Model ~= "Tree" then continue end
			local found = false
			for _, model in Play.modelsNamed(world, player, "Tree") do
				local size = Measure.library.Tree.Tree.size
				if ((model.Tree.Position - prop.CFrame.Position) * Vector3.new(1, 0, 1)).Magnitude < 4 and math.abs(model.Tree.Size.Y - size[2] * prop.Scale) < 0.01 then found = true end
			end
			expect.truthy(found, `the tree at {prop.CFrame.Position} has the wrong size or place`)
		end
		-- Everyone starts in the yard, so that comes before the far end of the kitchen.
		local order = {}
		for index, model in Play.visuals(world, player):GetChildren() do order[model.Name] = order[model.Name] or index end
		expect.truthy(order.Yard_Ground < order.Kitchen_Fridge and order.Yard_House < order.Kitchen_Counter)
		world:assertClean()
	end)

	test("the server's cups and fences are solid, invisible and standing still", function()
		local map = server():service("Workspace").Map
		local count = 0
		for _, part in map:GetChildren() do
			if part.Name:find("^Hideout") or part.Name:find("^Pen") then
				count += 1
				expect.truthy(part.CanCollide and part.Anchored and part.Transparency == 1, part.Name)
			end
		end
		expect.equal(count, #LAYOUT.Hideouts * 10 + 6 * #LAYOUT.penBlocks(LAYOUT.Pens[1]))
	end)

	test("nothing we write on signs is long, and trees never stand where players walk", function()
		local world = server()
		local player = join(world)
		local settings = config(world, player).Pens
		for _, text in { settings.FreeText, settings.MyText } do
			local count = select(2, text:gsub("%S+", ""))
			expect.truthy(count <= 6)
		end
		expect.equal(#settings.Colors, #LAYOUT.Pens)
		for _, prop in LAYOUT.Props do
			local at = prop.CFrame.Position
			if prop.Model == "Tree" or prop.Model == "Bush" or prop.Model == "YardFence" then
				local model = Measure.library[prop.Model]
				local info = select(2, next(model))
				local reach = if prop.Model == "YardFence" then 0.5 else math.max(info.size[1], info.size[3]) / 2 * (prop.Scale or 1)
				-- Tree crowns may hang over the fence, high up.
				if prop.Model == "Tree" then reach = 3 end
				expect.truthy(math.abs(at.X) - reach > 170 or at.Z - reach > 250 or at.Z + reach < 106, `{prop.Model} at {at} is in the yard`)
			end
		end
	end)

	test("the yard and the props stay within the budget for phones", function()
		local total, kinds = 0, {}
		for _, prop in LAYOUT.Props do
			total += Measure.count(prop.Model)
			kinds[prop.Model] = true
		end
		for _, spot in LAYOUT.Hideouts do total += Measure.count(`Hideout_{spot.Look}`) end
		total += #LAYOUT.Pots * Measure.count("SmallPot")
		-- The worst case: six players with the most detailed fence.
		for index in LAYOUT.Pens do
			for _, part in penParts(index, 2) do total += Measure.count(part.Model) end
		end
		expect.truthy(total <= 58000, `{total} triangles in the worst case`)
		local names = {}
		for name in Measure.library do
			if not name:find("^Kitchen_") then names[name] = true end
		end
		for name in names do
			for _, file in fs.readDir(`src/shared/MeshData/{name}`) do
				expect.truthy(#fs.readFile(`src/shared/MeshData/{name}/{file}`) < 190000, `{name}/{file} is too long`)
			end
		end
	end)
end
