--!strict
-- The Robux shop: one page with boosts, one with hats and skins for the blob. No timers that hurry
-- anyone, no surprise boxes, and it only ever opens when the player asks for it.
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actions = require(script.Parent.Parent.Parent.Actions)
local BlobPose = require(script.Parent.Parent.Parent.Views.BlobPose)
local Picture = require(script.Parent.Parent.Picture)
local Shop = require(ReplicatedStorage.Shared.Logic.Shop)
local ShopConfig = require(ReplicatedStorage.Shared.Config.ShopConfig)
local State = require(script.Parent.Parent.Parent.State)
local Ui = require(script.Parent.Parent.Ui)

local ShopWindow = {}

local WIDTH, HEIGHT, GAP = 720, 344, 10
local TOP, TALL, WIDEST = 56, 233, 168
-- Roblox's own symbol for Robux, in every Roblox font.
local ROBUX = utf8.char(0xE002)

type Page = "Boosts" | "Styles"
type Card = { Frame: any, Button: Ui.Button, Update: (State.Me) -> (), Tick: (State.Me) -> (), IsShown: () -> boolean }

-- What Roblox says it costs here and now. Prices can differ between countries.
local prices: { [string]: number } = {}
local function findPrice(item: Shop.Item)
	if prices[item.Id] or not Shop.isForSale(item) then
		return
	end
	prices[item.Id] = item.Price
	task.spawn(function()
		local kind = if item.Kind == "Pass" then Enum.InfoType.GamePass else Enum.InfoType.Product
		local ok, info = pcall(function()
			return (MarketplaceService :: any):GetProductInfoAsync(item.RobloxId, kind)
		end)
		if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
			prices[item.Id] = info.PriceInRobux
		end
	end)
end

local function clock(seconds: number): string
	return string.format("%d:%02d", math.floor(seconds / 60), math.floor(seconds % 60))
end

-- Why a product cannot be bought right now, in a word, or nil when it can.
local function whyNotNow(item: Shop.Item): string?
	local giant, now = State.giant, workspace:GetServerTimeNow()
	local asleepFor = if giant.Phase == "Asleep" and giant.Ends then giant.Ends - now else 0
	if item.Id == "Lullaby" then
		return if giant.By and asleepFor > 0 then "Zzz..." else nil
	elseif giant.Phase == "Awake" then
		return "Awake!"
	elseif State.wakeReadyAt > now then
		return clock(State.wakeReadyAt - now)
	end
	return if asleepFor > 0 then "Zzz..." else nil
end

-- What each boost looks like.
local DRAW: { [string]: (Instance) -> () } = {
	StarterPack = function(parent)
		local hat = Picture.partyHat()
		hat.Size = UDim2.fromScale(0.62, 1)
		hat.Parent = parent
		Ui.coin(44, { Position = UDim2.fromScale(0.72, 0.62), Parent = parent })
	end,
	MoreSlots = function(parent)
		for index = 1, 2 do
			Ui.frame({
				Name = "Box",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, (index - 1.5) * 48, 0.5, 0),
				Size = UDim2.fromOffset(40, 40),
				BackgroundColor3 = Ui.color("Coin"),
				Parent = parent,
			}, { Ui.round(10), Ui.outline(3), Ui.text({ Name = "Plus", TextSize = 32, Text = "+" }) })
		end
	end,
	DoubleCoins = function(parent)
		Ui.coin(56, { Position = UDim2.new(0.5, -14, 0.5, -4), Parent = parent })
		Ui.coin(56, { Position = UDim2.new(0.5, 14, 0.5, 4), Parent = parent })
	end,
	Lullaby = function(parent)
		Picture.giant("Asleep").Parent = parent
	end,
	WakeGiant = function(parent)
		Picture.giant("Awake").Parent = parent
	end,
}

