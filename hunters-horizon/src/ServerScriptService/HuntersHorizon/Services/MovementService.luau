--!strict
-- MovementService: the server's authority over movement.
--   * decides whether each requested action is allowed,
--   * owns cooldowns, air-action counters, chains and movement flags,
--   * spends stamina through ResourceService,
--   * watches for physically impossible movement.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local ActionNames = require(Shared.Constants.ActionNames)
local AttributeNames = require(Shared.Constants.AttributeNames)
local CharacterUtils = require(Shared.Utilities.CharacterUtils)
local CooldownUtils = require(Shared.Utilities.CooldownUtils)
local MathUtils = require(Shared.Utilities.MathUtils)
local MovementConfig = require(Shared.Config.MovementConfig)
local MovementTypes = require(Shared.Types.MovementTypes)
local RaycastUtils = require(Shared.Utilities.RaycastUtils)
local ResourceConfig = require(Shared.Config.ResourceConfig)
local SharedTypes = require(Shared.Types.SharedTypes)
local StateNames = require(Shared.Constants.StateNames)

local CharacterService = require(script.Parent.CharacterService)
local ResourceService = require(script.Parent.ResourceService)
local MovementValidator = require(script.Parent.Parent.Security.MovementValidator)
local RateLimiter = require(script.Parent.Parent.Security.RateLimiter)

type ActionName = MovementTypes.ActionName
type CharacterRecord = SharedTypes.CharacterRecord
type MovementRequest = MovementTypes.MovementRequest
type MovementResponse = MovementTypes.MovementResponse
type MovementStateName = MovementTypes.MovementStateName
type Reason = MovementTypes.Reason

type WallRunSession = {
	Part: BasePart,
	EndsAt: number,
	MissedChecks: number,
}

type MovementGrant = {
	HorizontalSpeed: number,
	UpwardSpeed: number,
	ExpiresAt: number,
}

type QueuedRequest = {
	Request: MovementRequest,
	Attempts: number,
}

-- Everything that is reset when a new character spawns.
type CharacterState = {
	Record: CharacterRecord,
	Params: RaycastParams,
	Cooldowns: CooldownUtils.CooldownTracker,

	IsSprinting: boolean,
	StationaryTime: number,
	DashEndsAt: number?,
	WallRun: WallRunSession?,
	WallRunEndedAt: number,
	TreeHopEndsAt: number?,
	TreeHopEndedAt: number,
	TreeHopChain: number,

	IsStunned: boolean,
	IsBlocking: boolean,
	IsAttacking: boolean,
	IsMovementLocked: boolean,

	IsGrounded: boolean,
	GroundedTime: number,
	LeftGroundAt: number,
	VerticalSpeed: number,
	-- True from falling until the landing is confirmed.
	HasFallen: boolean,
	AirJumpsUsed: number,
	AirDashesUsed: number,
	AirResetBlockedUntil: number,

	PlatformSpeed: number,
	LastPosition: Vector3?,
	SafeFrame: CFrame?,
	HorizontalExcess: number,
	UpwardExcess: number,
	Grants: { MovementGrant },
	ObservationPausedUntil: number,
}

type PlayerState = {
	Current: CharacterState?,
	LastRequestId: number,
	Queue: { QueuedRequest },
	IsQueueWaiting: boolean,
	SpeedModifiers: { [string]: number },
}

type HandlerResult = {
	-- nil when the action was accepted.
	Failure: Reason?,
	-- True when the same check may succeed a moment later, because the server
	-- sees the character's position with a small delay.
	CanRetry: boolean,
}

local DRAIN_SPRINT = "Sprint"
local DRAIN_WALL_RUN = "WallRun"
local COOLDOWN_DASH = "Dash"
local COOLDOWN_DOUBLE_JUMP = "DoubleJump"
local COOLDOWN_TREE_HOP = "TreeHop"

local ACCEPTED: HandlerResult = { Failure = nil, CanRetry = false }

local movementRemotes = ReplicatedStorage.HuntersHorizon.Remotes.Movement
local requestRemote: RemoteEvent = movementRemotes.MovementRequest
local responseRemote: RemoteEvent = movementRemotes.MovementResponse

local MovementService = {}

local playerStates: { [Player]: PlayerState } = {}
local isStarted = false
local groundTime = 0
local traversalTime = 0
local observationTime = 0

local function reject(reason: Reason, canRetry: boolean?): HandlerResult
	return { Failure = reason, CanRetry = canRetry == true }
end

------------------------------------------------------------------------------
-- State helpers
------------------------------------------------------------------------------

local function setAttribute(character: Model, name: string, value: string | number | boolean)
	if character:GetAttribute(name) ~= value then
		character:SetAttribute(name, value)
	end
end

