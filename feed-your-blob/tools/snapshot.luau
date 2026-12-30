--!nonstrict
-- Plays short scenes with the real server and client code, and writes down what each player would
-- see: every UI object and every 3D piece. art/scene.py and tools/draw-hud.cjs turn that into pictures.
-- Usage: lune run tools/snapshot [name filter]
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local World = require("../tests/engine/world")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local OUT = "build/snapshots"
fs.writeDir(OUT)

local function start()
	local world = World.new({ shop = true }):boot()
	local function load(at)
		return world:asServer(function()
			return world:requireModule(at)
		end)
	end
	world.Layout = load(world.shared.Config.LayoutConfig)
	world.Food = load(world.shared.Config.FoodConfig)
	world.Remotes = load(world.shared.Remotes)
	world.PlayerData = load(world.server.Data)
	world.Actors = load(world.server.Services.Actors)
	world.Broadcast = load(world.server.Services.Broadcast)
	world.FoodService = load(world.server.Services.FoodService)
	return world
end

local function client(world, player, path)
	return world:asContext(world.clients[player].context, function()
		return world:requireModule(path)
	end)
end

-- New players first see their crying blob for a few seconds. Most pictures are about what comes after that.
local function settle(world, player, seconds)
	world:step(seconds)
	local Cutscene = client(world, player, world.client.Views.Cutscene)
	while Cutscene.eye do
		world:step(0.1)
	end
end

local function stand(world, player, position, facing)
	local at = position + Vector3.new(0, 3, 0)
	world.instances.asHarness(function()
		player.Character:PivotTo(CFrame.lookAt(at, Vector3.new(facing.X, at.Y, facing.Z)))
	end)
	world.Actors.forgetTravel(world.Actors.get(player))
end

local function give(world, player, changes)
	local data = world.PlayerData.get(player)
	world:asServer(function()
		data.Blob.Growth = changes.Growth or data.Blob.Growth
		data.Blob.Form = changes.Form or data.Blob.Form
		data.Coins = changes.Coins or data.Coins
		data.Upgrades.CarrySlots = changes.CarrySlots or data.Upgrades.CarrySlots
		data.Trophies = changes.Trophies or data.Trophies
		data.Book = changes.Book or data.Book
		if changes.Upgrades then
			data.Upgrades = { CarrySlots = changes.Upgrades[1], SoftShoes = changes.Upgrades[2], BiggerPen = changes.Upgrades[3] }
		end
		data.Upgrades.BiggerPen = changes.Level or data.Upgrades.BiggerPen
		for _, item in changes.Owned or {} do
			world.Actors.get(player).Owned[item] = true
		end
		data.Wear = { Hat = changes.Hat or data.Wear.Hat, Skin = changes.Skin or data.Wear.Skin }
		world.Broadcast.pen(world.Actors.get(player))
		world.Broadcast.me(player)
	end)
end

local function carry(world, player, names)
	local actor = world.Actors.get(player)
	world:asServer(function()
		for _, name in names do
			for index, food in world.Food.List do
				if food.Id == name then
					table.insert(actor.Carry, { Food = index })
				end
			end
		end
		world.Broadcast.carry(actor)
	end)
end

local function color(value)
	return { math.round(value.R * 255), math.round(value.G * 255), math.round(value.B * 255) }
end

-- Little 3D pictures: the same pieces and the same camera as in the real ViewportFrames.
local pictures = {}
local function rememberPicture(frame, key)
	if pictures[key] then
		return
	end
	local parts = {}
	for _, part in frame:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			table.insert(parts, {
				Model = part.Parent.Name, Part = part.Name, Visual = true, Color = color(part.Color),
				Size = { part.Size.X, part.Size.Y, part.Size.Z }, CFrame = { part.CFrame:GetComponents() },
			})
		end
	end
	local place = frame.CurrentCamera.CFrame
	local eye, at = place.Position, (place * CFrame.new(0, 0, -10)).Position
	pictures[key] = { Name = key, Parts = parts, Eye = { eye.X, eye.Y, eye.Z }, LookAt = { at.X, at.Y, at.Z }, FieldOfView = frame.CurrentCamera.FieldOfView, Wide = frame.AbsoluteSize.X / frame.AbsoluteSize.Y }
end

