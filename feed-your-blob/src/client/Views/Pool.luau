--!strict
-- Hands out models and takes them back, so the same few are used again instead of being rebuilt.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Models = require(ReplicatedStorage.Shared.Models)
local Rig = require(ReplicatedStorage.Shared.Models.Rig)

local Pool = {}

local KEEP_PER_MODEL = 10
local spare: { [string]: { Rig.Rig } } = {}

-- The first model of a kind may take a moment. `use` is skipped if `stillWanted` says no by then.
function Pool.borrow(name: string, stillWanted: () -> boolean, use: (Rig.Rig) -> ())
	local list = spare[name]
	local ready = list and table.remove(list)
	if ready then
		use(ready)
		return
	end
	task.spawn(function()
		local rig = Models.build(name)
		if stillWanted() then
			use(rig)
		else
			Pool.giveBack(name, rig)
		end
	end)
end

function Pool.giveBack(name: string, rig: Rig.Rig)
	local list = spare[name]
	if not list then
		list = {}
		spare[name] = list
	end
	rig.Model.Parent = nil
	if #list < KEEP_PER_MODEL then
		table.insert(list, rig)
	else
		rig:destroy()
	end
end

-- Everything we draw lives in one folder that only exists on this device.
local folder: Folder?
function Pool.folder(): Folder
	if not folder then
		local made = Instance.new("Folder")
		made.Name = "Visuals"
		made.Parent = workspace
		folder = made
	end
	return folder :: Folder
end

return Pool