local function isMoving(state: CharacterState): boolean
	local velocity = MathUtils.Flatten(state.Record.RootPart.AssemblyLinearVelocity)
	return velocity.Magnitude > MovementConfig.Server.StationarySpeed
end

local function resolveState(state: CharacterState): MovementStateName
	return StateNames.Resolve({
		IsDead = not state.Record.IsAlive,
		IsMovementLocked = state.IsMovementLocked,
		IsStunned = state.IsStunned,
		IsTreeHopping = state.TreeHopEndsAt ~= nil,
		IsDashing = state.DashEndsAt ~= nil,
		IsWallRunning = state.WallRun ~= nil,
		IsGrounded = state.IsGrounded,
		IsRising = state.VerticalSpeed > 0,
		IsSprinting = state.IsSprinting,
		IsMoving = isMoving(state),
	})
end

local function replicateState(state: CharacterState)
	local character = state.Record.Character
	local names = AttributeNames.Character
	setAttribute(character, names.IsSprinting, state.IsSprinting)
	setAttribute(character, names.IsDashing, state.DashEndsAt ~= nil)
	setAttribute(character, names.IsWallRunning, state.WallRun ~= nil)
	setAttribute(character, names.IsTreeHopping, state.TreeHopEndsAt ~= nil)
	setAttribute(character, names.IsStunned, state.IsStunned)
	setAttribute(character, names.IsBlocking, state.IsBlocking)
	setAttribute(character, names.IsAttacking, state.IsAttacking)
	setAttribute(character, names.IsMovementLocked, state.IsMovementLocked)
	setAttribute(character, names.MovementState, resolveState(state))
end

local function getSpeedMultiplier(playerState: PlayerState): number
	local multiplier = 1
	for _, modifier in playerState.SpeedModifiers do
		multiplier *= modifier
	end
	return multiplier
end

-- Stamina is only drained by the action that is really happening right now.
local function updateDrains(player: Player, state: CharacterState)
	local isWallRunning = state.WallRun ~= nil
	local isSprintDraining = state.IsSprinting
		and not isWallRunning
		and state.DashEndsAt == nil
		and state.TreeHopEndsAt == nil
		and isMoving(state)
	ResourceService.SetStaminaDrain(
		player,
		DRAIN_SPRINT,
		if isSprintDraining then ResourceConfig.Stamina.SprintDrainPerSecond else 0
	)
	ResourceService.SetStaminaDrain(
		player,
		DRAIN_WALL_RUN,
		if isWallRunning then MovementConfig.WallRun.StaminaDrainPerSecond else 0
	)
end

local function addGrant(state: CharacterState, horizontalSpeed: number, upwardSpeed: number, duration: number)
	table.insert(state.Grants, {
		HorizontalSpeed = horizontalSpeed,
		UpwardSpeed = upwardSpeed,
		ExpiresAt = os.clock() + duration + MovementConfig.Server.GrantLinger,
	})
end

-- An air action was approved. The server may still see the character standing
-- on the ground for a moment, which must not refill the air actions.
local function blockAirReset(state: CharacterState, duration: number)
	state.AirResetBlockedUntil = os.clock() + duration + MovementConfig.Network.LatencyAllowance
	state.GroundedTime = 0
	state.HasFallen = false
end

local function sendResponse(player: Player, action: ActionName, requestId: number, generation: number, reason: Reason)
	local playerState = playerStates[player]
	local resources = ResourceService.GetSnapshot(player)
	local state = if playerState ~= nil then playerState.Current else nil
	local response: MovementResponse = {
		Action = action,
		RequestId = requestId,
		CharacterGeneration = generation,
		Accepted = reason == "Accepted",
		Reason = reason,
		AuthoritativeStamina = resources.Stamina,
		ResourceRevision = resources.Revision,
		AuthoritativeMovementState = if state ~= nil then resolveState(state) else StateNames.Names.Disabled,
	}
	responseRemote:FireClient(player, response)
end

-- Tells the client that the server ended an action by itself (RequestId 0).
local function notifyCancelled(player: Player, state: CharacterState, action: ActionName, reason: Reason)
	sendResponse(player, action, 0, state.Record.Generation, reason)
end

local function endWallRun(state: CharacterState)
	local session = state.WallRun
	if session == nil then
		return
	end
	local now = os.clock()
	state.WallRun = nil
	state.WallRunEndedAt = now
	state.Cooldowns.Start(session.Part, MovementConfig.WallRun.SameWallCooldown, now)
end

local function endTreeHop(state: CharacterState)
	if state.TreeHopEndsAt ~= nil then
		state.TreeHopEndsAt = nil
		state.TreeHopEndedAt = os.clock()
	end
end

