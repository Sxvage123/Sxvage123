--!strict
-- How noisy a moment is. Pure math, used by the server and by the simulations in the tests.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Economy = require(ReplicatedStorage.Shared.Logic.Economy)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local Noise = {}

local LOUDER: { [Economy.Mode]: Economy.Mode } = { Sneak = "Walk", Walk = "Sprint" }

-- The mode that counts: what the player says, unless they are clearly moving faster than that.
-- nil means standing still, which is silent in any mode.
function Noise.trueMode(claimed: Economy.Mode, speed: number, heavy: boolean): Economy.Mode?
	if not (speed >= GameConfig.Movement.MovingThreshold) then
		return nil
	end
	local mode = claimed
	while LOUDER[mode] and speed > Economy.speedFor(mode, heavy) * GameConfig.Noise.SpeedTolerance do
		mode = LOUDER[mode]
	end
	return mode
end

-- Six people walking should not be six times as risky as one, or full servers would never sleep.
function Noise.together(total: number, players: number): number
	return total / (1 + GameConfig.Noise.GroupEase * math.max(0, players - 1))
end

-- The meter after some time has passed. `rate` is noise per second, `bangs` is added at once, and
-- `inside` is how many players are in the house.
function Noise.advance(level: number, rate: number, bangs: number, inside: number, seconds: number): number
	local rules = GameConfig.Noise
	local quiet = inside > 0 and rate < rules.QuietBelow
	local decay = if quiet then rules.CalmDecayPerSecond else rules.DecayPerSecond
	local after = level + bangs + (rate - decay) * seconds
	return math.clamp(after, 0, GameConfig.Noise.Max)
end

return Noise
