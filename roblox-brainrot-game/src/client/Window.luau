--!nonstrict
-- Modal-ish panels: one open at a time, scaled to fit any screen.
local Sounds = require(script.Parent.Sounds)
local Theme = require(script.Parent.Theme)

local Window = {}

local gui = Theme.screen("RotRushPanels", 5)
local windows = {}
local current = nil

-- Virtual size of a panel; portrait phones get a tall one so nothing gets tiny.
local function metrics()
	local size = gui.AbsoluteSize
	local portrait = size.Y > size.X
	local width, height = if portrait then 440 else 680, if portrait then 620 else 430
	local fit = math.min((size.X - 16) / width, (size.Y - 20) / height)
	return width, height, math.clamp(fit, 0.3, 1.25)
end

function Window.create(title, color, onOpen)
	local self = { isOpen = false, relayout = nil }
	local scale = Theme.new("UIScale", {})
	local frame = Theme.new("Frame", {
		Name = title,
		Active = true, -- taps on the panel must not reach the 3D world
		Visible = false,
		BackgroundColor3 = Theme.Panel,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = gui,
	}, { scale, Theme.corner(22), Theme.border(5) })
	local header = Theme.new("Frame", {
		BackgroundColor3 = color,
		Size = UDim2.new(1, 0, 0, 58),
		Parent = frame,
	}, { Theme.corner(22), Theme.gradient(), Theme.border(4) })
	Theme.label({
		Text = title,
		Font = Theme.TitleFont,
		Stroke = 3,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(20, 10),
		Size = UDim2.new(1, -110, 0, 40),
		Parent = header,
	})
	Theme.button({
		Name = "Close",
		Text = "X",
		Color = Theme.Red,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -4, 0.5, -2),
		Size = UDim2.fromOffset(62, 54),
		Parent = header,
		OnClick = function()
			self.close()
		end,
	})
	self.body = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(16, 72),
		Size = UDim2.new(1, -32, 1, -88),
		Parent = frame,
	})
	self.frame = frame

	function self.layout()
		local width, height, fit = metrics()
		self.width, self.height = width - 32, height - 88 -- virtual size of the body
		frame.Size = UDim2.fromOffset(width, height)
		scale.Scale = fit
		self.fit = fit
		if self.relayout then
			self.relayout()
		end
	end

	function self.open()
		if current and current ~= self then
			current.close()
		end
		current = self
		self.isOpen = true
		self.layout()
		frame.Visible = true
		Sounds.play("open")
		if onOpen then
			onOpen()
		end
		scale.Scale = self.fit * 0.6
		Theme.tween(scale, 0.28, { Scale = self.fit }, Enum.EasingStyle.Back)
	end

	function self.close()
		self.isOpen = false
		frame.Visible = false
		if current == self then
			current = nil
		end
	end

	function self.toggle()
		if self.isOpen then
			self.close()
		else
			self.open()
		end
	end

	table.insert(windows, self)
	self.layout()
	return self
end

function Window.closeAll()
	if current then
		current.close()
	end
end

-- Vertical grid with a hand-computed canvas (AutomaticCanvasSize misbehaves under UIScale).
function Window.grid(window, top, cellWidth, cellHeight)
	local gap = 12
	local scroll = Theme.new("ScrollingFrame", {
		BackgroundColor3 = Theme.PanelDark,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, top),
		Size = UDim2.new(1, 0, 1, -top),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 10,
		ScrollBarImageColor3 = Theme.Yellow,
		CanvasSize = UDim2.new(),
		Parent = window.body,
	}, {
		Theme.corner(14),
		Theme.new("UIPadding", {
			PaddingTop = UDim.new(0, gap),
			PaddingLeft = UDim.new(0, 6),
			PaddingRight = UDim.new(0, 12),
		}),
	})
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(cellWidth, cellHeight),
		CellPadding = UDim2.fromOffset(gap, gap),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = scroll,
	})
	local function resize(count)
		local columns = math.max(1, math.floor((window.width - 28 + gap) / (cellWidth + gap)))
		scroll.CanvasSize = UDim2.fromOffset(0, math.ceil(count / columns) * (cellHeight + gap) + gap + 8)
	end
	return scroll, resize
end

Theme.onResize(gui, function()
	for _, window in windows do
		window.layout()
	end
end)

return Window
