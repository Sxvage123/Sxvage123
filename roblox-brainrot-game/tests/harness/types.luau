--!nocheck
-- Roblox value types (Vector3, CFrame, Color3, ...) with real maths, for the headless mock.
-- Only what the game uses is here. Anything missing raises by name, so add it when a new script needs it.
local sqrt, abs, clamp = math.sqrt, math.abs, math.clamp
local TYPE = {} -- key holding a value type's name in its metatable

local realType, realTypeof = type, typeof
local function rtypeof(v)
	if realType(v) == "table" then
		local mt = getmetatable(v)
		if realType(mt) == "table" and rawget(mt, TYPE) then
			return rawget(mt, TYPE)
		end
	end
	return realTypeof(v)
end
local function rtype(v)
	local t = rtypeof(v)
	if t == "Vector3" then
		return "vector"
	end
	local raw = realType(v)
	return if raw == "table" and t ~= "table" then "userdata" else raw
end
local function expect(v, want, what)
	if rtypeof(v) ~= want then
		error(`{what}: expected {want}, got {rtypeof(v)}`, 3)
	end
	return v
end
local function valueType(name, getters, methods, tostr)
	local mt = { [TYPE] = name }
	mt.__index = function(self, key)
		local m = methods[key]
		if m ~= nil then
			return m
		end
		local g = getters[key]
		if g then
			return g(self)
		end
		error(`{tostring(key)} is not a valid member of {name}`, 2)
	end
	mt.__newindex = function(_, key)
		error(`{name}.{tostring(key)} cannot be assigned to`, 2)
	end
	mt.__tostring = tostr or function()
		return name
	end
	return mt
end

-- Vector3 ----------------------------------------------------------------------------------------
local vm, vg = {}, {}
local V3 = valueType("Vector3", vg, vm, function(s)
	return `{s.X}, {s.Y}, {s.Z}`
end)
local function v3(x, y, z)
	return setmetatable({ X = x, Y = y, Z = z }, V3)
end
function vg.Magnitude(s)
	return sqrt(s.X * s.X + s.Y * s.Y + s.Z * s.Z)
end
function vg.Unit(s)
	local m = s.Magnitude
	return v3(s.X / m, s.Y / m, s.Z / m) -- NaN for a zero vector, as in Roblox
end
function vm.Dot(a, b)
	return a.X * b.X + a.Y * b.Y + a.Z * b.Z
end
function vm.Cross(a, b)
	return v3(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X)
end
function vm.Lerp(a, b, t)
	return a + (b - a) * t
end
function vm.Max(a, b)
	return v3(math.max(a.X, b.X), math.max(a.Y, b.Y), math.max(a.Z, b.Z))
end
function vm.Min(a, b)
	return v3(math.min(a.X, b.X), math.min(a.Y, b.Y), math.min(a.Z, b.Z))
end
V3.__add = function(a, b)
	expect(a, "Vector3", "Vector3 +")
	expect(b, "Vector3", "Vector3 +")
	return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
V3.__sub = function(a, b)
	expect(a, "Vector3", "Vector3 -")
	expect(b, "Vector3", "Vector3 -")
	return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
