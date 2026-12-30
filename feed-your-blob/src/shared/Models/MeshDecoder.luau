--!strict
-- Turns the packed text from art/encode.py back into vertices, normals, colors and triangles.
export type MeshData = {
	Vertices: { Vector3 },
	Normals: { Vector3 },
	Colors: { Color3 },
	-- Three IDs per triangle, counting from 1, ready for EditableMesh.
	Faces: { { number } },
	FaceNormals: { { number } },
	FaceColors: { { number } },
}

local MeshDecoder = {}

local DECODE = table.create(256, -1)
do
	local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	for index = 1, #alphabet do
		DECODE[string.byte(alphabet, index) + 1] = index - 1
	end
end

function MeshDecoder.base64(text: string): buffer
	local length = #text
	assert(length > 0 and length % 4 == 0, "mesh data is cut short")
	local padding = if string.sub(text, -2) == "==" then 2 elseif string.sub(text, -1) == "=" then 1 else 0
	local out = buffer.create(length // 4 * 3 - padding)
	local at, size = 0, buffer.len(out)
	for index = 1, length, 4 do
		local a, b, c, d = string.byte(text, index, index + 3)
		local last = index + 3 >= length
		local v1, v2 = DECODE[a + 1], DECODE[b + 1]
		local v3 = if last and padding == 2 then 0 else DECODE[c + 1]
		local v4 = if last and padding >= 1 then 0 else DECODE[d + 1]
		assert(v1 >= 0 and v2 >= 0 and v3 >= 0 and v4 >= 0, "mesh data has a bad character")
		local bits = v1 * 262144 + v2 * 4096 + v3 * 64 + v4
		buffer.writeu8(out, at, bits // 65536)
		if at + 1 < size then
			buffer.writeu8(out, at + 1, bits // 256 % 256)
		end
		if at + 2 < size then
			buffer.writeu8(out, at + 2, bits % 256)
		end
		at += 3
	end
	return out
end

function MeshDecoder.decode(text: string, size: Vector3): MeshData
	local data = MeshDecoder.base64(text)
	local vertexCount, normalCount = buffer.readu16(data, 0), buffer.readu16(data, 2)
	local colorCount, triangleCount = buffer.readu16(data, 4), buffer.readu16(data, 6)
	local expected = 8 + vertexCount * 6 + normalCount * 3 + colorCount * 3 + triangleCount * 18
	assert(buffer.len(data) == expected, `mesh data is {buffer.len(data)} bytes, expected {expected}`)

	local at = 8
	local vertices = table.create(vertexCount) :: { Vector3 }
	for index = 1, vertexCount do
		vertices[index] = Vector3.new(
			(buffer.readu16(data, at) / 65535 - 0.5) * size.X,
			(buffer.readu16(data, at + 2) / 65535 - 0.5) * size.Y,
			(buffer.readu16(data, at + 4) / 65535 - 0.5) * size.Z
		)
		at += 6
	end
	local normals = table.create(normalCount) :: { Vector3 }
	for index = 1, normalCount do
		normals[index] =
			Vector3.new(buffer.readi8(data, at), buffer.readi8(data, at + 1), buffer.readi8(data, at + 2)).Unit
		at += 3
	end
	local colors = table.create(colorCount) :: { Color3 }
	for index = 1, colorCount do
		colors[index] =
			Color3.fromRGB(buffer.readu8(data, at), buffer.readu8(data, at + 1), buffer.readu8(data, at + 2))
		at += 3
	end
	local faces, faceNormals, faceColors =
		table.create(triangleCount), table.create(triangleCount), table.create(triangleCount)
	for index = 1, triangleCount do
		faces[index] =
			{ buffer.readu16(data, at) + 1, buffer.readu16(data, at + 6) + 1, buffer.readu16(data, at + 12) + 1 }
		faceNormals[index] =
			{ buffer.readu16(data, at + 2) + 1, buffer.readu16(data, at + 8) + 1, buffer.readu16(data, at + 14) + 1 }
		faceColors[index] =
			{ buffer.readu16(data, at + 4) + 1, buffer.readu16(data, at + 10) + 1, buffer.readu16(data, at + 16) + 1 }
		at += 18
	end
	return {
		Vertices = vertices,
		Normals = normals,
		Colors = colors,
		Faces = faces,
		FaceNormals = faceNormals,
		FaceColors = faceColors,
	}
end

return MeshDecoder
