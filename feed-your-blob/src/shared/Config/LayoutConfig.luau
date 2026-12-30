--!strict
-- Where everything is, in studs. The server builds invisible collision from this, food and pens are
-- placed from it, and the Blender kitchen is modeled to match. X is east, Y is up, north is -Z.
--
-- The door is in the middle of the south wall. The counter runs along the north wall with the
-- fridge at its west end. The giant sits at the west end of his table, facing the room.
--
-- Solids are what players bump into. A Barrier is an invisible wall. Modeled means the Blender model
-- is in the game, so the block itself is not drawn. Open means you can see past it, so it does not stop
-- the camera.
export type Solid = {
	Name: string,
	Min: Vector3,
	Max: Vector3,
	Barrier: boolean?,
	Modeled: boolean?,
	Open: boolean?,
}
-- A sloped or flat walkway. From and To are the middle of its top surface at each end.
export type Ramp = { Name: string, From: Vector3, To: Vector3, Width: number, Modeled: boolean? }
export type Spot = { Room: string, Position: Vector3 }
-- An upside-down cup, bowl or pot. Anyone under it is safe from the giant. `Open` is where the way in is.
export type Hideout = { Position: Vector3, Radius: number, Height: number, Open: Vector3, Look: string }
export type Pen = { Center: Vector3, Spawn: Vector3 }
export type Block = { Name: string, CFrame: CFrame, Size: Vector3 }
-- Something that only stands there. If players can bump into it, it also has a solid.
export type Prop = { Model: string, CFrame: CFrame, Scale: number? }

local COUNTER_Y, TABLE_Y, LOW_SHELF_Y = 56, 64, 28

local Layout = {}

-- Where the giant's model stands. He looks east, across the table.
Layout.Giant = CFrame.lookAlong(Vector3.new(-100, 0, 10), Vector3.xAxis)

-- The inside of the house. Only players in here make noise.
Layout.House = { Min = Vector3.new(-130, -10, -100), Max = Vector3.new(130, 150, 100) }
-- The way in is a cat flap in the giant's own front door.
Layout.Door = { Center = Vector3.new(0, 0, 100), Width = 28, Height = 26 }
-- An opening in the north wall, above the counter. Center is the middle of its bottom edge.
Layout.Window = { Center = Vector3.new(36, 80, -100), Width = 108, Height = 50 }
-- Something gnawed through the side of the fridge. It is how players get in from the counter.
Layout.FridgeHole = { Center = Vector3.new(-62, COUNTER_Y, -77), Width = 30, Height = 22 }

local function modeled(name: string, min: Vector3, max: Vector3): Solid
	return { Name = name, Min = min, Max = max, Modeled = true }
end
local function barrier(name: string, min: Vector3, max: Vector3): Solid
	return { Name = name, Min = min, Max = max, Barrier = true }
end

local WALL_TOP = 150
local window, hole = Layout.Window, Layout.FridgeHole
local windowWest, windowEast = window.Center.X - window.Width / 2, window.Center.X + window.Width / 2
local windowTop = window.Center.Y + window.Height
local holeNorth, holeSouth = hole.Center.Z - hole.Width / 2, hole.Center.Z + hole.Width / 2

