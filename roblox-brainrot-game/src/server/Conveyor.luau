--!strict
-- Belt spawning, movement and buying.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Characters = require(Shared:WaitForChild("Characters"))
local Format = require(Shared:WaitForChild("Format")) :: any
local Remotes = require(script.Parent.Remotes)
local State = require(script.Parent.State)
local Items = require(script.Parent.Items)

type Item = State.Item

local MYTHIC_ORDER = Config.Rarities.Mythic.order

local Conveyor = {}

local rng = Random.new()
local belt: { Item } = {}
local spawnTimer = 0
local beltPart: BasePart
local appliedSpeed = 0
local startPos, direction, length = Vector3.zero, Vector3.zAxis, 0

local byRarity: { [string]: { Characters.Character } } = {}
for _, def in Characters.List do
	local group = byRarity[def.rarity]
	if not group then
		group = {}
		byRarity[def.rarity] = group
	end
	table.insert(group, def)
end

local function rollCharacter(): Characters.Character
	local luck = State.eventMultiplier("luck")
	local total = 0
	local weights: { [string]: number } = {}
	for name in byRarity do
		local weight = Config.Rarities[name].weight * (if name == "Common" then 1 else luck)
		weights[name] = weight
		total += weight
	end
	local roll = rng:NextNumber() * total
	local chosen = "Common"
	for name, weight in weights do
		roll -= weight
		if roll <= 0 then
			chosen = name
			break
		end
	end
	local group = byRarity[chosen]
	return group[rng:NextInteger(1, #group)]
end

local function rollMutation(): string
	local boost = State.eventMultiplier("mutation")
	local roll = rng:NextNumber()
	for name, mutation in Config.Mutations do
		roll -= mutation.chance * boost
		if roll < 0 then
			return name
		end
	end
	return "Normal"
end

local function beltCFrame(item: Item): CFrame
	local position = startPos + direction * item.dist
	return CFrame.lookAt(position, position + direction)
end

local function spawnItem()
	local def = rollCharacter()
	local item = Items.new(def.id, rollMutation())
	Items.mount(item, beltCFrame(item))
	table.insert(belt, item)
	if Config.Rarities[def.rarity].order >= MYTHIC_ORDER then
		Remotes.notifyAll(`A {def.rarity} {def.name} is on the belt!`, "epic")
		Remotes.fx("jackpot", startPos + direction * 12, { id = def.id, rarity = def.rarity })
	end
end

local function buy(player: Player, item: Item)
	local session = State.getReady(player)
	-- State is the arbiter: a second buyer, or a buyer of an expired item, stops here.
	if not session or item.gone or item.state ~= "Belt" or State.isStunned(session) then
		return
	end
	local root = State.aliveRoot(player)
	if not root or not Items.inReach(item, root) then
		return
	end
	local def = Characters.ById[item.id]
	if session.cash < def.price then
		Remotes.notify(player, "You need $" .. Format.short(def.price - session.cash) .. " more.", "bad")
		return
	end
	local slot = State.freeSlot(session)
	if not slot then
		Remotes.notify(player, "Your base is full. Sell something or rebirth.", "bad")
		return
	end

	State.addCash(session, -def.price)
	item.owner = session
	item.slot = slot
	session.items[slot] = item
	Items.startWalk(item)

	State.discover(session, item.id)
	Remotes.fx("buy", root.Position, { id = item.id, userId = player.UserId })
	if Config.Rarities[def.rarity].order >= MYTHIC_ORDER then
		Remotes.notifyAll(`{player.DisplayName} bought {def.name}!`, "epic")
	else
		Remotes.notify(player, `Bought {def.name}!`, "good")
	end
end

function Conveyor.init(map: any)
	beltPart = map.conveyorPart
	startPos = map.conveyorStart.Position
	local delta: Vector3 = map.conveyorEnd.Position - startPos
	length = delta.Magnitude
	direction = delta.Unit
	Items.onBuy = buy
end

function Conveyor.step(dt: number)
	local speed = State.eventMultiplier("speed")
	if speed ~= appliedSpeed then
		appliedSpeed = speed
		beltPart.AssemblyLinearVelocity = direction * Config.ConveyorSpeed * speed -- drags players along
	end
	for i = #belt, 1, -1 do
		local item = belt[i]
		if item.gone or item.state ~= "Belt" then
			table.remove(belt, i)
			continue
		end
		item.dist += Config.ConveyorSpeed * speed * dt
		if item.dist >= length then
			table.remove(belt, i)
			Items.destroy(item)
		else
			Items.setFeet(item, beltCFrame(item))
		end
	end

	spawnTimer += dt * speed
	if spawnTimer >= Config.SpawnInterval then
		spawnTimer = 0
		spawnItem()
	end
end

return Conveyor
