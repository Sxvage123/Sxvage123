--!nocheck
-- Entry point: runs every scenario in its own world and returns the number of failures.
-- host = { files = {[path] = source}, harness = {[name] = source}, compile(source, name, env), print, filter, seed, fuzz }
return function(host)
	local function load(name)
		return host.compile(host.harness[name], "=" .. name, setmetatable({}, { __index = _G }))()
	end
	local T = load("types")
	local Mock = load("mock")(T)
	local D = load("driver")(host, T, Mock)
	local worlds
	local boot = D.boot
	D.boot = function(options)
		local W = boot(options)
		table.insert(worlds, W)
		return W
	end
	local failed, passed = 0, 0
	for _, scenario in load("scenarios")(host, T, Mock, D) do
		local name, run = scenario[1], scenario[2]
		if string.find(name, host.filter, 1, true) then
			worlds = {}
			local ok, err = xpcall(run, function(e)
				return `{tostring(e)}\n{debug.traceback()}`
			end)
			for _, W in worlds do
				if #W.errors > 0 then
					err = `{if ok then "" else tostring(err) .. "\n"}uncaught server error ({#W.errors} in total): {W.errors[1]}`
					ok = false
				end
				for _, warning in W.warnings do
					-- Saves complain when a scenario breaks the DataStore on purpose. Nothing else may.
					local expected = W.expectSaveTrouble and string.find(warning, "[PlayerData]", 1, true)
					if ok and not expected then
						ok, err = false, `unexpected warning: {warning}`
					end
				end
			end
			if ok then
				passed += 1
				host.print(`ok    {name}`)
			else
				failed += 1
				host.print(`FAIL  {name}\n      {string.gsub(tostring(err), "\n", "\n      ")}`)
			end
		end
	end
	host.print(`{passed} passed, {failed} failed (seed {host.seed})`)
	return failed + (if passed + failed == 0 then 1 else 0)
end
