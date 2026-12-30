--!strict
-- The collection: every kind of blob. Kinds that never broke out are dark shapes, with the food that
-- makes them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BlobConfig = require(ReplicatedStorage.Shared.Config.BlobConfig)
local FoodConfig = require(ReplicatedStorage.Shared.Config.FoodConfig)
local FoodIcon = require(script.Parent.Parent.FoodIcon)
local Picture = require(script.Parent.Parent.Picture)
local State = require(script.Parent.Parent.Parent.State)
local Ui = require(script.Parent.Parent.Ui)

local Book = {}

local WIDTH, HEIGHT, CARD, GAP = 720, 344, 132, 9.5

local function foodFor(form: string): number?
	for index, food in FoodConfig.List do
		if (food.Type or "Plain") == form then
			return index
		end
	end
	return nil
end

local function buildCard(parent: Instance, index: number, form: any): (State.Me) -> ()
	local shape = Picture.blob(form.Id)
	local background = Ui.frame({
		Name = "Back",
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.new(1, -16, 0, 122),
	}, { Ui.round(14), shape })
	local name = Ui.text({
		Name = "Name",
		Position = UDim2.fromOffset(0, 134),
		Size = UDim2.new(1, 0, 0, 24),
		TextColor3 = Ui.color("Ink"),
		TextSize = 21,
		Edge = 0,
		Text = "",
	})
	local coins = Ui.text({
		Name = "Coins",
		Position = UDim2.fromOffset(0, 158),
		Size = UDim2.new(1, 0, 0, 20),
		TextColor3 = Ui.color("Quiet"),
		TextSize = 17,
		Edge = 0,
		Text = `Coins x{form.IncomeMultiplier}`,
	})
	local words = Ui.text({
		Name = "Hint",
		Position = UDim2.fromOffset(0, 186),
		Size = UDim2.new(1, 0, 0, 20),
		TextColor3 = Ui.color("Ink"),
		TextSize = 16,
		Edge = 0,
		Text = "",
	})
	local count = Ui.text({
		Name = "Count",
		Position = UDim2.fromOffset(0, 208),
		Size = UDim2.new(1, 0, 0, 56),
		TextColor3 = Ui.color("Trophy"),
		TextSize = 32,
		Edge = 3,
		Text = "",
	})
	local food = foodFor(form.Id)
	local plate = Ui.frame({
		Name = "Food",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 208),
		Size = UDim2.fromOffset(60, 60),
		BackgroundColor3 = Ui.color("Empty"),
	}, { Ui.round(14) })
	if food then
		FoodIcon.new(food).Parent = plate
	end
	local edge = Ui.outline(3)
	local tag = Ui.frame({
		Name = "Now",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 122),
		Size = UDim2.fromOffset(92, 22),
		BackgroundColor3 = Ui.color("Grab"),
	}, { Ui.round(), Ui.outline(2.5), Ui.text({ TextSize = 15, Edge = 1.5, Text = "YOURS" }) })
	Ui.frame({
		Name = form.Id,
		Position = UDim2.fromOffset(GAP + (index - 1) * (CARD + GAP), 4),
		Size = UDim2.fromOffset(CARD, 280),
		BackgroundColor3 = Ui.color("Card"),
		Parent = parent,
	}, { Ui.round(18), edge, background, name, coins, words, plate, count, tag })

	return function(me)
		local won = me.Book[form.Id] or 0
		local found, mine = won > 0, me.Form == form.Id
		background.BackgroundColor3 = Ui.color(if found then "Trophy" else "Empty")
		-- A shape in the dark, unless it is found or standing in your own pen.
		shape.ImageColor3 = if found or mine then Color3.new(1, 1, 1) else Color3.fromRGB(26, 20, 40)
		name.Text = if found or mine then form.Id else "???"
		tag.Visible = mine
		edge.Color = Ui.color(if mine then "Grab" else "Ink")
		plate.Visible = not found and not mine and food ~= nil
		count.Visible = found or mine
		if found then
			words.Text = "Broke out"
			count.Text = `🏆{won}`
		elseif mine then
			words.Text = "Break it out!"
			count.Text = "💥"
		else
			words.Text = if form.Id == "Plain" then "Plain food:" else "Eat mostly:"
		end
	end
end

function Book.build(parent: Instance)
	local cards = {}
	for index, form in BlobConfig.Forms do
		cards[index] = buildCard(parent, index, form)
	end
	local content = { Width = WIDTH, Height = HEIGHT }

	function content.title(): string
		local me, found = State.me, 0
		for _, form in BlobConfig.Forms do
			if me and (me.Book[form.Id] or 0) > 0 then
				found += 1
			end
		end
		return `Blob book {found}/{#BlobConfig.Forms}`
	end

	function content.update()
		local me = State.me
		if me then
			for _, update in cards do
				update(me)
			end
		end
	end

	function content.focus(): GuiObject?
		return nil
	end

	return content
end

return Book
