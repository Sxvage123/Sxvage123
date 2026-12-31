--[[ HUNTER'S HORIZON - MILESTONE 1 - PACKAGE D (9 scripts)
Paste everything into the Studio Command Bar and press Enter while the game is NOT running. ]]

--[[ Set this to true only to replace scripts that you or an older version have changed. ]]
local OVERWRITE_EXISTING = false

local PACKAGE = "D"
local NEXT_STEP = "package E."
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
{ Number = 26, Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers/InputController", Source = [==[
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
]==] },
{ Number = 27, Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers/CharacterController", Source = [==[
--!strict
-- CharacterController: finds the player's current R15 character and tells the
-- other controllers when it appears, dies or is replaced.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local AttributeNames = require(Shared.Constants.AttributeNames)
local CharacterUtils = require(Shared.Utilities.CharacterUtils)
local Cleanup = require(Shared.Utilities.Cleanup)
local SharedTypes = require(Shared.Types.SharedTypes)

type CharacterContext = SharedTypes.CharacterContext
type Signal<T...> = SharedTypes.Signal<T...>

local PART_TIMEOUT = 15
local SERVER_TIMEOUT = 10

local CharacterController = {
	CharacterBound = Cleanup.CreateSignal() :: Signal<CharacterContext>,
	CharacterDied = Cleanup.CreateSignal() :: Signal<CharacterContext>,
	CharacterUnbound = Cleanup.CreateSignal() :: Signal<CharacterContext>,
}

local bag = Cleanup.CreateBag()
local current: CharacterContext? = nil
local bindToken = 0
local isStarted = false

local function unbind()
	bindToken += 1
	local context = current
	if context == nil then
		return
	end
	current = nil
	CharacterController.CharacterUnbound.Fire(context)
	context.Cleanup.Clean()
end

-- The server writes the generation number once it knows the character.
-- Returns 0 when the server never answers; abilities then stay disabled.
local function waitForGeneration(character: Model, token: number): number
	local deadline = os.clock() + SERVER_TIMEOUT
	repeat
		local value: unknown = character:GetAttribute(AttributeNames.Character.CharacterGeneration)
		if type(value) == "number" then
			return value
		end
		task.wait(0.05)
	until token ~= bindToken or os.clock() > deadline
	return 0
end

local function bind(character: Model)
	unbind()
	local token = bindToken

	local parts = CharacterUtils.WaitForParts(character, PART_TIMEOUT)
	if parts == nil then
		if token == bindToken then
			warn("[HuntersHorizon] The character has no Humanoid or HumanoidRootPart.")
		end
		return
	end
	local generation = waitForGeneration(character, token)
	-- Another character may have spawned while we were waiting.
	if token ~= bindToken or character.Parent == nil then
		return
	end
	if generation == 0 then
		warn("[HuntersHorizon] The server did not register the character. Check that ServerBootstrap is enabled.")
	end

	local context: CharacterContext = {
		Character = character,
		Humanoid = parts.Humanoid,
		RootPart = parts.RootPart,
		Generation = generation,
		Cleanup = Cleanup.CreateBag(),
	}
	current = context

	local hasDied = false
	local function onDied()
		if not hasDied and current == context then
			hasDied = true
			CharacterController.CharacterDied.Fire(context)
		end
	end
	context.Cleanup.AddConnection(parts.Humanoid.Died:Connect(onDied))
	CharacterController.CharacterBound.Fire(context)
	if parts.Humanoid.Health <= 0 then
		onDied()
	end
end

function CharacterController.Start()
	if isStarted then
		return
	end
	isStarted = true
	local player = Players.LocalPlayer
	bag.AddConnection(player.CharacterAdded:Connect(bind))
	bag.AddConnection(player.CharacterRemoving:Connect(function(character: Model)
		if current ~= nil and current.Character == character then
			unbind()
		end
	end))
	local existing = player.Character
	if existing ~= nil then
		task.spawn(bind, existing)
	end
end

function CharacterController.GetContext(): CharacterContext?
	return current
end

function CharacterController.Destroy()
	unbind()
	bag.Clean()
	isStarted = false
end

return table.freeze(CharacterController)
]==] },
{ Number = 28, Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers/ResourceController", Source = [==[
--!strict
-- ResourceController: shows stamina immediately while the server stays in
-- charge. Costs that the server has not confirmed yet are only subtracted
-- from the displayed value, so nothing is ever paid twice.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local AttributeNames = require(Shared.Constants.AttributeNames)
local Cleanup = require(Shared.Utilities.Cleanup)
local ResourceConfig = require(Shared.Config.ResourceConfig)
local SharedTypes = require(Shared.Types.SharedTypes)

type ResourceSnapshot = SharedTypes.ResourceSnapshot
type Signal<T...> = SharedTypes.Signal<T...>

-- Server values arrive ten times per second. In between, the value is
-- continued locally for at most this long.
local MAXIMUM_EXTRAPOLATION = 0.3

local ResourceController = {
	StaminaChanged = Cleanup.CreateSignal() :: Signal<ResourceSnapshot>,
	ExhaustionChanged = Cleanup.CreateSignal() :: Signal<boolean>,
}

local bag = Cleanup.CreateBag()
local isStarted = false
local snapshot: ResourceSnapshot = {
	Stamina = ResourceConfig.Stamina.StartingStamina,
	MaxStamina = ResourceConfig.Stamina.MaxStamina,
	IsExhausted = false,
	Revision = 0,
}
local snapshotTime = 0
local lastSpendTime = 0
local drainPerSecond = 0
local pendingSpends: { [number]: number } = {}

local function setSnapshot(newSnapshot: ResourceSnapshot)
	local previous = snapshot
	local now = os.clock()
	if newSnapshot.Stamina < previous.Stamina then
		lastSpendTime = now
	end
	snapshot = newSnapshot
	snapshotTime = now
	if newSnapshot.IsExhausted ~= previous.IsExhausted then
		ResourceController.ExhaustionChanged.Fire(newSnapshot.IsExhausted)
	end
	ResourceController.StaminaChanged.Fire(newSnapshot)
end

local function readAttributes()
	local player = Players.LocalPlayer
	local names = AttributeNames.Player
	local stamina: unknown = player:GetAttribute(names.Stamina)
	local maxStamina: unknown = player:GetAttribute(names.MaxStamina)
	local isExhausted: unknown = player:GetAttribute(names.IsExhausted)
	local revision: unknown = player:GetAttribute(names.ResourceRevision)
	if type(stamina) ~= "number" or type(maxStamina) ~= "number" or type(revision) ~= "number" then
		return
	end
	-- A response may already have delivered something newer.
	if revision < snapshot.Revision then
		return
	end
	setSnapshot({
		Stamina = stamina,
		MaxStamina = maxStamina,
		IsExhausted = isExhausted == true,
		Revision = revision,
	})
end

function ResourceController.Start()
	if isStarted then
		return
	end
	isStarted = true
	bag.AddConnection(
		Players.LocalPlayer:GetAttributeChangedSignal(AttributeNames.Player.ResourceRevision):Connect(readAttributes)
	)
	readAttributes()
end

function ResourceController.UnbindCharacter()
	table.clear(pendingSpends)
	drainPerSecond = 0
end

function ResourceController.GetMaxStamina(): number
	return snapshot.MaxStamina
end

function ResourceController.IsExhausted(): boolean
	return snapshot.IsExhausted
end

-- Best estimate of the current stamina, including unconfirmed costs.
function ResourceController.GetStamina(): number
	local now = os.clock()
	local elapsed = math.min(now - snapshotTime, MAXIMUM_EXTRAPOLATION)
	local stamina = snapshot.Stamina
	if drainPerSecond > 0 then
		stamina -= drainPerSecond * elapsed
	elseif now - lastSpendTime >= ResourceConfig.Stamina.RegenerationDelay then
		stamina += ResourceConfig.Stamina.RegenerationPerSecond * elapsed
	end
	for _, amount in pendingSpends do
		stamina -= amount
	end
	return math.clamp(stamina, 0, snapshot.MaxStamina)
end

function ResourceController.CanSpend(amount: number): boolean
	return not snapshot.IsExhausted and ResourceController.GetStamina() >= amount
end

-- Reserves a cost for a request that was just sent to the server.
function ResourceController.PredictSpend(requestId: number, amount: number)
	if amount > 0 then
		pendingSpends[requestId] = amount
		lastSpendTime = os.clock()
	end
end

-- Drops a reservation without an answer, for example after a timeout.
function ResourceController.ForgetSpend(requestId: number)
	pendingSpends[requestId] = nil
end

-- The server answered: replace the prediction with its real value.
function ResourceController.ApplyResponse(requestId: number, stamina: number, revision: number)
	pendingSpends[requestId] = nil
	if revision > snapshot.Revision then
		setSnapshot({
			Stamina = stamina,
			MaxStamina = snapshot.MaxStamina,
			IsExhausted = snapshot.IsExhausted,
			Revision = revision,
		})
	end
end

-- Tells the prediction which continuous cost is active right now.
function ResourceController.SetDrain(ratePerSecond: number)
	if ratePerSecond ~= drainPerSecond then
		drainPerSecond = ratePerSecond
	end
end

function ResourceController.Destroy()
	bag.Clean()
	ResourceController.UnbindCharacter()
	isStarted = false
end

return table.freeze(ResourceController)
]==] },
{ Number = 29, Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Movement/Sprint", Source = [==[
--!strict
-- Sprint: decides when the player is sprinting and smooths the speed change.
-- It never writes WalkSpeed itself. MovementController combines this speed
-- with every other modifier.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local MathUtils = require(Shared.Utilities.MathUtils)
local MovementConfig = require(Shared.Config.MovementConfig)

export type SprintChange = "Started" | "Stopped" | "None"

local Sprint = {}

local config = MovementConfig.General

local isHeld = false
local isToggled = false
local isActive = false
local stoppedMovingTime = 0
local blockedUntil = 0
local baseSpeed = config.WalkSpeed

-- Keyboard: sprint while the key is down.
function Sprint.SetHeld(held: boolean)
	isHeld = held
end

-- Gamepad and touch: press once to start, press again to stop.
function Sprint.Toggle()
	isToggled = not isToggled
end

-- Returns whether sprinting started or stopped during this update, so that
-- exactly one network message is sent per change.
function Sprint.Update(deltaTime: number, isMoving: boolean, isAllowed: boolean): SprintChange
	stoppedMovingTime = if isMoving then 0 else stoppedMovingTime + deltaTime
	local isStationary = stoppedMovingTime > config.SprintStopGraceTime
	if isStationary or not isAllowed then
		-- A toggled sprint ends here, a held key simply continues later.
		if isActive then
			isToggled = false
		end
	end

	local canContinue = isAllowed and not isStationary and (isHeld or isToggled)
	local change: SprintChange = "None"
	if isActive and not canContinue then
		isActive = false
		change = "Stopped" :: SprintChange
	elseif not isActive and canContinue and isMoving and os.clock() >= blockedUntil then
		isActive = true
		change = "Started" :: SprintChange
	end

	local goal = if isActive then config.SprintSpeed else config.WalkSpeed
	local difference = config.SprintSpeed - config.WalkSpeed
	local duration = if isActive then config.SprintAccelerationTime else config.SprintDecelerationTime
	baseSpeed = MathUtils.MoveTowards(baseSpeed, goal, difference / duration * deltaTime)
	return change
end

-- Ends the sprint because the server refused it. Waits before trying again.
function Sprint.Cancel(retryDelay: number)
	isActive = false
	isToggled = false
	blockedUntil = os.clock() + retryDelay
end

function Sprint.IsActive(): boolean
	return isActive
end

-- Smoothed walking or sprinting speed, before any modifiers.
function Sprint.GetBaseSpeed(): number
	return baseSpeed
end

function Sprint.Reset()
	isToggled = false
	isActive = false
	stoppedMovingTime = 0
	blockedUntil = 0
	baseSpeed = config.WalkSpeed
end

return table.freeze(Sprint)
]==] },
{ Number = 30, Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Movement/DoubleJump", Source = [==[
--!strict
-- DoubleJump: one extra jump per airborne cycle.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local MovementConfig = require(Shared.Config.MovementConfig)
local MovementTypes = require(Shared.Types.MovementTypes)
local RaycastUtils = require(Shared.Utilities.RaycastUtils)
local SharedTypes = require(Shared.Types.SharedTypes)

type CharacterContext = SharedTypes.CharacterContext
type Reason = MovementTypes.Reason

local DoubleJump = {}

local config = MovementConfig.DoubleJump

type Binding = { Context: CharacterContext, Params: RaycastParams }

local binding: Binding? = nil
local jumpsUsed = 0
local readyAt = 0
local startedAt = 0

function DoubleJump.BindCharacter(context: CharacterContext, params: RaycastParams)
	binding = { Context = context, Params = params }
	DoubleJump.ResetAllowance()
	readyAt = 0
end

function DoubleJump.UnbindCharacter()
	binding = nil
end

-- Called after a confirmed landing.
function DoubleJump.ResetAllowance()
	jumpsUsed = 0
end

function DoubleJump.GetRemaining(): number
	return math.max(0, config.MaximumExtraJumps - jumpsUsed)
end

-- Returns nil when a double jump is possible, otherwise the reason.
function DoubleJump.GetBlocker(airTime: number): Reason?
	if not config.Enabled then
		return "Disabled"
	elseif airTime < config.MinimumAirTime then
		return "NotAirborne"
	elseif jumpsUsed >= config.MaximumExtraJumps then
		return "AirActionUsed"
	elseif os.clock() < readyAt then
		return "Cooldown"
	end
	return nil
end

function DoubleJump.Perform()
	local bound = binding
	if bound == nil then
		return
	end
	local rootPart = bound.Context.RootPart
	-- Below a low ceiling only as much speed is used as fits under it.
	local fullHeight = config.VerticalVelocity ^ 2 / (2 * Workspace.Gravity)
	local clearance = RaycastUtils.GetCeilingClearance(rootPart, fullHeight, bound.Params)
	local fittingVelocity = math.sqrt(2 * Workspace.Gravity * clearance)
	local vertical = math.clamp(fittingVelocity, config.MinimumVerticalVelocity, config.VerticalVelocity)

	local velocity = rootPart.AssemblyLinearVelocity
	rootPart.AssemblyLinearVelocity = Vector3.new(velocity.X, vertical, velocity.Z)
	jumpsUsed += 1
	startedAt = os.clock()
	readyAt = startedAt + config.InputCooldown
end

-- The server refused the jump: stop rising, without moving the character.
function DoubleJump.Rollback(reason: Reason)
	local bound = binding
	if bound ~= nil and os.clock() - startedAt < 0.6 then
		local rootPart = bound.Context.RootPart
		local velocity = rootPart.AssemblyLinearVelocity
		if velocity.Y > 0 then
			rootPart.AssemblyLinearVelocity = Vector3.new(velocity.X, 0, velocity.Z)
		end
	end
	-- The jump did not happen, so it becomes available again, unless the
	-- server says that it was already used.
	if reason ~= "AirActionUsed" then
		jumpsUsed = math.max(0, jumpsUsed - 1)
	end
end

return table.freeze(DoubleJump)
]==] },
{ Number = 31, Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Movement/AirDash", Source = [==[
--!strict
-- AirDash: short directional dashes, on the ground and in the air.
-- Both variants share one cooldown and one physics constraint.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local CharacterUtils = require(Shared.Utilities.CharacterUtils)
local MathUtils = require(Shared.Utilities.MathUtils)
local MovementConfig = require(Shared.Config.MovementConfig)
local MovementTypes = require(Shared.Types.MovementTypes)
local RaycastUtils = require(Shared.Utilities.RaycastUtils)
local SharedTypes = require(Shared.Types.SharedTypes)

type CharacterContext = SharedTypes.CharacterContext
type Reason = MovementTypes.Reason

type DashSession = {
	Direction: Vector3,
	Speed: number,
	IsAirDash: boolean,
	Duration: number,
	Elapsed: number,
	IsFinishing: boolean,
}

local AirDash = {}

local config = MovementConfig.Dash

type Binding = {
	Context: CharacterContext,
	Params: RaycastParams,
	Constraint: LinearVelocity,
}

local binding: Binding? = nil
local session: DashSession? = nil
local dashesUsed = 0
local readyAt = 0

function AirDash.BindCharacter(context: CharacterContext, params: RaycastParams)
	dashesUsed = 0
	readyAt = 0

	local attachment = Instance.new("Attachment")
	attachment.Name = "HH_DashAttachment"
	attachment.Parent = context.RootPart
	context.Cleanup.AddInstance(attachment)

	local velocity = Instance.new("LinearVelocity")
	velocity.Name = "HH_DashVelocity"
	velocity.Attachment0 = attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.ForceLimitsEnabled = false
	velocity.PrimaryTangentAxis = Vector3.xAxis
	velocity.SecondaryTangentAxis = Vector3.zAxis
	velocity.Enabled = false
	velocity.Parent = context.RootPart
	context.Cleanup.AddInstance(velocity)
	binding = { Context = context, Params = params, Constraint = velocity }
end

function AirDash.UnbindCharacter()
	AirDash.Stop(false)
	binding = nil
end

function AirDash.ResetAllowance()
	dashesUsed = 0
end

function AirDash.GetRemaining(): number
	return math.max(0, config.MaximumAirDashes - dashesUsed)
end

-- Seconds until the next dash is possible.
function AirDash.GetCooldown(): number
	return math.max(0, readyAt - os.clock())
end

function AirDash.IsActive(): boolean
	return session ~= nil
end

function AirDash.GetBlocker(isAirDash: boolean): Reason?
	if not config.Enabled then
		return "Disabled"
	elseif os.clock() < readyAt then
		return "Cooldown"
	elseif isAirDash and dashesUsed >= config.MaximumAirDashes then
		return "AirActionUsed"
	end
	return nil
end

-- How far the character can dash before touching something solid.
function AirDash.GetFreeDistance(direction: Vector3, distance: number): number
	local bound = binding
	if bound == nil then
		return 0
	end
	local rootPart = bound.Context.RootPart
	local rootHeight = CharacterUtils.GetRootHeight(bound.Context.Humanoid, rootPart)
	local reach = distance + config.CollisionPadding
	local free = RaycastUtils.SweepBody(rootPart, rootHeight, direction, reach, bound.Params)
	if free >= reach then
		return distance
	end
	return math.max(0, free - config.CollisionPadding)
end

-- Starts a dash and returns its duration, or nil when there is no room.
function AirDash.Start(direction: Vector3, isAirDash: boolean): number?
	local bound = binding
	if bound == nil then
		return nil
	end
	local speed = if isAirDash then config.AirDashSpeed else config.GroundDashSpeed
	local fullDistance = speed * config.DashDuration
	local distance = AirDash.GetFreeDistance(direction, fullDistance)
	if distance < config.MinimumDashDistance then
		return nil
	end

	local duration = distance / speed
	session = {
		Direction = direction,
		Speed = speed,
		IsAirDash = isAirDash,
		Duration = duration,
		Elapsed = 0,
		IsFinishing = false,
	}
	readyAt = os.clock() + config.DashCooldown
	if isAirDash then
		dashesUsed += 1
	end

	-- An air dash stays level. A ground dash only controls the horizontal
	-- speed, so gravity and the ground still shape the movement.
	bound.Constraint.VelocityConstraintMode = if isAirDash
		then Enum.VelocityConstraintMode.Vector
		else Enum.VelocityConstraintMode.Plane
	return duration
end

-- Runs before every physics step. Returns true when the dash has just ended.
function AirDash.Step(deltaTime: number): boolean
	local active = session
	local bound = binding
	if active == nil or bound == nil then
		return false
	end
	if active.IsFinishing or active.Elapsed >= active.Duration then
		AirDash.Stop(true)
		return true
	end

	-- The last step is shortened, so the distance is equal at any frame rate.
	local stepTime = math.min(deltaTime, active.Duration - active.Elapsed)
	local stepDistance = active.Speed * stepTime
	local freeDistance = AirDash.GetFreeDistance(active.Direction, stepDistance)
	if freeDistance < stepDistance then
		stepDistance = freeDistance
		active.IsFinishing = true
	end
	active.Elapsed += deltaTime

	local velocity = active.Direction * (stepDistance / math.max(deltaTime, 1e-3))
	bound.Constraint.VectorVelocity = velocity
	bound.Constraint.PlaneVelocity = Vector2.new(velocity.X, velocity.Z)
	bound.Constraint.Enabled = true
	return false
end

-- Removes the dash force. A completed dash keeps part of its momentum.
function AirDash.Stop(keepMomentum: boolean)
	local active = session
	session = nil
	local bound = binding
	if bound == nil then
		return
	end
	bound.Constraint.Enabled = false
	if active == nil then
		return
	end
	local rootPart = bound.Context.RootPart
	local multiplier = if keepMomentum and not active.IsFinishing then config.DashEndMomentumMultiplier else 0
	local horizontal = active.Direction * (active.Speed * multiplier)
	local vertical = math.min(rootPart.AssemblyLinearVelocity.Y, 0)
	rootPart.AssemblyLinearVelocity = MathUtils.Flatten(horizontal) + Vector3.yAxis * vertical
end

-- The server refused the dash.
function AirDash.Rollback(isAirDash: boolean, reason: Reason)
	AirDash.Stop(false)
	if isAirDash and reason ~= "AirActionUsed" then
		dashesUsed = math.max(0, dashesUsed - 1)
	end
	if reason ~= "Cooldown" then
		readyAt = 0
	end
end

return table.freeze(AirDash)
]==] },
{ Number = 32, Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Movement/WallRun", Source = [==[
--!strict
-- WallRun: running along tagged walls, and jumping off them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local CharacterUtils = require(Shared.Utilities.CharacterUtils)
local CooldownUtils = require(Shared.Utilities.CooldownUtils)
local MathUtils = require(Shared.Utilities.MathUtils)
local MovementConfig = require(Shared.Config.MovementConfig)
local MovementTypes = require(Shared.Types.MovementTypes)
local RaycastUtils = require(Shared.Utilities.RaycastUtils)
local SharedTypes = require(Shared.Types.SharedTypes)

type CharacterContext = SharedTypes.CharacterContext
type WallContact = MovementTypes.WallContact
type WallSide = MovementTypes.WallSide

export type WallRunExit = "Released" | "Expired" | "WallLost" | "Obstructed" | "Grounded"

type Binding = {
	Context: CharacterContext,
	Params: RaycastParams,
	Constraint: LinearVelocity,
}

type WallRunSession = {
	Part: BasePart,
	Side: WallSide,
	Normal: Vector3,
	Tangent: Vector3,
	ContactPosition: Vector3,
	Speed: number,
	VerticalSpeed: number,
	Elapsed: number,
	-- Time since the jump button was released, or nil while it is held.
	ReleasedTime: number?,
}

local WallRun = {}

local config = MovementConfig.WallRun

-- Extra reach while already running, so small gaps do not end the run.
local TRACKING_REACH = 1
local SPEED_RESPONSE = 8
local SEPARATION_RESPONSE = 10
local MAXIMUM_SEPARATION_SPEED = 14

local binding: Binding? = nil
local session: WallRunSession? = nil
local wallCooldowns = CooldownUtils.CreateTracker()
-- Remaining time of the push that follows a wall jump.
local pushTime = 0

function WallRun.BindCharacter(context: CharacterContext, params: RaycastParams)
	local attachment = Instance.new("Attachment")
	attachment.Name = "HH_WallRunAttachment"
	attachment.Parent = context.RootPart
	context.Cleanup.AddInstance(attachment)

	local velocity = Instance.new("LinearVelocity")
	velocity.Name = "HH_WallRunVelocity"
	velocity.Attachment0 = attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.ForceLimitsEnabled = false
	velocity.PrimaryTangentAxis = Vector3.xAxis
	velocity.SecondaryTangentAxis = Vector3.zAxis
	velocity.Enabled = false
	velocity.Parent = context.RootPart
	context.Cleanup.AddInstance(velocity)

	binding = { Context = context, Params = params, Constraint = velocity }
	wallCooldowns.ClearAll()
	pushTime = 0
end

function WallRun.UnbindCharacter()
	WallRun.Stop()
	WallRun.CancelPush()
	wallCooldowns.ClearAll()
	binding = nil
end

function WallRun.IsActive(): boolean
	return session ~= nil
end

function WallRun.GetSide(): WallSide?
	local active = session
	if active == nil then
		return nil
	end
	return active.Side
end

function WallRun.GetTangent(): Vector3?
	local active = session
	if active == nil then
		return nil
	end
	return active.Tangent
end

function WallRun.GetNormal(): Vector3?
	local active = session
	if active == nil then
		return nil
	end
	return active.Normal
end

function WallRun.GetContactPosition(): Vector3?
	local active = session
	if active == nil then
		return nil
	end
	return active.ContactPosition
end

-- Direction along the wall that matches the current travel direction.
local function getTangent(normal: Vector3, travel: Vector3): Vector3
	local tangent = normal:Cross(Vector3.yAxis).Unit
	return if tangent:Dot(travel) < 0 then -tangent else tangent
end

-- Returns a usable wall next to the airborne character, or nil.
function WallRun.FindEntry(airTime: number): WallContact?
	local bound = binding
	if bound == nil or not config.Enabled or session ~= nil or airTime < config.MinimumAirTime then
		return nil
	end
	local rootPart = bound.Context.RootPart
	local horizontal = MathUtils.Flatten(rootPart.AssemblyLinearVelocity)
	if horizontal.Magnitude < config.MinimumForwardSpeed then
		return nil
	end
	local contact = RaycastUtils.FindWall(rootPart, horizontal.Unit, config.DetectionDistance, nil, bound.Params)
	if contact == nil or not wallCooldowns.IsReady(contact.Part, os.clock()) then
		return nil
	end
	-- Running straight into a wall is not a wall-run.
	if horizontal:Dot(getTangent(contact.Normal, horizontal)) < config.MinimumForwardSpeed then
		return nil
	end
	return contact
end

function WallRun.Start(contact: WallContact)
	local bound = binding
	if bound == nil then
		return
	end
	local velocity = bound.Context.RootPart.AssemblyLinearVelocity
	local horizontal = MathUtils.Flatten(velocity)
	local tangent = getTangent(contact.Normal, horizontal)
	WallRun.CancelPush()
	session = {
		Part = contact.Part,
		Side = contact.Side,
		Normal = contact.Normal,
		Tangent = tangent,
		ContactPosition = contact.Position,
		Speed = math.min(horizontal:Dot(tangent), config.WallRunSpeed),
		VerticalSpeed = math.clamp(velocity.Y, -config.MaximumFallSpeed, config.MaximumClimbSpeed),
		Elapsed = 0,
		ReleasedTime = nil,
	}
	bound.Constraint.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
end

-- The jump button was released. The run continues for the short grace period.
function WallRun.OnJumpReleased()
	local active = session
	if active ~= nil and active.ReleasedTime == nil then
		active.ReleasedTime = 0
	end
end

-- Runs before every physics step. Returns why the run ended, or nil.
function WallRun.Step(deltaTime: number): WallRunExit?
	local bound = binding
	if bound == nil then
		return nil
	end
	local active = session
	if active == nil then
		if pushTime > 0 then
			pushTime -= deltaTime
			if pushTime <= 0 then
				WallRun.CancelPush()
			end
		end
		return nil
	end

	local rootPart = bound.Context.RootPart
	local rootHeight = CharacterUtils.GetRootHeight(bound.Context.Humanoid, rootPart)
	active.Elapsed += deltaTime
	if active.Elapsed >= config.MaximumDuration then
		return "Expired"
	end
	if active.ReleasedTime ~= nil then
		active.ReleasedTime += deltaTime
		if active.ReleasedTime > config.ReleaseGracePeriod then
			return "Released"
		end
	end

	local reach = config.DetectionDistance + TRACKING_REACH
	local contact = RaycastUtils.FindWall(rootPart, active.Tangent, reach, active.Side, bound.Params)
	if contact == nil then
		return "WallLost"
	end
	active.Part = contact.Part
	active.Normal = contact.Normal
	active.Tangent = getTangent(contact.Normal, active.Tangent)
	active.ContactPosition = contact.Position

	active.Speed = MathUtils.Damp(active.Speed, config.WallRunSpeed, SPEED_RESPONSE, deltaTime)
	local gravity = Workspace.Gravity * config.GravityMultiplier
	active.VerticalSpeed = math.max(active.VerticalSpeed - gravity * deltaTime, -config.MaximumFallSpeed)

	local lookAhead = active.Speed * deltaTime + rootPart.Size.Z
	if RaycastUtils.SweepBody(rootPart, rootHeight, active.Tangent, lookAhead, bound.Params) < lookAhead then
		return "Obstructed"
	end
	if active.VerticalSpeed <= 0 and RaycastUtils.ProbeGround(rootPart, rootHeight, 1, bound.Params).IsGrounded then
		return "Grounded"
	end

	-- Steers toward the ideal distance: never into the wall, never away.
	local separationSpeed = math.clamp(
		(config.WallSeparation - contact.Distance) * SEPARATION_RESPONSE,
		-MAXIMUM_SEPARATION_SPEED,
		MAXIMUM_SEPARATION_SPEED
	)
	bound.Constraint.VectorVelocity = active.Tangent * active.Speed
		+ Vector3.yAxis * active.VerticalSpeed
		+ active.Normal * separationSpeed
	bound.Constraint.Enabled = true
	return nil
end

-- Ends the run. The same wall is unavailable for a moment afterwards.
function WallRun.Stop()
	local active = session
	if active == nil then
		return
	end
	session = nil
	wallCooldowns.Start(active.Part, config.SameWallCooldown, os.clock())
	local bound = binding
	if bound ~= nil then
		bound.Constraint.Enabled = false
	end
end

-- Launches up and away from the wall while keeping the forward momentum.
function WallRun.Jump(): Vector3?
	local bound = binding
	local active = session
	if bound == nil or active == nil then
		return nil
	end
	local horizontal = active.Tangent * (active.Speed * config.WallJumpMomentumMultiplier)
		+ active.Normal * config.WallJumpOutwardVelocity
	WallRun.Stop()

	bound.Context.RootPart.AssemblyLinearVelocity = horizontal + Vector3.yAxis * config.WallJumpVerticalVelocity
	-- Holds the horizontal push briefly. Gravity keeps working normally.
	bound.Constraint.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	bound.Constraint.PlaneVelocity = Vector2.new(horizontal.X, horizontal.Z)
	bound.Constraint.Enabled = true
	pushTime = config.WallJumpControlTime
	return horizontal.Unit
end

function WallRun.CancelPush()
	pushTime = 0
	local bound = binding
	if bound ~= nil and session == nil then
		bound.Constraint.Enabled = false
	end
end

-- The server refused a wall jump: stop rising, without moving the character.
function WallRun.RollbackJump()
	WallRun.CancelPush()
	local bound = binding
	if bound ~= nil then
		local rootPart = bound.Context.RootPart
		local velocity = rootPart.AssemblyLinearVelocity
		rootPart.AssemblyLinearVelocity = Vector3.new(velocity.X, math.min(velocity.Y, 0), velocity.Z)
	end
end

return table.freeze(WallRun)
]==] },
{ Number = 33, Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Movement/TreeHop", Source = [==[
--!strict
-- TreeHop: finds the best branch in view and flies there on a real ballistic
-- arc. The arc is calculated from Workspace.Gravity before take-off.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local CharacterUtils = require(Shared.Utilities.CharacterUtils)
local Cleanup = require(Shared.Utilities.Cleanup)
local CooldownUtils = require(Shared.Utilities.CooldownUtils)
local MathUtils = require(Shared.Utilities.MathUtils)
local MovementConfig = require(Shared.Config.MovementConfig)
local MovementTypes = require(Shared.Types.MovementTypes)
local RaycastUtils = require(Shared.Utilities.RaycastUtils)
local SharedTypes = require(Shared.Types.SharedTypes)
local TagNames = require(Shared.Constants.TagNames)

type CharacterContext = SharedTypes.CharacterContext
type Reason = MovementTypes.Reason
type TreeHopPlan = MovementTypes.TreeHopPlan
type TreeHopResult = MovementTypes.TreeHopResult

export type TreeHopExit = "Landed" | "Obstructed" | "NodeLost"

type Binding = {
	Context: CharacterContext,
	Params: RaycastParams,
	Constraint: LinearVelocity,
}

type HopSession = {
	Plan: TreeHopPlan,
	Origin: Vector3,
	Elapsed: number,
	HasLanded: boolean,
}

type ScoredNode = { Node: Attachment, Score: number }

local TreeHop = {}

local config = MovementConfig.TreeHop
local COOLDOWN_KEY = "TreeHop"

local bag = Cleanup.CreateBag()
local nodes: { [Attachment]: boolean } = {}
local binding: Binding? = nil
local session: HopSession? = nil
local cooldowns = CooldownUtils.CreateTracker()
local chainCount = 0
local lastHopEndedAt = -math.huge
local candidate: Attachment? = nil
local isStarted = false

-- Keeps a list of streamed-in nodes, so the world is never searched.
function TreeHop.Start()
	if isStarted then
		return
	end
	isStarted = true
	local function addNode(instance: Instance)
		if instance:IsA("Attachment") then
			nodes[instance] = true
		end
	end
	local function removeNode(instance: Instance)
		if instance:IsA("Attachment") then
			nodes[instance] = nil
			if candidate == instance then
				candidate = nil
			end
		end
	end
	bag.AddConnection(CollectionService:GetInstanceAddedSignal(TagNames.TreeHopNode):Connect(addNode))
	bag.AddConnection(CollectionService:GetInstanceRemovedSignal(TagNames.TreeHopNode):Connect(removeNode))
	for _, instance in CollectionService:GetTagged(TagNames.TreeHopNode) do
		addNode(instance)
	end
end

function TreeHop.Destroy()
	bag.Clean()
	table.clear(nodes)
	candidate = nil
	isStarted = false
end

function TreeHop.BindCharacter(context: CharacterContext, params: RaycastParams)
	local attachment = Instance.new("Attachment")
	attachment.Name = "HH_TreeHopAttachment"
	attachment.Parent = context.RootPart
	context.Cleanup.AddInstance(attachment)

	local velocity = Instance.new("LinearVelocity")
	velocity.Name = "HH_TreeHopVelocity"
	velocity.Attachment0 = attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.ForceLimitsEnabled = false
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	velocity.Enabled = false
	velocity.Parent = context.RootPart
	context.Cleanup.AddInstance(velocity)

	binding = { Context = context, Params = params, Constraint = velocity }
	cooldowns.ClearAll()
	chainCount = 0
	lastHopEndedAt = -math.huge
end

function TreeHop.UnbindCharacter()
	TreeHop.Stop(false)
	cooldowns.ClearAll()
	candidate = nil
	binding = nil
end

function TreeHop.IsActive(): boolean
	return session ~= nil
end

-- The best reachable branch from the latest scan, or nil.
function TreeHop.GetCandidate(): Attachment?
	return candidate
end

function TreeHop.ClearCandidate()
	candidate = nil
end

function TreeHop.GetTravelDirection(): Vector3?
	local active = session
	if active == nil then
		return nil
	end
	return MathUtils.FlatUnit(active.Plan.LaunchVelocity, -Vector3.zAxis)
end

function TreeHop.GetBlocker(): Reason?
	if not config.Enabled then
		return "Disabled"
	end
	local now = os.clock()
	if session ~= nil or not cooldowns.IsReady(COOLDOWN_KEY, now) then
		return "Cooldown"
	end
	if chainCount >= config.MaximumChainCount and now - lastHopEndedAt < config.ChainResetTime then
		return "ChainLimit"
	end
	return nil
end

local function planHop(bound: Binding, node: Attachment): TreeHopResult
	local rootPart = bound.Context.RootPart
	local rootHeight = CharacterUtils.GetRootHeight(bound.Context.Humanoid, rootPart)
	return RaycastUtils.PlanTreeHop(rootPart, rootHeight, node, 0, 1, bound.Params)
end

-- Cheap checks and scoring. Returns nil when the node cannot be used.
local function scoreNode(bound: Binding, camera: Camera, node: Attachment, now: number): number?
	if not RaycastUtils.IsValidNode(node) or not cooldowns.IsReady(node, now) then
		return nil
	end
	local nodePosition = node.WorldPosition
	local rootPart = bound.Context.RootPart
	local offset = nodePosition - rootPart.Position
	local distance = offset.Magnitude
	if distance > config.MaximumDetectionDistance + 5 or distance < config.MinimumDetectionDistance then
		return nil
	end
	local cameraFrame = camera.CFrame
	if MathUtils.AngleBetweenDegrees(cameraFrame.LookVector, nodePosition - cameraFrame.Position) > config.TargetConeDegrees then
		return nil
	end
	local viewportPoint, isOnScreen = camera:WorldToViewportPoint(nodePosition)
	if not isOnScreen or viewportPoint.Z <= 0 then
		return nil
	end
	-- The branch itself may hide the landing point when seen from below.
	local headPosition = rootPart.Position + Vector3.yAxis * rootPart.Size.Y * 0.75
	if not RaycastUtils.HasLineOfSight(headPosition, nodePosition + Vector3.yAxis * 0.5, node.Parent, bound.Params) then
		return nil
	end

	local center = camera.ViewportSize / 2
	local screenOffset = (Vector2.new(viewportPoint.X, viewportPoint.Y) - center).Magnitude
	local screenScore = 1 - MathUtils.Clamp01(screenOffset / math.max(center.Magnitude, 1))
	local distanceScore = 1 - MathUtils.Clamp01(distance / config.MaximumDetectionDistance)
	local facing = MathUtils.FlatUnit(rootPart.CFrame.LookVector, -Vector3.zAxis)
	local facingScore = (facing:Dot(MathUtils.FlatUnit(offset, facing)) + 1) / 2
	return screenScore * config.ScreenCenterWeight
		+ distanceScore * config.DistanceWeight
		+ facingScore * config.FacingWeight
end

-- Picks the best branch. Only the highest-scoring few get a full arc check.
function TreeHop.Scan(camera: Camera)
	candidate = nil
	local bound = binding
	if bound == nil then
		return
	end
	local now = os.clock()
	local scored: { ScoredNode } = {}
	for node in nodes do
		local score = scoreNode(bound, camera, node, now)
		if score ~= nil then
			table.insert(scored, { Node = node, Score = score })
		end
	end
	table.sort(scored, function(a: ScoredNode, b: ScoredNode): boolean
		return a.Score > b.Score
	end)
	for index = 1, math.min(#scored, config.PathChecksPerScan) do
		local node = scored[index].Node
		if planHop(bound, node).Plan ~= nil then
			candidate = node
			return
		end
	end
end

-- Takes off toward a node. Returns the plan, or nil when it became invalid.
function TreeHop.Begin(node: Attachment): TreeHopPlan?
	local bound = binding
	if bound == nil then
		return nil
	end
	local plan = planHop(bound, node).Plan
	if plan == nil then
		return nil
	end
	local now = os.clock()
	if now - lastHopEndedAt >= config.ChainResetTime then
		chainCount = 0
	end
	chainCount += 1
	cooldowns.Start(COOLDOWN_KEY, config.Cooldown, now)
	cooldowns.Start(node, config.ChainResetTime, now)
	candidate = nil

	session = { Plan = plan, Origin = bound.Context.RootPart.Position, Elapsed = 0, HasLanded = false }
	bound.Context.Humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	return plan
end

-- Runs before every physics step. Returns why the hop ended, or nil.
function TreeHop.Step(deltaTime: number): TreeHopExit?
	local active = session
	local bound = binding
	if active == nil or bound == nil then
		return nil
	end
	local plan = active.Plan
	if active.Elapsed >= plan.TravelTime then
		active.HasLanded = true
		return "Landed"
	end
	-- The branch may be destroyed or streamed out during the flight.
	if not RaycastUtils.IsValidNode(plan.Node) then
		return "NodeLost"
	end

	local rootPart = bound.Context.RootPart
	local position = rootPart.Position
	local gravity = Workspace.Gravity
	local expected = MathUtils.GetArcPosition(active.Origin, plan.LaunchVelocity, gravity, active.Elapsed)
	if (position - expected).Magnitude > config.MaximumDeviation then
		return "Obstructed"
	end

	-- Aim at the point on the arc that belongs to the end of this step. The
	-- path is therefore the same at every frame rate.
	local nextElapsed = math.min(active.Elapsed + deltaTime, plan.TravelTime)
	local nextPosition = MathUtils.GetArcPosition(active.Origin, plan.LaunchVelocity, gravity, nextElapsed)
	local movement = nextPosition - position
	local rootHeight = CharacterUtils.GetRootHeight(bound.Context.Humanoid, rootPart)
	if not RaycastUtils.IsPathClear(position, movement, rootPart, rootHeight, 0.9, bound.Params) then
		return "Obstructed"
	end
	active.Elapsed += deltaTime
	bound.Constraint.VectorVelocity = movement / math.max(deltaTime, 1e-3)
	bound.Constraint.Enabled = true
	return nil
end

-- Ends the hop. After a landing, a little forward momentum remains.
function TreeHop.Stop(hasLanded: boolean)
	local active = session
	session = nil
	local bound = binding
	if bound == nil then
		return
	end
	bound.Constraint.Enabled = false
	if active == nil then
		return
	end
	lastHopEndedAt = os.clock()
	local rootPart = bound.Context.RootPart
	local velocity = rootPart.AssemblyLinearVelocity
	local horizontal = MathUtils.Flatten(velocity) * config.LandingMomentumMultiplier
	local vertical = if hasLanded then math.min(velocity.Y, 0) * 0.25 else math.min(velocity.Y, 0)
	rootPart.AssemblyLinearVelocity = horizontal + Vector3.yAxis * vertical
end

-- The server refused the hop. The chain and cooldown are given back.
function TreeHop.Rollback(node: Attachment?, reason: Reason)
	TreeHop.Stop(false)
	if reason == "ChainLimit" then
		chainCount = config.MaximumChainCount
	else
		chainCount = math.max(0, chainCount - 1)
	end
	if node ~= nil and reason ~= "Cooldown" then
		cooldowns.Clear(node)
	end
end

return table.freeze(TreeHop)
]==] },
{ Number = 34, Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers/MovementController", Source = [==[
--!strict
-- MovementController: the client's movement state machine.
--   * reacts to input and starts movement immediately (prediction),
--   * asks the server for permission and undoes anything it refuses,
--   * is the only script that writes WalkSpeed, JumpPower and AutoRotate.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local AttributeNames = require(Shared.Constants.AttributeNames)
local CharacterUtils = require(Shared.Utilities.CharacterUtils)
local Cleanup = require(Shared.Utilities.Cleanup)
local MathUtils = require(Shared.Utilities.MathUtils)
local MovementConfig = require(Shared.Config.MovementConfig)
local MovementTypes = require(Shared.Types.MovementTypes)
local RaycastUtils = require(Shared.Utilities.RaycastUtils)
local ResourceConfig = require(Shared.Config.ResourceConfig)
local SharedTypes = require(Shared.Types.SharedTypes)
local StateNames = require(Shared.Constants.StateNames)

local InputController = require(script.Parent.InputController)
local ResourceController = require(script.Parent.ResourceController)

local movementFolder = script.Parent.Parent.Movement
local AirDash = require(movementFolder.AirDash)
local DoubleJump = require(movementFolder.DoubleJump)
local Sprint = require(movementFolder.Sprint)
local TreeHop = require(movementFolder.TreeHop)
local WallRun = require(movementFolder.WallRun)

type ActionName = MovementTypes.ActionName
type CharacterContext = SharedTypes.CharacterContext
type InputActionName = SharedTypes.InputActionName
type InputDevice = SharedTypes.InputDevice
type MovementActionEvent = MovementTypes.MovementActionEvent
type MovementRequest = MovementTypes.MovementRequest
type MovementResponse = MovementTypes.MovementResponse
type MovementStateName = MovementTypes.MovementStateName
type Reason = MovementTypes.Reason
type Signal<T...> = SharedTypes.Signal<T...>
type WallContact = MovementTypes.WallContact

export type AirActions = {
	JumpsRemaining: number,
	DashesRemaining: number,
}

type PendingRequest = {
	Action: ActionName,
	SentAt: number,
	Node: Attachment?,
}

-- Restrictions that the server writes to the character.
type ServerFlags = {
	IsStunned: boolean,
	IsMovementLocked: boolean,
	SpeedMultiplier: number,
}

type Binding = {
	Context: CharacterContext,
	Params: RaycastParams,
	Facing: AlignOrientation,
	Flags: ServerFlags,
	IsDead: boolean,
}

local SPRINT_RETRY_DELAY = 0.5
local MINIMUM_MOVE_INPUT = 0.1

local movementRemotes = ReplicatedStorage.HuntersHorizon.Remotes.Movement
local requestRemote: RemoteEvent = movementRemotes.MovementRequest
local responseRemote: RemoteEvent = movementRemotes.MovementResponse

local MovementController = {
	StateChanged = Cleanup.CreateSignal() :: Signal<MovementStateName>,
	ActionStarted = Cleanup.CreateSignal() :: Signal<MovementActionEvent>,
	ActionCancelled = Cleanup.CreateSignal() :: Signal<ActionName, Reason>,
	Landed = Cleanup.CreateSignal() :: Signal<Vector3>,
}

local general = MovementConfig.General
local bag = Cleanup.CreateBag()
local isStarted = false

local binding: Binding? = nil
local state: MovementStateName = "Idle"

local lastRequestId = 0
local pending: { [number]: PendingRequest } = {}
-- The newest request of each action. Only the newest one can be rolled back.
local latestRequest: { [ActionName]: number } = {}

local isGrounded = false
local groundedTime = 0
local lastGroundedAt = 0
-- True after a jump or wall jump, so that coyote time cannot add another.
local leftGroundByJump = false
local jumpBufferedUntil = 0
local scanTime = 0

local speedModifiers: { [string]: number } = {}
local lockOnProvider: (() -> Vector3?)? = nil

------------------------------------------------------------------------------
-- Requests and predictions
------------------------------------------------------------------------------

local function sendRequest(bound: Binding, action: ActionName, cost: number, fields: {
	Direction: Vector3?,
	TargetNode: Attachment?,
	WallSide: MovementTypes.WallSide?,
}?)
	lastRequestId += 1
	local request: MovementRequest = {
		Action = action,
		RequestId = lastRequestId,
		CharacterGeneration = bound.Context.Generation,
		Direction = if fields ~= nil then fields.Direction else nil,
		TargetNode = if fields ~= nil then fields.TargetNode else nil,
		WallSide = if fields ~= nil then fields.WallSide else nil,
	}
	pending[lastRequestId] = { Action = action, SentAt = os.clock(), Node = request.TargetNode }
	latestRequest[action] = lastRequestId
	ResourceController.PredictSpend(lastRequestId, cost)
	requestRemote:FireServer(request)
end

local function announce(
	bound: Binding,
	action: ActionName,
	direction: Vector3,
	duration: number,
	side: MovementTypes.WallSide?
)
	MovementController.ActionStarted.Fire({
		Action = action,
		Direction = direction,
		Position = bound.Context.RootPart.Position,
		Duration = duration,
		WallSide = side,
	})
end

-- Undoes one predicted action.
local function rollBack(action: ActionName, node: Attachment?, reason: Reason)
	if action == "SprintStart" then
		Sprint.Cancel(SPRINT_RETRY_DELAY)
	elseif action == "DoubleJump" then
		DoubleJump.Rollback(reason)
	elseif action == "GroundDash" or action == "AirDash" then
		AirDash.Rollback(action == "AirDash", reason)
	elseif action == "WallRunStart" then
		WallRun.Stop()
	elseif action == "WallJump" then
		WallRun.RollbackJump()
	elseif action == "TreeHop" then
		TreeHop.Rollback(node, reason)
	end
	MovementController.ActionCancelled.Fire(action, reason)
end

-- The server ended an action that it had accepted earlier.
local function applyServerCancel(action: ActionName, reason: Reason)
	if action == "SprintStart" then
		if Sprint.IsActive() then
			Sprint.Cancel(SPRINT_RETRY_DELAY)
		end
	elseif action == "GroundDash" or action == "AirDash" then
		AirDash.Stop(false)
	elseif action == "WallRunStart" then
		WallRun.Stop()
	elseif action == "TreeHop" then
		TreeHop.Stop(false)
	end
	MovementController.ActionCancelled.Fire(action, reason)
end

local function onResponse(response: MovementResponse)
	ResourceController.ApplyResponse(response.RequestId, response.AuthoritativeStamina, response.ResourceRevision)
	local entry = pending[response.RequestId]
	pending[response.RequestId] = nil

	local bound = binding
	if bound == nil or bound.Context.Generation ~= response.CharacterGeneration then
		return
	end
	local action: ActionName = response.Action
	local reason: Reason = response.Reason
	if response.RequestId == 0 then
		applyServerCancel(action, reason)
	elseif entry ~= nil and not response.Accepted and latestRequest[action] == response.RequestId then
		rollBack(action, entry.Node, reason)
	end
end

-- Recovers when the server never answers.
local function expireRequests(now: number)
	for requestId, entry in pending do
		if now - entry.SentAt > MovementConfig.Network.ResponseTimeout then
			pending[requestId] = nil
			ResourceController.ForgetSpend(requestId)
			local action: ActionName = entry.Action
			-- Short actions are long finished. Only lasting ones must stop.
			if (action == "SprintStart" or action == "WallRunStart") and latestRequest[action] == requestId then
				applyServerCancel(action, "Unresponsive")
			end
		end
	end
end

------------------------------------------------------------------------------
-- Rules
------------------------------------------------------------------------------

local function resolveState(bound: Binding): MovementStateName
	local humanoid = bound.Context.Humanoid
	return StateNames.Resolve({
		IsDead = bound.IsDead,
		IsMovementLocked = bound.Flags.IsMovementLocked,
		IsStunned = bound.Flags.IsStunned,
		IsTreeHopping = TreeHop.IsActive(),
		IsDashing = AirDash.IsActive(),
		IsWallRunning = WallRun.IsActive(),
		IsGrounded = isGrounded,
		IsRising = bound.Context.RootPart.AssemblyLinearVelocity.Y > 0,
		IsSprinting = Sprint.IsActive(),
		IsMoving = humanoid.MoveDirection.Magnitude > MINIMUM_MOVE_INPUT,
	})
end

local function getBlocker(action: ActionName): Reason?
	local bound = binding
	if bound == nil or bound.Context.Generation == 0 then
		return "NoCharacter"
	elseif bound.IsDead then
		return "Dead"
	elseif bound.Flags.IsMovementLocked then
		return "MovementLocked"
	elseif bound.Flags.IsStunned then
		return "Stunned"
	elseif CharacterUtils.IsIncompatibleState(bound.Context.Humanoid:GetState()) then
		return "ConflictingState"
	elseif not StateNames.CanStartAction(action, resolveState(bound)) then
		return "ConflictingState"
	end
	return nil
end

local function getCostBlocker(cost: number): Reason?
	if ResourceController.CanSpend(cost) then
		return nil
	end
	return if ResourceController.IsExhausted() then "Exhausted" else "InsufficientStamina"
end

function MovementController.CanPerformAction(action: ActionName): (boolean, Reason)
	local blocker: Reason? = getBlocker(action)
	if blocker ~= nil then
		return false, blocker
	end
	return true, "Accepted"
end

local function getAirTime(): number
	return if isGrounded then 0 else os.clock() - lastGroundedAt
end

-- Movement input relative to the lock-on target, or to the camera otherwise.
local function getMoveDirection(bound: Binding): Vector3?
	local move = MathUtils.Flatten(bound.Context.Humanoid.MoveDirection)
	if move.Magnitude < MINIMUM_MOVE_INPUT then
		return nil
	end
	local camera = Workspace.CurrentCamera
	local targetPosition = if lockOnProvider ~= nil then lockOnProvider() else nil
	if targetPosition == nil or camera == nil then
		return move.Unit
	end
	local cameraForward = MathUtils.FlatUnit(camera.CFrame.LookVector, -Vector3.zAxis)
	local cameraRight = cameraForward:Cross(Vector3.yAxis)
	local targetForward = MathUtils.FlatUnit(targetPosition - bound.Context.RootPart.Position, cameraForward)
	local targetRight = targetForward:Cross(Vector3.yAxis)
	local direction = targetForward * move:Dot(cameraForward) + targetRight * move:Dot(cameraRight)
	return MathUtils.FlatUnit(direction, move.Unit)
end

------------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------------

-- Ends a wall-run and informs the server when it cannot know by itself.
local function stopWallRun(bound: Binding, shouldNotify: boolean)
	if WallRun.IsActive() then
		WallRun.Stop()
		if shouldNotify then
			sendRequest(bound, "WallRunStop", 0)
		end
	end
end

local function tryDoubleJump(bound: Binding): boolean
	local cost = MovementConfig.DoubleJump.StaminaCost
	if
		getBlocker("DoubleJump") ~= nil
		or DoubleJump.GetBlocker(getAirTime()) ~= nil
		or getCostBlocker(cost) ~= nil
	then
		return false
	end
	DoubleJump.Perform()
	leftGroundByJump = true
	sendRequest(bound, "DoubleJump", cost)
	announce(bound, "DoubleJump", Vector3.yAxis, 0)
	return true
end

local function tryWallRun(bound: Binding): boolean
	if getBlocker("WallRunStart") ~= nil or getCostBlocker(MovementConfig.WallRun.EntryCost) ~= nil then
		return false
	end
	local contact: WallContact? = WallRun.FindEntry(getAirTime())
	if contact == nil then
		return false
	end
	WallRun.Start(contact)
	leftGroundByJump = true
	jumpBufferedUntil = 0
	sendRequest(bound, "WallRunStart", MovementConfig.WallRun.EntryCost, { WallSide = contact.Side })
	announce(bound, "WallRunStart", WallRun.GetTangent() or Vector3.zAxis, MovementConfig.WallRun.MaximumDuration, contact.Side)
	return true
end

local function performWallJump(bound: Binding)
	local direction = WallRun.Jump()
	if direction ~= nil then
		leftGroundByJump = true
		sendRequest(bound, "WallJump", 0)
		announce(bound, "WallJump", direction, 0)
	end
end

local function performGroundJump(bound: Binding)
	jumpBufferedUntil = 0
	leftGroundByJump = true
	bound.Context.Humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
end

local function onJumpPressed()
	local bound = binding
	if bound == nil or bound.IsDead then
		return
	end
	if WallRun.IsActive() then
		if getBlocker("WallJump") == nil then
			performWallJump(bound)
		end
		return
	end
	-- On the ground, Roblox's own controls perform the normal free jump.
	if isGrounded then
		return
	end
	-- Pressed during a dash or hop: used as soon as that move is over.
	if AirDash.IsActive() or TreeHop.IsActive() then
		jumpBufferedUntil = os.clock() + general.JumpBufferTime
		return
	end
	-- Just walked off a ledge: this still counts as the normal, free jump.
	if not leftGroundByJump and getAirTime() <= general.CoyoteTime then
		if getBlocker("DoubleJump") == nil then
			leftGroundByJump = true
			local rootPart = bound.Context.RootPart
			local velocity = rootPart.AssemblyLinearVelocity
			rootPart.AssemblyLinearVelocity = Vector3.new(velocity.X, general.JumpPower, velocity.Z)
		end
		return
	end
	if tryWallRun(bound) or tryDoubleJump(bound) then
		return
	end
	-- Pressed slightly too early: remembered for a moment.
	jumpBufferedUntil = os.clock() + general.JumpBufferTime
end

local function onDashPressed()
	local bound = binding
	if bound == nil then
		return
	end
	local isAirDash = not isGrounded
	local action: ActionName = if isAirDash then "AirDash" else "GroundDash"
	local cost = MovementConfig.Dash.StaminaCost
	if getBlocker(action) ~= nil or AirDash.GetBlocker(isAirDash) ~= nil or getCostBlocker(cost) ~= nil then
		return
	end

	local facing = MathUtils.FlatUnit(bound.Context.RootPart.CFrame.LookVector, -Vector3.zAxis)
	local direction = getMoveDirection(bound) or facing
	-- Dashing out of a wall-run never pushes into the wall.
	local normal = WallRun.GetNormal()
	if normal ~= nil and direction:Dot(normal) < 0 then
		direction = MathUtils.FlatUnit(direction - normal * direction:Dot(normal), WallRun.GetTangent() or facing)
	end

	local duration = AirDash.Start(direction, isAirDash)
	if duration == nil then
		return
	end
	stopWallRun(bound, false)
	WallRun.CancelPush()
	if isAirDash then
		leftGroundByJump = true
	end
	sendRequest(bound, action, cost, { Direction = direction })
	announce(bound, action, direction, duration)
end

local function onTreeHopPressed()
	local bound = binding
	local camera = Workspace.CurrentCamera
	if bound == nil or camera == nil then
		return
	end
	local cost = MovementConfig.TreeHop.StaminaCost
	if getBlocker("TreeHop") ~= nil or TreeHop.GetBlocker() ~= nil or getCostBlocker(cost) ~= nil then
		return
	end
	-- Search again right now: the last scan may be a tenth of a second old.
	TreeHop.Scan(camera)
	local node = TreeHop.GetCandidate()
	if node == nil then
		return
	end
	local plan = TreeHop.Begin(node)
	if plan == nil then
		return
	end
	stopWallRun(bound, false)
	WallRun.CancelPush()
	leftGroundByJump = true
	jumpBufferedUntil = 0
	sendRequest(bound, "TreeHop", cost, { TargetNode = node })
	announce(bound, "TreeHop", TreeHop.GetTravelDirection() or Vector3.zAxis, plan.TravelTime)
end

local function onInputBegan(action: InputActionName, device: InputDevice)
	if action == "Jump" then
		onJumpPressed()
	elseif action == "Dash" then
		onDashPressed()
	elseif action == "TreeHop" then
		onTreeHopPressed()
	elseif action == "Sprint" then
		if device == "Keyboard" then
			Sprint.SetHeld(true)
		else
			Sprint.Toggle()
		end
	end
end

local function onInputEnded(action: InputActionName, device: InputDevice)
	if action == "Jump" then
		WallRun.OnJumpReleased()
	elseif action == "Sprint" and device == "Keyboard" then
		Sprint.SetHeld(false)
	end
end

-- Ends sprinting and every traversal move at once.
function MovementController.CancelActiveMovement()
	local bound = binding
	if bound == nil then
		return
	end
	AirDash.Stop(false)
	stopWallRun(bound, bound.Context.Generation ~= 0)
	WallRun.CancelPush()
	TreeHop.Stop(false)
	jumpBufferedUntil = 0
end

------------------------------------------------------------------------------
-- Update steps
------------------------------------------------------------------------------

local function resetAirActions()
	DoubleJump.ResetAllowance()
	AirDash.ResetAllowance()
end

-- Confirms with a downward sweep, so walls and ceilings can never count.
local function isStandingOnGround(bound: Binding): boolean
	local rootPart = bound.Context.RootPart
	local rootHeight = CharacterUtils.GetRootHeight(bound.Context.Humanoid, rootPart)
	return RaycastUtils.ProbeGround(rootPart, rootHeight, 1, bound.Params).IsGrounded
end

local function updateGround(bound: Binding, deltaTime: number)
	local humanoid = bound.Context.Humanoid
	local wasGrounded = isGrounded
	isGrounded = CharacterUtils.IsGroundState(humanoid:GetState())
		and humanoid.FloorMaterial ~= Enum.Material.Air
		and not TreeHop.IsActive()
		and not WallRun.IsActive()

	if not isGrounded then
		groundedTime = 0
		return
	end
	if not wasGrounded then
		MovementController.Landed.Fire(bound.Context.RootPart.Position)
	end
	lastGroundedAt = os.clock()
	leftGroundByJump = false
	local wasConfirmed = groundedTime >= general.GroundConfirmationTime
	groundedTime += deltaTime
	if groundedTime >= general.GroundConfirmationTime and not wasConfirmed then
		if isStandingOnGround(bound) then
			resetAirActions()
		else
			groundedTime = 0
		end
	end
end

local function onHumanoidState(bound: Binding, oldState: Enum.HumanoidStateType, newState: Enum.HumanoidStateType)
	if binding ~= bound then
		return
	end
	if newState == Enum.HumanoidStateType.Jumping then
		leftGroundByJump = true
		-- A normal jump can follow a landing faster than the confirmation time.
		-- Jumping from real ground proves that the character had landed.
		if CharacterUtils.IsGroundState(oldState) and isStandingOnGround(bound) then
			resetAirActions()
		end
	elseif CharacterUtils.IsIncompatibleState(newState) then
		MovementController.CancelActiveMovement()
	end
end

local function updateTraversal(bound: Binding, deltaTime: number)
	local hopExit: TreeHop.TreeHopExit? = TreeHop.Step(deltaTime)
	if hopExit ~= nil then
		TreeHop.Stop(hopExit == "Landed")
	end
	AirDash.Step(deltaTime)
	local wallExit: WallRun.WallRunExit? = WallRun.Step(deltaTime)
	if wallExit ~= nil then
		stopWallRun(bound, true)
	end
end

local function updateJump(bound: Binding)
	local now = os.clock()
	if jumpBufferedUntil > now then
		if isGrounded then
			if getBlocker("SprintStart") == nil then
				performGroundJump(bound)
			end
		elseif tryDoubleJump(bound) then
			jumpBufferedUntil = 0
		end
	end
	if not isGrounded and InputController.IsHeld("Jump") then
		tryWallRun(bound)
	end
end

local function updateSprint(bound: Binding, deltaTime: number)
	-- Asking also releases a key whose release event was missed.
	if not InputController.IsHeld("Sprint") then
		Sprint.SetHeld(false)
	end
	local isMoving = bound.Context.Humanoid.MoveDirection.Magnitude > MINIMUM_MOVE_INPUT
	local isTraversing = AirDash.IsActive() or WallRun.IsActive() or TreeHop.IsActive()
	local blocker: Reason? = getBlocker("SprintStart")
	-- Dashes, wall-runs and hops pause a sprint, but do not end it.
	local isAllowed = (blocker == nil or isTraversing) and not ResourceController.IsExhausted()
	local change: Sprint.SprintChange = Sprint.Update(deltaTime, isMoving, isAllowed)
	if change == "Started" then
		sendRequest(bound, "SprintStart", 0)
	elseif change == "Stopped" and bound.Context.Generation ~= 0 then
		sendRequest(bound, "SprintStop", 0)
	end
end

-- The single place where walking speed and jump power are decided.
local function applySpeed(bound: Binding)
	local humanoid = bound.Context.Humanoid
	local isRestricted = bound.Flags.IsStunned or bound.Flags.IsMovementLocked
	local multiplier = bound.Flags.SpeedMultiplier
	for _, modifier in speedModifiers do
		multiplier *= modifier
	end
	local speed = if isRestricted then 0 else Sprint.GetBaseSpeed() * multiplier
	if math.abs(humanoid.WalkSpeed - speed) > 0.01 then
		humanoid.WalkSpeed = speed
	end
	local jumpPower = if isRestricted then 0 else general.JumpPower
	if humanoid.JumpPower ~= jumpPower then
		humanoid.JumpPower = jumpPower
	end
end

-- Traversal decides the facing first, then the lock-on target.
local function updateFacing(bound: Binding)
	local rootPart = bound.Context.RootPart
	local direction = TreeHop.GetTravelDirection() or WallRun.GetTangent()
	if direction == nil and lockOnProvider ~= nil and not bound.IsDead then
		local targetPosition = lockOnProvider()
		if targetPosition ~= nil and not CharacterUtils.IsIncompatibleState(bound.Context.Humanoid:GetState()) then
			local offset = MathUtils.Flatten(targetPosition - rootPart.Position)
			if offset.Magnitude > 1 then
				direction = offset.Unit
			end
		end
	end
	local isControlled = direction ~= nil
	if direction ~= nil then
		bound.Facing.CFrame = CFrame.lookAlong(Vector3.zero, direction)
	end
	if bound.Facing.Enabled ~= isControlled then
		bound.Facing.Enabled = isControlled
		bound.Context.Humanoid.AutoRotate = not isControlled
	end
end

local function updateDrain(bound: Binding)
	local isMoving = bound.Context.Humanoid.MoveDirection.Magnitude > MINIMUM_MOVE_INPUT
	local rate = 0
	if WallRun.IsActive() then
		rate = MovementConfig.WallRun.StaminaDrainPerSecond
	elseif Sprint.IsActive() and isMoving and not AirDash.IsActive() and not TreeHop.IsActive() then
		rate = ResourceConfig.Stamina.SprintDrainPerSecond
	end
	ResourceController.SetDrain(rate)
end

local function updateTreeHopScan(deltaTime: number)
	scanTime += deltaTime
	if scanTime < 1 / MovementConfig.TreeHop.ScanRate then
		return
	end
	scanTime = 0
	local camera = Workspace.CurrentCamera
	local isAvailable = getBlocker("TreeHop") == nil
		and TreeHop.GetBlocker() == nil
		and getCostBlocker(MovementConfig.TreeHop.StaminaCost) == nil
	if camera ~= nil and isAvailable then
		TreeHop.Scan(camera)
	else
		TreeHop.ClearCandidate()
	end
end

local function updateState(bound: Binding)
	local newState: MovementStateName = resolveState(bound)
	if newState ~= state then
		state = newState
		MovementController.StateChanged.Fire(newState)
	end
end

local function step(deltaTime: number)
	local bound = binding
	if bound == nil then
		return
	end
	expireRequests(os.clock())
	if not bound.IsDead then
		updateGround(bound, deltaTime)
		updateTraversal(bound, deltaTime)
		updateJump(bound)
		updateSprint(bound, deltaTime)
		applySpeed(bound)
		updateDrain(bound)
		updateTreeHopScan(deltaTime)
	end
	updateFacing(bound)
	updateState(bound)
end

------------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------------

function MovementController.Start()
	if isStarted then
		return
	end
	isStarted = true
	TreeHop.Start()
	bag.AddSignalConnection(InputController.ActionBegan.Connect(onInputBegan))
	bag.AddSignalConnection(InputController.ActionEnded.Connect(onInputEnded))
	bag.AddConnection(responseRemote.OnClientEvent:Connect(onResponse))
	bag.AddConnection(RunService.PreSimulation:Connect(step))
end

local function readFlags(character: Model): ServerFlags
	local names = AttributeNames.Character
	local multiplier: unknown = character:GetAttribute(names.SpeedMultiplier)
	return {
		IsStunned = character:GetAttribute(names.IsStunned) == true,
		IsMovementLocked = character:GetAttribute(names.IsMovementLocked) == true,
		SpeedMultiplier = if type(multiplier) == "number" then multiplier else 1,
	}
end

function MovementController.BindCharacter(context: CharacterContext)
	MovementController.UnbindCharacter()

	local attachment = Instance.new("Attachment")
	attachment.Name = "HH_FacingAttachment"
	attachment.Parent = context.RootPart
	context.Cleanup.AddInstance(attachment)

	local facing = Instance.new("AlignOrientation")
	facing.Name = "HH_Facing"
	facing.Mode = Enum.OrientationAlignmentMode.OneAttachment
	facing.Attachment0 = attachment
	facing.MaxTorque = math.huge
	facing.Responsiveness = general.FacingResponsiveness
	facing.Enabled = false
	facing.Parent = context.RootPart
	context.Cleanup.AddInstance(facing)

	local params = RaycastUtils.CreateCharacterParams(context.Character, context.RootPart)
	local bound: Binding = {
		Context = context,
		Params = params,
		Facing = facing,
		Flags = readFlags(context.Character),
		IsDead = context.Humanoid.Health <= 0,
	}
	binding = bound

	Sprint.Reset()
	DoubleJump.BindCharacter(context, params)
	AirDash.BindCharacter(context, params)
	WallRun.BindCharacter(context, params)
	TreeHop.BindCharacter(context, params)
	isGrounded = false
	groundedTime = 0
	lastGroundedAt = os.clock()
	leftGroundByJump = false
	jumpBufferedUntil = 0
	context.Humanoid.AutoRotate = true

	local function onFlagsChanged()
		if binding ~= bound then
			return
		end
		bound.Flags = readFlags(context.Character)
		if bound.Flags.IsStunned or bound.Flags.IsMovementLocked then
			MovementController.CancelActiveMovement()
		end
	end
	local names = AttributeNames.Character
	for _, attributeName in { names.IsStunned, names.IsMovementLocked, names.SpeedMultiplier } do
		context.Cleanup.AddConnection(
			context.Character:GetAttributeChangedSignal(attributeName):Connect(onFlagsChanged)
		)
	end
	context.Cleanup.AddConnection(
		context.Humanoid.StateChanged:Connect(
			function(oldState: Enum.HumanoidStateType, newState: Enum.HumanoidStateType)
				onHumanoidState(bound, oldState, newState)
			end
		)
	)
end

function MovementController.CharacterDied()
	local bound = binding
	if bound == nil then
		return
	end
	MovementController.CancelActiveMovement()
	bound.IsDead = true
	Sprint.Reset()
	ResourceController.SetDrain(0)
	TreeHop.ClearCandidate()
	updateState(bound)
end

function MovementController.UnbindCharacter()
	if binding == nil then
		return
	end
	AirDash.UnbindCharacter()
	WallRun.UnbindCharacter()
	TreeHop.UnbindCharacter()
	DoubleJump.UnbindCharacter()
	Sprint.Reset()
	table.clear(pending)
	table.clear(latestRequest)
	table.clear(speedModifiers)
	binding = nil
end

function MovementController.Destroy()
	MovementController.UnbindCharacter()
	TreeHop.Destroy()
	bag.Clean()
	isStarted = false
end

------------------------------------------------------------------------------
-- Information and hooks for other client controllers
------------------------------------------------------------------------------

function MovementController.GetMovementState(): MovementStateName
	return state
end

function MovementController.IsSprinting(): boolean
	return Sprint.IsActive() and state == "Sprinting"
end

function MovementController.IsGrounded(): boolean
	return isGrounded
end

function MovementController.IsStunned(): boolean
	local bound = binding
	return bound ~= nil and bound.Flags.IsStunned
end

function MovementController.GetWallRunSide(): MovementTypes.WallSide?
	return WallRun.GetSide()
end

function MovementController.GetWallContactPosition(): Vector3?
	return WallRun.GetContactPosition()
end

function MovementController.GetDashCooldown(): number
	return AirDash.GetCooldown()
end

function MovementController.GetAirActions(): AirActions
	return { JumpsRemaining = DoubleJump.GetRemaining(), DashesRemaining = AirDash.GetRemaining() }
end

function MovementController.GetTreeHopCandidate(): Attachment?
	return TreeHop.GetCandidate()
end

-- LockOnController passes a function that returns the target position. The
-- character then faces the target and dashes relative to it.
function MovementController.SetLockOnProvider(provider: (() -> Vector3?)?)
	lockOnProvider = provider
end

-- Local feedback only, for example a slow that is shown before the server
-- confirms it. Real restrictions belong to MovementService on the server.
function MovementController.AddSpeedModifier(modifierId: string, multiplier: number)
	if MathUtils.IsFiniteNumber(multiplier) and multiplier >= 0 then
		speedModifiers[modifierId] = multiplier
	end
end

function MovementController.RemoveSpeedModifier(modifierId: string)
	speedModifiers[modifierId] = nil
end

-- Used by the replacement jump button when Roblox's own one is missing.
function MovementController.RequestGroundJump()
	local bound = binding
	if bound ~= nil and isGrounded and getBlocker("SprintStart") == nil then
		performGroundJump(bound)
	end
end

return table.freeze(MovementController)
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
