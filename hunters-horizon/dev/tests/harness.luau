-- Test helpers: builds a place with the project scripts and drives a player.
local Setup = ...
local Harness = { Setup = Setup }
local passed, failed = 0, 0

local function splitPath(path) return string.split(path, "/") end

local function resolve(engine, path, create)
	local parts = splitPath(path)
	local current = engine.game:GetService(parts[1])
	for index = 2, #parts do
		local child = current:FindFirstChild(parts[index])
		if child == nil then
			if not create then return nil end
			child = engine.Create("Folder")
			child.Name = parts[index]
			child.Parent = current
		end
		current = child
	end
	return current
end

local function addScripts(engine)
	for _, path in Setup.Folders do resolve(engine, path, true) end
	for _, other in Setup.Others do
		local parts = splitPath(other[2])
		local name = table.remove(parts)
		local object = engine.Create(other[1])
		object.Name = name
		object.Parent = resolve(engine, table.concat(parts, "/"), true)
	end
	for _, item in Setup.Sources do
		local parts = splitPath(item.Path)
		local name = table.remove(parts)
		local object = engine.Create(item.Class)
		object.Name = name
		object.Source = item.Source
		object.Parent = resolve(engine, table.concat(parts, "/"), true)
	end
end

local FAKE_MODELS = {
	HH_TestPlatform = { { "HH_TestPlatform_Stone", 0, 0, 0, 20, 2, 20 } },
	HH_TestWall = { { "HH_TestWall_Rock", 0, 0, 0, 2, 20, 40 } },
	HH_TestTree = {
		{ "HH_TestTree_Trunk", 0, -5, 0, 4, 25, 4 },
		{ "HH_TestTree_Foliage", 0, 10, 0, 22, 15, 22 },
	},
	HH_TestBranch = { { "HH_TestBranch_Wood", 0, 0, 0, 12, 2, 5 } },
	HH_TestTarget = { { "HH_TestTarget_Wood", 0, 0, 0, 4, 6, 3 } },
	HH_TestArch = { { "HH_TestArch_Wood", 0, 0, 0, 16, 16, 3 } },
	HH_TestRock = { { "HH_TestRock_Dark", 0, 0, 0, 8, 7, 8 } },
}
local function addModels(engine, options)
	local folder = resolve(engine, "ServerStorage/HuntersHorizon/BlenderAssets/Testing", true)
	local V, CF = engine.CreateEnvironment(nil, "server").Vector3, engine.CreateEnvironment(nil, "server").CFrame
	for name, meshes in Setup.Models or FAKE_MODELS do
		if options.MissingModels and table.find(options.MissingModels, name) then continue end
		local model = engine.Create("Model")
		model.Name = name
		for _, mesh in meshes do
			local part = engine.Create("MeshPart")
			part.Name = mesh[1]
			part.Size = V.new(mesh[5], mesh[6], mesh[7])
			part.CFrame = CF.new(mesh[2], mesh[3], mesh[4])
			part.Parent = model
		end
		if options.ModelScale then model:ScaleTo(options.ModelScale) end
		model.Parent = folder
	end
end

-- StarterPlayerScripts and StarterGui are copied into every joining player.
local function copyStarter(engine, player)
	local gui = player:FindFirstChildOfClass("PlayerGui")
	for _, child in engine.game:GetService("StarterGui"):GetChildren() do child:Clone().Parent = gui end
	local container = engine.Create("PlayerScripts")
	container.Parent = player
	for _, child in engine.game:GetService("StarterPlayer").StarterPlayerScripts:GetChildren() do
		child:Clone().Parent = container
	end
	return container
end

