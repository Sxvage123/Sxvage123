--!strict
-- What a save contains, and how to repair one. Bump VERSION and add a migration when the meaning
-- of a field changes. Adding a new field needs neither: old saves get its default.
-- Nothing about a player's avatar is ever stored.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local BlobConfig = require(Config.BlobConfig)

export type Data = {
	Coins: number,
	Blob: { Growth: number, Form: string, Eaten: { [string]: number } },
	Trophies: number,
	-- Forms ever broken out, such as { Fire = 2 }.
	Book: { [string]: number },
	Upgrades: { CarrySlots: number, SoftShoes: number, BiggerPen: number },
	-- How far through the first five minutes they are.
	Tutorial: number,
	-- When the last save happened, for offline earnings. 0 means never.
	LastSeen: number,
	-- IDs of Robux purchases already given, newest last.
	Receipts: { string },
	-- Paid with Robux and not used yet, such as { Lullaby = 1 }.
	Owed: { [string]: number },
	-- Things given once in a lifetime, such as { StarterPack = 1 }.
	Given: { [string]: number },
	-- What the blob wears. "" is nothing. Never about the player's avatar.
	Wear: { Hat: string, Skin: string },
}

type Rule = {
	check: ((any) -> boolean)?,
	default: any,
	fields: { [string]: Rule }?,
	-- A table whose keys are not known ahead of time, such as { Fire = 28 }.
	each: ((any) -> boolean)?,
	list: boolean?,
}

local Schema = {}

Schema.VERSION = 1

-- Schema.MIGRATIONS[n] changes version n data into version n + 1, in place.
Schema.MIGRATIONS = {} :: { [number]: (any) -> () }

local function isAmount(value: any): boolean
	-- 1e15 is far past anything reachable and still exact in a Luau number. NaN fails both tests.
	return type(value) == "number" and value >= 0 and value <= 1e15
end

local function isWhole(value: any): boolean
	return isAmount(value) and value % 1 == 0
end

local function isForm(value: any): boolean
	for _, form in BlobConfig.Forms do
		if form.Id == value then
			return true
		end
	end
	return false
end

local function isText(value: any): boolean
	return type(value) == "string" and #value > 0 and #value <= 100
end

local function isChoice(value: any): boolean
	return type(value) == "string" and #value <= 40
end

local CHOICE: Rule = { default = "", check = isChoice }
local AMOUNT: Rule = { default = 0, check = isAmount }
local WHOLE: Rule = { default = 0, check = isWhole }

local RULES: Rule = {
	default = nil,
	fields = {
		Coins = AMOUNT,
		Blob = {
			default = nil,
			fields = {
				Growth = AMOUNT,
				Form = { default = "Plain", check = isForm },
				Eaten = { default = nil, each = isAmount },
			},
		},
		Trophies = WHOLE,
		Book = { default = nil, each = isWhole },
		Upgrades = { default = nil, fields = { CarrySlots = WHOLE, SoftShoes = WHOLE, BiggerPen = WHOLE } },
		Tutorial = WHOLE,
		LastSeen = AMOUNT,
		Receipts = { default = nil, each = isText, list = true },
		Owed = { default = nil, each = isWhole },
		Given = { default = nil, each = isWhole },
		Wear = { default = nil, fields = { Hat = CHOICE, Skin = CHOICE } },
	},
}

local function isTable(value: any): boolean
	return type(value) == "table"
end

local function cleanValue(rule: Rule, holder: any, key: string, fallback: any, path: string, problems: { string })
	local value = holder[key]
	local isContainer = rule.fields ~= nil or rule.each ~= nil
	if isContainer and not isTable(value) then
		if value ~= nil then
			table.insert(problems, `{path} was a {type(value)}`)
		end
		value = {}
		holder[key] = value
	end
	if rule.fields then
		for name, inner in rule.fields do
			local innerFallback = if isTable(fallback) then fallback[name] else nil
			cleanValue(inner, value, name, innerFallback, `{path}.{name}`, problems)
		end
	elseif rule.each then
		local each = rule.each
		if rule.list then
			local kept, seen = {}, 0
			for _, item in value do
				seen += 1
				if each(item) then
					table.insert(kept, item)
				end
			end
			if #kept ~= seen or #value ~= seen then
				table.insert(problems, `{path} had {seen - #kept} bad entries`)
				holder[key] = kept
			end
		else
			for name, item in table.clone(value) do
				if type(name) ~= "string" or not each(item) then
					table.insert(problems, `{path}.{tostring(name)} was {tostring(item)}`)
					value[name] = if isTable(fallback) then fallback[name] else nil
				end
			end
		end
	elseif value == nil then
		holder[key] = if fallback ~= nil then fallback else rule.default
	elseif not (rule.check :: any)(value) then
		table.insert(problems, `{path} was {tostring(value)}`)
		holder[key] = if fallback ~= nil then fallback else rule.default
	end
end

-- Fills in missing fields and replaces impossible values (from `fallback` when there is one).
-- Changes `data` in place and returns a list of what was wrong. Unknown fields are left alone.
function Schema.clean(data: any, fallback: any?): { string }
	local problems = {}
	local holder = { Data = data }
	cleanValue(RULES, holder, "Data", fallback, "Data", problems)
	return problems
end

function Schema.new(): Data
	local data = {}
	Schema.clean(data)
	return data :: any
end

return Schema
