--!strict
-- Finds the way for someone on foot: around walls, furniture and pots, through the door, and up the
-- ramp. The yard and the floor are one grid; the countertop is only reached over the ramp. Pure: it
-- knows the map, not the players.
local LayoutConfig = require(script.Parent.Parent.Config.LayoutConfig)

local Route = {}

local CELL = 6
-- Half the width of a big avatar.
local BODY = 2.6
local WEST, EAST, NORTH, SOUTH = -170, 170, -100, 250
local COLUMNS, ROWS = math.ceil((EAST - WEST) / CELL), math.ceil((SOUTH - NORTH) / CELL)
-- What a step costs: straight, and diagonally.
local STRAIGHT, DIAGONAL = 5, 7

local ramp = LayoutConfig.Ramps[1]
Route.RampFoot = ramp.From + Vector3.new(0, 0, 7)
Route.RampTop = ramp.To - Vector3.new(0, 0, 6)

type Box = { MinX: number, MaxX: number, MinZ: number, MaxZ: number }
type Round = { X: number, Z: number, Radius: number }
local boxes: { Box }, rounds: { Round } = {}, {}

local function addBox(low: Vector3, high: Vector3)
	table.insert(boxes, { MinX = low.X - BODY, MaxX = high.X + BODY, MinZ = low.Z - BODY, MaxZ = high.Z + BODY })
end
for _, solid in LayoutConfig.Solids do
	-- Whatever stands between the ankles and the head.
	if solid.Min.Y < 5 and solid.Max.Y > 2 then
		addBox(solid.Min, solid.Max)
	end
end
local half = Vector3.new(ramp.Width / 2, 0, 0)
addBox(ramp.To - half, ramp.From + half)
for _, hideout in LayoutConfig.Hideouts do
	if hideout.Position.Y < 5 then
		table.insert(rounds, { X = hideout.Position.X, Z = hideout.Position.Z, Radius = hideout.Radius + 1.4 + BODY })
	end
end
for _, pot in LayoutConfig.Pots do
	-- They clang.
	if pot.Y < 5 then
		table.insert(rounds, { X = pot.X, Z = pot.Z, Radius = 5 })
	end
end
for _, pen in LayoutConfig.Pens do
	table.insert(rounds, { X = pen.Center.X, Z = pen.Center.Z, Radius = LayoutConfig.PenRadius + 1 + BODY })
end

local function isFree(x: number, z: number): boolean
	if x < WEST or x > EAST or z < NORTH or z > SOUTH then
		return false
	end
	for _, box in boxes do
		if x > box.MinX and x < box.MaxX and z > box.MinZ and z < box.MaxZ then
			return false
		end
	end
	for _, round in rounds do
		if (x - round.X) ^ 2 + (z - round.Z) ^ 2 < round.Radius ^ 2 then
			return false
		end
	end
	return true
end

local function isClear(from: Vector3, to: Vector3): boolean
	local along = to - from
	local steps = math.ceil(Vector3.new(along.X, 0, along.Z).Magnitude / 2)
	for step = 1, steps - 1 do
		local at = from + along * (step / steps)
		if not isFree(at.X, at.Z) then
			return false
		end
	end
	return true
end

local open: { boolean }?
local function openCells(): { boolean }
	if not open then
		local made = table.create(COLUMNS * ROWS, false)
		for row = 0, ROWS - 1 do
			for column = 0, COLUMNS - 1 do
				made[row * COLUMNS + column + 1] = isFree(WEST + (column + 0.5) * CELL, NORTH + (row + 0.5) * CELL)
			end
		end
		open = made
	end
	return open :: { boolean }
end

local function middleOf(cell: number): Vector3
	local column, row = (cell - 1) % COLUMNS, (cell - 1) // COLUMNS
	return Vector3.new(WEST + (column + 0.5) * CELL, 0, NORTH + (row + 0.5) * CELL)
end

-- The nearest cell with room to stand.
local function cellAt(at: Vector3): number?
	local cells = openCells()
	local column, row = (at.X - WEST) // CELL, (at.Z - NORTH) // CELL
	local best, bestDistance = nil :: number?, math.huge
	for across = -3, 3 do
		for down = -3, 3 do
			local c, r = column + across, row + down
			if c >= 0 and c < COLUMNS and r >= 0 and r < ROWS then
				local cell = r * COLUMNS + c + 1
				local away = (middleOf(cell) - Vector3.new(at.X, 0, at.Z)).Magnitude
				if cells[cell] and away < bestDistance then
					best, bestDistance = cell, away
				end
			end
		end
	end
	return best
end

local NEIGHBORS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }

