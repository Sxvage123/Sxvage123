--!strict
-- Small helpers so every piece of the HUD looks like it belongs together.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)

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

return Ui
