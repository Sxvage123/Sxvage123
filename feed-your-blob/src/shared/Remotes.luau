--!strict
-- The full list of messages between server and clients. The server creates them; clients wait.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES = {
	-- client asks
	"Hello", -- () ready to listen; the server answers with the whole picture
	"SetMode", -- (mode)
	"Grab", -- (spot)
	"Drop", -- () drops the last food picked up
	"Feed", -- () feeds everything carried
	"Buy", -- (upgrade, level) the level it should become, so pressing twice never buys twice
	"BreakOut", -- () only a full-grown blob can
	-- server tells
	"Me", -- (state) only to its owner
	"Pen", -- (pen, state or nil) who has which pen, and their blob
	"Food", -- (spot, food) one spot changed; food 0 is empty
	"AllFood", -- (text) one byte per spot, sent once
	"Carry", -- (pen, foods) what someone carries
	"Fed", -- (pen, foods, growthBefore, growthAfter)
	"BrokeOut", -- (pen, form, growth) this blob just smashed its fence; the new one comes right after
	"Noise", -- (level) 0 to 100, when it changes
	"Giant", -- (state {Phase, Ends, By}) asleep, stirring or awake; Ends is server time
	"Slam", -- (circle, hitAt) a hand is coming; hitAt is server time
	"Caught", -- (pen, foods) someone was caught and lost these
	"Pot", -- (pot, way it fell or nil) nil means it stands again
	"Refused", -- (request, reason, spot) only to whoever asked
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
