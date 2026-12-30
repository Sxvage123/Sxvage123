--!strict
-- Touch buttons around the jump button, or key hints when playing with a keyboard or gamepad.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actions = require(script.Parent.Parent.Actions)
local FoodConfig = require(ReplicatedStorage.Shared.Config.FoodConfig)
local Guide = require(script.Parent.Parent.Guide)
local Interaction = require(script.Parent.Parent.Interaction)
local Sounds = require(script.Parent.Parent.Feel.Sounds)
local Spring = require(script.Parent.Spring)
local Ui = require(script.Parent.Ui)

local Buttons = {}

local KEYS = {
	Keyboard = { Main = "E", Drop = "Q", Sprint = "Shift", Sneak = "C" },
	Gamepad = { Main = "X", Drop = "B", Sprint = "LT", Sneak = "RT" },
}

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
end

local function touchButton(parent: Instance, name: string, icon: string, words: string, press: () -> ())
	local label = Ui.text({
		Name = "Words",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.76),
		Size = UDim2.fromScale(1, 0.3),
		Text = words,
	})
	local picture = Ui.text({
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromScale(1, 0.5),
		Text = icon,
		Edge = 0,
	})
	local edge = Ui.outline(3)
	local button = Ui.make("TextButton", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		AutoButtonColor = false,
		BackgroundColor3 = Ui.color("Off"),
		BackgroundTransparency = 0.15,
		Selectable = false,
		Text = "",
		Parent = parent,
	}, { Ui.round(), edge, picture, label })
	local grow = Ui.make("UIScale", { Parent = button })
	local view = { Button = button, Label = label, Picture = picture, Edge = edge }
	local squeeze, beat = 1, 1
	local bounce = Spring.new(function(size)
		squeeze = size
		grow.Scale = squeeze * beat
	end)
	function view.beat(size: number)
		if beat ~= size then
			beat = size
			grow.Scale = squeeze * beat
		end
	end
	-- Act on touch down, not on release: it feels instant.
	button.InputBegan:Connect(function(input)
		if isPress(input) then
			bounce.rest(0.9)
			bounce.push(0.86)
			press()
		end
	end)
	button.InputEnded:Connect(function(input)
		if isPress(input) then
			bounce.rest(1)
		end
	end)
	function view.place(circle: any)
		button.Position = UDim2.fromOffset(circle.X, circle.Y)
		button.Size = UDim2.fromOffset(circle.Size, circle.Size)
		label.TextSize = math.max(12, circle.Size * 0.2)
		picture.TextSize = circle.Size * 0.4
	end
	return view
end

-- What the big button says, and whether it lights up.
local function describe(target: Interaction.Target): (string, string, string, string)
	if target.Kind == "Feed" then
		return "FEED", "😋", "Feed", "Feed your blob"
	elseif target.Kind == "BreakOut" then
		return "BREAK!", "💥", "Coin", "Break out!"
	elseif target.Kind == "Full" then
		return "FULL", "✋", "Off", "Hands full! Feed your blob"
	elseif target.Kind == "Locked" then
		return `SIZE {target.NeedsSize}`, "🔒", "Off", `Opens at blob size {target.NeedsSize}`
	elseif target.Kind == "Grab" and target.Food then
		return "GRAB", "✋", "Grab", `Grab {FoodConfig.List[target.Food].Name}`
	end
	return "GRAB", "✋", "Off", ""
end

