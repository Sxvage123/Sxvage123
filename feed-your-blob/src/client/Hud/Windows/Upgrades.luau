--!strict
-- Three big cards: what an upgrade does now, what it does next, and what that costs.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actions = require(script.Parent.Parent.Parent.Actions)
local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local Economy = require(ReplicatedStorage.Shared.Logic.Economy)
local Format = require(ReplicatedStorage.Shared.Logic.Format)
local Picture = require(script.Parent.Parent.Picture)
local State = require(script.Parent.Parent.Parent.State)
local Ui = require(script.Parent.Parent.Ui)

local Upgrades = {}

local WIDTH, HEIGHT, CARD, GAP = 720, 344, 224, 12

-- For the hand that shows new players where to press.
Upgrades.slotsButton = nil :: GuiObject?

type Card = { Update: (State.Me) -> (), Tick: () -> (), Buy: Ui.Button, Frame: any }

-- What a level gives, in as few letters as possible.
local function worth(upgrade: string, level: number, me: State.Me): string
	if upgrade == "CarrySlots" then
		-- Counts slots from everywhere, also ones that did not come from this upgrade.
		return tostring(me.Slots + level - me.Upgrades.CarrySlots)
	elseif upgrade == "SoftShoes" then
		return `{math.round(Economy.shoesCut(level) * 100)}%`
	end
	return `{Economy.offlineHours(level)}h`
end

