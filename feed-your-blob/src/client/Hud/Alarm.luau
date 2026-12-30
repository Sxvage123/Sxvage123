--!strict
-- The two things that must be impossible to miss: "MOVE!" or "STOP!" when the hand is coming for you, and the
-- fade to dark when it got you. Whoever hides while he is awake sees "SAFE!".
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local Ui = require(script.Parent.Ui)

local Alarm = {}

local WORDS = { Move = "MOVE!", Stop = "STOP!", Safe = "SAFE!", Phew = "PHEW!" }

-- Which edge each piece of the glow sits on, and which way it fades out.
local DEEP = ClientConfig.Alarm.GlowDepth
local SIDES = {
	{ At = Vector2.new(0, 0), Size = UDim2.fromScale(1, DEEP), Turn = 90 },
	{ At = Vector2.new(0, 1), Size = UDim2.fromScale(1, DEEP), Turn = -90 },
	{ At = Vector2.new(0, 0), Size = UDim2.fromScale(DEEP, 1), Turn = 0 },
	{ At = Vector2.new(1, 0), Size = UDim2.fromScale(DEEP, 1), Turn = 180 },
}

function Alarm.new(parent: Instance, playerGui: Instance)
	local scale = Ui.make("UIScale", {})
	local words = Ui.text({ Name = "Words", TextSize = 54, Edge = 5, TextColor3 = Ui.color("Coin"), Text = "MOVE!" })
	local move = Ui.make("Frame", {
		Name = "Move",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.46),
		Size = UDim2.fromOffset(240, 64),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = parent,
	}, { words, scale })

	-- Covers the whole screen, even behind the notch and Roblox's own buttons.
	local cover = Ui.make("ScreenGui", {
		Name = "Cover",
		ResetOnSpawn = false,
		DisplayOrder = 20,
		ScreenInsets = Enum.ScreenInsets.None,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = playerGui,
	})
	local edge = Ui.make("Frame", {
		Name = "Edge",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.new(1, -20, 1, -20),
		Visible = false,
		Parent = cover,
	}, { Ui.round(20), Ui.outline(10, Ui.color("Danger")) })
	-- Behind the buttons, so they stay easy to read.
	local behind = Ui.make("ScreenGui", {
		Name = "Heat",
		ResetOnSpawn = false,
		DisplayOrder = -1,
		ScreenInsets = Enum.ScreenInsets.None,
		Parent = playerGui,
	})
	-- Red creeps in from the edges with the noise, on the way to waking him.
	local glow: { Frame } = {}
	for index, side in SIDES do
		glow[index] = Ui.make("Frame", {
			Name = "Glow",
			AnchorPoint = side.At,
			BackgroundColor3 = Ui.color("Danger"),
			BorderSizePixel = 0,
			Position = UDim2.fromScale(side.At.X, side.At.Y),
			Size = side.Size,
			Visible = false,
			Parent = behind,
		}, { Ui.make("UIGradient", { Rotation = side.Turn, Transparency = NumberSequence.new(0, 1) }) })
	end
	local caughtText = Ui.text({ Name = "Words", TextSize = 34, Edge = 0, TextTransparency = 1, Text = "Caught! Back home you go..." })
	local dark = Ui.frame({
		Name = "Dark",
		BackgroundColor3 = Color3.fromRGB(20, 14, 32),
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = cover,
	}, { caughtText })

	local view = {}

	function view.place(layout: any)
		scale.Scale = layout.Scale
		caughtText.TextSize = 34 * layout.Scale
	end

	local bounce = Ui.bouncy(words)
	local current: string?, phews = nil, 0
	local function show(what: string?)
		move.Visible = what ~= nil
		if what then
			words.Text = WORDS[what]
			words.TextColor3 = Ui.color(if what == "Safe" or what == "Phew" then "Growth" else "Coin")
			bounce.push(if what == "Safe" then 0.8 else 1.35)
		end
	end

	function view.setDanger(danger: string?)
		if danger ~= current then
			current = danger
			phews += 1
			show(danger)
			edge.Visible = danger == "Move"
		end
	end

	-- That was close.
	function view.phew()
		if current == "Move" or current == "Stop" then
			return
		end
		phews += 1
		local mine = phews
		show("Phew")
		task.delay(ClientConfig.Alarm.PhewSeconds, function()
			if phews == mine then
				show(current)
			end
		end)
	end

	-- `heat` goes from 0, all is calm, to 1, he wakes up any moment.
	local fear, phase = 0, 0
	function view.setHeat(heat: number)
		if (fear > 0) ~= (heat > 0) then
			for _, side in glow do
				side.Visible = heat > 0
			end
		end
		fear = heat
	end
	RunService.PreRender:Connect(function(delta)
		if fear <= 0 then
			return
		end
		-- Breathes faster the worse it gets. The phase moves on by itself, so it never jumps.
		local Settings = ClientConfig.Alarm
		phase += delta * (Settings.BreathSlow + (Settings.BreathFast - Settings.BreathSlow) * fear)
		local breath = if GuiService.ReducedMotionEnabled then 0.5 else 0.5 + 0.5 * math.sin(phase * math.pi * 2)
		local clear = 1 - Settings.GlowStrength * fear * (0.6 + 0.4 * breath)
		for _, side in glow do
			side.BackgroundTransparency = clear
		end
	end)

	local fades = 0
	function view.caught()
		fades += 1
		local mine = fades
		local times = ClientConfig.Caught
		dark.Visible = true
		local function fade(seconds: number, hidden: number)
			local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			TweenService:Create(dark, info, { BackgroundTransparency = hidden }):Play()
			TweenService:Create(caughtText, info, { TextTransparency = hidden }):Play()
		end
		fade(times.FadeInSeconds, 0)
		task.delay(times.FadeInSeconds + times.HoldSeconds, function()
			if fades == mine then
				fade(times.FadeOutSeconds, 1)
			end
		end)
		task.delay(times.FadeInSeconds + times.HoldSeconds + times.FadeOutSeconds, function()
			if fades == mine then
				dark.Visible = false
				dark.BackgroundTransparency, caughtText.TextTransparency = 1, 1
			end
		end)
	end

	return view
end

return Alarm
