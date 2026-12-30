--!strict
-- The only door from players' devices into the server. Anything can come through it, so every
-- request is rate limited here and checked again by the service that handles it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actors = require(script.Parent.Actors)
local Analytics = require(script.Parent.Analytics)
local BlobService = require(script.Parent.BlobService)
local Broadcast = require(script.Parent.Broadcast)
local CarryService = require(script.Parent.CarryService)
local FoodService = require(script.Parent.FoodService)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ShopService = require(script.Parent.ShopService)
local UpgradeService = require(script.Parent.UpgradeService)

local RequestService = {}

local greeted: { [Actors.Actor]: number } = setmetatable({}, { __mode = "k" }) :: any
local HELLO_SECONDS = 5

local function listen(name: string, handler: (Actors.Actor, any, any) -> ())
	Remotes.get(name).OnServerEvent:Connect(function(player: Player, first: any, second: any)
		local actor = Actors.get(player)
		if actor and Actors.allowRequest(actor) then
			handler(actor, first, second)
		end
	end)
end

function RequestService.start()
	listen("Hello", function(actor)
		local now = os.clock()
		if greeted[actor] and now - greeted[actor] < HELLO_SECONDS then
			return
		end
		greeted[actor] = now
		Broadcast.everything(actor.Player, FoodService.snapshot())
	end)
	listen("SetMode", CarryService.setMode)
	listen("Drop", CarryService.drop)
	listen("Grab", function(actor, spot)
		local reason = CarryService.grab(actor, spot)
		if reason then
			-- Only echo the spot back if it was a real one.
			Broadcast.refused(actor.Player, "Grab", reason, if reason ~= "Invalid" then spot else nil)
		end
	end)
	listen("Feed", function(actor)
		local reason = BlobService.feed(actor)
		if reason then
			Broadcast.refused(actor.Player, "Feed", reason)
		end
	end)
	listen("Buy", function(actor, upgrade, level)
		local reason = UpgradeService.buy(actor, upgrade, level)
		if reason then
			Broadcast.refused(actor.Player, "Buy", reason)
		end
	end)
	listen("Purchase", function(actor, item)
		local reason = ShopService.ask(actor, item)
		if reason then
			Broadcast.refused(actor.Player, "Purchase", reason)
		end
	end)
	listen("OpenedShop", Analytics.openedShop)
	listen("Wear", ShopService.wear)
	listen("BreakOut", function(actor)
		local reason = BlobService.breakOut(actor)
		if reason then
			Broadcast.refused(actor.Player, "BreakOut", reason)
		end
	end)
end

return RequestService
