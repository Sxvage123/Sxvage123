-- Minimal re-creation of the Roblox data types used by the project.
-- Only for the offline tests. Never copied into Roblox Studio.
local Types = {}

local function typed(name, methods, index)
	local mt = { __typeName = name }
	mt.__index = function(self, key)
		local method = methods[key]
		if method ~= nil then
			return method
		end
		if index ~= nil then
			local value = index(self, key)
			if value ~= nil then
				return value
			end
		end
		error(string.format("%s is not a valid member of %s", tostring(key), name), 2)
	end
	return mt
end

------------------------------------------------------------------ Vector3
local V3 = {}
local v3methods = {}
local v3mt = typed("Vector3", v3methods, function(self, key)
	if key == "Magnitude" then
		return math.sqrt(self.X * self.X + self.Y * self.Y + self.Z * self.Z)
	elseif key == "Unit" then
		local m = math.sqrt(self.X * self.X + self.Y * self.Y + self.Z * self.Z)
		return V3.new(self.X / m, self.Y / m, self.Z / m)
	end
	return nil
end)
function V3.new(x, y, z)
	return table.freeze(setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, v3mt))
end
local function assertV3(value)
	if getmetatable(value) ~= v3mt then
		error("Vector3 expected, got " .. tostring(value), 3)
	end
