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
