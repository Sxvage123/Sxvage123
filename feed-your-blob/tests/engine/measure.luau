--!nonstrict
-- Measures the real Blender models, standing where the game puts them, by shooting rays at them.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local Measure = {}
local CELL = 10

local library = {}
for _, batch in { "Kitchen", "Props", "Yard", "Blob" } do
	for name, parts in serde.decode("json", fs.readFile(`art/out/{batch}.json`)) do library[name] = parts end
end
Measure.library = library

function Measure.count(name)
	local total = 0
	for _, part in library[name] do total += #part.corners / 3 end
	return total
end

local function eachCell(low, high, fn)
	for x = low.X // CELL, high.X // CELL do
		for y = low.Y // CELL, high.Y // CELL do
			for z = low.Z // CELL, high.Z // CELL do fn(x * 1e6 + y * 1e3 + z) end
		end
	end
end

-- `standing` is a list of { Model, CFrame, Scale? }.
function Measure.scene(standing)
	local triangles, cells = {}, {}
	for _, item in standing do
		local place, scale = item.CFrame or CFrame.identity, item.Scale or 1
		for _, part in library[item.Model] or error(`no model {item.Model}`) do
			local offset = Vector3.new(part.offset[1], part.offset[2], part.offset[3])
			local points = {}
			for index, v in part.vertices do points[index] = place * ((offset + Vector3.new(v[1], v[2], v[3])) * scale) end
			for index = 1, #part.corners, 3 do
				local a, b, c = points[part.corners[index][1] + 1], points[part.corners[index + 1][1] + 1], points[part.corners[index + 2][1] + 1]
				local entry = { A = a, AB = b - a, AC = c - a, Name = item.Model }
				table.insert(triangles, entry)
				eachCell(a:Min(b):Min(c) - Vector3.one * 0.01, a:Max(b):Max(c) + Vector3.one * 0.01, function(key)
					cells[key] = cells[key] or {}
					table.insert(cells[key], entry)
				end)
			end
		end
	end
	local scene = { triangles = triangles }

	-- The first thing you would see from `from` in that direction, as a distance and a name.
	function scene.look(from, direction, length)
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

	-- Points all over what you can see, a few studs apart. Neighbors share corners, so each place comes once.
	function scene.eachPoint(fn)
		local done, count = {}, 0
		for _, t in triangles do
			local across, along = math.ceil(t.AB.Magnitude / 2.5), math.ceil(t.AC.Magnitude / 2.5)
			for i = 0, across do
				for j = 0, along do
					if i / across + j / along > 1.001 then break end
					local point = t.A + t.AB * (i / across) + t.AC * (j / along)
					local id = (point.X * 1.4 // 1) * 1e6 + (point.Y * 1.4 // 1) * 1e3 + point.Z * 1.4 // 1
					if done[id] then continue end
					done[id] = true
					count += 1
					fn(point, t.Name)
				end
			end
		end
		return count
	end
	return scene
end

-- Is a point in one of these turned blocks { CFrame, Size }, or this close to it?
function Measure.inBlock(blocks, point, slack)
	for _, block in blocks do
		local at = block.CFrame:PointToObjectSpace(point)
		local half = block.Size / 2 + Vector3.one * slack
		if math.abs(at.X) < half.X and math.abs(at.Y) < half.Y and math.abs(at.Z) < half.Z then return block.Name end
	end
	return nil
end
-- How far a ray gets before it bumps into a turned block.
function Measure.bump(blocks, from, direction, length)
	local best = nil
	for _, block in blocks do
		local o, d = block.CFrame:PointToObjectSpace(from), block.CFrame:VectorToObjectSpace(direction)
		local near, far = -math.huge, math.huge
		for _, axis in { "X", "Y", "Z" } do
			local half = block.Size[axis] / 2
			if math.abs(d[axis]) < 1e-9 then
				if math.abs(o[axis]) > half then near, far = 1, 0 end
			else
				local a, b = (-half - o[axis]) / d[axis], (half - o[axis]) / d[axis]
				near, far = math.max(near, math.min(a, b)), math.min(far, math.max(a, b))
			end
		end
		if near <= far and far >= 0 and near <= length and (not best or near < best) then best = math.max(0, near) end
	end
	return best
end

return Measure
