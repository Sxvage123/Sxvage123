--[[ HUNTER'S HORIZON - MILESTONE 1 - PACKAGE B (Studio template normalization)
Run this after importing the seven FBX files. It finds the imported models,
fixes names, structure, size, pivot, colors and collision, and moves them to
ServerStorage > HuntersHorizon > BlenderAssets > Testing.
It can be run again at any time. Only the seven HH_Test models are touched. ]]

local NAMES = { "HH_TestPlatform", "HH_TestWall", "HH_TestTree", "HH_TestBranch", "HH_TestTarget", "HH_TestArch", "HH_TestRock" }

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

if RunService:IsRunning() then
	error("Stop the game first (Shift + F5).", 0)
end

local function getDescendant(root, path)
	for _, name in string.split(path, "/") do
		root = root and root:FindFirstChild(name)
	end
	return root
end

local folder = getDescendant(ServerStorage, "HuntersHorizon/BlenderAssets/Testing")
local configModule = getDescendant(ReplicatedStorage, "HuntersHorizon/Shared/Config/TestingConfig")
if folder == nil or configModule == nil then
	error("Run package A first. It creates the folders and the model settings.", 0)
end
local TestingConfig = require(configModule)

--[[ Size along the world axes, no matter how single meshes are rotated. ]]
local function measure(parts)
	local low = Vector3.one * math.huge
	local high = -low
	for _, part in parts do
		local half, frame = part.Size / 2, part.CFrame
		local extent = frame.XVector:Abs() * half.X + frame.YVector:Abs() * half.Y + frame.ZVector:Abs() * half.Z
		low = low:Min(part.Position - extent)
		high = high:Max(part.Position + extent)
	end
	return low, high
end

