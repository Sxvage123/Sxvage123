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
