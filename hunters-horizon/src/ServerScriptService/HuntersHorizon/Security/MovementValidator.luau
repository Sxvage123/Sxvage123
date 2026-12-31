--!strict
-- MovementValidator: checks everything a client claims about its movement.
-- It never changes gameplay state. MovementService acts on the results.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local ActionNames = require(Shared.Constants.ActionNames)
local MathUtils = require(Shared.Utilities.MathUtils)
local MovementConfig = require(Shared.Config.MovementConfig)
local MovementTypes = require(Shared.Types.MovementTypes)
local RaycastUtils = require(Shared.Utilities.RaycastUtils)

type GroundProbe = MovementTypes.GroundProbe
type MovementRequest = MovementTypes.MovementRequest
type Reason = MovementTypes.Reason
type TreeHopResult = MovementTypes.TreeHopResult
type WallContact = MovementTypes.WallContact
type WallSide = MovementTypes.WallSide

export type MovementAllowance = {
	HorizontalSpeed: number,
	UpwardSpeed: number,
}

export type Displacement = {
	HorizontalExcess: number,
	UpwardExcess: number,
}

local MAXIMUM_REQUEST_ID = 2 ^ 31
local MAXIMUM_DIRECTION_MAGNITUDE = 2

local MovementValidator = {}

local function isPositiveInteger(value: unknown): boolean
	return type(value) == "number"
		and MathUtils.IsFiniteNumber(value)
		and value >= 1
		and value <= MAXIMUM_REQUEST_ID
		and value % 1 == 0
end

-- Converts untrusted remote data into a typed request, or nil when malformed.
function MovementValidator.ParseRequest(payload: unknown): MovementRequest?
	if type(payload) ~= "table" then
		return nil
	end
	local fields = payload :: { [string]: unknown }

	local actionText = fields.Action
	local requestId = fields.RequestId
	local generation = fields.CharacterGeneration
	if type(actionText) ~= "string" or type(requestId) ~= "number" or type(generation) ~= "number" then
		return nil
	end
	local action: MovementTypes.ActionName? = ActionNames.Parse(actionText)
	if action == nil or not isPositiveInteger(requestId) or not isPositiveInteger(generation) then
		return nil
	end

	local request: MovementRequest = {
		Action = action,
		RequestId = requestId,
		CharacterGeneration = generation,
	}

	if action == "GroundDash" or action == "AirDash" then
		local direction = fields.Direction
		if typeof(direction) ~= "Vector3" then
			return nil
		end
		request.Direction = direction
	elseif action == "TreeHop" then
		local node = fields.TargetNode
		if typeof(node) ~= "Instance" or not node:IsA("Attachment") then
			return nil
		end
		request.TargetNode = node
	elseif action == "WallRunStart" then
		local side = fields.WallSide
		if side == "Left" then
			request.WallSide = "Left"
		elseif side == "Right" then
			request.WallSide = "Right"
		else
			return nil
		end
	end
	return request
end

-- Returns a safe horizontal unit direction, or nil when it is unusable.
function MovementValidator.NormalizeDirection(direction: Vector3?): Vector3?
	if direction == nil or not MathUtils.IsFiniteVector3(direction) then
		return nil
	end
	local flat = MathUtils.Flatten(direction)
	if flat.Magnitude < 0.1 or flat.Magnitude > MAXIMUM_DIRECTION_MAGNITUDE then
		return nil
	end
	return flat.Unit
end

-- Ground check that forgives the delay between the client and the server: a
-- falling character may already have landed on the player's own screen.
function MovementValidator.IsNearGround(rootPart: BasePart, rootHeight: number, params: RaycastParams): boolean
	local fallSpeed = math.max(0, -rootPart.AssemblyLinearVelocity.Y)
	local allowance = MovementConfig.General.GroundTolerance + 1 + fallSpeed * MovementConfig.Network.LatencyAllowance
	return RaycastUtils.ProbeGround(rootPart, rootHeight, allowance, params).Distance <= allowance
end

-- Finds the wall on the server's own copy of the world. The search reaches
-- further than the client's because the character may already have moved on.
function MovementValidator.FindWall(rootPart: BasePart, side: WallSide?, params: RaycastParams): WallContact?
	local reach = MovementConfig.WallRun.DetectionDistance + MovementConfig.Network.DistanceTolerance / 2
	local lookDirection = MathUtils.FlatUnit(rootPart.CFrame.LookVector, -Vector3.zAxis)
	local travelDirection = MathUtils.FlatUnit(rootPart.AssemblyLinearVelocity, lookDirection)
	return RaycastUtils.FindWall(rootPart, travelDirection, reach, side, params)
		or RaycastUtils.FindWall(rootPart, lookDirection, reach, nil, params)
end

function MovementValidator.PlanTreeHop(
	rootPart: BasePart,
	rootHeight: number,
	node: Attachment,
	params: RaycastParams
): TreeHopResult
	return RaycastUtils.PlanTreeHop(
		rootPart,
		rootHeight,
		node,
		MovementConfig.Network.DistanceTolerance,
		0.75,
		params
	)
end

-- Compares real movement with the approved speed. Positive results are studs
-- that cannot be explained, negative results are unused allowance.
function MovementValidator.MeasureDisplacement(
	displacement: Vector3,
	deltaTime: number,
	allowance: MovementAllowance
): Displacement
	return {
		HorizontalExcess = MathUtils.Flatten(displacement).Magnitude - allowance.HorizontalSpeed * deltaTime,
		UpwardExcess = displacement.Y - allowance.UpwardSpeed * deltaTime,
	}
end

return table.freeze(MovementValidator)
