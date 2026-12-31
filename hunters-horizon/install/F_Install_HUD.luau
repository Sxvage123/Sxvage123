--[[ HUNTER'S HORIZON - MILESTONE 1 - PACKAGE F (7 scripts)
Paste everything into the Studio Command Bar and press Enter while the game is NOT running. ]]

--[[ Set this to true only to replace scripts that you or an older version have changed. ]]
local OVERWRITE_EXISTING = false

local PACKAGE = "F"
local NEXT_STEP = "package G, the final activation command."
local FOLDERS = {
	"ReplicatedStorage/HuntersHorizon",
	"ReplicatedStorage/HuntersHorizon/Shared",
	"ReplicatedStorage/HuntersHorizon/Shared/Config",
	"ReplicatedStorage/HuntersHorizon/Shared/Types",
	"ReplicatedStorage/HuntersHorizon/Shared/Constants",
	"ReplicatedStorage/HuntersHorizon/Shared/Utilities",
	"ReplicatedStorage/HuntersHorizon/Remotes",
	"ReplicatedStorage/HuntersHorizon/Remotes/Movement",
	"ReplicatedStorage/HuntersHorizon/Assets",
	"ReplicatedStorage/HuntersHorizon/Assets/Animations",
	"ReplicatedStorage/HuntersHorizon/Assets/Animations/Movement",
	"ReplicatedStorage/HuntersHorizon/Assets/Sounds",
	"ReplicatedStorage/HuntersHorizon/Assets/Sounds/Movement",
	"ReplicatedStorage/HuntersHorizon/Assets/VFX",
	"ReplicatedStorage/HuntersHorizon/Assets/VFX/Movement",
	"ServerScriptService/HuntersHorizon",
	"ServerScriptService/HuntersHorizon/Services",
	"ServerScriptService/HuntersHorizon/Security",
	"ServerScriptService/HuntersHorizon/Testing",
	"ServerStorage/HuntersHorizon",
	"ServerStorage/HuntersHorizon/BlenderAssets",
	"ServerStorage/HuntersHorizon/BlenderAssets/Testing",
	"StarterPlayer/StarterPlayerScripts/HuntersHorizon",
	"StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers",
	"StarterPlayer/StarterPlayerScripts/HuntersHorizon/Movement",
	"StarterPlayer/StarterPlayerScripts/HuntersHorizon/Interface",
	"Workspace/World",
	"Workspace/World/ArcZones",
	"Workspace/World/ArcZones/WhaleIsland",
	"Workspace/World/ArcZones/WhaleIsland/Traversal",
	"Workspace/World/ArcZones/WhaleIsland/Traversal/TreeHopNodes",
	"Workspace/World/ArcZones/WhaleIsland/Traversal/WallRunSurfaces",
	"Workspace/World/ArcZones/WhaleIsland/Traversal/MovementCourse",
	"Workspace/World/ArcZones/WhaleIsland/Traversal/Checkpoints",
	"Workspace/Characters",
	"Workspace/Characters/Enemies",
	"Workspace/Characters/Bosses",
	"Workspace/Characters/TrainingDummies",
	"Workspace/Characters/FriendlyNPCs",
	"Workspace/Runtime",
	"Workspace/Runtime/VisualEffects",
	"Workspace/Testing",
	"Workspace/Testing/MovementCourse",
	"Workspace/Testing/CameraTargets",
	"Workspace/Testing/CombatArena",
	"Workspace/Testing/TestSpawnPoints",
}
local OTHERS = {
	{ Class = "RemoteEvent", Path = "ReplicatedStorage/HuntersHorizon/Remotes/Movement/MovementRequest" },
	{ Class = "RemoteEvent", Path = "ReplicatedStorage/HuntersHorizon/Remotes/Movement/MovementResponse" },
	{ Class = "ScreenGui", Path = "StarterGui/HuntersHUD" },
}
local SCRIPTS = {
{ Number = 39, Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Interface/ResourceBar", Source = [==[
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
]==] },
{ Number = 40, Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Interface/LockOnReticle", Source = [==[
--!strict
-- LockOnReticle: gold diamond, name and health above the locked target.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local CameraTypes = require(Shared.Types.CameraTypes)
local HUDConfig = require(Shared.Config.HUDConfig)
local MathUtils = require(Shared.Utilities.MathUtils)
local TargetUtils = require(Shared.Utilities.TargetUtils)

type TargetInfo = CameraTypes.TargetInfo

export type LockOnReticle = {
	-- Call once per rendered frame, after the camera has moved.
	Update: (info: TargetInfo?, deltaTime: number) -> (),
}

local APPEAR_SCALE = 1.7
local APPEAR_RESPONSE = 14

local LockOnReticle = {}

function LockOnReticle.Create(container: Frame): LockOnReticle
	local colors = HUDConfig.Colors
	local size = HUDConfig.Reticle.Size

	local root = Instance.new("Frame")
	root.Name = "LockOnReticle"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(180, 100)
	root.Visible = false

	local diamond = Instance.new("Frame")
	diamond.Name = "Diamond"
	diamond.AnchorPoint = Vector2.new(0.5, 0.5)
	diamond.BackgroundTransparency = 1
	diamond.Position = UDim2.fromScale(0.5, 0.5)
	diamond.Rotation = 45
	diamond.Size = UDim2.fromOffset(size, size)
	diamond.Parent = root

	local outline = Instance.new("UIStroke")
	outline.Color = colors.GoldAccent
	outline.Thickness = 2
	outline.Parent = diamond

	local diamondScale = Instance.new("UIScale")
	diamondScale.Parent = diamond

	local center = Instance.new("Frame")
	center.Name = "Center"
	center.AnchorPoint = Vector2.new(0.5, 0.5)
	center.BackgroundColor3 = colors.GoldAccent
	center.BorderSizePixel = 0
	center.Position = UDim2.fromScale(0.5, 0.5)
	center.Size = UDim2.fromOffset(5, 5)
	center.Parent = diamond

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "TargetName"
	nameLabel.AnchorPoint = Vector2.new(0.5, 0)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = HUDConfig.Fonts.Bold
	nameLabel.Position = UDim2.new(0.5, 0, 0.5, size)
	nameLabel.Size = UDim2.new(1, 0, 0, 16)
	nameLabel.Text = ""
	nameLabel.TextColor3 = colors.PrimaryText
	nameLabel.TextSize = 14
	nameLabel.TextStrokeColor3 = colors.Background
	nameLabel.TextStrokeTransparency = 0.4
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	nameLabel.Parent = root

	local healthTrack = Instance.new("Frame")
	healthTrack.Name = "Health"
	healthTrack.AnchorPoint = Vector2.new(0.5, 0)
	healthTrack.BackgroundColor3 = colors.Background
	healthTrack.BorderSizePixel = 0
	healthTrack.Position = UDim2.new(0.5, 0, 0.5, size + 19)
	healthTrack.Size = UDim2.fromOffset(HUDConfig.Reticle.HealthBarWidth, 5)
	healthTrack.Parent = root

	local healthStroke = Instance.new("UIStroke")
	healthStroke.Color = colors.PanelBorder
	healthStroke.Parent = healthTrack

	local healthFill = Instance.new("Frame")
	healthFill.Name = "Fill"
	healthFill.BackgroundColor3 = colors.HealthPrimary
	healthFill.BorderSizePixel = 0
	healthFill.Size = UDim2.fromScale(1, 1)
	healthFill.Parent = healthTrack

	root.Parent = container

	local shownModel: Model? = nil
	local shownHealth = 1

	local reticle: LockOnReticle = {
		Update = function(info: TargetInfo?, deltaTime: number)
			local camera = Workspace.CurrentCamera
			if info == nil or camera == nil or not TargetUtils.IsPresent(info) then
				root.Visible = false
				shownModel = nil
				return
			end
			local health, maxHealth = TargetUtils.GetHealth(info)
			local fraction = MathUtils.Clamp01(health / math.max(maxHealth, 1))
			if info.Model ~= shownModel then
				shownModel = info.Model
				shownHealth = fraction
				diamondScale.Scale = APPEAR_SCALE
				nameLabel.Text = TargetUtils.GetDisplayName(info)
			end
			shownHealth = MathUtils.Damp(shownHealth, fraction, HUDConfig.Bars.FillResponse, deltaTime)
			healthFill.Size = UDim2.fromScale(shownHealth, 1)
			healthFill.Visible = shownHealth > 0.002
			diamondScale.Scale = MathUtils.Damp(diamondScale.Scale, 1, APPEAR_RESPONSE, deltaTime)

			local point, isOnScreen = camera:WorldToViewportPoint(TargetUtils.GetAimPosition(info))
			if not isOnScreen or point.Z <= 0 then
				root.Visible = false
				return
			end
			-- Viewport coordinates include the top bar, GUI coordinates do not.
			local inset = GuiService:GetGuiInset()
			local offset = container.AbsolutePosition + inset
			root.Position = UDim2.fromOffset(point.X - offset.X, point.Y - offset.Y)
			root.Visible = true
		end,
	}
	return reticle
end

return table.freeze(LockOnReticle)
]==] },
{ Number = 41, Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Interface/TreeHopIndicator", Source = [==[
--!strict
-- TreeHopIndicator: gold diamond with the input hint on the best branch.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local HUDConfig = require(Shared.Config.HUDConfig)
local MathUtils = require(Shared.Utilities.MathUtils)
local RaycastUtils = require(Shared.Utilities.RaycastUtils)

export type TreeHopIndicator = {
	-- Text of the input hint. An empty text shows only the diamond.
	SetInputLabel: (text: string) -> (),
	-- Call once per rendered frame, after the camera has moved.
	Update: (node: Attachment?, deltaTime: number) -> (),
}

local TreeHopIndicator = {}

function TreeHopIndicator.Create(container: Frame): TreeHopIndicator
	local colors = HUDConfig.Colors
	local size = HUDConfig.TreeHopIndicator.Size

	local root = Instance.new("Frame")
	root.Name = "TreeHopIndicator"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(size, size)
	root.Visible = false

	local diamond = Instance.new("Frame")
	diamond.Name = "Diamond"
	diamond.AnchorPoint = Vector2.new(0.5, 0.5)
	diamond.BackgroundColor3 = colors.GoldAccent
	diamond.BorderSizePixel = 0
	diamond.Position = UDim2.fromScale(0.5, 0.5)
	diamond.Rotation = 45
	diamond.Size = UDim2.fromOffset(size * 0.62, size * 0.62)
	diamond.Parent = root

	local outline = Instance.new("UIStroke")
	outline.Color = colors.Background
	outline.Thickness = 2
	outline.Parent = diamond

	local hint = Instance.new("TextLabel")
	hint.Name = "InputHint"
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.BackgroundTransparency = 1
	hint.Font = HUDConfig.Fonts.Bold
	hint.Position = UDim2.new(0.5, 0, 0, -4)
	hint.Size = UDim2.fromOffset(80, 18)
	hint.Text = ""
	hint.TextColor3 = colors.PrimaryText
	hint.TextSize = 14
	hint.TextStrokeColor3 = colors.Background
	hint.Parent = root

	root.Parent = container

	local opacity = 0
	-- Glides through the world from one branch to the next.
	local worldPosition: Vector3? = nil

	local indicator: TreeHopIndicator = {
		SetInputLabel = function(text: string)
			hint.Text = text
		end,

		Update = function(node: Attachment?, deltaTime: number)
			local config = HUDConfig.TreeHopIndicator
			local isAvailable = node ~= nil and RaycastUtils.IsValidNode(node)
			if node ~= nil and isAvailable then
				local goal = node.WorldPosition
				if worldPosition == nil then
					worldPosition = goal
				else
					worldPosition = worldPosition:Lerp(goal, MathUtils.DampAlpha(config.FollowResponse, deltaTime))
				end
			end
			opacity = MathUtils.Damp(opacity, if isAvailable then 1 else 0, config.FadeResponse, deltaTime)

			local camera = Workspace.CurrentCamera
			local position = worldPosition
			if opacity < 0.03 or position == nil or camera == nil then
				root.Visible = false
				if not isAvailable then
					worldPosition = nil
				end
				return
			end
			local point, isOnScreen = camera:WorldToViewportPoint(position)
			if not isOnScreen or point.Z <= 0 then
				root.Visible = false
				return
			end
			local offset = container.AbsolutePosition + GuiService:GetGuiInset()
			root.Position = UDim2.fromOffset(point.X - offset.X, point.Y - offset.Y)
			diamond.BackgroundTransparency = 1 - opacity
			outline.Transparency = 1 - opacity
			hint.TextTransparency = 1 - opacity
			hint.TextStrokeTransparency = 1 - opacity * 0.6
			root.Visible = true
		end,
	}
	return indicator
end

return table.freeze(TreeHopIndicator)
]==] },
{ Number = 42, Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Interface/MobileControls", Source = [==[
--!strict
-- MobileControls: touch buttons around the normal Roblox jump button.
-- The Roblox jump button stays in use, so a jump can never start twice.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local Cleanup = require(Shared.Utilities.Cleanup)
local HUDConfig = require(Shared.Config.HUDConfig)
local SharedTypes = require(Shared.Types.SharedTypes)

local controllers = script.Parent.Parent.Controllers
local InputController = require(controllers.InputController)
local MovementController = require(controllers.MovementController)

type InputActionName = SharedTypes.InputActionName

export type MobileState = {
	IsVisible: boolean,
	IsSprinting: boolean,
	HasTarget: boolean,
	HasTreeHop: boolean,
	CanDash: boolean,
	-- 0 = the dash was just used, 1 = ready.
	DashProgress: number,
}

export type MobileControls = {
	Update: (state: MobileState) -> (),
	Destroy: () -> (),
}

type ButtonLayout = {
	Action: InputActionName,
	Text: string,
	-- Center, relative to the jump button and measured in its size.
	Offset: Vector2,
	IsSmall: boolean,
}

local LAYOUT: { ButtonLayout } = {
	{ Action = "Dash", Text = "DASH", Offset = Vector2.new(-1.05, 0.1), IsSmall = false },
	{ Action = "TreeHop", Text = "HOP", Offset = Vector2.new(-0.8, -0.78), IsSmall = false },
	{ Action = "Sprint", Text = "SPRINT", Offset = Vector2.new(0.05, -1.05), IsSmall = false },
	{ Action = "LockOn", Text = "LOCK", Offset = Vector2.new(-1.95, 0.1), IsSmall = true },
	{ Action = "PreviousTarget", Text = "<", Offset = Vector2.new(-1.74, -0.64), IsSmall = true },
	{ Action = "NextTarget", Text = ">", Offset = Vector2.new(-1.48, -1.3), IsSmall = true },
}

local MobileControls = {}

local function createButton(name: string, text: string, parent: Instance): TextButton
	local colors = HUDConfig.Colors
	local button = Instance.new("TextButton")
	button.Name = name
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.AutoButtonColor = true
	button.BackgroundColor3 = colors.SecondaryBackground
	button.BackgroundTransparency = 0.25
	button.BorderSizePixel = 0
	button.Font = HUDConfig.Fonts.Bold
	button.Text = text
	button.TextColor3 = colors.PrimaryText
	button.TextScaled = false
	button.Visible = false

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = button

	local stroke = Instance.new("UIStroke")
	stroke.Name = "Outline"
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = colors.PanelBorder
	stroke.Thickness = 2
	stroke.Parent = button

	button.Parent = parent
	return button
end

function MobileControls.Create(container: Frame): MobileControls
	local colors = HUDConfig.Colors
	local touch = HUDConfig.Touch
	local bag = Cleanup.CreateBag()
	local buttons: { [InputActionName]: TextButton } = {}
	-- The finger that currently holds each action.
	local heldInputs: { [InputActionName]: InputObject } = {}
	local robloxJumpButton: GuiButton? = nil

	local function connectButton(button: GuiObject, action: InputActionName, onPressed: (() -> ())?)
		bag.AddConnection(button.InputBegan:Connect(function(inputObject: InputObject)
			local isTouch = inputObject.UserInputType == Enum.UserInputType.Touch
			-- Mouse clicks are accepted for testing with the Studio device emulator.
			if not isTouch and inputObject.UserInputType ~= Enum.UserInputType.MouseButton1 then
				return
			end
			local held: InputObject? = heldInputs[action]
			if held ~= nil then
				return
			end
			heldInputs[action] = inputObject
			InputController.PressTouch(action)
			if onPressed ~= nil then
				onPressed()
			end
		end))
	end

	-- A finger may slide off the button. The action ends when it is lifted.
	bag.AddConnection(UserInputService.InputEnded:Connect(function(inputObject: InputObject)
		for action: InputActionName, held in table.clone(heldInputs) do
			if held == inputObject then
				heldInputs[action] = nil
				InputController.ReleaseTouch(action)
			end
		end
	end))

	for _, layout in LAYOUT do
		local button = createButton(layout.Action, layout.Text, container)
		buttons[layout.Action] = button
		connectButton(button, layout.Action, nil)
	end
	local fallbackJump = createButton("Jump", "JUMP", container)
	connectButton(fallbackJump, "Jump", MovementController.RequestGroundJump)

	-- Listens to the Roblox jump button without replacing it.
	local function adoptJumpButton(instance: Instance)
		if instance.Name ~= "JumpButton" or not instance:IsA("GuiButton") or instance:IsDescendantOf(container) then
			return
		end
		if robloxJumpButton ~= instance then
			robloxJumpButton = instance
			connectButton(instance, "Jump", nil)
		end
	end
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if playerGui ~= nil then
		bag.AddConnection(playerGui.DescendantAdded:Connect(adoptJumpButton))
		local existing = playerGui:FindFirstChild("JumpButton", true)
		if existing ~= nil then
			adoptJumpButton(existing)
		end
	end

	-- Centers all buttons around the jump button and returns its size.
	local function updateLayout()
		local size = touch.FallbackJumpButtonSize
		local center = container.AbsoluteSize - Vector2.new(size, size)
		local jumpButton = robloxJumpButton
		local hasRobloxButton = jumpButton ~= nil
			and jumpButton:IsDescendantOf(game)
			and jumpButton.AbsoluteSize.X > 1
		if jumpButton ~= nil and hasRobloxButton then
			size = jumpButton.AbsoluteSize.X
			center = jumpButton.AbsolutePosition - container.AbsolutePosition + jumpButton.AbsoluteSize / 2
		end
		fallbackJump.Visible = not hasRobloxButton
		fallbackJump.Position = UDim2.fromOffset(center.X, center.Y)
		fallbackJump.Size = UDim2.fromOffset(size, size)
		fallbackJump.TextSize = size * 0.2
		for _, layout in LAYOUT do
			local button = buttons[layout.Action]
			local scale = if layout.IsSmall then touch.SmallButtonScale else touch.ButtonScale
			local buttonSize = math.max(size * scale, touch.MinimumButtonSize)
			local position = center + layout.Offset * size
			button.Position = UDim2.fromOffset(position.X, position.Y)
			button.Size = UDim2.fromOffset(buttonSize, buttonSize)
			button.TextSize = if #layout.Text == 1 then buttonSize * 0.45 else buttonSize * 0.21
		end
	end

	local function setHighlighted(action: InputActionName, isHighlighted: boolean)
		local outline = buttons[action]:FindFirstChild("Outline")
		if outline ~= nil and outline:IsA("UIStroke") then
			outline.Color = if isHighlighted then colors.GoldAccent else colors.PanelBorder
		end
	end

	local controls: MobileControls = {
		Update = function(state: MobileState)
			container.Visible = state.IsVisible
			if not state.IsVisible then
				return
			end
			updateLayout()
			for _, layout in LAYOUT do
				local isSwitch = layout.Action == "PreviousTarget" or layout.Action == "NextTarget"
				buttons[layout.Action].Visible = not isSwitch or state.HasTarget
			end
			setHighlighted("Sprint", state.IsSprinting)
			setHighlighted("LockOn", state.HasTarget)
			setHighlighted("TreeHop", state.HasTreeHop)
			local isDashReady = state.CanDash and state.DashProgress >= 1
			setHighlighted("Dash", isDashReady)
			buttons["Dash" :: InputActionName].TextTransparency = if isDashReady
				then 0
				else 0.7 - 0.4 * state.DashProgress
			buttons["TreeHop" :: InputActionName].TextTransparency = if state.HasTreeHop then 0 else 0.6
		end,

		Destroy = function()
			for action: InputActionName in table.clone(heldInputs) do
				heldInputs[action] = nil
				InputController.ReleaseTouch(action)
			end
			bag.Clean()
		end,
	}
	return controls
end

return table.freeze(MobileControls)
]==] },
{ Number = 43, Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Interface/HUDBuilder", Source = [==[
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
]==] },
{ Number = 44, Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers/HUDController", Source = [==[
--!strict
-- HUDController: feeds the interface with the current health, stamina,
-- movement and target information once per rendered frame.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local Cleanup = require(Shared.Utilities.Cleanup)
local HUDConfig = require(Shared.Config.HUDConfig)
local MathUtils = require(Shared.Utilities.MathUtils)
local MovementConfig = require(Shared.Config.MovementConfig)
local ResourceConfig = require(Shared.Config.ResourceConfig)
local SharedTypes = require(Shared.Types.SharedTypes)

local interface = script.Parent.Parent.Interface
local HUDBuilder = require(interface.HUDBuilder)
local MobileControls = require(interface.MobileControls)

local InputController = require(script.Parent.InputController)
local LockOnController = require(script.Parent.LockOnController)
local MovementController = require(script.Parent.MovementController)
local ResourceController = require(script.Parent.ResourceController)

type CharacterContext = SharedTypes.CharacterContext

local SCREEN_GUI_NAME = "HuntersHUD"
local RENDER_STEP_NAME = "HuntersHorizonHUD"
local SCREEN_GUI_TIMEOUT = 10

local HUDController = {}

local bag = Cleanup.CreateBag()
local isStarted = false
local hud: HUDBuilder.HUD? = nil
local mobileControls: MobileControls.MobileControls? = nil
local context: CharacterContext? = nil
local needsSnap = true

local colors = HUDConfig.Colors

local function getScreenGui(): ScreenGui?
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui", SCREEN_GUI_TIMEOUT)
	if playerGui == nil then
		return nil
	end
	local screenGui = playerGui:WaitForChild(SCREEN_GUI_NAME, SCREEN_GUI_TIMEOUT)
	if screenGui == nil or not screenGui:IsA("ScreenGui") then
		return nil
	end
	return screenGui
end

-- Switches between the computer and touch arrangement and fits the size.
local function updateLayout(current: HUDBuilder.HUD)
	local layout = HUDConfig.Layout
	local size = current.Root.AbsoluteSize
	if size.X < 1 or size.Y < 1 then
		return
	end
	local isTouch = InputController.GetDevice() == "Touch"
	local scale = 1
	if isTouch then
		local fitting = size.X * layout.TouchPanelWidthFraction / layout.PanelWidth
		scale = math.clamp(fitting, layout.TouchMinimumScale, layout.TouchMaximumScale)
	else
		local reference = layout.ReferenceResolution
		local fitting = math.min(size.X / reference.X, size.Y / reference.Y)
		scale = math.clamp(fitting, layout.MinimumScale, layout.MaximumScale)
	end
	current.SetScale(scale)
	current.SetTouchLayout(isTouch)
end

local function updateInputLabels(current: HUDBuilder.HUD)
	current.DashHint.SetKey(InputController.GetLabel("Dash"))
	current.TreeHopHint.SetKey(InputController.GetLabel("TreeHop"))
	current.TreeHopMarker.SetInputLabel(InputController.GetLabel("TreeHop"))
	updateLayout(current)
end

local function updateHealth(current: HUDBuilder.HUD, deltaTime: number)
	local health = 0
	local maxHealth: number = ResourceConfig.Health.DefaultMaxHealth
	if context ~= nil then
		health = context.Humanoid.Health
		maxHealth = context.Humanoid.MaxHealth
	end
	local fraction = health / math.max(maxHealth, 1)
	current.HealthBar.SetValue(health, maxHealth)
	current.HealthBar.SetPulsing(health > 0 and fraction <= ResourceConfig.Health.CriticalFraction)
	if needsSnap then
		current.HealthBar.Snap()
	end
	current.HealthBar.Update(deltaTime)
end

local function updateStamina(current: HUDBuilder.HUD, deltaTime: number)
	local stamina = ResourceController.GetStamina()
	local maxStamina = ResourceController.GetMaxStamina()
	local bar = current.StaminaBar
	bar.SetValue(stamina, maxStamina)
	if ResourceController.IsExhausted() then
		bar.SetColors(colors.Critical, colors.HealthHighlight)
	elseif 100 * stamina / math.max(maxStamina, 1) < ResourceConfig.Stamina.LowStaminaThreshold then
		bar.SetColors(colors.Warning, colors.GoldAccent)
	else
		bar.SetColors(colors.StaminaPrimary, colors.StaminaHighlight)
	end
	if needsSnap then
		bar.Snap()
	end
	bar.Update(deltaTime)
end

-- Only the most important state is displayed.
local function updateIndicator(current: HUDBuilder.HUD)
	local state = MovementController.GetMovementState()
	if MovementController.IsStunned() then
		current.SetIndicator("STUNNED", colors.Critical)
	elseif ResourceController.IsExhausted() then
		current.SetIndicator("EXHAUSTED", colors.Critical)
	elseif state == "TreeHopping" then
		current.SetIndicator("TREE HOP", colors.GoldAccent)
	elseif state == "Dashing" then
		current.SetIndicator("DASH", colors.GoldAccent)
	elseif state == "WallRunning" then
		current.SetIndicator("WALL RUN", colors.GoldAccent)
	elseif state == "Sprinting" then
		current.SetIndicator("SPRINTING", colors.StaminaHighlight)
	else
		current.SetIndicator("", colors.SecondaryText)
	end
end

local function onRenderStep(deltaTime: number)
	local current = hud
	if current == nil then
		return
	end
	updateHealth(current, deltaTime)
	updateStamina(current, deltaTime)
	needsSnap = false
	updateIndicator(current)

	local airActions = MovementController.GetAirActions()
	current.JumpPips.SetCount(airActions.JumpsRemaining)
	current.DashPips.SetCount(airActions.DashesRemaining)

	local cooldown = MovementController.GetDashCooldown()
	local dashProgress = 1 - MathUtils.Clamp01(cooldown / math.max(MovementConfig.Dash.DashCooldown, 0.01))
	local canAffordDash = ResourceController.CanSpend(MovementConfig.Dash.StaminaCost)
	local isGrounded = MovementController.IsGrounded()
	local canDash = isGrounded or airActions.DashesRemaining > 0
	current.DashHint.SetStatus(canDash, canAffordDash, dashProgress)

	local node = MovementController.GetTreeHopCandidate()
	local canAffordHop = ResourceController.CanSpend(MovementConfig.TreeHop.StaminaCost)
	current.TreeHopHint.SetStatus(node ~= nil, canAffordHop, 1)
	current.TreeHopMarker.Update(node, deltaTime)

	local target = LockOnController.GetTarget()
	current.Reticle.Update(target, deltaTime)

	if mobileControls ~= nil then
		mobileControls.Update({
			IsVisible = InputController.GetDevice() == "Touch",
			IsSprinting = MovementController.IsSprinting(),
			HasTarget = target ~= nil,
			HasTreeHop = node ~= nil,
			CanDash = canDash and canAffordDash,
			DashProgress = dashProgress,
		})
	end
end

-- Replaces only the Roblox health bar. Every other Roblox menu stays.
local function hideDefaultHealth()
	local success, message = pcall(function(): boolean
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
		return true
	end)
	if not success then
		warn("[HuntersHorizon] The default health bar could not be hidden: " .. tostring(message))
	end
end

function HUDController.Start()
	if isStarted then
		return
	end
	isStarted = true
	local screenGui = getScreenGui()
	if screenGui == nil then
		warn("[HuntersHorizon] StarterGui > HuntersHUD is missing. The game works, but without the custom interface.")
		return
	end
	if not isStarted then
		return
	end
	-- The interface is built once and survives every respawn.
	screenGui.ResetOnSpawn = false

	local newHud = HUDBuilder.Build(screenGui)
	hud = newHud
	newHud.SetPlayerName(Players.LocalPlayer.DisplayName)
	bag.AddInstance(newHud.Root)

	local controls = MobileControls.Create(newHud.TouchLayer)
	mobileControls = controls
	bag.AddTask(controls.Destroy)

	updateInputLabels(newHud)
	bag.AddSignalConnection(InputController.DeviceChanged.Connect(function()
		updateInputLabels(newHud)
	end))
	bag.AddConnection(newHud.Root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		updateLayout(newHud)
	end))

	-- After the camera step, so that markers never lag behind the view.
	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 2, onRenderStep)
	bag.AddTask(function()
		RunService:UnbindFromRenderStep(RENDER_STEP_NAME)
	end)
	hideDefaultHealth()
