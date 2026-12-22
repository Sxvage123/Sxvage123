--!nonstrict
-- Chunky outlined UI building blocks.
local TweenService = game:GetService("TweenService")
local Sounds = require(script.Parent.Sounds)

local Theme = {}

Theme.Ink = Color3.fromRGB(24, 16, 40)
Theme.Panel = Color3.fromRGB(74, 48, 128)
Theme.PanelDark = Color3.fromRGB(50, 32, 92)
Theme.Green = Color3.fromRGB(80, 220, 90)
Theme.Yellow = Color3.fromRGB(255, 210, 60)
Theme.Red = Color3.fromRGB(255, 75, 90)
Theme.Blue = Color3.fromRGB(70, 160, 255)
Theme.Pink = Color3.fromRGB(255, 100, 200)
Theme.Orange = Color3.fromRGB(255, 150, 50)
Theme.Grey = Color3.fromRGB(130, 125, 150)
Theme.White = Color3.new(1, 1, 1)
Theme.TitleFont = Enum.Font.LuckiestGuy
Theme.BodyFont = Enum.Font.FredokaOne

function Theme.new(className, props, children)
	local inst = Instance.new(className)
	if inst:IsA("GuiObject") then
		inst.BorderSizePixel = 0
	end
	for key, value in props or {} do
		if key ~= "Parent" then
			inst[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = inst
	end
	if props and props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function Theme.tween(inst, seconds, goal, style, direction)
	local info = TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out)
	local tween = TweenService:Create(inst, info, goal)
	tween:Play()
	return tween
end

function Theme.corner(radius)
	return Theme.new("UICorner", { CornerRadius = UDim.new(0, radius) })
end

function Theme.border(thickness, color)
	return Theme.new("UIStroke", {
		Thickness = thickness or 3,
		Color = color or Theme.Ink,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round,
	})
end

function Theme.gradient()
	return Theme.new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 185, 205)),
	})
end

-- Outlined text. Fills its box unless TextSize is given (then it wraps at that size).
function Theme.label(props)
	local merged = {
		BackgroundTransparency = 1,
		Font = Theme.BodyFont,
		TextColor3 = Theme.White,
		TextScaled = props.TextSize == nil,
		TextWrapped = true,
		Text = "",
	}
	local stroke = props.Stroke or 2
	for key, value in props do
		if key ~= "Stroke" then
			merged[key] = value
		end
	end
	return Theme.new("TextLabel", merged, {
		Theme.new("UIStroke", {
			Thickness = stroke,
			Color = Theme.Ink,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
			LineJoinMode = Enum.LineJoinMode.Round,
		}),
	})
end

function Theme.pop(uiScale, from)
	uiScale.Scale = from or 1.2
	Theme.tween(uiScale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
end

-- Bouncy button. The holder keeps its layout slot while the button inside scales.
-- opts: Size, Position, AnchorPoint, LayoutOrder, Parent, Color, Text, Corner, Name, OnClick
function Theme.button(opts)
	local radius = opts.Corner or 14
	local holder = Theme.new("Frame", {
		Name = opts.Name or "Button",
		BackgroundTransparency = 1,
		Size = opts.Size,
		Position = opts.Position or UDim2.new(),
		AnchorPoint = opts.AnchorPoint or Vector2.zero,
		LayoutOrder = opts.LayoutOrder or 0,
		ZIndex = opts.ZIndex or 1,
	})
	Theme.new("Frame", {
		Name = "Shadow",
		BackgroundColor3 = Theme.Ink,
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(0, 5),
		ZIndex = 1,
		Parent = holder,
	}, { Theme.corner(radius) })

	local scale = Theme.new("UIScale", {})
	local button = Theme.new("TextButton", {
		Name = "Face",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = opts.Color or Theme.Blue,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = holder,
	}, { Theme.corner(radius), Theme.border(3), Theme.gradient(), scale })
	local label = Theme.label({
		Text = opts.Text or "",
		Font = opts.Font or Theme.TitleFont,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = opts.TextBox or UDim2.new(1, -14, 0.62, 0),
		Parent = button,
	})

	local self = { holder = holder, button = button, label = label, scale = scale, enabled = true }
	local color = opts.Color or Theme.Blue

	local function to(value, style)
		Theme.tween(scale, 0.18, { Scale = value }, style or Enum.EasingStyle.Back)
	end
	button.MouseEnter:Connect(function()
		if self.enabled then
			to(1.06)
		end
	end)
	button.MouseLeave:Connect(function()
		to(1)
	end)
	button.MouseButton1Down:Connect(function()
		if self.enabled then
			to(0.9, Enum.EasingStyle.Quad)
		end
	end)
	button.MouseButton1Up:Connect(function()
		to(1)
	end)
	button.Activated:Connect(function()
		if not self.enabled then
			Sounds.play("bad")
			return
		end
		Sounds.play("click")
		if opts.OnClick then
			opts.OnClick()
		end
	end)

	function self.setColor(newColor)
		color = newColor
		button.BackgroundColor3 = if self.enabled then color else Theme.Grey
	end
	function self.setEnabled(enabled)
		self.enabled = enabled
		button.BackgroundColor3 = if enabled then color else Theme.Grey
	end
	function self.setText(text)
		if label.Text ~= text then
			label.Text = text
		end
	end

	if opts.Parent then
		holder.Parent = opts.Parent
	end
	return self
end

-- Horizontal progress bar; returns { frame, set(alpha, text) }
function Theme.bar(props, color)
	local fill = Theme.new("Frame", {
		BackgroundColor3 = color,
		Size = UDim2.fromScale(0, 1),
	}, { Theme.corner(12), Theme.gradient() })
	local text = Theme.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -16, 0.72, 0),
		ZIndex = 3,
	})
	props.BackgroundColor3 = Theme.Ink
	local frame = Theme.new("Frame", props, { Theme.corner(12), Theme.border(3), fill, text })
	return {
		frame = frame,
		set = function(alpha, message)
			alpha = math.clamp(alpha, 0, 1)
			fill.Visible = alpha > 0.01
			Theme.tween(fill, 0.25, { Size = UDim2.fromScale(math.max(alpha, 0.05), 1) })
			text.Text = message
		end,
	}
end

function Theme.screen(name, order, insets)
	local player = game:GetService("Players").LocalPlayer
	return Theme.new("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		DisplayOrder = order,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ScreenInsets = insets or Enum.ScreenInsets.CoreUISafeInsets,
		Parent = player:WaitForChild("PlayerGui"),
	})
end

-- Calls fn(width, height) now and whenever the usable area of a ScreenGui changes.
function Theme.onResize(gui, fn)
	local function update()
		local size = gui.AbsoluteSize
		if size.X > 1 and size.Y > 1 then
			fn(size.X, size.Y)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	update()
end

function Theme.hudScale(width, height)
	return math.clamp(math.min(width, height) / 760, 0.7, 1.25)
end

return Theme
