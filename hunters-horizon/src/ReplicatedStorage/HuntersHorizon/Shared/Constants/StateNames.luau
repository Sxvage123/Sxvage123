--!strict
-- StateNames: movement states, their priority, and the transition table.
--
-- TRANSITION TABLE (which action may start from which state)
--
--   Action        | Allowed starting states
--   --------------+---------------------------------------------------------
--   SprintStart   | Idle, Walking, Sprinting, Jumping, Falling
--   DoubleJump    | Jumping, Falling
--   GroundDash    | Idle, Walking, Sprinting
--   AirDash       | Jumping, Falling, WallRunning (interrupts the wall-run)
--   WallRunStart  | Jumping, Falling
--   WallJump      | WallRunning
--   TreeHop       | Idle, Walking, Sprinting, Jumping, Falling, WallRunning
--   SprintStop    | any state
--   WallRunStop   | any state
--
-- EXIT TABLE (how every temporary state ends)
--
--   Dashing       | duration, obstacle, stun, lock, death, respawn, rejection
--   WallRunning   | release grace, wall jump, duration, stamina, wall lost,
--                 | obstacle, ground, dash, tree-hop, stun, lock, death
--   TreeHopping   | landing, duration, obstacle, node lost, stun, lock, death
--   Disabled      | the server clears IsMovementLocked or IsStunned
--   Dead          | a new character spawns

local MovementTypes = require(script.Parent.Parent.Types.MovementTypes)

type ActionName = MovementTypes.ActionName
type MovementStateName = MovementTypes.MovementStateName
type StateSet = { [MovementStateName]: boolean }

local Names = {
	Idle = "Idle" :: MovementStateName,
	Walking = "Walking" :: MovementStateName,
	Sprinting = "Sprinting" :: MovementStateName,
	Jumping = "Jumping" :: MovementStateName,
	Falling = "Falling" :: MovementStateName,
	Dashing = "Dashing" :: MovementStateName,
	WallRunning = "WallRunning" :: MovementStateName,
	TreeHopping = "TreeHopping" :: MovementStateName,
	Disabled = "Disabled" :: MovementStateName,
	Dead = "Dead" :: MovementStateName,
}

local function createSet(stateNames: { MovementStateName }): StateSet
	local set: StateSet = {}
	for _, stateName: MovementStateName in stateNames do
		set[stateName] = true
	end
	return set
end

local function combine(...: StateSet): StateSet
	local result: StateSet = {}
	for _, set in { ... } do
		for stateName: MovementStateName, allowed in set do
			result[stateName] = allowed
		end
	end
	return result
end

local groundStates = createSet({ "Idle", "Walking", "Sprinting" })
local airStates = createSet({ "Jumping", "Falling" })
local wallState = createSet({ "WallRunning" })
local anyState =
	combine(groundStates, airStates, wallState, createSet({ "Dashing", "TreeHopping", "Disabled", "Dead" }))

local ActionStartStates: { [ActionName]: StateSet } = {
	SprintStart = combine(groundStates, airStates),
	SprintStop = anyState,
	DoubleJump = airStates,
	GroundDash = groundStates,
	AirDash = combine(airStates, wallState),
	WallRunStart = airStates,
	WallRunStop = anyState,
	WallJump = wallState,
	TreeHop = combine(groundStates, airStates, wallState),
}

export type StateInputs = {
	IsDead: boolean,
	IsMovementLocked: boolean,
	IsStunned: boolean,
	IsTreeHopping: boolean,
	IsDashing: boolean,
	IsWallRunning: boolean,
	IsGrounded: boolean,
	IsRising: boolean,
	IsSprinting: boolean,
	IsMoving: boolean,
}

local StateNames = {
	Names = table.freeze(Names),
}

function StateNames.CanStartAction(action: ActionName, state: MovementStateName): boolean
	local allowedStates = ActionStartStates[action]
	return allowedStates ~= nil and allowedStates[state] == true
end

-- Applies the documented priority order, highest priority first.
function StateNames.Resolve(inputs: StateInputs): MovementStateName
	if inputs.IsDead then
		return Names.Dead
	elseif inputs.IsMovementLocked or inputs.IsStunned then
		return Names.Disabled
	elseif inputs.IsTreeHopping then
		return Names.TreeHopping
	elseif inputs.IsDashing then
		return Names.Dashing
	elseif inputs.IsWallRunning then
		return Names.WallRunning
	elseif not inputs.IsGrounded then
		return if inputs.IsRising then Names.Jumping else Names.Falling
	elseif inputs.IsSprinting and inputs.IsMoving then
		return Names.Sprinting
	elseif inputs.IsMoving then
		return Names.Walking
	end
	return Names.Idle
end

return table.freeze(StateNames)