--[[ True for the meshes of one Blender model, also if they were merged into one. ]]
local function belongsTo(part, name)
	return part.Name == name or string.sub(part.Name, 1, #name + 1) == name .. "_"
end

--[[ The outermost Model or Folder that holds only meshes of this Blender model. ]]
local function getContainer(part, name)
	local container = part.Parent
	while true do
		local outer = container.Parent
		if outer == nil or outer == workspace or outer == folder or container == workspace or container == folder then
			return container
		end
		if not outer:IsA("Model") and not outer:IsA("Folder") then
			return container
		end
		for _, other in outer:GetDescendants() do
			if other:IsA("BasePart") and not belongsTo(other, name) then
				return container
			end
		end
		container = outer
	end
end

--[[ All meshes of one Blender model, grouped by the object that holds them. ]]
local function findGroups(name)
	local groups, order = {}, {}
	for _, root in { folder, workspace, ServerStorage, ReplicatedStorage } do
		for _, part in root:GetDescendants() do
			local isTest = part:FindFirstAncestor("Testing") ~= nil and not part:IsDescendantOf(folder)
			if part:IsA("MeshPart") and not isTest and belongsTo(part, name) then
				local parent = getContainer(part, name)
				if groups[parent] == nil then
					groups[parent] = {}
					table.insert(order, parent)
				end
				if table.find(groups[parent], part) == nil then
					table.insert(groups[parent], part)
				end
			end
		end
	end
	return groups, order
end

local function getMeshName(part)
	for name in TestingConfig.PartStyles do
		if part.Name == name then
			return name
		end
	end
	return string.match(part.Name, "^HH_Test%a+_%a+")
end

local function setCollision(name, part)
	local isFlat = name == "HH_TestPlatform" or name == "HH_TestWall"
	local isLeaf = string.find(part.Name, "Foliage", 1, true) ~= nil
	part.Anchored = true
	part.CanCollide = not isLeaf
	part.CanQuery = not isLeaf
	part.CanTouch = false
	--[[ Simple collision shapes are faster and predictable. ]]
	pcall(function()
		part.CollisionFidelity = if isFlat or isLeaf then Enum.CollisionFidelity.Box else Enum.CollisionFidelity.Hull
	end)
end

local function normalize(name)
	local groups, order = findGroups(name)
	if #order == 0 then
		return name .. ": MISSING - import " .. name .. ".fbx with the 3D Importer (package B, step 9)."
	end
	--[[ A freshly imported model replaces the older one in the folder. ]]
	local source = order[1]
	for _, parent in order do
		if not parent:IsDescendantOf(folder) then
			source = parent
			break
		end
	end
	local parts = groups[source]
	local expected = 0
	for meshName in TestingConfig.PartStyles do
		if string.sub(meshName, 1, #name + 1) == name .. "_" then
			expected += 1
		end
	end
	local isMerged = #parts == 1 and parts[1].Name == name
	if #parts ~= expected and not isMerged then
		return string.format("%s: PROBLEM - %d meshes were found, but %d are needed. Import %s.fbx again as one model.", name, #parts, expected, name)
	end

	local wanted = TestingConfig.TemplateSizes[name]
	local low, high = measure(parts)
	local ratio = (high - low) / wanted
	local factor = 3 / (ratio.X + ratio.Y + ratio.Z)
	local worst = ((ratio * factor) - Vector3.one):Abs()
	if math.max(worst.X, worst.Y, worst.Z) > TestingConfig.SizeTolerance then
		local size = (high - low) * factor
		return string.format(
			"%s: PROBLEM - wrong proportions (%.1f x %.1f x %.1f instead of %.1f x %.1f x %.1f). Delete it and import it again with World Up = Top and World Forward = Front.",
			name, size.X, size.Y, size.Z, wanted.X, wanted.Y, wanted.Z
		)
	end

	--[[ One clean Model with the meshes directly inside. ]]
	local model = Instance.new("Model")
	model.Name = name
	for _, part in parts do
		part.Name = getMeshName(part) or part.Name
		setCollision(name, part)
		local style = TestingConfig.PartStyles[part.Name]
		if style ~= nil and part.TextureID == "" and part:FindFirstChildOfClass("SurfaceAppearance") == nil then
			part.Color = style.Color
			part.Material = style.Material
		end
		part.Parent = model
	end
	model.WorldPivot = CFrame.new((low.X + high.X) / 2, low.Y, (low.Z + high.Z) / 2)
	if math.abs(factor - 1) > 0.005 then
		model:ScaleTo(factor)
	end
	model:PivotTo(CFrame.new(0, 0, 0))

	--[[ Remove the old template and the now empty container of the import. ]]
	for _, child in folder:GetChildren() do
		if child.Name == name then
			child:Destroy()
		end
	end
	local rest = source
	while rest ~= nil and rest ~= folder and (rest:IsA("Model") or rest:IsA("Folder")) and rest:FindFirstChildWhichIsA("BasePart", true) == nil
		and string.find(rest.Name, "HH_Test", 1, true) ~= nil do
		local parent = rest.Parent
		rest:Destroy()
		rest = parent
	end
	model.Parent = folder

	low, high = measure(parts)
	local size = high - low
	return string.format(
		"%s: OK - %d meshes, %.1f x %.1f x %.1f studs%s%s", name, #parts, size.X, size.Y, size.Z,
		if math.abs(factor - 1) > 0.005 then string.format(", scale corrected by %.4g", factor) else "",
		(if isMerged then ", but merged into one mesh, so it has only one color. Import again without Merge Meshes" else "")
			.. if #order > 1 and not order[1]:IsDescendantOf(folder) then ", other copies were left alone" else ""
	)
end

local recording = ChangeHistoryService:TryBeginRecording("HuntersHorizonNormalize", "Hunter's Horizon model normalization")
local lines, good = {}, 0
for _, name in NAMES do
	local ok, result = pcall(normalize, name)
	if not ok then
		result = name .. ": PROBLEM - " .. tostring(result)
	end
	if string.find(result, ": OK", 1, true) then
		good += 1
	end
	table.insert(lines, result)
end
if recording ~= nil then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
local report = string.format("[Hunter's Horizon] %d of 7 models are ready.\n%s", good, table.concat(lines, "\n"))
if good == #NAMES then
	print(report)
else
	warn(report)
end
return true
