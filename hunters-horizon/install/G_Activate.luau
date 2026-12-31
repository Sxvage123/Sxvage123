--[[ HUNTER'S HORIZON - MILESTONE 1 - PACKAGE G (final activation)
Checks the complete installation and then switches the three start scripts on.
Paste everything into the Studio Command Bar while the game is NOT running. ]]

local FOLDERS = {
	"ReplicatedStorage/HuntersHorizon",
	"ReplicatedStorage/HuntersHorizon/Shared",
	"ReplicatedStorage/HuntersHorizon/Shared/Config",
	"ReplicatedStorage/HuntersHorizon/Shared/Types",
	"ReplicatedStorage/HuntersHorizon/Shared/Constants",
	"ReplicatedStorage/HuntersHorizon/Shared/Utilities",
	"ReplicatedStorage/HuntersHorizon/Remotes",
	"ReplicatedStorage/HuntersHorizon/Remotes/Movement",
	"ReplicatedStorage/HuntersHorizon/Assets",
	"ReplicatedStorage/HuntersHorizon/Assets/Animations",
	"ReplicatedStorage/HuntersHorizon/Assets/Animations/Movement",
	"ReplicatedStorage/HuntersHorizon/Assets/Sounds",
	"ReplicatedStorage/HuntersHorizon/Assets/Sounds/Movement",
	"ReplicatedStorage/HuntersHorizon/Assets/VFX",
	"ReplicatedStorage/HuntersHorizon/Assets/VFX/Movement",
	"ServerScriptService/HuntersHorizon",
	"ServerScriptService/HuntersHorizon/Services",
	"ServerScriptService/HuntersHorizon/Security",
	"ServerScriptService/HuntersHorizon/Testing",
	"ServerStorage/HuntersHorizon",
	"ServerStorage/HuntersHorizon/BlenderAssets",
	"ServerStorage/HuntersHorizon/BlenderAssets/Testing",
	"StarterPlayer/StarterPlayerScripts/HuntersHorizon",
	"StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers",
	"StarterPlayer/StarterPlayerScripts/HuntersHorizon/Movement",
	"StarterPlayer/StarterPlayerScripts/HuntersHorizon/Interface",
	"Workspace/World",
	"Workspace/World/ArcZones",
	"Workspace/World/ArcZones/WhaleIsland",
	"Workspace/World/ArcZones/WhaleIsland/Traversal",
	"Workspace/World/ArcZones/WhaleIsland/Traversal/TreeHopNodes",
	"Workspace/World/ArcZones/WhaleIsland/Traversal/WallRunSurfaces",
	"Workspace/World/ArcZones/WhaleIsland/Traversal/MovementCourse",
	"Workspace/World/ArcZones/WhaleIsland/Traversal/Checkpoints",
	"Workspace/Characters",
	"Workspace/Characters/Enemies",
	"Workspace/Characters/Bosses",
	"Workspace/Characters/TrainingDummies",
	"Workspace/Characters/FriendlyNPCs",
	"Workspace/Runtime",
	"Workspace/Runtime/VisualEffects",
	"Workspace/Testing",
	"Workspace/Testing/MovementCourse",
	"Workspace/Testing/CameraTargets",
	"Workspace/Testing/CombatArena",
	"Workspace/Testing/TestSpawnPoints",
}
local OTHERS = {
	{ Class = "RemoteEvent", Path = "ReplicatedStorage/HuntersHorizon/Remotes/Movement/MovementRequest" },
	{ Class = "RemoteEvent", Path = "ReplicatedStorage/HuntersHorizon/Remotes/Movement/MovementResponse" },
	{ Class = "ScreenGui", Path = "StarterGui/HuntersHUD" },
}
local SCRIPTS = {
	{ Number = 1, Package = "A", Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Types/SharedTypes", Checksum = 841983710, Tail = " = \"Keyboard\" | \"Gamepad\" | \"Touch\"\n\nreturn table.freeze({})" },
	{ Number = 2, Package = "A", Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Types/MovementTypes", Checksum = 683468326, Tail = "on: number,\n\tWallSide: WallSide?,\n}\n\nreturn table.freeze({})" },
	{ Number = 3, Package = "A", Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Types/CameraTypes", Checksum = 1477666799, Tail = "\"CharacterRemoved\"\n\t| \"NotEligible\"\n\nreturn table.freeze({})" },
	{ Number = 4, Package = "A", Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Constants/ActionNames", Checksum = 378122836, Tail = "ction == \"WallRunStop\"\nend\n\nreturn table.freeze(ActionNames)" },
	{ Number = 5, Package = "A", Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Constants/AttributeNames", Checksum = 196076506, Tail = "argetMaxHealth\",\n\t}),\n}\n\nreturn table.freeze(AttributeNames)" },
	{ Number = 6, Package = "A", Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Constants/TagNames", Checksum = 2066652292, Tail = "riendlyNPC = \"FriendlyNPC\",\n}\n\nreturn table.freeze(TagNames)" },
	{ Number = 7, Package = "A", Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Constants/StateNames", Checksum = 1949636809, Tail = "\tend\n\treturn Names.Idle\nend\n\nreturn table.freeze(StateNames)" },
	{ Number = 8, Package = "A", Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Config/MovementConfig", Checksum = 1981608568, Tail = "\n\t\tTreeHop = \"\",\n\t}),\n}\n\nreturn table.freeze(MovementConfig)" },
	{ Number = 9, Package = "A", Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Config/CameraConfig", Checksum = 1090727321, Tail = "seWhileLockedOn = true,\n}\n\nreturn table.freeze(CameraConfig)" },
	{ Number = 10, Package = "A", Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Config/HUDConfig", Checksum = 1620170398, Tail = "ducedEffects = false,\n\t}),\n}\n\nreturn table.freeze(HUDConfig)" },
	{ Number = 11, Package = "A", Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Config/ResourceConfig", Checksum = 1549920195, Tail = "ReplicationRate = 10,\n}\n\nreturn table.freeze(ResourceConfig)" },
	{ Number = 12, Package = "A", Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Config/TestingConfig", Checksum = 1250766760, Tail = "rtStyles = partStyles,\n}\n\nreturn table.freeze(TestingConfig)" },
	{ Number = 13, Package = "A", Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Utilities/Cleanup", Checksum = 1790007760, Tail = "}\n\t\tend,\n\t}\n\treturn signal\nend\n\nreturn table.freeze(Cleanup)" },
	{ Number = 14, Package = "A", Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Utilities/MathUtils", Checksum = 1113779694, Tail = "avity * time * time / 2)\nend\n\nreturn table.freeze(MathUtils)" },
	{ Number = 15, Package = "A", Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Utilities/RaycastUtils", Checksum = 267436546, Tail = "return reject(reason)\nend\n\nreturn table.freeze(RaycastUtils)" },
	{ Number = 16, Package = "A", Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Utilities/CooldownUtils", Checksum = 1319515059, Tail = ",\n\t}\n\treturn tracker\nend\n\nreturn table.freeze(CooldownUtils)" },
	{ Number = 17, Package = "A", Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Utilities/CharacterUtils", Checksum = 1380441825, Tail = "setid://\" .. digits\nend\n\nreturn table.freeze(CharacterUtils)" },
	{ Number = 18, Package = "A", Class = "ModuleScript", Path = "ReplicatedStorage/HuntersHorizon/Shared/Utilities/TargetUtils", Checksum = 934538631, Tail = "getUtils.IsAlive(info)\nend\n\nreturn table.freeze(TargetUtils)" },
	{ Number = 19, Package = "C", Class = "ModuleScript", Path = "ServerScriptService/HuntersHorizon/Security/RateLimiter", Checksum = 225033266, Tail = "rBuckets[player] = nil\nend\n\nreturn table.freeze(RateLimiter)" },
	{ Number = 20, Package = "C", Class = "ModuleScript", Path = "ServerScriptService/HuntersHorizon/Security/MovementValidator", Checksum = 593375223, Tail = " * deltaTime,\n\t}\nend\n\nreturn table.freeze(MovementValidator)" },
	{ Number = 21, Package = "C", Class = "ModuleScript", Path = "ServerScriptService/HuntersHorizon/Services/CharacterService", Checksum = 1125189894, Tail = "n records[player]\nend\n\nreturn table.freeze(CharacterService)" },
	{ Number = 22, Package = "C", Class = "ModuleScript", Path = "ServerScriptService/HuntersHorizon/Services/ResourceService", Checksum = 2056972883, Tail = "layer, false)\n\tend\nend\n\nreturn table.freeze(ResourceService)" },
	{ Number = 23, Package = "C", Class = "ModuleScript", Path = "ServerScriptService/HuntersHorizon/Services/MovementService", Checksum = 1210285818, Tail = "(destination)\n\tend\nend\n\nreturn table.freeze(MovementService)" },
	{ Number = 24, Package = "C", Class = "Script", Path = "ServerScriptService/HuntersHorizon/ServerBootstrap", Checksum = 632077393, Tail = "n] Server ready.\")\n\telse\n\t\tfail(\"startup\", message)\n\tend\nend" },
	{ Number = 25, Package = "C", Class = "Script", Path = "ServerScriptService/HuntersHorizon/Testing/MovementTestSetup", Checksum = 2034699252, Tail = "rvice:IsStudio() and TestingConfig.Enabled then\n\tbuild()\nend" },
	{ Number = 26, Package = "D", Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers/InputController", Checksum = 227826671, Tail = "\tisStarted = false\nend\n\nreturn table.freeze(InputController)" },
	{ Number = 27, Package = "D", Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers/CharacterController", Checksum = 1750656145, Tail = "tarted = false\nend\n\nreturn table.freeze(CharacterController)" },
	{ Number = 28, Package = "D", Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers/ResourceController", Checksum = 120260884, Tail = "Started = false\nend\n\nreturn table.freeze(ResourceController)" },
	{ Number = 29, Package = "D", Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Movement/Sprint", Checksum = 126519340, Tail = "aseSpeed = config.WalkSpeed\nend\n\nreturn table.freeze(Sprint)" },
	{ Number = 30, Package = "D", Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Movement/DoubleJump", Checksum = 790857053, Tail = "(0, jumpsUsed - 1)\n\tend\nend\n\nreturn table.freeze(DoubleJump)" },
	{ Number = 31, Package = "D", Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Movement/AirDash", Checksum = 545153373, Tail = "n\" then\n\t\treadyAt = 0\n\tend\nend\n\nreturn table.freeze(AirDash)" },
	{ Number = 32, Package = "D", Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Movement/WallRun", Checksum = 1468833017, Tail = "ty.Y, 0), velocity.Z)\n\tend\nend\n\nreturn table.freeze(WallRun)" },
	{ Number = 33, Package = "D", Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Movement/TreeHop", Checksum = 946457263, Tail = "cooldowns.Clear(node)\n\tend\nend\n\nreturn table.freeze(TreeHop)" },
	{ Number = 34, Package = "D", Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers/MovementController", Checksum = 773636226, Tail = "ump(bound)\n\tend\nend\n\nreturn table.freeze(MovementController)" },
	{ Number = 35, Package = "E", Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers/LockOnController", Checksum = 300248034, Tail = "isStarted = false\nend\n\nreturn table.freeze(LockOnController)" },
	{ Number = 36, Package = "E", Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers/CameraController", Checksum = 444011982, Tail = "isStarted = false\nend\n\nreturn table.freeze(CameraController)" },
	{ Number = 37, Package = "E", Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers/AnimationController", Checksum = 998895476, Tail = "tarted = false\nend\n\nreturn table.freeze(AnimationController)" },
	{ Number = 38, Package = "E", Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers/EffectsController", Checksum = 201564771, Tail = "sStarted = false\nend\n\nreturn table.freeze(EffectsController)" },
	{ Number = 39, Package = "F", Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Interface/ResourceBar", Checksum = 601771439, Tail = "t = parent\n\treturn bar\nend\n\nreturn table.freeze(ResourceBar)" },
	{ Number = 40, Package = "F", Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Interface/LockOnReticle", Checksum = 354529745, Tail = ",\n\t}\n\treturn reticle\nend\n\nreturn table.freeze(LockOnReticle)" },
	{ Number = 41, Package = "F", Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Interface/TreeHopIndicator", Checksum = 194448143, Tail = "\treturn indicator\nend\n\nreturn table.freeze(TreeHopIndicator)" },
	{ Number = 42, Package = "F", Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Interface/MobileControls", Checksum = 1033581024, Tail = "\t}\n\treturn controls\nend\n\nreturn table.freeze(MobileControls)" },
	{ Number = 43, Package = "F", Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Interface/HUDBuilder", Checksum = 1561554828, Tail = "= screenGui\n\treturn hud\nend\n\nreturn table.freeze(HUDBuilder)" },
	{ Number = 44, Package = "F", Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers/HUDController", Checksum = 1616196064, Tail = "l\n\tisStarted = false\nend\n\nreturn table.freeze(HUDController)" },
	{ Number = 45, Package = "F", Class = "LocalScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/ClientBootstrap", Checksum = 1345714051, Tail = ")\n\telse\n\t\treportProblem(\"ClientBootstrap\", message)\n\tend\nend" },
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
for _, name in { "HH_TestPlatform", "HH_TestWall", "HH_TestTree", "HH_TestBranch", "HH_TestTarget", "HH_TestArch", "HH_TestRock" } do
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
