--!strict
-- CharacterController: finds the player's current R15 character and tells the
-- other controllers when it appears, dies or is replaced.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local AttributeNames = require(Shared.Constants.AttributeNames)
local CharacterUtils = require(Shared.Utilities.CharacterUtils)
local Cleanup = require(Shared.Utilities.Cleanup)
local SharedTypes = require(Shared.Types.SharedTypes)

type CharacterContext = SharedTypes.CharacterContext
type Signal<T...> = SharedTypes.Signal<T...>

local PART_TIMEOUT = 15
local SERVER_TIMEOUT = 10

local CharacterController = {
	CharacterBound = Cleanup.CreateSignal() :: Signal<CharacterContext>,
	CharacterDied = Cleanup.CreateSignal() :: Signal<CharacterContext>,
	CharacterUnbound = Cleanup.CreateSignal() :: Signal<CharacterContext>,
}

local bag = Cleanup.CreateBag()
local current: CharacterContext? = nil
local bindToken = 0
local isStarted = false

local function unbind()
	bindToken += 1
	local context = current
	if context == nil then
		return
	end
	current = nil
	CharacterController.CharacterUnbound.Fire(context)
	context.Cleanup.Clean()
end

-- The server writes the generation number once it knows the character.
-- Returns 0 when the server never answers; abilities then stay disabled.
local function waitForGeneration(character: Model, token: number): number
	local deadline = os.clock() + SERVER_TIMEOUT
	repeat
		local value: unknown = character:GetAttribute(AttributeNames.Character.CharacterGeneration)
		if type(value) == "number" then
			return value
		end
		task.wait(0.05)
	until token ~= bindToken or os.clock() > deadline
	return 0
end

local function bind(character: Model)
	unbind()
	local token = bindToken

	local parts = CharacterUtils.WaitForParts(character, PART_TIMEOUT)
	if parts == nil then
		if token == bindToken then
			warn("[HuntersHorizon] The character has no Humanoid or HumanoidRootPart.")
		end
		return
	end
	local generation = waitForGeneration(character, token)
	-- Another character may have spawned while we were waiting.
	if token ~= bindToken or character.Parent == nil then
		return
	end
	if generation == 0 then
		warn("[HuntersHorizon] The server did not register the character. Check that ServerBootstrap is enabled.")
	end

	local context: CharacterContext = {
		Character = character,
		Humanoid = parts.Humanoid,
		RootPart = parts.RootPart,
		Generation = generation,
		Cleanup = Cleanup.CreateBag(),
	}
	current = context

	local hasDied = false
	local function onDied()
		if not hasDied and current == context then
			hasDied = true
			CharacterController.CharacterDied.Fire(context)
		end
	end
	context.Cleanup.AddConnection(parts.Humanoid.Died:Connect(onDied))
	CharacterController.CharacterBound.Fire(context)
	if parts.Humanoid.Health <= 0 then
		onDied()
	end
end

function CharacterController.Start()
	if isStarted then
		return
	end
	isStarted = true
	local player = Players.LocalPlayer
	bag.AddConnection(player.CharacterAdded:Connect(bind))
	bag.AddConnection(player.CharacterRemoving:Connect(function(character: Model)
		if current ~= nil and current.Character == character then
			unbind()
		end
	end))
	local existing = player.Character
	if existing ~= nil then
		task.spawn(bind, existing)
	end
end

function CharacterController.GetContext(): CharacterContext?
	return current
end

function CharacterController.Destroy()
	unbind()
	bag.Clean()
	isStarted = false
end

return table.freeze(CharacterController)