local function write(world, player, name, camera)
	local screen = world.clients[player].screen
	local hud = {}
	for order, item in world:screenshot(player) do
		local object = item.Instance
		local corner, strokes = nil, {}
		for _, child in object:GetChildren() do
			if child.ClassName == "UICorner" then
				corner = child.CornerRadius
			elseif child.ClassName == "UIStroke" then
				table.insert(strokes, { Thickness = child.Thickness * item.Scale, Color = color(child.Color) })
			end
		end
		local entry = {
			Name = object.Name, Class = object.ClassName, Order = order,
			X = item.X, Y = item.Y, W = item.W, H = item.H, Scale = item.Scale,
			Background = color(object.BackgroundColor3), BackgroundOpacity = 1 - object.BackgroundTransparency,
			Radius = corner and math.min(corner.Scale * math.min(item.W, item.H) + corner.Offset * item.Scale, math.min(item.W, item.H) / 2) or 0,
			Strokes = strokes, Picture = object:GetAttribute("Picture"),
		}
		local gradient = object:FindFirstChildOfClass("UIGradient")
		if gradient then
			entry.Fade = gradient.Rotation
		end
		if entry.Picture then
			-- Only a silhouette when the picture is tinted dark.
			entry.Dark = object.ImageColor3.G < 0.5
			rememberPicture(object, entry.Picture)
		end
		if object:IsA("TextLabel") or object:IsA("TextButton") then
			entry.Text, entry.TextSize = object.Text, object.TextSize * item.Scale
			entry.TextColor, entry.Align = color(object.TextColor3), object.TextXAlignment.Name
			entry.TextOpacity = 1 - object.TextTransparency
		end
		table.insert(hud, entry)
	end

	local root = player.Character.HumanoidRootPart
	local eye = camera and camera.From or (root.CFrame * CFrame.new(3, 7, 17)).Position
	local at = camera and camera.At or (root.CFrame * CFrame.new(0, 1.5, -6)).Position

	local parts = {}
	local Pool = client(world, player, world.client.Views.Pool)
	local mine = world:asContext(world.clients[player].context, Pool.folder)
	for _, part in world:service("Workspace"):GetDescendants() do
		if not part:IsA("BasePart") or part.Transparency >= 1 or part.Name == "HumanoidRootPart" then
			continue
		end
		local visuals = part:FindFirstAncestor("Visuals")
		if visuals and visuals ~= mine then
			continue
		end
		table.insert(parts, {
			Model = part.Parent.Name, Part = part.Name, Visual = visuals ~= nil,
			Size = { part.Size.X, part.Size.Y, part.Size.Z }, Color = color(part.Color),
			CFrame = { part.CFrame:GetComponents() }, Shadow = part.CastShadow, Clear = part.Transparency,
			Words = visuals and part:FindFirstChild("Words") and part.Words:FindFirstChildWhichIsA("TextLabel").Text or nil,
		})
	end
	local lamps = {}
	for _, light in mine:GetDescendants() do
		if light.ClassName == "PointLight" then
			local at = light.Parent.Parent.CFrame * light.Parent.Position
			table.insert(lamps, { At = { at.X, at.Y, at.Z }, Range = light.Range, Brightness = light.Brightness, Color = color(light.Color) })
		end
	end

	-- Words that float in the world, such as "+3", behind the rest of the screen.
	local view = CFrame.lookAt(eye, at)
	for _, gui in mine:GetDescendants() do
		if gui.ClassName == "BillboardGui" and gui.Enabled and gui.Name == "Bite" then
			local place = view:PointToObjectSpace(gui.Adornee.Position + gui.StudsOffsetWorldSpace)
			local label = gui:FindFirstChildOfClass("TextLabel")
			if place.Z < 0 then
				local perStud = screen.Height / 2 / math.tan(math.rad(35)) / -place.Z
				local wide, high = gui.Size.X.Offset, gui.Size.Y.Offset
				table.insert(hud, 1, {
					Name = "Bite", Class = "TextLabel", Order = 0, Scale = 1, X = screen.Width / 2 + place.X * perStud - wide / 2,
					Y = screen.Height / 2 - place.Y * perStud - high / 2, W = wide, H = high, Background = { 0, 0, 0 }, BackgroundOpacity = 0,
					Radius = 0, Strokes = { { Thickness = 3, Color = color(label.UIStroke.Color) } }, Text = label.Text, TextSize = label.TextSize,
					TextColor = color(label.TextColor3), Align = "Center", TextOpacity = 1 - label.TextTransparency,
				})
			end
		end
	end

	fs.writeFile(`{OUT}/{name}.json`, serde.encode("json", {
		Name = name, Screen = screen, Hud = hud, Parts = parts, Lamps = lamps,
		Eye = { eye.X, eye.Y, eye.Z }, LookAt = { at.X, at.Y, at.Z },
	}))
	world:assertClean()
	print(`{name}: {#hud} UI objects, {#parts} pieces`)
end

local function nearest(world, room, to)
	local best
	for spot, place in world.Layout.Spots do
		if place.Room == room and world:asServer(function() return world.FoodService.foodAt(spot) end) then
			if not best or (place.Position - to).Magnitude < (world.Layout.Spots[best].Position - to).Magnitude then
				best = spot
			end
		end
	end
	return best
end

local Scenes = {}