-- Ends sprinting and every traversal move, and informs the client.
local function cancelActions(player: Player, state: CharacterState, reason: Reason)
	if state.IsSprinting then
		state.IsSprinting = false
		notifyCancelled(player, state, "SprintStart", reason)
	end
	if state.DashEndsAt ~= nil then
		state.DashEndsAt = nil
		notifyCancelled(player, state, "GroundDash", reason)
	end
	if state.WallRun ~= nil then
		endWallRun(state)
		notifyCancelled(player, state, "WallRunStart", reason)
	end
	if state.TreeHopEndsAt ~= nil then
		endTreeHop(state)
		notifyCancelled(player, state, "TreeHop", reason)
	end
	updateDrains(player, state)
	replicateState(state)
end

------------------------------------------------------------------------------
-- Action rules
------------------------------------------------------------------------------

-- Rules shared by every action that starts something. Returns nil when allowed.
local function getRestriction(state: CharacterState): Reason?
	if not state.Record.IsAlive or state.Record.Humanoid.Health <= 0 then
		return "Dead"
	elseif state.IsMovementLocked then
		return "MovementLocked"
	elseif state.IsStunned then
		return "Stunned"
	elseif state.Record.Humanoid.Sit or state.Record.Humanoid.PlatformStand then
		return "ConflictingState"
	end
	return nil
end

-- Only traversal states are compared here. Walking, running and falling are
-- checked physically, because the server sees them with a delay.
local function hasConflict(state: CharacterState, action: ActionName): boolean
	local now = os.clock()
	local tolerance = MovementConfig.Network.CooldownTolerance
	if state.TreeHopEndsAt ~= nil and now < state.TreeHopEndsAt - tolerance then
		return not StateNames.CanStartAction(action, "TreeHopping")
	elseif state.DashEndsAt ~= nil and now < state.DashEndsAt - tolerance then
		return not StateNames.CanStartAction(action, "Dashing")
	elseif state.WallRun ~= nil then
		return not StateNames.CanStartAction(action, "WallRunning")
	end
	return false
end

-- Spends stamina once. Returns nil on success, otherwise the reason.
local function spend(player: Player, amount: number): Reason?
	if ResourceService.TrySpendStamina(player, amount) then
		return nil
	end
	return if ResourceService.IsExhausted(player) then "Exhausted" else "InsufficientStamina"
end

local function getRootHeight(state: CharacterState): number
	return CharacterUtils.GetRootHeight(state.Record.Humanoid, state.Record.RootPart)
end

-- The character counts as airborne while leaving the ground, too.
local function isAirborne(state: CharacterState): boolean
	return not state.IsGrounded
		or state.Record.RootPart.AssemblyLinearVelocity.Y > 5
		or os.clock() - state.LeftGroundAt < MovementConfig.Network.LatencyAllowance
end

local function handleSprintStart(player: Player, state: CharacterState): HandlerResult
	if ResourceService.IsExhausted(player) or ResourceService.GetStamina(player) <= 0 then
		return reject("Exhausted")
	end
	state.IsSprinting = true
	state.StationaryTime = 0
	return ACCEPTED
end

local function handleSprintStop(state: CharacterState): HandlerResult
	state.IsSprinting = false
	return ACCEPTED
end

local function handleDoubleJump(player: Player, state: CharacterState): HandlerResult
	local config = MovementConfig.DoubleJump
	if not config.Enabled then
		return reject("Disabled")
	elseif not isAirborne(state) then
		return reject("NotAirborne", true)
	elseif state.AirJumpsUsed >= config.MaximumExtraJumps then
		return reject("AirActionUsed", true)
	end
	local now = os.clock()
	local tolerance = MovementConfig.Network.CooldownTolerance
	if state.Cooldowns.GetRemaining(COOLDOWN_DOUBLE_JUMP, now) > tolerance then
		return reject("Cooldown")
	end
	local failure: Reason? = spend(player, config.StaminaCost)
	if failure ~= nil then
		return reject(failure)
	end
	state.Cooldowns.TryConsume(COOLDOWN_DOUBLE_JUMP, config.InputCooldown, now, tolerance)
	state.AirJumpsUsed += 1
	blockAirReset(state, 0)
	addGrant(state, MovementConfig.General.SprintSpeed, config.VerticalVelocity, 0.3)
	return ACCEPTED
end

