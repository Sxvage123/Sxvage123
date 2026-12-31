--!strict
-- HUDBuilder: creates every interface element inside the HuntersHUD ScreenGui.
-- It only builds. HUDController decides what is displayed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local HUDConfig = require(Shared.Config.HUDConfig)
local MovementConfig = require(Shared.Config.MovementConfig)

local LockOnReticle = require(script.Parent.LockOnReticle)
local ResourceBar = require(script.Parent.ResourceBar)
local TreeHopIndicator = require(script.Parent.TreeHopIndicator)

-- One entry of the bottom-center row, for example "[Q] DASH".
export type ControlHint = {
	Root: Frame,
	SetKey: (text: string) -> (),
	-- progress: 0 = just used, 1 = ready.
	SetStatus: (isAvailable: boolean, isAffordable: boolean, progress: number) -> (),
}

export type PipRow = {
	SetCount: (available: number) -> (),
}

export type HUD = {
	Root: Frame,
	TouchLayer: Frame,
	Panel: Frame,
	Hints: Frame,
	HealthBar: ResourceBar.ResourceBar,
	StaminaBar: ResourceBar.ResourceBar,
	JumpPips: PipRow,
	DashPips: PipRow,
	DashHint: ControlHint,
	TreeHopHint: ControlHint,
	Reticle: LockOnReticle.LockOnReticle,
	TreeHopMarker: TreeHopIndicator.TreeHopIndicator,
	SetPlayerName: (name: string) -> (),
	SetIndicator: (text: string, color: Color3) -> (),
	SetScale: (scale: number) -> (),
	-- Bottom-left on computers, top-left on touch screens.
	SetTouchLayout: (isTouch: boolean) -> (),
}

local ROOT_NAME = "HUDRoot"
local HEADER_HEIGHT = 20
local FOOTER_HEIGHT = 16

local HUDBuilder = {}

local colors = HUDConfig.Colors
local layout = HUDConfig.Layout

local function createFrame(name: string, parent: Instance?): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end

local function addCorner(parent: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Parent = parent
	return stroke
end

local function addPadding(parent: GuiObject, horizontal: number, vertical: number)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, horizontal)
	padding.PaddingRight = UDim.new(0, horizontal)
	padding.PaddingTop = UDim.new(0, vertical)
	padding.PaddingBottom = UDim.new(0, vertical)
	padding.Parent = parent
end

local function addList(parent: GuiObject, direction: Enum.FillDirection, gap: number): UIListLayout
	local list = Instance.new("UIListLayout")
	list.FillDirection = direction
	list.Padding = UDim.new(0, gap)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Parent = parent
	return list
end

