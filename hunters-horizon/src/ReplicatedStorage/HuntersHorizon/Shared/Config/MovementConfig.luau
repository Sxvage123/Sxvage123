--!strict
-- MovementConfig: every number that controls movement.
-- Distances are in studs, speeds in studs per second, times in seconds.
-- Change values here only. No other script stores a copy of them.

export type RateLimit = { SustainedRate: number, BurstCapacity: number }

local MovementConfig = {
	General = table.freeze({
		WalkSpeed = 16,
		SprintSpeed = 28,
		JumpPower = 50,
		SprintAccelerationTime = 0.18,
		SprintDecelerationTime = 0.12,
		CoyoteTime = 0.12,
		JumpBufferTime = 0.15,
		GroundConfirmationTime = 0.08,
		-- How far below the feet still counts as standing on the ground.
		GroundTolerance = 0.6,
		-- Surfaces flatter than this count as walkable ground (1 = flat, 0 = wall).
		MinimumGroundNormalY = 0.6,
		-- A direction change shorter than this does not end a sprint.
		SprintStopGraceTime = 0.15,
		-- How quickly the character turns to face a lock-on target or wall.
		FacingResponsiveness = 45,
	}),

	DoubleJump = table.freeze({
		Enabled = true,
		MaximumExtraJumps = 1,
		VerticalVelocity = 56,
		MinimumAirTime = 0.12,
		StaminaCost = 12,
		InputCooldown = 0.15,
		-- Under a low ceiling the jump is weakened, but never below this speed.
		MinimumVerticalVelocity = 18,
	}),

	Dash = table.freeze({
		Enabled = true,
		GroundDashSpeed = 78,
		AirDashSpeed = 86,
		DashDuration = 0.18,
		DashCooldown = 0.85,
		StaminaCost = 22,
		MaximumAirDashes = 1,
		DashEndMomentumMultiplier = 0.35,
		CollisionPadding = 1.5,
		-- Kept for future combat code. Dashes never grant invulnerability.
		InvulnerabilityEnabled = false,
		-- A dash that could travel less than this is not started at all.
		MinimumDashDistance = 1,
	}),

	WallRun = table.freeze({
		Enabled = true,
		WallRunSpeed = 30,
		MaximumDuration = 1.8,
		DetectionDistance = 3.5,
		MinimumForwardSpeed = 12,
		StaminaDrainPerSecond = 14,
		EntryCost = 5,
		WallJumpVerticalVelocity = 52,
		WallJumpOutwardVelocity = 36,
		SameWallCooldown = 0.65,
		MaximumWallNormalY = 0.25,
		GravityMultiplier = 0.18,
		ReleaseGracePeriod = 0.15,
		MinimumAirTime = 0.1,
		-- Distance kept between the character's center and the wall surface.
		WallSeparation = 1.9,
		-- Vertical speed is limited so a wall-run stays level and readable.
		MaximumClimbSpeed = 12,
		MaximumFallSpeed = 6,
		-- How much forward speed a wall jump keeps.
		WallJumpMomentumMultiplier = 0.85,
		-- Time during which the push away from the wall cannot be steered back.
		WallJumpControlTime = 0.16,
	}),

	TreeHop = table.freeze({
		Enabled = true,
		MaximumDetectionDistance = 38,
		MinimumDetectionDistance = 4,
		MaximumVerticalDifference = 25,
		-- Largest angle between the camera direction and the branch.
		TargetConeDegrees = 55,
		StaminaCost = 15,
		Cooldown = 0.45,
		MinimumTravelTime = 0.25,
		MaximumTravelTime = 0.65,
		MaximumChainCount = 4,
		ChainResetTime = 1.5,
		-- The middle of the arc must pass at least this far above the straight
		-- line between the start and the landing point.
		MinimumArcClearance = 4,
		MaximumLaunchSpeed = 90,
		ScreenCenterWeight = 0.5,
		DistanceWeight = 0.3,
		FacingWeight = 0.2,
		ScanRate = 10,
		-- How many of the best-scoring branches get a full path check per scan.
		PathChecksPerScan = 3,
		-- Speed kept after landing.
		LandingMomentumMultiplier = 0.3,
		-- Leaving the planned arc by more than this many studs cancels the hop.
		MaximumDeviation = 7,
	}),

	Network = table.freeze({
		SustainedRate = 12,
		BurstCapacity = 20,
		-- Separate, stricter limits per action.
		ActionLimits = {
			SprintStart = { SustainedRate = 5, BurstCapacity = 8 },
			DoubleJump = { SustainedRate = 4, BurstCapacity = 5 },
			GroundDash = { SustainedRate = 3, BurstCapacity = 4 },
			AirDash = { SustainedRate = 3, BurstCapacity = 4 },
			WallRunStart = { SustainedRate = 4, BurstCapacity = 6 },
			WallJump = { SustainedRate = 4, BurstCapacity = 6 },
			TreeHop = { SustainedRate = 4, BurstCapacity = 6 },
		} :: { [string]: RateLimit },
		-- The client stops waiting for an answer after this long.
		ResponseTimeout = 1.5,
		-- The server sees characters slightly in the past, so a physical check
		-- that fails is repeated a few times before the request is rejected.
		ValidationRetryCount = 3,
		ValidationRetryInterval = 0.07,
		MaximumQueuedRequests = 16,
		-- Cooldowns may arrive this much early because of network jitter.
		CooldownTolerance = 0.12,
		-- Extra reach allowed when the server repeats a distance check.
		DistanceTolerance = 6,
		-- Seconds of movement the server's view may lag behind the client.
		LatencyAllowance = 0.25,
	}),

	Server = table.freeze({
		GroundProbeRate = 30,
		TraversalCheckRate = 10,
		ObservationRate = 10,
		-- Normal walking and sprinting may exceed the expected speed this much.
		SpeedToleranceMultiplier = 1.25,
		SpeedToleranceStuds = 6,
		-- Unexplained distance that must build up before a correction happens.
		MaximumExcessStuds = 18,
		MaximumUpwardSpeed = 75,
		-- Extra time after an approved action in which its speed stays allowed.
		GrantLinger = 0.6,
		TeleportGracePeriod = 1.5,
		-- A sprint without real movement is ended by the server after this long.
		StationarySprintTimeout = 1,
		StationarySpeed = 2,
	}),

	-- Optional animations. Leave a value as "" to use the default Roblox
	-- animations. To use your own, paste the number or the full
	-- "rbxassetid://..." text of an animation that you uploaded.
	Animations = table.freeze({
		Sprint = "",
		DoubleJump = "",
		DashForward = "",
		DashBackward = "",
		DashLeft = "",
		DashRight = "",
		WallRunLeft = "",
		WallRunRight = "",
		WallJump = "",
		TreeHop = "",
	}),

	-- Optional sounds, same rules as animations.
	Sounds = table.freeze({
		DoubleJump = "",
		Dash = "",
		WallJump = "",
		TreeHop = "",
	}),
}

return table.freeze(MovementConfig)