local function handleDash(player: Player, state: CharacterState, request: MovementRequest): HandlerResult
	local config = MovementConfig.Dash
	local isAirDash = request.Action == "AirDash"
	if not config.Enabled then
		return reject("Disabled")
	elseif MovementValidator.NormalizeDirection(request.Direction) == nil then
		return reject("InvalidDirection")
	end

	local now = os.clock()
	local tolerance = MovementConfig.Network.CooldownTolerance
	if state.Cooldowns.GetRemaining(COOLDOWN_DASH, now) > tolerance then
		return reject("Cooldown")
	end
	if isAirDash then
		if state.AirDashesUsed >= config.MaximumAirDashes then
			return reject("AirActionUsed", true)
		end
	elseif not MovementValidator.IsNearGround(state.Record.RootPart, getRootHeight(state), state.Params) then
		return reject("NotGrounded", true)
	end

	local failure: Reason? = spend(player, config.StaminaCost)
	if failure ~= nil then
		return reject(failure)
	end
	state.Cooldowns.TryConsume(COOLDOWN_DASH, config.DashCooldown, now, tolerance)
	if isAirDash then
		state.AirDashesUsed += 1
		blockAirReset(state, config.DashDuration)
	end
	endWallRun(state)
	state.DashEndsAt = now + config.DashDuration
	addGrant(
		state,
		if isAirDash then config.AirDashSpeed else config.GroundDashSpeed,
		MovementConfig.General.JumpPower,
		config.DashDuration
	)
	return ACCEPTED
end

local function handleWallRunStart(player: Player, state: CharacterState, request: MovementRequest): HandlerResult
	local config = MovementConfig.WallRun
	if not config.Enabled then
		return reject("Disabled")
	elseif not isAirborne(state) then
		return reject("NotAirborne", true)
	end
	local contact = MovementValidator.FindWall(state.Record.RootPart, request.WallSide, state.Params)
	if contact == nil then
		return reject("InvalidWall", true)
	end
	local now = os.clock()
	if state.Cooldowns.GetRemaining(contact.Part, now) > MovementConfig.Network.CooldownTolerance then
		return reject("WallCooldown")
	end
	local failure: Reason? = spend(player, config.EntryCost)
	if failure ~= nil then
		return reject(failure)
	end
	state.WallRun = { Part = contact.Part, EndsAt = now + config.MaximumDuration, MissedChecks = 0 }
	addGrant(state, config.WallRunSpeed, MovementConfig.General.JumpPower, config.MaximumDuration)
	return ACCEPTED
end

local function handleWallRunStop(state: CharacterState): HandlerResult
	endWallRun(state)
	return ACCEPTED
end

local function handleWallJump(state: CharacterState): HandlerResult
	local config = MovementConfig.WallRun
	local now = os.clock()
	local wasRecentlyRunning = now - state.WallRunEndedAt <= config.ReleaseGracePeriod
		+ MovementConfig.Network.LatencyAllowance
	if state.WallRun == nil and not wasRecentlyRunning then
		return reject("NotActive")
	end
	endWallRun(state)
	-- One wall-run can only ever produce one wall jump.
	state.WallRunEndedAt = -math.huge
	blockAirReset(state, 0)
	addGrant(state, config.WallRunSpeed + config.WallJumpOutwardVelocity, config.WallJumpVerticalVelocity, 0.4)
	return ACCEPTED
end

local function handleTreeHop(player: Player, state: CharacterState, request: MovementRequest): HandlerResult
	local config = MovementConfig.TreeHop
	local node = request.TargetNode
	if not config.Enabled then
		return reject("Disabled")
	elseif node == nil then
		return reject("InvalidNode")
	end

	local now = os.clock()
	local tolerance = MovementConfig.Network.CooldownTolerance
	if state.Cooldowns.GetRemaining(COOLDOWN_TREE_HOP, now) > tolerance then
		return reject("Cooldown")
	elseif state.Cooldowns.GetRemaining(node, now) > tolerance then
		return reject("Cooldown")
	end
	if now - state.TreeHopEndedAt >= config.ChainResetTime - tolerance then
		state.TreeHopChain = 0
	end
	if state.TreeHopChain >= config.MaximumChainCount then
		return reject("ChainLimit")
	end

	local result = MovementValidator.PlanTreeHop(state.Record.RootPart, getRootHeight(state), node, state.Params)
	local plan = result.Plan
	if plan == nil then
		return reject(result.Reason, result.Reason ~= "InvalidNode")
	end
	local failure: Reason? = spend(player, config.StaminaCost)
	if failure ~= nil then
		return reject(failure)
	end

	state.Cooldowns.TryConsume(COOLDOWN_TREE_HOP, config.Cooldown, now, tolerance)
	state.Cooldowns.Start(node, config.ChainResetTime, now)
	state.TreeHopChain += 1
	endWallRun(state)
	state.DashEndsAt = nil
	state.TreeHopEndsAt = now + plan.TravelTime
	blockAirReset(state, 0)
	addGrant(state, config.MaximumLaunchSpeed, config.MaximumLaunchSpeed, plan.TravelTime)
	return ACCEPTED
end

