--!strict
-- A virtual clock. Nothing here waits for real time, so hours of game time run in seconds.
-- Every thread belongs to a "context" (the server, or one client), like separate machines.
local Scheduler = {}
Scheduler.__index = Scheduler

-- `gone` means that this player left: their device stops running the game.
export type Context = { name: string, player: any?, isServer: boolean, modules: { [any]: any }, gone: boolean? }

function Scheduler.new()
	return setmetatable({
		now = 0,
		seq = 0,
		queue = {} :: { any },
		deferred = {} :: { any },
		contexts = setmetatable({}, { __mode = "k" }) :: { [thread]: Context },
		cancelled = setmetatable({}, { __mode = "k" }) :: { [thread]: boolean },
		current = nil :: Context?,
		errors = {} :: { string },
		steps = {} :: { (number) -> () },
	}, Scheduler)
end

function Scheduler.resume(self: any, thread: thread, context: Context, ...: any)
	if context.gone or self.cancelled[thread] or coroutine.status(thread) ~= "suspended" then
		return
	end
	local previous = self.current
	self.current = context
	self.contexts[thread] = context
	local ok, err = coroutine.resume(thread, ...)
	self.current = previous
	if not ok then
		table.insert(self.errors, `[{context.name}] {tostring(err)}\n{debug.traceback(thread)}`)
	end
end

function Scheduler.push(self: any, at: number, run: () -> (), thread: thread?)
	self.seq += 1
	local entry = { at = at, seq = self.seq, run = run, thread = thread }
	-- Binary insert keeps the queue ordered by time, then by creation order.
	local queue = self.queue
	local low, high = 1, #queue + 1
	while low < high do
		local mid = (low + high) // 2
		if queue[mid].at <= at then
			low = mid + 1
		else
			high = mid
		end
	end
	table.insert(queue, low, entry)
	return entry
end

function Scheduler.flushDeferred(self: any)
	local guard = 0
	while #self.deferred > 0 do
		guard += 1
		if guard > 10000 then
			error("deferred threads never settle (infinite task.defer loop?)")
		end
		local batch = self.deferred
		self.deferred = {}
		for _, run in batch do
			run()
		end
	end
end

function Scheduler.runDue(self: any)
	self:flushDeferred()
	while self.queue[1] and self.queue[1].at <= self.now + 1e-9 do
		local entry = table.remove(self.queue, 1)
		entry.run()
		self:flushDeferred()
	end
end

-- Advance the clock in frames, the way the engine does.
function Scheduler.advance(self: any, seconds: number, frame: number?)
	local dt = frame or 1 / 30
	local target = self.now + seconds
	self:runDue()
	while self.now < target - 1e-9 do
		local delta = math.min(dt, target - self.now)
		self.now += delta
		for _, step in self.steps do
			step(delta)
		end
		self:runDue()
	end
end

function Scheduler.taskLibrary(self: any)
	local function toThread(fn: any): thread
		return if type(fn) == "thread" then fn else coroutine.create(fn)
	end
	local lib = {}
	function lib.spawn(fn: any, ...: any)
		local thread = toThread(fn)
		self:resume(thread, self.current, ...)
		return thread
	end
	function lib.defer(fn: any, ...: any)
		local thread, context, args = toThread(fn), self.current, table.pack(...)
		table.insert(self.deferred, function()
			self:resume(thread, context, table.unpack(args, 1, args.n))
		end)
		return thread
	end
	function lib.delay(seconds: number?, fn: any, ...: any)
		local thread, context, args = toThread(fn), self.current, table.pack(...)
		self:push(self.now + math.max(seconds or 0, 0), function()
			self:resume(thread, context, table.unpack(args, 1, args.n))
		end, thread)
		return thread
	end
	function lib.wait(seconds: number?)
		local thread, context, started = coroutine.running(), self.current, self.now
		-- Even wait(0) yields until the next frame, like Roblox.
		self:push(self.now + math.max(seconds or 0, 1e-6), function()
			self:resume(thread, context, self.now - started)
		end, thread)
		return coroutine.yield()
	end
	function lib.cancel(thread: thread)
		self.cancelled[thread] = true
		for index = #self.queue, 1, -1 do
			if self.queue[index].thread == thread then
				table.remove(self.queue, index)
			end
		end
		if coroutine.status(thread) == "suspended" then
			coroutine.close(thread)
		end
	end
	return lib
end

return Scheduler