Layout.Solids = {
	modeled("KitchenFloor", Vector3.new(-136, -4, -106), Vector3.new(136, 0, 106)),
	modeled("Yard", Vector3.new(-170, -4, 106), Vector3.new(170, 0, 250)),

	modeled("WallNorthWest", Vector3.new(-136, 0, -106), Vector3.new(windowWest, WALL_TOP, -100)),
	modeled("WallNorthEast", Vector3.new(windowEast, 0, -106), Vector3.new(136, WALL_TOP, -100)),
	modeled("WallUnderWindow", Vector3.new(windowWest, 0, -106), Vector3.new(windowEast, window.Center.Y, -100)),
	modeled("WallOverWindow", Vector3.new(windowWest, windowTop, -106), Vector3.new(windowEast, WALL_TOP, -100)),
	barrier("WindowGlass", Vector3.new(windowWest, window.Center.Y, -106), Vector3.new(windowEast, windowTop, -100)),
	modeled("WallWest", Vector3.new(-136, 0, -100), Vector3.new(-130, WALL_TOP, 100)),
	modeled("WallEast", Vector3.new(130, 0, -100), Vector3.new(136, WALL_TOP, 100)),
	modeled("WallSouthWest", Vector3.new(-136, 0, 100), Vector3.new(-14, WALL_TOP, 106)),
	modeled("WallSouthEast", Vector3.new(14, 0, 100), Vector3.new(136, WALL_TOP, 106)),
	modeled("WallOverDoor", Vector3.new(-14, 26, 100), Vector3.new(14, WALL_TOP, 106)),

	modeled("Counter", Vector3.new(-60, 0, -100), Vector3.new(130, COUNTER_Y, -56)),

	-- Too high to jump on.
	{
		Name = "SinkTap",
		Min = Vector3.new(38.5, COUNTER_Y, -100),
		Max = Vector3.new(57.5, 72, -95),
		Modeled = true,
		Open = true,
	},

	modeled("FridgeSide", Vector3.new(-130, 0, -100), Vector3.new(-126, 122, -44)),
	modeled("FridgeDivider", Vector3.new(-64, 0, -100), Vector3.new(-60, COUNTER_Y - 0.2, -44)),
	modeled("FridgeWallNorth", Vector3.new(-64, COUNTER_Y - 0.2, -100), Vector3.new(-60, 118, holeNorth)),
	modeled("FridgeWallSouth", Vector3.new(-64, COUNTER_Y - 0.2, holeSouth), Vector3.new(-60, 118, -44)),
	modeled("FridgeWallTop", Vector3.new(-64, COUNTER_Y + hole.Height, holeNorth), Vector3.new(-60, 118, holeSouth)),
	modeled("FridgeTop", Vector3.new(-130, 118, -100), Vector3.new(-60, 122, -44)),
	modeled("FridgeShelf", Vector3.new(-126, COUNTER_Y - 3, -100), Vector3.new(-64, COUNTER_Y, -48)),
	-- Sticks out further, like an open drawer, so players can hop down from the shelf above.
	modeled("FridgeDrawer", Vector3.new(-126, 0, -100), Vector3.new(-64, LOW_SHELF_Y, -32)),

	modeled("TableTop", Vector3.new(-70, TABLE_Y - 5, -30), Vector3.new(40, TABLE_Y, 40)),
	modeled("TableLegNW", Vector3.new(-66, 0, -26), Vector3.new(-58, TABLE_Y - 5, -18)),
	modeled("TableLegNE", Vector3.new(28, 0, -26), Vector3.new(36, TABLE_Y - 5, -18)),
	modeled("TableLegSW", Vector3.new(-66, 0, 28), Vector3.new(-58, TABLE_Y - 5, 36)),
	modeled("TableLegSE", Vector3.new(28, 0, 28), Vector3.new(36, TABLE_Y - 5, 36)),

	-- Things left lying around. All too high to jump on.
	modeled("Books", Vector3.new(-126, 0, 76), Vector3.new(-102, 12, 94)),
	modeled("Crate", Vector3.new(92, 0, 84), Vector3.new(108, 12, 98)),
	{
		Name = "UtensilJar",
		Min = Vector3.new(-27, COUNTER_Y, -100),
		Max = Vector3.new(-19, 68, -92),
		Modeled = true,
		Open = true,
	},

	-- Outside.
	modeled("HedgeWest", Vector3.new(-132, 0, 106), Vector3.new(-52, 8, 112)),
	modeled("HedgeEast", Vector3.new(52, 0, 106), Vector3.new(132, 8, 112)),
	{
		Name = "ArchWest",
		Min = Vector3.new(-27, 0, 124),
		Max = Vector3.new(-23, 46, 128),
		Modeled = true,
		Open = true,
	},
	{ Name = "ArchEast", Min = Vector3.new(23, 0, 124), Max = Vector3.new(27, 46, 128), Modeled = true, Open = true },

	-- His armchair, his legs down to the floor (his lap is the top), and his slippers.
	modeled("Giant", Vector3.new(-128, 0, -17), Vector3.new(-76, 110, 37)),
	modeled("GiantLegs", Vector3.new(-76, 0, -7), Vector3.new(-64, 50, 27)),
	modeled("GiantSlippers", Vector3.new(-64, 0, -7), Vector3.new(-54, 11, 27)),

	barrier("YardNorthWest", Vector3.new(-170, 0, 100), Vector3.new(-136, 60, 106)),
	barrier("YardNorthEast", Vector3.new(136, 0, 100), Vector3.new(170, 60, 106)),
	barrier("YardWest", Vector3.new(-176, 0, 100), Vector3.new(-170, 60, 250)),
	barrier("YardEast", Vector3.new(170, 0, 100), Vector3.new(176, 60, 250)),
	barrier("YardSouth", Vector3.new(-176, 0, 250), Vector3.new(176, 60, 256)),
} :: { Solid }

