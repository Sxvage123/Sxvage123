--!nonstrict
--[[
	Idle bob/sway for Placed characters only, applied to the anchored Root on this client.
	It never fights the server: belt, walking and carried characters are left alone, and any
	CFrame we did not write ourselves is adopted as the new resting pose.
]]
local RunService = game:GetService("RunService")
local Settings = require(script.Parent.Settings)

local Idle = {}

-- Each bobbing character moves dozens of welded parts, so phones animate fewer of them.
local RANGE = if game:GetService("UserInputService").TouchEnabled then 50 else 90
local tracked = {} -- [Model] = { base: CFrame?, last: CFrame?, phase: number }

local function release(entry, root)
	-- Unanchored means it is already welded to a thief; moving it would drag them along.
	if entry.base and root and root.Anchored and root.CFrame == entry.last then
		root.CFrame = entry.base
	end
	entry.base = nil
	entry.last = nil
end

local function step()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local now = os.clock()
	for model, entry in tracked do
		local root = model.PrimaryPart
		if not root then
			continue
		end
		local active = Settings.Wobble
			and root.Anchored
			and model:GetAttribute("State") == "Placed"
			and (root.Position - eye).Magnitude < RANGE
		if not active then
			if entry.base then
				release(entry, root)
			end
			continue
		end
		if not entry.base or root.CFrame ~= entry.last then
			entry.base = root.CFrame -- the server moved it (or first sight)
		end
		local t = now * 3 + entry.phase
		root.CFrame = entry.base
			* CFrame.new(0, math.abs(math.sin(t)) * 0.3, 0)
			* CFrame.Angles(0, math.sin(t * 0.5) * 0.12, math.sin(t) * 0.05)
		entry.last = root.CFrame -- read back so engine rounding compares equal
	end
end

function Idle.start(folder)
	local random = Random.new()
	local function add(model)
		if model:IsA("Model") and not tracked[model] then
			local entry = { phase = random:NextNumber(0, 6) }
			tracked[model] = entry
			-- Put it back the moment it stops being Placed, before the server starts moving it.
			model:GetAttributeChangedSignal("State"):Connect(function()
				if entry.base and model:GetAttribute("State") ~= "Placed" then
					release(entry, model.PrimaryPart)
				end
			end)
		end
	end
	folder.ChildAdded:Connect(add)
	folder.ChildRemoved:Connect(function(model)
		tracked[model] = nil
	end)
	for _, model in folder:GetChildren() do
		add(model)
	end
	RunService.PreRender:Connect(step)
end

return Idle
