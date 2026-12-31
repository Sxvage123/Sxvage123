--[[ HUNTER'S HORIZON - MILESTONE 1 - PACKAGE A (18 scripts)
Paste everything into the Studio Command Bar and press Enter while the game is NOT running. ]]

--[[ Set this to true only to replace scripts that you or an older version have changed. ]]
local OVERWRITE_EXISTING = false

local PACKAGE = "A"
local NEXT_STEP = "package B (Blender models) or package C."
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
{ Number = 1, Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Types/SharedTypes", Source = [==[
--!strict
-- SharedTypes: type definitions used by both the server and the client.
-- This module contains no gameplay logic.

export type Connection = {
	Disconnect: () -> (),
	IsConnected: () -> boolean,
}

export type Signal<T...> = {
	Connect: (callback: (T...) -> ()) -> Connection,
	Fire: (T...) -> (),
	DisconnectAll: () -> (),
}

export type CleanupBag = {
	AddTask: (cleanupTask: () -> ()) -> (),
	AddConnection: (connection: RBXScriptConnection) -> (),
	AddSignalConnection: (connection: Connection) -> (),
	AddInstance: (instance: Instance) -> (),
	Clean: () -> (),
}

-- Everything a client controller needs to know about the current character.
export type CharacterContext = {
	Character: Model,
	Humanoid: Humanoid,
	RootPart: BasePart,
	Generation: number,
	Cleanup: CleanupBag,
}

-- Everything a server service needs to know about a player's character.
export type CharacterRecord = {
	Player: Player,
	Character: Model,
	Humanoid: Humanoid,
	RootPart: BasePart,
	Generation: number,
	IsAlive: boolean,
	Cleanup: CleanupBag,
}

export type ResourceSnapshot = {
	Stamina: number,
	MaxStamina: number,
	IsExhausted: boolean,
	Revision: number,
}

export type InputActionName =
	"Jump"
	| "Sprint"
	| "Dash"
	| "TreeHop"
	| "LockOn"
	| "PreviousTarget"
	| "NextTarget"

export type InputDevice = "Keyboard" | "Gamepad" | "Touch"

return table.freeze({})
]==] },
{ Number = 2, Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Types/MovementTypes", Source = [==[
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
]==] },
{ Number = 3, Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Types/CameraTypes", Source = [==[
--!strict
-- CameraTypes: shapes used by the lock-on and camera systems.

export type TargetKind = "Humanoid" | "Static"

export type TargetInfo = {
	Model: Model,
	Kind: TargetKind,
	RootPart: BasePart,
	Humanoid: Humanoid?,
	Aim: Attachment?,
}

export type TargetCandidate = {
	Info: TargetInfo,
	Score: number,
	ScreenX: number,
}

export type TargetReleaseReason =
	"Manual"
	| "TargetDied"
	| "TargetRemoved"
	| "OutOfRange"
	| "Occluded"
	| "CharacterDied"
	| "CharacterRemoved"
	| "NotEligible"

return table.freeze({})
]==] },
{ Number = 4, Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Constants/ActionNames", Source = [==[
--!strict
-- ActionNames: the only movement actions a client is allowed to request.

local MovementTypes = require(script.Parent.Parent.Types.MovementTypes)

type ActionName = MovementTypes.ActionName

local allNames: { ActionName } = {
	"SprintStart",
	"SprintStop",
	"DoubleJump",
	"GroundDash",
	"AirDash",
	"WallRunStart",
	"WallRunStop",
	"WallJump",
	"TreeHop",
}

local lookup: { [string]: ActionName } = {}
for _, actionName: ActionName in allNames do
	lookup[actionName] = actionName
end

local ActionNames = {
	All = table.freeze(allNames),
}

-- Turns untrusted text into a known action name, or nil when it is not one.
function ActionNames.Parse(value: string): ActionName?
	return lookup[value]
end

-- Stop requests are always processed, even when a player is rate limited.
function ActionNames.IsRelease(action: ActionName): boolean
	return action == "SprintStop" or action == "WallRunStop"
end

return table.freeze(ActionNames)
]==] },
{ Number = 5, Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Constants/AttributeNames", Source = [==[
--!strict
-- AttributeNames: every replicated attribute name, defined once.
-- Player and Character attributes are written by the server only.

local AttributeNames = {
	Player = table.freeze({
		Stamina = "Stamina",
		MaxStamina = "MaxStamina",
		IsExhausted = "IsExhausted",
		ResourceRevision = "ResourceRevision",
	}),

	Character = table.freeze({
		MovementState = "MovementState",
		IsSprinting = "IsSprinting",
		IsDashing = "IsDashing",
		IsWallRunning = "IsWallRunning",
		IsTreeHopping = "IsTreeHopping",
		IsStunned = "IsStunned",
		IsBlocking = "IsBlocking",
		IsAttacking = "IsAttacking",
		IsMovementLocked = "IsMovementLocked",
		CharacterGeneration = "CharacterGeneration",
		-- Combined result of every server speed modifier. The client needs it so
		-- that future slows and buffs stay server-authoritative.
		SpeedMultiplier = "SpeedMultiplier",
	}),

	Target = table.freeze({
		DisplayName = "TargetDisplayName",
		Health = "TargetHealth",
		MaxHealth = "TargetMaxHealth",
	}),
}

return table.freeze(AttributeNames)
]==] },
{ Number = 6, Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Constants/TagNames", Source = [==[
--!strict
-- TagNames: every CollectionService tag, defined once.

local TagNames = {
	-- BasePart whose near-vertical faces can be wall-run.
	WallRunnable = "WallRunnable",
	-- Attachment placed exactly where the avatar's feet should land.
	TreeHopNode = "TreeHopNode",
	-- Model that can be locked on to.
	LockOnTarget = "LockOnTarget",
	-- Model that must never be locked on to.
	FriendlyNPC = "FriendlyNPC",
}

return table.freeze(TagNames)
]==] },
{ Number = 7, Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Constants/StateNames", Source = [==[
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
]==] },
{ Number = 8, Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Config/MovementConfig", Source = [==[
--!strict
-- MovementConfig: every number that controls movement.
-- Distances are in studs, speeds in studs per second, times in seconds.
-- Change values here only. No other script stores a copy of them.

export type RateLimit = { SustainedRate: number, BurstCapacity: number }

local MovementConfig = {
	General = table.freeze({
		WalkSpeed = 16,
		SprintSpeed = 28,
		JumpPower = 50,
		SprintAccelerationTime = 0.18,
		SprintDecelerationTime = 0.12,
		CoyoteTime = 0.12,
		JumpBufferTime = 0.15,
		GroundConfirmationTime = 0.08,
		-- How far below the feet still counts as standing on the ground.
		GroundTolerance = 0.6,
		-- Surfaces flatter than this count as walkable ground (1 = flat, 0 = wall).
		MinimumGroundNormalY = 0.6,
		-- A direction change shorter than this does not end a sprint.
		SprintStopGraceTime = 0.15,
		-- How quickly the character turns to face a lock-on target or wall.
		FacingResponsiveness = 45,
	}),

	DoubleJump = table.freeze({
		Enabled = true,
		MaximumExtraJumps = 1,
		VerticalVelocity = 56,
		MinimumAirTime = 0.12,
		StaminaCost = 12,
		InputCooldown = 0.15,
		-- Under a low ceiling the jump is weakened, but never below this speed.
		MinimumVerticalVelocity = 18,
	}),

	Dash = table.freeze({
		Enabled = true,
		GroundDashSpeed = 78,
		AirDashSpeed = 86,
		DashDuration = 0.18,
		DashCooldown = 0.85,
		StaminaCost = 22,
		MaximumAirDashes = 1,
		DashEndMomentumMultiplier = 0.35,
		CollisionPadding = 1.5,
		-- Kept for future combat code. Dashes never grant invulnerability.
		InvulnerabilityEnabled = false,
		-- A dash that could travel less than this is not started at all.
		MinimumDashDistance = 1,
	}),

	WallRun = table.freeze({
		Enabled = true,
		WallRunSpeed = 30,
		MaximumDuration = 1.8,
		DetectionDistance = 3.5,
		MinimumForwardSpeed = 12,
		StaminaDrainPerSecond = 14,
		EntryCost = 5,
		WallJumpVerticalVelocity = 52,
		WallJumpOutwardVelocity = 36,
		SameWallCooldown = 0.65,
		MaximumWallNormalY = 0.25,
		GravityMultiplier = 0.18,
		ReleaseGracePeriod = 0.15,
		MinimumAirTime = 0.1,
		-- Distance kept between the character's center and the wall surface.
		WallSeparation = 1.9,
		-- Vertical speed is limited so a wall-run stays level and readable.
		MaximumClimbSpeed = 12,
		MaximumFallSpeed = 6,
		-- How much forward speed a wall jump keeps.
		WallJumpMomentumMultiplier = 0.85,
		-- Time during which the push away from the wall cannot be steered back.
		WallJumpControlTime = 0.16,
	}),

	TreeHop = table.freeze({
		Enabled = true,
		MaximumDetectionDistance = 38,
		MinimumDetectionDistance = 4,
		MaximumVerticalDifference = 25,
		-- Largest angle between the camera direction and the branch.
		TargetConeDegrees = 55,
		StaminaCost = 15,
		Cooldown = 0.45,
		MinimumTravelTime = 0.25,
		MaximumTravelTime = 0.65,
		MaximumChainCount = 4,
		ChainResetTime = 1.5,
		-- The middle of the arc must pass at least this far above the straight
		-- line between the start and the landing point.
		MinimumArcClearance = 4,
		MaximumLaunchSpeed = 90,
		ScreenCenterWeight = 0.5,
		DistanceWeight = 0.3,
		FacingWeight = 0.2,
		ScanRate = 10,
		-- How many of the best-scoring branches get a full path check per scan.
		PathChecksPerScan = 3,
		-- Speed kept after landing.
		LandingMomentumMultiplier = 0.3,
		-- Leaving the planned arc by more than this many studs cancels the hop.
		MaximumDeviation = 7,
	}),

	Network = table.freeze({
		SustainedRate = 12,
		BurstCapacity = 20,
		-- Separate, stricter limits per action.
		ActionLimits = {
			SprintStart = { SustainedRate = 5, BurstCapacity = 8 },
			DoubleJump = { SustainedRate = 4, BurstCapacity = 5 },
			GroundDash = { SustainedRate = 3, BurstCapacity = 4 },
			AirDash = { SustainedRate = 3, BurstCapacity = 4 },
			WallRunStart = { SustainedRate = 4, BurstCapacity = 6 },
			WallJump = { SustainedRate = 4, BurstCapacity = 6 },
			TreeHop = { SustainedRate = 4, BurstCapacity = 6 },
		} :: { [string]: RateLimit },
		-- The client stops waiting for an answer after this long.
		ResponseTimeout = 1.5,
		-- The server sees characters slightly in the past, so a physical check
		-- that fails is repeated a few times before the request is rejected.
		ValidationRetryCount = 3,
		ValidationRetryInterval = 0.07,
		MaximumQueuedRequests = 16,
		-- Cooldowns may arrive this much early because of network jitter.
		CooldownTolerance = 0.12,
		-- Extra reach allowed when the server repeats a distance check.
		DistanceTolerance = 6,
		-- Seconds of movement the server's view may lag behind the client.
		LatencyAllowance = 0.25,
	}),

	Server = table.freeze({
		GroundProbeRate = 30,
		TraversalCheckRate = 10,
		ObservationRate = 10,
		-- Normal walking and sprinting may exceed the expected speed this much.
		SpeedToleranceMultiplier = 1.25,
		SpeedToleranceStuds = 6,
		-- Unexplained distance that must build up before a correction happens.
		MaximumExcessStuds = 18,
		MaximumUpwardSpeed = 75,
		-- Extra time after an approved action in which its speed stays allowed.
		GrantLinger = 0.6,
		TeleportGracePeriod = 1.5,
		-- A sprint without real movement is ended by the server after this long.
		StationarySprintTimeout = 1,
		StationarySpeed = 2,
	}),

	-- Optional animations. Leave a value as "" to use the default Roblox
	-- animations. To use your own, paste the number or the full
	-- "rbxassetid://..." text of an animation that you uploaded.
	Animations = table.freeze({
		Sprint = "",
		DoubleJump = "",
		DashForward = "",
		DashBackward = "",
		DashLeft = "",
		DashRight = "",
		WallRunLeft = "",
		WallRunRight = "",
		WallJump = "",
		TreeHop = "",
	}),

	-- Optional sounds, same rules as animations.
	Sounds = table.freeze({
		DoubleJump = "",
		Dash = "",
		WallJump = "",
		TreeHop = "",
	}),
}

return table.freeze(MovementConfig)
]==] },
{ Number = 9, Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Config/CameraConfig", Source = [==[
--!strict
-- CameraConfig: camera, field of view and lock-on settings.

local CameraConfig = {
	DefaultFOV = 70,
	SprintFOV = 79,
	DashFOV = 86,
	LockOnFOV = 74,
	FOVResponse = 10,
	DashFOVRecoveryTime = 0.25,
	WallRunRollDegrees = 7,
	CameraRollResponse = 12,

	LockOnDistance = 12,
	LockOnHeight = 3,
	LockOnShoulderOffset = 2,
	LockOnResponse = 12,
	-- The lock-on camera never tilts further up or down than these angles.
	LockOnMaximumPitchUp = 40,
	LockOnMaximumPitchDown = 45,
	-- Time used to glide back to the normal camera after unlocking.
	UnlockBlendTime = 0.3,
	-- Free space kept between the camera and solid scenery.
	CollisionRadius = 0.6,

	MinimumZoom = 5,
	MaximumZoom = 24,

	MaximumTargetDistance = 85,
	TargetReleaseDistance = 105,
	-- Largest angle between the camera direction and a new target.
	TargetAcquisitionConeDegrees = 65,
	OcclusionGracePeriod = 0.75,
	TargetSwitchCooldown = 0.2,
	TargetScanRate = 10,

	-- Whale Island is a safe PvE zone: keep this false.
	AllowPlayerTargets = false,

	ScreenCenterWeight = 0.55,
	DistanceWeight = 0.3,
	FacingWeight = 0.15,

	-- While locked on, keep the mouse in the center of the screen.
	LockMouseWhileLockedOn = true,
}

return table.freeze(CameraConfig)
]==] },
{ Number = 10, Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Config/HUDConfig", Source = [==[
--!strict
-- HUDConfig: colors, sizes and visual-effect switches.

local HUDConfig = {
	Colors = table.freeze({
		Background = Color3.fromHex("#101318"),
		SecondaryBackground = Color3.fromHex("#191E26"),
		PanelBorder = Color3.fromHex("#343C49"),
		PrimaryText = Color3.fromHex("#F2F4F8"),
		SecondaryText = Color3.fromHex("#A4ADBA"),
		GoldAccent = Color3.fromHex("#E5B85A"),

		HealthPrimary = Color3.fromHex("#D94852"),
		HealthHighlight = Color3.fromHex("#FF737D"),
		StaminaPrimary = Color3.fromHex("#28B887"),
		StaminaHighlight = Color3.fromHex("#65E6B5"),

		Warning = Color3.fromHex("#FFAE42"),
		Critical = Color3.fromHex("#FF4848"),
	}),

	Fonts = table.freeze({
		Regular = Enum.Font.GothamMedium,
		Bold = Enum.Font.GothamBold,
	}),

	Layout = table.freeze({
		ReferenceResolution = Vector2.new(1920, 1080),
		PanelWidth = 340,
		PanelPadding = 16,
		HealthBarHeight = 18,
		StaminaBarHeight = 13,
		BarSpacing = 9,
		CornerRadius = 5,
		ScreenMargin = 28,
		-- Smallest and largest automatic interface scale.
		MinimumScale = 0.8,
		MaximumScale = 1.25,
		-- On touch screens the panel uses up to this fraction of the width.
		TouchPanelWidthFraction = 0.4,
		TouchMinimumScale = 0.66,
		TouchMaximumScale = 1.1,
		TouchScreenMargin = 10,
	}),

	Bars = table.freeze({
		-- Higher numbers make the bars follow their value faster.
		FillResponse = 16,
		TrailResponse = 4,
		TrailDelay = 0.4,
		PulseSpeed = 5,
		PulseStrength = 0.35,
	}),

	Reticle = table.freeze({
		Size = 26,
		HealthBarWidth = 120,
	}),

	TreeHopIndicator = table.freeze({
		Size = 22,
		FollowResponse = 18,
		FadeResponse = 14,
	}),

	Touch = table.freeze({
		-- Sizes are fractions of the Roblox jump button.
		ButtonScale = 0.72,
		SmallButtonScale = 0.56,
		MinimumButtonSize = 40,
		-- Used only when the Roblox jump button does not exist.
		FallbackJumpButtonSize = 80,
	}),

	Effects = table.freeze({
		EnableMovementEffects = true,
		EnableCameraRoll = true,
		EnableFOVEffects = true,
		ReducedEffects = false,
	}),
}

return table.freeze(HUDConfig)
]==] },
{ Number = 11, Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Config/ResourceConfig", Source = [==[
--!strict
-- ResourceConfig: health and stamina settings.
-- Action costs (dash, double jump, ...) live next to their action in
-- MovementConfig, so every cost exists in exactly one place.

local ResourceConfig = {
	Health = table.freeze({
		DefaultMaxHealth = 100,
		-- The health bar pulses below this fraction of maximum health.
		CriticalFraction = 0.25,
	}),

	Stamina = table.freeze({
		MaxStamina = 100,
		StartingStamina = 100,
		SprintDrainPerSecond = 8,
		RegenerationPerSecond = 18,
		RegenerationDelay = 1.25,
		ExhaustionRecoveryThreshold = 20,
		-- Percent of maximum stamina at which the bar turns amber.
		LowStaminaThreshold = 25,
	}),

	ResourceSimulationRate = 20,
	ResourceReplicationRate = 10,
}

return table.freeze(ResourceConfig)
]==] },
{ Number = 12, Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Config/TestingConfig", Source = [==[
--!strict
-- TestingConfig: settings for the Studio-only movement course.
-- Set Enabled to false to play without the course.

export type PartStyle = { Color: Color3, Material: Enum.Material }

local function style(hex: string, material: Enum.Material): PartStyle
	return { Color = Color3.fromHex(hex), Material = material }
end

-- Correct size of every template in studs (X = width, Y = height, Z = depth).
local templateSizes: { [string]: Vector3 } = {
	HH_TestPlatform = Vector3.new(20, 2, 20),
	HH_TestWall = Vector3.new(2, 20, 40),
	HH_TestTree = Vector3.new(22, 35, 22),
	HH_TestBranch = Vector3.new(12, 2, 5),
	HH_TestTarget = Vector3.new(4, 6, 3),
	HH_TestArch = Vector3.new(16, 16, 3),
	HH_TestRock = Vector3.new(8, 7, 8),
}
table.freeze(templateSizes)

-- Colors and materials of the Blender meshes, found by mesh name. The
-- Studio importer does not always keep the colors of simple materials.
local partStyles: { [string]: PartStyle } = {
	HH_TestPlatform_Stone = style("#6F7683", Enum.Material.Slate),
	HH_TestPlatform_Edge = style("#8D94A1", Enum.Material.Slate),
	HH_TestWall_Rock = style("#5E6675", Enum.Material.Rock),
	HH_TestWall_Trim = style("#C39A4C", Enum.Material.Metal),
	HH_TestTree_Trunk = style("#6B4A32", Enum.Material.Wood),
	HH_TestTree_Foliage = style("#3F7A4C", Enum.Material.Grass),
	HH_TestTree_FoliageLight = style("#5C9A57", Enum.Material.Grass),
	HH_TestBranch_Wood = style("#7A5639", Enum.Material.Wood),
	HH_TestBranch_Top = style("#94A05C", Enum.Material.Grass),
	HH_TestTarget_Wood = style("#8A6240", Enum.Material.Wood),
	HH_TestTarget_White = style("#E9E3D3", Enum.Material.SmoothPlastic),
	HH_TestTarget_Red = style("#C2433F", Enum.Material.SmoothPlastic),
	HH_TestTarget_Gold = style("#E5B85A", Enum.Material.Metal),
	HH_TestArch_Wood = style("#6E4B31", Enum.Material.Wood),
	HH_TestArch_Gold = style("#E5B85A", Enum.Material.Metal),
	HH_TestRock_Dark = style("#646A72", Enum.Material.Slate),
	HH_TestRock_Mid = style("#7A8088", Enum.Material.Slate),
	HH_TestRock_Light = style("#929890", Enum.Material.Slate),
}
table.freeze(partStyles)

local TestingConfig = {
	Enabled = true,

	-- Center of the spawn platform. The course extends in the -Z direction and
	-- floats high above the default baseplate, away from permanent content.
	Origin = Vector3.new(0, 60, 900),

	-- Names of the seven Blender models, exactly as they must appear in
	-- ServerStorage > HuntersHorizon > BlenderAssets > Testing.
	Templates = table.freeze({
		Platform = "HH_TestPlatform",
		Wall = "HH_TestWall",
		Tree = "HH_TestTree",
		Branch = "HH_TestBranch",
		Target = "HH_TestTarget",
		Arch = "HH_TestArch",
		Rock = "HH_TestRock",
	}),

	TemplateSizes = templateSizes,

	-- Imported models within this fraction of the correct size are accepted.
	SizeTolerance = 0.06,

	Course = table.freeze({
		SprintLaneLength = 100,
		DistanceMarkerSpacing = 20,
		DoubleJumpHeight = 10,
		DashGap = 14,
		WallRunLength = 35,
		TreeHopSpacing = 20,
		TreeHopRise = 3.5,
		NearTargetDistances = table.freeze({ 20, 32, 45 }),
		FarTargetDistance = 120,
		-- Players who fall this far below the course are brought back.
		RecoveryDepth = 35,
		-- Seconds until a destroyed or defeated test target returns.
		TargetRespawnTime = 6,
	}),

	-- Trunk half-width of the Blender tree at branch height, in studs.
	TreeTrunkRadius = 1.6,
	-- Height of a branch's walking surface above the ground of its tree.
	TreeBranchHeight = 11,

	PartStyles = partStyles,
}

return table.freeze(TestingConfig)
]==] },
{ Number = 13, Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Utilities/Cleanup", Source = [==[
--!strict
-- Cleanup: keeps track of connections, instances and tasks so they can all be
-- removed together. Also provides a small typed signal.

local SharedTypes = require(script.Parent.Parent.Types.SharedTypes)

type Connection = SharedTypes.Connection
type Signal<T...> = SharedTypes.Signal<T...>
type CleanupBag = SharedTypes.CleanupBag

local Cleanup = {}

-- Runs a cleanup task without letting one failure stop the remaining ones.
local function runTask(cleanupTask: () -> ())
	local success, message = pcall(function(): unknown
		cleanupTask()
		return nil
	end)
	if not success then
		warn("[HuntersHorizon] A cleanup task failed: " .. tostring(message))
	end
end

function Cleanup.CreateBag(): CleanupBag
	local tasks: { () -> () } = {}

	local function addTask(cleanupTask: () -> ())
		table.insert(tasks, cleanupTask)
	end

	local bag: CleanupBag = {
		AddTask = addTask,

		AddConnection = function(connection: RBXScriptConnection)
			addTask(function()
				connection:Disconnect()
			end)
		end,

		AddSignalConnection = function(connection: Connection)
			addTask(connection.Disconnect)
		end,

		AddInstance = function(instance: Instance)
			addTask(function()
				instance:Destroy()
			end)
		end,

		-- Newest items are cleaned first. The bag can be reused afterwards.
		Clean = function()
			local pending = tasks
			tasks = {}
			for index = #pending, 1, -1 do
				runTask(pending[index])
			end
		end,
	}
	return bag
end

function Cleanup.CreateSignal<T...>(): Signal<T...>
	type Listener = { Callback: (T...) -> (), Active: boolean }
	local listeners: { Listener } = {}

	local signal: Signal<T...> = {
		Connect = function(callback: (T...) -> ()): Connection
			local listener: Listener = { Callback = callback, Active = true }
			-- A new list is created so that a running Fire is not disturbed.
			local updated = table.clone(listeners)
			table.insert(updated, listener)
			listeners = updated

			local connection: Connection = {
				Disconnect = function()
					if not listener.Active then
						return
					end
					listener.Active = false
					local remaining: { Listener } = {}
					for _, other in listeners do
						if other ~= listener then
							table.insert(remaining, other)
						end
					end
					listeners = remaining
				end,
				IsConnected = function(): boolean
					return listener.Active
				end,
			}
			return connection
		end,

		Fire = function(...: T...)
			for _, listener in listeners do
				if listener.Active then
					listener.Callback(...)
				end
			end
		end,

		DisconnectAll = function()
			for _, listener in listeners do
				listener.Active = false
			end
			listeners = {}
		end,
	}
	return signal
end

return table.freeze(Cleanup)
]==] },
{ Number = 14, Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Utilities/MathUtils", Source = [==[
--!strict
-- MathUtils: small math helpers. All smoothing is frame-rate independent.

local MathUtils = {}

function MathUtils.IsFiniteNumber(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function MathUtils.IsFiniteVector3(value: Vector3): boolean
	return MathUtils.IsFiniteNumber(value.X)
		and MathUtils.IsFiniteNumber(value.Y)
		and MathUtils.IsFiniteNumber(value.Z)
end

function MathUtils.Clamp01(value: number): number
	return math.clamp(value, 0, 1)
end

-- Fraction to move toward a goal this frame. Higher response = faster.
function MathUtils.DampAlpha(response: number, deltaTime: number): number
	return 1 - math.exp(-response * deltaTime)
end

function MathUtils.Damp(current: number, goal: number, response: number, deltaTime: number): number
	return current + (goal - current) * MathUtils.DampAlpha(response, deltaTime)
end

-- Moves a number toward a goal by at most maximumStep.
function MathUtils.MoveTowards(current: number, goal: number, maximumStep: number): number
	local difference = goal - current
	if math.abs(difference) <= maximumStep then
		return goal
	end
	return current + math.sign(difference) * maximumStep
end

function MathUtils.Flatten(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
end

-- Horizontal unit direction, or the fallback when the vector is too short.
function MathUtils.FlatUnit(vector: Vector3, fallback: Vector3): Vector3
	local flat = MathUtils.Flatten(vector)
	if flat.Magnitude < 1e-3 then
		return fallback
	end
	return flat.Unit
end

function MathUtils.AngleBetweenDegrees(a: Vector3, b: Vector3): number
	if a.Magnitude < 1e-6 or b.Magnitude < 1e-6 then
		return 0
	end
	return math.deg(math.acos(math.clamp(a.Unit:Dot(b.Unit), -1, 1)))
end

-- Launch velocity that covers a displacement in exactly travelTime seconds
-- while gravity pulls the character down.
function MathUtils.GetLaunchVelocity(displacement: Vector3, gravity: number, travelTime: number): Vector3
	return displacement / travelTime + Vector3.yAxis * (gravity * travelTime / 2)
end

-- Position on a ballistic arc after `time` seconds.
function MathUtils.GetArcPosition(origin: Vector3, launchVelocity: Vector3, gravity: number, time: number): Vector3
	return origin + launchVelocity * time - Vector3.yAxis * (gravity * time * time / 2)
end

return table.freeze(MathUtils)
]==] },
{ Number = 15, Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Utilities/RaycastUtils", Source = [==[
--!strict
-- RaycastUtils: every physical question the movement system asks the world.
-- The server and the client run the same checks from the same code.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Shared = script.Parent.Parent
local MovementConfig = require(Shared.Config.MovementConfig)
local MovementTypes = require(Shared.Types.MovementTypes)
local TagNames = require(Shared.Constants.TagNames)
local MathUtils = require(script.Parent.MathUtils)

type GroundProbe = MovementTypes.GroundProbe
type WallContact = MovementTypes.WallContact
type WallSide = MovementTypes.WallSide
type TreeHopResult = MovementTypes.TreeHopResult
type Reason = MovementTypes.Reason

local RaycastUtils = {}

-- Part of the legs ignored by horizontal sweeps, so small steps do not block.
local STEP_HEIGHT_FRACTION = 0.35
local ARC_SEGMENTS = 8
local TRAVEL_TIME_STEP = 0.05
local UP = Vector3.yAxis

-- Casts ignore the character itself, cosmetic effects and anything the
-- character could walk through (CanCollide off or a non-colliding group).
function RaycastUtils.CreateCharacterParams(character: Model, rootPart: BasePart): RaycastParams
	local ignored: { Instance } = { character }
	local runtime = Workspace:FindFirstChild("Runtime")
	if runtime ~= nil then
		table.insert(ignored, runtime)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	params.RespectCanCollide = true
	params.IgnoreWater = true
	params.CollisionGroup = rootPart.CollisionGroup
	return params
end

-- Looks for walkable ground below the feet, up to extraDistance studs down.
-- Only upward-facing surfaces count, so walls and ceilings are never ground.
function RaycastUtils.ProbeGround(
	rootPart: BasePart,
	rootHeight: number,
	extraDistance: number,
	params: RaycastParams
): GroundProbe
	local minimumNormalY = MovementConfig.General.MinimumGroundNormalY
	local origin = rootPart.Position
	local reach = rootHeight + extraDistance
	local boxSize = Vector3.new(rootPart.Size.X * 0.7, 0.2, rootPart.Size.Z * 0.7)

	local result = Workspace:Blockcast(CFrame.new(origin), boxSize, -UP * reach, params)
	if result == nil or result.Normal.Y < minimumNormalY then
		result = Workspace:Raycast(origin, -UP * reach, params)
	end
	if result == nil or result.Normal.Y < minimumNormalY then
		return { IsGrounded = false, Distance = math.huge, Part = nil, Normal = UP }
	end

	local distance = math.max(0, origin.Y - result.Position.Y - rootHeight)
	return {
		IsGrounded = distance <= MovementConfig.General.GroundTolerance,
		Distance = distance,
		Part = result.Instance,
		Normal = result.Normal,
	}
end

-- Sweeps the whole body forward and returns how far it can travel safely.
function RaycastUtils.SweepBody(
	rootPart: BasePart,
	rootHeight: number,
	direction: Vector3,
	distance: number,
	params: RaycastParams
): number
	local minimumNormalY = MovementConfig.General.MinimumGroundNormalY
	local origin = rootPart.Position
	local stepHeight = rootHeight * STEP_HEIGHT_FRACTION
	local bottom = origin.Y - rootHeight + stepHeight
	local top = origin.Y + rootPart.Size.Y * 0.9
	local center = Vector3.new(origin.X, (bottom + top) / 2, origin.Z)
	local boxSize = Vector3.new(rootPart.Size.X * 0.9, top - bottom, 0.4)

	local allowed = distance
	local sweep = Workspace:Blockcast(CFrame.lookAlong(center, direction), boxSize, direction * distance, params)
	-- Walkable slopes are not obstacles.
	if sweep ~= nil and sweep.Normal.Y < minimumNormalY then
		allowed = math.min(allowed, sweep.Distance)
	end
	-- A shape cast ignores objects it already touches, a ray does not.
	local ray = Workspace:Raycast(origin, direction * distance, params)
	if ray ~= nil and ray.Normal.Y < minimumNormalY then
		allowed = math.min(allowed, ray.Distance)
	end
	return math.max(0, allowed)
end

-- Free space above the head, up to maximumDistance.
function RaycastUtils.GetCeilingClearance(rootPart: BasePart, maximumDistance: number, params: RaycastParams): number
	local headHeight = rootPart.Size.Y
	local boxSize = Vector3.new(rootPart.Size.X * 0.8, 0.2, rootPart.Size.Z * 0.8)
	local result =
		Workspace:Blockcast(CFrame.new(rootPart.Position), boxSize, UP * (headHeight + maximumDistance), params)
	if result == nil then
		return maximumDistance
	end
	return math.max(0, result.Distance - headHeight)
end

function RaycastUtils.IsValidWall(part: Instance, normal: Vector3): boolean
	return math.abs(normal.Y) <= MovementConfig.WallRun.MaximumWallNormalY
		and CollectionService:HasTag(part, TagNames.WallRunnable)
end

-- Searches for the nearest tagged wall on the requested sides.
-- `forward` is the horizontal travel direction.
function RaycastUtils.FindWall(
	rootPart: BasePart,
	forward: Vector3,
	distance: number,
	side: WallSide?,
	params: RaycastParams
): WallContact?
	local right = forward:Cross(UP)
	local origins = {
		rootPart.Position + UP * (rootPart.Size.Y * 0.35),
		rootPart.Position - UP * (rootPart.Size.Y * 0.35),
	}

	local function searchSide(sideName: WallSide, sideDirection: Vector3): WallContact?
		local best: WallContact? = nil
		local directions = {
			sideDirection,
			(sideDirection + forward * 0.6).Unit,
			(sideDirection - forward * 0.4).Unit,
		}
		for _, origin in origins do
			for _, direction in directions do
				local result = Workspace:Raycast(origin, direction * distance, params)
				if result ~= nil and RaycastUtils.IsValidWall(result.Instance, result.Normal) then
					local separation = math.abs((origin - result.Position):Dot(result.Normal))
					if best == nil or separation < best.Distance then
						best = {
							Part = result.Instance,
							Normal = MathUtils.FlatUnit(result.Normal, -sideDirection),
							Position = result.Position,
							Distance = separation,
							Side = sideName,
						}
					end
				end
			end
		end
		return best
	end

	local left = if side ~= "Right" then searchSide("Left", -right) else nil
	local other = if side ~= "Left" then searchSide("Right", right) else nil
	if left ~= nil and other ~= nil then
		return if left.Distance <= other.Distance then left else other
	end
	return left or other
end

-- True when nothing solid is between two points. Hitting `target`, or anything
-- inside it, still counts as seeing it.
function RaycastUtils.HasLineOfSight(
	origin: Vector3,
	destination: Vector3,
	target: Instance?,
	params: RaycastParams
): boolean
	local result = Workspace:Raycast(origin, destination - origin, params)
	if result == nil then
		return true
	end
	return target ~= nil and (result.Instance == target or result.Instance:IsDescendantOf(target))
end

-- True when the whole body can move from `origin` by `displacement`.
-- The checked box reaches from just above the feet to the top of the head.
function RaycastUtils.IsPathClear(
	origin: Vector3,
	displacement: Vector3,
	rootPart: BasePart,
	rootHeight: number,
	volumeScale: number,
	params: RaycastParams
): boolean
	if displacement.Magnitude < 1e-3 then
		return true
	end
	local bottom = -rootHeight + 0.6
	local top = rootPart.Size.Y * 0.9
	local boxSize = Vector3.new(
		rootPart.Size.X * 0.8 * volumeScale,
		(top - bottom) * volumeScale,
		rootPart.Size.Z * 0.8 * volumeScale
	)
	local forward = MathUtils.FlatUnit(displacement, -Vector3.zAxis)
	local frame = CFrame.lookAlong(origin + UP * ((bottom + top) / 2), forward)
	return Workspace:Blockcast(frame, boxSize, displacement, params) == nil
end

-- Sweeps the body along a ballistic arc in short straight pieces.
function RaycastUtils.IsArcClear(
	origin: Vector3,
	launchVelocity: Vector3,
	travelTime: number,
	rootPart: BasePart,
	rootHeight: number,
	volumeScale: number,
	params: RaycastParams
): boolean
	local previous = origin
	for segment = 1, ARC_SEGMENTS do
		local time = travelTime * segment / ARC_SEGMENTS
		local position = MathUtils.GetArcPosition(origin, launchVelocity, Workspace.Gravity, time)
		if not RaycastUtils.IsPathClear(previous, position - previous, rootPart, rootHeight, volumeScale, params) then
			return false
		end
		previous = position
	end
	return true
end

-- A node is an Attachment with the TreeHopNode tag on a part in Workspace.
function RaycastUtils.IsValidNode(node: Attachment): boolean
	local part = node.Parent
	return part ~= nil
		and part:IsA("BasePart")
		and node:IsDescendantOf(Workspace)
		and CollectionService:HasTag(node, TagNames.TreeHopNode)
end

-- Plans a complete hop to a node, or explains why it is impossible.
-- distanceTolerance and volumeScale let the server be slightly forgiving,
-- because its view of the character is a moment behind.
function RaycastUtils.PlanTreeHop(
	rootPart: BasePart,
	rootHeight: number,
	node: Attachment,
	distanceTolerance: number,
	volumeScale: number,
	params: RaycastParams
): TreeHopResult
	local config = MovementConfig.TreeHop
	local gravity = Workspace.Gravity

	local function reject(reason: Reason): TreeHopResult
		return { Plan = nil, Reason = reason }
	end

	if not RaycastUtils.IsValidNode(node) then
		return reject("InvalidNode")
	end

	local origin = rootPart.Position
	local landing = node.WorldPosition + UP * rootHeight
	local displacement = landing - origin
	local distance = displacement.Magnitude
	if
		distance > config.MaximumDetectionDistance + distanceTolerance
		or distance < math.max(1, config.MinimumDetectionDistance - distanceTolerance)
		or math.abs(displacement.Y) > config.MaximumVerticalDifference + distanceTolerance
	then
		return reject("OutOfRange")
	end

	-- There must be something flat to stand on directly below the feet.
	local support = Workspace:Raycast(landing, -UP * (rootHeight + 1.5), params)
	if support == nil or support.Normal.Y < MovementConfig.General.MinimumGroundNormalY then
		return reject("InvalidNode")
	end

	-- Try the fastest arc first and use higher, slower arcs only when needed.
	local reason: Reason = "Unreachable"
	local steps = math.ceil((config.MaximumTravelTime - config.MinimumTravelTime) / TRAVEL_TIME_STEP)
	for step = 0, steps do
		local travelTime = math.min(config.MinimumTravelTime + step * TRAVEL_TIME_STEP, config.MaximumTravelTime)
		local launchVelocity = MathUtils.GetLaunchVelocity(displacement, gravity, travelTime)
		local clearance = gravity * travelTime * travelTime / 8
		local landingSpeedY = launchVelocity.Y - gravity * travelTime
		if
			clearance >= config.MinimumArcClearance
			and launchVelocity.Magnitude <= config.MaximumLaunchSpeed
			and landingSpeedY < 0
		then
			if RaycastUtils.IsArcClear(origin, launchVelocity, travelTime, rootPart, rootHeight, volumeScale, params) then
				return {
					Plan = {
						Node = node,
						LandingPosition = landing,
						LaunchVelocity = launchVelocity,
						TravelTime = travelTime,
					},
					Reason = "Accepted",
				}
			end
			reason = "Obstructed"
		end
	end
	return reject(reason)
end

return table.freeze(RaycastUtils)
]==] },
{ Number = 16, Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Utilities/CooldownUtils", Source = [==[
--!strict
-- CooldownUtils: tracks when named actions become available again.

export type CooldownKey = string | Instance

export type CooldownTracker = {
	Start: (key: CooldownKey, duration: number, now: number) -> (),
	GetRemaining: (key: CooldownKey, now: number) -> number,
	IsReady: (key: CooldownKey, now: number) -> boolean,
	TryConsume: (key: CooldownKey, duration: number, now: number, tolerance: number) -> boolean,
	Clear: (key: CooldownKey) -> (),
	ClearAll: () -> (),
}

local MAXIMUM_ENTRIES = 32

local CooldownUtils = {}

function CooldownUtils.CreateTracker(): CooldownTracker
	local readyTimes: { [CooldownKey]: number } = {}

	-- Finished entries are dropped so the table can never grow without limit.
	local function removeFinished(now: number)
		local count = 0
		for _ in readyTimes do
			count += 1
		end
		if count < MAXIMUM_ENTRIES then
			return
		end
		for key, readyTime in table.clone(readyTimes) do
			if readyTime <= now then
				readyTimes[key] = nil
			end
		end
	end

	local function getRemaining(key: CooldownKey, now: number): number
		local readyTime = readyTimes[key]
		if readyTime == nil then
			return 0
		end
		return math.max(0, readyTime - now)
	end

	local tracker: CooldownTracker = {
		Start = function(key: CooldownKey, duration: number, now: number)
			removeFinished(now)
			readyTimes[key] = now + duration
		end,

		GetRemaining = getRemaining,

		IsReady = function(key: CooldownKey, now: number): boolean
			return getRemaining(key, now) <= 0
		end,

		-- A slightly early request is accepted, but the next cooldown is counted
		-- from the original ready time. The average rate can never be beaten.
		TryConsume = function(key: CooldownKey, duration: number, now: number, tolerance: number): boolean
			local remaining = getRemaining(key, now)
			if remaining > tolerance then
				return false
			end
			removeFinished(now)
			readyTimes[key] = now + remaining + duration
			return true
		end,

		Clear = function(key: CooldownKey)
			readyTimes[key] = nil
		end,

		ClearAll = function()
			table.clear(readyTimes)
		end,
	}
	return tracker
end

return table.freeze(CooldownUtils)
]==] },
{ Number = 17, Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Utilities/CharacterUtils", Source = [==[
--!strict
-- CharacterUtils: measurements and checks for R15 characters.

local CharacterUtils = {}

export type CharacterParts = {
	Humanoid: Humanoid,
	RootPart: BasePart,
}

-- Humanoid states in which dashes, wall-runs and tree-hops make no sense.
local INCOMPATIBLE_STATES: { [Enum.HumanoidStateType]: boolean } = {
	[Enum.HumanoidStateType.Swimming] = true,
	[Enum.HumanoidStateType.Seated] = true,
	[Enum.HumanoidStateType.Climbing] = true,
	[Enum.HumanoidStateType.Ragdoll] = true,
	[Enum.HumanoidStateType.FallingDown] = true,
	[Enum.HumanoidStateType.Physics] = true,
	[Enum.HumanoidStateType.PlatformStanding] = true,
	[Enum.HumanoidStateType.Dead] = true,
}

local GROUND_STATES: { [Enum.HumanoidStateType]: boolean } = {
	[Enum.HumanoidStateType.Running] = true,
	[Enum.HumanoidStateType.RunningNoPhysics] = true,
	[Enum.HumanoidStateType.Landed] = true,
	[Enum.HumanoidStateType.GettingUp] = true,
}

-- Waits for the Humanoid and HumanoidRootPart, but never forever.
function CharacterUtils.WaitForParts(character: Model, timeout: number): CharacterParts?
	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", timeout)
	local rootPart = character:WaitForChild("HumanoidRootPart", timeout)
	if humanoid == nil or rootPart == nil then
		return nil
	end
	if not humanoid:IsA("Humanoid") or not rootPart:IsA("BasePart") then
		return nil
	end
	return { Humanoid = humanoid, RootPart = rootPart }
end

function CharacterUtils.IsAlive(humanoid: Humanoid): boolean
	return humanoid.Health > 0 and humanoid:GetState() ~= Enum.HumanoidStateType.Dead
end

function CharacterUtils.IsIncompatibleState(state: Enum.HumanoidStateType): boolean
	return INCOMPATIBLE_STATES[state] == true
end

function CharacterUtils.IsGroundState(state: Enum.HumanoidStateType): boolean
	return GROUND_STATES[state] == true
end

-- Distance from the soles of the feet to the center of the root part.
-- It is measured from the avatar, so tall and short avatars both land properly.
function CharacterUtils.GetRootHeight(humanoid: Humanoid, rootPart: BasePart): number
	return humanoid.HipHeight + rootPart.Size.Y / 2
end

-- Accepts "", "123" or "rbxassetid://123". Returns nil when no asset is set,
-- so that empty settings never produce loading warnings.
function CharacterUtils.ParseAssetId(value: string): string?
	local digits = string.match(value, "%d+")
	if digits == nil or tonumber(digits) == 0 then
		return nil
	end
	return "rbxassetid://" .. digits
end

return table.freeze(CharacterUtils)
]==] },
{ Number = 18, Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Utilities/TargetUtils", Source = [==[
--!strict
-- TargetUtils: understands both kinds of lock-on target.
--   1. NPC models with a Humanoid and a HumanoidRootPart.
--   2. Static models with a LockOnAim attachment and health attributes.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Shared = script.Parent.Parent
local AttributeNames = require(Shared.Constants.AttributeNames)
local CameraTypes = require(Shared.Types.CameraTypes)
local TagNames = require(Shared.Constants.TagNames)

type TargetInfo = CameraTypes.TargetInfo

local TargetUtils = {}

TargetUtils.AimAttachmentName = "LockOnAim"

local function readNumber(instance: Instance, attributeName: string): number?
	local value: unknown = instance:GetAttribute(attributeName)
	if type(value) == "number" then
		return value
	end
	return nil
end

-- Describes a tagged model, or returns nil when it cannot be a target.
function TargetUtils.Resolve(instance: Instance): TargetInfo?
	if not instance:IsA("Model") then
		return nil
	end
	local aimInstance = instance:FindFirstChild(TargetUtils.AimAttachmentName, true)
	local aim: Attachment? = nil
	if aimInstance ~= nil and aimInstance:IsA("Attachment") then
		aim = aimInstance
	end

	local humanoid = instance:FindFirstChildOfClass("Humanoid")
	if humanoid ~= nil then
		local rootPart = instance:FindFirstChild("HumanoidRootPart")
		if rootPart == nil or not rootPart:IsA("BasePart") then
			return nil
		end
		return { Model = instance, Kind = "Humanoid", RootPart = rootPart, Humanoid = humanoid, Aim = aim }
	end

	local rootPart = instance.PrimaryPart
	if rootPart == nil or aim == nil or readNumber(instance, AttributeNames.Target.Health) == nil then
		return nil
	end
	return { Model = instance, Kind = "Static", RootPart = rootPart, Humanoid = nil, Aim = aim }
end

function TargetUtils.GetHealth(info: TargetInfo): (number, number)
	if info.Humanoid ~= nil then
		return info.Humanoid.Health, info.Humanoid.MaxHealth
	end
	local health = readNumber(info.Model, AttributeNames.Target.Health) or 0
	local maxHealth = readNumber(info.Model, AttributeNames.Target.MaxHealth) or math.max(health, 1)
	return health, maxHealth
end

function TargetUtils.IsAlive(info: TargetInfo): boolean
	local health = TargetUtils.GetHealth(info)
	return health > 0
end

function TargetUtils.IsPresent(info: TargetInfo): boolean
	return info.Model:IsDescendantOf(Workspace) and info.RootPart:IsDescendantOf(info.Model)
end

function TargetUtils.GetAimPosition(info: TargetInfo): Vector3
	if info.Aim ~= nil and info.Aim:IsDescendantOf(info.Model) then
		return info.Aim.WorldPosition
	end
	return info.RootPart.Position
end

function TargetUtils.GetDisplayName(info: TargetInfo): string
	local value: unknown = info.Model:GetAttribute(AttributeNames.Target.DisplayName)
	if type(value) == "string" and value ~= "" then
		return value
	end
	if info.Humanoid ~= nil and info.Humanoid.DisplayName ~= "" then
		return info.Humanoid.DisplayName
	end
	return info.Model.Name
end

-- Rules that do not depend on distance or visibility.
function TargetUtils.IsEligible(info: TargetInfo, localCharacter: Model?, allowPlayerTargets: boolean): boolean
	if info.Model == localCharacter then
		return false
	end
	if CollectionService:HasTag(info.Model, TagNames.FriendlyNPC) then
		return false
	end
	local isPlayer = Players:GetPlayerFromCharacter(info.Model) ~= nil
	if isPlayer then
		if not allowPlayerTargets then
			return false
		end
	elseif not CollectionService:HasTag(info.Model, TagNames.LockOnTarget) then
		return false
	end
	return TargetUtils.IsPresent(info) and TargetUtils.IsAlive(info)
end

return table.freeze(TargetUtils)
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
	local StarterPlayer = game:GetService("StarterPlayer")
	local properties = {
		{ StarterPlayer, "CharacterUseJumpPower", true },
		{ StarterPlayer, "CharacterJumpPower", 50 },
		{ StarterPlayer, "CharacterWalkSpeed", 16 },
		{ StarterPlayer, "EnableMouseLockOption", false },
		{ StarterPlayer, "CameraMinZoomDistance", 5 },
		{ StarterPlayer, "CameraMaxZoomDistance", 24 },
		{ game:GetService("StarterGui"):FindFirstChild("HuntersHUD"), "ResetOnSpawn", false },
	}
	for _, property in properties do
		local instance, name, value = property[1], property[2], property[3]
		local before = instance[name]
		if before ~= value then
			instance[name] = value
			print(string.format("[Hunter's Horizon] %s.%s: %s -> %s", instance.Name, name, tostring(before), tostring(value)))
		end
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