local function createText(name: string, parent: Instance, text: string, size: number, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Font = HUDConfig.Fonts.Bold
	label.Text = text
	label.TextColor3 = color
	label.TextSize = size
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = parent
	return label
end

-- A small square, turned by 45 degrees.
local function createDiamond(name: string, parent: Instance, size: number, color: Color3): (Frame, UIStroke)
	local holder = createFrame(name, parent)
	holder.Size = UDim2.fromOffset(size * 1.5, size * 1.5)
	local diamond = createFrame("Shape", holder)
	diamond.AnchorPoint = Vector2.new(0.5, 0.5)
	diamond.BackgroundColor3 = color
	diamond.BackgroundTransparency = 0
	diamond.Position = UDim2.fromScale(0.5, 0.5)
	diamond.Rotation = 45
	diamond.Size = UDim2.fromOffset(size, size)
	return diamond, addStroke(diamond, color, 1)
end

local function createPipRow(name: string, parent: Instance, text: string, maximum: number, order: number): PipRow
	local row = createFrame(name, parent)
	row.AutomaticSize = Enum.AutomaticSize.X
	row.LayoutOrder = order
	row.Size = UDim2.fromScale(0, 1)
	addList(row, Enum.FillDirection.Horizontal, 5)

	local pips: { Frame } = {}
	local strokes: { UIStroke } = {}
	for index = 1, maximum do
		pips[index], strokes[index] = createDiamond("Pip" .. index, row, 7, colors.GoldAccent)
	end
	local label = createText("Label", row, text, 11, colors.SecondaryText)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.LayoutOrder = maximum + 1
	label.Size = UDim2.fromScale(0, 1)

	local shownCount = maximum
	local pipRow: PipRow = {
		SetCount = function(available: number)
			if available == shownCount then
				return
			end
			shownCount = available
			for index, pip in pips do
				local isFilled = index <= available
				pip.BackgroundTransparency = if isFilled then 0 else 1
				strokes[index].Color = if isFilled then colors.GoldAccent else colors.PanelBorder
			end
			label.TextColor3 = if available > 0 then colors.SecondaryText else colors.PanelBorder
		end,
	}
	return pipRow
end

local function createControlHint(name: string, parent: Instance, text: string, order: number): ControlHint
	local root = createFrame(name, parent)
	root.AutomaticSize = Enum.AutomaticSize.X
	root.BackgroundColor3 = colors.Background
	root.BackgroundTransparency = 0.25
	root.LayoutOrder = order
	root.Size = UDim2.fromOffset(0, 36)
	addCorner(root, layout.CornerRadius)
	local stroke = addStroke(root, colors.PanelBorder, 1)

	local content = createFrame("Content", root)
	content.AutomaticSize = Enum.AutomaticSize.X
	content.Size = UDim2.fromScale(0, 1)
	addPadding(content, 8, 0)
	addList(content, Enum.FillDirection.Horizontal, 8)

	local key = createText("Key", content, "", 13, colors.Background)
	key.AutomaticSize = Enum.AutomaticSize.X
	key.BackgroundColor3 = colors.GoldAccent
	key.BackgroundTransparency = 0
	key.Size = UDim2.fromOffset(22, 22)
	key.TextXAlignment = Enum.TextXAlignment.Center
	addCorner(key, layout.CornerRadius - 1)
	addPadding(key, 6, 0)

	local label = createText("Label", content, text, 14, colors.PrimaryText)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.LayoutOrder = 2
	label.Size = UDim2.fromScale(0, 1)

	-- Thin line along the bottom that fills up while recharging.
	local progressLine = createFrame("Progress", root)
	progressLine.AnchorPoint = Vector2.new(0, 1)
	progressLine.BackgroundColor3 = colors.GoldAccent
	progressLine.BackgroundTransparency = 0
	progressLine.Position = UDim2.fromScale(0, 1)
	progressLine.Size = UDim2.new(1, 0, 0, 2)

	local hint: ControlHint = {
		Root = root,
		SetKey = function(keyText: string)
			key.Text = keyText
			key.Visible = keyText ~= ""
		end,
		SetStatus = function(isAvailable: boolean, isAffordable: boolean, progress: number)
			local isReady = isAvailable and isAffordable and progress >= 1
			key.BackgroundColor3 = if isReady then colors.GoldAccent else colors.PanelBorder
			key.TextColor3 = if isReady then colors.Background else colors.SecondaryText
			label.TextColor3 = if not isAffordable
				then colors.Critical
				elseif isReady then colors.PrimaryText
				else colors.SecondaryText
			stroke.Color = if isReady then colors.GoldAccent else colors.PanelBorder
			progressLine.Size = UDim2.new(progress, 0, 0, 2)
			progressLine.Visible = progress > 0.01
			progressLine.BackgroundColor3 = if isAffordable then colors.GoldAccent else colors.Critical
		end,
	}
	return hint
end

local function createPanel(parent: Instance): Frame
	local barHeight = math.max(layout.HealthBarHeight, 16) + math.max(layout.StaminaBarHeight, 16)
	local height = HEADER_HEIGHT + barHeight + FOOTER_HEIGHT + 3 * layout.BarSpacing + 2 * (layout.PanelPadding - 3)
	local panel = createFrame("ResourcePanel", parent)
	panel.BackgroundColor3 = colors.Background
	panel.BackgroundTransparency = 0.18
	panel.Size = UDim2.fromOffset(layout.PanelWidth, height)
	addCorner(panel, layout.CornerRadius)
	addStroke(panel, colors.PanelBorder, 1)

	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.78, 0.8, 0.86))
	gradient.Rotation = 90
	gradient.Parent = panel

	-- Angular gold accent along the left edge.
	local accent = createFrame("Accent", panel)
	accent.AnchorPoint = Vector2.new(0, 0.5)
	accent.BackgroundColor3 = colors.GoldAccent
	accent.BackgroundTransparency = 0
	accent.Position = UDim2.fromScale(0, 0.5)
	accent.Size = UDim2.new(0, 3, 1, -2 * layout.PanelPadding)
	return panel
end

