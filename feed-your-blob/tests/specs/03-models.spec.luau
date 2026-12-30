--!nonstrict
-- Checks every exported Blender batch against Roblox's limits and the game's own config.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local World = require("../engine/world")

return function(test, expect)
	local world = World.new():boot()
	local function config(name)
		return world:asServer(function()
			return world:requireModule(world.shared.Config[name])
		end)
	end
	local models = {}
	for _, file in fs.readDir("art/out") do
		if file:match("%.json$") then
			for name, parts in serde.decode("json", fs.readFile(`art/out/{file}`)) do
				expect.falsy(models[name], `{name} is exported twice`)
				models[name] = parts
			end
			expect.truthy(fs.isFile(`art/out/{file:gsub("json$", "fbx")}`), `{file} has no matching FBX`)
		end
	end

	test("every mesh is valid for Roblox", function()
		for name, parts in models do
			for partName, part in parts do
				local label = `{name}.{partName}`
				local triangles = #part.corners / 3
				expect.truthy(triangles > 0 and triangles <= 20000, `{label} has {triangles} triangles`)
				for axis = 1, 3 do
					expect.truthy(part.size[axis] > 0.01, `{label} is flat`)
					expect.truthy(part.size[axis] < 2048, `{label} is too big for one part`)
				end
				for index, corner in part.corners do
					if not (part.vertices[corner[1] + 1] and part.normals[corner[2] + 1] and part.colors[corner[3] + 1]) then
						error(`{label} corner {index} points at missing data`)
					end
				end
			end
		end
	end)

	test("the blob has every piece the game animates, and every form has its add-on", function()
		for _, part in { "Body", "EyeL", "EyeR", "LidL", "LidR", "Mouth", "Cheeks", "Drool" } do
			expect.truthy(models.Blob[part], `Blob is missing {part}`)
		end
		expect.truthy(models.Blob.Body.tint and models.Blob.LidL.tint, "body and lids must take the form color")
		for _, form in config("BlobConfig").Forms do
			if form.Id ~= "Plain" then
				expect.truthy(models[form.AddOn], `{form.Id} has no add-on model`)
			end
		end
	end)

	test("the blob faces forward (-Z) and is mirrored correctly", function()
		local blob = models.Blob
		expect.truthy(blob.EyeL.offset[3] < -1, "eyes should be on the front")
		expect.truthy(blob.EyeL.offset[1] > 0 and blob.EyeR.offset[1] < 0, "left and right are swapped")
		expect.near(blob.Body.size[2], 10, 0.8, "blob height")
	end)
end
