local H = ...
local Check, Near = H.Check, H.Near
local Setup = H.Setup
local ORDER = { "A_Install_Foundation.luau", "C_Install_Server.luau", "D_Install_Movement.luau", "E_Install_LockOn_Camera.luau", "F_Install_HUD.luau" }

local function run(engine, name, change)
	local source = Setup.Installers[name]
	if change then source = change(source) end
	return pcall(engine.RunCommand, source, name)
end
local function installAll(engine)
	for _, name in ORDER do
		local ok, message = run(engine, name)
		if not ok then error(message) end
	end
end
local function find(engine, path)
	local current = nil
	for index, name in string.split(path, "/") do
		current = if index == 1 then engine.game:GetService(name) else current:FindFirstChild(name)
		if current == nil then return nil end
	end
	return current
end
local function count(engine)
	local total = 0
	for _, name in { "ReplicatedStorage", "ServerScriptService", "ServerStorage", "StarterGui", "StarterPlayer", "Workspace" } do
		total += #engine.game:GetService(name):GetDescendants()
	end
	return total
end

-- Imports like the 3D Importer: one Model per file, any scale, in Workspace.
local function import(engine, options)
	options = options or {}
	local env = engine.CreateEnvironment(nil, "server")
	local offset = 0
	for name, meshes in Setup.Models do
		if options.Skip == name then continue end
		offset += 40
		local model = engine.Create("Model")
		model.Name = name
		for _, mesh in meshes do
			local part = engine.Create("MeshPart")
			part.Name = mesh[1]
			part.Size = env.Vector3.new(mesh[5], mesh[6], mesh[7])
			part.CFrame = env.CFrame.new(mesh[2] + offset, mesh[3], mesh[4])
			if options.Merged == name then
				part.Name = name
				part.Size = env.Vector3.new(20, 2, 20)
			end
			if options.Nested then
				local inner = engine.Create("Model")
				inner.Name = mesh[1]
				part.Parent = inner
				inner.Parent = model
			elseif options.Loose then
				part.Parent = engine.game:GetService("Workspace")
			else
				part.Parent = model
			end
			if options.Merged == name then break end
		end
		if options.Loose then model:Destroy() continue end
		if options.Scale then model:ScaleTo(options.Scale) end
		model.Parent = options.Parent or engine.game:GetService("Workspace")
	end
end

