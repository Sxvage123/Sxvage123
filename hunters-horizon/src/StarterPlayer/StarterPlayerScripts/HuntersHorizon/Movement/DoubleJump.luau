--!strict
-- DoubleJump: one extra jump per airborne cycle.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local MovementConfig = require(Shared.Config.MovementConfig)
local MovementTypes = require(Shared.Types.MovementTypes)
local RaycastUtils = require(Shared.Utilities.RaycastUtils)
local SharedTypes = require(Shared.Types.SharedTypes)

type CharacterContext = SharedTypes.CharacterContext
type Reason = MovementTypes.Reason

local DoubleJump = {}

local config = MovementConfig.DoubleJump

type Binding = { Context: CharacterContext, Params: RaycastParams }

local binding: Binding? = nil
local jumpsUsed = 0
local readyAt = 0
local startedAt = 0

function DoubleJump.BindCharacter(context: CharacterContext, params: RaycastParams)
	binding = { Context = context, Params = params }
	DoubleJump.ResetAllowance()
	readyAt = 0
end

function DoubleJump.UnbindCharacter()
	binding = nil
end

-- Called after a confirmed landing.
function DoubleJump.ResetAllowance()
	jumpsUsed = 0
end

function DoubleJump.GetRemaining(): number
	return math.max(0, config.MaximumExtraJumps - jumpsUsed)
end

-- Returns nil when a double jump is possible, otherwise the reason.
function DoubleJump.GetBlocker(airTime: number): Reason?
	if not config.Enabled then
		return "Disabled"
	elseif airTime < config.MinimumAirTime then
		return "NotAirborne"
	elseif jumpsUsed >= config.MaximumExtraJumps then
		return "AirActionUsed"
	elseif os.clock() < readyAt then
		return "Cooldown"
	end
	return nil
end

function DoubleJump.Perform()
	local bound = binding
	if bound == nil then
		return
	end
	local rootPart = bound.Context.RootPart
	-- Below a low ceiling only as much speed is used as fits under it.
	local fullHeight = config.VerticalVelocity ^ 2 / (2 * Workspace.Gravity)
	local clearance = RaycastUtils.GetCeilingClearance(rootPart, fullHeight, bound.Params)
	local fittingVelocity = math.sqrt(2 * Workspace.Gravity * clearance)
	local vertical = math.clamp(fittingVelocity, config.MinimumVerticalVelocity, config.VerticalVelocity)

	local velocity = rootPart.AssemblyLinearVelocity
	rootPart.AssemblyLinearVelocity = Vector3.new(velocity.X, vertical, velocity.Z)
	jumpsUsed += 1
	startedAt = os.clock()
	readyAt = startedAt + config.InputCooldown
end

-- The server refused the jump: stop rising, without moving the character.
function DoubleJump.Rollback(reason: Reason)
	local bound = binding
	if bound ~= nil and os.clock() - startedAt < 0.6 then
		local rootPart = bound.Context.RootPart
		local velocity = rootPart.AssemblyLinearVelocity
		if velocity.Y > 0 then
			rootPart.AssemblyLinearVelocity = Vector3.new(velocity.X, 0, velocity.Z)
		end
	end
	-- The jump did not happen, so it becomes available again, unless the
	-- server says that it was already used.
	if reason ~= "AirActionUsed" then
		jumpsUsed = math.max(0, jumpsUsed - 1)
	end
end

return table.freeze(DoubleJump)