local function kitchen(name, screen, options)
	Scenes[name] = function()
		local world = start()
		local player = world:join({ runClient = true, screen = screen, name = "Me" })
		settle(world, player, 1.5)
		give(world, player, options.Give or {})
		if options.Carry then
			carry(world, player, options.Carry)
		end
		local spot = nearest(world, options.Room or "Floor", options.Near or Vector3.new(40, 0, 60))
		local place = world.Layout.Spots[spot].Position
		stand(world, player, place + Vector3.new(4, 0, 7), place + Vector3.new(-20, 0, -40))
		world:step(1.2)
		local Hud = client(world, player, world.client.Hud)
		if options.Noise then
			world:asServer(function()
				world.Broadcast.noise(options.Noise * 100)
				world.Broadcast.giant({ Phase = if options.Noise > 0.6 then "Stirring" else "Asleep" })
			end)
		end
		world:asContext(world.clients[player].context, function()
			if options.Pop then
				Hud.pop(options.Pop)
			end
		end)
		if options.Mode then
			world:tap(player, options.Mode)
		end
		if options.Status then
			world:asServer(function()
				player:SetAttribute("SaveStatus", options.Status)
			end)
		end
		world:step(0.3)
		write(world, player, name)
	end
end

local function home(name, screen, options)
	Scenes[name] = function()
		local world = start()
		local others = {}
		for index, other in { { 420, "Fire" }, { 1300, "Frost" }, { 60, "Plain" }, { 7000, "Gold" }, { 2600, "Toxic" } } do
			others[index] = world:join({ name = `Friend{index}` })
			world:step(0.6)
			give(world, others[index], { Growth = other[1], Form = other[2] })
		end
		local player = world:join({ runClient = true, screen = screen, name = "Me" })
		settle(world, player, 1.5)
		give(world, player, options.Give)
		carry(world, player, options.Carry)
		local pen = world.Layout.Pens[world.Actors.get(player).Pen]
		stand(world, player, pen.Spawn, pen.Center)
		world:step(2.5)
		if options.Press then
			options.Press(world, player)
		end
		if not options.NoWrite then
			write(world, player, name)
		end
	end
end

local function close(name, prepare)
	home(name, "Phone", {
		Give = { Growth = 210, Coins = 1840, CarrySlots = 3 }, Carry = { "Donut", "Cupcake", "Strawberry", "Cookie" }, NoWrite = true,
		Press = function(world, player)
			local pen = world.Actors.get(player).Pen
			local center = world.Layout.Pens[pen].Center
			local toward = (world.Layout.Pens[pen].Spawn - center).Unit
			prepare(world, player, pen)
			write(world, player, name, { From = center + toward * 17 + Vector3.new(6, 8, 0), At = center + Vector3.new(0, 4, 0) })
		end,
	})
end
close("blob_blink", function(world, player, pen)
	local BlobView = client(world, player, world.client.Views.BlobView)
	world:asContext(world.clients[player].context, function()
		BlobView.get(pen).BlinkAt = world.scheduler.now - 0.08
	end)
	world:step(0.02)
end)
close("blob_eating", function(world, player)
	world:tap(player, "Main")
	world:step(0.42)
end)

-- The giant in one of his moods, seen from somewhere. With `At` a hand is coming down there, landing
-- `Left` seconds from now (negative: it landed that long ago).
local function giant(name, screen, options)
	Scenes[name] = function()
		local world = start()
		local player = world:join({ runClient = true, screen = screen, name = "Me" })
		settle(world, player, 1.5)
		give(world, player, { Growth = 210, Coins = 1840, CarrySlots = 3 })
		carry(world, player, { "Donut", "Strawberry" })
		local facing = options.LookAt or options.From + (options.Facing or Vector3.new(0, 0, -40))
		stand(world, player, options.From, facing)
		world:step(options.Settle or 1.5)
		local mood = options.Mood or "Awake"
		world:asServer(function()
			if mood == "Awake" then
				world:requireModule(world.server.Services.GiantService).wake()
			elseif mood == "Stirring" then
				world.Broadcast.noise(74)
				world.Broadcast.giant({ Phase = "Stirring" })
			end
		end)
		world:step(1.6)
		if options.At then
			world:asServer(function()
				local ground = world.Layout.groundUnder(options.At + Vector3.new(0, 3, 0))
				world.Broadcast.slam(ground, world:service("Workspace"):GetServerTimeNow() + 2.2)
			end)
			local left = 2.2 - options.Left
			if options.Walk then
				for _ = 1, math.floor(left * 20) do
					stand(world, player, world:position(player) - Vector3.new(0, 3, 0) + options.Walk / 20, facing + options.Facing * 10)
					world:step(0.05)
				end
			else
				world:step(left)
			end
		end
		if options.Caught then
			world:asServer(function()
				world.Broadcast.caught(world.Actors.get(player), { 1 })
			end)
			world:step(0.4)
		end
		local camera = options.Eye and { From = options.Eye, At = options.LookAt }
		write(world, player, name, camera)
	end
end
-- The room itself, from a player's height.
local function room(name, screen, from, lookAt, back)
	local away = (from - lookAt) * Vector3.new(1, 0, 1)
	giant(name, screen, { From = from, LookAt = lookAt, Eye = from + away.Unit * (back or 13) + Vector3.new(2, 8, 0), Mood = "Asleep" })
