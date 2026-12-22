--!nonstrict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Characters = require(Shared:WaitForChild("Characters"))
local Config = require(Shared:WaitForChild("Config"))

local client = script.Parent
local function load(name)
	return require(client:WaitForChild(name))
end

-- Siblings use script.Parent.X directly, so make sure they have all replicated first.
for _, name in {
	"Settings", "Sounds", "Theme", "Store", "Viewport", "Effects", "Idle", "Belt", "Prompts", "Window",
	"InventoryPanel", "IndexPanel", "RebirthPanel", "SettingsPanel", "Toasts", "Hud", "Tutorial",
} do
	client:WaitForChild(name)
end

local Store = load("Store")
local Effects = load("Effects")
local Toasts = load("Toasts")
local Hud = load("Hud")

local folder = ReplicatedStorage:WaitForChild("Remotes")
local remotes = {}
for _, name in { "State", "Notify", "Event", "Fx", "Slap", "Sell", "Rebirth", "Collect" } do
	remotes[name] = folder:WaitForChild(name)
end

local windows = {
	inventory = load("InventoryPanel").create(remotes.Sell),
	index = load("IndexPanel").create(),
	rebirth = load("RebirthPanel").create(remotes.Rebirth),
	settings = load("SettingsPanel").create(),
}
local hud = Hud.create(remotes, windows)
load("Tutorial").start(hud.stack)

-- Celebrate new index entries. Several at once means a save just loaded, not a purchase.
Store.onChange(function(new, old, first)
	if first then
		return
	end
	local fresh = {}
	for id in new.index do
		if not old.index[id] then
			table.insert(fresh, id)
		end
	end
	if #fresh == 0 or #fresh > 2 then
		return
	end
	for _, id in fresh do
		local info = Characters.ById[id]
		if info and Config.Rarities[info.rarity].order >= Config.Rarities.Epic.order then
			local mutation = "Normal"
			for _, item in new.inventory do
				if item.id == id then
					mutation = item.mutation
				end
			end
			Effects.reveal(id, mutation)
		elseif info then
			Toasts.show("New in your index: " .. info.name .. "!", "good")
		end
	end
end)

-- Connected last: RemoteEvents queue until their first listener, so nothing sent earlier is lost.
remotes.Notify.OnClientEvent:Connect(Toasts.show)
remotes.Fx.OnClientEvent:Connect(Effects.fx)
remotes.Event.OnClientEvent:Connect(hud.setEvent)
remotes.State.OnClientEvent:Connect(Store.set)

-- Late joiners read the running event from Workspace.
local function readEvent()
	hud.setEvent(workspace:GetAttribute("EventId"), workspace:GetAttribute("EventEndsAt"))
end
workspace:GetAttributeChangedSignal("EventId"):Connect(readEvent)
workspace:GetAttributeChangedSignal("EventEndsAt"):Connect(readEvent)
readEvent()

-- Death drops you back at base; a full-screen panel would only be in the way.
Players.LocalPlayer.CharacterAdded:Connect(load("Window").closeAll)

task.spawn(function()
	load("Belt").start(workspace:WaitForChild("Map"):WaitForChild("Conveyor"))
end)
local brainrots = workspace:WaitForChild("Brainrots")
load("Prompts").start(brainrots)
load("Idle").start(brainrots)