function Buttons.new(parent: Instance)
	local touch = Ui.make("Frame", {
		Name = "Touch",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = parent,
	})
	local main = touchButton(touch, "Main", "✋", "GRAB", Interaction.press)
	local sprint = touchButton(touch, "Sprint", "👟", "RUN", function()
		Sounds.play("Tap")
		Actions.toggleMode("Sprint")
	end)
	local sneak = touchButton(touch, "Sneak", "🤫", "SNEAK", function()
		Sounds.play("Tap")
		Actions.toggleMode("Sneak")
	end)
	local drop = touchButton(touch, "Drop", "⬇️", "DROP", Actions.drop)
	drop.Button.BackgroundColor3 = Ui.color("Drop")

	-- Keyboard and gamepad: one clear prompt, plus small reminders in the corner.
	local promptKey = Ui.text({ Name = "Key", TextColor3 = Ui.color("Ink"), TextSize = 24, Edge = 0, Text = "E" })
	local promptWords = Ui.text({
		Name = "Words",
		Position = UDim2.fromOffset(54, 0),
		Size = UDim2.new(1, -66, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextSize = 22,
		Text = "",
	})
	local promptScale = Ui.make("UIScale", {})
	local prompt = Ui.frame({
		Name = "Prompt",
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundTransparency = 0.2,
		Size = UDim2.fromOffset(330, 48),
		Visible = false,
		Parent = parent,
	}, {
		Ui.round(16),
		Ui.frame({
			Name = "KeyCap",
			Position = UDim2.fromOffset(7, 7),
			Size = UDim2.fromOffset(34, 34),
			BackgroundColor3 = Color3.new(1, 1, 1),
		}, { Ui.round(9), promptKey }),
		promptWords,
		promptScale,
	})

	local hintScale = Ui.make("UIScale", {})
	local hints = Ui.make("Frame", {
		Name = "Hints",
		AnchorPoint = Vector2.new(1, 1),
		BackgroundTransparency = 1,
		Position = UDim2.new(1, -12, 1, -12),
		Size = UDim2.fromOffset(150, 3 * 36 - 6),
		Visible = false,
		Parent = parent,
	}, { hintScale })
	local rows: { [string]: any } = {}
	for index, name in { "Sprint", "Sneak", "Drop" } do
		local key = Ui.text({ Name = "Key", TextColor3 = Ui.color("Ink"), TextSize = 15, Edge = 0, Text = "" })
		local row = Ui.frame({
			Name = name,
			Position = UDim2.fromOffset(0, (index - 1) * 36),
			Size = UDim2.fromOffset(150, 30),
			BackgroundTransparency = 0.45,
			Parent = hints,
		}, {
			Ui.round(10),
			Ui.frame({
				Name = "KeyCap",
				Position = UDim2.fromOffset(4, 4),
				Size = UDim2.fromOffset(46, 22),
				BackgroundColor3 = Color3.new(1, 1, 1),
			}, { Ui.round(7), key }),
			Ui.text({
				Name = "Words",
				Position = UDim2.fromOffset(58, 0),
				Size = UDim2.new(1, -62, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextSize = 17,
				Text = name,
				Edge = 1.5,
			}),
		})
		rows[name] = { Frame = row, Key = key }
	end

	local view = {}
	local device = "Touch"
	local quiet, layoutScale = false, 1

	function view.setDevice(name: string)
		device = name
		touch.Visible = name == "Touch" and not quiet
		hints.Visible = name ~= "Touch" and not quiet
		local keys = (KEYS :: any)[name]
		if keys then
			promptKey.Text = keys.Main
			for row, parts in rows do
				parts.Key.Text = keys[row]
			end
		end
		view.update()
	end

	-- Steps aside while a window or a show has everyone's attention.
	function view.setQuiet(on: boolean)
		quiet = on
		view.setDevice(device)
	end

	-- The one thing to press right now.
	function view.main(): GuiObject
		return if device == "Touch" then main.Button else prompt
	end

	-- The break out button cannot be missed: it beats like a heart. So does the big button for someone
	-- who never pressed it.
	function view.tick()
		local kind = Interaction.target.Kind
		local isNew = Guide.isFirstTrip() and (kind == "Grab" or kind == "Feed")
		local beating = (kind == "BreakOut" or isNew) and not quiet
		local beat = if beating then 1 + 0.09 * math.abs(math.sin(os.clock() * 4)) else 1
		main.beat(beat)
		promptScale.Scale = layoutScale * beat
	end

	function view.place(layout: any, slotRows: number)
		for name, button in { Main = main, Sprint = sprint, Sneak = sneak, Drop = drop } :: { [string]: any } do
			button.place(layout[name])
		end
		layoutScale = layout.Scale
		hintScale.Scale = layout.Scale
		view.tick()
		-- Just above the carry slots.
		prompt.Position = UDim2.new(0, math.floor(layout.SlotsX), 1, -math.floor((14 + slotRows * 63) * layout.Scale + 6))
	end

	function view.update()
		local words, icon, color, sentence = describe(Interaction.target)
		main.Label.Text = words
		main.Picture.Text = icon
		main.Button.BackgroundColor3 = Ui.color(color)
		main.Button.BackgroundTransparency = if color == "Off" then 0.45 else 0.05
		main.Edge.Color = if color == "Off" then Ui.color("Ink") else Color3.new(1, 1, 1)
		local breakOut = Interaction.target.Kind == "BreakOut"
		prompt.BackgroundColor3 = Ui.color(if breakOut then "Grab" else "Ink")
		prompt.BackgroundTransparency = if breakOut then 0 else 0.2
		prompt.Visible = device ~= "Touch" and sentence ~= "" and not quiet
		promptWords.Text = sentence
		prompt.Size = UDim2.fromOffset(78 + #sentence * 11.8, 48)

		local carrying = #Actions.carrying() > 0
		drop.Button.Visible = carrying
		rows.Drop.Frame.Visible = carrying
		for name, button in { Sprint = sprint, Sneak = sneak } :: { [string]: any } do
			local on = Actions.mode == name
			-- Dark, not gray: gray is only for the big button when there is nothing to grab.
			button.Button.BackgroundColor3 = Ui.color(if on then name else "Ink")
			button.Button.BackgroundTransparency = if on then 0.05 else 0.25
			button.Edge.Color = if on then Color3.new(1, 1, 1) else Ui.color("Ink")
			rows[name].Frame.BackgroundColor3 = Ui.color(if on then name else "Ink")
			rows[name].Frame.BackgroundTransparency = if on then 0.1 else 0.45
		end
	end

	return view
end

return Buttons
