--!nonstrict
local Sounds = require(script.Parent.Sounds)
local Theme = require(script.Parent.Theme)

local Toasts = {}

local COLORS = { info = Theme.Blue, good = Theme.Green, bad = Theme.Red, epic = Theme.Pink }
local MAX = 3

-- Bottom centre, above everything, never interactive.
local gui = Theme.screen("RotRushToasts", 8)
local scale = Theme.new("UIScale", {})
local list = Theme.new("Frame", {
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -84),
	Size = UDim2.fromOffset(380, 220),
	Parent = gui,
}, {
	scale,
	Theme.new("UIListLayout", {
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
	}),
})
Theme.onResize(gui, function(width, height)
	scale.Scale = Theme.hudScale(width, height)
	-- Clear the tool hotbar. In portrait the thumbstick and jump button fill the bottom, so sit above them.
	list.Position = UDim2.new(0.5, 0, 1, if height > width then -230 else -84)
end)

local order = 0
local active = {}

local function remove(toast)
	local position = table.find(active, toast)
	if not position then
		return
	end
	table.remove(active, position)
	Theme.tween(toast.scale, 0.15, { Scale = 0 })
	task.delay(0.16, function()
		toast.holder:Destroy()
	end)
end

function Toasts.show(text, kind)
	if type(text) ~= "string" or text == "" then
		return
	end
	local color = COLORS[kind] or Theme.Blue
	for _, toast in active do
		if toast.text == text then -- repeated message: bump it instead of stacking
			toast.expires = os.clock() + 2.8
			Theme.pop(toast.scale, 1.12)
			return
		end
	end
	order += 1
	local toastScale = Theme.new("UIScale", { Scale = 0.3 })
	local holder = Theme.new("Frame", {
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, 54),
		Parent = list,
	})
	Theme.new("Frame", {
		BackgroundColor3 = color,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = holder,
	}, {
		Theme.corner(16),
		Theme.border(3),
		Theme.gradient(),
		toastScale,
		Theme.label({
			Text = text,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			-- One line reads best at half height; longer text gets the room to wrap.
			Size = UDim2.new(1, -24, if #text > 34 then 0.86 else 0.55, 0),
		}),
	})
	Theme.tween(toastScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)

	local toast = { text = text, scale = toastScale, holder = holder, expires = os.clock() + 2.8 }
	table.insert(active, toast)
	while #active > MAX do
		remove(active[1])
	end
	task.spawn(function()
		while os.clock() < toast.expires do
			task.wait(0.2)
		end
		remove(toast)
	end)

	if kind == "bad" then
		Sounds.play("bad")
	elseif kind == "epic" then
		Sounds.jingle({ 1, 1.3, 1.7, 2.2 }, 0.07)
	elseif kind == "good" then
		Sounds.play("ping", 1.4)
	else
		Sounds.play("ping", 0.9, 0.6)
	end
end

return Toasts
