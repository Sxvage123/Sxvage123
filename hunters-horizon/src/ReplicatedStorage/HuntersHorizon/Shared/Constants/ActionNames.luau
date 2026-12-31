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
