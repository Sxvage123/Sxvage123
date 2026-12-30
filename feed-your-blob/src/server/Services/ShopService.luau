--!strict
-- Everything sold for Robux, with two rules: one payment never gives something twice, and nobody
-- ever pays for nothing.
--
--   * Passes belong to the Roblox account. Roblox is asked at every visit; nothing is stored here,
--     except that the starter pack's coins were given.
--   * Products are written into the save as "owed", together with their receipt. Only then does
--     Roblox hear "granted". They are used right away, or wait in line until they are worth it.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actors = require(script.Parent.Actors)
local AwayService = require(script.Parent.AwayService)
local Broadcast = require(script.Parent.Broadcast)
local GiantService = require(script.Parent.GiantService)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local PenService = require(script.Parent.PenService)
local PlayerData = require(script.Parent.Parent.Data)
local Shop = require(ReplicatedStorage.Shared.Logic.Shop)
local ShopConfig = require(ReplicatedStorage.Shared.Config.ShopConfig)
local Signal = require(ReplicatedStorage.Shared.Signal)

local ShopService = {}

ShopService.sold = Signal.new() -- (actor, item)

local CHECK_EVERY = 0.5

type Waiting = { Actor: Actors.Actor, Item: Shop.Item, After: number }
-- Lullabies and wake-ups that are paid for and not used yet, oldest first. The save has the real
-- count, so this list may be lost with the server.
local waiting: { Waiting } = {}
local lullabyUntil, wakeReadyAt = 0, 0

-- Passes ------------------------------------------------------------------------------------------

-- The coins of the starter pack, once in a lifetime. They sit in the same save as the note that they
-- were given, so one cannot exist without the other.
local function giveStarterPack(actor: Actors.Actor)
	local data = PlayerData.get(actor.Player)
	local pack = Shop.item("StarterPack")
	if not data or not pack or not actor.Owned.StarterPack or data.Given.StarterPack then
		return
	end
	-- In practice mode they would be gone after this visit. The next one gives them.
	if not PlayerData.isSaving(actor.Player) then
		return
	end
	data.Given.StarterPack = 1
	data.Coins += pack.Coins or 0
	if data.Wear.Hat == "" then
		data.Wear.Hat = "PartyHat"
	end
	Broadcast.me(actor.Player)
	Broadcast.pen(actor)
	task.spawn(PlayerData.save, actor.Player)
end

local function own(actor: Actors.Actor, item: Shop.Item)
	actor.Owned[item.Id] = true
	giveStarterPack(actor)
	Broadcast.me(actor.Player)
	Broadcast.pen(actor)
end

