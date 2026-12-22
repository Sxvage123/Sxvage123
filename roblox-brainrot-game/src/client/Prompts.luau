--!nonstrict
-- Each Placed character carries both a StealPrompt and a SellPrompt. This client hides the one that
-- does not apply to it. Range is used rather than Enabled because the server owns Enabled (shields).
local Players = game:GetService("Players")

local Prompts = {}

local player = Players.LocalPlayer
local ranges = setmetatable({}, { __mode = "k" })

local function apply(prompt, model)
	local owned = model:GetAttribute("OwnerUserId") == player.UserId
	local hidden = (prompt.Name == "StealPrompt" and owned) or (prompt.Name == "SellPrompt" and not owned)
	if ranges[prompt] == nil then
		ranges[prompt] = prompt.MaxActivationDistance
	end
	prompt.MaxActivationDistance = if hidden then 0 else ranges[prompt]
end

function Prompts.start(folder)
	local function add(model)
		if not model:IsA("Model") then
			return
		end
		local function check(item)
			if item:IsA("ProximityPrompt") then
				apply(item, model)
			end
		end
		model.DescendantAdded:Connect(check)
		model:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
			for _, item in model:GetDescendants() do
				check(item)
			end
		end)
		for _, item in model:GetDescendants() do
			check(item)
		end
	end
	folder.ChildAdded:Connect(add)
	for _, model in folder:GetChildren() do
		add(model)
	end
end

return Prompts
