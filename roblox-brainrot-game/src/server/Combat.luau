--!strict
-- Slap tool, slap remote, knockback and stun.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any
local Remotes = require(script.Parent.Remotes)
local State = require(script.Parent.State)
local Stealing = require(script.Parent.Stealing)

type Session = State.Session

local IMMUNITY = 1.5 -- after a stun ends; slaps recharge faster than stuns expire
local RANGE_TOLERANCE = 2

local Combat = {}

local function knockback(root: BasePart, direction: Vector3)
	-- The victim's client simulates its character, so a replicated constraint is what moves it.
	local attachment = Instance.new("Attachment")
	attachment.Name = "SlapAttachment"
	attachment.Parent = root
	local mover = Instance.new("LinearVelocity")
	mover.Name = "SlapVelocity"
	mover.Attachment0 = attachment
	mover.RelativeTo = Enum.ActuatorRelativeTo.World
	mover.MaxForce = math.huge
	mover.VectorVelocity = direction * Config.SlapForce + Vector3.new(0, Config.SlapForce * 0.4, 0)
	mover.Parent = root
	Debris:AddItem(mover, 0.18)
	Debris:AddItem(attachment, 0.18)
end

local function stun(session: Session, humanoid: Humanoid)
	local untilTime = os.clock() + Config.StunTime
	session.stunnedUntil = untilTime
	session.slapImmuneUntil = untilTime + IMMUNITY
	session.player:SetAttribute("Stunned", true)
	humanoid.PlatformStand = true
	State.applySpeed(session)
	task.delay(Config.StunTime, function()
		if session.closed or session.stunnedUntil ~= untilTime then
			return
		end
		Combat.clearStun(session)
		if humanoid.Parent then
			humanoid.PlatformStand = false
		end
	end)
end

function Combat.clearStun(session: Session)
	session.stunnedUntil = 0
	session.player:SetAttribute("Stunned", false)
	State.applySpeed(session)
end

local function findTarget(attacker: Session, root: BasePart): (Session?, BasePart?, Humanoid?)
	local best: Session?, bestRoot: BasePart?, bestHumanoid: Humanoid? = nil, nil, nil
	local bestScore = math.huge
	local now = os.clock()
	for player, session in State.sessions do
		if session == attacker or now < session.slapImmuneUntil then
			continue
		end
		local other, humanoid = State.aliveRoot(player)
		if not other then
			continue
		end
		local delta = other.Position - root.Position
		local distance = delta.Magnitude
		if distance > Config.SlapRange + RANGE_TOLERANCE then
			continue
		end
		if distance > 4 and delta.Unit:Dot(root.CFrame.LookVector) < 0.1 then
			continue
		end
		-- Thieves first, then the nearest.
		local score = distance - (if session.carrying then 100 else 0)
		if score < bestScore then
			best, bestRoot, bestHumanoid, bestScore = session, other, humanoid, score
		end
	end
	return best, bestRoot, bestHumanoid
end

function Combat.slap(player: Player)
	local attacker = State.getReady(player)
	if not attacker or attacker.carrying or State.isStunned(attacker) then
		return
	end
	local root = State.aliveRoot(player)
	-- The tool and the remote share this cooldown, so one click never counts twice.
	if not root or not State.allow(attacker, "slap", Config.SlapCooldown) then
		return
	end
	local character = player.Character
	local tool = character and character:FindFirstChildOfClass("Tool")
	if tool then
		-- Read by the default Animate script to play the slash animation.
		local anim = Instance.new("StringValue")
		anim.Name = "toolanim"
		anim.Value = "Slash"
		anim.Parent = tool
		Debris:AddItem(anim, 0.5)
	end

	local target, targetRoot, humanoid = findTarget(attacker, root)
	if not target or not targetRoot or not humanoid then
		return
	end
	local delta = targetRoot.Position - root.Position
	local flat = Vector3.new(delta.X, 0, delta.Z)
	local direction = if flat.Magnitude > 0.1 then flat.Unit else root.CFrame.LookVector

	Stealing.cancel(target, "You got slapped and dropped it!", "Your brainrot came back!")
	stun(target, humanoid)
	knockback(targetRoot, direction)
	Remotes.fx("slap", targetRoot.Position, {
		attacker = player.UserId,
		target = target.player.UserId,
		direction = direction,
	})
end

function Combat.giveTool(session: Session)
	local player = session.player
	local character = player.Character
	local backpack = player:FindFirstChildOfClass("Backpack") or player:WaitForChild("Backpack", 10)
	if not backpack or session.closed or player.Character ~= character then
		return
	end
	if backpack:FindFirstChild("Slap Hand") or (character and character:FindFirstChild("Slap Hand")) then
		return
	end
	local tool = Instance.new("Tool")
	tool.Name = "Slap Hand"
	tool.ToolTip = "Slap thieves!"
	tool.CanBeDropped = false
	tool.Grip = CFrame.new(0, -0.9, 0)

	local function part(name: string, size: Vector3, offset: Vector3): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Position = offset
		p.Color = Color3.fromRGB(255, 200, 150)
		p.Material = Enum.Material.SmoothPlastic
		p.CanCollide = false
		p.Massless = true
		p.Parent = tool
		return p
	end
	local handle = part("Handle", Vector3.new(0.5, 1.6, 0.5), Vector3.zero)
	local pieces = { part("Palm", Vector3.new(1.5, 1.3, 0.45), Vector3.new(0, 1.4, 0)) }
	for i = 0, 3 do
		table.insert(pieces, part("Finger", Vector3.new(0.3, 1, 0.4), Vector3.new(-0.58 + i * 0.387, 2.5, 0)))
	end
	table.insert(pieces, part("Thumb", Vector3.new(0.7, 0.35, 0.4), Vector3.new(-1.05, 1.4, 0)))
	for _, piece in pieces do
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = piece
		weld.Parent = piece
	end

	tool.Activated:Connect(function() -- disconnected when the tool is destroyed
		Combat.slap(session.player)
	end)
	tool.Parent = backpack
end

return Combat
