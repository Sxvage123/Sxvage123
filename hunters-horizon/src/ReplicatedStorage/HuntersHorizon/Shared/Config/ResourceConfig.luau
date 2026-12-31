--!strict
-- ResourceConfig: health and stamina settings.
-- Action costs (dash, double jump, ...) live next to their action in
-- MovementConfig, so every cost exists in exactly one place.

local ResourceConfig = {
	Health = table.freeze({
		DefaultMaxHealth = 100,
		-- The health bar pulses below this fraction of maximum health.
		CriticalFraction = 0.25,
	}),

	Stamina = table.freeze({
		MaxStamina = 100,
		StartingStamina = 100,
		SprintDrainPerSecond = 8,
		RegenerationPerSecond = 18,
		RegenerationDelay = 1.25,
		ExhaustionRecoveryThreshold = 20,
		-- Percent of maximum stamina at which the bar turns amber.
		LowStaminaThreshold = 25,
	}),

	ResourceSimulationRate = 20,
	ResourceReplicationRate = 10,
}

return table.freeze(ResourceConfig)
