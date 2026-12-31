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
