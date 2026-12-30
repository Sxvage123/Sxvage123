--!strict
-- Everything the server remembers about a player during this visit, and the checks that every
-- request goes through. The avatar is only read here, never changed.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Economy = require(ReplicatedStorage.Shared.Logic.Economy)

export type Carried = { Food: number, Spot: number }
export type Actor = {
	Player: Player,
	Pen: number,
	Mode: Economy.Mode,
	Carry: { Carried },
	-- Coins earned before this visit, if there were any.
	Away: { Coins: number, Seconds: number, Full: boolean }?,
	-- Game passes, such as { DoubleCoins = true }. Missing means Roblox did not answer yet.
	Owned: { [string]: boolean },
	-- Rate limit: requests left, and when that was last worked out.
	Allowance: number,
	AllowanceAt: number,
	-- Where they last did something, to notice impossible travel.
	SeenPosition: Vector3?,
	SeenAt: number,
}

local Actors = {}

local actors: { [Player]: Actor } = {}
local RATE = GameConfig.Carry.RequestsPerSecond
local TOP_SPEED = GameConfig.Movement.Sprint.Speed * GameConfig.AntiCheat.MaxSpeedMultiplier

function Actors.add(player: Player, pen: number): Actor
	local actor: Actor = {
		Player = player,
		Pen = pen,
		Mode = "Walk",
		Carry = {},
		Away = nil,
		Owned = {},
		Allowance = RATE,
		AllowanceAt = os.clock(),
		SeenPosition = nil,
		SeenAt = 0,
	}
	actors[player] = actor
	return actor
end

function Actors.remove(player: Player)
	actors[player] = nil
end

function Actors.get(player: Player): Actor?
	return actors[player]
end

function Actors.all(): { [Player]: Actor }
	return actors
end

function Actors.humanoid(actor: Actor): Humanoid?
	local character = actor.Player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

-- nil when there is no living avatar.
function Actors.position(actor: Actor): Vector3?
	local character = actor.Player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = Actors.humanoid(actor)
	if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
		return root.Position
	end
	return nil
end

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- A position that is not a real number fails both comparisons, so it is never "near".
function Actors.isNear(actor: Actor, point: Vector3, distance: number, height: number): boolean
	local here = Actors.position(actor)
	if not here then
		return false
	end
	return flatDistance(here, point) <= distance and math.abs(here.Y - point.Y) <= height
end

-- Spends one request. False when the player is sending far more than any human could.
function Actors.allowRequest(actor: Actor): boolean
	local now = os.clock()
	actor.Allowance = math.min(RATE, actor.Allowance + (now - actor.AllowanceAt) * RATE)
	actor.AllowanceAt = now
	if actor.Allowance < 1 then
		return false
	end
	actor.Allowance -= 1
	return true
end

-- Could they really have got here since their last action? Height is ignored: falling is fast.
function Actors.traveledFairly(actor: Actor): boolean
	local here, before = Actors.position(actor), actor.SeenPosition
	if not here then
		return false
	end
	if before then
		local possible = (os.clock() - actor.SeenAt) * TOP_SPEED + GameConfig.AntiCheat.SlackStuds
		if not (flatDistance(here, before) <= possible) then
			return false
		end
	end
	return true
end

function Actors.markSeen(actor: Actor)
	actor.SeenPosition = Actors.position(actor)
	actor.SeenAt = os.clock()
end

-- Call after the game itself moves someone, so it is not mistaken for cheating.
function Actors.forgetTravel(actor: Actor)
	actor.SeenPosition = nil
end

function Actors.inServer(player: Player): boolean
	return player.Parent == Players
end

return Actors
