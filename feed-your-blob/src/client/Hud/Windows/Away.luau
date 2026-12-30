--!strict
-- "Welcome back!" and what the blob earned in the meantime. The coins are already paid.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Economy = require(ReplicatedStorage.Shared.Logic.Economy)
local Format = require(ReplicatedStorage.Shared.Logic.Format)
local Picture = require(script.Parent.Parent.Picture)
local State = require(script.Parent.Parent.Parent.State)
local Ui = require(script.Parent.Parent.Ui)

local Away = {}

local WIDTH, HEIGHT = 520, 344

function Away.build(parent: Instance, close: () -> ())
	local frame = Ui.frame({
		Name = "Blob",
		Position = UDim2.fromOffset(16, 6),
		Size = UDim2.fromOffset(180, 196),
		BackgroundColor3 = Ui.color("Empty"),
		Parent = parent,
	}, { Ui.round(18), Ui.outline(3) })
	Ui.coin(58, { Position = UDim2.fromOffset(246, 72), Parent = parent })
	local amount = Ui.text({
		Name = "Amount",
		Position = UDim2.fromOffset(288, 42),
		Size = UDim2.fromOffset(222, 60),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Ui.color("Coin"),
		TextSize = 50,
		Edge = 4,
		Text = "",
		Parent = parent,
	})
	Ui.text({
		Name = "Why",
		Position = UDim2.fromOffset(206, 114),
		Size = UDim2.fromOffset(304, 24),
		TextColor3 = Ui.color("Ink"),
		TextSize = 21,
		Edge = 0,
		Text = "Your blob earned coins!",
		Parent = parent,
	})
	local tip = Ui.text({
		Name = "Tip",
		Position = UDim2.fromOffset(206, 150),
		Size = UDim2.fromOffset(304, 22),
		TextColor3 = Ui.color("Quiet"),
		TextSize = 18,
		Edge = 0,
		Text = "",
		Parent = parent,
	})
	local yay = Ui.button({
		Name = "Yay",
		Position = UDim2.fromOffset(16, 218),
		Size = UDim2.new(1, -32, 0, 62),
		Text = "YAY!",
		TextSize = 32,
		Color = "Feed",
		Parent = parent,
	}, close)

	local content = { Width = WIDTH, Height = HEIGHT }
	local drawn = false

	function content.title(): string
		return "Welcome back!"
	end

	function content.update()
		local me = State.me
		if not me or not me.Away then
			return
		end
		if not drawn then
			drawn = true
			Picture.blob(me.Form).Parent = frame
		end
		amount.Text = `+{Format.short(me.Away.Coins)}`
		-- Earning stopped before they came back, and there is something they can do about it.
		local canGrow = Economy.upgradeCost("BiggerPen", me.Upgrades.BiggerPen) ~= nil
		tip.Text = if me.Away.Full and canGrow then "Bigger pen: earn for longer" else ""
	end

	function content.focus(): GuiObject?
		return yay.Button
	end

	return content
end

return Away