end
room("room_door", "Laptop", Vector3.new(0, 0, 84), Vector3.new(0, 20, 0))
room("room_floor", "Phone", Vector3.new(60, 0, 40), Vector3.new(20, 26, -60))
room("room_west", "Laptop", Vector3.new(20, 0, 70), Vector3.new(-90, 36, 10))
room("room_ramp", "Phone", Vector3.new(118, 10, 38), Vector3.new(114, 44, -60))
room("room_counter", "Laptop", Vector3.new(96, 56, -74), Vector3.new(-60, 62, -78))
room("room_counter_east", "Phone", Vector3.new(-20, 56, -72), Vector3.new(130, 64, -80))
room("room_fridge", "Laptop", Vector3.new(-66, 56, -77), Vector3.new(-126, 64, -76), 9)
room("room_drawer", "Phone", Vector3.new(-90, 28, -44), Vector3.new(-96, 34, -100))
room("room_table", "Laptop", Vector3.new(14, 64, -18), Vector3.new(-60, 76, 20))
room("room_bridge", "Phone", Vector3.new(20, 58, -52), Vector3.new(10, 72, 20))
room("room_out", "Laptop", Vector3.new(0, 0, 66), Vector3.new(0, 24, 106))
room("room_yard", "Phone", Vector3.new(6, 0, 160), Vector3.new(0, 34, 100))
local HIS_FACE = Vector3.new(-92, 88, 10)
giant("giant_asleep_door", "Phone", { From = Vector3.new(-6, 0, 78), LookAt = Vector3.new(-92, 48, 10), Eye = Vector3.new(8, 9, 90), Mood = "Asleep" })
giant("giant_asleep_table", "Laptop", { From = Vector3.new(-30, 64, 6), LookAt = HIS_FACE, Eye = Vector3.new(-10, 73, 3), Mood = "Asleep" })
giant("giant_stirring_counter", "SmallTablet", { From = Vector3.new(-6, 56, -70), LookAt = HIS_FACE, Eye = Vector3.new(6, 66, -80), Mood = "Stirring" })
giant("giant_awake_table", "Laptop", { From = Vector3.new(-14, 64, 20), LookAt = HIS_FACE, Eye = Vector3.new(6, 74, 30), At = Vector3.new(-30, 64, 14), Left = 0.4 })
giant("giant_landed_floor", "Phone", { From = Vector3.new(4, 0, 84), LookAt = Vector3.new(-20, 16, 50), Eye = Vector3.new(16, 10, 98), At = Vector3.new(-16, 0, 58), Left = -0.12 })
giant("giant_under_table", "Phone", { From = Vector3.new(8, 0, 20), LookAt = Vector3.new(-30, 6, 8), Eye = Vector3.new(24, 9, 24), At = Vector3.new(-16, 0, 6), Left = 0.12 })
giant("giant_far_corner", "Laptop", { From = Vector3.new(60, 0, 70), LookAt = Vector3.new(-20, 60, 40), Eye = Vector3.new(120, 60, 90), At = Vector3.new(80, 0, 60), Left = 0.3 })
giant("giant_move_phone", "Phone", { From = Vector3.new(0, 0, 66), At = Vector3.new(0, 0, 60), Left = 0.8 })
giant("giant_stop_smallphone", "SmallPhone", { From = Vector3.new(20, 0, 70), At = Vector3.new(-18, 0, 70), Left = 0.9, Facing = Vector3.new(-40, 0, 0), Walk = Vector3.new(-16, 0, 0) })
giant("giant_ramp_laptop", "Laptop", { From = Vector3.new(118, 14, 24), At = Vector3.new(118, 26, 4), Left = 0.5 })
giant("giant_hand_phone", "Phone", { From = Vector3.new(0, 0, 80), At = Vector3.new(0, 0, 55), Left = 0.07 })
giant("giant_caught_phone", "Phone", { From = Vector3.new(0, 0, 66), At = Vector3.new(0, 0, 60), Left = -0.2, Caught = true })

