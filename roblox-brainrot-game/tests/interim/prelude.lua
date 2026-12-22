-- Gives Lua 5.4 the Luau library functions and number behaviour that the harness and the game rely on.
local rawtostring, rawformat, rawconcat = tostring, string.format, table.concat

function tostring(v)
	if math.type(v) == "float" then
		if v ~= v then
			return "nan"
		elseif v == math.huge then
			return "inf"
		elseif v == -math.huge then
			return "-inf"
		elseif v == math.floor(v) and math.abs(v) < 1e15 then
			return rawformat("%d", v)
		end
		for digits = 15, 17 do
			local text = rawformat("%." .. digits .. "g", v)
			if tonumber(text) == v then
				return text
			end
		end
	end
	return rawtostring(v)
end

local function piece(v)
	return type(v) == "number" and tostring(v) or v
end

function __cat(...)
	local n, parts = select("#", ...), { ... }
	for i = 1, n do
		parts[i] = tostring(parts[i])
	end
	return rawconcat(parts)
end

function __if(c, a, b, ...)
	if c then
		return (a(...))
	end
	return (b(...))
end

-- Array part first and in order, then the rest, as Luau does.
function __iter(t, state, control)
	if type(t) ~= "table" then
		return t, state, control
	end
	local i, key, done = 0, nil, false
	return function()
		if not done then
			i = i + 1
			local v = rawget(t, i)
			if v ~= nil then
				return i, v
			end
			done = true
		end
		while true do
			local v
			key, v = next(t, key)
			if key == nil then
				return nil
			elseif not (math.type(key) and key >= 1 and key < i and key == math.floor(key)) then
				return key, v
			end
		end
	end
end
pairs = __iter

string.format = function(fmt, ...)
	local args = table.pack(...)
	for i = 1, args.n do
		args[i] = piece(args[i])
	end
	return rawformat(fmt, table.unpack(args, 1, args.n))
end
table.concat = function(t, sep, i, j)
	local out = {}
	for k = i or 1, j or #t do
		out[#out + 1] = piece(t[k])
	end
	return rawconcat(out, sep)
end
function table.find(t, x, from)
	for i = from or 1, #t do
		if t[i] == x then
			return i
		end
	end
end
function table.clone(t)
	local out = {}
	for k, v in next, t do
		out[k] = v
	end
	return setmetatable(out, getmetatable(t))
end
function table.clear(t)
	for k in next, t do
		t[k] = nil
	end
end
function math.clamp(x, lo, hi)
	assert(lo <= hi, "max must be greater than or equal to min")
	return math.max(lo, math.min(hi, x))
end
function math.round(x)
	return x < 0 and math.ceil(x - 0.5) or math.floor(x + 0.5)
end
function math.sign(x)
	return x > 0 and 1 or x < 0 and -1 or 0
end
math.atan2 = function(y, x)
	return math.atan(y, x)
end
typeof = type
