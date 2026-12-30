--!strict
-- Tells Roblox's dashboard how the game is doing, so its owner can see where new players get stuck.
-- Only numbers and names of things in the game, never anything about a person. Whatever goes wrong
-- in here, the game does not notice.
local AnalyticsService = game:GetService("AnalyticsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actors = require(script.Parent.Actors)
local BlobService = require(script.Parent.BlobService)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GiantService = require(script.Parent.GiantService)
local PlayerData = require(script.Parent.Parent.Data)
local ShopService = require(script.Parent.ShopService)
local UpgradeService = require(script.Parent.UpgradeService)

local Analytics = {}

local Settings = GameConfig.Analytics
local Service: any = AnalyticsService

-- Room for messages, refilled every minute.
local minute, left = -1, 0

local function send(method: string, player: Player, ...: any)
	local now = math.floor(os.clock() / 60)
	if now ~= minute then
		minute, left = now, Settings.PerMinute
	end
	if left <= 0 then
		return
	end
	left -= 1
	local args = table.pack(...)
	pcall(function()
		Service[method](Service, player, table.unpack(args, 1, args.n))
	end)
end

-- One step of the way from joining to being a regular.
function Analytics.step(player: Player, index: number, name: string)
	send("LogOnboardingFunnelStepEvent", player, index, name)
end

local function count(player: Player, event: string, value: number, detail: string?)
	local fields = if detail then { [Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = detail } else nil
	send("LogCustomEvent", player, event, value, fields)
end

local function coins(player: Player, flow: Enum.AnalyticsEconomyFlowType, amount: number, kind: Enum.AnalyticsEconomyTransactionType, what: string)
	local data = PlayerData.get(player)
	if data and amount >= 1 then
		send("LogEconomyEvent", player, flow, "Coins", math.floor(amount), math.floor(data.Coins), kind.Name, what)
	end
end

local Flow, Kind = Enum.AnalyticsEconomyFlowType, Enum.AnalyticsEconomyTransactionType

local function reportEarned(player: Player)
	local earned = BlobService.earned[player] or 0
	BlobService.earned[player] = 0
	coins(player, Flow.Source, earned, Kind.Gameplay, "Blob")
end

local shopAt: { [Actors.Actor]: number } = setmetatable({}, { __mode = "k" }) :: any
function Analytics.openedShop(actor: Actors.Actor)
	local now = os.clock()
	if not shopAt[actor] or now - shopAt[actor] >= Settings.ShopGapSeconds then
		shopAt[actor] = now
		count(actor.Player, "ShopOpened", 1)
	end
end

function Analytics.start()
	BlobService.sizedUp:connect(function(actor: Actors.Actor, _, size: number)
		count(actor.Player, "SizeUp", size, `Size {size}`)
	end)
	BlobService.brokeOut:connect(function(actor: Actors.Actor, form: string, trophies: number)
		count(actor.Player, "BrokeOut", trophies, form)
	end)
	GiantService.woke:connect(function(by: string?)
		-- It happens to everyone at once, so it is only counted once.
		for player in Actors.all() do
			count(player, "GiantWoke", 1, if by then "Robux" else "Noise")
			break
		end
	end)
	UpgradeService.bought:connect(function(actor: Actors.Actor, upgrade: string, level: number, cost: number)
		coins(actor.Player, Flow.Sink, cost, Kind.Shop, `{upgrade} {level}`)
	end)
	ShopService.sold:connect(function(actor: Actors.Actor, item: any)
		count(actor.Player, "Sold", item.Price, item.Id)
		coins(actor.Player, Flow.Source, item.Coins or 0, Kind.IAP, item.Id)
	end)
	PlayerData.onReady(function(player)
		local actor = Actors.get(player)
		if actor and actor.Away then
			coins(player, Flow.Source, actor.Away.Coins, Kind.TimedReward, "Away")
		end
	end)
	PlayerData.onLeaving(reportEarned)
	task.spawn(function()
		while true do
			task.wait(Settings.CoinsEverySeconds)
			for player in Actors.all() do
				reportEarned(player)
			end
		end
	end)
end

return Analytics
