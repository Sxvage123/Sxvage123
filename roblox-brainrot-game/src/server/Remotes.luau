--!strict
-- Creates ReplicatedStorage.Remotes on first require. Main requires this before anything else.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = Instance.new("Folder")
folder.Name = "Remotes"

local function event(name: string): RemoteEvent
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = folder
	return remote
end

local Remotes = {
	State = event("State"),
	Notify = event("Notify"),
	Event = event("Event"),
	Fx = event("Fx"),
	Slap = event("Slap"),
	Sell = event("Sell"),
	Rebirth = event("Rebirth"),
	Collect = event("Collect"),
}

-- Parent last so clients never observe a half-filled folder.
folder.Parent = ReplicatedStorage

function Remotes.notify(player: Player, text: string, kind: string)
	Remotes.Notify:FireClient(player, text, kind)
end

function Remotes.notifyAll(text: string, kind: string)
	Remotes.Notify:FireAllClients(text, kind)
end

function Remotes.fx(name: string, position: Vector3, data: any?)
	Remotes.Fx:FireAllClients(name, position, data)
end

return Remotes
