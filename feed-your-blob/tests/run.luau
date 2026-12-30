--!nonstrict
-- Runs every tests/specs/*.spec.luau file. Usage: lune run tests/run [file filter]
-- ONLY="words" runs just the tests with those words in their name.
local fs = require("@lune/fs")
local process = require("@lune/process")

local filter = process.args[1]
local passed, failed = 0, {}
local started = os.clock()

local expect = {}
local function show(value: any): string
	return if type(value) == "string" then `"{value}"` else tostring(value)
end
function expect.equal(got: any, want: any, note: string?)
	if got ~= want then
		error(`{note or "values differ"}: expected {show(want)}, got {show(got)}`, 2)
	end
end
-- Two tables with the same things in them.
function expect.same(got: any, want: any, note: string?)
	local function same(a: any, b: any): boolean
		if type(a) ~= "table" or type(b) ~= "table" then
			return a == b
		end
		for key, value in a do
			if not same(value, b[key]) then
				return false
			end
		end
		for key in b do
			if a[key] == nil then
				return false
			end
		end
		return true
	end
	if not same(got, want) then
		local serde = require("@lune/serde")
		error(`{note or "tables differ"}: expected {serde.encode("json", want)}, got {serde.encode("json", got)}`, 2)
	end
end

function expect.near(got: number, want: number, tolerance: number?, note: string?)
	if math.abs(got - want) > (tolerance or 1e-6) then
		error(`{note or "numbers differ"}: expected {want} (+/-{tolerance or 1e-6}), got {got}`, 2)
	end
end
function expect.truthy(value: any, note: string?)
	if not value then
		error(note or `expected something truthy, got {show(value)}`, 2)
	end
end
function expect.falsy(value: any, note: string?)
	if value then
		error(note or `expected something falsy, got {show(value)}`, 2)
	end
end
function expect.throws(fn: () -> (), pattern: string)
	local ok, err = pcall(fn)
	if ok then
		error(`expected an error containing "{pattern}", but nothing failed`, 2)
	end
	if not string.find(tostring(err), pattern, 1, true) then
		error(`expected an error containing "{pattern}", got: {err}`, 2)
	end
end

local files = fs.readDir("tests/specs")
table.sort(files)
for _, file in files do
	if not file:match("%.spec%.luau$") or (filter and not file:find(filter, 1, true)) then
		continue
	end
	local fileStart = os.clock()
	local count = 0
	local function test(name: string, fn: () -> ())
		local only = process.env.ONLY
		if only and not name:find(only, 1, true) then
			return
		end
		local testStart = os.clock()
		local ok, err = xpcall(fn, function(problem)
			return `{problem}\n{debug.traceback()}`
		end)
		count += 1
		if os.clock() - testStart > 2 then
			print(string.format("      slow: %.1fs %s", os.clock() - testStart, name))
		end
		if ok then
			passed += 1
		else
			table.insert(failed, `{file}: {name}\n    {err}`)
			if process.env.FAIL_FAST then
				print(`FAILED {name}: {err}`)
				process.exit(1)
			end
		end
	end
	local ok, err = pcall(function()
		(require :: any)(`./specs/{file:gsub("%.luau$", "")}`)(test, expect)
	end)
	if not ok then
		table.insert(failed, `{file} could not run: {err}`)
	end
	print(string.format("  %-34s %3d tests  %5.2fs", file, count, os.clock() - fileStart))
end

for _, message in failed do
	print(`\nFAILED {message}`)
end
print(string.format("\n%d passed, %d failed (%.1fs)", passed, #failed, os.clock() - started))
if #failed > 0 or passed == 0 then
	process.exit(1)
end
