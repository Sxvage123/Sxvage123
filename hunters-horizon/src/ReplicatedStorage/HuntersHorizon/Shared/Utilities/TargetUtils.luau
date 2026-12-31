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
