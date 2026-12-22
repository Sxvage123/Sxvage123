--!nonstrict
-- Four quick tips for brand-new players; each one completes itself when the player does the thing.
local Sounds = require(script.Parent.Sounds)
local Store = require(script.Parent.Store)
local Theme = require(script.Parent.Theme)

local Tutorial = {}

local STEPS = {
	{
		text = "Buy a brainrot off the belt! It walks home and makes you cash.",
		done = function(new)
			return next(new.inventory) ~= nil
		end,
	},
	{
		text = "Let the cash pile up, then step on your COLLECT pad.",
		done = function(new, old)
			return new.cash > old.cash and new.pending < old.pending
		end,
	},
	{
		text = "Thieves everywhere! Step on your LOCK pad to raise the shield.",
		done = function(new)
			return new.lockedUntil > workspace:GetServerTimeNow()
		end,
	},
	{ text = "Now steal from open bases, and SLAP anyone who steals yours!", timeout = 9 },
}

local function run(stack)
	local step = 1
	local scale = Theme.new("UIScale", {})
	local holder = Theme.new("Frame", {
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		Size = UDim2.new(1, 0, 0, 84),
		Parent = stack,
	})
	local card = Theme.new("Frame", {
		BackgroundColor3 = Theme.Panel,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = holder,
	}, { Theme.corner(16), Theme.border(4, Theme.Yellow), scale })
	local label = Theme.label({
		TextSize = 19,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(12, 4),
		Size = UDim2.new(1, -92, 1, -8),
		Parent = card,
	})
	local finished = false
	local function finish()
		if not finished then
			finished = true
			holder:Destroy()
		end
	end
	Theme.button({
		Text = "SKIP",
		Color = Theme.Grey,
		Corner = 10,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, -2),
		Size = UDim2.fromOffset(68, 60),
		Parent = card,
		OnClick = finish,
	})
	local function show()
		local info = STEPS[step]
		label.Text = string.format("%d/%d  %s", step, #STEPS, info.text)
		Theme.pop(scale, 0.7)
		if info.timeout then
			task.delay(info.timeout, finish)
		end
	end
	show()
	Store.onChange(function(new, old)
		local info = STEPS[step]
		if finished or not info.done or not info.done(new, old) then
			return
		end
		step += 1
		Sounds.play("ping", 1.6)
		show()
	end)
end

function Tutorial.start(stack)
	local decided = false
	Store.onChange(function(new)
		if decided then
			return
		end
		decided = true
		if new.rebirths == 0 and next(new.inventory) == nil and next(new.index) == nil then
			run(stack)
		end
	end)
end

return Tutorial
