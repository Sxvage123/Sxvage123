--!strict
-- CharacterService: registers every player character and tracks its lifecycle.
-- Each character receives a generation number, so late network messages that
-- belong to an older character can be recognised and ignored.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local AttributeNames = require(Shared.Constants.AttributeNames)
local CharacterUtils = require(Shared.Utilities.CharacterUtils)
local Cleanup = require(Shared.Utilities.Cleanup)
local MovementConfig = require(Shared.Config.MovementConfig)
local ResourceConfig = require(Shared.Config.ResourceConfig)
local SharedTypes = require(Shared.Types.SharedTypes)
local StateNames = require(Shared.Constants.StateNames)

type CharacterRecord = SharedTypes.CharacterRecord
type CleanupBag = SharedTypes.CleanupBag
type Signal<T...> = SharedTypes.Signal<T...>

local PART_TIMEOUT = 15

local CharacterService = {
	CharacterReady = Cleanup.CreateSignal() :: Signal<Player, CharacterRecord>,
	CharacterDied = Cleanup.CreateSignal() :: Signal<Player, CharacterRecord>,
	CharacterRemoved = Cleanup.CreateSignal() :: Signal<Player, CharacterRecord>,
}

local records: { [Player]: CharacterRecord } = {}
local generations: { [Player]: number } = {}
local playerBags: { [Player]: CleanupBag } = {}

local function removeRecord(player: Player)
	local record = records[player]
	if record == nil then
		return
	end
	records[player] = nil
	record.IsAlive = false
	record.Cleanup.Clean()
	CharacterService.CharacterRemoved.Fire(player, record)
end

local function setInitialProperties(character: Model, humanoid: Humanoid)
	humanoid.UseJumpPower = true
	humanoid.JumpPower = MovementConfig.General.JumpPower
	humanoid.WalkSpeed = MovementConfig.General.WalkSpeed
	humanoid.MaxHealth = ResourceConfig.Health.DefaultMaxHealth
	humanoid.Health = humanoid.MaxHealth

	local names = AttributeNames.Character
	character:SetAttribute(names.MovementState, StateNames.Names.Idle)
	character:SetAttribute(names.IsSprinting, false)
	character:SetAttribute(names.IsDashing, false)
	character:SetAttribute(names.IsWallRunning, false)
	character:SetAttribute(names.IsTreeHopping, false)
	character:SetAttribute(names.IsStunned, false)
	character:SetAttribute(names.IsBlocking, false)
	character:SetAttribute(names.IsAttacking, false)
	character:SetAttribute(names.IsMovementLocked, false)
	character:SetAttribute(names.SpeedMultiplier, 1)
end

local function registerCharacter(player: Player, character: Model)
	removeRecord(player)
	local generation = (generations[player] or 0) + 1
	generations[player] = generation

	local parts = CharacterUtils.WaitForParts(character, PART_TIMEOUT)
	-- The player may have left or respawned while we were waiting.
	if generations[player] ~= generation or player.Character ~= character then
		return
	end
	if parts == nil then
		warn(string.format("[HuntersHorizon] %s has no Humanoid or HumanoidRootPart.", character.Name))
		return
	end
	if parts.Humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		warn("[HuntersHorizon] This project needs R15 avatars. Set the avatar type to R15 in the avatar settings.")
	end

	setInitialProperties(character, parts.Humanoid)

	local record: CharacterRecord = {
		Player = player,
		Character = character,
		Humanoid = parts.Humanoid,
		RootPart = parts.RootPart,
		Generation = generation,
		IsAlive = true,
		Cleanup = Cleanup.CreateBag(),
	}
	records[player] = record

	record.Cleanup.AddConnection(parts.Humanoid.Died:Connect(function()
		if records[player] == record and record.IsAlive then
			record.IsAlive = false
			CharacterService.CharacterDied.Fire(player, record)
		end
	end))

	CharacterService.CharacterReady.Fire(player, record)
	-- Written last: the client starts using a character once this value exists.
	character:SetAttribute(AttributeNames.Character.CharacterGeneration, generation)
end

function CharacterService.AddPlayer(player: Player)
	if playerBags[player] ~= nil then
		return
	end
	local bag = Cleanup.CreateBag()
	playerBags[player] = bag

	bag.AddConnection(player.CharacterAdded:Connect(function(character: Model)
		registerCharacter(player, character)
	end))
	bag.AddConnection(player.CharacterRemoving:Connect(function(character: Model)
		local record = records[player]
		if record ~= nil and record.Character == character then
			removeRecord(player)
		end
	end))

	local existing = player.Character
	if existing ~= nil then
		task.spawn(registerCharacter, player, existing)
	end
end

function CharacterService.RemovePlayer(player: Player)
	removeRecord(player)
	generations[player] = nil
	local bag = playerBags[player]
	if bag ~= nil then
		playerBags[player] = nil
		bag.Clean()
	end
end

-- Returns the current character record, or nil while there is no character.
function CharacterService.GetRecord(player: Player): CharacterRecord?
	return records[player]
end

return table.freeze(CharacterService)
