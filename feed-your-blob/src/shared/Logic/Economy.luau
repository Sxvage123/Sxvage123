--!strict
-- The rules of growth, coins and upgrades. Pure math: no Roblox objects, no saved state, no clock.
local Config = script.Parent.Parent.Config
local BlobConfig = require(Config.BlobConfig)
local FoodConfig = require(Config.FoodConfig)
local GameConfig = require(Config.GameConfig)

local Economy = {}

export type Blob = {
	Growth: number,
	Form: string,
	-- Growth gained from each special food type, such as { Fire = 28 }.
	Eaten: { [string]: number },
}

export type FeedResult = {
	Gained: number,
	SizeBefore: number,
	SizeAfter: number,
	FormBefore: string,
	FormAfter: string,
	ReadyToBreakOut: boolean,
}

export type UpgradeKind = "CarrySlots" | "SoftShoes" | "BiggerPen"

Economy.MaxSize = #BlobConfig.Sizes

local formById = {}
for order, form in BlobConfig.Forms do
	formById[form.Id] = { Order = order, IncomeMultiplier = form.IncomeMultiplier }
end

local roomById = {}
for _, room in GameConfig.Rooms do
	roomById[room.Id] = room
end

function Economy.newBlob(): Blob
	return { Growth = 0, Form = "Plain", Eaten = {} }
end

function Economy.sizeFor(growth: number): number
	local size = 1
	for index, stage in BlobConfig.Sizes do
		if growth >= stage.Growth then
			size = index
		end
	end
	return size
end

-- 0 to 1: how full the bar toward the next size is. A blob at the last size is always full.
function Economy.progress(growth: number): number
	local size = Economy.sizeFor(growth)
	local stage, nextStage = BlobConfig.Sizes[size], BlobConfig.Sizes[size + 1]
	if not nextStage then
		return 1
	end
	return math.clamp((growth - stage.Growth) / (nextStage.Growth - stage.Growth), 0, 1)
end

-- The special type eaten most. Ties go to the rarer form, and no special food means Plain.
function Economy.formFor(eaten: { [string]: number }): string
	local best, bestAmount, bestOrder = "Plain", 0, 0
	for id, form in formById do
		local amount = eaten[id] or 0
		if amount > 0 and (amount > bestAmount or (amount == bestAmount and form.Order > bestOrder)) then
			best, bestAmount, bestOrder = id, amount, form.Order
		end
	end
	return best
end

-- Changes the blob and reports what happened, so callers can play the right effects.
function Economy.feed(blob: Blob, foodId: string): FeedResult?
	local food = FoodConfig.ById[foodId]
	if not food then
		return nil
	end
	local sizeBefore, formBefore = Economy.sizeFor(blob.Growth), blob.Form
	blob.Growth += food.Growth
	if food.Type then
		blob.Eaten[food.Type] = (blob.Eaten[food.Type] or 0) + food.Growth
	end
	local sizeAfter = Economy.sizeFor(blob.Growth)
	if sizeAfter > sizeBefore and sizeAfter >= BlobConfig.FormFromSize then
		blob.Form = Economy.formFor(blob.Eaten)
	end
	return {
		Gained = food.Growth,
		SizeBefore = sizeBefore,
		SizeAfter = sizeAfter,
		FormBefore = formBefore,
		FormAfter = blob.Form,
		ReadyToBreakOut = sizeAfter >= Economy.MaxSize,
	}
end

-- Turns a full-grown blob into a trophy and a page in the book, and starts a new one. Coins and
-- upgrades are not touched. Returns the form it had, or nil when it is not big enough yet.
function Economy.breakOut(data: { Blob: Blob, Trophies: number, Book: { [string]: number } }): string?
	local blob = data.Blob
	if Economy.sizeFor(blob.Growth) < Economy.MaxSize then
		return nil
	end
	local form = if formById[blob.Form] then blob.Form else "Plain"
	data.Trophies += 1
	data.Book[form] = (data.Book[form] or 0) + 1
	data.Blob = Economy.newBlob()
	return form
end

function Economy.incomePerSecond(blob: Blob, trophies: number, doubleCoins: boolean): number
	local base = BlobConfig.Sizes[Economy.sizeFor(blob.Growth)].Income
	local form = formById[blob.Form] or formById.Plain
	local trophyBonus = 1 + trophies * GameConfig.Trophy.IncomeBonus
	return base * form.IncomeMultiplier * trophyBonus * (if doubleCoins then 2 else 1)
end

function Economy.isRoomUnlocked(roomId: string, blobSize: number): boolean
	local room = roomById[roomId]
	return room ~= nil and blobSize >= room.UnlockSize
end

-- nil means the upgrade is finished (or does not exist).
function Economy.upgradeCost(kind: string, level: number): number?
	local costs = (GameConfig.Upgrades :: any)[kind]
	if type(costs) ~= "table" then
		return nil
	end
	return costs[level + 1]
end

function Economy.maxLevel(kind: string): number
	local costs = (GameConfig.Upgrades :: any)[kind]
	return if type(costs) == "table" then #costs else 0
end

function Economy.carrySlots(level: number, bonusSlots: number): number
	return GameConfig.Carry.StartSlots + level + bonusSlots
end

local function shoesMultiplier(level: number): number
	return math.max(0, 1 - level * GameConfig.Upgrades.SoftShoesNoiseCutPerLevel)
end

export type Mode = "Sneak" | "Walk" | "Sprint"

function Economy.speedFor(mode: Mode, carryingHeavy: boolean): number
	local speed = GameConfig.Movement[mode].Speed
	return if carryingHeavy then speed * GameConfig.Movement.HeavySpeedMultiplier else speed
end

function Economy.movementNoise(mode: Mode, carryingHeavy: boolean, shoesLevel: number): number
	local noise = GameConfig.Movement[mode].Noise
	if carryingHeavy then
		noise *= GameConfig.Movement.HeavyNoiseMultiplier
	end
	return noise * shoesMultiplier(shoesLevel)
end

-- 0 to 1: how much quieter these shoes make every step.
function Economy.shoesCut(level: number): number
	return 1 - shoesMultiplier(level)
end

function Economy.offlineHours(penLevel: number): number
	local hours = GameConfig.Offline.HoursByPenLevel
	return hours[math.clamp(penLevel, 0, #hours - 1) + 1]
end

-- Coins earned while away. A clock that ran backwards earns nothing instead of going negative.
function Economy.offlineEarnings(secondsAway: number, penLevel: number, incomePerSecond: number): number
	if secondsAway ~= secondsAway or secondsAway < GameConfig.Offline.MinimumSeconds then
		return 0
	end
	local cap = Economy.offlineHours(penLevel) * 3600
	return math.floor(math.min(secondsAway, cap) * incomePerSecond * GameConfig.Offline.IncomeMultiplier)
end

return Economy
