--!strict
-- Plot assignment, shield, pads, collecting, passive income and plot labels.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PhysicsService = game:GetService("PhysicsService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Characters = require(Shared:WaitForChild("Characters"))
local Format = require(Shared:WaitForChild("Format")) :: any
local Remotes = require(script.Parent.Remotes)
local State = require(script.Parent.State)
local Items = require(script.Parent.Items)
local Stealing = require(script.Parent.Stealing)

type Plot = State.Plot
type Session = State.Session

local Bases = {}

local plots: { Plot } = {}
local claimed: { [Plot]: Player } = {}

local cheapest = math.huge
for _, def in Characters.List do
	cheapest = math.min(cheapest, def.price)
end

-- Collision --------------------------------------------------------------------------------------
-- Each shield is in its own group, which ignores only its owner's group. Owners walk through,
-- everyone else is blocked by their own client's physics, and step() ejects anyone who is inside.

local function ownerGroup(plot: Plot): string
	return "RotOwner" .. plot.index
end

local function shieldGroup(plot: Plot): string
	return "RotShield" .. plot.index
end

local function register(name: string)
	if not PhysicsService:IsCollisionGroupRegistered(name) then
		PhysicsService:RegisterCollisionGroup(name)
	end
end

function Bases.applyCollision(session: Session, character: Model)
	local group = ownerGroup(session.plot)
	local function apply(instance: Instance)
		if instance:IsA("BasePart") then
			instance.CollisionGroup = group
		end
	end
	for _, descendant in character:GetDescendants() do
		apply(descendant)
	end
	table.insert(session.charConns, character.DescendantAdded:Connect(apply))
end

local function showShield(plot: Plot, up: boolean)
	plot.shield.CanCollide = up
	plot.shield.Transparency = if up then 0.35 else 1
end

-- Plots ------------------------------------------------------------------------------------------

-- MapBuilder draws pedestals above BaseSlots as locked; repaint them for the given slot count.
function Bases.showSlots(plot: Plot, unlocked: number)
	for i, part in plot.slotParts do
		if i <= Config.BaseSlots then
			continue
		end
		local open = i <= unlocked
		part.Color = if open then Color3.fromRGB(250, 250, 250) else Color3.fromRGB(120, 115, 140)
		local text = part:FindFirstChildWhichIsA("TextLabel", true)
		if text then
			text.Text = if open
				then "SLOT " .. i
				else "REBIRTH " .. math.ceil((i - Config.BaseSlots) / Config.SlotsPerRebirth)
		end
	end
end

local function resetPlot(plot: Plot)
	showShield(plot, false)
	Bases.showSlots(plot, Config.BaseSlots)
	plot.sign.Text = "EMPTY BASE"
	plot.cashLabel.Text = "$0"
	plot.lockLabel.Text = "READY"
end

function Bases.init(map: any)
	plots = map.plots
	for _, plot in plots do
		register(ownerGroup(plot))
		register(shieldGroup(plot))
		PhysicsService:CollisionGroupSetCollidable(shieldGroup(plot), ownerGroup(plot), false)
		plot.shield.CollisionGroup = shieldGroup(plot)
		resetPlot(plot)
	end
end

function Bases.claim(player: Player): Plot?
	for _, plot in plots do
		if not claimed[plot] then
			claimed[plot] = player
			player:SetAttribute("PlotIndex", plot.index)
			plot.sign.Text = player.DisplayName .. "'s Base"
			return plot
		end
	end
	return nil
end

function Bases.release(plot: Plot)
	claimed[plot] = nil
	resetPlot(plot)
end

-- Shield -----------------------------------------------------------------------------------------

local function raiseShield(session: Session)
	local now = workspace:GetServerTimeNow()
	if now < session.lockReadyAt then
		return
	end
	session.lockedUntil = now + Config.LockDuration
	session.lockReadyAt = session.lockedUntil + Config.LockCooldown
	session.shieldUp = true
	session.dirty = true
	showShield(session.plot, true)
	Items.setStealEnabled(session, false)

	-- A thief still inside is about to be ejected; that must not help them escape with the loot.
	for _, item in session.items do
		local thief = item.thief
		local root = thief and State.aliveRoot(thief.player)
		if thief and root and State.inPart(session.plot.zone, root.Position, 0) then
			Stealing.cancel(thief, "The shield caught you! You dropped it.", "Shield caught a thief!")
		end
	end
	Remotes.notify(session.player, `Base shielded for {Format.time(Config.LockDuration)}.`, "good")
end

local function lowerShield(session: Session)
	session.shieldUp = false
	session.dirty = true
	showShield(session.plot, false)
	Items.setStealEnabled(session, true)
	Remotes.notify(session.player, "Your shield is down!", "bad")
end

local function eject(plot: Plot, player: Player, root: BasePart)
	local out = State.outward(plot)
	local shield = plot.shield.Position
	local target = Vector3.new(shield.X, root.Position.Y, shield.Z) + out * 6
	for _ = 1, 20 do
		if not State.inPart(plot.zone, target, 2) then
			break
		end
		target += out * 2
	end
	root.AssemblyLinearVelocity = Vector3.zero
	local character = player.Character
	if character then
		character:PivotTo(CFrame.lookAt(target, target + out))
	end
	Remotes.notify(player, "That base is shielded.", "bad")
end

local function ejectIntruders(session: Session)
	for player, other in State.sessions do
		if other ~= session then
			local root = State.aliveRoot(player)
			if root and State.inPart(session.plot.zone, root.Position, -1.5) then
				eject(session.plot, player, root)
			end
		end
	end
end

-- Cash -------------------------------------------------------------------------------------------

function Bases.collect(session: Session): number
	local amount = math.floor(session.pending)
	if amount <= 0 then
		return 0
	end
	session.pending -= amount
	State.addCash(session, amount)
	local now = os.clock()
	if now - session.lastCollectFx > 2 then -- standing on the pad collects every second
		session.lastCollectFx = now
		Remotes.fx("collect", session.plot.collectPart.Position, { amount = amount, userId = session.player.UserId })
	end
	return amount
end

local function feetOf(root: BasePart, humanoid: Humanoid): Vector3
	local drop = if humanoid.RigType == Enum.HumanoidRigType.R6 then 3 else humanoid.HipHeight + root.Size.Y / 2
	return root.Position - Vector3.new(0, drop, 0)
end

-- Pads are polled rather than using Touched: that also works while standing still and cannot be
-- spoofed by firing touch events. Called about ten times a second.
function Bases.step()
	for player, session in State.sessions do
		if not session.ready then
			continue
		end
		local root, humanoid = State.aliveRoot(player)
		if root and humanoid then
			local feet = feetOf(root, humanoid)
			local plot = session.plot
			if
				session.pending >= 1
				and State.inPart(plot.collectPart, feet, 1.5)
				and State.allow(session, "padCollect", 1)
			then
				Bases.collect(session)
			end
			if State.inPart(plot.lockPart, feet, 1.5) then
				raiseShield(session)
			end
		end
		if session.shieldUp then
			if State.isLocked(session) then
				ejectIntruders(session)
			else
				lowerShield(session)
			end
		end
	end
end

local function updateLabels(session: Session)
	local plot = session.plot
	plot.cashLabel.Text = "$" .. Format.short(math.floor(session.pending))
	local now = workspace:GetServerTimeNow()
	if now < session.lockedUntil then
		plot.lockLabel.Text = "LOCKED " .. Format.time(math.ceil(session.lockedUntil - now))
	elseif now < session.lockReadyAt then
		plot.lockLabel.Text = "WAIT " .. Format.time(math.ceil(session.lockReadyAt - now))
	else
		plot.lockLabel.Text = "READY"
	end
end

function Bases.incomeTick(dt: number)
	local eventIncome = State.eventMultiplier("income")
	for player, session in State.sessions do
		if not session.ready then
			continue
		end
		local income = State.incomePerSecond(session) * eventIncome * dt
		if income > 0 then
			State.addPending(session, income)
		end
		-- Losing everything to thieves must not leave a player unable to ever buy again.
		if next(session.items) == nil and not session.carrying and session.cash + session.pending < cheapest then
			State.addCash(session, cheapest - session.cash)
			Remotes.notify(player, "You're broke! Have some pocket change.", "info")
		end
		updateLabels(session)
	end
end

return Bases