local function runHandler(player: Player, state: CharacterState, request: MovementRequest): HandlerResult
	local action: ActionName = request.Action
	if action == "SprintStop" then
		return handleSprintStop(state)
	elseif action == "WallRunStop" then
		return handleWallRunStop(state)
	end

	local restriction: Reason? = getRestriction(state)
	if restriction ~= nil then
		return reject(restriction)
	elseif hasConflict(state, action) then
		return reject("ConflictingState", true)
	end

	if action == "SprintStart" then
		return handleSprintStart(player, state)
	elseif action == "DoubleJump" then
		return handleDoubleJump(player, state)
	elseif action == "GroundDash" or action == "AirDash" then
		return handleDash(player, state, request)
	elseif action == "WallRunStart" then
		return handleWallRunStart(player, state, request)
	elseif action == "WallJump" then
		return handleWallJump(state)
	end
	return handleTreeHop(player, state, request)
end

------------------------------------------------------------------------------
-- Request processing
------------------------------------------------------------------------------

-- Requests are handled strictly in the order in which they were sent.
local function processQueue(player: Player)
	local playerState = playerStates[player]
	if playerState == nil or playerState.IsQueueWaiting then
		return
	end
	while #playerState.Queue > 0 do
		local entry = playerState.Queue[1]
		local request = entry.Request
		local state = playerState.Current
		local result: HandlerResult
		if state == nil then
			result = reject("NoCharacter")
		elseif state.Record.Generation ~= request.CharacterGeneration then
			result = reject("StaleCharacter")
		else
			result = runHandler(player, state, request)
		end

		if result.CanRetry and entry.Attempts < MovementConfig.Network.ValidationRetryCount then
			entry.Attempts += 1
			playerState.IsQueueWaiting = true
			task.delay(MovementConfig.Network.ValidationRetryInterval, function()
				-- The player may have left while this check was waiting.
				if playerStates[player] == playerState then
					playerState.IsQueueWaiting = false
					processQueue(player)
				end
			end)
			return
		end

		table.remove(playerState.Queue, 1)
		if state ~= nil and result.Failure == nil then
			updateDrains(player, state)
			replicateState(state)
		end
		sendResponse(
			player,
			request.Action,
			request.RequestId,
			request.CharacterGeneration,
			result.Failure or "Accepted"
		)
	end
end

local function isWithinRateLimit(player: Player, action: ActionName, now: number): boolean
	local network = MovementConfig.Network
	if not RateLimiter.Allow(player, "Total", network.SustainedRate, network.BurstCapacity, now) then
		return false
	end
	local limit = network.ActionLimits[action]
	return limit == nil or RateLimiter.Allow(player, action, limit.SustainedRate, limit.BurstCapacity, now)
end

local function onRequest(player: Player, payload: unknown)
	local playerState = playerStates[player]
	if playerState == nil then
		return
	end
	local request = MovementValidator.ParseRequest(payload)
	if request == nil then
		-- Malformed data gets no answer, but still uses up the rate limit.
		RateLimiter.Allow(player, "Total", MovementConfig.Network.SustainedRate, MovementConfig.Network.BurstCapacity, os.clock())
		return
	end

	-- Request numbers only ever go up, so a repeated number is a duplicate.
	if request.RequestId <= playerState.LastRequestId then
		return
	end
	playerState.LastRequestId = request.RequestId

	-- Stop requests are never dropped, so nobody can get stuck in a movement.
	local isWithinLimit = isWithinRateLimit(player, request.Action, os.clock())
	local isQueueFull = #playerState.Queue >= MovementConfig.Network.MaximumQueuedRequests
	if ActionNames.IsRelease(request.Action) then
		if isQueueFull then
			table.clear(playerState.Queue)
		end
	elseif not isWithinLimit or isQueueFull then
		-- Answers are limited as well, so spam cannot create network traffic.
		if RateLimiter.Allow(player, "Rejections", 2, 4, os.clock()) then
			sendResponse(player, request.Action, request.RequestId, request.CharacterGeneration, "RateLimited")
		end
		return
	end
	table.insert(playerState.Queue, { Request = request, Attempts = 0 })
	processQueue(player)
end

------------------------------------------------------------------------------
-- Continuous checks
------------------------------------------------------------------------------

local function confirmLanding(state: CharacterState)
	state.AirJumpsUsed = 0
	state.AirDashesUsed = 0
	state.HasFallen = false
end