V3.__mul = function(a, b)
	if realType(a) == "number" then
		return v3(a * b.X, a * b.Y, a * b.Z)
	elseif realType(b) == "number" then
		return v3(a.X * b, a.Y * b, a.Z * b)
	end
	expect(b, "Vector3", "Vector3 *")
	return v3(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V3.__div = function(a, b)
	if realType(b) == "number" then
		return v3(a.X / b, a.Y / b, a.Z / b)
	end
	return v3(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
end
V3.__unm = function(a)
	return v3(-a.X, -a.Y, -a.Z)
end
V3.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y and a.Z == b.Z
end
local function num(v, default)
	return expect(if v == nil then default else v, "number", "constructor argument")
end
local Vector3 = {
	new = function(x, y, z)
		return v3(num(x, 0), num(y, 0), num(z, 0))
	end,
	zero = v3(0, 0, 0), one = v3(1, 1, 1), xAxis = v3(1, 0, 0), yAxis = v3(0, 1, 0), zAxis = v3(0, 0, 1),
}

-- Plain records ----------------------------------------------------------------------------------
local function record(name, names, defaults)
	local mt = valueType(name, {}, {})
	mt.__eq = function(a, b)
		for _, key in names do
			if rawget(a, key) ~= rawget(b, key) then
				return false
			end
		end
		return true
	end
	return function(...)
		local args, out = { ... }, {}
		for i, key in names do
			local v = args[i]
			out[key] = if v == nil then defaults[i] else v
		end
		return setmetatable(out, mt)
	end
end
local vector2 = record("Vector2", { "X", "Y" }, { 0, 0 })
local udim = record("UDim", { "Scale", "Offset" }, { 0, 0 })
local udim2Raw = record("UDim2", { "X", "Y" }, {})
local function udim2(xs, xo, ys, yo)
	return udim2Raw(udim(num(xs, 0), num(xo, 0)), udim(num(ys, 0), num(yo, 0)))
end
local numberRange = record("NumberRange", { "Min", "Max" }, {})
local numberKey = record("NumberSequenceKeypoint", { "Time", "Value", "Envelope" }, { 0, 0, 0 })
local colorKey = record("ColorSequenceKeypoint", { "Time", "Value" }, {})
local function sequence(name, keypoint, valueKind)
	local make = record(name, { "Keypoints" }, {})
	return function(a, b)
		if rtypeof(a) == "table" then
			assert(#a >= 2, `{name} requires at least 2 keypoints`)
			assert(a[1].Time == 0 and a[#a].Time == 1, `{name} must start at time 0 and end at time 1`)
			return make(a)
		end
		expect(a, valueKind, `{name}.new`)
		return make({ keypoint(0, a), keypoint(1, if b == nil then a else b) })
	end
end

-- Color3 -----------------------------------------------------------------------------------------
local colorMethods = {}
local C3 = valueType("Color3", {}, colorMethods, function(s)
	return `{s.R}, {s.G}, {s.B}`
end)
C3.__eq = function(a, b)
	return a.R == b.R and a.G == b.G and a.B == b.B
end
local function color(r, g, b)
	return setmetatable({ R = num(r, 0), G = num(g, 0), B = num(b, 0) }, C3)
end
function colorMethods.Lerp(a, b, t)
	return color(a.R + (b.R - a.R) * t, a.G + (b.G - a.G) * t, a.B + (b.B - a.B) * t)
end
function colorMethods.ToHSV(c)
	local hi, lo = math.max(c.R, c.G, c.B), math.min(c.R, c.G, c.B)
	local d, h = hi - lo, 0
	if d > 0 then
		if hi == c.R then
			h = ((c.G - c.B) / d) % 6
		elseif hi == c.G then
			h = (c.B - c.R) / d + 2
		else
			h = (c.R - c.G) / d + 4
		end
	end
	return h / 6, if hi == 0 then 0 else d / hi, hi
end
local Color3 = {
	new = color,
	fromRGB = function(r, g, b)
		return color(num(r, 0) / 255, num(g, 0) / 255, num(b, 0) / 255)
	end,
	fromHSV = function(h, s, v)
		local function f(n)
			local k = (n + h * 6) % 6
			return v - v * s * math.max(0, math.min(k, 4 - k, 1))
		end
		return color(f(5), f(3), f(1))
	end,
	fromHex = function(hex)
		local digits = string.gsub(hex, "#", "")
		assert(string.match(digits, "^%x%x%x%x%x%x$"), "Color3.fromHex: bad hex colour")
		local function part(i)
			return tonumber(string.sub(digits, i, i + 1), 16) / 255
		end
		return color(part(1), part(3), part(5))
	end,
}

-- CFrame -----------------------------------------------------------------------------------------
-- Position plus a row-major rotation: r[1..3] is the top row. Columns are right, up, back.
local cm, cg = {}, {}
local CF = valueType("CFrame", cg, cm, function(s)
	return `{s.X}, {s.Y}, {s.Z}`
end)
local IDENTITY = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
local function cf(x, y, z, r)
	return setmetatable({ X = x, Y = y, Z = z, r = r or IDENTITY }, CF)
end
local function matMul(a, b)
	local out = {}
	for row = 0, 2 do
		for col = 1, 3 do
			out[row * 3 + col] = a[row * 3 + 1] * b[col] + a[row * 3 + 2] * b[col + 3] + a[row * 3 + 3] * b[col + 6]
		end
	end
	return out
end
local function rotate(r, x, y, z)
	return r[1] * x + r[2] * y + r[3] * z, r[4] * x + r[5] * y + r[6] * z, r[7] * x + r[8] * y + r[9] * z
end
local function transpose(r)
	return { r[1], r[4], r[7], r[2], r[5], r[8], r[3], r[6], r[9] }
end
local function axisAngle(axis, angle)
	local u = axis.Unit
	local x, y, z = u.X, u.Y, u.Z
	local c, s = math.cos(angle), math.sin(angle)
	local t = 1 - c
	return {
		t * x * x + c, t * x * y - s * z, t * x * z + s * y,
		t * x * y + s * z, t * y * y + c, t * y * z - s * x,
		t * x * z - s * y, t * y * z + s * x, t * z * z + c,
	}
end
local function euler(first, second, third)
	return cf(0, 0, 0, matMul(matMul(first, second), third))
end
local RX, RY, RZ = Vector3.xAxis, Vector3.yAxis, Vector3.zAxis
local function lookRotation(dir, up)
	if not (dir.Magnitude > 1e-9) then -- also catches NaN
		return IDENTITY
	end
	local back = -dir.Unit
	local right = (up or RY):Cross(back)
	right = if right.Magnitude < 1e-6 then RX else right.Unit -- looking straight up or down
	local top = back:Cross(right)
	return { right.X, top.X, back.X, right.Y, top.Y, back.Y, right.Z, top.Z, back.Z }
end
function cg.Position(s)
	return v3(s.X, s.Y, s.Z)
end
function cg.Rotation(s)
	return cf(0, 0, 0, s.r)
end
function cg.XVector(s)
	return v3(s.r[1], s.r[4], s.r[7])
end
function cg.YVector(s)
	return v3(s.r[2], s.r[5], s.r[8])
end
function cg.ZVector(s)
	return v3(s.r[3], s.r[6], s.r[9])
end
function cg.LookVector(s)
	return v3(-s.r[3], -s.r[6], -s.r[9])
end
cg.RightVector, cg.UpVector = cg.XVector, cg.YVector
CF.__mul = function(a, b)
	expect(a, "CFrame", "CFrame *")
	if getmetatable(b) == V3 then
		local x, y, z = rotate(a.r, b.X, b.Y, b.Z)
		return v3(a.X + x, a.Y + y, a.Z + z)
	end
	expect(b, "CFrame", "CFrame *")
	local x, y, z = rotate(a.r, b.X, b.Y, b.Z)
	local r = if b.r == IDENTITY then a.r elseif a.r == IDENTITY then b.r else matMul(a.r, b.r)
	return cf(a.X + x, a.Y + y, a.Z + z, r)
end
CF.__add = function(a, b)
	expect(b, "Vector3", "CFrame +")
	return cf(a.X + b.X, a.Y + b.Y, a.Z + b.Z, a.r)
end
CF.__sub = function(a, b)
	expect(b, "Vector3", "CFrame -")
	return cf(a.X - b.X, a.Y - b.Y, a.Z - b.Z, a.r)
end
CF.__eq = function(a, b)
	if a.X ~= b.X or a.Y ~= b.Y or a.Z ~= b.Z then
		return false
	end
	for i = 1, 9 do
		if a.r[i] ~= b.r[i] then
			return false
		end
	end
	return true
end
function cm.Inverse(s)
	local r = transpose(s.r)
	local x, y, z = rotate(r, s.X, s.Y, s.Z)
	return cf(-x, -y, -z, r)
end
function cm.ToWorldSpace(s, o)
	return s * o
end
function cm.ToObjectSpace(s, o)
	return s:Inverse() * o
end
function cm.PointToWorldSpace(s, p)
	return s * p
end
function cm.PointToObjectSpace(s, p)
	return v3(rotate(transpose(s.r), p.X - s.X, p.Y - s.Y, p.Z - s.Z))
end
function cm.VectorToWorldSpace(s, p)
	return v3(rotate(s.r, p.X, p.Y, p.Z))
end
function cm.VectorToObjectSpace(s, p)
	return v3(rotate(transpose(s.r), p.X, p.Y, p.Z))
end
function cm.ToEulerAnglesYXZ(s)
	local r = s.r
	return math.asin(clamp(-r[6], -1, 1)), math.atan2(r[3], r[9]), math.atan2(r[4], r[5])
end
cm.ToOrientation = cm.ToEulerAnglesYXZ
local function eulerXYZ(x, y, z)
	return euler(axisAngle(RX, num(x, 0)), axisAngle(RY, num(y, 0)), axisAngle(RZ, num(z, 0)))
end
local function eulerYXZ(x, y, z)
	return euler(axisAngle(RY, num(y, 0)), axisAngle(RX, num(x, 0)), axisAngle(RZ, num(z, 0)))
end
local CFrame = {
	identity = cf(0, 0, 0),
	new = function(x, y, z, ...)
		if x == nil then
			return cf(0, 0, 0)
		elseif getmetatable(x) == V3 then
			if y ~= nil then
				expect(y, "Vector3", "CFrame.new(position, lookAt)")
				return cf(x.X, x.Y, x.Z, lookRotation(y - x))
			end
			return cf(x.X, x.Y, x.Z)
		end
		assert(x and y and z, "CFrame.new: wrong number of arguments")
		local n = select("#", ...)
		assert(n == 0 or n == 9, "mock: CFrame.new supports 0, 1, 2, 3 or 12 arguments")
		return cf(num(x), num(y), num(z), if n == 9 then { ... } else nil)
	end,
	lookAt = function(at, target, up)
		expect(at, "Vector3", "CFrame.lookAt")
		expect(target, "Vector3", "CFrame.lookAt")
		return cf(at.X, at.Y, at.Z, lookRotation(target - at, up))
	end,
	Angles = eulerXYZ, fromEulerAnglesXYZ = eulerXYZ, fromEulerAnglesYXZ = eulerYXZ, fromOrientation = eulerYXZ,
	fromAxisAngle = function(axis, angle)
		return cf(0, 0, 0, axisAngle(axis, angle))
	end,
	fromMatrix = function(p, x, y, z)
		z = z or x:Cross(y).Unit
		return cf(p.X, p.Y, p.Z, { x.X, y.X, z.X, x.Y, y.Y, z.Y, x.Z, y.Z, z.Z })
	end,
}

-- Enum: any name is accepted, because the mock does not carry the full list. ----------------------
local enumItemMt = valueType("EnumItem", {}, {}, function(s)
	return `Enum.{rawget(s, "enumName")}.{rawget(s, "Name")}`
end)
local Enum = setmetatable({}, {
	__index = function(self, enumName)
		local e = setmetatable({}, {
			[TYPE] = "Enum",
			__index = function(e, itemName)
				local item = setmetatable({ Name = itemName, enumName = enumName }, enumItemMt)
				rawset(e, itemName, item)
				return item
			end,
		})
		rawset(self, enumName, e)
		return e
	end,
})

return {
	TYPE = TYPE, typeof = rtypeof, type = rtype, expect = expect, valueType = valueType, record = record, eulerYXZ = eulerYXZ,
	globals = {
		Vector3 = Vector3, CFrame = CFrame, Color3 = Color3, Enum = Enum,
		Vector2 = { new = vector2, zero = vector2(0, 0), one = vector2(1, 1) },
		UDim = { new = udim },
		UDim2 = {
			new = udim2,
			fromScale = function(x, y)
				return udim2(x, 0, y, 0)
			end,
			fromOffset = function(x, y)
				return udim2(0, x, 0, y)
			end,
		},
		NumberRange = { new = function(a, b)
			return numberRange(num(a), num(b, a))
		end },
		NumberSequenceKeypoint = { new = numberKey }, ColorSequenceKeypoint = { new = colorKey },
		NumberSequence = { new = sequence("NumberSequence", numberKey, "number") },
		ColorSequence = { new = sequence("ColorSequence", colorKey, "Color3") },
	},
}
