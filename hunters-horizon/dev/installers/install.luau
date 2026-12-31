--[[ HUNTER'S HORIZON - MILESTONE 1 - PACKAGE @PACKAGE@ (@COUNT@ scripts)
Paste everything into the Studio Command Bar and press Enter while the game is NOT running. ]]

--[[ Set this to true only to replace scripts that you or an older version have changed. ]]
local OVERWRITE_EXISTING = false

local PACKAGE = "@PACKAGE@"
local NEXT_STEP = "@NEXT@"
local FOLDERS = {@FOLDERS@}
local OTHERS = {@OTHERS@}
local SCRIPTS = {
@SCRIPTS@
}

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local RunService = game:GetService("RunService")
local ScriptEditorService = game:GetService("ScriptEditorService")

if RunService:IsRunning() then
	error("Stop the game first (Shift + F5). The installer works only in Edit mode.", 0)
end

--[[ Returns the child with this name and class, and a child that blocks the name. ]]
local function find(parent, name, class)
	local match, blocker, count = nil, nil, 0
	for _, child in parent:GetChildren() do
		if child.Name == name then
			if child.ClassName == class then
				match = match or child
				count += 1
			else
				blocker = child
			end
		end
	end
	return match, blocker, count
end

--[[ Walks to the parent of a path. Missing folders are created if `create` is set. ]]
local function getParent(path, create)
	local parts = string.split(path, "/")
	local current = game:GetService(parts[1])
	for index = 2, #parts - 1 do
		local child = current:FindFirstChildOfClass("StarterPlayerScripts")
		if parts[index] ~= "StarterPlayerScripts" then
			child = find(current, parts[index], "Folder")
		end
		if child == nil and create then
			child = Instance.new("Folder")
			child.Name = parts[index]
			child.Parent = current
		end
		if child == nil then
			return nil, parts[#parts]
		end
		current = child
	end
	return current, parts[#parts]
end

local wanted = {}
for _, path in FOLDERS do
	table.insert(wanted, { Class = "Folder", Path = path })
end
for _, entry in OTHERS do
	table.insert(wanted, entry)
end
for _, entry in SCRIPTS do
	table.insert(wanted, entry)
end

--[[ 1. Look for conflicts before anything is changed. ]]
local conflicts = {}
for _, entry in wanted do
	local parent, name = getParent(entry.Path, false)
	if parent ~= nil then
		local match, blocker, count = find(parent, name, entry.Class)
		if match == nil and blocker ~= nil then
			table.insert(conflicts, string.format("%s is a %s, but a %s is needed. Rename or delete it.", blocker:GetFullName(), blocker.ClassName, entry.Class))
		elseif count > 1 then
			table.insert(conflicts, string.format("%s exists %d times. Keep only one.", match:GetFullName(), count))
		end
	end
end
if #conflicts > 0 then
	error("Package " .. PACKAGE .. " was NOT installed. Nothing was changed. Please fix:\n- " .. table.concat(conflicts, "\n- "), 0)
end

local DEFAULTS = {
	[""] = true,
	['print("Hello world!")'] = true,
	["local module = {}\n\nreturn module"] = true,
}
local function normalize(source)
	return (string.gsub(string.gsub(source, "\r\n", "\n"), "%s+$", ""))
end

local created, updated, unchanged, kept = 0, 0, 0, {}

local function installScript(entry)
	local parent, name = getParent(entry.Path, true)
	local target = find(parent, name, entry.Class)
	if target == nil then
		target = Instance.new(entry.Class)
		target.Name = name
		if target:IsA("BaseScript") then
			target.Enabled = false
		end
		target.Source = entry.Source
		target.Parent = parent
		created += 1
		return
	end
	local current = normalize(target.Source)
	if current == normalize(entry.Source) then
		unchanged += 1
		return
	end
	if not DEFAULTS[current] and not OVERWRITE_EXISTING then
		table.insert(kept, target:GetFullName())
		return
	end
	if target:IsA("BaseScript") then
		target.Enabled = false
	end
	ScriptEditorService:UpdateSourceAsync(target, function()
		return entry.Source
	end)
	updated += 1
end

--[[ 2. Install. One Undo (Ctrl + Z) removes everything again. ]]
local recording = ChangeHistoryService:TryBeginRecording("HuntersHorizonPackage" .. PACKAGE, "Hunter's Horizon package " .. PACKAGE)
local ok, message = pcall(function()
	for _, path in FOLDERS do
		getParent(path .. "/", true)
	end
	for _, entry in OTHERS do
		local parent, name = getParent(entry.Path, true)
		if find(parent, name, entry.Class) == nil then
			local instance = Instance.new(entry.Class)
			instance.Name = name
			instance.Parent = parent
		end
	end
	for _, entry in SCRIPTS do
		installScript(entry)
	end
	@EXTRA@
end)
if recording ~= nil then
	local operation = if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel
	ChangeHistoryService:FinishRecording(recording, operation)
end
if not ok then
	error("Package " .. PACKAGE .. " failed and was undone: " .. tostring(message), 0)
end

--[[ 3. Report. ]]
print(string.format("[Hunter's Horizon] Package %s: %d scripts created, %d updated, %d already up to date.", PACKAGE, created, updated, unchanged))
if #kept > 0 then
	warn("[Hunter's Horizon] These scripts contain other code and were NOT changed:\n- " .. table.concat(kept, "\n- ")
		.. "\nTo replace them, write OVERWRITE_EXISTING = true at the top of the package and run it again.")
end
print("[Hunter's Horizon] Next: " .. NEXT_STEP)
return true
