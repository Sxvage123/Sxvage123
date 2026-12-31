--!strict
-- ResourceBar: one row with a label, an animated bar and "current/maximum".
-- Used for both health and stamina.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local HUDConfig = require(Shared.Config.HUDConfig)
local MathUtils = require(Shared.Utilities.MathUtils)

export type ResourceBarOptions = {
	Name: string,
	Label: string,
	Height: number,
	LayoutOrder: number,
	PrimaryColor: Color3,
	HighlightColor: Color3,
	-- Show a slowly shrinking strip after a loss (used for damage).
	HasTrail: boolean,
	-- "Up" shows 1 while 0.2 health is left. "Down" never promises too much.
	Rounding: "Up" | "Down",
}

export type ResourceBar = {
	Root: Frame,
	SetValue: (value: number, maximum: number) -> (),
	SetColors: (primary: Color3, highlight: Color3) -> (),
	SetPulsing: (isPulsing: boolean) -> (),
	-- Jumps to the value without animation, for example after a respawn.
	Snap: () -> (),
	Update: (deltaTime: number) -> (),
}

local LABEL_WIDTH = 38
local VALUE_WIDTH = 66
local ROW_GAP = 8
local TEXT_SIZE = 13

local ResourceBar = {}

local function addCorner(parent: GuiObject)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, HUDConfig.Layout.CornerRadius - 2)
	corner.Parent = parent
end

local function createText(name: string, text: string, color: Color3, alignment: Enum.TextXAlignment): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Font = HUDConfig.Fonts.Bold
	label.Text = text
	label.TextColor3 = color
	label.TextSize = TEXT_SIZE
	label.TextXAlignment = alignment
	return label
end

local function createFill(name: string, color: Color3, zIndex: number, parent: Instance): Frame
	local fill = Instance.new("Frame")
	fill.Name = name
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(1, 1)
	fill.ZIndex = zIndex
	addCorner(fill)
	fill.Parent = parent
	return fill
end

function ResourceBar.Create(parent: Instance, options: ResourceBarOptions): ResourceBar
	local colors = HUDConfig.Colors

	local root = Instance.new("Frame")
	root.Name = options.Name
	root.BackgroundTransparency = 1
	root.LayoutOrder = options.LayoutOrder
	root.Size = UDim2.new(1, 0, 0, math.max(options.Height, TEXT_SIZE + 3))

	local label = createText("Label", options.Label, colors.SecondaryText, Enum.TextXAlignment.Left)
	label.Size = UDim2.new(0, LABEL_WIDTH, 1, 0)
	label.Parent = root

	local valueText = createText("Value", "", colors.PrimaryText, Enum.TextXAlignment.Right)
	valueText.AnchorPoint = Vector2.new(1, 0)
	valueText.Position = UDim2.fromScale(1, 0)
	valueText.Size = UDim2.new(0, VALUE_WIDTH, 1, 0)
	valueText.Parent = root

	local track = Instance.new("Frame")
	track.Name = "Track"
	track.AnchorPoint = Vector2.new(0, 0.5)
	track.BackgroundColor3 = colors.Background
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Position = UDim2.new(0, LABEL_WIDTH + ROW_GAP, 0.5, 0)
	track.Size = UDim2.new(1, -(LABEL_WIDTH + VALUE_WIDTH + 2 * ROW_GAP), 0, options.Height)
	addCorner(track)
	track.Parent = root

	local stroke = Instance.new("UIStroke")
	stroke.Color = colors.PanelBorder
	stroke.Thickness = 1
	stroke.Parent = track

	local trail: Frame? = nil
	if options.HasTrail then
		local trailFrame = createFill("Trail", colors.PrimaryText, 1, track)
		trailFrame.BackgroundTransparency = 0.25
		trail = trailFrame
	end
	local fill = createFill("Fill", Color3.new(1, 1, 1), 2, track)
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(options.PrimaryColor, options.HighlightColor)
	gradient.Parent = fill

	local targetFraction = 1
	local shownFraction = 1
	local trailFraction = 1
	local trailDelay = 0
	local isPulsing = false
	local pulseTime = 0
	local primaryColor = options.PrimaryColor

	local function applySizes()
		fill.Size = UDim2.fromScale(shownFraction, 1)
		-- A rounded frame without width would still draw a thin line.
		fill.Visible = shownFraction > 0.002
		if trail ~= nil then
			trail.Size = UDim2.fromScale(trailFraction, 1)
			trail.Visible = trailFraction > shownFraction + 0.002
		end
	end

	local bar: ResourceBar = {
		Root = root,

		SetValue = function(value: number, maximum: number)
			local safeMaximum = math.max(maximum, 1)
			local fraction = MathUtils.Clamp01(value / safeMaximum)
			if fraction < targetFraction - 1e-4 then
				trailDelay = HUDConfig.Bars.TrailDelay
			end
			targetFraction = fraction
			local rounded = if options.Rounding == "Up" then math.ceil(value) else math.floor(value + 1e-3)
			local text = string.format("%d/%d", math.max(rounded, 0), math.floor(safeMaximum + 0.5))
			if valueText.Text ~= text then
				valueText.Text = text
			end
		end,

		SetColors = function(primary: Color3, highlight: Color3)
			if primary ~= primaryColor then
				primaryColor = primary
				gradient.Color = ColorSequence.new(primary, highlight)
			end
		end,

		SetPulsing = function(shouldPulse: boolean)
			if shouldPulse ~= isPulsing then
				isPulsing = shouldPulse
				pulseTime = 0
				fill.BackgroundTransparency = 0
			end
		end,

		Snap = function()
			shownFraction = targetFraction
			trailFraction = targetFraction
			trailDelay = 0
			applySizes()
		end,

		Update = function(deltaTime: number)
			shownFraction = MathUtils.Damp(shownFraction, targetFraction, HUDConfig.Bars.FillResponse, deltaTime)
			if math.abs(shownFraction - targetFraction) < 0.001 then
				shownFraction = targetFraction
			end
			if trailFraction < shownFraction then
				trailFraction = shownFraction
			elseif trailDelay > 0 then
				trailDelay -= deltaTime
			else
				trailFraction = MathUtils.Damp(trailFraction, shownFraction, HUDConfig.Bars.TrailResponse, deltaTime)
			end
			if isPulsing then
				pulseTime += deltaTime
				local wave = (1 - math.cos(pulseTime * HUDConfig.Bars.PulseSpeed)) / 2
				fill.BackgroundTransparency = wave * HUDConfig.Bars.PulseStrength
			end
			applySizes()
		end,
	}

	root.Parent = parent
	return bar
end

return table.freeze(ResourceBar)
