--!strict
-- InputController: turns keyboard, mouse, gamepad and touch input into simple
-- actions such as "Dash". It knows nothing about movement rules.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local Cleanup = require(Shared.Utilities.Cleanup)
local SharedTypes = require(Shared.Types.SharedTypes)

type InputActionName = SharedTypes.InputActionName
type InputDevice = SharedTypes.InputDevice
type Signal<T...> = SharedTypes.Signal<T...>

type Binding = {
	Action: InputActionName,
	Inputs: { Enum.KeyCode | Enum.UserInputType },
	KeyboardLabel: string,
	GamepadLabel: string,
	-- When true, Roblox's own controls also receive the input.
	PassThrough: boolean,
}

local BINDING_PREFIX = "HuntersHorizon_"
local TOUCH_SOURCE = "Touch"

local BINDINGS: { Binding } = {
	{
		Action = "Jump",
		Inputs = { Enum.KeyCode.Space, Enum.KeyCode.ButtonA },
		KeyboardLabel = "SPACE",
		GamepadLabel = "A",
		-- The normal grounded jump is still performed by Roblox.
		PassThrough = true,
	},
	{
		Action = "Sprint",
		Inputs = { Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3 },
		KeyboardLabel = "SHIFT",
		GamepadLabel = "L3",
		PassThrough = false,
	},
	{
		Action = "Dash",
		Inputs = { Enum.KeyCode.Q, Enum.KeyCode.ButtonB },
		KeyboardLabel = "Q",
		GamepadLabel = "B",
		PassThrough = false,
	},
	{
		Action = "TreeHop",
		Inputs = { Enum.KeyCode.E, Enum.KeyCode.ButtonY },
		KeyboardLabel = "E",
		GamepadLabel = "Y",
		PassThrough = false,
	},
	{
		Action = "LockOn",
		Inputs = { Enum.UserInputType.MouseButton3, Enum.KeyCode.R, Enum.KeyCode.ButtonR3 },
		KeyboardLabel = "R",
		GamepadLabel = "R3",
		PassThrough = false,
	},
	{
		Action = "PreviousTarget",
		Inputs = { Enum.KeyCode.Z, Enum.KeyCode.ButtonL1 },
		KeyboardLabel = "Z",
		GamepadLabel = "L1",
		PassThrough = false,
	},
	{
		Action = "NextTarget",
		Inputs = { Enum.KeyCode.X, Enum.KeyCode.ButtonR1 },
		KeyboardLabel = "X",
		GamepadLabel = "R1",
		PassThrough = false,
	},
}

local InputController = {
	-- Fires once per fresh press, never repeatedly while a button is held.
	ActionBegan = Cleanup.CreateSignal() :: Signal<InputActionName, InputDevice>,
	ActionEnded = Cleanup.CreateSignal() :: Signal<InputActionName, InputDevice>,
	DeviceChanged = Cleanup.CreateSignal() :: Signal<InputDevice>,
}

local bag = Cleanup.CreateBag()
-- For each action: the physical buttons that currently hold it down.
local heldSources: { [InputActionName]: { [string]: InputDevice } } = {}
local currentDevice: InputDevice = "Keyboard"
local isStarted = false

local function getHeldSources(action: InputActionName): { [string]: InputDevice }
	local sources = heldSources[action]
	if sources == nil then
		sources = {}
		heldSources[action] = sources
	end
	return sources
end

local function press(action: InputActionName, source: string, device: InputDevice)
	local sources = getHeldSources(action)
	if sources[source] ~= nil then
		return
	end
	sources[source] = device
	InputController.ActionBegan.Fire(action, device)
end

local function release(action: InputActionName, source: string)
	local sources = getHeldSources(action)
	local device: InputDevice? = sources[source]
	if device == nil then
		return
	end
	sources[source] = nil
	InputController.ActionEnded.Fire(action, device)
end

local function getDeviceForInput(inputType: Enum.UserInputType): InputDevice?
	if inputType == Enum.UserInputType.Touch then
		return "Touch"
	elseif string.sub(inputType.Name, 1, 7) == "Gamepad" then
		return "Gamepad"
	elseif
		inputType == Enum.UserInputType.Keyboard
		or inputType == Enum.UserInputType.MouseMovement
		or inputType == Enum.UserInputType.MouseWheel
		or string.sub(inputType.Name, 1, 11) == "MouseButton"
	then
		return "Keyboard"
	end
	return nil