-- The yard with six players: a new one, and others who are further. `carrying` turns the path arrows around.
local function yard(name, screen, options)
	Scenes[name] = function()
		local world = start()
		local others = {}
		for index, other in {
			{ 420, "Fire", "Milo", 1, 1 }, { 1300, "Frost", "SkaterBoi_2016", 2, 3 }, { 60, "Plain", "Zoe", 0, 0 },
			{ 15_000, "Gold", "TheRealBlobKing", 3, 5 }, { 2600, "Toxic", "Ava", 1, 2 },
		} do
			if options.Alone then break end
			others[index] = world:join({ name = other[3] })
			world:step(0.6)
			give(world, others[index], { Growth = other[1], Form = other[2], Level = other[4], Trophies = other[5] })
		end
		local player = world:join({ runClient = true, screen = screen, name = "Me" })
		settle(world, player, 1.5)
		give(world, player, { Growth = options.Growth or 210, Coins = 1840, CarrySlots = 3 })
		if options.Carry then carry(world, player, options.Carry) end
		local Layout = world.Layout
		for index, other in others do
			local pen = Layout.Pens[world.Actors.get(other).Pen]
			stand(world, other, pen.Spawn + Vector3.new(index * 2 - 6, 0, 0), pen.Center)
		end
		local pen = Layout.Pens[world.Actors.get(player).Pen]
		local from = options.From or pen.Spawn
		local lookAt = options.LookAt or pen.Center
		stand(world, player, from, lookAt)
		world:step(1.5)
		local away = ((from - lookAt) * Vector3.new(1, 0, 1)).Unit
		write(world, player, name, { From = options.Eye or from + away * 13 + Vector3.new(2, 8, 0), At = options.LookAt or pen.Center + Vector3.new(0, 7, 0) })
	end
end
yard("yard_spawn", "Phone", {})
yard("yard_new_player", "Laptop", { Growth = 0, Alone = true })
yard("yard_big_blob", "Laptop", { Growth = 60_000 })
yard("yard_from_door", "Laptop", { From = Vector3.new(0, 0, 118), LookAt = Vector3.new(0, 6, 200), Carry = { "Donut", "Cookie" } })
yard("yard_to_house", "Phone", { From = Vector3.new(10, 0, 178), LookAt = Vector3.new(0, 30, 100) })
yard("yard_path_home", "Laptop", { From = Vector3.new(8, 0, 114), LookAt = Vector3.new(84, 4, 140), Carry = { "Donut", "Cookie" } })
yard("yard_path_out", "Phone", { From = Vector3.new(60, 0, 134), LookAt = Vector3.new(0, 10, 108) })
yard("yard_above", "Laptop", { From = Vector3.new(0, 0, 120), Eye = Vector3.new(0, 130, 320), LookAt = Vector3.new(0, 6, 160) })

giant("safe_table", "Phone", { From = Vector3.new(-61, 64, 29), LookAt = Vector3.new(-92, 84, 10), Eye = Vector3.new(-46, 73, 34), Mood = "Awake", Settle = 2 })
giant("safe_floor", "Laptop", { From = Vector3.new(-100, 0, 62), LookAt = Vector3.new(-84, 14, 50), Eye = Vector3.new(-113, 9, 68), At = Vector3.new(-84, 0, 62), Left = 0.3, Settle = 2 })
-- Every hiding spot, from outside and from inside.
for index = 1, 6 do
	local function hide(name, screen, build)
		Scenes[name] = function()
			local world = start()
			local spot = world.Layout.Hideouts[index]
			local from, eye, lookAt = build(spot)
			giant(name, screen, { From = from, LookAt = lookAt, Eye = eye, Mood = "Asleep", Settle = 2 })
			Scenes[name]()
		end
	end
	hide(`hide_out_{index}`, "Phone", function(spot)
		local from = spot.Position + spot.Open * 17
		return from, from + spot.Open * 12 + Vector3.new(3, 8, 3), spot.Position + Vector3.new(0, 7, 0)
	end)
	hide(`hide_in_{index}`, "Laptop", function(spot)
		return spot.Position, spot.Position - spot.Open * 13 + Vector3.new(3, 8, 3), spot.Position + spot.Open * 6 + Vector3.new(0, 3, 0)
	end)
end

local GOODIES = { "Donut", "Cupcake", "Strawberry", "Cookie" }
kitchen("phone_grab", "Phone", { Noise = 0.2 })
kitchen("smallphone_busiest", "SmallPhone", {
	Give = { Growth = 5900, Coins = 987_654_321, CarrySlots = 5 }, Carry = { "Donut", "Burger", "Milk", "PizzaSlice", "GoldenEgg" },
	Noise = 0.86, Pop = "Hands full! Feed your blob first", Mode = "Sprint", Status = "Practice",
})
kitchen("tablet_grab", "SmallTablet", { Give = { Growth = 160, Coins = 5230, CarrySlots = 2 }, Carry = { "Chili" }, Room = "Counter", Noise = 0.55, Mode = "Sneak" })
kitchen("laptop_grab", "Laptop", { Give = { Growth = 160, Coins = 5230, CarrySlots = 2 }, Carry = { "Cookie" }, Room = "Counter", Noise = 0.4 })
home("phone_feed", "Phone", { Give = { Growth = 210, Coins = 1840, CarrySlots = 3 }, Carry = GOODIES })
home("desktop_feed", "Desktop", { Give = { Growth = 210, Coins = 1840, CarrySlots = 3 }, Carry = GOODIES })
home("console_feed", "Console", { Give = { Growth = 15_000, Coins = 4.2e6, CarrySlots = 5, Form = "Gold" }, Carry = GOODIES })

