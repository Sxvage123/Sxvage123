--!strict
-- Every player's saved progress. Other services read and change the table from `get`; saving,
-- locking and shutting down are handled here.
--
-- If a save cannot be opened, the player gets a "practice" blob: they can play, nothing is saved,
-- and their real save is left untouched. The screen reads why from the player's attributes.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SaveStore = require(script.SaveStore)
local Schema = require(script.Schema)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local Settings = GameConfig.Saving

export type Data = Schema.Data
type Entry = { data: Data, session: SaveStore.Session? }

local PlayerData = {}

local entries: { [Player]: Entry } = {}
local readyListeners: { (Player, Data) -> () } = {}
local leavingListeners: { (Player, Data) -> () } = {}
-- Final saves still running, by UserId, so a quick rejoin waits for its own old save.
local releasing: { [number]: boolean } = {}
local loading: { [Player]: boolean } = {}
local shuttingDown = false
local store: SaveStore.SaveStore?

local function openStore(): SaveStore.SaveStore?
	local isStudio = RunService:IsStudio()
	-- Studio gets its own saves, so testing can never damage real players' progress.
	local name = if isStudio then "Players_Studio" else "Players_Live"
	-- This call itself fails in a place that was never published.
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(name)
	end)
	if not ok then
		warn(`[Save] Saving is off: {result}`)
		return nil
	end
	return SaveStore.new(result, {
		version = Schema.VERSION,
		migrations = Schema.MIGRATIONS,
		clean = Schema.clean,
		-- In Studio, a stopped playtest should not make the next one wait, and there is no
		-- point in retrying when "Studio Access to API Services" is switched off.
		staleSeconds = if isStudio then 5 else Settings.StaleSeconds,
		lockedRetrySeconds = if isStudio then 1 else Settings.LockedRetrySeconds,
		loadRetries = if isStudio then {} else Settings.LoadRetries,
		releaseRetries = Settings.ReleaseRetries,
	})
end

local function autosave(player: Player, entry: Entry, session: SaveStore.Session)
	while session:isOpen() and entries[player] == entry do
		task.wait(Settings.AutosaveSeconds)
		if entries[player] ~= entry then
			return
		end
		session:save()
		if session:isLost() then
			player:Kick("Your blob was opened in another server. Rejoin to keep playing!")
			return
		end
	end
end

local function isHere(player: Player): boolean
	return player.Parent == Players and not shuttingDown
end

local function release(player: Player, session: SaveStore.Session)
	releasing[player.UserId] = true
	session:release()
	releasing[player.UserId] = nil
end

local function loadPlayer(player: Player)
	player:SetAttribute("SaveStatus", "Loading")
	while releasing[player.UserId] and isHere(player) do
		task.wait(0.1)
	end

	local session: SaveStore.Session?, problem: string? = nil, "offline"
	if store then
		session, problem = store:load(`Player_{player.UserId}`, { player.UserId }, function()
			return isHere(player)
		end, function()
			-- Still "Loading", but the screen can say the last server is finishing up.
			player:SetAttribute("SaveProblem", "locked")
		end)
	end
	if not isHere(player) then
		if session then
			release(player, session)
		end
		return
	end

	local entry: Entry = { data = if session then session.Data else Schema.new(), session = session }
	entries[player] = entry
	if session then
		player:SetAttribute("SaveProblem", nil)
		player:SetAttribute("SaveStatus", "Ready")
		task.spawn(autosave, player, entry, session)
	else
		warn(`[Save] {player.Name} is playing without saving ({problem}). Their real save was not touched.`)
		player:SetAttribute("SaveProblem", problem)
		player:SetAttribute("SaveStatus", "Practice")
	end
	for _, listener in readyListeners do
		task.spawn(listener, player, entry.data)
	end
end

local function addPlayer(player: Player)
	if entries[player] or loading[player] then
		return
	end
	loading[player] = true
	loadPlayer(player)
	loading[player] = nil
end

local function removePlayer(player: Player)
	local entry = entries[player]
	if not entry then
		return
	end
	-- Listeners settle anything unfinished before the last save is taken.
	for _, listener in leavingListeners do
		local ok, message = pcall(listener, player, entry.data)
		if not ok then
			warn(`[Save] A leaving listener failed: {message}`)
		end
	end
	entries[player] = nil
	if entry.session then
		release(player, entry.session)
	end
end

-- nil while loading and after leaving.
function PlayerData.get(player: Player): Data?
	local entry = entries[player]
	return entry and entry.data
end

-- False in practice mode. Never take Robux from someone whose purchase cannot be saved.
function PlayerData.isSaving(player: Player): boolean
	local entry = entries[player]
	return entry ~= nil and entry.session ~= nil and entry.session:isOpen()
end

-- Runs for every player whose data is ready, now or later.
function PlayerData.onReady(listener: (Player, Data) -> ())
	table.insert(readyListeners, listener)
	for player, entry in entries do
		task.spawn(listener, player, entry.data)
	end
end

-- Runs just before the final save. Must not pause.
function PlayerData.onLeaving(listener: (Player, Data) -> ())
	table.insert(leavingListeners, listener)
end

-- Saves right now. True only when it is safely stored.
function PlayerData.save(player: Player): boolean
	local entry = entries[player]
	return entry ~= nil and entry.session ~= nil and entry.session:save()
end

-- Gives a purchase and stores its receipt in the same write, so neither can exist without the
-- other. Returns true when it is safe to tell Roblox "granted". When false, Roblox asks again
-- later, and a purchase that was already given is recognized instead of given twice.
-- `grant` must finish at once, without pausing.
function PlayerData.grantPurchase(player: Player, purchaseId: string, grant: (Data) -> ()): boolean
	local entry = entries[player]
	if not entry or not entry.session or not entry.session:isOpen() then
		return false
	end
	local receipts = entry.data.Receipts
	if not table.find(receipts, purchaseId) then
		local ok, message = pcall(grant, entry.data)
		if not ok then
			warn(`[Save] Granting purchase {purchaseId} failed: {message}`)
			return false
		end
		table.insert(receipts, purchaseId)
		while #receipts > Settings.ReceiptsKept do
			table.remove(receipts, 1)
		end
	end
	return entry.session:save()
end

function PlayerData.start()
	store = openStore()
	Players.PlayerAdded:Connect(addPlayer)
	Players.PlayerRemoving:Connect(removePlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(addPlayer, player)
	end
	game:BindToClose(function()
		shuttingDown = true
		for player in table.clone(entries) do
			task.spawn(removePlayer, player)
		end
		local deadline = os.clock() + Settings.ShutdownSeconds
		while (next(releasing) or next(loading)) and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return PlayerData
