--!nonstrict
local Settings = require(script.Parent.Settings)
local Theme = require(script.Parent.Theme)
local Window = require(script.Parent.Window)

local SettingsPanel = {}

local ROWS = {
	{ key = "Sound", text = "Sounds" },
	{ key = "Shake", text = "Screen shake" },
	{ key = "Wobble", text = "Brainrot wobble" },
}

function SettingsPanel.create()
	local window = Window.create("SETTINGS", Theme.Grey)
	for index, row in ROWS do
		local frame = Theme.new("Frame", {
			BackgroundColor3 = Theme.PanelDark,
			Position = UDim2.fromOffset(0, (index - 1) * 92),
			Size = UDim2.new(1, 0, 0, 80),
			Parent = window.body,
		}, { Theme.corner(16) })
		Theme.label({
			Text = row.text,
			TextXAlignment = Enum.TextXAlignment.Left,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 20, 0.5, 0),
			Size = UDim2.new(1, -180, 0, 32),
			Parent = frame,
		})
		local toggle
		local function show()
			local on = Settings[row.key]
			toggle.setText(if on then "ON" else "OFF")
			toggle.setColor(if on then Theme.Green else Theme.Red)
		end
		toggle = Theme.button({
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -14, 0.5, -2),
			Size = UDim2.fromOffset(120, 60),
			Parent = frame,
			OnClick = function()
				Settings[row.key] = not Settings[row.key]
				show()
			end,
		})
		show()
	end
	return window
end

return SettingsPanel
