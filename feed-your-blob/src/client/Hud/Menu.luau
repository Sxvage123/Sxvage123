--!strict
-- The buttons that open windows. A red dot says that something new can be done there.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shop = require(ReplicatedStorage.Shared.Logic.Shop)
local Sounds = require(script.Parent.Parent.Feel.Sounds)
local Spring = require(script.Parent.Spring)
local Ui = require(script.Parent.Ui)

local Menu = {}

export type Entry = { Name: string, Icon: string, Words: string, Color: string, Keyboard: string, Gamepad: string }

local ENTRIES: { Entry } = {
	{ Name = "Upgrades", Icon = "⬆️", Words = "UPGRADE", Color = "Feed", Keyboard = "U", Gamepad = "Y" },
	{ Name = "Book", Icon = "📖", Words = "BLOBS", Color = "Header", Keyboard = "B", Gamepad = "▲" },
	{ Name = "Shop", Icon = "🛒", Words = "SHOP", Color = "Grab", Keyboard = "P", Gamepad = "▼" },
}
-- Drawn at this size, then scaled.
local SIZE = 64

function Menu.new(parent: Instance, press: (string) -> ())
	local buttons: { [string]: any } = {}
	for index, entry in ENTRIES do
		if entry.Name == "Shop" and not Shop.isOpen() then
			continue
		end
		local scale = Ui.make("UIScale", {})
		local key = Ui.text({ Name = "Key", TextColor3 = Ui.color("Ink"), TextSize = 15, Edge = 0, Text = "" })
		local cap = Ui.frame({
			Name = "KeyCap",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 0, -5),
			Size = UDim2.fromOffset(26, 22),
			BackgroundColor3 = Color3.new(1, 1, 1),
		}, { Ui.round(7), key })
		local dot = Ui.frame({
			Name = "Dot",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -5, 0, 5),
			Size = UDim2.fromOffset(20, 20),
			BackgroundColor3 = Ui.color("Danger"),
			Visible = false,
		}, { Ui.round(), Ui.outline(2.5, Color3.new(1, 1, 1)) })
		local button = Ui.make("TextButton", {
			Name = `Open{entry.Name}`,
			AutoButtonColor = false,
			BackgroundColor3 = Ui.color(entry.Color),
			BorderSizePixel = 0,
			Selectable = false,
			Size = UDim2.fromOffset(SIZE, SIZE),
			Text = "",
			Parent = parent,
		}, {
			Ui.round(16),
			Ui.outline(3),
			Ui.text({
				Name = "Icon",
				Position = UDim2.fromOffset(0, 5),
				Size = UDim2.new(1, 0, 0, 34),
				TextSize = 31,
				Text = entry.Icon,
				Edge = 0,
			}),
			Ui.text({
				Name = "Words",
				Position = UDim2.new(0, 0, 1, -22),
				Size = UDim2.new(1, 0, 0, 18),
				TextSize = 12.6,
				Text = entry.Words,
				Edge = 1.5,
			}),
			cap,
			dot,
			scale,
		})
		local item = { Button = button, Dot = dot, Cap = cap, Key = key, Scale = 1, Entry = entry, Index = index }
		local size = 1
		local bounce = Spring.new(function(value)
			size = value
			scale.Scale = item.Scale * size
		end)
		function item.place(layoutScale: number)
			item.Scale = layoutScale
			scale.Scale = item.Scale * size
		end
		button.Activated:Connect(function()
			bounce.push(0.86)
			Sounds.play("Tap")
			press(entry.Name)
		end)
		buttons[entry.Name] = item
	end

	local view = {}

	function view.place(layout: any)
		local place = layout.Menu
		for _, item in buttons do
			item.Button.Position = UDim2.fromOffset(place.X + (item.Index - 1) * (place.Size + place.Gap), place.Y)
			item.place(place.Size / SIZE)
		end
	end

	function view.setDevice(device: string)
		for _, item in buttons do
			item.Cap.Visible = device ~= "Touch"
			item.Key.Text = if device == "Gamepad" then item.Entry.Gamepad else item.Entry.Keyboard
		end
	end

	function view.setQuiet(on: boolean)
		for _, item in buttons do
			item.Button.Visible = not on
		end
	end

	function view.button(name: string): GuiObject
		return buttons[name].Button
	end

	function view.setDot(name: string, on: boolean)
		buttons[name].Dot.Visible = on
	end

	return view
end

return Menu
