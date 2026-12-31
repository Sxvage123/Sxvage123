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