Layout.RampThickness = 3
Layout.Ramps = {
	-- Floor to counter, along the east wall: the giant's wooden ruler.
	{
		Name = "CounterRamp",
		From = Vector3.new(118, 0, 58),
		To = Vector3.new(118, COUNTER_Y, -58),
		Width = 18,
		Modeled = true,
	},
	-- Counter to table: his cutting board.
	{
		Name = "TableBridge",
		From = Vector3.new(20, COUNTER_Y, -58),
		To = Vector3.new(20, TABLE_Y, -28),
		Width = 14,
		Modeled = true,
	},
} :: { Ramp }

-- Hiding spots ------------------------------------------------------------------------------------

-- The way in is an arch, big enough for the tallest avatars.
Layout.WayIn = { Width = 9.6, Height = 11 }

local function hideout(look: string, x: number, y: number, z: number, openX: number, openZ: number): Hideout
	return {
		Position = Vector3.new(x, y, z),
		Radius = 7,
		Height = 15,
		Open = Vector3.new(openX, 0, openZ),
		Look = look,
	}
end
Layout.Hideouts = {
	hideout("Pot", -100, 0, 62, 1, 0),
	hideout("Mug", 46, 0, 22, 0, 1),
	hideout("Bowl", -22, 0, -46, 0, 1),
	hideout("Mug", 22, COUNTER_Y, -91, 0, 1),
	hideout("Pot", 112, COUNTER_Y, -91, -1, 0),
	hideout("Bowl", -61, TABLE_Y, 29, 1, 0),
} :: { Hideout }

-- What you bump into: a ring of straight walls that touch the round inside, a beam over the way in, and
-- a lid. Whoever stands inside these is hidden, and nobody else.
function Layout.hideoutWalls(spot: Hideout): { Block }
	local WALLS, THICK = 8, 1
	local base = CFrame.lookAlong(spot.Position, spot.Open)
	local radius, height = spot.Radius, spot.Height
	-- Measured at the outside, where the edge of the way in can be seen.
	local gap = math.asin(Layout.WayIn.Width / 2 / (radius + THICK * 1.35))
	local turn = (2 * math.pi - 2 * gap) / WALLS
	local length = 2 * (radius + THICK) * math.tan(turn / 2)
	local blocks: { Block } = {}
	for index = 1, WALLS do
		local wall = base * CFrame.Angles(0, gap + turn * (index - 0.5), 0) * CFrame.new(0, height / 2, -radius - THICK / 2)
		table.insert(blocks, { Name = "HideoutWall", CFrame = wall, Size = Vector3.new(length, height, THICK) })
	end
	local over = height - Layout.WayIn.Height
	table.insert(blocks, {
		Name = "HideoutBeam",
		CFrame = base * CFrame.new(0, height - over / 2, -radius - THICK / 2),
		Size = Vector3.new(Layout.WayIn.Width, over, THICK),
	})
	table.insert(blocks, {
		Name = "HideoutLid",
		CFrame = base * CFrame.new(0, height + THICK / 2, 0),
		Size = Vector3.new(radius * 2, THICK, radius * 2),
	})
	return blocks