local function updateGround(state: CharacterState, deltaTime: number)
	local now = os.clock()
	local rootPart = state.Record.RootPart
	local verticalSpeed = rootPart.AssemblyLinearVelocity.Y
	state.VerticalSpeed = verticalSpeed
	if verticalSpeed < -2 then
		state.HasFallen = true
	end

	local rootHeight = getRootHeight(state)
	-- The longer reach is only used to recognise very short ground contacts.
	local probe = RaycastUtils.ProbeGround(rootPart, rootHeight, 5, state.Params)
	local isGrounded = probe.IsGrounded and verticalSpeed < 5 and state.WallRun == nil and state.TreeHopEndsAt == nil

	if state.IsGrounded and not isGrounded then
		state.LeftGroundAt = now
	end
	state.IsGrounded = isGrounded
	if isGrounded then
		state.PlatformSpeed = if probe.Part ~= nil then probe.Part.AssemblyLinearVelocity.Magnitude else 0
	end

	if now < state.AirResetBlockedUntil then
		state.GroundedTime = 0
		return
	end
	if isGrounded then
		state.GroundedTime += deltaTime
		if state.GroundedTime >= MovementConfig.General.GroundConfirmationTime then
			confirmLanding(state)
		end
		return
	end
	state.GroundedTime = 0
	-- Jumping again right after touching the floor can be faster than the
	-- confirmation time. A fall that turns into rising close above walkable
	-- ground, without any approved air action, must have been a landing.
	if state.HasFallen and verticalSpeed > 15 and probe.Part ~= nil then
		confirmLanding(state)
	end
end

local function updateTimers(player: Player, state: CharacterState, deltaTime: number)
	local now = os.clock()
	if state.DashEndsAt ~= nil and now >= state.DashEndsAt then
		state.DashEndsAt = nil
	end
	if state.TreeHopEndsAt ~= nil and now >= state.TreeHopEndsAt then
		endTreeHop(state)
	end

	-- Safety net for a SprintStop that never arrived.
	if state.IsSprinting then
		state.StationaryTime = if isMoving(state) then 0 else state.StationaryTime + deltaTime
		if state.StationaryTime >= MovementConfig.Server.StationarySprintTimeout then
			state.IsSprinting = false
			notifyCancelled(player, state, "SprintStart", "NotMoving")
		end
	end
end

local function updateWallRun(player: Player, state: CharacterState)
	local session = state.WallRun
	if session == nil then
		return
	end
	local failure: Reason? = nil
	if os.clock() > session.EndsAt + MovementConfig.Network.LatencyAllowance then
		failure = "Expired" :: Reason
	else
		local contact = MovementValidator.FindWall(state.Record.RootPart, nil, state.Params)
		if contact == nil then
			session.MissedChecks += 1
			if session.MissedChecks >= 4 then
				failure = "InvalidWall" :: Reason
			end
		else
			session.MissedChecks = 0
			session.Part = contact.Part
		end
	end
	if failure ~= nil then
		endWallRun(state)
		notifyCancelled(player, state, "WallRunStart", failure)
	end
end

local function updateTraversal(player: Player, state: CharacterState)
	local humanoid = state.Record.Humanoid
	if (humanoid.Sit or humanoid.PlatformStand) and (state.WallRun ~= nil or state.TreeHopEndsAt ~= nil) then
		cancelActions(player, state, "ConflictingState")
	end
	updateWallRun(player, state)
end

-- Expected top speed right now, including every recently approved action.
local function getAllowance(
	playerState: PlayerState,
	state: CharacterState,
	now: number
): MovementValidator.MovementAllowance
	local general = MovementConfig.General
	local server = MovementConfig.Server
	local baseSpeed = if state.IsSprinting then general.SprintSpeed else general.WalkSpeed
	local horizontal = math.max(1, getSpeedMultiplier(playerState)) * baseSpeed
	local upward = server.MaximumUpwardSpeed
	for index = #state.Grants, 1, -1 do
		local grant = state.Grants[index]
		if grant.ExpiresAt <= now then
			table.remove(state.Grants, index)
		else
			horizontal = math.max(horizontal, grant.HorizontalSpeed)
			upward = math.max(upward, grant.UpwardSpeed)
		end
	end
	return {
		HorizontalSpeed = horizontal * server.SpeedToleranceMultiplier
			+ server.SpeedToleranceStuds
			+ state.PlatformSpeed,
		UpwardSpeed = upward + state.PlatformSpeed,
	}
end

-- Watches real movement. Only a clear, sustained excess is corrected, by
-- returning the character to its last plausible position. Nobody is punished.
local function observeMovement(playerState: PlayerState, state: CharacterState, deltaTime: number)
	local now = os.clock()
	local rootPart = state.Record.RootPart
	local humanoid = state.Record.Humanoid
	local position = rootPart.Position
	local lastPosition = state.LastPosition
	state.LastPosition = position

	local isExempt = now < state.ObservationPausedUntil
		or humanoid.Sit
		or humanoid.PlatformStand
		or rootPart.Anchored
	if lastPosition == nil or isExempt then
		state.HorizontalExcess = 0
		state.UpwardExcess = 0
		state.SafeFrame = rootPart.CFrame
		return
	end

	local allowance = getAllowance(playerState, state, now)
	local measured = MovementValidator.MeasureDisplacement(position - lastPosition, deltaTime, allowance)
	state.HorizontalExcess = math.max(0, state.HorizontalExcess + measured.HorizontalExcess)
	state.UpwardExcess = math.max(0, state.UpwardExcess + measured.UpwardExcess)

	local limit = MovementConfig.Server.MaximumExcessStuds
	if state.HorizontalExcess > limit or state.UpwardExcess > limit then
		local safeFrame = state.SafeFrame
		if safeFrame ~= nil then
			state.Record.Character:PivotTo(safeFrame)
			rootPart.AssemblyLinearVelocity = Vector3.zero
		end
		state.HorizontalExcess = 0
		state.UpwardExcess = 0
		state.LastPosition = nil
		-- Gives the client time to receive the corrected position.
		state.ObservationPausedUntil = now + 0.3
	elseif state.HorizontalExcess == 0 and state.UpwardExcess == 0 then
		state.SafeFrame = rootPart.CFrame
	end
