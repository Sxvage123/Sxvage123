--!nonstrict
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local World = require("../engine/world")
local Vector3, CFrame, Color3 = roblox.Vector3, roblox.CFrame, roblox.Color3

return function(test, expect)
	-- Starts a client and hands over its copy of the Models module.
	local function client(options, prepare)
		local world = World.new(options):boot()
		local player = world:join()
		local context = world.clients[player].context
		if prepare then prepare(world) end
		local out = { world = world, context = context }
		function out.run(fn)
			local result
			world:asContext(context, function()
				world.task.spawn(function() result = table.pack(fn(out.Models)) end)
			end)
			world:step(20)
			world:assertClean()
			return table.unpack(result or {}, 1, result and result.n or 0)
		end
		world:asContext(context, function() out.Models = world:requireModule(world.shared.Models) end)
		return out
	end
	local function exports()
		local all = {}
		for _, file in fs.readDir("art/out") do
			if file:match("%.json$") then
				for name, parts in serde.decode("json", fs.readFile(`art/out/{file}`)) do all[name] = parts end
			end
		end
		return all
	end

	test("packed meshes match the Blender export triangle for triangle", function()
		local c = client()
		local Decoder = c.world:asContext(c.context, function() return c.world:requireModule(c.world.shared.Models.MeshDecoder) end)
		local checked = 0
		for name, parts in exports() do
			for partName, part in parts do
				local label = `{name}.{partName}`
				local value = c.world.shared.MeshData:FindFirstChild(name):FindFirstChild(partName)
				local size = Vector3.new(table.unpack(part.size))
				local data = Decoder.decode(value.Value, size)
				expect.equal(#data.Faces * 3, #part.corners, `{label} triangles`)
				expect.equal(#data.Vertices, #part.vertices, `{label} vertices`)
				local center = Vector3.new(table.unpack(part.center))
				for index, vertex in part.vertices do
					local off = (data.Vertices[index] - (Vector3.new(table.unpack(vertex)) - center)).Magnitude
					if off > 0.002 + size.Magnitude / 60000 then error(`{label} vertex {index} moved {off} studs`) end
				end
				for index, face in data.Faces do
					for corner = 1, 3 do
						local source = part.corners[(index - 1) * 3 + corner]
						if face[corner] ~= source[1] + 1 or data.FaceNormals[index][corner] ~= source[2] + 1 or data.FaceColors[index][corner] ~= source[3] + 1 then
							error(`{label} triangle {index} does not match`)
						end
					end
				end
				for index, color in part.colors do
					local got = data.Colors[index]
					if math.abs(got.R * 255 - color[1]) + math.abs(got.G * 255 - color[2]) + math.abs(got.B * 255 - color[3]) > 0.1 then
						error(`{label} color {index} does not match`)
					end
				end
				checked += 1
			end
		end
		expect.truthy(checked >= 28, `only {checked} parts were checked`)
	end)

	test("no triangle is inside out", function()
		local c = client()
		local Decoder = c.world:asContext(c.context, function() return c.world:requireModule(c.world.shared.Models.MeshDecoder) end)
		for name, parts in exports() do
			for partName, part in parts do
				local data = Decoder.decode(c.world.shared.MeshData:FindFirstChild(name):FindFirstChild(partName).Value, Vector3.new(table.unpack(part.size)))
				-- Weighted by area, since slivers can legitimately disagree with a smoothed normal.
				local right, wrong = 0, 0
				for index, face in data.Faces do
					local a, b, d = data.Vertices[face[1]], data.Vertices[face[2]], data.Vertices[face[3]]
					local outward = (b - a):Cross(d - a)
					local ids = data.FaceNormals[index]
					local painted = data.Normals[ids[1]] + data.Normals[ids[2]] + data.Normals[ids[3]]
					if outward:Dot(painted) > 0 then right += outward.Magnitude else wrong += outward.Magnitude end
				end
				expect.truthy(wrong < right * 0.002, `{name}.{partName}: {wrong / (right + wrong) * 100}% is inside out`)
			end
		end
	end)

	test("damaged mesh data is refused instead of drawing garbage", function()
		local c = client()
		local Decoder = c.world:asContext(c.context, function() return c.world:requireModule(c.world.shared.Models.MeshDecoder) end)
		local good = c.world.shared.MeshData.Food_Grape.Grape.Value
		for _, bad in { "", "abc", good:sub(1, -5), "!" .. good:sub(2), good .. "AAAA" } do
			expect.falsy((pcall(Decoder.decode, bad, Vector3.one)))
		end
	end)

	test("path 2: a player's device builds the real blob from packed data", function()
		local c = client()
		local rig = c.run(function(Models) return Models.build("Blob") end)
		expect.equal(c.Models.sourceOf("Blob", "Body"), "packed")
		expect.equal(#rig.Model:GetChildren(), 8)
		for name, part in rig.Parts do expect.falsy(part:HasTag("Placeholder"), `{name} is a placeholder`) end
		-- The size Roblox measures from the mesh must agree with the manifest.
		expect.near((rig.Parts.Body.Size - Vector3.new(12.687, 10.05, 11.7684)).Magnitude, 0, 0.01)
		-- Standing at the origin: feet on the ground, eyes on the front.
		expect.near(rig.Parts.Body.Position.Y - rig.Parts.Body.Size.Y / 2, 0, 0.01)
		expect.truthy(rig.Parts.EyeL.Position.Z < -2)
		for _, part in rig.Model:GetChildren() do
			expect.truthy(part.Anchored and not part.CanCollide and not part.CanTouch and not part.CanQuery, part.Name)
		end
		expect.equal(c.world.meshesAlive, 0, "editable meshes should be released after converting")
	end)

	test("a second copy reuses the first build", function()
		local c = client()
		c.run(function(Models)
			for _ = 1, 5 do Models.build("Food_Burger") end
		end)
		local before = c.world.instances.count
		c.run(function(Models) Models.build("Food_Burger") end)
		expect.truthy(c.world.instances.count - before <= 3, "cloning should not rebuild the mesh")
	end)

	test("two callers at the same moment share one build and both get a model", function()
		local c = client()
		local a, b = c.run(function(Models)
			local first, second
			c.world.task.spawn(function() first = Models.build("Food_Donut") end)
			second = Models.build("Food_Donut")
			c.world.task.wait(1)
			return first, second
		end)
		expect.truthy(a and b and a ~= b)
		expect.truthy(a.Parts.Donut ~= b.Parts.Donut)
	end)

	test("path 1: imported assets win, at any scale, wherever the importer left them", function()
		local c = client(nil, function(world)
			local new = world.environment.Instance.new
			local assets, wrapper = new("Folder"), new("Model")
			assets.Name, wrapper.Name = "Assets", "Food"
			wrapper.Parent, assets.Parent = assets, world:service("ReplicatedStorage")
			local part = world.instances.create("MeshPart")
			part.Name = "Food_Grape"
			-- 100 times too big and far away, the classic import mistake.
			local info = world:asServer(function() return world:requireModule(world.shared.MeshData.Manifest) end).Food_Grape.Grape
			part.Size = Vector3.new(table.unpack(info.Size)) * 100
			part.CFrame = CFrame.new(5000, 2, 1)
			part.Parent = wrapper
		end)
		local rig = c.run(function(Models) return Models.build("Food_Grape") end)
		expect.equal(c.Models.sourceOf("Food_Grape", "Grape"), "asset")
		expect.truthy(rig.Parts.Grape.Size.Magnitude < 6)
		expect.near(rig.Parts.Grape.Position.X, 0, 0.5)
	end)

	test("an outdated or turned import is ignored with a clear warning", function()
		local c = client(nil, function(world)
			local assets = world.environment.Instance.new("Folder")
			assets.Name, assets.Parent = "Assets", world:service("ReplicatedStorage")
			local part = world.instances.create("MeshPart")
			part.Name, part.Size, part.Parent = "Food_Fry", Vector3.new(1, 9, 1), assets
		end)
		c.run(function(Models) return Models.build("Food_Fry") end)
		expect.equal(c.Models.sourceOf("Food_Fry", "Fry"), "packed")
		expect.truthy(c.world.warnings[1]:find("wrong shape"))
	end)

	test("path 3: with runtime meshes blocked, gray blocks of the right size appear and nothing breaks", function()
		for _, mode in { "denied", "budget" } do
			local c = client(nil, function(world) world.meshMode = mode end)
			local rig = c.run(function(Models)
				Models.build("Food_Milk")
				return Models.build("Blob")
			end)
			expect.equal(c.Models.sourceOf("Blob", "Body"), "placeholder")
			expect.truthy(rig.Parts.Body:HasTag("Placeholder"))
			expect.near(rig.Parts.Body.Size.Y, 10.05, 0.01)
			expect.equal(#c.world.warnings, 1, "one warning is enough")
		end
	end)

	test("an unknown model name gives a placeholder, not an error", function()
		local c = client()
		local rig = c.run(function(Models) return Models.build("Sandwich") end)
		expect.truthy(rig.Parts.Missing:HasTag("Placeholder"))
		expect.truthy(c.world.warnings[1]:find("Sandwich"))
	end)

	test("phones that cannot convert meshes still get real models", function()
		local c = client({ noOpaqueMeshes = true })
		c.run(function(Models) return Models.build("Food_Cookie") end)
		expect.equal(c.Models.sourceOf("Food_Cookie", "Cookie"), "packed")
		expect.equal(c.world.meshesAlive, 1, "the mesh must stay alive when it could not be converted")
	end)

	test("building visuals on the server is caught", function()
		local world = World.new():boot()
		world:asServer(function()
			world.task.spawn(function() world:requireModule(world.shared.Models).build("Food_Grape") end)
		end)
		world:step(2)
		expect.truthy(world.warnings[1] and world.warnings[1]:find("CHECKERBOARD"))
	end)

	test("rigs move, scale, squash, tint and blink around the right points", function()
		local c = client()
		local rig = c.run(function(Models) return Models.build("Blob") end)
		rig:place(CFrame.new(100, 5, 0) * CFrame.Angles(0, math.rad(180), 0), 2)
		expect.near(rig.Parts.Body.Size.Y, 20.1, 0.01)
		expect.near(rig.Parts.Body.Position.Y, 5 + 10.05, 0.01)
		expect.truthy(rig.Parts.EyeL.Position.Z > 4, "turned around, the eyes face +Z")
		rig:place(CFrame.new(100, 5, 0), 2, Vector3.new(1.2, 0.5, 1.2))
		expect.near(rig.Parts.Body.Position.Y - rig.Parts.Body.Size.Y / 2, 5, 0.01, "squashing must keep its feet on the ground")

		rig:place(CFrame.identity, 1)
		local eye = rig.Parts.EyeL.Position
		local open = rig.Parts.LidL.Position
		rig:turn("LidL", CFrame.Angles(math.rad(-120), 0, 0))
		local shut = rig.Parts.LidL.Position
		expect.truthy(shut.Z < open.Z, "a closing lid moves to the front")
		local info = c.Models.info("Blob")
		expect.near((shut - info.LidL.Offset).Magnitude, info.LidL.Center.Magnitude, 0.01, "the lid must swing around the eye")
		expect.near((eye - info.EyeL.Offset).Magnitude, info.EyeL.Center.Magnitude, 0.01)

		rig:tint(Color3.fromRGB(255, 0, 0))
		expect.equal(rig.Parts.Body.Color, Color3.fromRGB(255, 0, 0))
		expect.equal(rig.Parts.LidR.Color, Color3.fromRGB(255, 0, 0))
		expect.equal(rig.Parts.EyeL.Color, Color3.new(1, 1, 1), "eyes keep their own colors")
	end)

	test("the installer stops at once when Roblox would refuse everything", function()
		for _, failure in { { Code = "PermissionDenied", Message = "no" }, "lacks capability AssetCreateUpdate" } do
			local world = World.new()
			world.isEdit = true
			world.shared = world:mount("src/shared", world:service("ReplicatedStorage"), "Shared")
			world.uploadFailure = function() return failure end
			world:asServer(function()
				world.task.spawn(function() world:requireModule(world.shared.Models.Installer).run() end)
			end)
			world:step(30)
			world:assertClean()
			expect.equal(world.uploadCalls, 1)
			expect.equal(world.meshesAlive, 0)
		end
	end)

	test("the one-line installer uploads everything once, survives rate limits, and can resume", function()
		local world = World.new()
		world.isEdit = true
		world.shared = world:mount("src/shared", world:service("ReplicatedStorage"), "Shared")
		world.uploadFailure = function(call, name)
			if call == 3 then return { Code = "RateLimited", RetryAfter = 45, Message = "slow down" } end
			if call == 6 then return { Code = "UploadFailed", Retryable = true, Message = "network" } end
			if name == "Food_Milk" then return { Code = "ContentRejected", Message = "nope" } end
			return nil
		end
		local installed, failed
		local function run()
			world:asServer(function()
				world.task.spawn(function() installed, failed = world:requireModule(world.shared.Models.Installer).run() end)
			end)
			world:step(200)
			world:assertClean()
		end
		run()
		local total = 0
		for _, parts in exports() do for _ in parts do total += 1 end end
		expect.equal(failed, 1)
		expect.equal(installed, total - 1)
		world.uploadFailure = nil
		run()
		expect.equal(installed, 1, "the second run should only fill the gap")
		expect.equal(#world:service("ReplicatedStorage").Assets:GetChildren(), total)

		-- Now play the game with those assets and runtime meshes switched off.
		world.isEdit, world.meshMode = false, "denied"
		local player = world:join()
		local wanted = exports()
		world:asContext(world.clients[player].context, function()
			world.task.spawn(function()
				local Models = world:requireModule(world.shared.Models)
				for name in wanted do Models.build(name) end
				for name, parts in wanted do
					for part in parts do expect.equal(Models.sourceOf(name, part), "asset", `{name}.{part}`) end
				end
				world.done = true
			end)
		end)
		world:step(5)
		world:assertClean()
		expect.truthy(world.done)
	end)
end
