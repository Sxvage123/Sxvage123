--!strict
-- Builds real Roblox meshes from the packed Blender data.
--
-- Roblox does not send runtime-built meshes from the server to players (they show up as a
-- checkerboard), so visuals are always built on each player's own device.
local AssetService = game:GetService("AssetService")

local MeshDecoder = require(script.Parent.MeshDecoder)

local MeshBuilder = {}

local function remap(lists: { { number } }, ids: { any }): { { any } }
	local result = table.create(#lists)
	for index, list in lists do
		result[index] = { ids[list[1]], ids[list[2]], ids[list[3]] }
	end
	return result
end

-- Throws if Roblox refuses, for example when a phone is out of mesh memory.
function MeshBuilder.editable(text: string, size: Vector3): EditableMesh
	local data = MeshDecoder.decode(text, size)
	local mesh = AssetService:CreateEditableMesh()
	if not mesh then
		error("out of memory for runtime meshes")
	end
	local ok, problem = pcall(function()
		local opaque = table.create(#data.Colors, 1)
		local vertexIds = mesh:BatchAdd(Enum.MeshAttribute.Vertex, data.Vertices)
		local normalIds = mesh:BatchAdd(Enum.MeshAttribute.Normal, data.Normals)
		local colorIds = mesh:BatchAdd(Enum.MeshAttribute.Color, data.Colors, opaque)
		local faceIds = mesh:BatchAdd(Enum.MeshAttribute.Face, remap(data.Faces, vertexIds))
		mesh:BatchSetFaceAttributes(faceIds, remap(data.FaceNormals, normalIds))
		mesh:BatchSetFaceAttributes(faceIds, remap(data.FaceColors, colorIds))
		mesh:RemoveUnused()
	end)
	if not ok then
		mesh:Destroy()
		error(problem, 0)
	end
	return mesh
end

local PART_OPTIONS = {
	-- Visuals never collide: the map has its own simple invisible collision parts.
	CollisionFidelity = Enum.CollisionFidelity.Box,
	RenderFidelity = Enum.RenderFidelity.Automatic,
}

function MeshBuilder.fromContent(content: Content): MeshPart
	return AssetService:CreateMeshPartAsync(content, PART_OPTIONS)
end

function MeshBuilder.build(text: string, size: Vector3): MeshPart
	local mesh = MeshBuilder.editable(text, size)
	local editable = Content.fromObject(mesh)

	-- Roblox recommends converting meshes that will not change again: it frees most of their memory.
	local converted, part = pcall(function()
		local result, content = AssetService:CreateDataModelContentAsync(editable)
		return if result == Enum.CreateContentResult.Success then MeshBuilder.fromContent(content) else nil
	end)
	if converted and part then
		mesh:Destroy()
		return part
	end
	return MeshBuilder.fromContent(editable)
end

return MeshBuilder
