--!strict
-- Top middle: coins, how close the blob is to its next size, and the noise meter.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actions = require(script.Parent.Parent.Actions)
local BlobConfig = require(ReplicatedStorage.Shared.Config.BlobConfig)
local Economy = require(ReplicatedStorage.Shared.Logic.Economy)
local Format = require(ReplicatedStorage.Shared.Logic.Format)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HudLayout = require(script.Parent.HudLayout)
local State = require(script.Parent.Parent.State)
local Ui = require(script.Parent.Ui)

local TopBar = {}

local WIDTH = HudLayout.TopWidth
local COINS_WIDTH = 164

function TopBar.new(parent: Instance)
	local coins = Ui.text({
		Name = "Coins",
		Position = UDim2.fromOffset(42, 3),
		Size = UDim2.new(1, -50, 0, 24),
		TextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "0",
	})
	local income = Ui.text({
		Name = "Income",
		Position = UDim2.fromOffset(43, 26),
		Size = UDim2.new(1, -50, 0, 16),
		TextSize = 15,
		TextColor3 = Ui.color("Coin"),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		Edge = 1.5,
	})
	local trophies = Ui.text({
		Name = "Trophies",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 26),
		Size = UDim2.new(0.5, 0, 0, 16),
		TextSize = 15,
		TextColor3 = Ui.color("Trophy"),
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		Visible = false,
		Edge = 1.5,
	})
	local coinPill = Ui.frame({
		Name = "CoinPill",
		BackgroundTransparency = 0.25,
		Size = UDim2.fromOffset(COINS_WIDTH, 46),
	}, {
		Ui.round(14),
		Ui.coin(28, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0) }),
		coins,
		income,
		trophies,
	})

	local fill = Ui.frame({
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Ui.color("Growth"),
	}, { Ui.round(10) })
	local size = Ui.text({
		Name = "Size",
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(0.44, -12, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextSize = 21,
		Text = "",
	})
	local toGo = Ui.text({
		Name = "ToGo",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 0),
		Size = UDim2.new(0.56, -12, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextSize = 17,
		Text = "",
	})
	local bar = Ui.frame({
		Name = "Bar",
		Position = UDim2.fromOffset(COINS_WIDTH + 8, 0),
		Size = UDim2.fromOffset(WIDTH - COINS_WIDTH - 8, 46),
		BackgroundTransparency = 0.25,
	}, {
		Ui.round(14),
		Ui.make("Frame", {
			Name = "Track",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(5, 5),
			Size = UDim2.new(1, -10, 1, -10),
		}, { fill }),
		size,
		toGo,
	})

	local noiseFill = Ui.frame({ Name = "Fill", Size = UDim2.fromScale(0, 1) }, { Ui.round(6) })
	local noiseText = Ui.text({
		Name = "Words",
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -24, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextSize = 16,
		Text = "",
	})
	local stir = GameConfig.Noise.StirAt / GameConfig.Noise.Max
	-- Past this line the giant starts to stir.
	local stirLine = Ui.frame({
		Name = "StirLine",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(stir, 0),
		Size = UDim2.new(0, 3, 1, 0),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.4,
	})
	local noise = Ui.frame({
		Name = "Noise",
		Visible = false,
		BackgroundTransparency = 0.25,
		Position = UDim2.fromOffset(0, 52),
		Size = UDim2.fromOffset(WIDTH, 26),
	}, {
		Ui.round(10),
		Ui.make("Frame", {
			Name = "Track",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(4, 4),
			Size = UDim2.new(1, -8, 1, -8),
		}, { noiseFill }),
		stirLine,
		noiseText,
	})

	local scale = Ui.make("UIScale", {})
	local holder = Ui.make("Frame", {
		Name = "TopBar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 6),
		Size = UDim2.fromOffset(WIDTH, 78),
		BackgroundTransparency = 1,
		Parent = parent,
	}, { coinPill, bar, noise, scale })

	local view = {}

	function view.place(layout: any)
		scale.Scale = layout.Scale
	end

	function view.setQuiet(on: boolean)
		holder.Visible = not on
	end

	function view.tick()
		local text = Format.short(math.floor(Actions.purse()))
		if coins.Text ~= text then
			coins.Text = text
		end
	end

	function view.update()
		local me = State.me
		if not me then
			return
		end
		view.tick()
		income.Text = `+{Format.short(me.Income)}/sec`
		trophies.Visible = me.Trophies > 0
		trophies.Text = `🏆{me.Trophies}`
		local now = Economy.sizeFor(me.Growth)
		local progress = Economy.progress(me.Growth)
		local after = BlobConfig.Sizes[now + 1]
		size.Text = `Size {now}`
		toGo.Text = if after then `{Format.short(math.ceil(after.Growth - me.Growth))} to go` else "BREAK OUT!"
		-- A sliver always shows, so an empty bar still reads as a bar.
		fill.Size = UDim2.fromScale(if after then math.max(0.08, progress) else 1, 1)
	end

	-- The noise meter. Hidden outside the house, except while he is awake: then everyone should know.
	function view.updateNoise(inside: boolean)
		local giant = State.giant
		local awake = giant.Phase == "Awake"
		noise.Visible = inside or awake
		if not noise.Visible then
			return
		end
		local left = if giant.Ends then giant.Ends - workspace:GetServerTimeNow() else 0
		local level, color = State.noise / GameConfig.Noise.Max, "NoiseLow"
		local words
		if awake then
			-- Now the bar shows how long he stays awake.
			level, color = left / GameConfig.Giant.AwakeSeconds, "NoiseHigh"
			words = if inside then `HE'S AWAKE! Dodge his hand! {math.max(0, math.ceil(left))}` else "The giant is awake! Wait here"
		elseif left > 0 then
			level, color = 1, "Asleep"
			words = `Deep sleep: be as loud as you like! {math.ceil(left)}`
		elseif giant.Phase == "Stirring" then
			color = "NoiseMid"
			words = "He's stirring... SNEAK!"
		else
			words = if level > 0.25 then "Snoring... not too loud" else "Zzz... he's asleep"
		end
		level = math.clamp(level, 0, 1)
		noiseFill.Visible = level > 0.02
		noiseFill.BackgroundColor3 = Ui.color(color)
		noiseFill.Size = UDim2.fromScale(level, 1)
		stirLine.Visible = giant.Phase ~= "Awake" and left <= 0
		if noiseText.Text ~= words then
			noiseText.Text = words
		end
	end

	return view
end

return TopBar
