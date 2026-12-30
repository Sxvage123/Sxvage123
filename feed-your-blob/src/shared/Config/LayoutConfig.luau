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
-- An upside-down cup or bowl. Anyone under it is safe from the giant. `Open` is where the way in is.
export type Hideout = { Position: Vector3, Radius: number, Height: number, Open: Vector3 }
export type Pen = { Center: Vector3, Spawn: Vector3 }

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

local function solid(name: string, min: Vector3, max: Vector3): Solid
	return { Name = name, Min = min, Max = max }
end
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
	solid("Yard", Vector3.new(-170, -4, 106), Vector3.new(170, 0, 250)),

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

local function hideout(x: number, y: number, z: number, openX: number, openZ: number): Hideout
	return { Position = Vector3.new(x, y, z), Radius = 7, Height = 15, Open = Vector3.new(openX, 0, openZ) }
end
Layout.Hideouts = {
	hideout(-100, 0, 62, 1, 0),
	hideout(46, 0, 22, 0, 1),
	hideout(-22, 0, -46, 0, 1),
	hideout(22, COUNTER_Y, -91, 0, 1),
	hideout(112, COUNTER_Y, -91, -1, 0),
	hideout(-61, TABLE_Y, 29, 1, 0),
} :: { Hideout }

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
function Layout.isHidden(position: Vector3): boolean
	for _, spot in Layout.Hideouts do
		local away = position - spot.Position
		if away.X ^ 2 + away.Z ^ 2 <= spot.Radius ^ 2 and away.Y >= -1 and away.Y <= spot.Height then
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
