--[[ HUNTER'S HORIZON - MILESTONE 1 - PACKAGE C (7 scripts)
Paste everything into the Studio Command Bar and press Enter while the game is NOT running. ]]

--[[ Set this to true only to replace scripts that you or an older version have changed. ]]
local OVERWRITE_EXISTING = false

local PACKAGE = "C"
local NEXT_STEP = "package D."
local FOLDERS = {
	"ReplicatedStorage/HuntersHorizon",
	"ReplicatedStorage/HuntersHorizon/Shared",
	"ReplicatedStorage/HuntersHorizon/Shared/Config",
	"ReplicatedStorage/HuntersHorizon/Shared/Types",
	"ReplicatedStorage/HuntersHorizon/Shared/Constants",
	"ReplicatedStorage/HuntersHorizon/Shared/Utilities",
	"ReplicatedStorage/HuntersHorizon/Remotes",
	"ReplicatedStorage/HuntersHorizon/Remotes/Movement",
	"ReplicatedStorage/HuntersHorizon/Assets",
	"ReplicatedStorage/HuntersHorizon/Assets/Animations",
	"ReplicatedStorage/HuntersHorizon/Assets/Animations/Movement",
	"ReplicatedStorage/HuntersHorizon/Assets/Sounds",
	"ReplicatedStorage/HuntersHorizon/Assets/Sounds/Movement",
	"ReplicatedStorage/HuntersHorizon/Assets/VFX",
	"ReplicatedStorage/HuntersHorizon/Assets/VFX/Movement",
	"ServerScriptService/HuntersHorizon",
	"ServerScriptService/HuntersHorizon/Services",
	"ServerScriptService/HuntersHorizon/Security",
	"ServerScriptService/HuntersHorizon/Testing",
	"ServerStorage/HuntersHorizon",
	"ServerStorage/HuntersHorizon/BlenderAssets",
	"ServerStorage/HuntersHorizon/BlenderAssets/Testing",
	"StarterPlayer/StarterPlayerScripts/HuntersHorizon",
	"StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers",
	"StarterPlayer/StarterPlayerScripts/HuntersHorizon/Movement",
	"StarterPlayer/StarterPlayerScripts/HuntersHorizon/Interface",
	"Workspace/World",
	"Workspace/World/ArcZones",
	"Workspace/World/ArcZones/WhaleIsland",
	"Workspace/World/ArcZones/WhaleIsland/Traversal",
	"Workspace/World/ArcZones/WhaleIsland/Traversal/TreeHopNodes",
	"Workspace/World/ArcZones/WhaleIsland/Traversal/WallRunSurfaces",
	"Workspace/World/ArcZones/WhaleIsland/Traversal/MovementCourse",
	"Workspace/World/ArcZones/WhaleIsland/Traversal/Checkpoints",
	"Workspace/Characters",
	"Workspace/Characters/Enemies",
	"Workspace/Characters/Bosses",
	"Workspace/Characters/TrainingDummies",
	"Workspace/Characters/FriendlyNPCs",
	"Workspace/Runtime",
	"Workspace/Runtime/VisualEffects",
	"Workspace/Testing",
	"Workspace/Testing/MovementCourse",
	"Workspace/Testing/CameraTargets",
	"Workspace/Testing/CombatArena",
	"Workspace/Testing/TestSpawnPoints",
}
local OTHERS = {
	{ Class = "RemoteEvent", Path = "ReplicatedStorage/HuntersHorizon/Remotes/Movement/MovementRequest" },
	{ Class = "RemoteEvent", Path = "ReplicatedStorage/HuntersHorizon/Remotes/Movement/MovementResponse" },
	{ Class = "ScreenGui", Path = "StarterGui/HuntersHUD" },
}
local SCRIPTS = {
{ Number = 19, Class = "ModuleScript", Path = "ServerScriptService/HuntersHorizon/Security/RateLimiter", Source = [==[
--!strict
-- RateLimiter: limits how many requests each player may send.
-- Every bucket refills at a steady rate and allows short bursts.

type Bucket = { Tokens: number, UpdatedAt: number }

local RateLimiter = {}

local playerBuckets: { [Player]: { [string]: Bucket } } = {}

function RateLimiter.Allow(
	player: Player,
	bucketName: string,
	sustainedRate: number,
	burstCapacity: number,
	now: number
): boolean
	local buckets = playerBuckets[player]
	if buckets == nil then
		buckets = {}
		playerBuckets[player] = buckets
	end
	local bucket = buckets[bucketName]
	if bucket == nil then
		bucket = { Tokens = burstCapacity, UpdatedAt = now }
		buckets[bucketName] = bucket
	end

	local elapsed = math.max(0, now - bucket.UpdatedAt)
	bucket.Tokens = math.min(burstCapacity, bucket.Tokens + elapsed * sustainedRate)
	bucket.UpdatedAt = now
	if bucket.Tokens < 1 then
		return false
	end
	bucket.Tokens -= 1
	return true
end

function RateLimiter.RemovePlayer(player: Player)
	playerBuckets[player] = nil
end

return table.freeze(RateLimiter)
]==] },
{ Number = 20, Class = "ModuleScript", Path = "ServerScriptService/HuntersHorizon/Security/MovementValidator", Source = [==[
--!strict
-- MovementValidator: checks everything a client claims about its movement.
-- It never changes gameplay state. MovementService acts on the results.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local ActionNames = require(Shared.Constants.ActionNames)
local MathUtils = require(Shared.Utilities.MathUtils)
local MovementConfig = require(Shared.Config.MovementConfig)
local MovementTypes = require(Shared.Types.MovementTypes)
local RaycastUtils = require(Shared.Utilities.RaycastUtils)

type GroundProbe = MovementTypes.GroundProbe
type MovementRequest = MovementTypes.MovementRequest
type Reason = MovementTypes.Reason
type TreeHopResult = MovementTypes.TreeHopResult
type WallContact = MovementTypes.WallContact
type WallSide = MovementTypes.WallSide

export type MovementAllowance = {
	HorizontalSpeed: number,
	UpwardSpeed: number,
}

export type Displacement = {
	HorizontalExcess: number,
	UpwardExcess: number,
}

local MAXIMUM_REQUEST_ID = 2 ^ 31
local MAXIMUM_DIRECTION_MAGNITUDE = 2

local MovementValidator = {}

local function isPositiveInteger(value: unknown): boolean
	return type(value) == "number"
		and MathUtils.IsFiniteNumber(value)
		and value >= 1
		and value <= MAXIMUM_REQUEST_ID
		and value % 1 == 0
end

-- Converts untrusted remote data into a typed request, or nil when malformed.
function MovementValidator.ParseRequest(payload: unknown): MovementRequest?
	if type(payload) ~= "table" then
		return nil
	end
	local fields = payload :: { [string]: unknown }

	local actionText = fields.Action
	local requestId = fields.RequestId
	local generation = fields.CharacterGeneration
	if type(actionText) ~= "string" or type(requestId) ~= "number" or type(generation) ~= "number" then
		return nil
	end
	local action: MovementTypes.ActionName? = ActionNames.Parse(actionText)
	if action == nil or not isPositiveInteger(requestId) or not isPositiveInteger(generation) then
		return nil
	end

	local request: MovementRequest = {
		Action = action,
		RequestId = requestId,
		CharacterGeneration = generation,
	}

	if action == "GroundDash" or action == "AirDash" then
		local direction = fields.Direction
		if typeof(direction) ~= "Vector3" then
			return nil
		end
		request.Direction = direction
	elseif action == "TreeHop" then
		local node = fields.TargetNode
		if typeof(node) ~= "Instance" or not node:IsA("Attachment") then
			return nil
		end
		request.TargetNode = node
	elseif action == "WallRunStart" then
		local side = fields.WallSide
		if side == "Left" then
			request.WallSide = "Left"
		elseif side == "Right" then
			request.WallSide = "Right"
		else
			return nil
		end
	end
	return request
end

-- Returns a safe horizontal unit direction, or nil when it is unusable.
function MovementValidator.NormalizeDirection(direction: Vector3?): Vector3?
	if direction == nil or not MathUtils.IsFiniteVector3(direction) then
		return nil
	end
	local flat = MathUtils.Flatten(direction)
	if flat.Magnitude < 0.1 or flat.Magnitude > MAXIMUM_DIRECTION_MAGNITUDE then
		return nil
	end
	return flat.Unit
end

-- Ground check that forgives the delay between the client and the server: a
-- falling character may already have landed on the player's own screen.
function MovementValidator.IsNearGround(rootPart: BasePart, rootHeight: number, params: RaycastParams): boolean
	local fallSpeed = math.max(0, -rootPart.AssemblyLinearVelocity.Y)
	local allowance = MovementConfig.General.GroundTolerance + 1 + fallSpeed * MovementConfig.Network.LatencyAllowance
	return RaycastUtils.ProbeGround(rootPart, rootHeight, allowance, params).Distance <= allowance
end

-- Finds the wall on the server's own copy of the world. The search reaches
-- further than the client's because the character may already have moved on.
function MovementValidator.FindWall(rootPart: BasePart, side: WallSide?, params: RaycastParams): WallContact?
	local reach = MovementConfig.WallRun.DetectionDistance + MovementConfig.Network.DistanceTolerance / 2
	local lookDirection = MathUtils.FlatUnit(rootPart.CFrame.LookVector, -Vector3.zAxis)
	local travelDirection = MathUtils.FlatUnit(rootPart.AssemblyLinearVelocity, lookDirection)
	return RaycastUtils.FindWall(rootPart, travelDirection, reach, side, params)
		or RaycastUtils.FindWall(rootPart, lookDirection, reach, nil, params)
end

function MovementValidator.PlanTreeHop(
	rootPart: BasePart,
	rootHeight: number,
	node: Attachment,
	params: RaycastParams
): TreeHopResult
	return RaycastUtils.PlanTreeHop(
		rootPart,
		rootHeight,
		node,
		MovementConfig.Network.DistanceTolerance,
		0.75,
		params
	)
end

-- Compares real movement with the approved speed. Positive results are studs
-- that cannot be explained, negative results are unused allowance.
function MovementValidator.MeasureDisplacement(
	displacement: Vector3,
	deltaTime: number,
	allowance: MovementAllowance
): Displacement
	return {
		HorizontalExcess = MathUtils.Flatten(displacement).Magnitude - allowance.HorizontalSpeed * deltaTime,
		UpwardExcess = displacement.Y - allowance.UpwardSpeed * deltaTime,
	}
end

return table.freeze(MovementValidator)
]==] },
{ Number = 21, Class = "ModuleScript", Path = "ServerScriptService/HuntersHorizon/Services/CharacterService", Source = [==[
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
]==] },
{ Number = 22, Class = "ModuleScript", Path = "ServerScriptService/HuntersHorizon/Services/ResourceService", Source = [==[
--!strict
-- ResourceService: the only place where stamina is allowed to change.
-- Other server systems use the methods below. Clients only receive copies.
--
-- Milestone 4 extension point: Nen can be added as a second pool with the same
-- spend, regenerate and replicate steps, without changing the methods here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local AttributeNames = require(Shared.Constants.AttributeNames)
local Cleanup = require(Shared.Utilities.Cleanup)
local MathUtils = require(Shared.Utilities.MathUtils)
local ResourceConfig = require(Shared.Config.ResourceConfig)
local SharedTypes = require(Shared.Types.SharedTypes)

type ResourceSnapshot = SharedTypes.ResourceSnapshot
type Signal<T...> = SharedTypes.Signal<T...>

type ResourceRecord = {
	Stamina: number,
	MaxStamina: number,
	IsExhausted: boolean,
	Revision: number,
	LastSpendTime: number,
	Drains: { [string]: number },
	ReplicatedStamina: number,
}

local MAXIMUM_STEPS_PER_FRAME = 5
local REPLICATION_EPSILON = 0.01

local ResourceService = {
	-- Fires when a player becomes exhausted (true) or recovers (false).
	ExhaustionChanged = Cleanup.CreateSignal() :: Signal<Player, boolean>,
}

local records: { [Player]: ResourceRecord } = {}
local isStarted = false
local simulationTime = 0
local replicationTime = 0

local function replicate(player: Player, record: ResourceRecord)
	local names = AttributeNames.Player
	record.Revision += 1
	record.ReplicatedStamina = record.Stamina
	player:SetAttribute(names.MaxStamina, record.MaxStamina)
	player:SetAttribute(names.Stamina, record.Stamina)
	player:SetAttribute(names.IsExhausted, record.IsExhausted)
	-- Written last: clients read a full snapshot when the revision changes.
	player:SetAttribute(names.ResourceRevision, record.Revision)
end

local function getRecoveryThreshold(record: ResourceRecord): number
	return math.min(ResourceConfig.Stamina.ExhaustionRecoveryThreshold, record.MaxStamina)
end

-- Updates exhaustion after stamina changed. Returns true when it switched.
-- Two different limits are used, so the state cannot flicker around zero.
local function updateExhaustion(player: Player, record: ResourceRecord): boolean
	local isExhausted = record.IsExhausted
	if not isExhausted and record.Stamina <= 0 then
		isExhausted = true
	elseif isExhausted and record.Stamina >= getRecoveryThreshold(record) then
		isExhausted = false
	end
	if isExhausted == record.IsExhausted then
		return false
	end
	record.IsExhausted = isExhausted
	replicate(player, record)
	ResourceService.ExhaustionChanged.Fire(player, isExhausted)
	return true
end

local function simulate(player: Player, record: ResourceRecord, deltaTime: number, now: number)
	local drain = 0
	for _, rate in record.Drains do
		drain += rate
	end
	if drain > 0 then
		record.Stamina = math.max(0, record.Stamina - drain * deltaTime)
		record.LastSpendTime = now
	elseif now - record.LastSpendTime >= ResourceConfig.Stamina.RegenerationDelay then
		record.Stamina =
			math.min(record.MaxStamina, record.Stamina + ResourceConfig.Stamina.RegenerationPerSecond * deltaTime)
	end
	updateExhaustion(player, record)
end

local function onHeartbeat(deltaTime: number)
	local now = os.clock()
	local simulationStep = 1 / ResourceConfig.ResourceSimulationRate
	local replicationStep = 1 / ResourceConfig.ResourceReplicationRate

	simulationTime = math.min(simulationTime + deltaTime, simulationStep * MAXIMUM_STEPS_PER_FRAME)
	while simulationTime >= simulationStep do
		simulationTime -= simulationStep
		for player, record in records do
			simulate(player, record, simulationStep, now)
		end
	end

	replicationTime += deltaTime
	if replicationTime >= replicationStep then
		replicationTime %= replicationStep
		for player, record in records do
			if math.abs(record.Stamina - record.ReplicatedStamina) > REPLICATION_EPSILON then
				replicate(player, record)
			end
		end
	end
end

local function isValidAmount(amount: number): boolean
	return MathUtils.IsFiniteNumber(amount) and amount >= 0
end

function ResourceService.AddPlayer(player: Player)
	if records[player] ~= nil then
		return
	end
	local config = ResourceConfig.Stamina
	local record: ResourceRecord = {
		Stamina = math.min(config.StartingStamina, config.MaxStamina),
		MaxStamina = config.MaxStamina,
		IsExhausted = false,
		Revision = 0,
		LastSpendTime = 0,
		Drains = {},
		ReplicatedStamina = 0,
	}
	records[player] = record
	replicate(player, record)
end

function ResourceService.RemovePlayer(player: Player)
	records[player] = nil
end

function ResourceService.Start()
	if isStarted then
		return
	end
	isStarted = true
	RunService.Heartbeat:Connect(onHeartbeat)
end

function ResourceService.GetStamina(player: Player): number
	local record = records[player]
	return if record ~= nil then record.Stamina else 0
end

function ResourceService.GetMaxStamina(player: Player): number
	local record = records[player]
	return if record ~= nil then record.MaxStamina else 0
end

function ResourceService.IsExhausted(player: Player): boolean
	local record = records[player]
	return record ~= nil and record.IsExhausted
end

function ResourceService.GetSnapshot(player: Player): ResourceSnapshot
	local record = records[player]
	if record == nil then
		return { Stamina = 0, MaxStamina = 0, IsExhausted = false, Revision = 0 }
	end
	return {
		Stamina = record.Stamina,
		MaxStamina = record.MaxStamina,
		IsExhausted = record.IsExhausted,
		Revision = record.Revision,
	}
end

function ResourceService.CanSpendStamina(player: Player, amount: number): boolean
	local record = records[player]
	return record ~= nil and isValidAmount(amount) and not record.IsExhausted and record.Stamina >= amount
end

-- Removes stamina once. Returns false, and changes nothing, when impossible.
function ResourceService.TrySpendStamina(player: Player, amount: number): boolean
	local record = records[player]
	if record == nil or not ResourceService.CanSpendStamina(player, amount) then
		return false
	end
	if amount > 0 then
		record.Stamina -= amount
		record.LastSpendTime = os.clock()
		if not updateExhaustion(player, record) then
			replicate(player, record)
		end
	end
	return true
end

function ResourceService.RestoreStamina(player: Player, amount: number): boolean
	local record = records[player]
	if record == nil or not isValidAmount(amount) then
		return false
	end
	record.Stamina = math.min(record.MaxStamina, record.Stamina + amount)
	if not updateExhaustion(player, record) then
		replicate(player, record)
	end
	return true
end

function ResourceService.SetMaxStamina(player: Player, maxStamina: number): boolean
	local record = records[player]
	if record == nil or not MathUtils.IsFiniteNumber(maxStamina) or maxStamina < 1 then
		return false
	end
	record.MaxStamina = maxStamina
	record.Stamina = math.min(record.Stamina, maxStamina)
	if not updateExhaustion(player, record) then
		replicate(player, record)
	end
	return true
end

-- Starts, changes or stops (rate 0) a continuous cost such as sprinting.
function ResourceService.SetStaminaDrain(player: Player, source: string, ratePerSecond: number)
	local record = records[player]
	if record == nil or not isValidAmount(ratePerSecond) then
		return
	end
	if ratePerSecond > 0 then
		record.Drains[source] = ratePerSecond
	else
		record.Drains[source] = nil
	end
end

-- Called for every new character: full stamina and no running costs.
function ResourceService.ResetResources(player: Player)
	local record = records[player]
	if record == nil then
		return
	end
	local wasExhausted = record.IsExhausted
	record.Stamina = math.min(ResourceConfig.Stamina.StartingStamina, record.MaxStamina)
	record.IsExhausted = false
	record.LastSpendTime = 0
	table.clear(record.Drains)
	replicate(player, record)
	if wasExhausted then
		ResourceService.ExhaustionChanged.Fire(player, false)
	end
end

return table.freeze(ResourceService)
]==] },
{ Number = 23, Class = "ModuleScript", Path = "ServerScriptService/HuntersHorizon/Services/MovementService", Source = [==[
--!strict
-- MovementService: the server's authority over movement.
--   * decides whether each requested action is allowed,
--   * owns cooldowns, air-action counters, chains and movement flags,
--   * spends stamina through ResourceService,
--   * watches for physically impossible movement.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local ActionNames = require(Shared.Constants.ActionNames)
local AttributeNames = require(Shared.Constants.AttributeNames)
local CharacterUtils = require(Shared.Utilities.CharacterUtils)
local CooldownUtils = require(Shared.Utilities.CooldownUtils)
local MathUtils = require(Shared.Utilities.MathUtils)
local MovementConfig = require(Shared.Config.MovementConfig)
local MovementTypes = require(Shared.Types.MovementTypes)
local RaycastUtils = require(Shared.Utilities.RaycastUtils)
local ResourceConfig = require(Shared.Config.ResourceConfig)
local SharedTypes = require(Shared.Types.SharedTypes)
local StateNames = require(Shared.Constants.StateNames)

local CharacterService = require(script.Parent.CharacterService)
local ResourceService = require(script.Parent.ResourceService)
local MovementValidator = require(script.Parent.Parent.Security.MovementValidator)
local RateLimiter = require(script.Parent.Parent.Security.RateLimiter)

type ActionName = MovementTypes.ActionName
type CharacterRecord = SharedTypes.CharacterRecord
type MovementRequest = MovementTypes.MovementRequest
type MovementResponse = MovementTypes.MovementResponse
type MovementStateName = MovementTypes.MovementStateName
type Reason = MovementTypes.Reason

type WallRunSession = {
	Part: BasePart,
	EndsAt: number,
	MissedChecks: number,
}

type MovementGrant = {
	HorizontalSpeed: number,
	UpwardSpeed: number,
	ExpiresAt: number,
}

type QueuedRequest = {
	Request: MovementRequest,
	Attempts: number,
}

-- Everything that is reset when a new character spawns.
type CharacterState = {
	Record: CharacterRecord,
	Params: RaycastParams,
	Cooldowns: CooldownUtils.CooldownTracker,

	IsSprinting: boolean,
	StationaryTime: number,
	DashEndsAt: number?,
	WallRun: WallRunSession?,
	WallRunEndedAt: number,
	TreeHopEndsAt: number?,
	TreeHopEndedAt: number,
	TreeHopChain: number,

	IsStunned: boolean,
	IsBlocking: boolean,
	IsAttacking: boolean,
	IsMovementLocked: boolean,

	IsGrounded: boolean,
	GroundedTime: number,
	LeftGroundAt: number,
	VerticalSpeed: number,
	-- True from falling until the landing is confirmed.
	HasFallen: boolean,
	AirJumpsUsed: number,
	AirDashesUsed: number,
	AirResetBlockedUntil: number,

	PlatformSpeed: number,
	LastPosition: Vector3?,
	SafeFrame: CFrame?,
	HorizontalExcess: number,
	UpwardExcess: number,
	Grants: { MovementGrant },
	ObservationPausedUntil: number,
}

type PlayerState = {
	Current: CharacterState?,
	LastRequestId: number,
	Queue: { QueuedRequest },
	IsQueueWaiting: boolean,
	SpeedModifiers: { [string]: number },
}

type HandlerResult = {
	-- nil when the action was accepted.
	Failure: Reason?,
	-- True when the same check may succeed a moment later, because the server
	-- sees the character's position with a small delay.
	CanRetry: boolean,
}

local DRAIN_SPRINT = "Sprint"
local DRAIN_WALL_RUN = "WallRun"
local COOLDOWN_DASH = "Dash"
local COOLDOWN_DOUBLE_JUMP = "DoubleJump"
local COOLDOWN_TREE_HOP = "TreeHop"

local ACCEPTED: HandlerResult = { Failure = nil, CanRetry = false }

local movementRemotes = ReplicatedStorage.HuntersHorizon.Remotes.Movement
local requestRemote: RemoteEvent = movementRemotes.MovementRequest
local responseRemote: RemoteEvent = movementRemotes.MovementResponse

local MovementService = {}

local playerStates: { [Player]: PlayerState } = {}
local isStarted = false
local groundTime = 0
local traversalTime = 0
local observationTime = 0

local function reject(reason: Reason, canRetry: boolean?): HandlerResult
	return { Failure = reason, CanRetry = canRetry == true }
end

------------------------------------------------------------------------------
-- State helpers
------------------------------------------------------------------------------

local function setAttribute(character: Model, name: string, value: string | number | boolean)
	if character:GetAttribute(name) ~= value then
		character:SetAttribute(name, value)
	end
end

local function isMoving(state: CharacterState): boolean
	local velocity = MathUtils.Flatten(state.Record.RootPart.AssemblyLinearVelocity)
	return velocity.Magnitude > MovementConfig.Server.StationarySpeed
end

local function resolveState(state: CharacterState): MovementStateName
	return StateNames.Resolve({
		IsDead = not state.Record.IsAlive,
		IsMovementLocked = state.IsMovementLocked,
		IsStunned = state.IsStunned,
		IsTreeHopping = state.TreeHopEndsAt ~= nil,
		IsDashing = state.DashEndsAt ~= nil,
		IsWallRunning = state.WallRun ~= nil,
		IsGrounded = state.IsGrounded,
		IsRising = state.VerticalSpeed > 0,
		IsSprinting = state.IsSprinting,
		IsMoving = isMoving(state),
	})
end

local function replicateState(state: CharacterState)
	local character = state.Record.Character
	local names = AttributeNames.Character
	setAttribute(character, names.IsSprinting, state.IsSprinting)
	setAttribute(character, names.IsDashing, state.DashEndsAt ~= nil)
	setAttribute(character, names.IsWallRunning, state.WallRun ~= nil)
	setAttribute(character, names.IsTreeHopping, state.TreeHopEndsAt ~= nil)
	setAttribute(character, names.IsStunned, state.IsStunned)
	setAttribute(character, names.IsBlocking, state.IsBlocking)
	setAttribute(character, names.IsAttacking, state.IsAttacking)
	setAttribute(character, names.IsMovementLocked, state.IsMovementLocked)
	setAttribute(character, names.MovementState, resolveState(state))
end

local function getSpeedMultiplier(playerState: PlayerState): number
	local multiplier = 1
	for _, modifier in playerState.SpeedModifiers do
		multiplier *= modifier
	end
	return multiplier
end

-- Stamina is only drained by the action that is really happening right now.
local function updateDrains(player: Player, state: CharacterState)
	local isWallRunning = state.WallRun ~= nil
	local isSprintDraining = state.IsSprinting
		and not isWallRunning
		and state.DashEndsAt == nil
		and state.TreeHopEndsAt == nil
		and isMoving(state)
	ResourceService.SetStaminaDrain(
		player,
		DRAIN_SPRINT,
		if isSprintDraining then ResourceConfig.Stamina.SprintDrainPerSecond else 0
	)
	ResourceService.SetStaminaDrain(
		player,
		DRAIN_WALL_RUN,
		if isWallRunning then MovementConfig.WallRun.StaminaDrainPerSecond else 0
	)
end

local function addGrant(state: CharacterState, horizontalSpeed: number, upwardSpeed: number, duration: number)
	table.insert(state.Grants, {
		HorizontalSpeed = horizontalSpeed,
		UpwardSpeed = upwardSpeed,
		ExpiresAt = os.clock() + duration + MovementConfig.Server.GrantLinger,
	})
end

-- An air action was approved. The server may still see the character standing
-- on the ground for a moment, which must not refill the air actions.
local function blockAirReset(state: CharacterState, duration: number)
	state.AirResetBlockedUntil = os.clock() + duration + MovementConfig.Network.LatencyAllowance
	state.GroundedTime = 0
	state.HasFallen = false
end

local function sendResponse(player: Player, action: ActionName, requestId: number, generation: number, reason: Reason)
	local playerState = playerStates[player]
	local resources = ResourceService.GetSnapshot(player)
	local state = if playerState ~= nil then playerState.Current else nil
	local response: MovementResponse = {
		Action = action,
		RequestId = requestId,
		CharacterGeneration = generation,
		Accepted = reason == "Accepted",
		Reason = reason,
		AuthoritativeStamina = resources.Stamina,
		ResourceRevision = resources.Revision,
		AuthoritativeMovementState = if state ~= nil then resolveState(state) else StateNames.Names.Disabled,
	}
	responseRemote:FireClient(player, response)
end

-- Tells the client that the server ended an action by itself (RequestId 0).
local function notifyCancelled(player: Player, state: CharacterState, action: ActionName, reason: Reason)
	sendResponse(player, action, 0, state.Record.Generation, reason)
end

local function endWallRun(state: CharacterState)
	local session = state.WallRun
	if session == nil then
		return
	end
	local now = os.clock()
	state.WallRun = nil
	state.WallRunEndedAt = now
	state.Cooldowns.Start(session.Part, MovementConfig.WallRun.SameWallCooldown, now)
end

local function endTreeHop(state: CharacterState)
	if state.TreeHopEndsAt ~= nil then
		state.TreeHopEndsAt = nil
		state.TreeHopEndedAt = os.clock()
	end
end

-- Ends sprinting and every traversal move, and informs the client.
local function cancelActions(player: Player, state: CharacterState, reason: Reason)
	if state.IsSprinting then
		state.IsSprinting = false
		notifyCancelled(player, state, "SprintStart", reason)
	end
	if state.DashEndsAt ~= nil then
		state.DashEndsAt = nil
		notifyCancelled(player, state, "GroundDash", reason)
	end
	if state.WallRun ~= nil then
		endWallRun(state)
		notifyCancelled(player, state, "WallRunStart", reason)
	end
	if state.TreeHopEndsAt ~= nil then
		endTreeHop(state)
		notifyCancelled(player, state, "TreeHop", reason)
	end
	updateDrains(player, state)
	replicateState(state)
end

------------------------------------------------------------------------------
-- Action rules
------------------------------------------------------------------------------

-- Rules shared by every action that starts something. Returns nil when allowed.
local function getRestriction(state: CharacterState): Reason?
	if not state.Record.IsAlive or state.Record.Humanoid.Health <= 0 then
		return "Dead"
	elseif state.IsMovementLocked then
		return "MovementLocked"
	elseif state.IsStunned then
		return "Stunned"
	elseif state.Record.Humanoid.Sit or state.Record.Humanoid.PlatformStand then
		return "ConflictingState"
	end
	return nil
end

-- Only traversal states are compared here. Walking, running and falling are
-- checked physically, because the server sees them with a delay.
local function hasConflict(state: CharacterState, action: ActionName): boolean
	local now = os.clock()
	local tolerance = MovementConfig.Network.CooldownTolerance
	if state.TreeHopEndsAt ~= nil and now < state.TreeHopEndsAt - tolerance then
		return not StateNames.CanStartAction(action, "TreeHopping")
	elseif state.DashEndsAt ~= nil and now < state.DashEndsAt - tolerance then
		return not StateNames.CanStartAction(action, "Dashing")
	elseif state.WallRun ~= nil then
		return not StateNames.CanStartAction(action, "WallRunning")
	end
	return false
end

-- Spends stamina once. Returns nil on success, otherwise the reason.
local function spend(player: Player, amount: number): Reason?
	if ResourceService.TrySpendStamina(player, amount) then
		return nil
	end
	return if ResourceService.IsExhausted(player) then "Exhausted" else "InsufficientStamina"
end

local function getRootHeight(state: CharacterState): number
	return CharacterUtils.GetRootHeight(state.Record.Humanoid, state.Record.RootPart)
end

-- The character counts as airborne while leaving the ground, too.
local function isAirborne(state: CharacterState): boolean
	return not state.IsGrounded
		or state.Record.RootPart.AssemblyLinearVelocity.Y > 5
		or os.clock() - state.LeftGroundAt < MovementConfig.Network.LatencyAllowance
end

local function handleSprintStart(player: Player, state: CharacterState): HandlerResult
	if ResourceService.IsExhausted(player) or ResourceService.GetStamina(player) <= 0 then
		return reject("Exhausted")
	end
	state.IsSprinting = true
	state.StationaryTime = 0
	return ACCEPTED
end

local function handleSprintStop(state: CharacterState): HandlerResult
	state.IsSprinting = false
	return ACCEPTED
end

local function handleDoubleJump(player: Player, state: CharacterState): HandlerResult
	local config = MovementConfig.DoubleJump
	if not config.Enabled then
		return reject("Disabled")
	elseif not isAirborne(state) then
		return reject("NotAirborne", true)
	elseif state.AirJumpsUsed >= config.MaximumExtraJumps then
		return reject("AirActionUsed", true)
	end
	local now = os.clock()
	local tolerance = MovementConfig.Network.CooldownTolerance
	if state.Cooldowns.GetRemaining(COOLDOWN_DOUBLE_JUMP, now) > tolerance then
		return reject("Cooldown")
	end
	local failure: Reason? = spend(player, config.StaminaCost)
	if failure ~= nil then
		return reject(failure)
	end
	state.Cooldowns.TryConsume(COOLDOWN_DOUBLE_JUMP, config.InputCooldown, now, tolerance)
	state.AirJumpsUsed += 1
	blockAirReset(state, 0)
	addGrant(state, MovementConfig.General.SprintSpeed, config.VerticalVelocity, 0.3)
	return ACCEPTED
end

local function handleDash(player: Player, state: CharacterState, request: MovementRequest): HandlerResult
	local config = MovementConfig.Dash
	local isAirDash = request.Action == "AirDash"
	if not config.Enabled then
		return reject("Disabled")
	elseif MovementValidator.NormalizeDirection(request.Direction) == nil then
		return reject("InvalidDirection")
	end

	local now = os.clock()
	local tolerance = MovementConfig.Network.CooldownTolerance
	if state.Cooldowns.GetRemaining(COOLDOWN_DASH, now) > tolerance then
		return reject("Cooldown")
	end
	if isAirDash then
		if state.AirDashesUsed >= config.MaximumAirDashes then
			return reject("AirActionUsed", true)
		end
	elseif not MovementValidator.IsNearGround(state.Record.RootPart, getRootHeight(state), state.Params) then
		return reject("NotGrounded", true)
	end

	local failure: Reason? = spend(player, config.StaminaCost)
	if failure ~= nil then
		return reject(failure)
	end
	state.Cooldowns.TryConsume(COOLDOWN_DASH, config.DashCooldown, now, tolerance)
	if isAirDash then
		state.AirDashesUsed += 1
		blockAirReset(state, config.DashDuration)
	end
	endWallRun(state)
	state.DashEndsAt = now + config.DashDuration
	addGrant(
		state,
		if isAirDash then config.AirDashSpeed else config.GroundDashSpeed,
		MovementConfig.General.JumpPower,
		config.DashDuration
	)
	return ACCEPTED
end

local function handleWallRunStart(player: Player, state: CharacterState, request: MovementRequest): HandlerResult
	local config = MovementConfig.WallRun
	if not config.Enabled then
		return reject("Disabled")
	elseif not isAirborne(state) then
		return reject("NotAirborne", true)
	end
	local contact = MovementValidator.FindWall(state.Record.RootPart, request.WallSide, state.Params)
	if contact == nil then
		return reject("InvalidWall", true)
	end
	local now = os.clock()
	if state.Cooldowns.GetRemaining(contact.Part, now) > MovementConfig.Network.CooldownTolerance then
		return reject("WallCooldown")
	end
	local failure: Reason? = spend(player, config.EntryCost)
	if failure ~= nil then
		return reject(failure)
	end
	state.WallRun = { Part = contact.Part, EndsAt = now + config.MaximumDuration, MissedChecks = 0 }
	addGrant(state, config.WallRunSpeed, MovementConfig.General.JumpPower, config.MaximumDuration)
	return ACCEPTED
end

local function handleWallRunStop(state: CharacterState): HandlerResult
	endWallRun(state)
	return ACCEPTED
end

local function handleWallJump(state: CharacterState): HandlerResult
	local config = MovementConfig.WallRun
	local now = os.clock()
	local wasRecentlyRunning = now - state.WallRunEndedAt <= config.ReleaseGracePeriod
		+ MovementConfig.Network.LatencyAllowance
	if state.WallRun == nil and not wasRecentlyRunning then
		return reject("NotActive")
	end
	endWallRun(state)
	-- One wall-run can only ever produce one wall jump.
	state.WallRunEndedAt = -math.huge
	blockAirReset(state, 0)
	addGrant(state, config.WallRunSpeed + config.WallJumpOutwardVelocity, config.WallJumpVerticalVelocity, 0.4)
	return ACCEPTED
end

local function handleTreeHop(player: Player, state: CharacterState, request: MovementRequest): HandlerResult
	local config = MovementConfig.TreeHop
	local node = request.TargetNode
	if not config.Enabled then
		return reject("Disabled")
	elseif node == nil then
		return reject("InvalidNode")
	end

	local now = os.clock()
	local tolerance = MovementConfig.Network.CooldownTolerance
	if state.Cooldowns.GetRemaining(COOLDOWN_TREE_HOP, now) > tolerance then
		return reject("Cooldown")
	elseif state.Cooldowns.GetRemaining(node, now) > tolerance then
		return reject("Cooldown")
	end
	if now - state.TreeHopEndedAt >= config.ChainResetTime - tolerance then
		state.TreeHopChain = 0
	end
	if state.TreeHopChain >= config.MaximumChainCount then
		return reject("ChainLimit")
	end

	local result = MovementValidator.PlanTreeHop(state.Record.RootPart, getRootHeight(state), node, state.Params)
	local plan = result.Plan
	if plan == nil then
		return reject(result.Reason, result.Reason ~= "InvalidNode")
	end
	local failure: Reason? = spend(player, config.StaminaCost)
	if failure ~= nil then
		return reject(failure)
	end

	state.Cooldowns.TryConsume(COOLDOWN_TREE_HOP, config.Cooldown, now, tolerance)
	state.Cooldowns.Start(node, config.ChainResetTime, now)
	state.TreeHopChain += 1
	endWallRun(state)
	state.DashEndsAt = nil
	state.TreeHopEndsAt = now + plan.TravelTime
	blockAirReset(state, 0)
	addGrant(state, config.MaximumLaunchSpeed, config.MaximumLaunchSpeed, plan.TravelTime)
	return ACCEPTED
end

local function runHandler(player: Player, state: CharacterState, request: MovementRequest): HandlerResult
	local action: ActionName = request.Action
	if action == "SprintStop" then
		return handleSprintStop(state)
	elseif action == "WallRunStop" then
		return handleWallRunStop(state)
	end

	local restriction: Reason? = getRestriction(state)
	if restriction ~= nil then
		return reject(restriction)
	elseif hasConflict(state, action) then
		return reject("ConflictingState", true)
	end

	if action == "SprintStart" then
		return handleSprintStart(player, state)
	elseif action == "DoubleJump" then
		return handleDoubleJump(player, state)
	elseif action == "GroundDash" or action == "AirDash" then
		return handleDash(player, state, request)
	elseif action == "WallRunStart" then
		return handleWallRunStart(player, state, request)
	elseif action == "WallJump" then
		return handleWallJump(state)
	end
	return handleTreeHop(player, state, request)
end

------------------------------------------------------------------------------
-- Request processing
------------------------------------------------------------------------------

-- Requests are handled strictly in the order in which they were sent.
local function processQueue(player: Player)
	local playerState = playerStates[player]
	if playerState == nil or playerState.IsQueueWaiting then
		return
	end
	while #playerState.Queue > 0 do
		local entry = playerState.Queue[1]
		local request = entry.Request
		local state = playerState.Current
		local result: HandlerResult
		if state == nil then
			result = reject("NoCharacter")
		elseif state.Record.Generation ~= request.CharacterGeneration then
			result = reject("StaleCharacter")
		else
			result = runHandler(player, state, request)
		end

		if result.CanRetry and entry.Attempts < MovementConfig.Network.ValidationRetryCount then
			entry.Attempts += 1
			playerState.IsQueueWaiting = true
			task.delay(MovementConfig.Network.ValidationRetryInterval, function()
				-- The player may have left while this check was waiting.
				if playerStates[player] == playerState then
					playerState.IsQueueWaiting = false
					processQueue(player)
				end
			end)
			return
		end

		table.remove(playerState.Queue, 1)
		if state ~= nil and result.Failure == nil then
			updateDrains(player, state)
			replicateState(state)
		end
		sendResponse(
			player,
			request.Action,
			request.RequestId,
			request.CharacterGeneration,
			result.Failure or "Accepted"
		)
	end
end

local function isWithinRateLimit(player: Player, action: ActionName, now: number): boolean
	local network = MovementConfig.Network
	if not RateLimiter.Allow(player, "Total", network.SustainedRate, network.BurstCapacity, now) then
		return false
	end
	local limit = network.ActionLimits[action]
	return limit == nil or RateLimiter.Allow(player, action, limit.SustainedRate, limit.BurstCapacity, now)
end

local function onRequest(player: Player, payload: unknown)
	local playerState = playerStates[player]
	if playerState == nil then
		return
	end
	local request = MovementValidator.ParseRequest(payload)
	if request == nil then
		-- Malformed data gets no answer, but still uses up the rate limit.
		RateLimiter.Allow(player, "Total", MovementConfig.Network.SustainedRate, MovementConfig.Network.BurstCapacity, os.clock())
		return
	end

	-- Request numbers only ever go up, so a repeated number is a duplicate.
	if request.RequestId <= playerState.LastRequestId then
		return
	end
	playerState.LastRequestId = request.RequestId

	-- Stop requests are never dropped, so nobody can get stuck in a movement.
	local isWithinLimit = isWithinRateLimit(player, request.Action, os.clock())
	local isQueueFull = #playerState.Queue >= MovementConfig.Network.MaximumQueuedRequests
	if ActionNames.IsRelease(request.Action) then
		if isQueueFull then
			table.clear(playerState.Queue)
		end
	elseif not isWithinLimit or isQueueFull then
		-- Answers are limited as well, so spam cannot create network traffic.
		if RateLimiter.Allow(player, "Rejections", 2, 4, os.clock()) then
			sendResponse(player, request.Action, request.RequestId, request.CharacterGeneration, "RateLimited")
		end
		return
	end
	table.insert(playerState.Queue, { Request = request, Attempts = 0 })
	processQueue(player)
end

------------------------------------------------------------------------------
-- Continuous checks
------------------------------------------------------------------------------

local function confirmLanding(state: CharacterState)
	state.AirJumpsUsed = 0
	state.AirDashesUsed = 0
	state.HasFallen = false
end

local function updateGround(state: CharacterState, deltaTime: number)
	local now = os.clock()
	local rootPart = state.Record.RootPart
	local verticalSpeed = rootPart.AssemblyLinearVelocity.Y
	state.VerticalSpeed = verticalSpeed
	if verticalSpeed < -2 then
		state.HasFallen = true
	end

	local rootHeight = getRootHeight(state)
	-- The longer reach is only used to recognise very short ground contacts.
	local probe = RaycastUtils.ProbeGround(rootPart, rootHeight, 5, state.Params)
	local isGrounded = probe.IsGrounded and verticalSpeed < 5 and state.WallRun == nil and state.TreeHopEndsAt == nil

	if state.IsGrounded and not isGrounded then
		state.LeftGroundAt = now
	end
	state.IsGrounded = isGrounded
	if isGrounded then
		state.PlatformSpeed = if probe.Part ~= nil then probe.Part.AssemblyLinearVelocity.Magnitude else 0
	end

	if now < state.AirResetBlockedUntil then
		state.GroundedTime = 0
		return
	end
	if isGrounded then
		state.GroundedTime += deltaTime
		if state.GroundedTime >= MovementConfig.General.GroundConfirmationTime then
			confirmLanding(state)
		end
		return
	end
	state.GroundedTime = 0
	-- Jumping again right after touching the floor can be faster than the
	-- confirmation time. A fall that turns into rising close above walkable
	-- ground, without any approved air action, must have been a landing.
	if state.HasFallen and verticalSpeed > 15 and probe.Part ~= nil then
		confirmLanding(state)
	end
end

local function updateTimers(player: Player, state: CharacterState, deltaTime: number)
	local now = os.clock()
	if state.DashEndsAt ~= nil and now >= state.DashEndsAt then
		state.DashEndsAt = nil
	end
	if state.TreeHopEndsAt ~= nil and now >= state.TreeHopEndsAt then
		endTreeHop(state)
	end

	-- Safety net for a SprintStop that never arrived.
	if state.IsSprinting then
		state.StationaryTime = if isMoving(state) then 0 else state.StationaryTime + deltaTime
		if state.StationaryTime >= MovementConfig.Server.StationarySprintTimeout then
			state.IsSprinting = false
			notifyCancelled(player, state, "SprintStart", "NotMoving")
		end
	end
end

local function updateWallRun(player: Player, state: CharacterState)
	local session = state.WallRun
	if session == nil then
		return
	end
	local failure: Reason? = nil
	if os.clock() > session.EndsAt + MovementConfig.Network.LatencyAllowance then
		failure = "Expired" :: Reason
	else
		local contact = MovementValidator.FindWall(state.Record.RootPart, nil, state.Params)
		if contact == nil then
			session.MissedChecks += 1
			if session.MissedChecks >= 4 then
				failure = "InvalidWall" :: Reason
			end
		else
			session.MissedChecks = 0
			session.Part = contact.Part
		end
	end
	if failure ~= nil then
		endWallRun(state)
		notifyCancelled(player, state, "WallRunStart", failure)
	end
end

local function updateTraversal(player: Player, state: CharacterState)
	local humanoid = state.Record.Humanoid
	if (humanoid.Sit or humanoid.PlatformStand) and (state.WallRun ~= nil or state.TreeHopEndsAt ~= nil) then
		cancelActions(player, state, "ConflictingState")
	end
	updateWallRun(player, state)
end

-- Expected top speed right now, including every recently approved action.
local function getAllowance(
	playerState: PlayerState,
	state: CharacterState,
	now: number
): MovementValidator.MovementAllowance
	local general = MovementConfig.General
	local server = MovementConfig.Server
	local baseSpeed = if state.IsSprinting then general.SprintSpeed else general.WalkSpeed
	local horizontal = math.max(1, getSpeedMultiplier(playerState)) * baseSpeed
	local upward = server.MaximumUpwardSpeed
	for index = #state.Grants, 1, -1 do
		local grant = state.Grants[index]
		if grant.ExpiresAt <= now then
			table.remove(state.Grants, index)
		else
			horizontal = math.max(horizontal, grant.HorizontalSpeed)
			upward = math.max(upward, grant.UpwardSpeed)
		end
	end
	return {
		HorizontalSpeed = horizontal * server.SpeedToleranceMultiplier
			+ server.SpeedToleranceStuds
			+ state.PlatformSpeed,
		UpwardSpeed = upward + state.PlatformSpeed,
	}
end

-- Watches real movement. Only a clear, sustained excess is corrected, by
-- returning the character to its last plausible position. Nobody is punished.
local function observeMovement(playerState: PlayerState, state: CharacterState, deltaTime: number)
	local now = os.clock()
	local rootPart = state.Record.RootPart
	local humanoid = state.Record.Humanoid
	local position = rootPart.Position
	local lastPosition = state.LastPosition
	state.LastPosition = position

	local isExempt = now < state.ObservationPausedUntil
		or humanoid.Sit
		or humanoid.PlatformStand
		or rootPart.Anchored
	if lastPosition == nil or isExempt then
		state.HorizontalExcess = 0
		state.UpwardExcess = 0
		state.SafeFrame = rootPart.CFrame
		return
	end

	local allowance = getAllowance(playerState, state, now)
	local measured = MovementValidator.MeasureDisplacement(position - lastPosition, deltaTime, allowance)
	state.HorizontalExcess = math.max(0, state.HorizontalExcess + measured.HorizontalExcess)
	state.UpwardExcess = math.max(0, state.UpwardExcess + measured.UpwardExcess)

	local limit = MovementConfig.Server.MaximumExcessStuds
	if state.HorizontalExcess > limit or state.UpwardExcess > limit then
		local safeFrame = state.SafeFrame
		if safeFrame ~= nil then
			state.Record.Character:PivotTo(safeFrame)
			rootPart.AssemblyLinearVelocity = Vector3.zero
		end
		state.HorizontalExcess = 0
		state.UpwardExcess = 0
		state.LastPosition = nil
		-- Gives the client time to receive the corrected position.
		state.ObservationPausedUntil = now + 0.3
	elseif state.HorizontalExcess == 0 and state.UpwardExcess == 0 then
		state.SafeFrame = rootPart.CFrame
	end
end

local function onHeartbeat(deltaTime: number)
	local server = MovementConfig.Server
	groundTime += deltaTime
	traversalTime += deltaTime
	observationTime += deltaTime

	local groundElapsed = if groundTime >= 1 / server.GroundProbeRate then groundTime else nil
	local shouldCheckTraversal = traversalTime >= 1 / server.TraversalCheckRate
	local observationElapsed = if observationTime >= 1 / server.ObservationRate then observationTime else nil
	if groundElapsed ~= nil then
		groundTime = 0
	end
	if shouldCheckTraversal then
		traversalTime = 0
	end
	if observationElapsed ~= nil then
		observationTime = 0
	end

	for player, playerState in playerStates do
		local state = playerState.Current
		if state ~= nil and state.Record.IsAlive then
			if groundElapsed ~= nil then
				updateGround(state, groundElapsed)
				updateTimers(player, state, groundElapsed)
				updateDrains(player, state)
			end
			if shouldCheckTraversal then
				updateTraversal(player, state)
				replicateState(state)
			end
			if observationElapsed ~= nil then
				observeMovement(playerState, state, observationElapsed)
			end
		end
	end
end

------------------------------------------------------------------------------
-- Character lifecycle
------------------------------------------------------------------------------

local function createCharacterState(record: CharacterRecord): CharacterState
	return {
		Record = record,
		Params = RaycastUtils.CreateCharacterParams(record.Character, record.RootPart),
		Cooldowns = CooldownUtils.CreateTracker(),
		IsSprinting = false,
		StationaryTime = 0,
		DashEndsAt = nil,
		WallRun = nil,
		WallRunEndedAt = -math.huge,
		TreeHopEndsAt = nil,
		TreeHopEndedAt = -math.huge,
		TreeHopChain = 0,
		IsStunned = false,
		IsBlocking = false,
		IsAttacking = false,
		IsMovementLocked = false,
		IsGrounded = false,
		GroundedTime = 0,
		LeftGroundAt = -math.huge,
		VerticalSpeed = 0,
		HasFallen = false,
		AirJumpsUsed = 0,
		AirDashesUsed = 0,
		AirResetBlockedUntil = 0,
		PlatformSpeed = 0,
		LastPosition = nil,
		SafeFrame = nil,
		HorizontalExcess = 0,
		UpwardExcess = 0,
		Grants = {},
		ObservationPausedUntil = os.clock() + MovementConfig.Server.TeleportGracePeriod,
	}
end

local function onCharacterReady(player: Player, record: CharacterRecord)
	local playerState = playerStates[player]
	if playerState == nil then
		return
	end
	playerState.Current = createCharacterState(record)
	table.clear(playerState.SpeedModifiers)
	ResourceService.ResetResources(player)
end

local function onCharacterDied(player: Player, record: CharacterRecord)
	local playerState = playerStates[player]
	local state = if playerState ~= nil then playerState.Current else nil
	if state ~= nil and state.Record == record then
		cancelActions(player, state, "Dead")
	end
end

local function onCharacterRemoved(player: Player, record: CharacterRecord)
	local playerState = playerStates[player]
	local state = if playerState ~= nil then playerState.Current else nil
	if playerState ~= nil and state ~= nil and state.Record == record then
		playerState.Current = nil
		ResourceService.SetStaminaDrain(player, DRAIN_SPRINT, 0)
		ResourceService.SetStaminaDrain(player, DRAIN_WALL_RUN, 0)
	end
end

function MovementService.AddPlayer(player: Player)
	if playerStates[player] == nil then
		playerStates[player] = {
			Current = nil,
			LastRequestId = 0,
			Queue = {},
			IsQueueWaiting = false,
			SpeedModifiers = {},
		}
	end
end

function MovementService.RemovePlayer(player: Player)
	playerStates[player] = nil
	RateLimiter.RemovePlayer(player)
end

function MovementService.Start()
	if isStarted then
		return
	end
	isStarted = true
	CharacterService.CharacterReady.Connect(onCharacterReady)
	CharacterService.CharacterDied.Connect(onCharacterDied)
	CharacterService.CharacterRemoved.Connect(onCharacterRemoved)
	ResourceService.ExhaustionChanged.Connect(function(player: Player, isExhausted: boolean)
		local playerState = playerStates[player]
		local state = if playerState ~= nil then playerState.Current else nil
		if state == nil or not isExhausted then
			return
		end
		if state.IsSprinting then
			state.IsSprinting = false
			notifyCancelled(player, state, "SprintStart", "Exhausted")
		end
		if state.WallRun ~= nil then
			endWallRun(state)
			notifyCancelled(player, state, "WallRunStart", "Exhausted")
		end
		updateDrains(player, state)
	end)
	requestRemote.OnServerEvent:Connect(onRequest)
	RunService.Heartbeat:Connect(onHeartbeat)
end

------------------------------------------------------------------------------
-- Interface for other server systems (combat, travel, equipment)
-- Ownership: only server code may call these methods. The results reach the
-- client through the character attributes in AttributeNames.Character.
------------------------------------------------------------------------------

local function getCurrent(player: Player): CharacterState?
	local playerState = playerStates[player]
	return if playerState ~= nil then playerState.Current else nil
end

function MovementService.SetMovementLocked(player: Player, isLocked: boolean)
	local state = getCurrent(player)
	if state ~= nil then
		state.IsMovementLocked = isLocked
		if isLocked then
			cancelActions(player, state, "MovementLocked")
		end
		replicateState(state)
	end
end

function MovementService.SetStunned(player: Player, isStunned: boolean)
	local state = getCurrent(player)
	if state ~= nil then
		state.IsStunned = isStunned
		if isStunned then
			cancelActions(player, state, "Stunned")
		end
		replicateState(state)
	end
end

function MovementService.SetBlocking(player: Player, isBlocking: boolean)
	local state = getCurrent(player)
	if state ~= nil then
		state.IsBlocking = isBlocking
		replicateState(state)
	end
end

function MovementService.SetAttacking(player: Player, isAttacking: boolean)
	local state = getCurrent(player)
	if state ~= nil then
		state.IsAttacking = isAttacking
		replicateState(state)
	end
end

local function applySpeedModifiers(player: Player, playerState: PlayerState)
	local state = getCurrent(player)
	if state ~= nil then
		setAttribute(
			state.Record.Character,
			AttributeNames.Character.SpeedMultiplier,
			getSpeedMultiplier(playerState)
		)
	end
end

-- Multiplies walking and sprinting speed. 0.5 = half speed, 1.2 = 20% faster.
function MovementService.AddSpeedModifier(player: Player, modifierId: string, multiplier: number)
	local playerState = playerStates[player]
	if playerState ~= nil and MathUtils.IsFiniteNumber(multiplier) and multiplier >= 0 then
		playerState.SpeedModifiers[modifierId] = multiplier
		applySpeedModifiers(player, playerState)
	end
end

function MovementService.RemoveSpeedModifier(player: Player, modifierId: string)
	local playerState = playerStates[player]
	if playerState ~= nil then
		playerState.SpeedModifiers[modifierId] = nil
		applySpeedModifiers(player, playerState)
	end
end

function MovementService.CancelActiveMovement(player: Player)
	local state = getCurrent(player)
	if state ~= nil then
		cancelActions(player, state, "ConflictingState")
	end
end

function MovementService.CanPerformAction(player: Player, action: ActionName): (boolean, Reason)
	local state = getCurrent(player)
	if state == nil then
		return false, "NoCharacter"
	end
	local restriction: Reason? = getRestriction(state)
	if restriction ~= nil then
		return false, restriction
	elseif hasConflict(state, action) then
		return false, "ConflictingState"
	end
	return true, "Accepted"
end

function MovementService.GetMovementState(player: Player): MovementStateName
	local state = getCurrent(player)
	return if state ~= nil then resolveState(state) else StateNames.Names.Disabled
end

-- Call before knockback or launches, so the fast movement is not corrected.
function MovementService.AuthorizeMovement(
	player: Player,
	horizontalSpeed: number,
	upwardSpeed: number,
	duration: number
)
	local state = getCurrent(player)
	if state ~= nil then
		addGrant(state, horizontalSpeed, upwardSpeed, duration)
	end
end

-- Moves a character with permission, for example to a checkpoint.
function MovementService.TeleportCharacter(player: Player, destination: CFrame)
	local state = getCurrent(player)
	if state ~= nil and Players:FindFirstChild(player.Name) ~= nil then
		cancelActions(player, state, "ConflictingState")
		state.ObservationPausedUntil = os.clock() + MovementConfig.Server.TeleportGracePeriod
		state.LastPosition = nil
		state.Record.RootPart.AssemblyLinearVelocity = Vector3.zero
		state.Record.Character:PivotTo(destination)
	end
end

return table.freeze(MovementService)
]==] },
{ Number = 24, Class = "Script", Path = "ServerScriptService/HuntersHorizon/ServerBootstrap", Source = [==[
--!strict
-- ServerBootstrap: starts every server system once, in a fixed order.

local Players = game:GetService("Players")

local STARTED_ATTRIBUTE = "HuntersHorizonStarted"

local function fail(stage: string, message: unknown)
	warn(
		string.format(
			"[HuntersHorizon] The server could not start (%s): %s\nRun the final activation command again to check the installation.",
			stage,
			tostring(message)
		)
	)
end

local function start(): boolean
	local services = script.Parent.Services
	local CharacterService = require(services.CharacterService)
	local ResourceService = require(services.ResourceService)
	local MovementService = require(services.MovementService)

	-- Order matters: movement listens to characters and spends resources.
	ResourceService.Start()
	MovementService.Start()

	local function addPlayer(player: Player)
		ResourceService.AddPlayer(player)
		MovementService.AddPlayer(player)
		-- Last, because an existing character is registered immediately.
		CharacterService.AddPlayer(player)
	end

	local function removePlayer(player: Player)
		CharacterService.RemovePlayer(player)
		MovementService.RemovePlayer(player)
		ResourceService.RemovePlayer(player)
	end

	Players.PlayerAdded:Connect(addPlayer)
	Players.PlayerRemoving:Connect(removePlayer)
	for _, player in Players:GetPlayers() do
		addPlayer(player)
	end
	return true
end

if script:GetAttribute(STARTED_ATTRIBUTE) == true then
	fail("startup", "ServerBootstrap is running twice. Delete the extra copy.")
else
	script:SetAttribute(STARTED_ATTRIBUTE, true)
	local success, message = pcall(start)
	if success then
		print("[HuntersHorizon] Server ready.")
	else
		fail("startup", message)
	end
end
]==] },
{ Number = 25, Class = "Script", Path = "ServerScriptService/HuntersHorizon/Testing/MovementTestSetup", Source = [==[
--!strict
-- MovementTestSetup: builds the movement test course in Roblox Studio.
-- Everything visible is a copy of the seven imported Blender models. The
-- script only adds invisible helpers: colliders, triggers, markers, a spawn.
--
-- Course coordinates used below: right (+X), up (+Y) and forward (-Z), in
-- studs, starting at the top center of the spawn platform.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local AttributeNames = require(Shared.Constants.AttributeNames)
local HUDConfig = require(Shared.Config.HUDConfig)
local ResourceConfig = require(Shared.Config.ResourceConfig)
local TagNames = require(Shared.Constants.TagNames)
local TargetUtils = require(Shared.Utilities.TargetUtils)
local TestingConfig = require(Shared.Config.TestingConfig)

local services = script.Parent.Parent.Services
local MovementService = require(services.MovementService)
local ResourceService = require(services.ResourceService)

type Template = {
	Model: Model,
	-- World-aligned center of the template and its pivot relative to it.
	PivotOffset: CFrame,
	Size: Vector3,
}

type PlayerHandler = (player: Player) -> ()

type TargetSetup = {
	Name: string,
	Position: Vector3,
	IsNear: boolean,
	Model: Model?,
}

local GENERATED_NAME = "GeneratedCourse"
local TEMPLATE_PATH = "ServerStorage > HuntersHorizon > BlenderAssets > Testing"
local PAD_COOLDOWN = 1.5
local RECOVERY_INTERVAL = 0.25
local TRIPWIRE_INTERVAL = 0.05
local STUD = Vector3.one

local names = TestingConfig.Templates
local course = TestingConfig.Course
local startTop = TestingConfig.Origin + Vector3.yAxis

local templates: { [string]: Template } = {}
local checkpoints: { CFrame } = {}
local lastCheckpoint: { [Player]: CFrame } = {}
local targets: { TargetSetup } = {}

------------------------------------------------------------------------------
-- Templates
------------------------------------------------------------------------------

local function getMeshParts(model: Instance): { MeshPart }
	local meshParts: { MeshPart } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("MeshPart") then
			table.insert(meshParts, descendant)
		end
	end
	return meshParts
end

-- Center and size of a model, measured along the world axes. The result does
-- not depend on how the importer rotated the individual meshes.
local function measure(model: Model): (Vector3, Vector3)
	local low = Vector3.one * math.huge
	local high = -low
	for _, part in getMeshParts(model) do
		local half = part.Size / 2
		local frame = part.CFrame
		local x = frame.XVector:Abs() * half.X
		local y = frame.YVector:Abs() * half.Y
		local z = frame.ZVector:Abs() * half.Z
		local extent = x + y + z
		low = low:Min(part.Position - extent)
		high = high:Max(part.Position + extent)
	end
	return (low + high) / 2, high - low
end

local function applyStyle(part: MeshPart)
	local styles = TestingConfig.PartStyles
	local hasOwnLook = part.TextureID ~= "" or part:FindFirstChildOfClass("SurfaceAppearance") ~= nil
	-- Studio may add an ending such as ".001" to a mesh name.
	local style: TestingConfig.PartStyle? = styles[part.Name]
		or styles[string.match(part.Name, "^[%w_]+") or part.Name]
	if style ~= nil and not hasOwnLook then
		part.Color = style.Color
		part.Material = style.Material
	end
end

-- Uniformly corrects a wrong import scale, for example centimeters.
local function correctScale(name: string, model: Model)
	local wanted: Vector3? = TestingConfig.TemplateSizes[name]
	local _, size = measure(model)
	if wanted == nil or size.X <= 0 or size.Y <= 0 or size.Z <= 0 then
		return
	end
	local ratio = size / wanted
	local average = (ratio.X + ratio.Y + ratio.Z) / 3
	local deviation = (ratio / average - Vector3.one):Abs()
	local isDistorted = math.max(deviation.X, deviation.Y, deviation.Z) > TestingConfig.SizeTolerance
	if isDistorted then
		warn(
			string.format(
				"[HuntersHorizon] %s measures %.1f x %.1f x %.1f studs, but should be %.1f x %.1f x %.1f. Import it again.",
				name, size.X, size.Y, size.Z, wanted.X, wanted.Y, wanted.Z
			)
		)
	elseif math.abs(average - 1) > TestingConfig.SizeTolerance then
		model:ScaleTo(model:GetScale() / average)
		warn(
			string.format(
				"[HuntersHorizon] %s was imported %.3f times too large. The test course corrects this automatically.",
				name, average
			)
		)
	end
end

local function loadTemplate(folder: Instance?, name: string): string?
	local source = if folder ~= nil then folder:FindFirstChild(name) else nil
	if source == nil then
		return name .. " (not found)"
	elseif not source:IsA("Model") then
		return name .. " (is a " .. source.ClassName .. ", run the normalization command)"
	elseif #getMeshParts(source) == 0 then
		return name .. " (contains no MeshPart)"
	end

	local model = source:Clone()
	for _, part in getMeshParts(model) do
		part.Anchored = true
		applyStyle(part)
	end
	correctScale(name, model)
	local center, size = measure(model)
	templates[name] = {
		Model = model,
		PivotOffset = CFrame.new(center):ToObjectSpace(model:GetPivot()),
		Size = size,
	}
	return nil
end

-- Returns false when the course cannot be built at all.
local function loadTemplates(): boolean
	local root = ServerStorage:FindFirstChild("HuntersHorizon")
	local assets = if root ~= nil then root:FindFirstChild("BlenderAssets") else nil
	local folder = if assets ~= nil then assets:FindFirstChild("Testing") else nil
	local problems: { string } = {}
	local allNames: { string } =
		{ names.Platform, names.Wall, names.Tree, names.Branch, names.Target, names.Arch, names.Rock }
	for _, name in allNames do
		local problem = loadTemplate(folder, name)
		if problem ~= nil then
			table.insert(problems, problem)
		end
	end
	if #problems == 0 then
		return true
	end
	table.sort(problems)
	warn(
		"[HuntersHorizon] Missing Blender models:\n    "
			.. table.concat(problems, "\n    ")
			.. "\nImport them with the 3D Importer and move them to "
			.. TEMPLATE_PATH
			.. ". Movement, camera and interface keep working without them."
	)
	return templates[names.Platform] ~= nil
end

------------------------------------------------------------------------------
-- Building blocks
------------------------------------------------------------------------------

local function createFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing ~= nil then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local testingRoot: Instance = Workspace:FindFirstChild("Testing") or Workspace
local courseFolder: Folder
local targetFolder: Folder

-- Converts course coordinates into a world position.
local function at(right: number, up: number, forward: number): Vector3
	return startTop + Vector3.new(right, up, -forward)
end

-- Copies a Blender model so that its bounding box is centered on `frame`.
local function placeModel(name: string, frame: CFrame, scale: number, parent: Instance): Model?
	local template = templates[name]
	if template == nil then
		return nil
	end
	local model = template.Model:Clone()
	model:ScaleTo(model:GetScale() * scale)
	model:PivotTo(frame * CFrame.new(template.PivotOffset.Position * scale) * template.PivotOffset.Rotation)
	-- All meshes of one model arrive on the client together.
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model.Parent = parent
	return model
end

local function createInvisiblePart(name: string, frame: CFrame, size: Vector3, canCollide: boolean): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = canCollide
	part.CanQuery = canCollide
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = frame
	part.Material = Enum.Material.Slate
	part.Size = size
	part.Transparency = 1
	part.Parent = courseFolder
	return part
end

-- A platform. `top` is the center of its walking surface.
local function placePlatform(top: Vector3, scale: number, isCheckpoint: boolean)
	local size = TestingConfig.TemplateSizes.HH_TestPlatform * scale
	local frame = CFrame.new(top - Vector3.yAxis * (size.Y / 2))
	placeModel(names.Platform, frame, scale, courseFolder)
	createInvisiblePart("PlatformCollider", frame, size, true)
	if isCheckpoint then
		table.insert(checkpoints, CFrame.new(top))
	end
end

-- A wall. Without rotation its large faces look along the X axis.
local function placeWall(center: Vector3, rotationDegrees: number, scale: number, isRunnable: boolean)
	local frame = CFrame.new(center) * CFrame.Angles(0, math.rad(rotationDegrees), 0)
	local model = placeModel(names.Wall, frame, scale, courseFolder)
	if model == nil then
		return
	end
	local size = TestingConfig.TemplateSizes.HH_TestWall * scale
	local collider = createInvisiblePart("WallCollider", frame, size, true)
	if isRunnable then
		CollectionService:AddTag(collider, TagNames.WallRunnable)
		for _, part in getMeshParts(model) do
			CollectionService:AddTag(part, TagNames.WallRunnable)
		end
	end
end

local function createLabel(position: Vector3, title: string, subtitle: string)
	local anchor = createInvisiblePart("Marker", CFrame.new(position), STUD, false)
	local gui = Instance.new("BillboardGui")
	gui.Name = "MarkerGui"
	gui.Adornee = anchor
	gui.LightInfluence = 0
	gui.MaxDistance = 130
	gui.Size = UDim2.fromScale(9, 2.6)

	local function addText(text: string, height: number, offset: number, color: Color3)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Font = HUDConfig.Fonts.Bold
		label.Position = UDim2.fromScale(0, offset)
		label.Size = UDim2.fromScale(1, height)
		label.Text = text
		label.TextColor3 = color
		label.TextScaled = true
		label.TextStrokeColor3 = HUDConfig.Colors.Background
		label.TextStrokeTransparency = 0.3
		label.Parent = gui
	end
	addText(title, 0.55, 0, HUDConfig.Colors.GoldAccent)
	if subtitle ~= "" then
		addText(subtitle, 0.38, 0.58, HUDConfig.Colors.PrimaryText)
	end
	gui.Parent = anchor
end

-- Invisible trigger. The handler runs at most once per cooldown and player.
local function createTrigger(position: Vector3, size: Vector3, handler: PlayerHandler)
	local trigger = createInvisiblePart("Trigger", CFrame.new(position), size, false)
	trigger.CanTouch = true
	local readyAt: { [Player]: number } = {}
	trigger.Touched:Connect(function(part: BasePart)
		local character = part:FindFirstAncestorOfClass("Model")
		local player = if character ~= nil then Players:GetPlayerFromCharacter(character) else nil
		if player == nil or os.clock() < (readyAt[player] or 0) then
			return
		end
		readyAt[player] = os.clock() + PAD_COOLDOWN
		handler(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		readyAt[player] = nil
	end)
end

-- A small platform that does something when a player steps on it.
local function placePad(top: Vector3, title: string, subtitle: string, handler: PlayerHandler)
	placePlatform(top + Vector3.yAxis * 0.3, 0.25, false)
	createTrigger(top + Vector3.yAxis * 2, Vector3.new(4, 3.6, 4), handler)
	createLabel(top + Vector3.yAxis * 8, title, subtitle)
end

-- An arch to walk through. `ground` is the center between its posts.
local function placeArch(ground: Vector3)
	local size = TestingConfig.TemplateSizes.HH_TestArch
	local center = ground + Vector3.yAxis * (size.Y / 2)
	local model = placeModel(names.Arch, CFrame.new(center), 1, courseFolder)
	if model == nil then
		return
	end
	-- Two simple colliders keep the opening free.
	for _, part in getMeshParts(model) do
		part.CanCollide = false
		part.CanQuery = false
	end
	local postSize = Vector3.new(2, size.Y, size.Z * 0.8)
	for _, side in { -1, 1 } do
		local offset = Vector3.new(side * (size.X / 2 - 1.6), 0, 0)
		createInvisiblePart("ArchCollider", CFrame.new(center + offset), postSize, true)
	end
end

------------------------------------------------------------------------------
-- Trees
------------------------------------------------------------------------------

local function placeTree(base: Vector3)
	local model = placeModel(
		names.Tree,
		CFrame.new(base + Vector3.yAxis * (TestingConfig.TemplateSizes.HH_TestTree.Y / 2)),
		1,
		courseFolder
	)
	if model == nil then
		return
	end
	-- Leaves, roots and bark never block movement, rays or the camera. One
	-- simple invisible trunk does, so the automatic collision shape of the
	-- imported mesh cannot get in the way of a hop.
	for _, part in getMeshParts(model) do
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
	end
	local width = TestingConfig.TreeTrunkRadius * 1.8
	local height = TestingConfig.TreeBranchHeight + 7
	createInvisiblePart(
		"TrunkCollider",
		CFrame.new(base + Vector3.yAxis * (height / 2)),
		Vector3.new(width, height, width),
		true
	)
end

-- A branch that grows out of the trunk above `base` toward `direction`.
-- Returns everything that belongs to it, so that a test can remove it.
local function placeBranch(base: Vector3, direction: Vector3): { Instance }
	local size = TestingConfig.TemplateSizes.HH_TestBranch
	-- The branch starts slightly inside the trunk, so no gap is visible.
	local distance = TestingConfig.TreeTrunkRadius - 0.8 + size.X / 2
	local surface = base + Vector3.yAxis * TestingConfig.TreeBranchHeight + direction * distance
	-- The Blender branch points along its own +X axis.
	local rotation = CFrame.fromMatrix(Vector3.zero, direction, Vector3.yAxis)
	local frame = rotation + (surface - Vector3.yAxis * (size.Y / 2))
	local model = placeModel(names.Branch, frame, 1, courseFolder)
	if model == nil then
		return {}
	end
	local colliderFrame = rotation + (surface - Vector3.yAxis * 0.3)
	local collider = createInvisiblePart("BranchCollider", colliderFrame, Vector3.new(size.X - 1, 0.6, size.Z - 0.8), true)

	-- The landing point: a tagged attachment on the walking surface.
	local node = Instance.new("Attachment")
	node.Name = "TreeHopNode"
	node.Parent = collider
	node.WorldPosition = surface + direction * 1.5
	CollectionService:AddTag(node, TagNames.TreeHopNode)
	return { model, collider }
end

------------------------------------------------------------------------------
-- Lock-on targets
------------------------------------------------------------------------------

local function spawnTarget(setup: TargetSetup)
	local size = TestingConfig.TemplateSizes.HH_TestTarget
	-- The painted side of the Blender target looks along its own -Z axis.
	local center = setup.Position + Vector3.yAxis * (size.Y / 2)
	local lookPoint = Vector3.new(startTop.X, center.Y, startTop.Z)
	local model = placeModel(names.Target, CFrame.lookAt(center, lookPoint), 1, targetFolder)
	if model == nil then
		return
	end
	local rootPart = getMeshParts(model)[1]
	model.Name = setup.Name
	model.PrimaryPart = rootPart

	local aim = Instance.new("Attachment")
	aim.Name = TargetUtils.AimAttachmentName
	aim.Parent = rootPart
	aim.WorldPosition = setup.Position + Vector3.yAxis * (size.Y * 0.67)

	model:SetAttribute(AttributeNames.Target.DisplayName, setup.Name)
	model:SetAttribute(AttributeNames.Target.MaxHealth, 100)
	model:SetAttribute(AttributeNames.Target.Health, 100)
	CollectionService:AddTag(model, TagNames.LockOnTarget)
	setup.Model = model
end

-- Removes a target and brings it back after a while.
local function removeTarget(setup: TargetSetup, delayTime: number)
	local model = setup.Model
	if model == nil then
		return
	end
	setup.Model = nil
	task.delay(delayTime, function()
		model:Destroy()
	end)
	task.delay(delayTime + course.TargetRespawnTime, function()
		if targetFolder.Parent ~= nil and setup.Model == nil then
			spawnTarget(setup)
		end
	end)
end

local function hitNearTargets()
	for _, setup in targets do
		local model = setup.Model
		if model == nil or not setup.IsNear then
			continue
		end
		local value: unknown = model:GetAttribute(AttributeNames.Target.Health)
		local health = math.max(0, (if type(value) == "number" then value else 0) - 50)
		model:SetAttribute(AttributeNames.Target.Health, health)
		if health <= 0 then
			removeTarget(setup, 1)
		end
	end
end

local function buildTargetRange()
	placePlatform(at(-20, 0, 0), 1, false)
	placePlatform(at(-40, 0, 0), 1, false)
	-- Directions seen from the spawn platform, in degrees away from -X.
	local angles = { 20, -2, 4 }
	local labels = { "Near Target", "Middle Target", "Far Target" }
	for index, distance in course.NearTargetDistances do
		local angle = math.rad(angles[index] or 0)
		table.insert(targets, {
			Name = labels[index] or "Target",
			Position = at(-math.cos(angle) * distance, 0, math.sin(angle) * distance),
			IsNear = true,
			Model = nil,
		})
	end
	-- Behind this rock the targets are hidden.
	placeModel(
		names.Rock,
		CFrame.new(at(-13, TestingConfig.TemplateSizes.HH_TestRock.Y * 1.3 / 2 - 0.3, -7)),
		1.3,
		courseFolder
	)
	createLabel(at(-13, 12, -7), "HIDE HERE", "locked target is lost")

	local farAngle = math.rad(8)
	local far = course.FarTargetDistance
	local farPosition = at(-math.cos(farAngle) * far, 0, math.sin(farAngle) * far)
	placePlatform(farPosition, 1, false)
	table.insert(targets, { Name = "Distant Target", Position = farPosition, IsNear = false, Model = nil })
	for _, setup in targets do
		spawnTarget(setup)
	end
end

------------------------------------------------------------------------------
-- Test pads
------------------------------------------------------------------------------

local function getHumanoid(player: Player): Humanoid?
	local character = player.Character
	return if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil
end

local function buildTestPads()
	for index = 1, 3 do
		placePlatform(at(index * 20, 0, 0), 1, false)
	end
	placePad(at(16, 0, -6), "HIT TARGETS", "twice = defeated", function()
		hitNearTargets()
	end)
	placePad(at(16, 0, 6), "REMOVE TARGETS", "they return later", function()
		for _, setup in targets do
			if setup.IsNear then
				removeTarget(setup, 0)
			end
		end
	end)
	placePad(at(26, 0, -6), "DAMAGE", "-20 health", function(player: Player)
		local humanoid = getHumanoid(player)
		if humanoid ~= nil then
			humanoid:TakeDamage(20)
		end
	end)
	placePad(at(26, 0, 6), "HEAL", "full health", function(player: Player)
		local humanoid = getHumanoid(player)
		if humanoid ~= nil and humanoid.Health > 0 then
			humanoid.Health = humanoid.MaxHealth
		end
	end)
	placePad(at(36, 0, -6), "STUN", "2 seconds", function(player: Player)
		MovementService.SetStunned(player, true)
		task.delay(2, MovementService.SetStunned, player, false)
	end)
	placePad(at(36, 0, 6), "SLOW", "4 seconds", function(player: Player)
		MovementService.AddSpeedModifier(player, "TestPad", 0.5)
		task.delay(4, MovementService.RemoveSpeedModifier, player, "TestPad")
	end)
	placePad(at(46, 0, -6), "LOCK MOVEMENT", "2 seconds", function(player: Player)
		MovementService.SetMovementLocked(player, true)
		task.delay(2, MovementService.SetMovementLocked, player, false)
	end)
	placePad(at(46, 0, 6), "DRAIN STAMINA", "10 are left", function(player: Player)
		local excess = ResourceService.GetStamina(player) - 10
		if excess > 0 then
			ResourceService.TrySpendStamina(player, excess)
		end
	end)
	placePad(at(56, 0, -6), "MORE STAMINA", "150 / normal", function(player: Player)
		local normal = ResourceConfig.Stamina.MaxStamina
		local isRaised = ResourceService.GetMaxStamina(player) > normal
		ResourceService.SetMaxStamina(player, if isRaised then normal else normal * 1.5)
		ResourceService.RestoreStamina(player, normal * 1.5)
	end)
	placePad(at(56, 0, 6), "NEW CHARACTER", "replaces yours", function(player: Player)
		player:LoadCharacterAsync()
	end)

	-- A wall without the WallRunnable tag.
	placeWall(at(48, 8, -11), 90, 1, false)
	createLabel(at(48, 15, -9), "UNTAGGED WALL", "wall-run must not start")
end

-- One tree with a blocked branch and one with a branch that breaks away.
local function buildTreeHopTests()
	-- The tree stands lower, so its branches are one hop above the players.
	local base = at(100, course.TreeHopRise - TestingConfig.TreeBranchHeight, 0)
	placePlatform(at(80, 0, 0), 1, false)
	placePlatform(base, 1, false)
	placeTree(base)

	local backward = Vector3.zAxis
	placeBranch(base, backward)
	placePlatform(base + backward * 8 + Vector3.yAxis * (TestingConfig.TreeBranchHeight + 4), 0.4, false)
	createLabel(base + backward * 9 + Vector3.yAxis * 19, "BLOCKED BRANCH", "must not be marked")

	local forward = -Vector3.zAxis
	createLabel(base + forward * 9 + Vector3.yAxis * 19, "BREAKING BRANCH", "disappears in flight")
	local parts = placeBranch(base, forward)
	local landing = base + forward * 8 + Vector3.yAxis * TestingConfig.TreeBranchHeight
	local elapsed = 0
	local isBroken = false
	RunService.Heartbeat:Connect(function(deltaTime: number)
		elapsed += deltaTime
		if isBroken or elapsed < TRIPWIRE_INTERVAL or #parts == 0 then
			return
		end
		elapsed = 0
		for _, player in Players:GetPlayers() do
			local character = player.Character
			if character == nil or character:GetAttribute(AttributeNames.Character.IsTreeHopping) ~= true then
				continue
			end
			if (character:GetPivot().Position - landing).Magnitude > 40 then
				continue
			end
			isBroken = true
			-- Break in the middle of the flight.
			task.delay(0.15, function()
				for _, instance in parts do
					instance:Destroy()
				end
			end)
			task.delay(3, function()
				if courseFolder.Parent ~= nil then
					parts = placeBranch(base, forward)
					isBroken = false
				end
			end)
			return
		end
	end)
end

------------------------------------------------------------------------------
-- Main course
------------------------------------------------------------------------------

local function buildCourse()
	local platformLength = TestingConfig.TemplateSizes.HH_TestPlatform.Z
	local half = platformLength / 2

	-- 1. Spawn platform and sprint lane.
	placePlatform(at(0, 0, 0), 1, true)
	placeArch(at(0, 0, 13))
	createLabel(at(0, 18, 13), "SPRINT", "hold Shift")
	local laneSections = math.ceil(course.SprintLaneLength / platformLength)
	for index = 1, laneSections do
		placePlatform(at(0, 0, index * platformLength), 1, index % 2 == 0)
	end
	for distance = 0, course.SprintLaneLength, course.DistanceMarkerSpacing do
		createLabel(at(7, 3, half + distance), tostring(distance), "studs")
	end
	-- A long runnable wall beside the lane shows the maximum wall-run time.
	placeWall(at(-11, 8, 45), 0, 1, true)
	placeWall(at(-11, 8, 85), 0, 1, true)
	createLabel(at(-8, 14, 40), "PRACTICE WALL", "jump, then hold jump")
	local forward = half + laneSections * platformLength

	-- 2. Too high for one jump (6.4 studs), reachable with a double jump.
	local up = course.DoubleJumpHeight
	forward += 1 + half
	placePlatform(at(0, up, forward), 1, true)
	createLabel(at(0, up + 7, forward - half), "DOUBLE JUMP", "jump again in the air")
	forward += half

	-- 3. Gap below a low roof: jumps stay too short, an air dash is needed.
	local gap = course.DashGap
	placePlatform(at(0, up + 9.5, forward + gap / 2), 1, false)
	createLabel(at(0, up + 4, forward + gap / 2), "AIR DASH", "low roof: dash across")
	forward += gap + half
	placePlatform(at(0, up, forward), 1, true)
	forward += platformLength

	-- 4. Very thin obstacle: a dash must stop in front of it.
	placePlatform(at(0, up, forward), 1, false)
	placeWall(at(0, up + 3, forward), 90, 0.3, false)
	createLabel(at(0, up + 9, forward), "THIN WALL", "dash into it, then walk around")
	forward += half

	-- 5. and 6. One corridor with the wall on the left, one on the right.
	local length = course.WallRunLength
	for _, side in { -1, 1 } do
		placeWall(at(side * 5, up + 6, forward + length / 2), 0, 1, true)
		createLabel(
			at(0, up + 8, forward + 4),
			if side < 0 then "WALL RUN LEFT" else "WALL RUN RIGHT",
			"sprint, jump, hold jump"
		)
		forward += length
		up -= 3
		placePlatform(at(0, up, forward + half), 1, true)
		forward += platformLength
	end

	-- 7. The next platform is higher and to the side: a wall jump is needed.
	placeWall(at(-5, up + 6, forward + length / 2), 0, 1, true)
	createLabel(at(0, up + 9, forward + 4), "WALL JUMP", "release and press jump again")
	local right = 12
	up += 4
	forward += 26 + half
	placePlatform(at(right, up, forward), 1, true)
	forward += half

	-- 8. Five trees. Every branch is a little higher than the one before.
	createLabel(at(right, up + 9, forward - 2), "TREE HOP", "look at the gold diamond")
	forward += 12
	for index = 1, 5 do
		up += course.TreeHopRise
		local side = if index % 2 == 1 then -1 else 1
		local base = at(right + side * 8.3, up - TestingConfig.TreeBranchHeight, forward)
		placePlatform(base, 0.6, false)
		placeTree(base)
		placeBranch(base, Vector3.xAxis * -side)
		if index < 5 then
			forward += course.TreeHopSpacing
		end
	end

	-- 9. Finish.
	up -= 4
	forward += 8 + half
	placePlatform(at(right, up, forward), 1, true)
	placeArch(at(right, up, forward))
	createLabel(at(right, up + TestingConfig.TemplateSizes.HH_TestArch.Y + 2, forward), "FINISH", "well done, hunter!")
	placePad(at(right, up, forward + 6), "BACK TO START", "", function(player: Player)
		lastCheckpoint[player] = nil
		MovementService.TeleportCharacter(player, CFrame.new(startTop + Vector3.yAxis * 4))
	end)
end

------------------------------------------------------------------------------
-- Spawning and fall recovery
------------------------------------------------------------------------------

local function moveToCheckpoint(player: Player)
	local checkpoint = lastCheckpoint[player] or CFrame.new(startTop)
	MovementService.TeleportCharacter(player, checkpoint + Vector3.yAxis * 4)
end

local function buildSpawn()
	local spawnFolder = createFolder(testingRoot:FindFirstChild("TestSpawnPoints") or courseFolder, GENERATED_NAME)
	local spawnLocation = Instance.new("SpawnLocation")
	spawnLocation.Name = "CourseSpawn"
	spawnLocation.Anchored = true
	spawnLocation.CanCollide = false
	spawnLocation.CanQuery = false
	spawnLocation.CanTouch = false
	spawnLocation.CFrame = CFrame.new(startTop + Vector3.yAxis * 0.5)
	spawnLocation.Duration = 0
	spawnLocation.Neutral = true
	spawnLocation.Size = Vector3.new(6, 1, 6)
	spawnLocation.Transparency = 1
	spawnLocation.Parent = spawnFolder

	local function addPlayer(player: Player)
		player.RespawnLocation = spawnLocation
		player.CharacterAdded:Connect(function(character: Model)
			-- The very first character may appear before the course exists.
			task.delay(0.5, function()
				if player.Character == character and (character:GetPivot().Position - startTop).Magnitude > 60 then
					moveToCheckpoint(player)
				end
			end)
		end)
		if player.Character ~= nil then
			task.delay(0.5, moveToCheckpoint, player)
		end
	end
	Players.PlayerAdded:Connect(addPlayer)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastCheckpoint[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		addPlayer(player)
	end
end

local function startFallRecovery()
	local elapsed = 0
	local lowestAllowed = startTop.Y - course.RecoveryDepth
	RunService.Heartbeat:Connect(function(deltaTime: number)
		elapsed += deltaTime
		if elapsed < RECOVERY_INTERVAL then
			return
		end
		elapsed = 0
		for _, player in Players:GetPlayers() do
			local humanoid = getHumanoid(player)
			local character = player.Character
			if humanoid == nil or character == nil or humanoid.Health <= 0 then
				continue
			end
			local position = character:GetPivot().Position
			if position.Y < lowestAllowed then
				moveToCheckpoint(player)
				continue
			end
			for _, checkpoint in checkpoints do
				local offset = position - checkpoint.Position
				local isInside = math.abs(offset.X) < 9 and math.abs(offset.Z) < 9
				if isInside and offset.Y > 0 and offset.Y < 7 then
					lastCheckpoint[player] = checkpoint
				end
			end
		end
	end)
end

local function build()
	if not loadTemplates() then
		return
	end
	courseFolder = createFolder(testingRoot:FindFirstChild("MovementCourse") or testingRoot, GENERATED_NAME)
	targetFolder = createFolder(testingRoot:FindFirstChild("CameraTargets") or testingRoot, GENERATED_NAME)
	buildCourse()
	buildTargetRange()
	buildTestPads()
	buildTreeHopTests()
	buildSpawn()
	startFallRecovery()
	print("[HuntersHorizon] Movement test course ready.")
end

if RunService:IsStudio() and TestingConfig.Enabled then
	build()
end
]==] },
}

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local RunService = game:GetService("RunService")
local ScriptEditorService = game:GetService("ScriptEditorService")

if RunService:IsRunning() then
	error("Stop the game first (Shift + F5). The installer works only in Edit mode.", 0)
end

--[[ Returns the child with this name and class, and a child that blocks the name. ]]
local function find(parent, name, class)
	local match, blocker, count = nil, nil, 0
	for _, child in parent:GetChildren() do
		if child.Name == name then
			if child.ClassName == class then
				match = match or child
				count += 1
			else
				blocker = child
			end
		end
	end
	return match, blocker, count
end

--[[ Walks to the parent of a path. Missing folders are created if `create` is set. ]]
local function getParent(path, create)
	local parts = string.split(path, "/")
	local current = game:GetService(parts[1])
	for index = 2, #parts - 1 do
		local child = current:FindFirstChildOfClass("StarterPlayerScripts")
		if parts[index] ~= "StarterPlayerScripts" then
			child = find(current, parts[index], "Folder")
		end
		if child == nil and create then
			child = Instance.new("Folder")
			child.Name = parts[index]
			child.Parent = current
		end
		if child == nil then
			return nil, parts[#parts]
		end
		current = child
	end
	return current, parts[#parts]
end

local wanted = {}
for _, path in FOLDERS do
	table.insert(wanted, { Class = "Folder", Path = path })
end
for _, entry in OTHERS do
	table.insert(wanted, entry)
end
for _, entry in SCRIPTS do
	table.insert(wanted, entry)
end

--[[ 1. Look for conflicts before anything is changed. ]]
local conflicts = {}
for _, entry in wanted do
	local parent, name = getParent(entry.Path, false)
	if parent ~= nil then
		local match, blocker, count = find(parent, name, entry.Class)
		if match == nil and blocker ~= nil then
			table.insert(conflicts, string.format("%s is a %s, but a %s is needed. Rename or delete it.", blocker:GetFullName(), blocker.ClassName, entry.Class))
		elseif count > 1 then
			table.insert(conflicts, string.format("%s exists %d times. Keep only one.", match:GetFullName(), count))
		end
	end
end
if #conflicts > 0 then
	error("Package " .. PACKAGE .. " was NOT installed. Nothing was changed. Please fix:\n- " .. table.concat(conflicts, "\n- "), 0)
end

local DEFAULTS = {
	[""] = true,
	['print("Hello world!")'] = true,
	["local module = {}\n\nreturn module"] = true,
}
local function normalize(source)
	return (string.gsub(string.gsub(source, "\r\n", "\n"), "%s+$", ""))
end

local created, updated, unchanged, kept = 0, 0, 0, {}

local function installScript(entry)
	local parent, name = getParent(entry.Path, true)
	local target = find(parent, name, entry.Class)
	if target == nil then
		target = Instance.new(entry.Class)
		target.Name = name
		if target:IsA("BaseScript") then
			target.Enabled = false
		end
		target.Source = entry.Source
		target.Parent = parent
		created += 1
		return
	end
	local current = normalize(target.Source)
	if current == normalize(entry.Source) then
		unchanged += 1
		return
	end
	if not DEFAULTS[current] and not OVERWRITE_EXISTING then
		table.insert(kept, target:GetFullName())
		return
	end
	if target:IsA("BaseScript") then
		target.Enabled = false
	end
	ScriptEditorService:UpdateSourceAsync(target, function()
		return entry.Source
	end)
	updated += 1
end

--[[ 2. Install. One Undo (Ctrl + Z) removes everything again. ]]
local recording = ChangeHistoryService:TryBeginRecording("HuntersHorizonPackage" .. PACKAGE, "Hunter's Horizon package " .. PACKAGE)
local ok, message = pcall(function()
	for _, path in FOLDERS do
		getParent(path .. "/", true)
	end
	for _, entry in OTHERS do
		local parent, name = getParent(entry.Path, true)
		if find(parent, name, entry.Class) == nil then
			local instance = Instance.new(entry.Class)
			instance.Name = name
			instance.Parent = parent
		end
	end
	for _, entry in SCRIPTS do
		installScript(entry)
	end
end)
if recording ~= nil then
	local operation = if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel
	ChangeHistoryService:FinishRecording(recording, operation)
end
if not ok then
	error("Package " .. PACKAGE .. " failed and was undone: " .. tostring(message), 0)
end

--[[ 3. Report. ]]
print(string.format("[Hunter's Horizon] Package %s: %d scripts created, %d updated, %d already up to date.", PACKAGE, created, updated, unchanged))
if #kept > 0 then
	warn("[Hunter's Horizon] These scripts contain other code and were NOT changed:\n- " .. table.concat(kept, "\n- ")
		.. "\nTo replace them, write OVERWRITE_EXISTING = true at the top of the package and run it again.")
end
print("[Hunter's Horizon] Next: " .. NEXT_STEP)
return true