end

function HUDController.BindCharacter(newContext: CharacterContext)
	context = newContext
	needsSnap = true
end

function HUDController.UnbindCharacter()
	context = nil
end

function HUDController.Destroy()
	bag.Clean()
	hud = nil
	mobileControls = nil
	context = nil
	isStarted = false
end

return table.freeze(HUDController)
]==] },
{ Number = 45, Class = "LocalScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/ClientBootstrap", Source = [==[
--!strict
-- ClientBootstrap: starts every client system once, in a fixed order.

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local STARTED_ATTRIBUTE = "HuntersHorizonStarted"
local root = script.Parent

local function reportProblem(systemName: string, message: unknown)
	warn(string.format("[HuntersHorizon] %s failed: %s", systemName, tostring(message)))
end

-- A problem in one system must not stop the others.
local function runSafely(systemName: string, callback: () -> ())
	local success, message = pcall(function(): boolean
		callback()
		return true
	end)
	if not success then
		reportProblem(systemName, message)
	end
end

local function start(): boolean
	local controllers = root.Controllers
	local InputController = require(controllers.InputController)
	local ResourceController = require(controllers.ResourceController)
	local CharacterController = require(controllers.CharacterController)
	local MovementController = require(controllers.MovementController)
	local LockOnController = require(controllers.LockOnController)
	local CameraController = require(controllers.CameraController)
	local AnimationController = require(controllers.AnimationController)
	local EffectsController = require(controllers.EffectsController)
	local HUDController = require(controllers.HUDController)
	local SharedTypes = require(game:GetService("ReplicatedStorage").HuntersHorizon.Shared.Types.SharedTypes)

	runSafely("InputController", InputController.Init)
	runSafely("InputController", InputController.Start)
	runSafely("ResourceController", ResourceController.Start)
	runSafely("MovementController", MovementController.Start)
	runSafely("LockOnController", LockOnController.Start)
	runSafely("CameraController", CameraController.Start)
	runSafely("AnimationController", AnimationController.Start)
	runSafely("EffectsController", EffectsController.Start)
	-- The interface may have to wait for its ScreenGui.
	task.spawn(runSafely, "HUDController", HUDController.Start)

	CharacterController.CharacterBound.Connect(function(context: SharedTypes.CharacterContext)
		runSafely("MovementController", function()
			MovementController.BindCharacter(context)
		end)
		runSafely("LockOnController", function()
			LockOnController.BindCharacter(context)
		end)
		runSafely("CameraController", function()
			CameraController.BindCharacter(context)
		end)
		runSafely("EffectsController", function()
			EffectsController.BindCharacter(context)
		end)
		runSafely("HUDController", function()
			HUDController.BindCharacter(context)
		end)
		-- Loading optional animations may take a moment.
		task.spawn(runSafely, "AnimationController", function()
			AnimationController.BindCharacter(context)
		end)
	end)
	CharacterController.CharacterDied.Connect(function()
		runSafely("MovementController", MovementController.CharacterDied)
		runSafely("LockOnController", LockOnController.CharacterDied)
	end)
	CharacterController.CharacterUnbound.Connect(function()
		runSafely("LockOnController", LockOnController.UnbindCharacter)
		runSafely("CameraController", CameraController.UnbindCharacter)
		runSafely("AnimationController", AnimationController.UnbindCharacter)
		runSafely("EffectsController", EffectsController.UnbindCharacter)
		runSafely("HUDController", HUDController.UnbindCharacter)
		runSafely("MovementController", MovementController.UnbindCharacter)
		runSafely("ResourceController", ResourceController.UnbindCharacter)
	end)
	-- Last, because an existing character is delivered immediately.
	runSafely("CharacterController", CharacterController.Start)
	return true
end

if script:GetAttribute(STARTED_ATTRIBUTE) == true then
	reportProblem("ClientBootstrap", "It is running twice. Delete the extra copy.")
else
	script:SetAttribute(STARTED_ATTRIBUTE, true)
	local success, message = pcall(start)
	if success then
		print("[HuntersHorizon] Client ready.")
	else
		reportProblem("ClientBootstrap", message)
	end
end
]==] },
}

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local RunService = game:GetService("RunService")
local ScriptEditorService = game:GetService("ScriptEditorService")

