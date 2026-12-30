--!strict
-- Small helpers so every piece of the HUD looks like it belongs together.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local Sounds = require(script.Parent.Parent.Feel.Sounds)
local Spring = require(script.Parent.Spring)

local Ui = {}

Ui.Font = Enum.Font.FredokaOne

function Ui.color(name: string): Color3
	local color = (ClientConfig.Colors :: any)[name]
	return Color3.fromRGB(color[1], color[2], color[3])
end

function Ui.make(className: string, properties: { [string]: any }, children: { Instance }?): any
	local instance = Instance.new(className) :: any
	for name, value in properties do
		if name ~= "Parent" then
			instance[name] = value
		end
	end
	for _, child in children or {} do
		child.Parent = instance
	end
	instance.Parent = properties.Parent
	return instance
end

function Ui.round(radius: number?): UICorner
	return Ui.make("UICorner", { CornerRadius = if radius then UDim.new(0, radius) else UDim.new(1, 0) })
end

function Ui.outline(thickness: number, color: Color3?): UIStroke
	return Ui.make("UIStroke", {
		Thickness = thickness,
		Color = color or Ui.color("Ink"),
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function Ui.frame(properties: { [string]: any }, children: { Instance }?): any
	local all: { [string]: any } = { BackgroundColor3 = Ui.color("Ink"), BorderSizePixel = 0 }
	for name, value in properties do
		all[name] = value
	end
	return Ui.make("Frame", all, children)
end

-- White words with a dark edge can be read on top of anything.
function Ui.text(properties: { [string]: any }): any
	local all: { [string]: any } = {
		BackgroundTransparency = 1,
		Font = Ui.Font,
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 20,
		Size = UDim2.fromScale(1, 1),
	}
	local edge = properties.Edge or 2
	for name, value in properties do
		if name ~= "Edge" then
			all[name] = value
		end
	end
	local label = Ui.make("TextLabel", all)
	if edge > 0 then
		Ui.make("UIStroke", { Thickness = edge, Color = Ui.color("Ink"), Parent = label })
	end
	return label
end

-- Lets a box wobble around its middle.
function Ui.bouncy(object: GuiObject): Spring.Spring
	local size = Ui.make("UIScale", { Name = "Bounce", Parent = object })
	return Spring.new(function(value)
		size.Scale = value
	end)
end

-- The game's own coin. Newer emoji are missing on older phones.
function Ui.coin(size: number, properties: { [string]: any }?): any
	local coin = Ui.frame({
		Name = "Coin",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Ui.color("Coin"),
	}, {
		Ui.round(),
		Ui.outline(size * 0.09, Color3.fromRGB(214, 142, 20)),
		Ui.text({ Name = "Mark", Text = "$", TextSize = size * 0.71, TextColor3 = Color3.fromRGB(176, 110, 8), Edge = 0 }),
	})
	for name, value in properties or {} do
		coin[name] = value
	end
	return coin
end

export type Button = { Button: any, Label: any, show: (text: string, color: string) -> () }

-- A chunky button that sinks when pressed. Works with a finger, a mouse and a gamepad.
function Ui.button(properties: { [string]: any }, press: () -> ()): Button
	local DEPTH = 5
	local label = Ui.text({ Name = "Words", TextSize = properties.TextSize or 22, Text = properties.Text or "" })
	local face = Ui.frame({
		Name = "Face",
		Size = UDim2.new(1, 0, 1, -DEPTH),
	}, { Ui.round(14), label })
	local button = Ui.make("TextButton", {
		Name = properties.Name,
		AnchorPoint = properties.AnchorPoint or Vector2.zero,
		Position = properties.Position,
		Size = properties.Size,
		AutoButtonColor = false,
		BorderSizePixel = 0,
		Text = "",
		Parent = properties.Parent,
	}, { Ui.round(14), Ui.outline(3), face })
	button.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			face.Position = UDim2.fromOffset(0, DEPTH - 1)
		end
	end)
	button.InputEnded:Connect(function()
		face.Position = UDim2.fromOffset(0, 0)
	end)
	local bounce = Ui.bouncy(face)
	button.Activated:Connect(function()
		bounce.push(0.92)
		Sounds.play("Tap")
		press()
	end)
	local view = { Button = button, Label = label }
	function view.show(text: string, color: string)
		label.Text = text
		face.BackgroundColor3 = Ui.color(color)
		button.BackgroundColor3 = Ui.color(color):Lerp(Color3.new(0, 0, 0), 0.35)
	end
	view.show(properties.Text or "", properties.Color or "Off")
	return view
end

return Ui
