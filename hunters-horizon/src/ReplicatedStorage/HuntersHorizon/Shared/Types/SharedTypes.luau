--!strict
-- SharedTypes: type definitions used by both the server and the client.
-- This module contains no gameplay logic.

export type Connection = {
	Disconnect: () -> (),
	IsConnected: () -> boolean,
}

export type Signal<T...> = {
	Connect: (callback: (T...) -> ()) -> Connection,
	Fire: (T...) -> (),
	DisconnectAll: () -> (),
}

export type CleanupBag = {
	AddTask: (cleanupTask: () -> ()) -> (),
	AddConnection: (connection: RBXScriptConnection) -> (),
	AddSignalConnection: (connection: Connection) -> (),
	AddInstance: (instance: Instance) -> (),
	Clean: () -> (),
}

-- Everything a client controller needs to know about the current character.
export type CharacterContext = {
	Character: Model,
	Humanoid: Humanoid,
	RootPart: BasePart,
	Generation: number,
	Cleanup: CleanupBag,
}

-- Everything a server service needs to know about a player's character.
export type CharacterRecord = {
	Player: Player,
	Character: Model,
	Humanoid: Humanoid,
	RootPart: BasePart,
	Generation: number,
	IsAlive: boolean,
	Cleanup: CleanupBag,
}

export type ResourceSnapshot = {
	Stamina: number,
	MaxStamina: number,
	IsExhausted: boolean,
	Revision: number,
}

export type InputActionName =
	"Jump"
	| "Sprint"
	| "Dash"
	| "TreeHop"
	| "LockOn"
	| "PreviousTarget"
	| "NextTarget"

export type InputDevice = "Keyboard" | "Gamepad" | "Touch"

return table.freeze({})
