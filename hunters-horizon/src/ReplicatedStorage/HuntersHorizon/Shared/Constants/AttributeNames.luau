--!strict
-- AttributeNames: every replicated attribute name, defined once.
-- Player and Character attributes are written by the server only.

local AttributeNames = {
	Player = table.freeze({
		Stamina = "Stamina",
		MaxStamina = "MaxStamina",
		IsExhausted = "IsExhausted",
		ResourceRevision = "ResourceRevision",
	}),

	Character = table.freeze({
		MovementState = "MovementState",
		IsSprinting = "IsSprinting",
		IsDashing = "IsDashing",
		IsWallRunning = "IsWallRunning",
		IsTreeHopping = "IsTreeHopping",
		IsStunned = "IsStunned",
		IsBlocking = "IsBlocking",
		IsAttacking = "IsAttacking",
		IsMovementLocked = "IsMovementLocked",
		CharacterGeneration = "CharacterGeneration",
		-- Combined result of every server speed modifier. The client needs it so
		-- that future slows and buffs stay server-authoritative.
		SpeedMultiplier = "SpeedMultiplier",
	}),

	Target = table.freeze({
		DisplayName = "TargetDisplayName",
		Health = "TargetHealth",
		MaxHealth = "TargetMaxHealth",
	}),
}

return table.freeze(AttributeNames)
