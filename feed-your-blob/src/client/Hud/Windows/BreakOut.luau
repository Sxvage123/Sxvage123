--!strict
-- "Break out?" What you get, what you keep and what starts over, so nobody does it by accident.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actions = require(script.Parent.Parent.Parent.Actions)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Picture = require(script.Parent.Parent.Picture)
local State = require(script.Parent.Parent.Parent.State)
local Ui = require(script.Parent.Parent.Ui)

local BreakOut = {}

local WIDTH, HEIGHT = 640, 344

function BreakOut.build(parent: Instance, close: () -> ())
	local frame = Ui.frame({
		Name = "Blob",
		Position = UDim2.fromOffset(16, 6),
		Size = UDim2.fromOffset(200, 196),
		BackgroundColor3 = Ui.color("Trophy"),
		Parent = parent,
	}, { Ui.round(18), Ui.outline(3) })
	local lines: { [string]: any } = {}
	for index, line in {
		{ Name = "Trophy", Icon = "🏆", Color = "Trophy" },
		{ Name = "Book", Icon = "📖", Color = "Header" },
		{ Name = "Keep", Icon = "", Color = "Feed" },
		{ Name = "Again", Icon = "🐣", Color = "Sprint" },
	} do
		local words = Ui.text({
			Name = "Words",
			Position = UDim2.fromOffset(56, 0),
			Size = UDim2.new(1, -60, 1, 0),
			TextColor3 = Ui.color("Ink"),
			TextSize = 21,
			TextXAlignment = Enum.TextXAlignment.Left,
			Edge = 0,
			Text = "",
		})
		Ui.make("Frame", {
			Name = line.Name,
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(234, 6 + (index - 1) * 50),
			Size = UDim2.fromOffset(394, 46),
			Parent = parent,
		}, {
			Ui.frame({ Size = UDim2.fromOffset(46, 46), BackgroundColor3 = Ui.color(line.Color) }, {
				Ui.round(14),
				if line.Icon == ""
					then Ui.coin(30)
					else Ui.text({ Name = "Icon", TextSize = 27, Edge = 0, Text = line.Icon }),
			}),
			words,
		})
		lines[line.Name] = words
	end
	Ui.button({
		Name = "NotYet",
		Position = UDim2.fromOffset(16, 218),
		Size = UDim2.fromOffset(200, 62),
		Text = "Not yet",
		TextSize = 25,
		Color = "Off",
		Parent = parent,
	}, close)
	local go = Ui.button({
		Name = "Go",
		Position = UDim2.fromOffset(234, 218),
		Size = UDim2.fromOffset(390, 62),
		Text = "💥 BREAK OUT!",
		TextSize = 31,
		Color = "Grab",
		Parent = parent,
	}, function()
		Actions.breakOut()
		close()
	end)

	local content = { Width = WIDTH, Height = HEIGHT }
	local picture: ViewportFrame?
	local form: string?

	function content.title(): string
		return "Break out?"
	end

	function content.update()
		local me = State.me
		if not me then
			return
		end
		if form ~= me.Form then
			form = me.Form
			if picture then
				picture:Destroy()
			end
			picture = Picture.blob(me.Form);
			(picture :: ViewportFrame).Parent = frame
		end
		lines.Trophy.Text = `Get +{math.round(GameConfig.Trophy.IncomeBonus * 100)}% coins forever`
		lines.Book.Text = `{me.Form} Blob joins your book`
		lines.Keep.Text = "Keep all coins and upgrades"
		lines.Again.Text = "Raise a new tiny blob"
	end

	function content.focus(): GuiObject?
		return go.Button
	end

	return content
end

return BreakOut
