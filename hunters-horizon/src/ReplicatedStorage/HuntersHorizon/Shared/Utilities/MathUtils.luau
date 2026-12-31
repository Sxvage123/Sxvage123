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
