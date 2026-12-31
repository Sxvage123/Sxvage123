--!strict
-- TagNames: every CollectionService tag, defined once.

local TagNames = {
	-- BasePart whose near-vertical faces can be wall-run.
	WallRunnable = "WallRunnable",
	-- Attachment placed exactly where the avatar's feet should land.
	TreeHopNode = "TreeHopNode",
	-- Model that can be locked on to.
	LockOnTarget = "LockOnTarget",
	-- Model that must never be locked on to.
	FriendlyNPC = "FriendlyNPC",
}

return table.freeze(TagNames)
