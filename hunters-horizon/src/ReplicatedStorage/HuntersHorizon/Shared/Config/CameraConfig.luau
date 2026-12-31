--!strict
-- CameraConfig: camera, field of view and lock-on settings.

local CameraConfig = {
	DefaultFOV = 70,
	SprintFOV = 79,
	DashFOV = 86,
	LockOnFOV = 74,
	FOVResponse = 10,
	DashFOVRecoveryTime = 0.25,
	WallRunRollDegrees = 7,
	CameraRollResponse = 12,

	LockOnDistance = 12,
	LockOnHeight = 3,
	LockOnShoulderOffset = 2,
	LockOnResponse = 12,
	-- The lock-on camera never tilts further up or down than these angles.
	LockOnMaximumPitchUp = 40,
	LockOnMaximumPitchDown = 45,
	-- Time used to glide back to the normal camera after unlocking.
	UnlockBlendTime = 0.3,
	-- Free space kept between the camera and solid scenery.
	CollisionRadius = 0.6,

	MinimumZoom = 5,
	MaximumZoom = 24,

	MaximumTargetDistance = 85,
	TargetReleaseDistance = 105,
	-- Largest angle between the camera direction and a new target.
	TargetAcquisitionConeDegrees = 65,
	OcclusionGracePeriod = 0.75,
	TargetSwitchCooldown = 0.2,
	TargetScanRate = 10,

	-- Whale Island is a safe PvE zone: keep this false.
	AllowPlayerTargets = false,

	ScreenCenterWeight = 0.55,
	DistanceWeight = 0.3,
	FacingWeight = 0.15,

	-- While locked on, keep the mouse in the center of the screen.
	LockMouseWhileLockedOn = true,
}

return table.freeze(CameraConfig)
