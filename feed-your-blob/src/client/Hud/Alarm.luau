--!strict
-- The two things that must be impossible to miss: "MOVE!" or "STOP!" when the hand is coming for you, and the
-- fade to dark when it got you. Whoever hides while he is awake sees "SAFE!".
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local Ui = require(script.Parent.Ui)

local Alarm = {}

local WORDS = { Move = "MOVE!", Stop = "STOP!", Safe = "SAFE!" }

function Alarm.new(parent: Instance, playerGui: Instance)
	local scale = Ui.make("UIScale", {})
	local words = Ui.text({ Name = "Words", TextSize = 54, Edge = 5, TextColor3 = Ui.color("Coin"), Text = "MOVE!" })
	local move = Ui.make("Frame", {
		Name = "Move",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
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

	function view.setDanger(danger: string?)
		move.Visible = danger ~= nil
		edge.Visible = danger == "Move"
		words.Text = WORDS[danger or "Move"]
		words.TextColor3 = Ui.color(if danger == "Safe" then "Growth" else "Coin")
	end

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