end

local function onHeartbeat(deltaTime: number)
	local server = MovementConfig.Server
	groundTime += deltaTime
	traversalTime += deltaTime
	observationTime += deltaTime

	local groundElapsed = if groundTime >= 1 / server.GroundProbeRate then groundTime else nil
	local shouldCheckTraversal = traversalTime >= 1 / server.TraversalCheckRate
	local observationElapsed = if observationTime >= 1 / server.ObservationRate then observationTime else nil
	if groundElapsed ~= nil then
		groundTime = 0
	end
	if shouldCheckTraversal then
		traversalTime = 0
	end
	if observationElapsed ~= nil then
		observationTime = 0
	end

	for player, playerState in playerStates do
		local state = playerState.Current
		if state ~= nil and state.Record.IsAlive then
			if groundElapsed ~= nil then
				updateGround(state, groundElapsed)
				updateTimers(player, state, groundElapsed)
				updateDrains(player, state)
			end
			if shouldCheckTraversal then
				updateTraversal(player, state)
				replicateState(state)
			end
			if observationElapsed ~= nil then
				observeMovement(playerState, state, observationElapsed)
			end
		end
	end
end

------------------------------------------------------------------------------
-- Character lifecycle
------------------------------------------------------------------------------

local function createCharacterState(record: CharacterRecord): CharacterState
	return {
		Record = record,
		Params = RaycastUtils.CreateCharacterParams(record.Character, record.RootPart),
		Cooldowns = CooldownUtils.CreateTracker(),
		IsSprinting = false,
		StationaryTime = 0,
		DashEndsAt = nil,
		WallRun = nil,
		WallRunEndedAt = -math.huge,
		TreeHopEndsAt = nil,
		TreeHopEndedAt = -math.huge,
		TreeHopChain = 0,
		IsStunned = false,
		IsBlocking = false,
		IsAttacking = false,
		IsMovementLocked = false,
		IsGrounded = false,
		GroundedTime = 0,
		LeftGroundAt = -math.huge,
		VerticalSpeed = 0,
		HasFallen = false,
		AirJumpsUsed = 0,
		AirDashesUsed = 0,
		AirResetBlockedUntil = 0,
		PlatformSpeed = 0,
		LastPosition = nil,
		SafeFrame = nil,
		HorizontalExcess = 0,
		UpwardExcess = 0,
		Grants = {},
		ObservationPausedUntil = os.clock() + MovementConfig.Server.TeleportGracePeriod,
	}
end

local function onCharacterReady(player: Player, record: CharacterRecord)
	local playerState = playerStates[player]
	if playerState == nil then
		return
	end
	playerState.Current = createCharacterState(record)
	table.clear(playerState.SpeedModifiers)
	ResourceService.ResetResources(player)
end

local function onCharacterDied(player: Player, record: CharacterRecord)
	local playerState = playerStates[player]
	local state = if playerState ~= nil then playerState.Current else nil
	if state ~= nil and state.Record == record then
		cancelActions(player, state, "Dead")
	end
end

local function onCharacterRemoved(player: Player, record: CharacterRecord)
	local playerState = playerStates[player]
	local state = if playerState ~= nil then playerState.Current else nil
	if playerState ~= nil and state ~= nil and state.Record == record then
		playerState.Current = nil
		ResourceService.SetStaminaDrain(player, DRAIN_SPRINT, 0)
		ResourceService.SetStaminaDrain(player, DRAIN_WALL_RUN, 0)
	end
end

function MovementService.AddPlayer(player: Player)
	if playerStates[player] == nil then
		playerStates[player] = {
			Current = nil,
			LastRequestId = 0,
			Queue = {},
			IsQueueWaiting = false,
			SpeedModifiers = {},
		}
	end
end

function MovementService.RemovePlayer(player: Player)
	playerStates[player] = nil
	RateLimiter.RemovePlayer(player)
end

