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
