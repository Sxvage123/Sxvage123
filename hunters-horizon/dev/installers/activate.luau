--[[ HUNTER'S HORIZON - MILESTONE 1 - PACKAGE G (final activation)
Checks the complete installation and then switches the three start scripts on.
Paste everything into the Studio Command Bar while the game is NOT running. ]]

local FOLDERS = {@FOLDERS@}
local OTHERS = {@OTHERS@}
local SCRIPTS = {
@SCRIPTS@
}

local RunService = game:GetService("RunService")
if RunService:IsRunning() then
	error("Stop the game first (Shift + F5). The activation works only in Edit mode.", 0)
end

local errors, notes, startScripts = {}, {}, {}

local function find(path, class)
	local current = nil
	for index, name in string.split(path, "/") do
		if index == 1 then
			current = game:GetService(name)
		else
			local match = nil
			local isLast = index == #string.split(path, "/")
			for _, child in current:GetChildren() do
				if child.Name == name and (not isLast or child.ClassName == class) then
					if match ~= nil then
						table.insert(errors, child:GetFullName() .. " exists more than once. Delete the extra copy.")
					end
					match = match or child
				end
			end
			current = match
		end
		if current == nil then
			return nil
		end
	end
	return current
end

local function getChecksum(text)
	local sum = 7
	for index = 1, #text do
		sum = (sum * 31 + string.byte(text, index)) % 2147483647
	end
	return sum
end

for _, path in FOLDERS do
	if find(path, "Folder") == nil then
		table.insert(errors, "The folder " .. path .. " is missing. Run package A again.")
	end
end
for _, entry in OTHERS do
	if find(entry.Path, entry.Class) == nil then
		table.insert(errors, string.format("The %s %s is missing. Run package A again.", entry.Class, entry.Path))
	end
end

--[[ Every script: right place, right type, complete code. ]]
local complete = 0
for _, entry in SCRIPTS do
	local target = find(entry.Path, entry.Class)
	if target == nil then
		table.insert(errors, string.format("Script %d %s (%s) is missing. Run package %s again.", entry.Number, entry.Path, entry.Class, entry.Package))
		continue
	end
	local source = string.gsub(string.gsub(target.Source, "\r\n", "\n"), "%s+$", "")
	if string.sub(source, -#entry.Tail) ~= entry.Tail then
		table.insert(errors, string.format("Script %d %s is empty or incomplete. Delete it and run package %s again.", entry.Number, entry.Path, entry.Package))
		continue
	end
	if getChecksum(source) ~= entry.Checksum then
		table.insert(notes, string.format("Script %d %s was changed after the installation. That is fine if it was you.", entry.Number, entry.Path))
	end
	complete += 1
	if target:IsA("BaseScript") then
		table.insert(startScripts, target)
	end
end

local hud = find("StarterGui/HuntersHUD", "ScreenGui")
if hud ~= nil and hud.ResetOnSpawn then
	table.insert(errors, "HuntersHUD.ResetOnSpawn must be off. Run package A again.")
end
local StarterPlayer = game:GetService("StarterPlayer")
if not StarterPlayer.CharacterUseJumpPower or StarterPlayer.EnableMouseLockOption then
	table.insert(errors, "The StarterPlayer settings are missing. Run package A again.")
end

--[[ Blender models. The game also runs without them, but without a test course. ]]
local missing = {}
local assets = find("ServerStorage/HuntersHorizon/BlenderAssets/Testing", "Folder")
for _, name in {@MODELS@} do
	local model = assets and assets:FindFirstChild(name)
	if model == nil or not model:IsA("Model") or model:FindFirstChildWhichIsA("MeshPart", true) == nil then
		table.insert(missing, name)
	end
end

for _, note in notes do
	warn("[Hunter's Horizon] Note: " .. note)
end
if #errors > 0 then
	error("Activation stopped. The game was NOT switched on. Please fix:\n- " .. table.concat(errors, "\n- "), 0)
end

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local recording = ChangeHistoryService:TryBeginRecording("HuntersHorizonActivate", "Hunter's Horizon activation")
for _, target in startScripts do
	target.Enabled = true
end
if recording ~= nil then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end

print(string.format("[Hunter's Horizon] All %d scripts are complete. %d start scripts are switched on.", complete, #startScripts))
if #missing > 0 then
	warn("[Hunter's Horizon] Blender models still missing: " .. table.concat(missing, ", ")
		.. "\nWithout them there is no test course. Follow package B: run the Blender script, import the FBX files"
		.. " with the 3D Importer, then run the normalization command.")
else
	print("[Hunter's Horizon] All 7 Blender models are in place.")
end
if not workspace.StreamingEnabled then
	print("[Hunter's Horizon] Optional: click Workspace and switch StreamingEnabled on in the Properties window.")
end
print("[Hunter's Horizon] Ready. Press F5 to play.")
return true
