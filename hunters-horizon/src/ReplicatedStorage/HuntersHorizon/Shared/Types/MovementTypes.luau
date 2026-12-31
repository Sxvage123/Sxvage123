--!strict
-- MovementTypes: the exact shapes of movement states, requests and responses.

export type ActionName =
	"SprintStart"
	| "SprintStop"
	| "DoubleJump"
	| "GroundDash"
	| "AirDash"
	| "WallRunStart"
	| "WallRunStop"
	| "WallJump"
	| "TreeHop"

export type MovementStateName =
	"Idle"
	| "Walking"
	| "Sprinting"
	| "Jumping"
	| "Falling"
	| "Dashing"
	| "WallRunning"
	| "TreeHopping"
	| "Disabled"
	| "Dead"

export type WallSide = "Left" | "Right"

export type Reason =
	"Accepted"
	| "AirActionUsed"
	| "ChainLimit"
	| "ConflictingState"
	| "Cooldown"
	| "Dead"
	| "Disabled"
	| "Duplicate"
	| "Exhausted"
	| "Expired"
	| "InsufficientStamina"
	| "InvalidDirection"
	| "InvalidNode"
	| "InvalidWall"
	| "Malformed"
	| "MovementLocked"
	| "NoCharacter"
	| "NoTarget"
	| "NotActive"
	| "NotAirborne"
	| "NotGrounded"
	| "NotMoving"
	| "Obstructed"
	| "OutOfRange"
	| "RateLimited"
	| "StaleCharacter"
	| "Stunned"
	| "Unreachable"
	| "Unresponsive"
	| "WallCooldown"

-- Client -> server. Optional fields are only sent by the actions that use them:
--   Direction  : GroundDash, AirDash
--   TargetNode : TreeHop
--   WallSide   : WallRunStart
export type MovementRequest = {
	Action: ActionName,
	RequestId: number,
	CharacterGeneration: number,
	Direction: Vector3?,
	TargetNode: Attachment?,
	WallSide: WallSide?,
}

-- Server -> client. RequestId 0 means "the server ended this action by itself".
export type MovementResponse = {
	Action: ActionName,
	RequestId: number,
	CharacterGeneration: number,
	Accepted: boolean,
	Reason: Reason,
	AuthoritativeStamina: number,
	ResourceRevision: number,
	AuthoritativeMovementState: MovementStateName,
}

export type GroundProbe = {
	IsGrounded: boolean,
	Distance: number,
	Part: BasePart?,
	Normal: Vector3,
}

export type WallContact = {
	Part: BasePart,
	Normal: Vector3,
	Position: Vector3,
	Distance: number,
	Side: WallSide,
}

export type TreeHopPlan = {
	Node: Attachment,
	LandingPosition: Vector3,
	LaunchVelocity: Vector3,
	TravelTime: number,
}

export type TreeHopResult = {
	Plan: TreeHopPlan?,
	Reason: Reason,
}

-- Broadcast by MovementController so camera, effects and animations can react.
export type MovementActionEvent = {
	Action: ActionName,
	Direction: Vector3,
	Position: Vector3,
	Duration: number,
	WallSide: WallSide?,
}

return table.freeze({})
