--!nonstrict
-- Scrolls the belt chevrons locally. The server keeps them static, so nothing fights over them.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Belt = {}

local TAG = "BeltChevron"

local function beltSpeed()
	local id = workspace:GetAttribute("EventId")
	for _, event in Config.Events do
		if event.id == id then
			return Config.ConveyorSpeed * event.speed
		end
	end
	return Config.ConveyorSpeed
end

function Belt.start(conveyor)
	local belt = conveyor:WaitForChild("Belt")
	local step = belt:GetAttribute("ChevronStep") or 10
	-- The belt reaches 4 studs into the building at each end; the pattern spans what lies between.
	local first = belt.Position.Z - belt.Size.Z / 2 + 4
	local period = math.floor((belt.Size.Z - 8) / step) * step

	local origins = {}
	local function add(part)
		if part:IsA("BasePart") and not origins[part] then
			origins[part] = part.CFrame
		end
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(part)
		origins[part] = nil
	end)
	for _, part in CollectionService:GetTagged(TAG) do
		add(part)
	end

	-- Travel is accumulated (not time * speed) so a Turbo event speeds up without a jump, and each
	-- chevron wraps over the whole belt because their colours alternate.
	local travel = 0
	RunService.PreRender:Connect(function(dt)
		travel = (travel + dt * beltSpeed()) % period
		local parts, cframes = {}, {}
		for part, origin in origins do
			local z = first + (origin.Position.Z - first + travel) % period
			table.insert(parts, part)
			table.insert(cframes, origin + Vector3.new(0, 0, z - origin.Position.Z))
		end
		if #parts > 0 then
			workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
end

return Belt