local function findOut(actor: Actors.Actor, item: Shop.Item)
	local tries = 0
	while Actors.get(actor.Player) == actor and actor.Owned[item.Id] == nil do
		local ok, owns = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(actor.Player.UserId, item.RobloxId)
		end)
		if not ok then
			tries += 1
			local pauses = ShopConfig.OwnedRetrySeconds
			task.wait(pauses[math.min(tries, #pauses)])
		elseif actor.Owned[item.Id] == nil then
			if owns then
				own(actor, item)
				if item.Id == "DoubleCoins" then
					AwayService.double(actor)
				end
			else
				actor.Owned[item.Id] = false
				Broadcast.me(actor.Player)
			end
		end
	end
end

-- Roblox closed its window for a pass. Its own memory of who owns what lags behind, so this message
-- is the only quick way to know. A cheater can fake it, but only for themselves and this one visit.
local function passWindowClosed(player: Player, robloxId: number, bought: boolean)
	local actor, item = Actors.get(player), Shop.find("Pass", robloxId)
	if not actor or not item or not bought or actor.Owned[item.Id] then
		return
	end
	own(actor, item)
	-- Put a new hat on right away.
	for id, look in ShopConfig.Looks do
		if look.Item == item.Id then
			ShopService.wear(actor, id, true)
		end
	end
	Broadcast.bought(player, item.Id, false)
	ShopService.sold:fire(actor, item)
end

-- Products ----------------------------------------------------------------------------------------

local function isAnyoneInside(): boolean
	for _, actor in Actors.all() do
		local here = Actors.position(actor)
		if here and LayoutConfig.isInside(here) then
			return true
		end
	end
	return false
end

-- Why this would be wasted right now, or nil when it is worth its price.
local function whyNotNow(item: Shop.Item): string?
	local now = os.clock()
	if item.Id == "Lullaby" then
		return if now < lullabyUntil then "Lullaby" else nil
	elseif GiantService.phase() == "Awake" then
		return "Awake"
	elseif now < wakeReadyAt then
		return "Cooldown"
	elseif not GiantService.canWake() then
		return "Lullaby"
	elseif not isAnyoneInside() then
		-- He would look around, see nobody, and go straight back to sleep.
		return "NobodyIn"
	end
	return nil
end

local function use(actor: Actors.Actor, item: Shop.Item)
	local name = actor.Player.DisplayName
	if item.Id == "Lullaby" then
		local seconds = item.Seconds or 60
		lullabyUntil = os.clock() + seconds
		GiantService.lullaby(seconds, name)
	else
		local pause = item.CooldownSeconds or 300
		wakeReadyAt = os.clock() + pause
		GiantService.wake(name)
		Broadcast.wakeReady(workspace:GetServerTimeNow() + pause)
	end
end

-- Uses the first thing in line that makes sense now. One at a time: it changes what comes after it.
local function useNext()
	for _, entry in table.clone(waiting) do
		local data = PlayerData.get(entry.Actor.Player)
		local owed = data and Actors.get(entry.Actor.Player) == entry.Actor and data.Owed[entry.Item.Id] or 0
		if not data or owed < 1 then
			-- They left. It is in their save, and comes back with them.
			table.remove(waiting, table.find(waiting, entry))
		elseif os.clock() >= entry.After and not whyNotNow(entry.Item) then
			table.remove(waiting, table.find(waiting, entry))
			data.Owed[entry.Item.Id] = if owed > 1 then owed - 1 else nil
			use(entry.Actor, entry.Item)
			Broadcast.me(entry.Actor.Player)
			task.spawn(PlayerData.save, entry.Actor.Player)
			return
		end
	end
end

-- Roblox calls this for every payment, again and again, until it hears "granted": right after
-- buying, and when the player joins.
function ShopService.processReceipt(receipt: { [string]: any }): Enum.ProductPurchaseDecision
	local Decision = Enum.ProductPurchaseDecision
	local item = Shop.find("Product", receipt.ProductId)
	if not item then
		warn(`[Shop] Someone paid for product {receipt.ProductId}, which is not in ShopConfig. Add it there!`)
		return Decision.NotProcessedYet
	end
	for _ = 1, ShopConfig.ReceiptTries do
		local player = Players:GetPlayerByUserId(receipt.PlayerId)
		local actor = player and Actors.get(player)
		if not player or not actor then
			break
		end
		if PlayerData.get(player) and not PlayerData.isSaving(player) then
			-- Practice mode cannot store it. Roblox asks again at their next visit.
			break
		end
		local stored = PlayerData.grantPurchase(player, tostring(receipt.PurchaseId), function(data)
			data.Owed[item.Id] = (data.Owed[item.Id] or 0) + 1
			local entry: Waiting = { Actor = actor, Item = item, After = 0 }
			table.insert(waiting, entry)
			task.defer(function()
				useNext()
				Broadcast.me(player)
				Broadcast.bought(player, item.Id, table.find(waiting, entry) ~= nil)
				ShopService.sold:fire(actor, item)
			end)
		end)
		if stored then
			return Decision.PurchaseGranted
		end
		-- Still loading, or Roblox's save service has a hiccup.
		task.wait(ShopConfig.ReceiptRetrySeconds)
	end
	return Decision.NotProcessedYet
end

-- Requests ----------------------------------------------------------------------------------------

-- Opens Roblox's own window, where the player decides. Returns why not, or nil when it opened.
function ShopService.ask(actor: Actors.Actor, id: any): string?
	local item = Shop.item(id)
	if not item or not Shop.isForSale(item) or not PlayerData.get(actor.Player) then
		return "Invalid"
	elseif not PlayerData.isSaving(actor.Player) then
		return "NotSaving"
	elseif item.Kind == "Pass" then
		if actor.Owned[item.Id] then
			return "Owned"
		end
		MarketplaceService:PromptGamePassPurchase(actor.Player, item.RobloxId)
		return nil
	end
	local reason = whyNotNow(item)
	if not reason then
		MarketplaceService:PromptProductPurchase(actor.Player, item.RobloxId)
	end
	return reason
end

-- Puts something on their blob, or takes it off.
function ShopService.wear(actor: Actors.Actor, id: any, on: any)
	local look, data = Shop.look(id), PlayerData.get(actor.Player)
	if not look or not data or not actor.Owned[look.Item] then
		return
	end
	if on == true then
		data.Wear[look.Slot] = id
	elseif data.Wear[look.Slot] == id then
		data.Wear[look.Slot] = ""
	end
	Broadcast.me(actor.Player)
	Broadcast.pen(actor)
end

function ShopService.start()
	PenService.joined:connect(function(actor: Actors.Actor)
		for _, item in ShopConfig.Items do
			if item.Kind == "Pass" and Shop.isForSale(item) then
				task.spawn(findOut, actor, item)
			end
		end
	end)
	PlayerData.onReady(function(player, data)
		local actor = Actors.get(player)
		if not actor then
			return
		end
		giveStarterPack(actor)
		for id, count in data.Owed do
			local item = Shop.item(id)
			for _ = 1, if item then count else 0 do
				local after = os.clock() + ShopConfig.OwedWaitSeconds
				table.insert(waiting, { Actor = actor, Item = item :: Shop.Item, After = after })
			end
		end
	end)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(passWindowClosed)
	MarketplaceService.ProcessReceipt = ShopService.processReceipt
	task.spawn(function()
		while true do
			task.wait(CHECK_EVERY)
			useNext()
		end
	end)
end

return ShopService