end
v3mt.__add = function(a, b) assertV3(a) assertV3(b) return V3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
v3mt.__sub = function(a, b) assertV3(a) assertV3(b) return V3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
v3mt.__unm = function(a) return V3.new(-a.X, -a.Y, -a.Z) end
v3mt.__mul = function(a, b)
	if type(a) == "number" then return V3.new(a * b.X, a * b.Y, a * b.Z) end
	if type(b) == "number" then return V3.new(a.X * b, a.Y * b, a.Z * b) end
	assertV3(a) assertV3(b)
	return V3.new(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
v3mt.__div = function(a, b)
	if type(b) == "number" then return V3.new(a.X / b, a.Y / b, a.Z / b) end
	assertV3(b)
	return V3.new(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
end
v3mt.__eq = function(a, b) return a.X == b.X and a.Y == b.Y and a.Z == b.Z end
v3mt.__tostring = function(a) return string.format("(%.2f, %.2f, %.2f)", a.X, a.Y, a.Z) end
function v3methods.Dot(a, b) assertV3(b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end
function v3methods.Cross(a, b)
	assertV3(b)
	return V3.new(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X)
end
function v3methods.Lerp(a, b, t) return a + (b - a) * t end
function v3methods.Abs(a) return V3.new(math.abs(a.X), math.abs(a.Y), math.abs(a.Z)) end
function v3methods.Min(a, b) return V3.new(math.min(a.X, b.X), math.min(a.Y, b.Y), math.min(a.Z, b.Z)) end
function v3methods.Max(a, b) return V3.new(math.max(a.X, b.X), math.max(a.Y, b.Y), math.max(a.Z, b.Z)) end
V3.zero = V3.new(0, 0, 0)
V3.one = V3.new(1, 1, 1)
V3.xAxis = V3.new(1, 0, 0)
V3.yAxis = V3.new(0, 1, 0)
V3.zAxis = V3.new(0, 0, 1)
Types.Vector3 = V3

------------------------------------------------------------------ Vector2
local V2 = {}
local v2methods = {}
local v2mt = typed("Vector2", v2methods, function(self, key)
	if key == "Magnitude" then
		return math.sqrt(self.X * self.X + self.Y * self.Y)
	elseif key == "Unit" then
		local m = math.sqrt(self.X * self.X + self.Y * self.Y)
		return V2.new(self.X / m, self.Y / m)
	end
	return nil
end)
function V2.new(x, y) return table.freeze(setmetatable({ X = x or 0, Y = y or 0 }, v2mt)) end
v2mt.__add = function(a, b) return V2.new(a.X + b.X, a.Y + b.Y) end
v2mt.__sub = function(a, b) return V2.new(a.X - b.X, a.Y - b.Y) end
v2mt.__mul = function(a, b) if type(a) == "number" then a, b = b, a end return V2.new(a.X * b, a.Y * b) end
v2mt.__div = function(a, b) return V2.new(a.X / b, a.Y / b) end
v2mt.__eq = function(a, b) return a.X == b.X and a.Y == b.Y end
v2mt.__tostring = function(a) return string.format("(%.1f, %.1f)", a.X, a.Y) end
V2.zero = V2.new(0, 0)
V2.one = V2.new(1, 1)
Types.Vector2 = V2

------------------------------------------------------------------ CFrame
local CF = {}
local cfmethods = {}
local cfmt
local function make(p, x, y, z)
	return table.freeze(setmetatable({ Position = p, XVector = x, YVector = y, ZVector = z }, cfmt))
end
cfmt = typed("CFrame", cfmethods, function(self, key)
	if key == "LookVector" then return -self.ZVector
	elseif key == "RightVector" then return self.XVector
	elseif key == "UpVector" then return self.YVector
	elseif key == "Rotation" then return make(V3.zero, self.XVector, self.YVector, self.ZVector)
	elseif key == "X" or key == "Y" or key == "Z" then return self.Position[key]
	end
	return nil
end)
local function rotate(c, v) return c.XVector * v.X + c.YVector * v.Y + c.ZVector * v.Z end
local function unrotate(c, v) return V3.new(c.XVector:Dot(v), c.YVector:Dot(v), c.ZVector:Dot(v)) end
function CF.new(a, b, c)
	if a == nil then return CF.identity end
	if type(a) == "number" then a = V3.new(a, b, c) else assertV3(a) assert(b == nil, "deprecated CFrame.new(pos, lookAt)") end
	return make(a, V3.xAxis, V3.yAxis, V3.zAxis)
end
function CF.fromMatrix(p, x, y, z)
	return make(p, x, y, z or x:Cross(y).Unit)
end
function CF.lookAlong(p, direction, up)
	up = up or V3.yAxis
	local z = -direction.Unit
	local x = up:Cross(z)
	if x.Magnitude < 1e-6 then x = V3.xAxis else x = x.Unit end
	return make(p, x, z:Cross(x), z)
end
function CF.lookAt(from, to, up) return CF.lookAlong(from, to - from, up) end
function CF.Angles(rx, ry, rz)
	local function m(p, x, y, z) return make(p, x, y, z) end
	local cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
	local X = m(V3.zero, V3.xAxis, V3.new(0, cx, sx), V3.new(0, -sx, cx))
	local Y = m(V3.zero, V3.new(cy, 0, -sy), V3.yAxis, V3.new(sy, 0, cy))
	local Z = m(V3.zero, V3.new(cz, sz, 0), V3.new(-sz, cz, 0), V3.zAxis)
	return X * Y * Z
end
cfmt.__mul = function(a, b)
	if getmetatable(b) == v3mt then return a.Position + rotate(a, b) end
	assert(getmetatable(b) == cfmt, "CFrame expected")
	return make(a.Position + rotate(a, b.Position), rotate(a, b.XVector), rotate(a, b.YVector), rotate(a, b.ZVector))
end
cfmt.__add = function(a, b) assertV3(b) return make(a.Position + b, a.XVector, a.YVector, a.ZVector) end
cfmt.__sub = function(a, b) assertV3(b) return make(a.Position - b, a.XVector, a.YVector, a.ZVector) end
cfmt.__eq = function(a, b)
	return a.Position == b.Position and a.XVector == b.XVector and a.YVector == b.YVector and a.ZVector == b.ZVector
end
cfmt.__tostring = function(a) return "CFrame" .. tostring(a.Position) end
function cfmethods.Inverse(a)
	local x = V3.new(a.XVector.X, a.YVector.X, a.ZVector.X)
	local y = V3.new(a.XVector.Y, a.YVector.Y, a.ZVector.Y)
	local z = V3.new(a.XVector.Z, a.YVector.Z, a.ZVector.Z)
	return make(-unrotate(a, a.Position), x, y, z)
end
function cfmethods.ToObjectSpace(a, b) return a:Inverse() * b end
function cfmethods.ToWorldSpace(a, b) return a * b end
function cfmethods.PointToObjectSpace(a, p) return unrotate(a, p - a.Position) end
function cfmethods.PointToWorldSpace(a, p) return a * p end
function cfmethods.VectorToObjectSpace(a, v) return unrotate(a, v) end
function cfmethods.VectorToWorldSpace(a, v) return rotate(a, v) end
function cfmethods.Lerp(a, b, t)
	-- Normalized axis blending is accurate enough for tests.
	local z = a.ZVector:Lerp(b.ZVector, t)
	if z.Magnitude < 1e-6 then z = b.ZVector end
	local y = a.YVector:Lerp(b.YVector, t)
	z = z.Unit
	local x = y:Cross(z).Unit
	return make(a.Position:Lerp(b.Position, t), x, z:Cross(x), z)
end
CF.identity = make(V3.zero, V3.xAxis, V3.yAxis, V3.zAxis)
Types.CFrame = CF

------------------------------------------------------------------ simple records
local C3 = {}
local c3methods = {}
local c3mt = typed("Color3", c3methods)
function C3.new(r, g, b) return table.freeze(setmetatable({ R = r or 0, G = g or 0, B = b or 0 }, c3mt)) end
function C3.fromRGB(r, g, b) return C3.new(r / 255, g / 255, b / 255) end
function C3.fromHex(hex)
	hex = string.gsub(hex, "#", "")
	return C3.fromRGB(tonumber(string.sub(hex, 1, 2), 16), tonumber(string.sub(hex, 3, 4), 16), tonumber(string.sub(hex, 5, 6), 16))
end
function c3methods.ToHex(c)
	return string.format("%02x%02x%02x", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end
c3mt.__eq = function(a, b) return a.R == b.R and a.G == b.G and a.B == b.B end
c3mt.__tostring = function(a) return "#" .. a:ToHex() end
Types.Color3 = C3

local U = {}
local umt = typed("UDim", {})
function U.new(s, o) return table.freeze(setmetatable({ Scale = s or 0, Offset = o or 0 }, umt)) end
Types.UDim = U
local U2 = {}
local u2mt = typed("UDim2", {})
u2mt.__eq = function(a, b)
	return a.X.Scale == b.X.Scale and a.X.Offset == b.X.Offset and a.Y.Scale == b.Y.Scale and a.Y.Offset == b.Y.Offset
end
function U2.new(xs, xo, ys, yo) return table.freeze(setmetatable({ X = U.new(xs, xo), Y = U.new(ys, yo) }, u2mt)) end
function U2.fromScale(x, y) return U2.new(x, 0, y, 0) end
function U2.fromOffset(x, y) return U2.new(0, x, 0, y) end
Types.UDim2 = U2

local function record(name, build)
	local mt = typed(name, {})
	return {
		new = function(...)
			return table.freeze(setmetatable(build(...), mt))
		end,
	}
end
Types.NumberSequence = record("NumberSequence", function(a, b) return { First = a, Last = b or a } end)
Types.ColorSequence = record("ColorSequence", function(a, b)
	assert(getmetatable(a) == c3mt, "Color3 expected")
	return { First = a, Last = b or a }
end)
Types.NumberRange = record("NumberRange", function(a, b) return { Min = a, Max = b or a } end)

------------------------------------------------------------------ Enum
local enums = {}
local itemMt = typed("EnumItem", {})
itemMt.__tostring = function(self) return "Enum." .. self.EnumType .. "." .. self.Name end
local values = {
	ContextActionPriority = { Low = 1000, Medium = 2000, Default = 2000, High = 3000 },
	RenderPriority = { First = 0, Input = 100, Camera = 200, Character = 300, Last = 2000 },
}
-- `enumItems` is generated from the official API definitions, so a typing
-- mistake in an enum name is an error here as well.
function Types.createEnum(enumItems)
	return setmetatable({}, {
		__index = function(_, enumName)
			local enum = enums[enumName]
			if enum == nil then
				local items = enumItems[enumName] or error("Unknown enum " .. tostring(enumName), 2)
				local known = {}
				for _, item in items do known[item] = true end
				local cache = {}
				enum = setmetatable({}, {
					__index = function(_, itemName)
						if not known[itemName] then
							error("Unknown enum item " .. enumName .. "." .. tostring(itemName), 2)
						end
						if cache[itemName] == nil then
							local value = values[enumName] and values[enumName][itemName] or 0
							cache[itemName] = table.freeze(setmetatable({ Name = itemName, EnumType = enumName, Value = value }, itemMt))
						end
						return cache[itemName]
					end,
				})
				enums[enumName] = enum
			end
			return enum
		end,
	})
end

function Types.typeof(value)
	local mt = type(value) == "table" and getmetatable(value) or nil
	return type(mt) == "table" and mt.__typeName or type(value)
end

return Types