local function buildCard(parent: Instance, name: string, title: string, words: { string }, press: () -> ()): (any, any, Ui.Button)
	local picture = Ui.frame({
		Name = "Picture",
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.new(1, -16, 0, if #words > 0 then 88 else 128),
		BackgroundColor3 = Ui.color("Empty"),
	}, { Ui.round(14) })
	local card = Ui.frame({
		Name = name,
		BackgroundColor3 = Ui.color("Card"),
		Visible = false,
		Parent = parent,
	}, {
		Ui.round(18),
		Ui.outline(3),
		picture,
		Ui.text({
			Name = "Title",
			Position = UDim2.fromOffset(0, if #words > 0 then 100 else 142),
			Size = UDim2.new(1, 0, 0, 24),
			TextColor3 = Ui.color("Ink"),
			TextSize = 18.5,
			Text = title,
			Edge = 0,
		}),
	})
	for index, line in words do
		Ui.text({
			Name = "Line",
			Position = UDim2.fromOffset(0, 104 + index * 19),
			Size = UDim2.new(1, 0, 0, 18),
			TextColor3 = Ui.color("Quiet"),
			TextSize = 15,
			Text = line,
			Edge = 0,
			Parent = card,
		})
	end
	local button = Ui.button({
		Name = `Get{name}`,
		Position = UDim2.fromOffset(8, TALL - 60),
		Size = UDim2.new(1, -16, 0, 52),
		TextSize = 23,
		Parent = card,
	}, press)
	return card, picture, button
end

local function showPrice(button: Ui.Button, item: Shop.Item)
	button.show(if Actions.isAsking(item.Id) then "..." else `{ROBUX} {prices[item.Id] or item.Price}`, "Feed")
end

local function boostCard(parent: Instance, id: string): Card
	local item = Shop.item(id) :: Shop.Item
	local card, picture, button = buildCard(parent, id, item.Title, item.Words, function()
		local me = State.me
		if me and not me.Owned[id] then
			Actions.purchase(id)
		end
	end)
	DRAW[id](picture)
	local kept = Ui.frame({
		Name = "Kept",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -4, 0, 4),
		Size = UDim2.fromOffset(34, 26),
		BackgroundColor3 = Ui.color("Danger"),
		Visible = false,
		Parent = picture,
	}, { Ui.round(), Ui.text({ Name = "Count", TextSize = 18, Text = "" }) })
	local function tick(me: State.Me)
		local why = if item.Kind == "Product" then whyNotNow(item) else nil
		if me.Owned[id] then
			button.show("YOURS!", "Sprint")
		elseif why then
			button.show(why, "CantBuy")
		else
			showPrice(button, item)
		end
	end
	return {
		Frame = card,
		Button = button,
		Tick = tick,
		Update = function(me)
			-- Paid for, and used as soon as it is worth it.
			local owed = me.Owed[id] or 0
			kept.Visible = owed > 0
			kept.Count.Text = `x{owed}`
			tick(me)
		end,
		IsShown = function()
			return Shop.isForSale(item)
		end,
	}
end

local function styleCard(parent: Instance, id: string): Card
	local look = Shop.look(id) :: Shop.Look
	local item = Shop.item(look.Item) :: Shop.Item
	local function isWorn(me: State.Me): boolean
		return me.Wear[look.Slot] == id
	end
	local card, picture, button = buildCard(parent, id, look.Title, {}, function()
		local me = State.me
		if me and me.Owned[look.Item] then
			Actions.wear(id, not isWorn(me))
		elseif me then
			Actions.purchase(look.Item)
		end
	end)
	local frame: ViewportFrame?
	local form: string?
	local function tick(me: State.Me)
		if look.Rainbow and frame then
			Picture.tint(frame, BlobPose.rainbow(os.clock()))
		end
		if not me.Owned[look.Item] then
			showPrice(button, item)
		elseif isWorn(me) then
			button.show("Take off", "Off")
		else
			button.show("Wear", "Sprint")
		end
	end
	return {
		Frame = card,
		Button = button,
		Tick = tick,
		Update = function(me)
			if form ~= me.Form then
				-- On your own kind of blob.
				form = me.Form
				if frame then
					frame:Destroy()
				end
				local made = Picture.blob(me.Form, id)
				made.Parent = picture
				frame = made
			end
			picture.BackgroundColor3 = Ui.color(if me.Owned[look.Item] and isWorn(me) then "Trophy" else "Empty")
			tick(me)
		end,
		IsShown = function()
			-- The party hat comes with the starter pack, so it only shows up for people who have that.
			local me = State.me
			return Shop.isForSale(item) and (item.Id == id or (me ~= nil and me.Owned[item.Id] == true))
		end,
	}
end

function ShopWindow.build(parent: Instance)
	local pages: { [Page]: { Card } } = { Boosts = {}, Styles = {} }
	for index, id in ShopConfig.Boosts do
		pages.Boosts[index] = boostCard(parent, id)
	end
	for index, id in ShopConfig.Styles do
		pages.Styles[index] = styleCard(parent, id)
	end
	for _, item in ShopConfig.Items do
		findPrice(item)
	end

	local content = { Width = WIDTH, Height = HEIGHT }
	local page: Page = "Boosts"
	local tabs: { [Page]: Ui.Button } = {}

	local function shown(which: Page): { Card }
		local list = {}
		for _, card in pages[which] do
			if card.IsShown() then
				table.insert(list, card)
			end
		end
		return list
	end

	function content.title(): string
		return "Shop"
	end

	function content.tick()
		local me = State.me
		if me then
			for _, card in shown(page) do
				card.Tick(me)
			end
		end
	end

	function content.update()
		local me = State.me
		if not me then
			return
		end
		local both = #shown("Boosts") > 0 and #shown("Styles") > 0
		if #shown(page) == 0 then
			page = if page == "Boosts" then "Styles" else "Boosts"
		end
		for which, tab in tabs do
			tab.Button.Visible = both
			tab.show(tab.Label.Text, if which == page then "Header" else "Off")
		end
		for which, cards in pages do
			for _, card in cards do
				card.Frame.Visible = which == page and card.IsShown()
			end
		end
		local list = shown(page)
		local wide = math.min(WIDEST, (WIDTH - GAP * (#list + 1)) / math.max(1, #list))
		local left = (WIDTH - #list * wide - (#list - 1) * GAP) / 2
		for index, card in list do
			card.Frame.Position = UDim2.fromOffset(left + (index - 1) * (wide + GAP), TOP)
			card.Frame.Size = UDim2.fromOffset(wide, TALL)
			card.Update(me)
		end
	end

	function content.focus(): GuiObject?
		local first = shown(page)[1]
		return first and first.Button.Button
	end

	for index, tab in { { Page = "Boosts" :: Page, Words = "Boosts" }, { Page = "Styles" :: Page, Words = "Blob style" } } do
		tabs[tab.Page] = Ui.button({
			Name = `Tab{tab.Page}`,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, (index - 1.5) * 190, 0, 0),
			Size = UDim2.fromOffset(180, 50),
			Text = tab.Words,
			TextSize = 23,
			Parent = parent,
		}, function()
			page = tab.Page
			content.update()
		end)
	end

	return content
end

return ShopWindow
