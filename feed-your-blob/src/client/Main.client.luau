--!strict
-- Starts everything on a player's screen. Views and buttons listen first, then we say hello.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

-- Scripts can start before the rest of the game has arrived.
if not game:IsLoaded() then
	game.Loaded:Wait()
end

local FoodConfig = require(ReplicatedStorage.Shared.Config.FoodConfig)
local Models = require(ReplicatedStorage.Shared.Models)

local Client = script.Parent
local Actions = require(Client.Actions)
local Bites = require(Client.Views.Bites)
local BlobView = require(Client.Views.BlobView)
local BreakOutView = require(Client.Views.BreakOutView)
local CarryView = require(Client.Views.CarryView)
local Dust = require(Client.Views.Dust)
local FoodView = require(Client.Views.FoodView)
local GiantView = require(Client.Views.GiantView)
local GuideView = require(Client.Views.GuideView)
local HideoutView = require(Client.Views.HideoutView)
local KitchenView = require(Client.Views.KitchenView)
local Light = require(Client.Views.Light)
local PenView = require(Client.Views.PenView)
local PotView = require(Client.Views.PotView)
local Feel = require(Client.Feel)
local Guide = require(Client.Guide)
local Hud = require(Client.Hud)
local Input = require(Client.Input)
local Interaction = require(Client.Interaction)
local State = require(Client.State)

Light.start()
KitchenView.start()
PenView.start()
HideoutView.start()
PotView.start()
Actions.start()
FoodView.start()
CarryView.start()
BlobView.start()
Bites.start()
Dust.start()
BreakOutView.start()
GiantView.start()
Feel.start()
Hud.start()
Interaction.start()
Guide.start()
GuideView.start()
Input.start()
State.start()

-- There are no tools in this game, so the backpack bar would only be in the way.
task.spawn(function()
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)
end)

-- Get the models ready in the order they are likely to be seen.
task.spawn(function()
	local names = { "Blob", "Warning", "Dust" }
	for _, food in FoodConfig.List do
		table.insert(names, `Food_{food.Id}`)
	end
	-- For the big moment, which must not stutter.
	table.insert(names, "Plank")
	Models.preload(names)
end)

print("Feed Your Blob: client ready")
