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
