--!strict
-- A tiny event for talking between modules on the same machine.
local Signal = {}
Signal.__index = Signal

export type Signal = typeof(setmetatable({} :: { listeners: { (...any) -> () } }, Signal))

function Signal.new(): Signal
	return setmetatable({ listeners = {} }, Signal)
end

function Signal.connect(self: Signal, listener: (...any) -> ())
	table.insert(self.listeners, listener)
end

-- One broken listener never stops the others.
function Signal.fire(self: Signal, ...: any)
	for _, listener in self.listeners do
		task.spawn(listener, ...)
	end
end

return Signal
