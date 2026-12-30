--!nonstrict
-- Measures the real Blender kitchen against what players stand on and bump into.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Play = require("../engine/play")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

return function(test, expect)
	local function server(options) return Play.server(options) end
	local LAYOUT = server().Layout
	local House, SOLIDS = LAYOUT.House, LAYOUT.Solids

	-- Every triangle of the kitchen, in the game's own coordinates, sorted into 10 stud boxes.
	local CELL = 10
	local triangles, cells = {}, {}
	local art = serde.decode("json", fs.readFile("art/out/Kitchen.json"))
	local function eachCell(low, high, fn)
		for x = low.X // CELL, high.X // CELL do
			for y = low.Y // CELL, high.Y // CELL do
				for z = low.Z // CELL, high.Z // CELL do fn(x * 1e6 + y * 1e3 + z) end
			end
		end
	end
	for name, parts in art do
		for _, part in parts do
			local offset = Vector3.new(part.offset[1], part.offset[2], part.offset[3])
			local points = {}
			for index, v in part.vertices do points[index] = offset + Vector3.new(v[1], v[2], v[3]) end
			for index = 1, #part.corners, 3 do
				local a, b, c = points[part.corners[index][1] + 1], points[part.corners[index + 1][1] + 1], points[part.corners[index + 2][1] + 1]
				local entry = { A = a, AB = b - a, AC = c - a, Name = name }
				table.insert(triangles, entry)
				eachCell(a:Min(b):Min(c) - Vector3.one * 0.01, a:Max(b):Max(c) + Vector3.one * 0.01, function(key)
					cells[key] = cells[key] or {}
					table.insert(cells[key], entry)
				end)
			end
		end
	end
	-- The first thing you would see from `from` in that direction, as a distance and a name.
	local function look(from, direction, length)
		local best, name = nil, nil
		local to = from + direction * length
		local checked = {}
		eachCell(from:Min(to), from:Max(to), function(key)
			for _, t in cells[key] or {} do
				if checked[t] then continue end
				checked[t] = true
				local p = direction:Cross(t.AC)
				local det = t.AB:Dot(p)
				if math.abs(det) < 1e-9 then continue end
				local s = from - t.A
				local u = s:Dot(p) / det
				if u < -1e-4 or u > 1.0001 then continue end
				local q = s:Cross(t.AB)
				local v = direction:Dot(q) / det
				if v < -1e-4 or u + v > 1.0001 then continue end
				local distance = t.AC:Dot(q) / det
				if distance >= 0 and distance <= length and (not best or distance < best) then best, name = distance, t.Name end
			end
		end)
		return best, name
	end
	local function insideSolid(point, slack, skip)
		for _, solid in SOLIDS do
			if solid ~= skip and not solid.Barrier then
				local low, high = solid.Min - Vector3.one * slack, solid.Max + Vector3.one * slack
				if point.X > low.X and point.X < high.X and point.Y > low.Y and point.Y < high.Y and point.Z > low.Z and point.Z < high.Z then return solid.Name end
			end
		end
		for _, ramp in LAYOUT.Ramps do
			local length = (ramp.To - ramp.From).Magnitude
			local here = CFrame.lookAt((ramp.From + ramp.To) / 2, ramp.To):PointToObjectSpace(point)
			if math.abs(here.X) < ramp.Width / 2 + slack and math.abs(here.Z) < length / 2 + slack and here.Y < slack and here.Y > -LAYOUT.RampThickness - slack then return ramp.Name end
		end
		return nil
	end
	-- Nobody can climb on him, so what hangs over his lap does not matter.
	local function overGiant(at)
		for _, solid in SOLIDS do
			if solid.Name:find("^Giant") and at.X > solid.Min.X - 1 and at.X < solid.Max.X + 1 and at.Z > solid.Min.Z - 1 and at.Z < solid.Max.Z + 1 then return true end
		end
		return false
	end
	local DOWN, UP = Vector3.new(0, -1, 0), Vector3.yAxis
	local FLOORS = { 0, 28, 56, 64 }

	-- Places to stand: the ground at every height, a few studs apart, on and under everything.
	local function eachPlace(step, fn)
		for x = House.Min.X + 2, House.Max.X - 2, step do
			for z = House.Min.Z + 2, House.Max.Z + 5, step do
				local seen = {}
				for _, height in { 1, 15, 29, 42, 57, 65 } do
					local ground = LAYOUT.groundUnder(Vector3.new(x, height, z))
					if ground and not seen[ground.Position.Y] and not insideSolid(ground.Position + UP * 2, 0) then
						seen[ground.Position.Y] = true
						fn(ground)
					end
				end
			end
		end
	end

	test("wherever you stand, that is where you see the ground", function()
		local places, worst = 0, 0
		eachPlace(3.7, function(ground)
			local at = ground.Position
			-- Rounded edges are allowed to fall away in the last stud.
			for _, side in { Vector3.new(1.2, 0, 0), Vector3.new(-1.2, 0, 0), Vector3.new(0, 0, 1.2), Vector3.new(0, 0, -1.2) } do
				local beside = LAYOUT.groundUnder(at + side + UP)
				if not beside or math.abs(beside.Position.Y - at.Y) > 1.5 then return end
			end
			if overGiant(at) then return end
			if at.Z > 106 then return end
			local distance, name = look(at + UP * 1.5, DOWN, 4)
			expect.truthy(distance, `nothing to see under your feet at {at}`)
			local off = distance - 1.5
			expect.truthy(off < 0.6 and off > -0.75, `{name} is {off} studs too low at {at}`)
			places += 1
			worst = math.max(worst, math.abs(off))
		end)
		expect.truthy(places > 4000, `only {places} places`)
	end)

	test("every wall and piece of furniture you bump into is really there, and hides its plain core", function()
		local world = server()
		local player = Play.join(world)
		local KitchenView = Play.mod(world, player, "Views/KitchenView")
		local faces = 0
		local function check(name, frame, size)
			local core = Play.as(world, player, function() return KitchenView.coreSize(size) end)
			expect.truthy(core.X > 0.5 and core.Y > 0.5 and core.Z > 0.5, `{name} core {core}`)
			for _, axis in { "X", "Y", "Z" } do
				local others = if axis == "X" then { "Y", "Z" } elseif axis == "Y" then { "X", "Z" } else { "X", "Y" }
				for _, sign in { -1, 1 } do
					local out = frame:VectorToWorldSpace(Vector3[if axis == "X" then "xAxis" elseif axis == "Y" then "yAxis" else "zAxis"]) * sign
					local function spread(length) return math.max(2, math.ceil(length / 9)) end
					local na, nb = spread(size[others[1]]), spread(size[others[2]])
					for a = 0, na do
						for b = 0, nb do
							-- Stay a little inside the edges, where corners are rounded.
							local place = { [axis] = sign * size[axis] / 2 }
							place[others[1]] = (a / na - 0.5) * (core[others[1]] - 1.4)
							place[others[2]] = (b / nb - 0.5) * (core[others[2]] - 1.4)
							local face = frame * Vector3.new(place.X, place.Y, place.Z)
							local from = face + out * 2.5
							if not LAYOUT.isInside(from) or from.Y < 0.2 or insideSolid(from, 0.4) or insideSolid(face + out * 0.3, 0) then continue end
							local distance = look(from, -out, 5.2)
							-- The hole in the fridge has round upper corners, so there `from` is inside the metal.
							if name == "FridgeWallTop" and not distance and look(from, out, 8) then continue end
							expect.truthy(distance, `you would walk into thin air at {name} {face}`)
							local inset = (size[axis] - core[axis]) / 2
							expect.truthy(distance < 2.5 + inset, `the core of {name} shows at {face}: {distance}`)
							faces += 1
						end
					end
				end
			end
		end
		for _, solid in SOLIDS do
			if solid.Modeled and not solid.Open and not solid.Name:find("^Giant") then check(solid.Name, CFrame.new((solid.Min + solid.Max) / 2), solid.Max - solid.Min) end
		end
		for _, ramp in LAYOUT.Ramps do
			local top = CFrame.lookAt((ramp.From + ramp.To) / 2, ramp.To)
			check(ramp.Name, top * CFrame.new(0, -LAYOUT.RampThickness / 2, 0), Vector3.new(ramp.Width, LAYOUT.RampThickness, (ramp.To - ramp.From).Magnitude))
		end
		expect.truthy(faces > 2000, `only {faces} checks`)
	end)

	test("nothing you see stands in the way without being solid", function()
		local points, done = 0, {}
		for _, t in triangles do
			local across, along = math.ceil(t.AB.Magnitude / 2.5), math.ceil(t.AC.Magnitude / 2.5)
			for i = 0, across do
				for j = 0, along do
					if i / across + j / along > 1.001 then break end
					local point = t.A + t.AB * (i / across) + t.AC * (j / along)
					-- Neighbors share corners. Look at each place once.
					local id = (point.X * 1.4 // 1) * 1e6 + (point.Y * 1.4 // 1) * 1e3 + point.Z * 1.4 // 1
					if done[id] then continue end
					done[id] = true
					if point.X < -129 or point.X > 129 or point.Z < -99 or point.Z > 115 or point.Y > 72 then continue end
					points += 1
					if insideSolid(point, 1.4) or overGiant(point) then continue end
					local ground = LAYOUT.groundUnder(point)
					if ground then
						local height = point.Y - ground.Position.Y
						expect.falsy(height > 0.8 and height < 7, `{t.Name} hangs {height} studs over the ground at {point}`)
					end
				end
			end
		end
		expect.truthy(points > 10000, `{points} points`)
	end)

	test("the cat flap, the window and the hole in the fridge are open", function()
		local door = LAYOUT.Door
		expect.truthy(door.Width >= 12 and door.Height >= 14)
		for x = -door.Width / 2 + 0.6, door.Width / 2 - 0.6, 2 do
			for y = 0.6, door.Height - 0.6, 2 do
				local hit, name = look(Vector3.new(x, y, 112), Vector3.new(0, 0, -1), 24)
				expect.falsy(hit, `{name} blocks the way in at {x}, {y}`)
			end
		end
		local hole = LAYOUT.FridgeHole
		expect.truthy(hole.Width >= 12 and hole.Height >= 14)
		for z = -hole.Width / 2 + 1.2, hole.Width / 2 - 1.2, 2 do
			for y = 0.6, 16, 2 do
				local hit, name = look(hole.Center + Vector3.new(6, y, z), Vector3.new(-1, 0, 0), 12)
				expect.falsy(hit, `{name} blocks the fridge at {z}, {y}`)
			end
		end
		local window, open = LAYOUT.Window, 0
		for x = 4, window.Width - 4, 5 do
			for y = 3, window.Height - 3, 5 do
				if not look(window.Center + Vector3.new(x - window.Width / 2, y, 8), Vector3.new(0, 0, -1), 16) then open += 1 end
			end
		end
		expect.truthy(open > 150, `{open} openings in the window`)
	end)

	test("every room can be walked to, with room for the biggest avatars and only small jumps", function()
		-- A flood of steps from the yard. Big avatars are about 4 wide and 8 tall.
		local STEP, HALF, TALL, JUMP = 2, 2, 8, 5
		local blocks = {}
		for _, solid in SOLIDS do table.insert(blocks, solid) end
		local function key(x, y, z) return `{x},{math.round(y)},{z}` end
		local function free(x, y, z)
			for _, block in blocks do
				if x + HALF > block.Min.X and x - HALF < block.Max.X and z + HALF > block.Min.Z and z - HALF < block.Max.Z and y + TALL > block.Min.Y and y + 2.2 < block.Max.Y then return false end
			end
			return true
		end
		local start = LAYOUT.Door.Center + Vector3.new(0, 0, 14)
		local queue, seen = { start }, { [key(start.X, 0, start.Z)] = true }
		local reached, head = {}, 1
		while head <= #queue do
			local here = queue[head]
			head += 1
			table.insert(reached, here)
			for _, move in { Vector3.new(STEP, 0, 0), Vector3.new(-STEP, 0, 0), Vector3.new(0, 0, STEP), Vector3.new(0, 0, -STEP) } do
				local at = here + move
				if at.Z > 130 or math.abs(at.X) > 128 then continue end
				local ground = LAYOUT.groundUnder(at + UP * (JUMP - 1))
				if not ground then continue end
				local next = ground.Position
				local id = key(next.X, next.Y, next.Z)
				if not seen[id] and free(next.X, next.Y, next.Z) then
					seen[id] = true
					table.insert(queue, next)
				end
			end
		end
		for index, spot in LAYOUT.Spots do
			local nearest = math.huge
			for _, place in reached do
				if math.abs(place.Y - spot.Position.Y) < 2 then nearest = math.min(nearest, (place - spot.Position).Magnitude) end
			end
			expect.truthy(nearest <= 6, `food spot {index} in {spot.Room} is {nearest} studs from anywhere you can stand`)
		end
	end)

	test("food floats in the open, never inside furniture", function()
		for index, spot in LAYOUT.Spots do
			local over = spot.Position + UP * 1.4
			expect.falsy(look(over, UP, 14), `something hangs over spot {index}`)
			for turn = 0, 7 do
				local way = CFrame.Angles(0, turn * math.pi / 4, 0).LookVector
				local hit, name = look(over + UP, way, 4)
				expect.falsy(hit, `{name} is {hit} studs from the food at spot {index}`)
			end
		end
	end)

	test("the whole kitchen shows up, nearest first, and nothing gray is left of it", function()
		local world = server()
		local order = {}
		local player = Play.join(world)
		local KitchenView = Play.mod(world, player, "Views/KitchenView")
		local Pieces = Play.as(world, player, function() return world:requireModule(world.shared.Config.ClientConfig).Kitchen.Pieces end)
		world:step(3)
		local visuals = Play.visuals(world, player)
		for _, child in visuals:GetChildren() do
			local name = child.Name:match("^Kitchen_(.+)")
			if name then table.insert(order, name) end
		end
		expect.equal(#order, #Pieces)
		for name in art do expect.truthy(table.find(Pieces, (name:gsub("Kitchen_", ""))), `{name} is never drawn`) end
		for _, name in Pieces do expect.truthy(KitchenView.isShown(name), name) end
		local function place(name) return table.find(order, name) end
		expect.truthy(place("FrontDoor") < place("WallNorth") and place("WallSouth") < place("Counter") and place("Floor") < place("Fridge"), table.concat(order, ", "))
		local CollectionService = world:service("CollectionService")
		for _, part in CollectionService:GetTagged("Placeholder") do
			-- The yard and the hiding spots are prompt 12.
			if part:IsDescendantOf(world:service("Workspace")) then expect.truthy(part.Name == "Yard" or part.Name:find("^Hideout"), `{part.Name} is still gray`) end
		end
		for _, solid in SOLIDS do
			if solid.Modeled then
				local block = world:service("Workspace").Map[solid.Name]
				expect.equal(block.Transparency, 1)
				expect.truthy(block.CanCollide and block.Anchored)
				-- The camera skips it either way; this saves it the trouble of finding out.
				expect.falsy(block.CanQuery)
			end
		end
		world:assertClean()
	end)

	test("the camera has something solid to stop at, and players can never touch it", function()
		local world = server()
		local player = Play.join(world)
		local cores = Play.visuals(world, player):FindFirstChild("KitchenCores")
		local map = world:service("Workspace").Map
		local count = 0
		for _, solid in SOLIDS do if solid.Modeled and not solid.Open and not solid.Name:find("^Giant") then count += 1 end end
		expect.equal(#cores:GetChildren(), count + #LAYOUT.Ramps)
		for _, core in cores:GetChildren() do
			expect.truthy(core.Transparency == 0 and core.CanCollide and core.CanQuery and core.Anchored, core.Name)
			expect.falsy(core.CanTouch)
			expect.falsy(core.CastShadow)
			local block = map[core.Name]
			local away = block.CFrame:PointToObjectSpace(core.Position)
			expect.truthy(away.Magnitude < 0.01, `{core.Name} is not in the middle`)
			expect.truthy(core.Size.X < block.Size.X and core.Size.Y < block.Size.Y and core.Size.Z < block.Size.Z, `{core.Name} sticks out`)
		end
		-- Plain, but in the colors of the real thing.
		expect.falsy(cores.Counter.Color == cores.FridgeSide.Color)
		expect.falsy(cores.CounterRamp.Color == cores.Counter.Color)
		expect.truthy(cores.WallWest.Color == cores.WallEast.Color)
	end)

	test("the room is there from the first moment, even before any model is ready", function()
		local world = server()
		local player = world:join({ runClient = true })
		world:step(0.01)
		local visuals = Play.visuals(world, player)
		expect.truthy(visuals:FindFirstChild("KitchenCores"), "no plain room")
	end)

	test("if meshes are not allowed, the plain room stays and no huge gray box hides it", function()
		local world = server()
		world.meshMode = "denied"
		local player = Play.join(world)
		world:step(3)
		for _, child in Play.visuals(world, player):GetChildren() do
			expect.falsy(child.Name:find("^Kitchen_"), `{child.Name} is a gray box`)
		end
		expect.truthy(Play.visuals(world, player):FindFirstChild("KitchenCores"))
		Play.stand(world, player, Vector3.new(0, 0, 60))
		world:step(2)
		world:assertClean()
	end)

	test("the sun shines where we want it, whatever Roblox does with the time", function()
		local world = server()
		local player = Play.join(world)
		local Config = Play.as(world, player, function() return world:requireModule(world.shared.Config.ClientConfig) end)
		local Lighting = world:service("Lighting")
		local goal = Config.Light.SunFrom.Unit
		expect.truthy(Lighting:GetSunDirection():Dot(goal) > 0.97, `sun at {Lighting:GetSunDirection()}`)
		expect.equal(Lighting.Brightness, Config.Light.Settings.Brightness)
		expect.equal(Lighting.OutdoorAmbient, Config.Light.Settings.OutdoorAmbient)
		world.sunStuck = true
		Play.as(world, player, function() Play.mod(world, player, "Views/Light").aim(Config.Light.SunFrom) end)
		expect.equal(Lighting.ClockTime, Config.Light.ClockTime)
		expect.equal(Lighting.GeographicLatitude, 0)
	end)

	test("walls let the sun in, furniture makes shadows, and the fridge has lights inside", function()
		local world = server()
		local player = Play.join(world)
		world:step(3)
		local visuals = Play.visuals(world, player)
		for _, name in { "Floor", "WallNorth", "WallSouth", "WallEast", "WallWest", "FrontDoor", "Beams" } do
			expect.falsy(visuals[`Kitchen_{name}`]:FindFirstChildWhichIsA("BasePart").CastShadow, name)
		end
		for _, name in { "Table", "Counter", "Fridge", "Ruler" } do
			expect.truthy(visuals[`Kitchen_{name}`]:FindFirstChildWhichIsA("BasePart").CastShadow, name)
		end
		local fridge = visuals.Kitchen_Fridge:FindFirstChildWhichIsA("BasePart")
		local lights = 0
		for _, spot in fridge:GetChildren() do
			if spot.ClassName == "Attachment" then
				lights += 1
				local at = fridge.CFrame * spot.Position
				expect.truthy(at.X > -126 and at.X < -64 and at.Y > 28 and at.Y < 118 and at.Z > -100 and at.Z < -44, `a lamp outside the fridge at {at}`)
			end
		end
		expect.equal(lights, 2)
	end)

	test("the kitchen stays within the budget for phones", function()
		local total, pieces = 0, 0
		for name, parts in art do
			for partName, part in parts do
				pieces += 1
				total += #part.corners / 3
				local text = fs.readFile(`src/shared/MeshData/{name}/{partName}.txt`)
				expect.truthy(#text < 190000, `{name} has {#text} characters`)
			end
		end
		expect.equal(total, #triangles)
		expect.truthy(total <= 32000, `{total} triangles`)
		expect.truthy(pieces <= 20, `{pieces} pieces`)
	end)
end
