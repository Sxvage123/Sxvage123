--!strict
-- Everything the server tells players. Messages go out only when something changed. Coins tick up
-- on the player's own screen between messages, from the income sent here.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actors = require(script.Parent.Actors)
local PlayerData = require(script.Parent.Parent.Data)
local Economy = require(ReplicatedStorage.Shared.Logic.Economy)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Shop = require(ReplicatedStorage.Shared.Logic.Shop)

local Broadcast = {}

local pending: { [Player]: boolean } = {}

local function foodList(actor: Actors.Actor): { number }
	local foods = {}
	for index, item in actor.Carry do
		foods[index] = item.Food
	end
	return foods
end

local function meState(player: Player): any
	local actor, data = Actors.get(player), PlayerData.get(player)
	if not actor or not data then
		return nil
	end
	return {
		Pen = actor.Pen,
		Coins = data.Coins,
		Income = Economy.incomePerSecond(data.Blob, data.Trophies, actor.Owned.DoubleCoins == true),
		Growth = data.Blob.Growth,
		Form = data.Blob.Form,
		Slots = Economy.carrySlots(data.Upgrades.CarrySlots, Shop.extraSlots(actor.Owned)),
		Mode = actor.Mode,
		Trophies = data.Trophies,
		Upgrades = table.clone(data.Upgrades),
		Book = table.clone(data.Book),
		-- What was earned before this visit. Sent every time, so it cannot get lost; shown once.
		Away = actor.Away,
		Owned = table.clone(actor.Owned),
		Owed = table.clone(data.Owed),
		Wear = table.clone(data.Wear),
		Tutorial = data.Tutorial,
	}
end

-- Several changes in one moment become one message.
function Broadcast.me(player: Player)
	if pending[player] then
		return
	end
	pending[player] = true
	task.defer(function()
		pending[player] = nil
		local state = meState(player)
		if state and Actors.inServer(player) then
			Remotes.get("Me"):FireClient(player, state)
		end
	end)
end

local function penState(actor: Actors.Actor): any
	local data = PlayerData.get(actor.Player)
	return {
		UserId = actor.Player.UserId,
		Name = actor.Player.DisplayName,
		-- No growth yet means the save is still loading.
		Growth = data and data.Blob.Growth,
		Form = data and data.Blob.Form,
		Trophies = data and data.Trophies,
		-- How often the pen was made bigger, which changes its fence.
		Level = data and data.Upgrades.BiggerPen,
		Hat = data and Shop.worn("Hat", data.Wear, actor.Owned),
		Skin = data and Shop.worn("Skin", data.Wear, actor.Owned),
	}
end

function Broadcast.pen(actor: Actors.Actor)
	Remotes.get("Pen"):FireAllClients(actor.Pen, penState(actor))
end

function Broadcast.penEmpty(pen: number)
	Remotes.get("Pen"):FireAllClients(pen, nil)
end

function Broadcast.carry(actor: Actors.Actor)
	Remotes.get("Carry"):FireAllClients(actor.Pen, foodList(actor))
end

function Broadcast.food(spot: number, food: number)
	Remotes.get("Food"):FireAllClients(spot, food)
end

function Broadcast.fed(actor: Actors.Actor, foods: { number }, before: number, after: number)
	Remotes.get("Fed"):FireAllClients(actor.Pen, foods, before, after)
end

function Broadcast.brokeOut(actor: Actors.Actor, form: string, growth: number)
	Remotes.get("BrokeOut"):FireAllClients(actor.Pen, form, growth)
end

function Broadcast.refused(player: Player, request: string, reason: string, spot: number?)
	Remotes.get("Refused"):FireClient(player, request, reason, spot)
end

-- A Robux purchase arrived. `isWaiting` means it is safely kept until it is worth using.
function Broadcast.bought(player: Player, item: string, isWaiting: boolean)
	if Actors.inServer(player) then
		Remotes.get("Bought"):FireClient(player, item, isWaiting)
	end
end

-- When the giant can be woken for Robux again, in server time.
local wakeReadyAt = 0

function Broadcast.wakeReady(at: number)
	wakeReadyAt = at
	Remotes.get("WakeReady"):FireAllClients(at)
end

-- The last thing said about the giant, for players who arrive later.
local giantState: any = nil
local noiseLevel = 0

function Broadcast.giant(state: any)
	giantState = state
	Remotes.get("Giant"):FireAllClients(state)
end

function Broadcast.noise(level: number)
	noiseLevel = level
	Remotes.get("Noise"):FireAllClients(level)
end

-- Pots lying on the floor right now, and which way each one fell.
local pots: { [number]: Vector3 } = {}

function Broadcast.pot(pot: number, way: Vector3?)
	pots[pot] = way :: any
	Remotes.get("Pot"):FireAllClients(pot, way)
end

function Broadcast.slam(circle: CFrame, hitAt: number)
	Remotes.get("Slam"):FireAllClients(circle, hitAt)
end

function Broadcast.caught(actor: Actors.Actor, foods: { number })
	Remotes.get("Caught"):FireAllClients(actor.Pen, foods)
end

-- The whole picture, for someone who just started listening.
function Broadcast.everything(player: Player, allFood: string)
	Remotes.get("AllFood"):FireClient(player, allFood)
	for _, actor in Actors.all() do
		Remotes.get("Pen"):FireClient(player, actor.Pen, penState(actor))
		if #actor.Carry > 0 then
			Remotes.get("Carry"):FireClient(player, actor.Pen, foodList(actor))
		end
	end
	if giantState then
		Remotes.get("Giant"):FireClient(player, giantState)
		Remotes.get("Noise"):FireClient(player, noiseLevel)
	end
	for pot, way in pots do
		Remotes.get("Pot"):FireClient(player, pot, way)
	end
	Remotes.get("WakeReady"):FireClient(player, wakeReadyAt)
	Broadcast.me(player)
end

function Broadcast.start()
	Players.PlayerRemoving:Connect(function(player)
		pending[player] = nil
	end)
end

return Broadcast
