--!strict
-- Cleanup: keeps track of connections, instances and tasks so they can all be
-- removed together. Also provides a small typed signal.

local SharedTypes = require(script.Parent.Parent.Types.SharedTypes)

type Connection = SharedTypes.Connection
type Signal<T...> = SharedTypes.Signal<T...>
type CleanupBag = SharedTypes.CleanupBag

local Cleanup = {}

-- Runs a cleanup task without letting one failure stop the remaining ones.
local function runTask(cleanupTask: () -> ())
	local success, message = pcall(function(): unknown
		cleanupTask()
		return nil
	end)
	if not success then
		warn("[HuntersHorizon] A cleanup task failed: " .. tostring(message))
	end
end

function Cleanup.CreateBag(): CleanupBag
	local tasks: { () -> () } = {}

	local function addTask(cleanupTask: () -> ())
		table.insert(tasks, cleanupTask)
	end

	local bag: CleanupBag = {
		AddTask = addTask,

		AddConnection = function(connection: RBXScriptConnection)
			addTask(function()
				connection:Disconnect()
			end)
		end,

		AddSignalConnection = function(connection: Connection)
			addTask(connection.Disconnect)
		end,

		AddInstance = function(instance: Instance)
			addTask(function()
				instance:Destroy()
			end)
		end,

		-- Newest items are cleaned first. The bag can be reused afterwards.
		Clean = function()
			local pending = tasks
			tasks = {}
			for index = #pending, 1, -1 do
				runTask(pending[index])
			end
		end,
	}
	return bag
end

function Cleanup.CreateSignal<T...>(): Signal<T...>
	type Listener = { Callback: (T...) -> (), Active: boolean }
	local listeners: { Listener } = {}

	local signal: Signal<T...> = {
		Connect = function(callback: (T...) -> ()): Connection
			local listener: Listener = { Callback = callback, Active = true }
			-- A new list is created so that a running Fire is not disturbed.
			local updated = table.clone(listeners)
			table.insert(updated, listener)
			listeners = updated

			local connection: Connection = {
				Disconnect = function()
					if not listener.Active then
						return
					end
					listener.Active = false
					local remaining: { Listener } = {}
					for _, other in listeners do
						if other ~= listener then
							table.insert(remaining, other)
						end
					end
					listeners = remaining
				end,
				IsConnected = function(): boolean
					return listener.Active
				end,
			}
			return connection
		end,

		Fire = function(...: T...)
			for _, listener in listeners do
				if listener.Active then
					listener.Callback(...)
				end
			end
		end,

		DisconnectAll = function()
			for _, listener in listeners do
				listener.Active = false
			end
			listeners = {}
		end,
	}
	return signal
end

return table.freeze(Cleanup)
