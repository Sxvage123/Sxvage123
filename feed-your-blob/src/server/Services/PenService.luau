--!strict
-- Gives each player a pen while they are here, and starts them next to it every time.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actors = require(script.Parent.Actors)
local Broadcast = require(script.Parent.Broadcast)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local MapService = require(script.Parent.MapService)
local Signal = require(ReplicatedStorage.Shared.Signal)

local PenService = {}

PenService.joined = Signal.new() -- (actor)
PenService.characterReady = Signal.new() -- (actor, humanoid)

local taken: { [number]: Player } = {}

local function freePen(): number?
	for pen in LayoutConfig.Pens do
		if not taken[pen] then
			return pen
		end
	end
	return nil
end

-- Moves the whole avatar home, standing at the right height for any body size.
function PenService.sendHome(actor: Actors.Actor)
	local character, humanoid = actor.Player.Character, Actors.humanoid(actor)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not humanoid or not root or not root:IsA("BasePart") then
		return
	end
	-- Old-style R6 bodies report no hip height, so half the whole body is the safe minimum.
	local height = math.max(humanoid.HipHeight + root.Size.Y / 2, character:GetExtentsSize().Y / 2) + 1
	local target = MapService.spawnFor(actor.Pen).CFrame * CFrame.new(0, height, 0)
	-- A character's pivot is not always its root part, so carry the difference across.
	character:PivotTo(target * root.CFrame:ToObjectSpace(character:GetPivot()))
	Actors.forgetTravel(actor)
end

local function onCharacter(actor: Actors.Actor, character: Model)
	Actors.forgetTravel(actor)
	local humanoid = character:WaitForChild("Humanoid", 15)
	if not humanoid or not humanoid:IsA("Humanoid") or actor.Player.Character ~= character then
		return
	end
	PenService.characterReady:fire(actor, humanoid)
	-- RespawnLocation normally does this. If the first spawn beat us to it, move them.
	task.wait(0.5)
	local pen = LayoutConfig.Pens[actor.Pen]
	local isCurrent = actor.Player.Character == character and Actors.get(actor.Player) == actor
	if isCurrent and not Actors.isNear(actor, pen.Center, LayoutConfig.PenDistance / 2, 50) then
		PenService.sendHome(actor)
	end
end

local function onJoin(player: Player)
	if Actors.get(player) then
		return
	end
	local pen = freePen()
	if not pen then
		player:Kick("This kitchen is full! Please join again to find another one.")
		return
	end
	taken[pen] = player
	local actor = Actors.add(player, pen)
	player.RespawnLocation = MapService.spawnFor(pen)
	Broadcast.pen(actor)
	player.CharacterAdded:Connect(function(character)
		onCharacter(actor, character)
	end)
	if player.Character then
		task.spawn(onCharacter, actor, player.Character)
	end
	PenService.joined:fire(actor)
end

local function onLeave(player: Player)
	local actor = Actors.get(player)
	if not actor then
		return
	end
	Actors.remove(player)
	taken[actor.Pen] = nil
	Broadcast.penEmpty(actor.Pen)
end

function PenService.start()
	if Players.MaxPlayers > GameConfig.MaxPlayers then
		warn(
			`Set this place's maximum players to {GameConfig.MaxPlayers} (it is {Players.MaxPlayers}). `
				.. "There is one pen per player, so anyone extra is turned away."
		)
	end
	Players.PlayerAdded:Connect(onJoin)
	Players.PlayerRemoving:Connect(onLeave)
	for _, player in Players:GetPlayers() do
		task.spawn(onJoin, player)
	end
end

return PenService
