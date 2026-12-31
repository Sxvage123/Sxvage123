--!strict
-- Sprint: decides when the player is sprinting and smooths the speed change.
-- It never writes WalkSpeed itself. MovementController combines this speed
-- with every other modifier.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local MathUtils = require(Shared.Utilities.MathUtils)
local MovementConfig = require(Shared.Config.MovementConfig)

export type SprintChange = "Started" | "Stopped" | "None"

local Sprint = {}

local config = MovementConfig.General

local isHeld = false
local isToggled = false
local isActive = false
local stoppedMovingTime = 0
local blockedUntil = 0
local baseSpeed = config.WalkSpeed

-- Keyboard: sprint while the key is down.
function Sprint.SetHeld(held: boolean)
	isHeld = held
end

-- Gamepad and touch: press once to start, press again to stop.
function Sprint.Toggle()
	isToggled = not isToggled
end

-- Returns whether sprinting started or stopped during this update, so that
-- exactly one network message is sent per change.
function Sprint.Update(deltaTime: number, isMoving: boolean, isAllowed: boolean): SprintChange
	stoppedMovingTime = if isMoving then 0 else stoppedMovingTime + deltaTime
	local isStationary = stoppedMovingTime > config.SprintStopGraceTime
	if isStationary or not isAllowed then
		-- A toggled sprint ends here, a held key simply continues later.
		if isActive then
			isToggled = false
		end
	end

	local canContinue = isAllowed and not isStationary and (isHeld or isToggled)
	local change: SprintChange = "None"
	if isActive and not canContinue then
		isActive = false
		change = "Stopped" :: SprintChange
	elseif not isActive and canContinue and isMoving and os.clock() >= blockedUntil then
		isActive = true
		change = "Started" :: SprintChange
	end

	local goal = if isActive then config.SprintSpeed else config.WalkSpeed
	local difference = config.SprintSpeed - config.WalkSpeed
	local duration = if isActive then config.SprintAccelerationTime else config.SprintDecelerationTime
	baseSpeed = MathUtils.MoveTowards(baseSpeed, goal, difference / duration * deltaTime)
	return change
end

-- Ends the sprint because the server refused it. Waits before trying again.
function Sprint.Cancel(retryDelay: number)
	isActive = false
	isToggled = false
	blockedUntil = os.clock() + retryDelay
end

function Sprint.IsActive(): boolean
	return isActive
end

-- Smoothed walking or sprinting speed, before any modifiers.
function Sprint.GetBaseSpeed(): number
	return baseSpeed
end

function Sprint.Reset()
	isToggled = false
	isActive = false
	stoppedMovingTime = 0
	blockedUntil = 0
	baseSpeed = config.WalkSpeed
end

return table.freeze(Sprint)
