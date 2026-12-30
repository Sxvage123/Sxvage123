--!strict
-- The one way to get a 3D model. Each piece comes from the first of these that works:
--   1. a real asset in ReplicatedStorage.Assets (best: fastest and works in published games)
--   2. the Blender mesh packed inside the game
--   3. a gray block tagged "Placeholder", so a missing model can never stop the game
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeshBuilder = require(script.MeshBuilder)
local Rig = require(script.Rig)
local MeshData = script.Parent.MeshData
local Manifest = require(MeshData.Manifest) :: { [string]: { [string]: any } }

local Models = {}

local UNKNOWN_SIZE = Vector3.new(4, 4, 4)
-- Imported pieces are resized to match, but only if their proportions show it is the same model.
local PROPORTION_TOLERANCE = 0.06

type Template = { part: BasePart, source: string }
local templates: { [string]: Template } = {}
local building: { [string]: { thread } } = {}
local warned: { [string]: boolean } = {}
local infoCache: { [string]: { [string]: Rig.PartInfo } } = {}

local function warnOnce(key: string, message: string)
	if not warned[key] then
		warned[key] = true
		warn(`[Models] {message}`)
	end
end

local function vector(list: { number }): Vector3
	return Vector3.new(list[1], list[2], list[3])
end

function Models.info(name: string): { [string]: Rig.PartInfo }?
	local entry = Manifest[name]
	if not entry then
		return nil
	end
	local cached = infoCache[name]
	if not cached then
		cached = {}
		for partName, part in entry do
			cached[partName] = {
				Size = vector(part.Size),
				Offset = vector(part.Offset),
				Center = vector(part.Center),
				Tint = part.Tint == true,
			}
		end
		infoCache[name] = cached
	end
	return cached
end

function Models.assetName(name: string, partName: string): string
	local count = 0
	for _ in Manifest[name] or {} do
		count += 1
	end
	return if count > 1 then `{name}_{partName}` else name
end

local function sameShape(imported: Vector3, wanted: Vector3): boolean
	local ratio = imported.Magnitude / wanted.Magnitude
	local difference = imported / ratio - wanted
	return difference.Magnitude <= wanted.Magnitude * PROPORTION_TOLERANCE
end

local function fromAssets(name: string, partName: string, info: Rig.PartInfo): BasePart?
	local folder = ReplicatedStorage:FindFirstChild("Assets")
	local assetName = Models.assetName(name, partName)
	local found = folder and folder:FindFirstChild(assetName, true)
	-- A one-piece model may arrive wrapped in a Model of the same name.
	if found and not found:IsA("MeshPart") then
		found = found:FindFirstChildWhichIsA("MeshPart", true)
	end
	if not found then
		return nil
	end
	if not sameShape((found :: MeshPart).Size, info.Size) then
		warnOnce(assetName, `{assetName} in Assets has the wrong shape (old or turned?). Using the built-in version.`)
		return nil
	end
	local part = (found :: MeshPart):Clone()
	part:ClearAllChildren()
	part.PivotOffset = CFrame.identity
	return part
end

local function fromPackedData(name: string, partName: string, info: Rig.PartInfo): BasePart?
	local folder = MeshData:FindFirstChild(name)
	local value = folder and folder:FindFirstChild(partName)
	if not value or not value:IsA("StringValue") then
		return nil
	end
	local ok, result = pcall(MeshBuilder.build, value.Value, info.Size)
	if not ok then
		warnOnce("runtime meshes", `Could not build {name}.{partName}: {result}. See docs/IMPORT-GUIDE.md.`)
		return nil
	end
	return result
end

local function placeholder(info: Rig.PartInfo): BasePart
	local part = Instance.new("Part")
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = info.Size
	CollectionService:AddTag(part, "Placeholder")
	return part
end

-- May pause the first time a piece is needed. Two callers asking at once share one build.
local function template(name: string, partName: string, info: Rig.PartInfo): Template
	local key = `{name}/{partName}`
	if templates[key] then
		return templates[key]
	end
	if building[key] then
		table.insert(building[key], coroutine.running())
		return coroutine.yield()
	end
	building[key] = {}
	-- pcall, because a surprise in one asset must not leave other callers waiting forever.
	local ok, found = pcall(fromAssets, name, partName, info)
	local part, source = if ok then found else nil, "asset"
	if not part then
		part, source = fromPackedData(name, partName, info), "packed"
	end
	if not part then
		part, source = placeholder(info), "placeholder"
	end
	local made = { part = part :: BasePart, source = source }
	if source ~= "placeholder" then
		made.part.Material = Enum.Material.SmoothPlastic
		-- White lets the painted colors through unchanged.
		made.part.Color = Color3.new(1, 1, 1)
	else
		made.part.Color = Color3.fromRGB(150, 150, 150)
	end
	templates[key] = made
	local waiting = building[key]
	building[key] = nil :: any
	for _, thread in waiting do
		task.spawn(thread, made)
	end
	return made
end

-- Returns a Rig standing at the origin. Parent `rig.Model` somewhere to show it.
function Models.build(name: string): Rig.Rig
	local info = Models.info(name)
	if not info then
		warnOnce(name, `There is no model called "{name}".`)
		info = { Missing = { Size = UNKNOWN_SIZE, Offset = Vector3.zero, Center = Vector3.new(0, 2, 0), Tint = false } }
	end
	local parts = {}
	for partName, partInfo in info :: { [string]: Rig.PartInfo } do
		local part = template(name, partName, partInfo).part:Clone()
		part.Size = partInfo.Size
		parts[partName] = part
	end
	return Rig.new(name, parts, info :: { [string]: Rig.PartInfo })
end

-- Builds models ahead of time so nothing pops in later. Reports 0 to 1 for a loading bar.
function Models.preload(names: { string }, onProgress: ((number) -> ())?)
	for index, name in names do
		for partName, partInfo in Models.info(name) or {} do
			template(name, partName, partInfo)
		end
		if onProgress then
			onProgress(index / #names)
		end
	end
end

-- For tests and the final checklist: where a piece came from ("asset", "packed" or "placeholder").
function Models.sourceOf(name: string, partName: string): string?
	local made = templates[`{name}/{partName}`]
	return made and made.source
end

return Models