end

-- Little pots that clang when someone walks or runs into them. Just off the usual paths, so whoever
-- looks where they are going, or sneaks, is fine.
Layout.Pots = {
	Vector3.new(18, 0, 50),
	Vector3.new(-30, 0, 26),
	Vector3.new(92, 0, 60),
	Vector3.new(66, COUNTER_Y, -78),
	Vector3.new(-4, COUNTER_Y, -78),
	Vector3.new(-40, COUNTER_Y, -82),
	Vector3.new(-104, COUNTER_Y, -68),
	Vector3.new(4, TABLE_Y, 12),
	Vector3.new(-32, TABLE_Y, -4),
} :: { Vector3 }

-- Food ---------------------------------------------------------------------------------------------

Layout.Spots = {} :: { Spot }
local function row(room: string, y: number, z: number, xs: { number })
	for _, x in xs do
		table.insert(Layout.Spots, { Room = room, Position = Vector3.new(x, y, z) })
	end
end

-- The first rows are just inside the door, so the first trip is quick.
row("Floor", 0, 80, { -40, -14, 14, 40 })
row("Floor", 0, 60, { -70, -28, 0, 28, 70 })
row("Floor", 0, 38, { -48, -14, 14, 92 })
row("Floor", 0, 14, { -40, 0, 56, 84 })
row("Floor", 0, -10, { -20, 14, 60, 92 })
row("Floor", 0, -36, { -40, 0, 74 })

row("Counter", COUNTER_Y, -66, { -44, -24, -4, 38, 58, 78, 98 })
row("Counter", COUNTER_Y, -88, { -50, -32, -14, 4, 40, 58, 76, 94 })

row("Fridge", COUNTER_Y, -60, { -114, -95, -76 })
row("Fridge", COUNTER_Y, -76, { -114, -95, -76 })
row("Fridge", COUNTER_Y, -92, { -114, -95, -76 })
row("Fridge", LOW_SHELF_Y, -40, { -114, -95, -76 })
row("Fridge", LOW_SHELF_Y, -60, { -114, -95, -76 })
row("Fridge", LOW_SHELF_Y, -84, { -114, -95, -76 })

row("Table", TABLE_Y, -18, { -56, -32, -8 })
row("Table", TABLE_Y, -4, { -44, -20, 4, 28 })
row("Table", TABLE_Y, 12, { -56, -32, -8, 16 })
row("Table", TABLE_Y, 28, { -44, -20, 4, 28 })

-- Blob pens ----------------------------------------------------------------------------------------

-- All the same distance from the door, so no pen is better than another.
Layout.PenDistance = 100
Layout.PenRadius = 22
Layout.Pens = {} :: { Pen }
for index = 0, 5 do
	local angle = math.rad(18 + 28.8 * index)
	-- Counted from west to east.
	local outward = Vector3.new(-math.cos(angle), 0, math.sin(angle))
	local door = Layout.Door.Center + Vector3.new(0, 0, 6)
	table.insert(Layout.Pens, {
		Center = door + outward * Layout.PenDistance,
		-- Between the pen and the door, looking at the blob.
		Spawn = door + outward * (Layout.PenDistance - Layout.PenRadius - 7),
	})
end

