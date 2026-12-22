--!strict
local Remotes = require(script.Parent.Remotes) -- first: clients wait for this folder

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local MapBuilder = require(script.Parent.MapBuilder) :: any
local State = require(script.Parent.State)
local Items = require(script.Parent.Items)
local Conveyor = require(script.Parent.Conveyor)
local Stealing = require(script.Parent.Stealing)
local Bases = require(script.Parent.Bases)
local Combat = require(script.Parent.Combat)
local Economy = require(script.Parent.Economy)
local Events = require(script.Parent.Events)
local Sessions = require(script.Parent.Sessions)

local map = MapBuilder.build()
Bases.init(map)
Conveyor.init(map)
Stealing.init()
Economy.init()

Remotes.Slap.OnServerEvent:Connect(function(player)
	Combat.slap(player)
end)
Remotes.Sell.OnServerEvent:Connect(function(player, slot: any)
	Economy.sellSlot(player, slot)
end)
Remotes.Rebirth.OnServerEvent:Connect(function(player)
	Economy.rebirth(player)
end)
Remotes.Collect.OnServerEvent:Connect(function(player)
	local session = State.getReady(player)
	if not session or not State.allow(session, "collect", 0.5) then
		return
	end
	if State.nearOwnBase(session) then
		Bases.collect(session)
	else
		Remotes.notify(player, "Go back to your base to collect.", "bad")
	end
end)

Players.PlayerRemoving:Connect(Sessions.leave)
Players.PlayerAdded:Connect(Sessions.join)
for _, player in Players:GetPlayers() do
	task.spawn(Sessions.join, player)
end
game:BindToClose(Sessions.shutdown)

-- Each system runs on its own connection so an error in one cannot stall the others.
local function every(interval: number, fn: (number) -> ())
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= interval then
			local passed = elapsed
			elapsed = 0
			fn(passed)
		end
	end)
end

RunService.Heartbeat:Connect(Conveyor.step)
RunService.Heartbeat:Connect(Items.step)
every(0.1, Stealing.step)
every(0.1, Bases.step)
every(0.1, State.flushDirty)
every(Config.IncomeTick, Bases.incomeTick)
every(1, Sessions.autosave)
Events.start()
