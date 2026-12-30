--!strict
-- The full list of messages between server and clients. The server creates them; clients wait.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES = {
	-- client asks
	"SetMode",
	"Grab",
	"Drop",
	"Feed",
	-- server tells
	"State",
	"Effect",
}

local Remotes = {}
local folder: Folder
if RunService:IsServer() then
	folder = Instance.new("Folder")
	folder.Name = "Remotes"
	for _, name in NAMES do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end
	folder.Parent = ReplicatedStorage
else
	folder = ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

function Remotes.get(name: string): RemoteEvent
	assert(table.find(NAMES, name), `Unknown remote "{name}"`)
	return folder:WaitForChild(name) :: RemoteEvent
end

return Remotes
