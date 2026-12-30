--!strict
-- RBXScriptSignal stand-in. Handlers run in the context (server or client) that connected them.
local Signal = {}
Signal.__index = Signal

function Signal.new(scheduler: any, name: string?)
	return setmetatable({ scheduler = scheduler, name = name or "Signal", handlers = {}, isSignal = true }, Signal)
end

local function connect(self: any, fn: any, once: boolean, parallel: boolean?)
	if type(fn) ~= "function" then
		error(`Attempt to connect failed: {self.name} was passed a {type(fn)}`, 3)
	end
	local connection = { Connected = true, isConnection = true }
	local entry = { fn = fn, context = self.scheduler.current, connection = connection, once = once, dead = false }
	function connection.Disconnect()
		if not connection.Connected then
			return
		end
		connection.Connected = false
		entry.dead = true
		local index = table.find(self.handlers, entry)
		if index then
			table.remove(self.handlers, index)
		end
	end
	table.insert(self.handlers, entry)
	return connection
end

function Signal.Connect(self: any, fn: any)
	return connect(self, fn, false)
end

function Signal.Once(self: any, fn: any)
	return connect(self, fn, true)
end

function Signal.Wait(self: any)
	local thread, context = coroutine.running(), self.scheduler.current
	connect(self, function(...)
		self.scheduler:resume(thread, context, ...)
	end, true)
	return coroutine.yield()
end

-- `only` limits delivery to one context, which is how a remote reaches a single client.
function Signal.fireTo(self: any, only: any?, ...: any)
	for _, entry in table.clone(self.handlers) do
		if entry.context and entry.context.gone then
			entry.connection.Disconnect()
			continue
		end
		if entry.dead or (only and entry.context ~= only) then
			continue
		end
		if entry.once then
			entry.connection.Disconnect()
		end
		self.scheduler:resume(coroutine.create(entry.fn), entry.context, ...)
	end
end

function Signal.fire(self: any, ...: any)
	self:fireTo(nil, ...)
end

return Signal