-- The fence around a pen: straight pieces between posts, open toward the door. Each post is a place where
-- two pieces meet. Trophies stand on the posts to the right of the opening, seen from the door.
Layout.PenFence = { Pieces = 16, OpenDegrees = 80, Height = 4.2, Thickness = 1.2 }
-- The food bowl stands in the opening, between the biggest blob and the player.
Layout.PenBowl = { Distance = 22.6, Radius = 2.4, Height = 1.4 }

-- Standing in the middle of the pen, looking at the door.
function Layout.penFrame(pen: Pen): CFrame
	return CFrame.lookAt(pen.Center, pen.Spawn)
end

local function fencePost(index: number): number
	local fence = Layout.PenFence
	return math.rad(fence.OpenDegrees / 2 + (360 - fence.OpenDegrees) * index / fence.Pieces)
end

-- Post 0 is right of the opening for someone standing in it and looking at the blob.
function Layout.penPost(pen: Pen, index: number): CFrame
	return Layout.penFrame(pen) * CFrame.Angles(0, fencePost(index), 0) * CFrame.new(0, 0, -Layout.PenRadius)
end

-- In front of the last post, on the other side of the opening.
function Layout.penSign(pen: Pen): CFrame
	local frame = Layout.penFrame(pen)
	return frame * CFrame.new(frame:PointToObjectSpace(Layout.penPost(pen, Layout.PenFence.Pieces).Position)) * CFrame.new(0, 0, -2.2)
end

function Layout.penTrophy(pen: Pen, index: number): CFrame
	local post = Layout.penPost(pen, index - 1).Position + Vector3.new(0, Layout.PenFence.Height + 1, 0)
	return Layout.penFrame(pen).Rotation + post
end

function Layout.penBlocks(pen: Pen): { Block }
	local fence, bowl = Layout.PenFence, Layout.PenBowl
	local blocks: { Block } = {}
	for index = 1, fence.Pieces do
		local a, b = Layout.penPost(pen, index - 1).Position, Layout.penPost(pen, index).Position
		local middle = CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, fence.Height / 2, 0)
		local size = Vector3.new(fence.Thickness, fence.Height, (b - a).Magnitude)
		table.insert(blocks, { Name = "PenFence", CFrame = middle, Size = size })
	end
	table.insert(blocks, {
		Name = "PenBowl",
		CFrame = Layout.penFrame(pen) * CFrame.new(0, bowl.Height / 2, -bowl.Distance),
		Size = Vector3.new(bowl.Radius * 1.8, bowl.Height, bowl.Radius * 1.8),
	})
	table.insert(blocks, {
		Name = "PenSign",
		CFrame = Layout.penSign(pen) * CFrame.new(0, 5.2, 0.4),
		Size = Vector3.new(10.6, 10.4, 1.4),
	})
	return blocks
end

-- Things that only stand there --------------------------------------------------------------------

Layout.Props = {
	-- Modeled right where they belong.
	{ Model = "Yard_Ground", CFrame = CFrame.identity },
	{ Model = "Yard_House", CFrame = CFrame.identity },
	{ Model = "Yard_Arch", CFrame = CFrame.identity },
	{ Model = "Yard_Hedges", CFrame = CFrame.identity },
	{ Model = "Yard_Meadow", CFrame = CFrame.identity },
	{ Model = "Towel", CFrame = CFrame.identity },
	{ Model = "WallTools", CFrame = CFrame.identity },
} :: { Prop }
local function prop(model: string, x: number, y: number, z: number, turn: number?, scale: number?)
	local place = CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(turn or 0), 0)
	table.insert(Layout.Props, { Model = model, CFrame = place, Scale = scale })
end
for _, thing in Layout.Solids do
	if table.find({ "Books", "Crate", "UtensilJar" }, thing.Name) then
		local middle = (thing.Min + thing.Max) / 2
		prop(thing.Name, middle.X, thing.Min.Y, middle.Z)
	end
end
-- The fence stands inside the barriers around the yard, so nobody ever walks through it.
for x = -160, 160, 20 do
	prop("YardFence", x, 0, 251)
