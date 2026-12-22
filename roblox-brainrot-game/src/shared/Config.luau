--!strict
-- All tunable numbers live here.
local Config = {}

Config.GameName = "ROT RUSH"
Config.DataStoreName = "RotRush_v1"

Config.StartingCash = 100
Config.MaxPlayers = 8
Config.BaseSlots = 8 -- pedestals unlocked at rebirth 0
Config.SlotsPerRebirth = 1
Config.MaxSlots = 12 -- pedestals physically built on each plot

Config.SpawnInterval = 2.5 -- seconds between conveyor spawns
Config.ConveyorSpeed = 9 -- studs per second
Config.IncomeTick = 1
Config.SellFraction = 0.5

Config.LockDuration = 30 -- seconds a base shield stays up
Config.LockCooldown = 30 -- seconds after it drops before relocking
Config.StealHoldTime = 2
Config.CarrySpeed = 13
Config.WalkSpeed = 20
Config.SlapCooldown = 1
Config.SlapRange = 9
Config.SlapForce = 70
Config.StunTime = 1.25

Config.RebirthBaseCost = 100000
Config.RebirthCostGrowth = 4 -- cost = base * growth ^ rebirths
Config.RebirthIncomeBonus = 0.5 -- +50% income per rebirth

Config.OfflineMaxSeconds = 4 * 3600
Config.OfflineRate = 0.25
Config.AutosaveInterval = 90

Config.EventInterval = 240 -- seconds between server events
Config.EventDuration = 45

-- weight = relative conveyor odds. order = sort position.
Config.Rarities = {
	Common = { order = 1, weight = 600, color = Color3.fromRGB(190, 200, 210) },
	Rare = { order = 2, weight = 250, color = Color3.fromRGB(70, 150, 255) },
	Epic = { order = 3, weight = 100, color = Color3.fromRGB(180, 80, 255) },
	Legendary = { order = 4, weight = 38, color = Color3.fromRGB(255, 180, 40) },
	Mythic = { order = 5, weight = 10, color = Color3.fromRGB(255, 60, 90) },
	Cosmic = { order = 6, weight = 2, color = Color3.fromRGB(60, 255, 220) },
}

-- chance is rolled independently of rarity; the remainder is "Normal".
Config.Mutations = {
	Normal = { chance = 0, multiplier = 1, color = nil },
	Golden = { chance = 0.06, multiplier = 2, color = Color3.fromRGB(255, 205, 50) },
	Toxic = { chance = 0.03, multiplier = 3, color = Color3.fromRGB(110, 255, 60) },
	Glitched = { chance = 0.01, multiplier = 6, color = Color3.fromRGB(255, 50, 220) },
}

-- Server events. luck multiplies non-Common weights, income multiplies earnings.
Config.Events = {
	{ id = "LuckyRot", title = "LUCKY ROT HOUR", luck = 4, income = 1, mutation = 1, speed = 1 },
	{ id = "CashStorm", title = "CASH STORM 3X", luck = 1, income = 3, mutation = 1, speed = 1 },
	{ id = "MutantMadness", title = "MUTANT MADNESS", luck = 1, income = 1, mutation = 6, speed = 1 },
	{ id = "TurboBelt", title = "TURBO BELT", luck = 1.5, income = 1, mutation = 1, speed = 2 },
}

return Config
