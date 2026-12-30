--!strict
-- Short messages that pop up and go away, and the ones about saving that stay as long as they matter.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Ui = require(script.Parent.Ui)

local Messages = {}

local SHOW_SECONDS = 2.4

-- The words for one refused action, or nothing when the player does not need to know. Someone else
-- being faster, or a hiccup in the connection, just quietly puts things back.
function Messages.forRefusal(reason: string, spot: number?): string?
	if reason == "Full" then
		return "Hands full! Feed your blob first"
	elseif reason == "Locked" and spot and LayoutConfig.Spots[spot] then
		for _, room in GameConfig.Rooms do
			if room.Id == LayoutConfig.Spots[spot].Room then
				return `{room.Name} opens at blob size {room.UnlockSize}`
			end
		end
	end
	return nil
end

function Messages.forSaving(status: any, problem: any): string?
	if status == "Practice" then
		if problem == "newer" then
			return "This server is old. Rejoin to keep your progress!"
		end
		return "Practice mode: this visit won't be saved"
	elseif status == "Ready" then
		return nil
	elseif problem == "locked" then
		return "Still saving your last visit... almost there!"
	end
	return "Waking up your blob..."
end

function Messages.new(parent: Instance)
	local scale = Ui.make("UIScale", {})
	local savingText = Ui.text({ Name = "Words", TextSize = 18, Text = "" })
	local saving = Ui.frame({
		Name = "Saving",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(440, 34),
		BackgroundTransparency = 0.15,
		Visible = false,
	}, { Ui.round(12), savingText })
	local popText = Ui.text({ Name = "Words", TextSize = 26, Edge = 3, Text = "" })
	local pop = Ui.make("Frame", {
		Name = "Pop",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 42),
		Size = UDim2.fromOffset(560, 36),
		BackgroundTransparency = 1,
		Visible = false,
	}, { popText })
	local holder = Ui.make("Frame", {
		Name = "Messages",
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(560, 78),
		BackgroundTransparency = 1,
		Parent = parent,
	}, { saving, pop, scale })

	local view = {}
	local latest = 0

	function view.place(layout: any)
		scale.Scale = layout.Scale
		-- Below the top bar and the noise meter.
		holder.Position = UDim2.new(0.5, 0, 0, 6 + math.ceil(86 * layout.Scale))
	end

	function view.pop(text: string)
		latest += 1
		local mine = latest
		popText.Text = text
		pop.Visible = true
		task.delay(SHOW_SECONDS, function()
			if latest == mine then
				pop.Visible = false
			end
		end)
	end

	local function updateSaving()
		local player = Players.LocalPlayer
		local text = Messages.forSaving(player:GetAttribute("SaveStatus"), player:GetAttribute("SaveProblem"))
		saving.Visible = text ~= nil
		savingText.Text = text or ""
		saving.BackgroundColor3 = Ui.color(
			if player:GetAttribute("SaveStatus") == "Practice" then "Drop" else "Ink"
		)
	end
	for _, name in { "SaveStatus", "SaveProblem" } do
		Players.LocalPlayer:GetAttributeChangedSignal(name):Connect(updateSaving)
	end
	updateSaving()

	return view
end

return Messages