end
for z = 117, 237, 20 do
	prop("YardFence", -171, 0, z, 90)
	prop("YardFence", 171, 0, z, 90)
end
for _, x in { -166, -146, 146, 166 } do
	prop("YardFence", x, 0, 103)
end
-- Trees and bushes are all behind the fence.
for index, place in
	{
		{ -190, 236 },
		{ -154, 274 },
		{ -96, 266 },
		{ -30, 278 },
		{ 34, 268 },
		{ 98, 276 },
		{ 150, 264 },
		{ 192, 240 },
		{ -196, 160 },
		{ 198, 150 },
		{ -262, 206 },
		{ 270, 196 },
	}
do
	prop("Tree", place[1], 0, place[2], index * 77, 0.95 + 0.13 * (index * 3 % 5))
end
for index, place in
	{ { -183, 186 }, { -184, 128 }, { -122, 260 }, { -62, 262 }, { 4, 261 }, { 66, 261 }, { 124, 262 }, { 184, 212 }, { 183, 124 } }
do
	prop("Bush", place[1], 0, place[2], index * 53, 0.9 + 0.15 * (index % 3))
end
for index, place in
	{ { -158, 118 }, { -150, 190 }, { -112, 236 }, { -36, 240 }, { 0, 226 }, { 40, 238 }, { 108, 238 }, { 154, 186 }, { 158, 120 }, { -46, 112 }, { 46, 112 } }
do
	prop("Flowers", place[1], 0, place[2], index * 41, 1.3)
end

-- Usual paths from the door to the middle of each area. Tests measure trip times with these, and
-- arrows can point along them.
Layout.Routes = {
	Floor = { Vector3.new(0, 0, 90), Vector3.new(10, 0, 30) },
	Counter = {
		Vector3.new(0, 0, 90),
		Vector3.new(118, 0, 64),
		Vector3.new(118, COUNTER_Y, -62),
		Vector3.new(40, COUNTER_Y, -76),
	},
	Fridge = {
		Vector3.new(0, 0, 90),
		Vector3.new(118, 0, 64),
		Vector3.new(118, COUNTER_Y, -62),
		Vector3.new(-50, COUNTER_Y, -76),
		Vector3.new(-95, COUNTER_Y, -70),
	},
	Table = {
		Vector3.new(0, 0, 90),
		Vector3.new(118, 0, 64),
		Vector3.new(118, COUNTER_Y, -62),
		Vector3.new(20, COUNTER_Y, -62),
		Vector3.new(20, TABLE_Y, -26),
		Vector3.new(-14, TABLE_Y, 6),
	},
} :: { [string]: { Vector3 } }

-- Is this position under a cup or bowl?
function Layout.isUnder(spot: Hideout, position: Vector3): boolean
	local away = position - spot.Position
	return away.X ^ 2 + away.Z ^ 2 <= spot.Radius ^ 2 and away.Y >= -1 and away.Y <= spot.Height
end

function Layout.isHidden(position: Vector3): boolean
	for _, spot in Layout.Hideouts do
		if Layout.isUnder(spot, position) then
			return true
		end
	end
	return false
end

-- The ground under a position, lying flat on it with +Y pointing away from the surface. Ramps give
-- a tilted result. nil over a bottomless drop.
function Layout.groundUnder(position: Vector3): CFrame?
	local height, up = -math.huge, Vector3.yAxis
	for _, block in Layout.Solids do
		local low, high = block.Min, block.Max
		local over = position.X >= low.X and position.X <= high.X and position.Z >= low.Z and position.Z <= high.Z
		if over and not block.Barrier and high.Y <= position.Y + 1 and high.Y > height then
			height = high.Y
		end
	end
	for _, ramp in Layout.Ramps do
		local along = ramp.To - ramp.From
		local flat = Vector3.new(along.X, 0, along.Z)
		local offset = position - ramp.From
		local progress = offset:Dot(flat) / flat:Dot(flat)
		local side = flat.Unit:Cross(Vector3.yAxis)
		if progress >= 0 and progress <= 1 and math.abs(offset:Dot(side)) <= ramp.Width / 2 then
			local top = ramp.From.Y + along.Y * progress
			if top <= position.Y + 1 and top > height then
				height, up = top, side:Cross(along).Unit
			end
		end
	end
	if height == -math.huge then
		return nil
	end
	local here = Vector3.new(position.X, height, position.Z)
	local right = up:Cross(Vector3.zAxis).Unit
	return CFrame.fromMatrix(here, right, up)
