--!strict
-- Timed server-wide events.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local Remotes = require(script.Parent.Remotes)
local State = require(script.Parent.State)

local Events = {}

local endsAt = 0

local function publish(event: any)
	State.event = event
	local id = if event then event.id else nil
	workspace:SetAttribute("EventId", id)
	workspace:SetAttribute("EventEndsAt", endsAt)
	Remotes.Event:FireAllClients(id, endsAt)
end

-- Tells a new player about an event already in progress.
function Events.sendTo(player: Player)
	if State.event then
		Remotes.Event:FireClient(player, State.event.id, endsAt)
	end
end

function Events.start()
	task.spawn(function()
		local rng = Random.new()
		local last: any = nil
		while true do
			task.wait(Config.EventInterval)
			local event
			repeat
				event = Config.Events[rng:NextInteger(1, #Config.Events)]
			until event ~= last or #Config.Events == 1
			last = event
			endsAt = workspace:GetServerTimeNow() + Config.EventDuration
			publish(event)
			Remotes.notifyAll(event.title .. " has started!", "epic")
			task.wait(Config.EventDuration)
			endsAt = 0
			publish(nil)
		end
	end)
end

return Events