-- Windows, over the yard with other players around.
local function window(name, screen, options)
	Scenes[name] = function()
		local world = start()
		for _, other in { { 420, "Fire", "Milo" }, { 1300, "Frost", "Zoe" }, { 2600, "Toxic", "Ava" } } do
			local friend = world:join({ name = other[3] })
			world:step(0.6)
			give(world, friend, { Growth = other[1], Form = other[2] })
		end
		local player = world:join({ runClient = true, screen = screen, name = "Me" })
		settle(world, player, 1.5)
		give(world, player, options.Give or {})
		local pen = world.Layout.Pens[world.Actors.get(player).Pen]
		stand(world, player, options.From or pen.Spawn, options.LookAt or pen.Center)
		world:step(2)
		if options.Away then
			world:asServer(function()
				world.Actors.get(player).Away = options.Away
				world.Broadcast.me(player)
			end)
			world:step(0.5)
		end
		settle(world, player, 0)
		for _, press in options.Press or {} do
			if press == "Main" and world.clients[player].screen.Input ~= "Touch" then
				world:keyDown(player, "E")
			else
				world:tap(player, press)
			end
			world:step(0.3)
		end
		world:step(options.Wait or 0.5)
		write(world, player, name, options.Camera and options.Camera(world, player))
	end
end
local MIDDLE = { Growth = 420, Form = "Fire", Coins = 6400, Upgrades = { 2, 1, 1 }, Trophies = 2, Book = { Fire = 1, Toxic = 1 } }
local RICH = { Growth = 16_000, Form = "Gold", Coins = 4.2e6, Upgrades = { 5, 5, 3 }, Trophies = 12, Book = { Plain = 1, Fire = 3, Toxic = 1, Frost = 2, Gold = 5 } }
local BIG = { Growth = 15_300, Form = "Frost", Coins = 48_000, Upgrades = { 4, 3, 2 }, Trophies = 1, Book = { Toxic = 1 } }
window("win_upgrades_smallphone", "SmallPhone", { Give = MIDDLE, Press = { "OpenUpgrades" } })
window("win_upgrades_phone", "Phone", { Give = { Coins = 130 }, Press = { "OpenUpgrades" } })
window("win_upgrades_laptop", "Laptop", { Give = MIDDLE, Press = { "OpenUpgrades" } })
window("win_upgrades_console", "Console", { Give = RICH, Press = { "OpenUpgrades" } })
window("win_book_smallphone", "SmallPhone", { Give = MIDDLE, Press = { "OpenBook" } })
window("win_book_phone", "Phone", { Give = { Growth = 20 }, Press = { "OpenBook" } })
window("win_book_laptop", "Laptop", { Give = RICH, Press = { "OpenBook" } })
window("win_ready_phone", "Phone", { Give = BIG })
window("win_ready_laptop", "Laptop", { Give = BIG })
window("win_breakout_smallphone", "SmallPhone", { Give = BIG, Press = { "Main" } })
window("win_breakout_laptop", "SmallTablet", { Give = BIG, Press = { "Main" } })
window("win_away_smallphone", "SmallPhone", { Give = MIDDLE, Away = { Coins = 54_000, Seconds = 7200, Full = true } })
window("win_away_console", "Console", { Give = RICH, Away = { Coins = 28_800_000, Seconds = 9000, Full = false } })
window("win_menu_laptop", "Laptop", { Give = MIDDLE, From = Vector3.new(4, 0, 84), LookAt = Vector3.new(0, 20, 0) })
-- A brand new player, step by step. `At` gives where they stand and where they look.
local function first(name, screen, options)
	Scenes[name] = function()
		local world = start()
		local friend = world:join({ name = "Milo" })
		world:step(0.5)
		give(world, friend, { Growth = 700, Form = "Fire" })
		local player = world:join({ runClient = true, screen = screen, name = "Me" })
		settle(world, player, 7)
		if options.Give then give(world, player, options.Give) end
		if options.Carry then carry(world, player, options.Carry) end
		world:step(0.5)
		local pen = world.Layout.Pens[world.Actors.get(player).Pen]
		local guide = client(world, player, world.client.Guide)
		local at, look = options.At(world, pen, guide)
		stand(world, player, at, look)
		world:step(0.6)
		for _, button in options.Press or {} do world:tap(player, button) world:step(0.3) end
		if options.Then then options.Then(world, player) end
		local camera
		local root = player.Character.HumanoidRootPart
		if options.Film then
			camera = options.Film(world, player)
		else
			camera = { From = (root.CFrame * CFrame.new(3, 7, 17)).Position, At = (root.CFrame * CFrame.new(0, 1.5, -6)).Position }
			world:asContext(world.clients[player].context, function()
				world:service("Workspace").CurrentCamera.CFrame = CFrame.lookAt(camera.From, camera.At)
			end)
			world:step(options.Wait or 0.15)
		end
		write(world, player, name, camera)
	end