-- Builds the interface. An older version in the same ScreenGui is replaced.
function HUDBuilder.Build(screenGui: ScreenGui): HUD
	local oldRoot = screenGui:FindFirstChild(ROOT_NAME)
	if oldRoot ~= nil then
		oldRoot:Destroy()
	end
	local root = createFrame(ROOT_NAME, nil)
	root.Size = UDim2.fromScale(1, 1)

	local worldLayer = createFrame("WorldLayer", root)
	worldLayer.Size = UDim2.fromScale(1, 1)
	local touchLayer = createFrame("TouchLayer", root)
	touchLayer.Size = UDim2.fromScale(1, 1)
	touchLayer.Visible = false
	touchLayer.ZIndex = 2

	-- Resource panel.
	local panel = createPanel(root)
	panel.ZIndex = 3
	local panelScale = Instance.new("UIScale")
	panelScale.Parent = panel
	local content = createFrame("Content", panel)
	content.Size = UDim2.fromScale(1, 1)
	addPadding(content, layout.PanelPadding, layout.PanelPadding - 3)
	addList(content, Enum.FillDirection.Vertical, layout.BarSpacing)

	local header = createFrame("Header", content)
	header.LayoutOrder = 1
	header.Size = UDim2.new(1, 0, 0, HEADER_HEIGHT)
	local nameLabel = createText("PlayerName", header, "", 16, colors.PrimaryText)
	nameLabel.Size = UDim2.new(1, -26, 1, 0)
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	local emblem = createDiamond("Emblem", header, 9, colors.GoldAccent)
	local emblemHolder = emblem.Parent
	if emblemHolder ~= nil and emblemHolder:IsA("Frame") then
		emblemHolder.AnchorPoint = Vector2.new(1, 0.5)
		emblemHolder.Position = UDim2.fromScale(1, 0.5)
	end

	local healthBar = ResourceBar.Create(content, {
		Name = "HealthBar",
		Label = "HP",
		Height = layout.HealthBarHeight,
		LayoutOrder = 2,
		PrimaryColor = colors.HealthPrimary,
		HighlightColor = colors.HealthHighlight,
		HasTrail = true,
		Rounding = "Up",
	})
	local staminaBar = ResourceBar.Create(content, {
		Name = "StaminaBar",
		Label = "STA",
		Height = layout.StaminaBarHeight,
		LayoutOrder = 3,
		PrimaryColor = colors.StaminaPrimary,
		HighlightColor = colors.StaminaHighlight,
		HasTrail = false,
		Rounding = "Down",
	})

	local footer = createFrame("Footer", content)
	footer.LayoutOrder = 4
	footer.Size = UDim2.new(1, 0, 0, FOOTER_HEIGHT)
	local pipArea = createFrame("AirActions", footer)
	pipArea.Size = UDim2.fromScale(0.6, 1)
	addList(pipArea, Enum.FillDirection.Horizontal, 12)
	local jumpPips = createPipRow("JumpPips", pipArea, "JUMP", MovementConfig.DoubleJump.MaximumExtraJumps, 1)
	local dashPips = createPipRow("DashPips", pipArea, "DASH", MovementConfig.Dash.MaximumAirDashes, 2)
	local indicator = createText("Indicator", footer, "", 12, colors.GoldAccent)
	indicator.AnchorPoint = Vector2.new(1, 0)
	indicator.Position = UDim2.fromScale(1, 0)
	indicator.Size = UDim2.fromScale(0.4, 1)
	indicator.TextXAlignment = Enum.TextXAlignment.Right

	-- Contextual controls.
	local hints = createFrame("ControlHints", root)
	hints.AnchorPoint = Vector2.new(0.5, 1)
	hints.AutomaticSize = Enum.AutomaticSize.X
	hints.Position = UDim2.new(0.5, 0, 1, -layout.ScreenMargin)
	hints.Size = UDim2.fromOffset(0, 36)
	hints.ZIndex = 3
	addList(hints, Enum.FillDirection.Horizontal, 12)
	local hintsScale = Instance.new("UIScale")
	hintsScale.Parent = hints
	local dashHint = createControlHint("DashHint", hints, "DASH", 1)
	local treeHopHint = createControlHint("TreeHopHint", hints, "TREE HOP", 2)

	local reticle = LockOnReticle.Create(worldLayer)
	local treeHopMarker = TreeHopIndicator.Create(worldLayer)

	local hud: HUD = {
		Root = root,
		TouchLayer = touchLayer,
		Panel = panel,
		Hints = hints,
		HealthBar = healthBar,
		StaminaBar = staminaBar,
		JumpPips = jumpPips,
		DashPips = dashPips,
		DashHint = dashHint,
		TreeHopHint = treeHopHint,
		Reticle = reticle,
		TreeHopMarker = treeHopMarker,
		SetPlayerName = function(name: string)
			nameLabel.Text = name
		end,
		SetIndicator = function(text: string, color: Color3)
			if indicator.Text ~= text then
				indicator.Text = text
				indicator.TextColor3 = color
			end
		end,
		SetScale = function(scale: number)
			panelScale.Scale = scale
			hintsScale.Scale = scale
		end,
		SetTouchLayout = function(isTouch: boolean)
			if isTouch then
				panel.AnchorPoint = Vector2.zero
				panel.Position = UDim2.fromOffset(layout.TouchScreenMargin, layout.TouchScreenMargin)
			else
				panel.AnchorPoint = Vector2.new(0, 1)
				panel.Position = UDim2.new(0, layout.ScreenMargin, 1, -layout.ScreenMargin)
			end
			hints.Visible = not isTouch
		end,
	}
	root.Parent = screenGui
	return hud
end

return table.freeze(HUDBuilder)