-- For every cell, the next one on the shortest way to `goal`. Worked out once per goal.
local fields: { [number]: { [number]: number } } = {}
local function fieldTo(goal: number): { [number]: number }
	if fields[goal] then
		return fields[goal]
	end
	local cells = openCells()
	local after: { [number]: number }, cost: { [number]: number } = { [goal] = goal }, { [goal] = 0 }
	-- Cells by distance. Costs are small whole numbers, so no sorting is needed.
	local waiting: { [number]: { number } } = { [0] = { goal } }
	local distance, last = 0, 0
	while distance <= last do
		for _, cell in waiting[distance] or {} do
			if cost[cell] ~= distance then
				continue
			end
			local column, row = (cell - 1) % COLUMNS, (cell - 1) // COLUMNS
			for index, step in NEIGHBORS do
				local c, r = column + step[1], row + step[2]
				local there = r * COLUMNS + c + 1
				if c < 0 or c >= COLUMNS or r < 0 or r >= ROWS or not cells[there] then
					continue
				end
				-- Not diagonally around a corner.
				if index > 4 and not (cells[row * COLUMNS + c + 1] and cells[r * COLUMNS + column + 1]) then
					continue
				end
				local total = distance + (if index > 4 then DIAGONAL else STRAIGHT)
				if total < (cost[there] or math.huge) then
					cost[there], after[there] = total, cell
					waiting[total] = waiting[total] or {}
					table.insert(waiting[total], there)
					last = math.max(last, total)
				end
			end
		end
		distance += 1
	end
	fields[goal] = after
	return after
end

-- Adds the way over the floor and the yard to `path`, straightened out.
local function walk(path: { Vector3 }, to: Vector3)
	local from = path[#path]
	local start, goal = cellAt(from), cellAt(to)
	local after = if goal then fieldTo(goal) else {}
	if start and after[start] and not isClear(from, to) then
		local cells = {}
		local cell = start
		while cell ~= goal do
			table.insert(cells, middleOf(cell))
			cell = after[cell]
		end
		table.insert(cells, to)
		-- Always go to the furthest place that can be reached in a straight line.
		local here, index = from, 1
		while index <= #cells do
			local reach = index
			for ahead = index + 1, #cells do
				if isClear(here, cells[ahead]) then
					reach = ahead
				end
			end
			here = cells[reach]
			table.insert(path, here)
			index = reach + 1
		end
		return
	end
	table.insert(path, to)
end

local function isOnRamp(at: Vector3): boolean
	local progress = (at.Z - ramp.From.Z) / (ramp.To.Z - ramp.From.Z)
	local height = ramp.From.Y + (ramp.To.Y - ramp.From.Y) * progress
	return progress > 0.02 and progress < 1 and math.abs(at.X - ramp.From.X) <= ramp.Width / 2 and math.abs(at.Y - height) < 7
end

-- Along the front edge of the countertop, where nothing stands, then straight to the back.
local LANE = -67
local function along(path: { Vector3 }, to: Vector3)
	local from = path[#path]
	for _, x in { from.X, to.X } do
		local corner = Vector3.new(x, ramp.To.Y, LANE)
		if (corner - path[#path]).Magnitude > 4 and (corner - to).Magnitude > 4 then
			table.insert(path, corner)
		end
	end
	table.insert(path, to)
end

-- The corners of the way from someone's feet to a place, both included.
function Route.find(from: Vector3, to: Vector3): { Vector3 }
	local path = { from }
	local onRamp = isOnRamp(from)
	local isUp, goesUp = from.Y > 12 and not onRamp, to.Y > 12
	if isUp and goesUp then
		along(path, to)
	elseif goesUp then
		if not onRamp then
			walk(path, Route.RampFoot)
			table.insert(path, ramp.From)
		end
		table.insert(path, ramp.To)
		table.insert(path, Route.RampTop)
		along(path, to)
	else
		if isUp then
			along(path, Route.RampTop)
			table.insert(path, ramp.To)
		end
		if isUp or onRamp then
			table.insert(path, ramp.From)
			table.insert(path, Route.RampFoot)
		end
		walk(path, to)
	end
	return path
end

function Route.length(path: { Vector3 }): number
	local total = 0
	for index = 2, #path do
		total += (path[index] - path[index - 1]).Magnitude
	end
	return total
end

-- The point this many studs along the path, and which way it goes there. nil beyond the end.
function Route.along(path: { Vector3 }, studs: number): (Vector3?, Vector3?)
	for index = 2, #path do
		local step = path[index] - path[index - 1]
		local length = step.Magnitude
		if studs <= length and length > 0.01 then
			return path[index - 1] + step * (studs / length), step / length
		end
		studs -= length
	end
	return nil, nil
end

return Route