H.Test("packages build the complete project and it plays", function()
	local w = H.Start({ NoModels = true, Install = function(engine)
		installAll(engine)
		Check(#engine.Warnings == 0, "warning " .. tostring(engine.Warnings[1]))
		for _, folder in Setup.Folders do Check(find(engine, folder) ~= nil, folder) end
		for _, entry in Setup.Sources do
			local target = find(engine, entry.Path)
			Check(target ~= nil and target.ClassName == entry.Class, entry.Path)
			Check((string.gsub(target.Source, "%s+$", "")) == (string.gsub(entry.Source, "%s+$", "")), "source " .. entry.Path)
			if entry.Class ~= "ModuleScript" then Check(target.Enabled == false, "disabled before activation") end
		end
		-- Installing again changes nothing.
		local before = count(engine)
		installAll(engine)
		Check(count(engine) == before, "no duplicates")
		-- Models
		import(engine, { Scale = 0.01 })
		local ok, message = run(engine, "B_Normalize_Models.luau")
		Check(ok, tostring(message))
		Check(#engine.Warnings == 0, "normalize: " .. tostring(engine.Warnings[1]))
		Check(string.find(engine.Prints[#engine.Prints], "7 of 7", 1, true), engine.Prints[#engine.Prints])
		Check(string.find(engine.Prints[#engine.Prints], "corrected", 1, true), "scale is reported")
		ok, message = run(engine, "G_Activate.luau")
		Check(ok, tostring(message))
		Check(#engine.Warnings == 0, "activation: " .. tostring(engine.Warnings[1]))
		Check(find(engine, "ServerScriptService/HuntersHorizon/ServerBootstrap").Enabled, "server on")
		Check(find(engine, "StarterPlayer/StarterPlayerScripts/HuntersHorizon/ClientBootstrap").Enabled, "client on")
		Check(find(engine, "ServerScriptService/HuntersHorizon/Testing/MovementTestSetup").Enabled, "course on")
		local player = engine.game:GetService("StarterPlayer")
		Check(player.CharacterUseJumpPower and not player.EnableMouseLockOption and player.CameraMaxZoomDistance == 24, "properties")
		-- A later package run keeps an active game active.
		installAll(engine)
		Check(find(engine, "ServerScriptService/HuntersHorizon/ServerBootstrap").Enabled, "still on")
	end })
	Check(#w.Engine.Warnings == 0, "course: " .. tostring(w.Engine.Warnings[1]))
	Near(w.Position().Y, 64, 0.5, "on the course")
	w.Walk(0, -1)
	w.Engine.Tap("Q")
	w.Step(0.1)
	Check(w.Controller("MovementController").GetMovementState() == "Dashing", "dash works")
end)

local function newEngine()
	local engine = Setup.NewEngine()
	return engine, engine.CreateEnvironment(nil, "server")
end

H.Test("conflicts stop the installer before anything changes", function()
	local engine = newEngine()
	local wrong = engine.Create("Part")
	wrong.Name = "HuntersHorizon"
	wrong.Parent = engine.game:GetService("ServerStorage")
	local before = count(engine)
	local ok, message = run(engine, ORDER[1])
	Check(not ok and string.find(message, "HuntersHorizon is a Part, but a Folder is needed", 1, true), tostring(message))
	Check(count(engine) == before, "nothing changed")
	wrong:Destroy()
	Check(run(engine, ORDER[1]), "works after the fix")
end)

H.Test("own scripts and content are preserved", function()
	local engine = newEngine()
	local folder = engine.Create("Folder")
	folder.Name = "HuntersHorizon"
	folder.Parent = engine.game:GetService("ServerScriptService")
	local mine = engine.Create("Script")
	mine.Name = "ServerBootstrap"
	mine.Source = "print('my work')"
	mine.Parent = folder
	local extra = engine.Create("Part")
	extra.Name = "MyPart"
	extra.Parent = folder
	Check(run(engine, ORDER[2]), "runs")
	Check(mine.Source == "print('my work')" and mine.Enabled, "not overwritten")
	Check(string.find(engine.Warnings[1], "ServerScriptService.HuntersHorizon.ServerBootstrap", 1, true), "reported")
	Check(extra.Parent == folder, "content stays")
	-- Activation must refuse the foreign script.
	for index, name in ORDER do if index ~= 2 then run(engine, name) end end
	local ok, message = run(engine, "G_Activate.luau")
	Check(not ok and string.find(message, "ServerBootstrap is empty or incomplete", 1, true), tostring(message))
	Check(not find(engine, "StarterPlayer/StarterPlayerScripts/HuntersHorizon/ClientBootstrap").Enabled, "nothing is switched on")
	Check(run(engine, ORDER[2], function(source)
		return (string.gsub(source, "OVERWRITE_EXISTING = false", "OVERWRITE_EXISTING = true", 1))
	end), "overwrite")
	Check(mine.Source ~= "print('my work')" and mine.Enabled == false, "replaced on request")
	-- Default and empty scripts are filled in.
	mine.Source = 'print("Hello world!")\n'
	run(engine, ORDER[2])
	Check(#mine.Source > 500, "default text is replaced")
end)

H.Test("activation lists what is missing", function()
	local engine = newEngine()
	local ok, message = run(engine, "G_Activate.luau")
	Check(not ok and string.find(message, "Run package A again", 1, true), tostring(message))
	installAll(engine)
	find(engine, "ReplicatedStorage/HuntersHorizon/Shared/Config/HUDConfig"):Destroy()
	ok, message = run(engine, "G_Activate.luau")
	Check(not ok and string.find(message, "HUDConfig (ModuleScript) is missing. Run package A again", 1, true), tostring(message))
	run(engine, ORDER[1])
	local config = find(engine, "ReplicatedStorage/HuntersHorizon/Shared/Config/MovementConfig")
	config.Source = string.gsub(string.gsub(config.Source, "WalkSpeed = 16", "WalkSpeed = 18"), "\n", "\r\n")
	ok, message = run(engine, "G_Activate.luau")
	Check(ok, tostring(message))
	Check(string.find(engine.Warnings[1], "MovementConfig was changed", 1, true), engine.Warnings[1])
	Check(string.find(engine.Warnings[2], "Blender models still missing: HH_TestPlatform", 1, true), engine.Warnings[2])
	config.Source = string.sub(config.Source, 1, 900)
	ok, message = run(engine, "G_Activate.luau")
	Check(not ok and string.find(message, "incomplete", 1, true), tostring(message))
end)

H.Test("everything refuses to run in a running game", function()
	local engine = newEngine()
	engine.Running = true
	for name in Setup.Installers do
		if name == "B_Optional_TreeHopNodes.luau" then continue end
		local ok, message = run(engine, name)
		Check(not ok and string.find(message, "Stop the game first", 1, true), name .. ": " .. tostring(message))
	end
end)

H.Test("normalization: loose, nested, merged, missing, twice", function()
	for _, options in { { Loose = true }, { Nested = true }, { Scale = 3.28 } } do
		local engine = newEngine()
		run(engine, ORDER[1])
		import(engine, options)
		run(engine, "B_Normalize_Models.luau")
		local folder = find(engine, "ServerStorage/HuntersHorizon/BlenderAssets/Testing")
		Check(#engine.Warnings == 0 and #folder:GetChildren() == 7, "templates: " .. tostring(engine.Warnings[1]))
		for _, model in folder:GetChildren() do
			Check(model:IsA("Model"), model.Name)
			for _, part in model:GetChildren() do Check(part:IsA("MeshPart") and part.Anchored, "mesh " .. part.Name) end
		end
		for _, item in find(engine, "Workspace"):GetChildren() do Check(not string.find(item.Name, "HH_Test"), "left over " .. item.Name) end
		Near(folder.HH_TestTree:GetExtentsSize().Y, 35, 0.1, "tree height")
		local before = count(engine)
		run(engine, "B_Normalize_Models.luau")
		Check(#engine.Warnings == 0 and count(engine) == before, "second run")
		-- A new import replaces the old one.
		import(engine, {})
		run(engine, "B_Normalize_Models.luau")
		Check(count(engine) == before, "replaced")
	end
	local engine = newEngine()
	run(engine, ORDER[1])
	import(engine, { Skip = "HH_TestRock", Merged = "HH_TestPlatform" })
	run(engine, "B_Normalize_Models.luau")
	Check(string.find(engine.Warnings[1], "HH_TestRock: MISSING", 1, true) and string.find(engine.Warnings[1], "6 of 7", 1, true), engine.Warnings[1])
	Check(string.find(engine.Warnings[1], "merged into one mesh", 1, true), engine.Warnings[1])
end)

H.Test("tree-hop helper marks a selected branch", function()
	local engine, env = newEngine()
	run(engine, ORDER[1])
	import(engine, {})
	local branch = find(engine, "Workspace/HH_TestBranch")
	engine.Selected = { branch }
	local ok, message = run(engine, "B_Optional_TreeHopNodes.luau")
	Check(ok, tostring(message))
	run(engine, "B_Optional_TreeHopNodes.luau")
	local nodes = engine.game:GetService("CollectionService"):GetTagged("TreeHopNode")
	Check(#nodes == 1, "one node " .. #nodes)
	local cf, size = branch:GetBoundingBox()
	Near(nodes[1].WorldPosition.Y, cf.Position.Y + size.Y / 2, 0.05, "on the surface")
	Check(branch.TreeHopCollider.Transparency == 1, "invisible")
end)

H.Test("fallback: every package also works as a temporary ModuleScript", function()
	local engine = newEngine()
	for _, name in ORDER do
		local module = engine.Create("ModuleScript")
		module.Name = "HHInstaller"
		module.Source = Setup.Installers[name]
		module.Parent = engine.game:GetService("ServerStorage")
		engine.RunCommand("require(game.ServerStorage.HHInstaller:Clone())", "fallback")
		module:Destroy()
	end
	Check(run(engine, "G_Activate.luau"), "activation")
	Check(#engine.Warnings == 1 and string.find(engine.Warnings[1], "Blender models still missing", 1, true), engine.Warnings[1])
end)
