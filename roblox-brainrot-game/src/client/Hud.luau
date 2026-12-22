--!nonstrict
-- Always-visible UI: cash, shield timer, menu buttons, banners, tutorial slot and slap button.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Characters = require(Shared:WaitForChild("Characters"))
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))
local Effects = require(script.Parent.Effects)
local Sounds = require(script.Parent.Sounds)
local Store = require(script.Parent.Store)
local Theme = require(script.Parent.Theme)

local Hud = {}

local COLUMN = 296
local STACK = 340
local player = Players.LocalPlayer

function Hud.create(remotes, windows)
	local gui = Theme.screen("RotRushHud", 1)

	------------------------------------------------------------ left column
	local columnScale = Theme.new("UIScale", {})
	local column = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 6),
		Size = UDim2.fromOffset(COLUMN, 190),
		Parent = gui,
	}, {
		columnScale,
		Theme.new("UIListLayout", { Padding = UDim.new(0, 9), SortOrder = Enum.SortOrder.LayoutOrder }),
	})

	local cashHolder = Theme.new("Frame", {
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 66),
		Parent = column,
	})
	local cashScale = Theme.new("UIScale", {})
	local pill = Theme.new("Frame", {
		BackgroundColor3 = Theme.Green,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = cashHolder,
	}, { Theme.corner(18), Theme.border(4), Theme.gradient(), cashScale })
	local cashLabel = Theme.label({
		Text = "$0",
		Font = Theme.TitleFont,
		Stroke = 3,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(14, 12),
		Size = UDim2.new(1, -140, 0, 44),
		Parent = pill,
	})
	local collect = Theme.button({
		Name = "Collect",
		Text = "+$0",
		Color = Theme.Yellow,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, -2),
		Size = UDim2.fromOffset(110, 48),
		Parent = pill,
		OnClick = function()
			if Store.state.pending >= 1 then
				remotes.Collect:FireServer()
			end
		end,
	})

	local shield = Theme.new("Frame", {
		LayoutOrder = 2,
		BackgroundColor3 = Theme.Grey,
		Size = UDim2.new(1, 0, 0, 32),
		Parent = column,
	}, { Theme.corner(12), Theme.border(3), Theme.gradient() })
	local shieldLabel = Theme.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -16, 0.72, 0),
		Parent = shield,
	})

	local row = Theme.new("Frame", {
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		Size = UDim2.new(1, 0, 0, 68),
		Parent = column,
	}, {
		Theme.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local function menuButton(order, icon, caption, color, window)
		local item = Theme.button({
			Name = caption,
			Text = icon,
			Color = color,
			LayoutOrder = order,
			Size = UDim2.fromOffset(68, 68),
			TextBox = UDim2.new(1, -12, 0.5, 0),
			Parent = row,
			OnClick = window.toggle,
		})
		item.label.Position = UDim2.fromScale(0.5, 0.36)
		Theme.label({
			Text = caption,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -4),
			Size = UDim2.new(1, -4, 0, 18),
			Parent = item.button,
		})
		return item
	end
	menuButton(1, "🎒", "Rots", Theme.Orange, windows.inventory)
	menuButton(2, "📖", "Index", Theme.Blue, windows.index)
	local rebirthButton = menuButton(3, "🔁", "Rebirth", Theme.Pink, windows.rebirth)
	menuButton(4, "⚙️", "Settings", Theme.Grey, windows.settings)

	------------------------------------------------------------ top centre stack
	local stackScale = Theme.new("UIScale", {})
	local stack = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(STACK, 260),
		Parent = gui,
	}, {
		stackScale,
		Theme.new("UIListLayout", {
			Padding = UDim.new(0, 8),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	Hud.stack = stack

	local function banner(order, color, height)
		local scale = Theme.new("UIScale", {})
		local holder = Theme.new("Frame", {
			BackgroundTransparency = 1,
			Visible = false,
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, height),
			Parent = stack,
		})
		local label = Theme.label({
			Font = Theme.TitleFont,
			Stroke = 3,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.52),
			Size = UDim2.new(1, -20, 0.68, 0),
		})
		local face = Theme.new("Frame", {
			BackgroundColor3 = color,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			Parent = holder,
		}, { Theme.corner(16), Theme.border(4), Theme.gradient(), scale, label })
		return { holder = holder, face = face, label = label, scale = scale }
	end
	local eventBanner = banner(1, Theme.Yellow, 48)
	local carryBanner = banner(2, Theme.Red, 52)

	------------------------------------------------------------ slap button
	local slapScale = Theme.new("UIScale", {})
	local slapHolder = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Size = UDim2.fromOffset(100, 100),
		Parent = gui,
	}, { slapScale })
	local nextSlap = 0
	local slapButton
	local function slap()
		local now = os.clock()
		if now < nextSlap or player:GetAttribute("Stunned") then
			return
		end
		nextSlap = now + Config.SlapCooldown
		remotes.Slap:FireServer()
		Effects.swing()
		slapButton.button.BackgroundColor3 = Theme.Grey
		Theme.tween(slapButton.button, Config.SlapCooldown, { BackgroundColor3 = Theme.Red }, Enum.EasingStyle.Linear)
		Theme.pop(slapButton.scale, 0.75)
	end
	slapButton = Theme.button({
		Name = "Slap",
		Text = "🖐️",
		Color = Theme.Red,
		Corner = 50,
		Size = UDim2.fromScale(1, 1),
		TextBox = UDim2.fromScale(0.6, 0.46),
		Parent = slapHolder,
		OnClick = slap,
	})
	slapButton.label.Position = UDim2.fromScale(0.5, 0.36)
	local slapCaption = Theme.label({
		Text = "SLAP",
		Font = Theme.TitleFont,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.new(0.8, 0, 0, 24),
		Parent = slapButton.button,
	})
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		-- Q, because the server's Sell prompt is held with F.
		if input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonR2 then
			slap()
		end
	end)

	------------------------------------------------------------ responsive placement
	local function place()
		local width, height = gui.AbsoluteSize.X, gui.AbsoluteSize.Y
		if width < 2 or height < 2 then
			return
		end
		local scale = Theme.hudScale(width, height)
		columnScale.Scale = scale
		stackScale.Scale = scale

		local columnRight = 10 + COLUMN * scale + 10
		local stackWidth = STACK * scale
		if width / 2 - stackWidth / 2 >= columnRight then
			stack.Position = UDim2.new(0.5, 0, 0, 8)
		elseif width - columnRight >= stackWidth + 8 then
			stack.Position = UDim2.fromOffset((columnRight + width) / 2, 8)
		else
			stack.Position = UDim2.new(0.5, 0, 0, 14 + 190 * scale)
		end

		-- Sit left of the default jump button, whose size depends on the smaller screen axis.
		if UserInputService.TouchEnabled then
			column.AnchorPoint = Vector2.zero
			column.Position = UDim2.fromOffset(10, 6)
			slapScale.Scale = math.max(scale, 0.75)
			slapHolder.Position = if math.min(width, height) <= 500
				then UDim2.new(1, -110, 1, -18)
				else UDim2.new(1, -190, 1, -90)
		else
			-- Desktop chat owns the top left; with no thumbstick the bottom left is free.
			column.AnchorPoint = Vector2.new(0, 1)
			column.Position = UDim2.new(0, 14, 1, -18)
			stack.Position = UDim2.new(0.5, 0, 0, 8)
			slapScale.Scale = scale
			slapHolder.Position = UDim2.new(1, -24, 1, -24)
		end
	end
	local function captions()
		local last = UserInputService:GetLastInputType()
		local touch = last == Enum.UserInputType.Touch
		local gamepad = last.Name:sub(1, 7) == "Gamepad"
		slapCaption.Text = if touch then "SLAP" elseif gamepad then "SLAP [R2]" else "SLAP [Q]"
	end
	Theme.onResize(gui, place)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(place)
	UserInputService.LastInputTypeChanged:Connect(captions)
	captions()

	------------------------------------------------------------ cash
	local shown = 0

	local function floatAmount(amount)
		local label = Theme.label({
			Text = "+$" .. Format.short(amount),
			Font = Theme.TitleFont,
			TextColor3 = Theme.Green,
			Stroke = 3,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(18, 30),
			Size = UDim2.fromOffset(200, 36),
			ZIndex = 5,
			Parent = cashHolder,
		})
		Theme.tween(label, 0.9, { Position = UDim2.fromOffset(18, 84), TextTransparency = 1 })
		Theme.tween(label:FindFirstChildOfClass("UIStroke"), 0.9, { Transparency = 1 })
		task.delay(0.95, function()
			label:Destroy()
		end)
	end

	Store.onChange(function(new, old, first)
		collect.setText("+$" .. Format.short(new.pending))
		collect.setColor(if new.pending >= 1 then Theme.Yellow else Theme.Grey)
		rebirthButton.setColor(if new.cash >= new.rebirthCost then Theme.Pink else Color3.fromRGB(170, 90, 150))
		if first then
			shown = new.cash
			cashLabel.Text = "$" .. Format.short(shown)
		elseif new.cash > old.cash then
			Theme.pop(cashScale, 1.1)
			floatAmount(new.cash - old.cash)
		end
		if new.carrying and not old.carrying then
			Sounds.jingle({ 1.6, 1.2, 1.6, 1.2 }, 0.1)
			Theme.pop(carryBanner.scale, 0.4)
		end
	end)

	------------------------------------------------------------ events
	local eventId, eventEnds = nil, 0

	function Hud.setEvent(id, endsAt)
		id = if type(id) == "string" and id ~= "" then id else nil
		local info = nil
		for _, event in Config.Events do
			if event.id == id then
				info = event
			end
		end
		eventEnds = if type(endsAt) == "number" then endsAt else 0
		if not info then
			eventId = nil
			return
		end
		if eventId ~= id then
			eventId = id
			Hud.eventTitle = info.title
			Theme.pop(eventBanner.scale, 0.3)
			Effects.shake(0.4)
			Sounds.jingle({ 1, 1.5, 1, 1.5, 2 }, 0.1)
		end
	end

	------------------------------------------------------------ per-frame text
	local sinceSlow = 1
	RunService.RenderStepped:Connect(function(dt)
		local target = Store.state.cash
		if shown ~= target then
			shown += (target - shown) * (1 - math.exp(-9 * dt))
			if math.abs(target - shown) < math.max(0.5, target * 0.0005) then
				shown = target
			end
			local text = "$" .. Format.short(math.floor(shown))
			if cashLabel.Text ~= text then
				cashLabel.Text = text
			end
		end

		local pulse = 1 + math.sin(os.clock() * 8) * 0.035
		eventBanner.face.Rotation = math.sin(os.clock() * 4) * 1.2
		carryBanner.face.Rotation = (pulse - 1) * 50

		sinceSlow += dt
		if sinceSlow < 0.15 then
			return
		end
		sinceSlow = 0

		local state = Store.state
		local now = workspace:GetServerTimeNow()
		if not Store.ready then
			shieldLabel.Text = "Loading..."
		elseif state.lockedUntil > now then
			shieldLabel.Text = "🛡️ SHIELD UP " .. Format.time(math.ceil(state.lockedUntil - now))
			shield.BackgroundColor3 = Theme.Blue
		elseif state.lockReadyAt > now then
			shieldLabel.Text = "🔋 RECHARGING " .. Format.time(math.ceil(state.lockReadyAt - now))
			shield.BackgroundColor3 = Theme.Orange
		else
			shieldLabel.Text = "🔓 BASE OPEN! HIT YOUR LOCK PAD"
			shield.BackgroundColor3 = Theme.Red
		end

		local eventOn = eventId ~= nil and eventEnds > now
		eventBanner.holder.Visible = eventOn
		if eventOn then
			eventBanner.label.Text = Hud.eventTitle .. "  " .. Format.time(math.ceil(eventEnds - now))
		end

		local stunned = player:GetAttribute("Stunned")
		if state.carrying then
			local info = Characters.ById[state.carrying]
			local name = if info then info.name else state.carrying
			carryBanner.label.Text = "RUN HOME WITH " .. string.upper(name) .. "!"
			carryBanner.holder.Visible = true
		elseif stunned then
			carryBanner.label.Text = "BONKED! 😵"
			carryBanner.holder.Visible = true
		else
			carryBanner.holder.Visible = false
		end
	end)

	return Hud
end

return Hud