-- The slots you have, and the one you would get.
local function slotsPicture(parent: Instance): (State.Me) -> ()
	local boxes = {}
	for index = 1, 9 do
		local plus = Ui.text({ Name = "Plus", TextSize = 30, Edge = 2, Text = "+", Visible = false })
		boxes[index] = {
			Frame = Ui.frame({
				Name = "Box",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(38, 38),
				Parent = parent,
			}, { Ui.round(10), Ui.outline(3), plus }),
			Plus = plus,
		}
	end
	return function(me)
		local isMax = Economy.upgradeCost("CarrySlots", me.Upgrades.CarrySlots) == nil
		local count = math.min(#boxes, me.Slots + if isMax then 0 else 1)
		local perRow = if count > 4 then math.ceil(count / 2) else count
		local rows = math.ceil(count / perRow)
		for index, box in boxes do
			box.Frame.Visible = index <= count
			local isNew = index > me.Slots
			box.Plus.Visible = isNew
			box.Frame.BackgroundColor3 = Ui.color(if isNew then "Coin" else "Sprint")
			local row = math.floor((index - 1) / perRow)
			local inRow = math.min(count - row * perRow, perRow)
			local column = (index - 1) % perRow - (inRow - 1) / 2
			box.Frame.Position = UDim2.new(0.5, column * 47, 0.5, (row - (rows - 1) / 2) * 47)
		end
	end
end

local function buildCard(parent: Instance, index: number, info: any): Card
	local id: string = info.Id
	local levels = Economy.maxLevel(id)
	local bounce = Ui.make("UIScale", {})
	local picture = Ui.frame({
		Name = "Picture",
		Position = UDim2.fromOffset(12, 38),
		Size = UDim2.new(1, -24, 0, 104),
		BackgroundColor3 = Ui.color("Empty"),
	}, { Ui.round(14) })
	local change = Ui.text({
		Name = "Change",
		Position = UDim2.fromOffset(0, 145),
		Size = UDim2.new(1, 0, 0, 30),
		TextColor3 = Ui.color("Ink"),
		TextSize = 28,
		Edge = 0,
		Text = "",
	})
	local card = Ui.frame({
		Name = id,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, GAP + (index - 1) * (CARD + GAP) + CARD / 2, 0, 144),
		Size = UDim2.fromOffset(CARD, 280),
		BackgroundColor3 = Ui.color("Card"),
		Parent = parent,
	}, {
		Ui.round(18),
		Ui.outline(3),
		Ui.text({
			Name = "Title",
			Position = UDim2.fromOffset(0, 8),
			Size = UDim2.new(1, 0, 0, 26),
			TextColor3 = Ui.color("Ink"),
			TextSize = 24,
			Text = info.Title,
			Edge = 0,
		}),
		picture,
		change,
		Ui.text({
			Name = "What",
			Position = UDim2.fromOffset(0, 173),
			Size = UDim2.new(1, 0, 0, 20),
			TextColor3 = Ui.color("Quiet"),
			TextSize = 17,
			Text = info.Words,
			Edge = 0,
		}),
		bounce,
	})
	local pips = {}
	for level = 1, levels do
		pips[level] = Ui.frame({
			Name = "Pip",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, (level - (levels + 1) / 2) * 26, 0, 205),
			Size = UDim2.fromOffset(20, 10),
			Parent = card,
		}, { Ui.round() })
	end
	local buy = Ui.button({
		Name = `Buy{id}`,
		Position = UDim2.fromOffset(12, 218),
		Size = UDim2.new(1, -24, 0, 52),
		TextSize = 26,
		Parent = card,
	}, function()
		Actions.buy(id)
	end)

	local coin = Ui.coin(30, { Position = UDim2.new(0, 28, 0.5, -3), Parent = buy.Button })

	local drawSlots = if id == "CarrySlots" then slotsPicture(picture) else nil
	if id == "SoftShoes" then
		Picture.slippers().Parent = picture
	end
	local pen: ViewportFrame?
	local penLevel: number?

	local function tick()
		local me = State.me
		if not me then
			return
		end
		local cost = Economy.upgradeCost(id, me.Upgrades[id])
		coin.Visible = cost ~= nil
		if not cost then
			buy.show("MAX", "Sprint")
		elseif Actions.isBuying(id) then
			buy.show("...", "CantBuy")
		else
			buy.show(Format.short(cost), if Actions.canBuy(id) then "Feed" else "CantBuy")
		end
	end

	local before: number?
	local function update(me: State.Me)
		local level = me.Upgrades[id]
		local isMax = level >= levels
		local now = worth(id, level, me)
		change.Text = if isMax then now else `{now} » {worth(id, level + 1, me)}`
		for index2, pip in pips do
			pip.BackgroundColor3 = Ui.color(if index2 <= level then "Feed" else "Empty")
		end
		if drawSlots then
			drawSlots(me)
		end
		if id == "BiggerPen" and penLevel ~= level then
			-- The fence you would get.
			penLevel = level
			if pen then
				pen:Destroy()
			end
			pen = Picture.pen(math.min(level + 1, levels))
			pen.Parent = picture
		end
		if before and level > before then
			-- A happy little jump.
			bounce.Scale = 1.08
			task.delay(0.12, function()
				bounce.Scale = 1
			end)
		end
		before = level
		tick()
	end
	return { Update = update, Tick = tick, Buy = buy, Frame = card }
end

function Upgrades.build(parent: Instance)
	local cards: { Card } = {}
	for index, info in ClientConfig.Upgrades do
		cards[index] = buildCard(parent, index, info)
		if info.Id == "CarrySlots" then
			Upgrades.slotsButton = cards[index].Buy.Button
		end
	end
	local content = { Width = WIDTH, Height = HEIGHT }

	function content.title(): string
		return "Upgrades"
	end

	function content.update()
		local me = State.me
		if me then
			for _, card in cards do
				card.Update(me)
			end
		end
	end

	function content.tick()
		for _, card in cards do
			card.Tick()
		end
	end

	function content.focus(): GuiObject?
		for index, info in ClientConfig.Upgrades do
			if Actions.canBuy(info.Id) then
				return cards[index].Buy.Button
			end
		end
		return cards[1].Buy.Button
	end

	return content
end

-- For the red dot: is anything affordable right now?
function Upgrades.anyAffordable(): boolean
	for _, info in ClientConfig.Upgrades do
		if Actions.canBuy(info.Id) then
			return true
		end
	end
	return false
end

return Upgrades