function MovementService.Start()
	if isStarted then
		return
	end
	isStarted = true
	CharacterService.CharacterReady.Connect(onCharacterReady)
	CharacterService.CharacterDied.Connect(onCharacterDied)
	CharacterService.CharacterRemoved.Connect(onCharacterRemoved)
	ResourceService.ExhaustionChanged.Connect(function(player: Player, isExhausted: boolean)
		local playerState = playerStates[player]
		local state = if playerState ~= nil then playerState.Current else nil
		if state == nil or not isExhausted then
			return
		end
		if state.IsSprinting then
			state.IsSprinting = false
			notifyCancelled(player, state, "SprintStart", "Exhausted")
		end
		if state.WallRun ~= nil then
			endWallRun(state)
			notifyCancelled(player, state, "WallRunStart", "Exhausted")
		end
		updateDrains(player, state)
	end)
	requestRemote.OnServerEvent:Connect(onRequest)
	RunService.Heartbeat:Connect(onHeartbeat)
end

------------------------------------------------------------------------------
-- Interface for other server systems (combat, travel, equipment)
-- Ownership: only server code may call these methods. The results reach the
-- client through the character attributes in AttributeNames.Character.
------------------------------------------------------------------------------

local function getCurrent(player: Player): CharacterState?
	local playerState = playerStates[player]
	return if playerState ~= nil then playerState.Current else nil
end

function MovementService.SetMovementLocked(player: Player, isLocked: boolean)
	local state = getCurrent(player)
	if state ~= nil then
		state.IsMovementLocked = isLocked
		if isLocked then
			cancelActions(player, state, "MovementLocked")
		end
		replicateState(state)
	end
end

function MovementService.SetStunned(player: Player, isStunned: boolean)
	local state = getCurrent(player)
	if state ~= nil then
		state.IsStunned = isStunned
		if isStunned then
			cancelActions(player, state, "Stunned")
		end
		replicateState(state)
	end
end

function MovementService.SetBlocking(player: Player, isBlocking: boolean)
	local state = getCurrent(player)
	if state ~= nil then
		state.IsBlocking = isBlocking
		replicateState(state)
	end
end

function MovementService.SetAttacking(player: Player, isAttacking: boolean)
	local state = getCurrent(player)
	if state ~= nil then
		state.IsAttacking = isAttacking
		replicateState(state)
	end
end

local function applySpeedModifiers(player: Player, playerState: PlayerState)
	local state = getCurrent(player)
	if state ~= nil then
		setAttribute(
			state.Record.Character,
			AttributeNames.Character.SpeedMultiplier,
			getSpeedMultiplier(playerState)
		)
	end
end

-- Multiplies walking and sprinting speed. 0.5 = half speed, 1.2 = 20% faster.
function MovementService.AddSpeedModifier(player: Player, modifierId: string, multiplier: number)
	local playerState = playerStates[player]
	if playerState ~= nil and MathUtils.IsFiniteNumber(multiplier) and multiplier >= 0 then
		playerState.SpeedModifiers[modifierId] = multiplier
		applySpeedModifiers(player, playerState)
	end
end

function MovementService.RemoveSpeedModifier(player: Player, modifierId: string)
	local playerState = playerStates[player]
	if playerState ~= nil then
		playerState.SpeedModifiers[modifierId] = nil
		applySpeedModifiers(player, playerState)
	end
end

function MovementService.CancelActiveMovement(player: Player)
	local state = getCurrent(player)
	if state ~= nil then
		cancelActions(player, state, "ConflictingState")
	end
end

function MovementService.CanPerformAction(player: Player, action: ActionName): (boolean, Reason)
	local state = getCurrent(player)
	if state == nil then
		return false, "NoCharacter"
	end
	local restriction: Reason? = getRestriction(state)
	if restriction ~= nil then
		return false, restriction
	elseif hasConflict(state, action) then
		return false, "ConflictingState"
	end
	return true, "Accepted"
end

function MovementService.GetMovementState(player: Player): MovementStateName
	local state = getCurrent(player)
	return if state ~= nil then resolveState(state) else StateNames.Names.Disabled
end

-- Call before knockback or launches, so the fast movement is not corrected.
function MovementService.AuthorizeMovement(
	player: Player,
	horizontalSpeed: number,
	upwardSpeed: number,
	duration: number
)
	local state = getCurrent(player)
	if state ~= nil then
		addGrant(state, horizontalSpeed, upwardSpeed, duration)
	end
end

-- Moves a character with permission, for example to a checkpoint.
function MovementService.TeleportCharacter(player: Player, destination: CFrame)
	local state = getCurrent(player)
	if state ~= nil and Players:FindFirstChild(player.Name) ~= nil then
		cancelActions(player, state, "ConflictingState")
		state.ObservationPausedUntil = os.clock() + MovementConfig.Server.TeleportGracePeriod
		state.LastPosition = nil
		state.Record.RootPart.AssemblyLinearVelocity = Vector3.zero
		state.Record.Character:PivotTo(destination)
	end
end

return table.freeze(MovementService)
