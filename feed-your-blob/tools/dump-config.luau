-- Prints one config module as JSON for the Python scripts. Positions and colors become lists of 3 numbers,
-- and CFrames lists of 12.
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
	elseif typeof(value) == "CFrame" then
		return { value:GetComponents() }
	elseif typeof(value) == "Color3" then
		return { value.R * 255, value.G * 255, value.B * 255 }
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
local environment = { Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Color3 = roblox.Color3, Enum = roblox.Enum }
local module = luau.load(source, { debugName = name, environment = environment, injectGlobals = true })()
stdio.write(serde.encode("json", plain(module)))