end

-- Where someone ends up by going straight ahead for a while: up and down ramps, but stopping at
-- walls, furniture and the edge of a drop. nil if they are not above any ground.
function Layout.walkFrom(position: Vector3, travel: Vector3): CFrame?
	local ground = Layout.groundUnder(position)
	local length = travel.Magnitude
	if not ground or length < 0.1 then
		return ground
	end
	local STRIDE, KNEE, BODY = 3, 2, 4
	local steps = math.ceil(length / STRIDE)
	local step = travel / steps
	for _ = 1, steps do
		local ahead = (ground :: CFrame).Position + step
		local nextGround = Layout.groundUnder(ahead + Vector3.new(0, KNEE, 0))
		local blocked = false
		for _, block in Layout.Solids do
			local low, high = block.Min, block.Max
			local tall = high.Y > ahead.Y + KNEE and low.Y < ahead.Y + BODY
			if tall and ahead.X >= low.X and ahead.X <= high.X and ahead.Z >= low.Z and ahead.Z <= high.Z then
				blocked = true
			end
		end
		if blocked or not nextGround or nextGround.Position.Y < ahead.Y - KNEE - 1 or Layout.isHidden(ahead) then
			break
		end
		ground = nextGround
	end
	return ground
end

-- Is there something overhead, so a hand cannot come straight down?
function Layout.isCovered(position: Vector3): boolean
	for _, block in Layout.Solids do
		local low, high = block.Min, block.Max
		if
			not block.Barrier
			and position.X >= low.X
			and position.X <= high.X
			and position.Z >= low.Z
			and position.Z <= high.Z
			and low.Y > position.Y
		then
			return true
		end
	end
	for _, ramp in Layout.Ramps do
		local middle = (ramp.From + ramp.To) / 2
		local flat = Vector3.new(ramp.To.X - ramp.From.X, 0, ramp.To.Z - ramp.From.Z)
		local offset = Vector3.new(position.X - middle.X, 0, position.Z - middle.Z)
		local along = offset:Dot(flat.Unit)
		local top = middle.Y + (ramp.To.Y - ramp.From.Y) * along / flat.Magnitude
		local beside = (offset - flat.Unit * along).Magnitude
		if math.abs(along) <= flat.Magnitude / 2 and beside <= ramp.Width / 2 and top > position.Y + 4 then
			return true
		end
	end
	return false
end

-- Can something reach straight from one point to the other without going through furniture?
function Layout.isClear(from: Vector3, to: Vector3): boolean
	local STEP = 3
	local steps = math.ceil((to - from).Magnitude / STEP)
	for step = 0, steps do
		local at = from:Lerp(to, step / math.max(1, steps))
		for _, block in Layout.Solids do
			local low, high = block.Min, block.Max
			if
				not block.Barrier
				and (at.X > low.X and at.X < high.X)
				and (at.Y > low.Y and at.Y < high.Y)
				and (at.Z > low.Z and at.Z < high.Z)
			then
				return false
			end
		end
	end
	return true
end

function Layout.isInside(position: Vector3): boolean
	local min, max = Layout.House.Min, Layout.House.Max
	return position.X >= min.X
		and position.X <= max.X
		and position.Y >= min.Y
		and position.Y <= max.Y
		and position.Z >= min.Z
		and position.Z <= max.Z
end

return Layout
