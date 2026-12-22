--!strict
-- Player lifecycle: join, load, restore, spawn, leave.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Characters = require(Shared:WaitForChild("Characters"))
local Format = require(Shared:WaitForChild("Format")) :: any
local PlayerData = require(script.Parent.PlayerData)
local Remotes = require(script.Parent.Remotes)
local State = require(script.Parent.State)
local Items = require(script.Parent.Items)
local Bases = require(script.Parent.Bases)
local Stealing = require(script.Parent.Stealing)
local Combat = require(script.Parent.Combat)
local Events = require(script.Parent.Events)

type Session = State.Session

local Sessions = {}

local function number(value: any, default: number): number
	if type(value) ~= "number" or value ~= value or value < 0 or value == math.huge then
		return default
	end
	return value
end

local function addLeaderstats(session: Session)
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"
	local cash = Instance.new("IntValue")
	cash.Name = "Cash"
	cash.Parent = folder
	local rebirths = Instance.new("IntValue")
	rebirths.Name = "Rebirths"
	rebirths.Parent = folder
	folder.Parent = session.player
	session.cashStat = cash
	session.rebirthStat = rebirths
end

local function onCharacter(session: Session, character: Model)
	State.disconnectAll(session.charConns)
	local humanoid = character:WaitForChild("Humanoid", 15)
	local root = character:WaitForChild("HumanoidRootPart", 15)
	local player = session.player
	if session.closed or player.Character ~= character or not humanoid or not root then
		return
	end
	Bases.applyCollision(session, character)
	table.insert(session.charConns, (humanoid :: Humanoid).Died:Connect(function()
		Stealing.cancel(session, "You dropped it!", "Your brainrot came back!")
	end))
	Combat.clearStun(session)
	-- The engine moves a new character to its default spawn around now; go after it.
	task.wait()
	if not session.closed and player.Character == character and character.Parent then
		character:PivotTo(session.plot.spawn)
		Combat.giveTool(session)
	end
end

-- Copies saved data into the session without yielding. Unusable entries are skipped.
local function applyData(session: Session, data: any)
	if type(data) ~= "table" then
		return
	end
	session.cash = number(data.cash, Config.StartingCash)
	session.pending = number(data.pending, 0)
	session.rebirths = math.floor(number(data.rebirths, 0))
	if type(data.index) == "table" then
		for id, found in data.index do
			if found and Characters.ById[id] then
				session.index[id] = true
			end
		end
	end
	if type(data.inventory) == "table" then
		for _, entry in data.inventory do
			if type(entry) ~= "table" or not Characters.ById[entry.id] then
				warn(`[Sessions] skipped unknown saved item for {session.player.UserId}`)
				continue
			end
			local slot: number? = tonumber(entry.slot)
			if
				not slot
				or slot ~= math.floor(slot)
				or slot < 1
				or slot > State.slotCount(session)
				or session.items[slot]
			then
				slot = State.freeSlot(session)
			end
			if not slot then
				warn(`[Sessions] no slot left for a saved {entry.id} of {session.player.UserId}`)
				continue
			end
			local mutation = if Config.Mutations[entry.mutation] then entry.mutation else "Normal"
			local item = Items.new(entry.id, mutation)
			item.state = "Placed"
			item.owner = session
			item.slot = slot
			session.items[slot] = item
			session.index[entry.id] = true
		end
	end
end

local function offlineEarnings(session: Session, lastSeen: number?): number
	if not lastSeen then
		return 0
	end
	local away = math.clamp(os.time() - lastSeen, 0, Config.OfflineMaxSeconds)
	return math.floor(State.incomePerSecond(session) * away * Config.OfflineRate)
end

local function loadSession(session: Session)
	local player = session.player
	local profile, data, lastSeen, reason = PlayerData.load(player.UserId, function()
		return session.closed or PlayerData.closing
	end)
	if not profile then
		if not session.closed then
			player:Kick(
				if reason == "locked"
					then "Your save is still open on another server. Please rejoin in a few minutes."
					else "Your save could not be loaded, so nothing was changed. Please rejoin."
			)
		end
		return
	end
	if session.closed then
		PlayerData.abandon(profile)
		return
	end

	-- From here to `session.profile` nothing yields: leaving saves either everything or nothing.
	applyData(session, data)
	local offline = offlineEarnings(session, lastSeen)
	State.addPending(session, offline)
	profile.snapshot = function()
		return State.snapshot(session)
	end
	profile.onLost = function()
		player:Kick("Your save was opened on another server.")
	end
	session.profile = profile

	for slot, item in table.clone(session.items) do
		Items.mount(item, session.plot.slots[slot])
		if session.closed then
			Items.unmount(item)
			return
		end
	end

	session.ready = true
	Bases.showSlots(session.plot, State.slotCount(session))
	State.send(session)
	Events.sendTo(player)
	if reason == "unsaved" then
		Remotes.notify(player, "Studio: data access is off, progress will not save.", "info")
	end
	if offline > 0 then
		Remotes.notify(player, `You earned ${Format.short(offline)} while away. Collect it at your base!`, "good")
	end
end

function Sessions.join(player: Player)
	if State.sessions[player] or PlayerData.closing or player.Parent ~= Players then
		return
	end
	local plot = Bases.claim(player)
	if not plot then
		player:Kick("Every base on this server is taken. Please try another server.")
		return
	end
	local session = State.new(player, plot)
	addLeaderstats(session)
	player:SetAttribute("Stunned", false)
	table.insert(session.conns, player.CharacterAdded:Connect(function(character)
		onCharacter(session, character)
	end))
	if player.Character then
		task.spawn(onCharacter, session, player.Character)
	end
	PlayerData.track(function()
		loadSession(session)
	end)
end

-- Idempotent. Everything except the final write happens without yielding.
function Sessions.leave(player: Player)
	local session = State.sessions[player]
	if not session then
		return
	end
	Stealing.cancel(session, nil, "The thief left and your brainrot came back!")
	Stealing.cancelAgainst(session, "Its owner left, so the theft is off.")
	session.ready = false
	session.closed = true
	State.sessions[player] = nil
	State.disconnectAll(session.conns)
	State.disconnectAll(session.charConns)
	-- session.items stays filled: the final snapshot reads it.
	for _, item in session.items do
		Items.unmount(item)
	end
	Bases.release(session.plot)

	if session.profile then
		PlayerData.track(function()
			State.finalSave(session)
		end)
	end
end

function Sessions.autosave()
	local now = os.clock()
	for _, session in State.sessions do
		local profile = session.profile
		if session.ready and profile and now >= session.nextSave then
			session.nextSave = now + Config.AutosaveInterval
			PlayerData.track(function()
				PlayerData.flush(profile)
			end)
		end
	end
end

function Sessions.shutdown()
	PlayerData.closing = true
	for player in table.clone(State.sessions) do
		Sessions.leave(player)
	end
	PlayerData.waitForPending(27) -- the engine allows 30 seconds
end

return Sessions