end
local function atHome(_, pen) return pen.Spawn, pen.Center end
local function atDoor() return Vector3.new(6, 0, 116), Vector3.new(0, 0, 60) end
local function atFood(_, _, guide)
	local food = guide.goal.At
	return food + Vector3.new(if food.X > 0 then 8 else -8, 0, 4), food
end
for _, screen in { "SmallPhone", "Laptop" } do
	local small = screen:lower()
	first(`first_1_{small}`, screen, { At = atHome })
	first(`first_2_{small}`, screen, { At = atDoor })
	first(`first_3_{small}`, screen, { At = atFood })
	first(`first_4_{small}`, screen, { At = function(_, pen) return Vector3.new(0, 0, 92), pen.Center end, Carry = { "Fry" } })
	first(`first_5_{small}`, screen, { At = atHome, Give = { Growth = 7, Coins = 120 }, Then = function(world, player)
		world:asServer(function() world.PlayerData.get(player).Tutorial = 3 world.Broadcast.me(player) end)
		world:step(0.5)
	end })
	first(`first_6_{small}`, screen, { At = atHome, Give = { Growth = 7, Coins = 120 }, Then = function(world, player)
		world:asServer(function() world.PlayerData.get(player).Tutorial = 3 world.Broadcast.me(player) end)
		world:step(0.5)
		world:tap(player, "OpenUpgrades")
		world:step(0.4)
	end })
	first(`first_8_{small}`, screen, { At = function() return Vector3.new(66, 0, 72), Vector3.new(118, 0, 50) end, Give = { Growth = 20 }, Then = function(world, player)
		world:asServer(function() world.PlayerData.get(player).Tutorial = 5 world.Broadcast.me(player) end)
		world:step(8)
	end })
end
for index, moment in { 1.3, 3.5 } do
	Scenes[`first_0_{index}`] = function()
		local world = start()
		local player = world:join({ runClient = true, screen = "SmallPhone", name = "Me" })
		local function eye() return world:asContext(world.clients[player].context, function() return client(world, player, world.client.Views.Cutscene).eye end) end
		repeat world:step(0.05) until eye()
		world:step(moment)
		local view = world:asContext(world.clients[player].context, function() return world:service("Workspace").CurrentCamera.CFrame end)
		write(world, player, `first_0_{index}`, { From = view.Position, At = (view * CFrame.new(0, 0, -20)).Position })
	end
end
for index, moment in { 0.3, 1.5, 3.2 } do
	first(`first_7_{index}`, "SmallPhone", { At = atHome, Film = function(world, player)
		give(world, player, { Growth = 14 })
		world:asServer(function() world.PlayerData.get(player).Tutorial = 3 world.Broadcast.me(player) end)
		world:step(0.5)
		give(world, player, { Growth = 18 })
		world:step(1.8 + moment)
		local view = world:asContext(world.clients[player].context, function() return world:service("Workspace").CurrentCamera.CFrame end)
		return { From = view.Position, At = (view * CFrame.new(0, 0, -20)).Position }
	end })
end

local STYLES = { "StarterPack", "ChefHat", "Sprinkles" }
window("win_shop_smallphone", "SmallPhone", { Give = MIDDLE, Press = { "OpenShop" } })
window("win_shop_phone", "Phone", { Give = { Coins = 30, Growth = 20, Owned = { "MoreSlots" } }, Press = { "OpenShop" } })
window("win_shop_console", "Console", { Give = RICH, Press = { "OpenShop" } })
window("win_shop_laptop", "Laptop", { Give = { Growth = 420, Form = "Fire", Owned = STYLES, Hat = "PartyHat" }, Press = { "OpenShop", "TabStyles" } })
window("win_style_smallphone", "SmallPhone", { Give = { Growth = 1300, Form = "Frost", Owned = STYLES, Hat = "ChefHat", Skin = "Sprinkles" }, Press = { "OpenShop", "TabStyles" } })
window("win_style_phone", "Phone", { Give = { Growth = 60 }, Press = { "OpenShop", "TabStyles" } })
-- Every hat on every form, in the yard. Each picture has three dressed blobs.
local ALL_STYLES = { "StarterPack", "ChefHat", "PropellerCap", "Sunglasses", "Sprinkles", "Rainbow" }
local HATS = { "PartyHat", "ChefHat", "PropellerCap", "Sunglasses" }
for index, hat in HATS do
	Scenes[`hats_{index}`] = function()
		local world = start()
		local player
		for place, form in { "Plain", "Toxic", "Fire", "Frost", "Gold", "Plain" } do
			local friend = world:join({ name = form, runClient = place == 6 })
			world:step(0.6)
			give(world, friend, { Growth = 700, Form = form, Owned = ALL_STYLES, Hat = hat, Skin = if place == 6 then "Rainbow" elseif place == index then "Sprinkles" else "" })
			player = friend
		end
		world:step(3)
		local side = if index % 2 == 0 then 1 else -1
		local at = Vector3.new(side * 66, 8, 176)
		stand(world, player, Vector3.new(0, 0, 122), at)
		world:step(0.5)
		write(world, player, `hats_{index}`, { From = Vector3.new(-side * 6, 24, 116), At = at })
	end