end

local function getInitialDevice(): InputDevice
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return "Touch"
	elseif UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
		return "Gamepad"
	end
	return "Keyboard"
end

local function setDevice(device: InputDevice)
	if device ~= currentDevice then
		currentDevice = device
		InputController.DeviceChanged.Fire(device)
	end
end

local function bindAction(binding: Binding)
	local actionId = BINDING_PREFIX .. binding.Action
	local result = if binding.PassThrough then Enum.ContextActionResult.Pass else Enum.ContextActionResult.Sink

	local function onInput(
		_: string,
		inputState: Enum.UserInputState,
		inputObject: InputObject
	): Enum.ContextActionResult?
		local source = if inputObject.UserInputType == Enum.UserInputType.MouseButton3
			then inputObject.UserInputType.Name
			else inputObject.KeyCode.Name
		if inputState == Enum.UserInputState.Begin then
			-- Typing in chat or any other text box must never move the character.
			if UserInputService:GetFocusedTextBox() ~= nil then
				return Enum.ContextActionResult.Pass
			end
			press(binding.Action, source, getDeviceForInput(inputObject.UserInputType) or "Keyboard")
		elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
			release(binding.Action, source)
		end
		return result
	end

	ContextActionService:BindActionAtPriority(
		actionId,
		onInput,
		false,
		Enum.ContextActionPriority.High.Value,
		table.unpack(binding.Inputs)
	)
	bag.AddTask(function()
		ContextActionService:UnbindAction(actionId)
	end)
end

function InputController.Init()
	currentDevice = getInitialDevice()
end

function InputController.Start()
	if isStarted then
		return
	end
	isStarted = true
	for _, binding in BINDINGS do
		bindAction(binding)
	end
	-- A key release can be missed while the window or a text box has focus.
	bag.AddConnection(UserInputService.WindowFocusReleased:Connect(InputController.ReleaseAll))
	bag.AddConnection(UserInputService.TextBoxFocused:Connect(function()
		InputController.ReleaseAll()
	end))
	bag.AddConnection(GuiService.MenuOpened:Connect(InputController.ReleaseAll))
	bag.AddConnection(UserInputService.LastInputTypeChanged:Connect(function(inputType: Enum.UserInputType)
		local device: InputDevice? = getDeviceForInput(inputType)
		if device ~= nil then
			setDevice(device)
		end
	end))
end

function InputController.ReleaseAll()
	for _, binding in BINDINGS do
		for source in table.clone(getHeldSources(binding.Action)) do
			release(binding.Action, source)
		end
	end
end

-- True while any button for this action is held. A keyboard key that is no
-- longer physically down is released here, so no input can get stuck.
function InputController.IsHeld(action: InputActionName): boolean
	for source, device in table.clone(getHeldSources(action)) do
		if device ~= "Keyboard" or source == Enum.UserInputType.MouseButton3.Name then
			continue
		end
		local isDown = false
		for _, inputObject in UserInputService:GetKeysPressed() do
			if inputObject.KeyCode.Name == source then
				isDown = true
				break
			end
		end
		if not isDown then
			release(action, source)
		end
	end
	return next(getHeldSources(action)) ~= nil
end

-- Used by the on-screen buttons of MobileControls.
function InputController.PressTouch(action: InputActionName)
	press(action, TOUCH_SOURCE, "Touch")
end

function InputController.ReleaseTouch(action: InputActionName)
	release(action, TOUCH_SOURCE)
end

function InputController.GetDevice(): InputDevice
	return currentDevice
end

-- Text shown on the HUD for an action, or "" on touch screens.
function InputController.GetLabel(action: InputActionName): string
	if currentDevice == "Touch" then
		return ""
	end
	for _, binding in BINDINGS do
		if binding.Action == action then
			return if currentDevice == "Gamepad" then binding.GamepadLabel else binding.KeyboardLabel
		end
	end
	return ""
end

function InputController.Destroy()
	InputController.ReleaseAll()
	bag.Clean()
	isStarted = false
end

return table.freeze(InputController)