function Harness.Start(options)
	options = options or {}
	local engine = Setup.NewEngine()
	engine.Latency = options.Latency or 0
	engine.Deferred = options.Deferred == true
	if options.Viewport then
		engine.game:GetService("Workspace").CurrentCamera.ViewportSize = options.Viewport(engine)
	end
	if options.Install then options.Install(engine) else addScripts(engine) end
	if not options.NoModels then addModels(engine, options) end
	local env = engine.CreateEnvironment(nil, "server")
	local Vector3, CFrame = env.Vector3, env.CFrame

	local world = {
		Engine = engine, Env = env, Vector3 = Vector3, CFrame = CFrame, Dt = options.Dt or 1 / 60,
		Workspace = engine.game:GetService("Workspace"),
	}
	if options.Configure then options.Configure(world) end
	if options.NoCourse then
		local config = resolve(engine, "ReplicatedStorage/HuntersHorizon/Shared/Config/TestingConfig")
		config.Source = string.gsub(config.Source, "Enabled = true", "Enabled = false", 1)
	end

	-- A simple floor for tests that do not need the course.
	local floor = engine.Create("Part")
	floor.Name = "Floor"
	floor.Anchored = true
	floor.Size = Vector3.new(2000, 10, 2000)
	floor.CFrame = CFrame.new(0, -5, 0)
	floor.Parent = world.Workspace

	local server = resolve(engine, "ServerScriptService/HuntersHorizon")
	engine.RunScript(server.ServerBootstrap, "server")
	engine.RunScript(server.Testing.MovementTestSetup, "server")

	local player = engine.AddPlayer("Hunter")
	engine.LocalPlayer = player
	engine.game:GetService("Players").LocalPlayer = player
	local container = copyStarter(engine, player)
	engine.SpawnPlayer(player)
	engine.RunScript(container.HuntersHorizon.ClientBootstrap, "client")

	world.Player = player
	world.Client = container.HuntersHorizon

	function world.Step(seconds, onFrame)
		local frames = math.max(1, math.floor(seconds / world.Dt + 0.5))
		for index = 1, frames do
			engine.Step(world.Dt)
			if onFrame then onFrame(index * world.Dt) end
		end
	end
	function world.Until(limit, condition)
		local elapsed = 0
		while elapsed < limit do
			engine.Step(world.Dt)
			elapsed += world.Dt
			if condition() then return elapsed end
		end
		return nil
	end
	function world.Character() return player.Character end
	function world.Root() return player.Character:FindFirstChild("HumanoidRootPart") end
	function world.Humanoid() return player.Character:FindFirstChildOfClass("Humanoid") end
	function world.Position() return world.Root().CFrame.Position end
	function world.Velocity() return world.Root().AssemblyLinearVelocity end
	function world.Controller(name) return engine.Require(world.Client.Controllers[name], "client") end
	function world.Service(name) return engine.Require(server.Services[name], "server") end
	function world.Shared(path) return engine.Require(resolve(engine, "ReplicatedStorage/HuntersHorizon/Shared/" .. path), "client") end
	function world.OnServer(fn) engine.AsSide("server", fn) engine.Flush() end
	function world.ServerStamina()
		local value
		engine.AsSide("server", function() value = player:GetAttribute("Stamina") end)
		return value
	end
	function world.CharacterAttribute(name)
		local value
		engine.AsSide("server", function() value = player.Character:GetAttribute(name) end)
		return value
	end
	function world.Place(x, y, z)
		world.OnServer(function() world.Service("MovementService").TeleportCharacter(player, CFrame.new(x, y, z)) end)
		world.Step(0.3)
	end
	function world.Box(name, position, size, tag)
		local part = engine.Create("Part")
		part.Name = name
		part.Anchored = true
		part.Size = size
		part.CFrame = CFrame.new(position)
		part.Parent = world.Workspace
		if tag then engine.game:GetService("CollectionService"):AddTag(part, tag) end
		return part
	end
	-- Walks in world direction (x, z) by turning the camera.
	function world.Walk(x, z)
		if x == nil then engine.Move = Vector3.zero return end
		engine.CameraYaw = math.atan2(-x, -z)
		engine.Move = Vector3.new(0, 0, -1)
	end
	world.Step(options.Settle or 1)
	return world
end

function Harness.Check(condition, message)
	if not condition then error(message or "check failed", 2) end
end
function Harness.Near(value, expected, tolerance, message)
	if type(value) ~= "number" or math.abs(value - expected) > tolerance then
		error(string.format("%s: expected %s +- %s, got %s", message or "value", tostring(expected), tostring(tolerance), tostring(value)), 2)
	end
end

function Harness.Test(name, fn)
	if Setup.Filter and Setup.Filter ~= "" and not string.find(name, Setup.Filter, 1, true) then return end
	local started = os.clock()
	local worlds = {}
	local start = Harness.Start
	Harness.Start = function(options)
		local world = start(options)
		table.insert(worlds, world)
		return world
	end
	local ok, message = xpcall(fn, function(text) return tostring(text) .. "\n" .. debug.traceback() end)
	Harness.Start = start
	for _, world in worlds do
		if #world.Engine.Errors > 0 then
			ok = false
			message = (if message then tostring(message) .. "\n" else "") .. #world.Engine.Errors .. " script errors, first: " .. world.Engine.Errors[1]
		end
	end
	if ok then
		passed += 1
		print(string.format("  ok    %-58s %.1fs", name, os.clock() - started))
	else
		failed += 1
		print("  FAILED " .. name .. "\n    " .. string.gsub(tostring(message), "\n", "\n    "))
	end
end
function Harness.Finish()
	print(if failed == 0 then string.format("ALL PASSED (%d tests)", passed) else string.format("%d FAILED, %d passed", failed, passed))
end
Harness.Resolve = resolve
Harness.AddScripts = addScripts
return Harness
