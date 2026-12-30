-- Prints one config module as JSON for the Python scripts. Positions become lists of 3 numbers.
-- Usage: lune run tools/dump-config FoodConfig
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local function plain(value: any): any
	if typeof(value) == "Vector3" then
		return { value.X, value.Y, value.Z }
	elseif type(value) == "function" then
		return nil
	elseif type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = plain(item)
	end
	return copy
end

local name = process.args[1]
local source = fs.readFile(`src/shared/Config/{name}.luau`)
local environment = { Vector3 = roblox.Vector3 }
local module = luau.load(source, { debugName = name, environment = environment, injectGlobals = true })()
stdio.write(serde.encode("json", plain(module)))
