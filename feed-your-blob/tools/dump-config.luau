-- Prints one config module as JSON for the Blender scripts. Usage: lune run tools/dump-config FoodConfig
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")
local name = process.args[1]
local source = fs.readFile(`src/shared/Config/{name}.luau`)
stdio.write(serde.encode("json", luau.load(source, { debugName = name })()))
