--!strict
-- ResourceController: shows stamina immediately while the server stays in
-- charge. Costs that the server has not confirmed yet are only subtracted
-- from the displayed value, so nothing is ever paid twice.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local AttributeNames = require(Shared.Constants.AttributeNames)
local Cleanup = require(Shared.Utilities.Cleanup)
local ResourceConfig = require(Shared.Config.ResourceConfig)
local SharedTypes = require(Shared.Types.SharedTypes)

type ResourceSnapshot = SharedTypes.ResourceSnapshot
type Signal<T...> = SharedTypes.Signal<T...>

-- Server values arrive ten times per second. In between, the value is
-- continued locally for at most this long.
local MAXIMUM_EXTRAPOLATION = 0.3

local ResourceController = {
	StaminaChanged = Cleanup.CreateSignal() :: Signal<ResourceSnapshot>,
	ExhaustionChanged = Cleanup.CreateSignal() :: Signal<boolean>,
}

local bag = Cleanup.CreateBag()
local isStarted = false
local snapshot: ResourceSnapshot = {
	Stamina = ResourceConfig.Stamina.StartingStamina,
	MaxStamina = ResourceConfig.Stamina.MaxStamina,
	IsExhausted = false,
	Revision = 0,
}
local snapshotTime = 0
local lastSpendTime = 0
local drainPerSecond = 0
local pendingSpends: { [number]: number } = {}

local function setSnapshot(newSnapshot: ResourceSnapshot)
	local previous = snapshot
	local now = os.clock()
	if newSnapshot.Stamina < previous.Stamina then
		lastSpendTime = now
	end
	snapshot = newSnapshot
	snapshotTime = now
	if newSnapshot.IsExhausted ~= previous.IsExhausted then
		ResourceController.ExhaustionChanged.Fire(newSnapshot.IsExhausted)
	end
	ResourceController.StaminaChanged.Fire(newSnapshot)
end

local function readAttributes()
	local player = Players.LocalPlayer
	local names = AttributeNames.Player
	local stamina: unknown = player:GetAttribute(names.Stamina)
	local maxStamina: unknown = player:GetAttribute(names.MaxStamina)
	local isExhausted: unknown = player:GetAttribute(names.IsExhausted)
	local revision: unknown = player:GetAttribute(names.ResourceRevision)
	if type(stamina) ~= "number" or type(maxStamina) ~= "number" or type(revision) ~= "number" then
		return
	end
	-- A response may already have delivered something newer.
	if revision < snapshot.Revision then
		return
	end
	setSnapshot({
		Stamina = stamina,
		MaxStamina = maxStamina,
		IsExhausted = isExhausted == true,
		Revision = revision,
	})
end

function ResourceController.Start()
	if isStarted then
		return
	end
	isStarted = true
	bag.AddConnection(
		Players.LocalPlayer:GetAttributeChangedSignal(AttributeNames.Player.ResourceRevision):Connect(readAttributes)
	)
	readAttributes()
end

function ResourceController.UnbindCharacter()
	table.clear(pendingSpends)
	drainPerSecond = 0
end

function ResourceController.GetMaxStamina(): number
	return snapshot.MaxStamina
end

function ResourceController.IsExhausted(): boolean
	return snapshot.IsExhausted
end

-- Best estimate of the current stamina, including unconfirmed costs.
function ResourceController.GetStamina(): number
	local now = os.clock()
	local elapsed = math.min(now - snapshotTime, MAXIMUM_EXTRAPOLATION)
	local stamina = snapshot.Stamina
	if drainPerSecond > 0 then
		stamina -= drainPerSecond * elapsed
	elseif now - lastSpendTime >= ResourceConfig.Stamina.RegenerationDelay then
		stamina += ResourceConfig.Stamina.RegenerationPerSecond * elapsed
	end
	for _, amount in pendingSpends do
		stamina -= amount
	end
	return math.clamp(stamina, 0, snapshot.MaxStamina)
end

function ResourceController.CanSpend(amount: number): boolean
	return not snapshot.IsExhausted and ResourceController.GetStamina() >= amount
end

-- Reserves a cost for a request that was just sent to the server.
function ResourceController.PredictSpend(requestId: number, amount: number)
	if amount > 0 then
		pendingSpends[requestId] = amount
		lastSpendTime = os.clock()
	end
end

-- Drops a reservation without an answer, for example after a timeout.
function ResourceController.ForgetSpend(requestId: number)
	pendingSpends[requestId] = nil
end

-- The server answered: replace the prediction with its real value.
function ResourceController.ApplyResponse(requestId: number, stamina: number, revision: number)
	pendingSpends[requestId] = nil
	if revision > snapshot.Revision then
		setSnapshot({
			Stamina = stamina,
			MaxStamina = snapshot.MaxStamina,
			IsExhausted = snapshot.IsExhausted,
			Revision = revision,
		})
	end
end

-- Tells the prediction which continuous cost is active right now.
function ResourceController.SetDrain(ratePerSecond: number)
	if ratePerSecond ~= drainPerSecond then
		drainPerSecond = ratePerSecond
	end
end

function ResourceController.Destroy()
	bag.Clean()
	ResourceController.UnbindCharacter()
	isStarted = false
end

return table.freeze(ResourceController)
