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
