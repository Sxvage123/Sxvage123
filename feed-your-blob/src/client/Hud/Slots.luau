--!strict
-- Bottom middle: what you are carrying, and what the action key would do on keyboard and gamepad.
local Actions = require(script.Parent.Parent.Actions)
local FoodIcon = require(script.Parent.FoodIcon)
local HudLayout = require(script.Parent.HudLayout)
local State = require(script.Parent.Parent.State)
local Ui = require(script.Parent.Ui)

local Slots = {}

local SIZE, GAP = HudLayout.SlotSize, HudLayout.SlotGap

type Slot = { Frame: any, Food: number?, Icon: ViewportFrame?, Bounce: any }

function Slots.new(parent: Instance)
	local scale = Ui.make("UIScale", {})
	local holder = Ui.make("Frame", {
		Name = "Slots",
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundTransparency = 1,
		Parent = parent,
	}, { scale })
	local slots: { Slot } = {}
	local perRow = 6

	local view = {}

	local function resize(count: number)
		while #slots > count do
			(table.remove(slots) :: Slot).Frame:Destroy()
		end
		while #slots < count do
			local frame = Ui.frame({
				Name = `Slot{#slots + 1}`,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(SIZE, SIZE),
				BackgroundTransparency = 0.45,
				Parent = holder,
			}, { Ui.round(14), Ui.outline(2.5, Color3.new(1, 1, 1)) })
			table.insert(slots, { Frame = frame, Bounce = Ui.bouncy(frame) })
		end
		local rows = math.ceil(count / perRow)
		local across = math.min(count, perRow)
		holder.Size = UDim2.fromOffset(across * (SIZE + GAP) - GAP, rows * (SIZE + GAP) - GAP)
		for index, slot in slots do
			local row = math.floor((index - 1) / perRow)
			local inRow = math.min(count - row * perRow, perRow)
			local left = (index - 1) % perRow - inRow / 2
			-- The first row is the lowest one, and short rows are centered.
			slot.Frame.Position =
				UDim2.new(0.5, left * (SIZE + GAP) + (GAP + SIZE) / 2, 1, -row * (SIZE + GAP) - SIZE / 2)
		end
	end

	function view.place(layout: any)
		scale.Scale = layout.Scale
		holder.Position = UDim2.new(0, math.floor(layout.SlotsX), 1, -8)
		if perRow ~= layout.SlotsPerRow then
			perRow = layout.SlotsPerRow
			resize(#slots)
		end
	end

	function view.setQuiet(on: boolean)
		holder.Visible = not on
	end

	function view.rows(): number
		return math.ceil(#slots / perRow)
	end

	function view.update()
		local me = State.me
		local count = if me then me.Slots else 0
		if #slots ~= count then
			resize(count)
		end
		local foods = Actions.carrying()
		for index, slot in slots do
			local food = foods[index]
			if slot.Food ~= food then
				slot.Food = food
				if slot.Icon then
					slot.Icon.Parent = nil
					slot.Icon = nil
				end
				if food then
					local icon = FoodIcon.new(food)
					icon.Parent = slot.Frame
					slot.Icon = icon
					slot.Bounce.push(1.28)
				end
				slot.Frame.BackgroundTransparency = if food then 0.15 else 0.45
			end
		end
	end

	return view
end

return Slots
