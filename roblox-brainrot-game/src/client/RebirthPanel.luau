--!nonstrict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))
local Store = require(script.Parent.Store)
local Theme = require(script.Parent.Theme)
local Window = require(script.Parent.Window)

local RebirthPanel = {}

function RebirthPanel.create(rebirthRemote)
	local window, perks, progress, button
	local armedUntil = 0

	local function refresh()
		if not window.isOpen then
			return
		end
		local state = Store.state
		local bonus = Config.RebirthIncomeBonus * 100
		local slotLine = if state.slots < Config.MaxSlots
			then string.format("Pedestals: %d  →  %d", state.slots, math.min(state.slots + Config.SlotsPerRebirth, Config.MaxSlots))
			else string.format("Pedestals: %d (MAX)", state.slots)
		perks.Text = string.format(
			"Rebirth %d  →  %d\nIncome bonus: +%d%%  →  +%d%%\n%s",
			state.rebirths,
			state.rebirths + 1,
			state.rebirths * bonus,
			(state.rebirths + 1) * bonus,
			slotLine
		)
		local cost = math.max(state.rebirthCost, 1)
		progress.set(
			state.cash / cost,
			string.format("$%s / $%s", Format.short(state.cash), Format.short(cost))
		)
		local affordable = state.cash >= cost
		button.setEnabled(affordable)
		button.setText(
			if not affordable then "NEED MORE CASH" elseif os.clock() < armedUntil then "SURE? TAP AGAIN!" else "REBIRTH!"
		)
	end

	window = Window.create("REBIRTH", Theme.Pink, function()
		armedUntil = 0
		refresh()
	end)
	perks = Theme.label({
		TextSize = 25,
		Size = UDim2.new(1, 0, 0, 108),
		Parent = window.body,
	})
	progress = Theme.bar({
		Position = UDim2.fromOffset(0, 118),
		Size = UDim2.new(1, 0, 0, 46),
		Parent = window.body,
	}, Theme.Green)
	Theme.label({
		Text = "Resets your cash and brainrots. You keep your index!",
		TextSize = 20,
		TextColor3 = Theme.Yellow,
		Position = UDim2.fromOffset(0, 174),
		Size = UDim2.new(1, 0, 0, 52),
		Parent = window.body,
	})
	button = Theme.button({
		Text = "REBIRTH!",
		Color = Theme.Pink,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.new(0.8, 0, 0, 78),
		Parent = window.body,
		OnClick = function()
			if os.clock() < armedUntil then
				armedUntil = 0
				rebirthRemote:FireServer()
				window.close()
			else
				armedUntil = os.clock() + 4
				refresh()
				task.delay(4.05, refresh)
			end
		end,
	})
	Store.onChange(refresh)
	return window
end

return RebirthPanel
