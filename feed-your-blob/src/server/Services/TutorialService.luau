--!strict
-- How far a new player got, from joining to the first food from the countertop. The save has one
-- number, and it only ever goes up. Screens use it to decide whether to show the way.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actors = require(script.Parent.Actors)
local Analytics = require(script.Parent.Analytics)
local BlobService = require(script.Parent.BlobService)
local Broadcast = require(script.Parent.Broadcast)
local CarryService = require(script.Parent.CarryService)
local Economy = require(ReplicatedStorage.Shared.Logic.Economy)
local FoodConfig = require(ReplicatedStorage.Shared.Config.FoodConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local PlayerData = require(script.Parent.Parent.Data)
local UpgradeService = require(script.Parent.UpgradeService)

local TutorialService = {}

local Rules = GameConfig.Tutorial
local indexOf: { [string]: number } = {}
for index, name in Rules.Steps do
	indexOf[name] = index
end

-- Reaching a step also counts for the ones before it. Some people skip the upgrade for a while, and
-- that must not make it look as if they left.
local function reach(actor: Actors.Actor, name: string)
	local data = PlayerData.get(actor.Player)
	local index = indexOf[name]
	if not data or data.Tutorial >= index then
		return
	end
	-- A practice blob forgets everything, so it would be counted again next time.
	if PlayerData.isSaving(actor.Player) then
		for step = data.Tutorial + 1, index do
			Analytics.step(actor.Player, step, Rules.Steps[step])
		end
	end
	data.Tutorial = index
	Broadcast.me(actor.Player)
end

function TutorialService.start()
	PlayerData.onReady(function(player, data)
		local actor = Actors.get(player)
		if not actor then
			return
		end
		if data.Tutorial == 0 and (data.Trophies > 0 or data.Blob.Growth > 0) then
			-- They played before there was a guide. They know their way around.
			data.Tutorial = #Rules.Steps
		end
		reach(actor, "Joined")
	end)
	CarryService.grabbed:connect(function(actor: Actors.Actor, food: number)
		reach(actor, if FoodConfig.List[food].Room == Rules.NextRoom then "CounterFood" else "FirstFood")
	end)
	BlobService.sizedUp:connect(function(actor: Actors.Actor, _, size: number)
		reach(actor, if Economy.isRoomUnlocked(Rules.NextRoom, size) then "CounterOpen" else "FirstBite")
	end)
	UpgradeService.bought:connect(function(actor: Actors.Actor)
		reach(actor, "FirstUpgrade")
	end)
end

return TutorialService
