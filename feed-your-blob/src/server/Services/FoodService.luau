--!strict
-- Which food is on which spot. Foods are numbers: their place in FoodConfig.List, or 0 for none.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Broadcast = require(script.Parent.Broadcast)
local FoodConfig = require(ReplicatedStorage.Shared.Config.FoodConfig)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)

local FoodService = {}

local random = Random.new()
local onSpot: { number } = {}
local choices: { [string]: { { Food: number, Weight: number } } } = {}
local totals: { [string]: number } = {}

for index, food in FoodConfig.List do
	choices[food.Room] = choices[food.Room] or {}
	table.insert(choices[food.Room], { Food = index, Weight = food.Weight })
	totals[food.Room] = (totals[food.Room] or 0) + food.Weight
end

local function pick(room: string): number
	local list = choices[room]
	local roll = random:NextNumber() * totals[room]
	for _, choice in list do
		roll -= choice.Weight
		if roll < 0 then
			return choice.Food
		end
	end
	return list[1].Food
end

local function refill(spot: number)
	onSpot[spot] = pick(LayoutConfig.Spots[spot].Room)
	Broadcast.food(spot, onSpot[spot])
end

function FoodService.foodAt(spot: number): FoodConfig.Food?
	return FoodConfig.List[onSpot[spot]]
end

-- Hands over the food on a spot, or nil if someone was faster.
function FoodService.take(spot: number): number?
	local food = onSpot[spot]
	if not food or food == 0 then
		return nil
	end
	onSpot[spot] = 0
	Broadcast.food(spot, 0)
	task.delay(random:NextNumber(FoodConfig.RespawnMin, FoodConfig.RespawnMax), refill, spot)
	return food
end

function FoodService.snapshot(): string
	return string.char(table.unpack(onSpot))
end

function FoodService.start()
	for spot, place in LayoutConfig.Spots do
		onSpot[spot] = pick(place.Room)
	end
end

return FoodService