if RunService:IsRunning() then
	error("Stop the game first (Shift + F5). The installer works only in Edit mode.", 0)
end

--[[ Returns the child with this name and class, and a child that blocks the name. ]]
local function find(parent, name, class)
	local match, blocker, count = nil, nil, 0
	for _, child in parent:GetChildren() do
		if child.Name == name then
			if child.ClassName == class then
				match = match or child
				count += 1
			else
				blocker = child
			end
		end
	end
	return match, blocker, count
end

--[[ Walks to the parent of a path. Missing folders are created if `create` is set. ]]
local function getParent(path, create)
	local parts = string.split(path, "/")
	local current = game:GetService(parts[1])
	for index = 2, #parts - 1 do
		local child = current:FindFirstChildOfClass("StarterPlayerScripts")
		if parts[index] ~= "StarterPlayerScripts" then
			child = find(current, parts[index], "Folder")
		end
		if child == nil and create then
			child = Instance.new("Folder")
			child.Name = parts[index]
			child.Parent = current
		end
		if child == nil then
			return nil, parts[#parts]
		end
		current = child
	end
	return current, parts[#parts]
end

local wanted = {}
for _, path in FOLDERS do
	table.insert(wanted, { Class = "Folder", Path = path })
end
for _, entry in OTHERS do
	table.insert(wanted, entry)
end
for _, entry in SCRIPTS do
	table.insert(wanted, entry)
end

--[[ 1. Look for conflicts before anything is changed. ]]
local conflicts = {}
for _, entry in wanted do
	local parent, name = getParent(entry.Path, false)
	if parent ~= nil then
		local match, blocker, count = find(parent, name, entry.Class)
		if match == nil and blocker ~= nil then
			table.insert(conflicts, string.format("%s is a %s, but a %s is needed. Rename or delete it.", blocker:GetFullName(), blocker.ClassName, entry.Class))
		elseif count > 1 then
			table.insert(conflicts, string.format("%s exists %d times. Keep only one.", match:GetFullName(), count))
		end
	end
end
if #conflicts > 0 then
	error("Package " .. PACKAGE .. " was NOT installed. Nothing was changed. Please fix:\n- " .. table.concat(conflicts, "\n- "), 0)
end

local DEFAULTS = {
	[""] = true,
	['print("Hello world!")'] = true,
	["local module = {}\n\nreturn module"] = true,
}
local function normalize(source)
	return (string.gsub(string.gsub(source, "\r\n", "\n"), "%s+$", ""))
end

local created, updated, unchanged, kept = 0, 0, 0, {}

local function installScript(entry)
	local parent, name = getParent(entry.Path, true)
	local target = find(parent, name, entry.Class)
	if target == nil then
		target = Instance.new(entry.Class)
		target.Name = name
		if target:IsA("BaseScript") then
			target.Enabled = false
		end
		target.Source = entry.Source
		target.Parent = parent
		created += 1
		return
	end
	local current = normalize(target.Source)
	if current == normalize(entry.Source) then
		unchanged += 1
		return
	end
	if not DEFAULTS[current] and not OVERWRITE_EXISTING then
		table.insert(kept, target:GetFullName())
		return
	end
	if target:IsA("BaseScript") then
		target.Enabled = false
	end
	ScriptEditorService:UpdateSourceAsync(target, function()
		return entry.Source
	end)
	updated += 1
end

--[[ 2. Install. One Undo (Ctrl + Z) removes everything again. ]]
local recording = ChangeHistoryService:TryBeginRecording("HuntersHorizonPackage" .. PACKAGE, "Hunter's Horizon package " .. PACKAGE)
local ok, message = pcall(function()
	for _, path in FOLDERS do
		getParent(path .. "/", true)
	end
	for _, entry in OTHERS do
		local parent, name = getParent(entry.Path, true)
		if find(parent, name, entry.Class) == nil then
			local instance = Instance.new(entry.Class)
			instance.Name = name
			instance.Parent = parent
		end
	end
	for _, entry in SCRIPTS do
		installScript(entry)
	end
end)
if recording ~= nil then
	local operation = if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel
	ChangeHistoryService:FinishRecording(recording, operation)
end
if not ok then
	error("Package " .. PACKAGE .. " failed and was undone: " .. tostring(message), 0)
end

--[[ 3. Report. ]]
print(string.format("[Hunter's Horizon] Package %s: %d scripts created, %d updated, %d already up to date.", PACKAGE, created, updated, unchanged))
if #kept > 0 then
	warn("[Hunter's Horizon] These scripts contain other code and were NOT changed:\n- " .. table.concat(kept, "\n- ")
		.. "\nTo replace them, write OVERWRITE_EXISTING = true at the top of the package and run it again.")
end
print("[Hunter's Horizon] Next: " .. NEXT_STEP)
return true
