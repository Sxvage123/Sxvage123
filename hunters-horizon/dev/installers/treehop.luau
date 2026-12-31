--[[ HUNTER'S HORIZON - OPTIONAL HELPER FOR YOUR OWN BRANCHES
Select one or more branch models in the Explorer, then run this in the Command
Bar. Each branch gets an invisible flat collider and a TreeHopNode marker. ]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local CollectionService = game:GetService("CollectionService")
local Selection = game:GetService("Selection")

local recording = ChangeHistoryService:TryBeginRecording("HuntersHorizonTreeHop", "Hunter's Horizon tree-hop markers")
local count = 0
for _, branch in Selection:Get() do
	if not branch:IsA("Model") and not branch:IsA("MeshPart") then
		warn(branch:GetFullName() .. " is not a Model or MeshPart and was skipped.")
		continue
	end
	local frame, size
	if branch:IsA("Model") then
		frame, size = branch:GetBoundingBox()
	else
		frame, size = branch.CFrame, branch.Size
	end
	--[[ Works for level branches: find the local axis that points up. ]]
	local up, height, flat = nil, 0, nil
	for _, axis in {
		{ frame.XVector, size.X, Vector3.new(0.6, size.Y - 0.8, size.Z - 0.8), "XVector" },
		{ frame.YVector, size.Y, Vector3.new(size.X - 0.8, 0.6, size.Z - 0.8), "YVector" },
		{ frame.ZVector, size.Z, Vector3.new(size.X - 0.8, size.Y - 0.8, 0.6), "ZVector" },
	} do
		if math.abs(axis[1].Y) > 0.96 then
			up, height, flat = axis[1] * math.sign(axis[1].Y), axis[2], axis[3]
		end
	end
	if up == nil then
		warn(branch:GetFullName() .. " is tilted. Its top must be level.")
		continue
	end
	local old = branch:FindFirstChild("TreeHopCollider")
	if old ~= nil then
		old:Destroy()
	end
	local collider = Instance.new("Part")
	collider.Name = "TreeHopCollider"
	collider.Anchored = true
	collider.CanTouch = false
	collider.CastShadow = false
	collider.Transparency = 1
	collider.Size = flat:Max(Vector3.one * 0.6)
	collider.CFrame = frame + up * (height / 2 - 0.3)
	local node = Instance.new("Attachment")
	node.Name = "TreeHopNode"
	node.Parent = collider
	collider.Parent = branch
	node.WorldPosition = frame.Position + up * (height / 2)
	CollectionService:AddTag(node, "TreeHopNode")
	count += 1
end
if recording ~= nil then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
print(string.format("[Hunter's Horizon] %d branches are ready for tree-hopping.", count))
return true