end
-- The show, moment by moment, through the owner's camera.
for index, moment in { 0.9, 1.5, 2.2, 3.1, 4.05, 4.6 } do
	window(`show_{index}`, if index % 2 == 0 then "Phone" else "Laptop", {
		Give = BIG, Press = { "Main", "Go" }, Wait = moment,
		Camera = function(world, player)
			local place = world:asContext(world.clients[player].context, function()
				return world:service("Workspace").CurrentCamera.CFrame
			end)
			return { From = place.Position, At = (place * CFrame.new(0, 0, -30)).Position }
		end,
	})
end

local function useIt(world, player)
	if world.clients[player].screen.Input == "Touch" then world:tap(player, "Main") else world:keyDown(player, "E") world:step(0.05) end
end
-- One picture of a moment that should feel good: a bite, the last step before he wakes, a close call.
local function moment(name, screen, options)
	Scenes[name] = function()
		local world = start()
		local player = world:join({ runClient = true, screen = screen, name = "Me" })
		settle(world, player, 7)
		world:asServer(function() world.PlayerData.get(player).Tutorial = 6 end)
		give(world, player, { Growth = options.Growth or 210, Coins = 1840, CarrySlots = 3 })
		if options.Carry then carry(world, player, options.Carry) end
		local at, look = options.At(world, player)
		stand(world, player, at, look)
		world:step(options.Settle or 1.2)
		options.Then(world, player)
		local root = player.Character.HumanoidRootPart
		write(world, player, name, options.Film and options.Film(world, player)
			or { From = (root.CFrame * CFrame.new(3, 7, 17)).Position, At = (root.CFrame * CFrame.new(0, 1.5, -6)).Position })
	end
end
local function wakeHim(world) world:asServer(function() world:requireModule(world.server.Services.GiantService).wake() end) end
local function atMyBlob(world, player)
	local pen = world.Layout.Pens[world.Actors.get(player).Pen]
	return pen.Spawn, pen.Center
end
local function slamAt(world, at, seconds)
	world:asServer(function()
		world.Broadcast.slam(world.Layout.groundUnder(at + Vector3.new(0, 3, 0)), world:service("Workspace"):GetServerTimeNow() + 2)
	end)
	world:step(seconds)
end
for _, screen in { "SmallPhone", "Laptop" } do
	local small = screen:lower()
	local snacks = { "Donut", "Cupcake", "Chili", "Cookie" }
	moment(`feel_bite_{small}`, screen, { At = atMyBlob, Carry = snacks, Then = function(world, player)
		useIt(world, player)
		world:step(0.72)
	end })
	moment(`feel_grown_{small}`, screen, { At = atMyBlob, Growth = 148, Carry = snacks, Then = function(world, player)
		useIt(world, player)
		world:step(1.05)
	end })
	moment(`feel_grab_{small}`, screen, { At = function(world)
		local place = world.Layout.Spots[nearest(world, "Floor", Vector3.new(14, 0, 60))].Position
		return place + Vector3.new(1, 0, 6), place
	end, Then = function(world, player)
		useIt(world, player)
		world:step(0.03)
	end, Settle = 0.4 })
	moment(`feel_heat_{small}`, screen, { At = function() return Vector3.new(30, 0, 50), Vector3.new(-60, 0, 5) end, Then = function(world)
		world:asServer(function()
			world.Broadcast.noise(88)
			world.Broadcast.giant({ Phase = "Stirring" })
		end)
		world:step(0.7)
	end })
	moment(`feel_run_{small}`, screen, { At = function() return Vector3.new(44, 0, 66), Vector3.new(46, 0, 22) end, Then = function(world)
		wakeHim(world)
		world:step(1)
	end })
	moment(`feel_last_{small}`, screen, { At = function() return Vector3.new(30, 0, 50), Vector3.new(-60, 0, 5) end, Then = function(world)
		wakeHim(world)
		world:step(0.5)
		slamAt(world, Vector3.new(20, 0, 46), 1.75)
	end })
	moment(`feel_phew_{small}`, screen, { At = function() return Vector3.new(30, 0, 50), Vector3.new(-60, 0, 5) end, Then = function(world, player)
		wakeHim(world)
		world:step(0.5)
		slamAt(world, Vector3.new(30, 0, 50), 0.6)
		stand(world, player, Vector3.new(42, 0, 66), Vector3.new(20, 0, 40))
		world:step(1.9)
	end })
end

local filter = process.args[1]
for name, scene in Scenes do
	if not filter or name:find(filter, 1, true) then
		scene()
	end
end
local list = {}
for _, picture in pictures do
	table.insert(list, picture)
end
fs.writeFile(`{OUT}/icons.list`, serde.encode("json", list))
