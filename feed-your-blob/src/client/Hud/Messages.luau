--!strict
-- Short messages that pop up and go away, and the ones about saving that stay as long as they matter.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Format = require(ReplicatedStorage.Shared.Logic.Format)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Ui = require(script.Parent.Ui)

local Messages = {}

local SHOW_SECONDS = 2.4
local PURCHASE_REFUSED: { [string]: string } = {
	NotSaving = "Shop is closed in practice mode",
	Owned = "You already have this!",
	Awake = "He is already awake!",
	Lullaby = "Shh! He is fast asleep",
	Cooldown = "He was just woken up!",
	NobodyIn = "Nobody is in the kitchen!",
}

-- The words for one refused action, or nothing when the player does not need to know. Someone else
-- being faster, or a hiccup in the connection, just quietly puts things back. For "Poor", `spot` is
-- how many coins are missing.
function Messages.forRefusal(request: string, reason: string, spot: number?): string?
	if reason == "Full" then
		return "Hands full! Feed your blob first"
	elseif reason == "Locked" and spot and LayoutConfig.Spots[spot] then
		for _, room in GameConfig.Rooms do
			if room.Id == LayoutConfig.Spots[spot].Room then
				return `{room.Name} opens at blob size {room.UnlockSize}`
			end
		end
	end
	if reason == "Poor" then
		return if spot then `Need {Format.short(spot)} more coins` else "Not enough coins yet"
	elseif request == "BreakOut" and reason == "TooFar" then
		return "Go to your blob first!"
	elseif reason == "HandsFull" then
		return "Feed your blob first!"
	elseif request == "Purchase" then
		return PURCHASE_REFUSED[reason]
	end
	return nil
end

-- Something paid with Robux arrived.
function Messages.forBought(item: string, isWaiting: boolean): string
	if not isWaiting then
		return "Thank you! Have fun!"
	end
	return if item == "Lullaby" then "Your lullaby is next!" else "Saved! He wakes up soon"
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
	local pop = Ui.frame({
		Name = "Pop",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 42),
		Size = UDim2.fromOffset(560, 36),
		BackgroundTransparency = 1,
		Visible = false,
	}, { Ui.round(14), popText })
	local holder = Ui.make("Frame", {
		Name = "Messages",
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(560, 78),
		BackgroundTransparency = 1,
		Parent = parent,
	}, { saving, pop, scale })

	local bounce = Ui.bouncy(pop)

	local view = {}
	local latest = 0
	local waiting: { string } = {}
	local isOver = false

	-- With a window open, messages cover its title instead of floating over what is inside. What was
	-- said before is old news by then.
	function view.setOver(y: number?)
		pop.BackgroundTransparency = if y then 0 else 1
		pop.Position = if y
			then UDim2.new(0.5, 0, 0, (y - holder.Position.Y.Offset) / scale.Scale - 18)
			else UDim2.new(0.5, 0, 0, 42)
		if y and not isOver then
			latest += 1
			table.clear(waiting)
			pop.Visible = false
		end
		isOver = y ~= nil
	end

	function view.place(layout: any)
		scale.Scale = layout.Scale
		-- Below the top bar and the noise meter.
		holder.Position = UDim2.new(0.5, 0, 0, 6 + math.ceil(86 * layout.Scale))
	end

	local function show(text: string)
		latest += 1
		local mine = latest
		popText.Text = text
		pop.Visible = true
		bounce.push(0.7)
		task.delay(SHOW_SECONDS, function()
			if latest == mine then
				local after = table.remove(waiting, 1)
				if after then
					show(after)
				else
					pop.Visible = false
				end
			end
		end)
	end

	-- Shows this right now, whatever was there before.
	function view.pop(text: string)
		table.clear(waiting)
		show(text)
	end

	-- Waits for its turn.
	function view.popNext(text: string)
		if pop.Visible then
			table.insert(waiting, text)
		else
			show(text)
		end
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
