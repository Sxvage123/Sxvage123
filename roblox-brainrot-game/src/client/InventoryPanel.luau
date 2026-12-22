--!nonstrict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Characters = require(Shared:WaitForChild("Characters"))
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))
local Store = require(script.Parent.Store)
local Theme = require(script.Parent.Theme)
local Viewport = require(script.Parent.Viewport)
local Window = require(script.Parent.Window)

local InventoryPanel = {}

local function incomeOf(item, rebirths)
	local info = Characters.ById[item.id]
	local mutation = Config.Mutations[item.mutation] or Config.Mutations.Normal
	return if info then info.income * mutation.multiplier * (1 + rebirths * Config.RebirthIncomeBonus) else 0
end

function InventoryPanel.create(sellRemote)
	local cards = {} -- [slot string] = { key, frame, income }
	local window
	local scroll, resize
	local askSell

	local summary

	local function buildCard(slot, item)
		local info = item and Characters.ById[item.id]
		local rarity = info and Config.Rarities[info.rarity]
		local mutation = item and Config.Mutations[item.mutation]
		local frame = Theme.new("Frame", {
			LayoutOrder = tonumber(slot) or 0,
			BackgroundColor3 = if rarity then rarity.color:Lerp(Theme.Ink, 0.45) else Theme.Ink,
			BackgroundTransparency = if item then 0 else 0.5,
			Parent = scroll,
		}, { Theme.corner(14), Theme.border(3, if mutation and mutation.color then mutation.color else Theme.Ink) })
		if not item then
			Theme.label({
				Text = "EMPTY",
				TextTransparency = 0.4,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(1, -30, 0, 26),
				Parent = frame,
			})
			return { frame = frame }
		end

		Viewport.create({
			Position = UDim2.fromOffset(6, 4),
			Size = UDim2.new(1, -12, 0, 92),
			Parent = frame,
		}, item.id, item.mutation)
		if item.mutation ~= "Normal" then
			Theme.label({
				Text = string.upper(item.mutation),
				Font = Theme.TitleFont,
				TextColor3 = if mutation and mutation.color then mutation.color else Theme.White,
				Position = UDim2.fromOffset(6, 5),
				Size = UDim2.new(1, -12, 0, 18),
				ZIndex = 3,
				Parent = frame,
			})
		end
		Theme.label({
			Text = if info then info.name else item.id,
			Position = UDim2.fromOffset(6, 96),
			Size = UDim2.new(1, -12, 0, 24),
			Parent = frame,
		})
		local income = Theme.label({
			TextColor3 = Theme.Green,
			Position = UDim2.fromOffset(6, 121),
			Size = UDim2.new(1, -12, 0, 20),
			Parent = frame,
		})
		Theme.button({
			Text = "SELL",
			Color = Theme.Red,
			Corner = 10,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -10),
			Size = UDim2.new(1, -20, 0, 48),
			Parent = frame,
			OnClick = function()
				askSell(slot, item)
			end,
		})
		return { frame = frame, income = income }
	end

	local function refresh()
		if not window.isOpen then
			return
		end
		local state = Store.state
		local total = 0
		local slotCount = state.slots
		for slot in state.inventory do
			slotCount = math.max(slotCount, tonumber(slot) or 0)
		end
		for index = 1, slotCount do
			local slot = tostring(index)
			local item = state.inventory[slot]
			local key = if item then item.id .. "/" .. item.mutation else "empty"
			local card = cards[slot]
			if not card or card.key ~= key then
				if card then
					card.frame:Destroy()
				end
				card = buildCard(slot, item)
				card.key = key
				cards[slot] = card
			end
			if item and card.income then
				local income = incomeOf(item, state.rebirths)
				total += income
				card.income.Text = "$" .. Format.short(income) .. "/s"
			end
		end
		for slot, card in cards do
			if (tonumber(slot) or 0) > slotCount then
				card.frame:Destroy()
				cards[slot] = nil
			end
		end
		summary.Text = string.format(
			"%d/%d pedestals   •   $%s per second",
			Store.count(state.inventory),
			state.slots,
			Format.short(total)
		)
		resize(slotCount)
	end

	window = Window.create("MY BRAINROTS", Theme.Orange, refresh)
	summary = Theme.label({
		Size = UDim2.new(1, 0, 0, 26),
		Parent = window.body,
	})
	scroll, resize = Window.grid(window, 34, 144, 204)
	window.relayout = refresh

	-- Confirmation
	local pending = nil
	local shade = Theme.new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		Active = true,
		Visible = false,
		BackgroundColor3 = Theme.Ink,
		BackgroundTransparency = 0.3,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 10,
		Parent = window.frame,
	}, { Theme.corner(22) })
	local boxScale = Theme.new("UIScale", {})
	local box = Theme.new("Frame", {
		Active = true,
		BackgroundColor3 = Theme.Panel,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(380, 220),
		Parent = shade,
	}, { Theme.corner(20), Theme.border(5, Theme.Yellow), boxScale })
	local question = Theme.label({
		TextSize = 25,
		Position = UDim2.fromOffset(16, 14),
		Size = UDim2.new(1, -32, 0, 110),
		Parent = box,
	})
	Theme.button({
		Text = "KEEP",
		Color = Theme.Blue,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 18, 1, -20),
		Size = UDim2.new(0.5, -27, 0, 62),
		Parent = box,
		OnClick = function()
			shade.Visible = false
			pending = nil
		end,
	})
	Theme.button({
		Text = "SELL IT",
		Color = Theme.Red,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -18, 1, -20),
		Size = UDim2.new(0.5, -27, 0, 62),
		Parent = box,
		OnClick = function()
			local request = pending
			pending = nil
			shade.Visible = false
			if not request then
				return
			end
			-- The slot may have been stolen or refilled while the dialog was open.
			local item = Store.state.inventory[request.slot]
			local slotIndex = tonumber(request.slot)
			if slotIndex and item and item.id == request.id and item.mutation == request.mutation then
				sellRemote:FireServer(slotIndex)
			end
		end,
	})

	askSell = function(slot, item)
		local info = Characters.ById[item.id]
		pending = { slot = slot, id = item.id, mutation = item.mutation }
		local value = if info then math.floor(info.price * Config.SellFraction) else 0
		question.Text = string.format(
			"Sell %s%s for $%s?\nNo take-backs!",
			if item.mutation ~= "Normal" then item.mutation .. " " else "",
			if info then info.name else item.id,
			Format.short(value)
		)
		shade.Visible = true
		Theme.pop(boxScale, 0.6)
	end

	window.frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if not window.frame.Visible then
			shade.Visible = false
			pending = nil
		end
	end)
	Store.onChange(function(new)
		if pending then
			local item = new.inventory[pending.slot]
			if not item or item.id ~= pending.id or item.mutation ~= pending.mutation then
				pending = nil
				shade.Visible = false
			end
		end
		refresh()
	end)
	return window
end

return InventoryPanel
