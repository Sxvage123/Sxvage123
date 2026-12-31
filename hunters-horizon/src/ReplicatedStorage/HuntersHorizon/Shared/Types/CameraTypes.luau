--!strict
-- CameraTypes: shapes used by the lock-on and camera systems.

export type TargetKind = "Humanoid" | "Static"

export type TargetInfo = {
	Model: Model,
	Kind: TargetKind,
	RootPart: BasePart,
	Humanoid: Humanoid?,
	Aim: Attachment?,
}

export type TargetCandidate = {
	Info: TargetInfo,
	Score: number,
	ScreenX: number,
}

export type TargetReleaseReason =
	"Manual"
	| "TargetDied"
	| "TargetRemoved"
	| "OutOfRange"
	| "Occluded"
	| "CharacterDied"
	| "CharacterRemoved"
	| "NotEligible"

return table.freeze({})
