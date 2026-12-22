--!nonstrict
-- Character previews in ViewportFrames. Builds are cached, queued and never error.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Theme = require(script.Parent.Theme)

local Viewport = {}

local templates = {}
local queue = {}
local working = false
local spinning = {}
local builder = nil
local builderTried = false

local function getBuilder()
	if not builderTried then
		builderTried = true
		local ok, result = pcall(function()
			return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CharacterBuilder", 15))
		end)
		if ok then
			builder = result
		else
			warn("[RotRush] CharacterBuilder unavailable: " .. tostring(result))
		end
	end
	return builder
end

local function getModel(id, mutation)
	local key = id .. "/" .. mutation
	if templates[key] == nil then
		local module = getBuilder()
		local ok, model = false, nil
		if module then
			ok, model = pcall(module.build, id, mutation)
		end
		if ok and typeof(model) == "Instance" and model:IsA("Model") then
			for _, item in model:GetDescendants() do
				if item:IsA("BasePart") then
					item.Anchored = true
				elseif
					item:IsA("ParticleEmitter")
					or item:IsA("BillboardGui")
					or item:IsA("Light")
					or item:IsA("Sound")
					or item:IsA("BaseScript")
				then
					item:Destroy()
				end
			end
			templates[key] = model
		else
			templates[key] = false
		end
	end
	local template = templates[key]
	return if template then template:Clone() else nil
end

local function aim(info, angle)
	local offset = CFrame.Angles(0, angle, 0) * Vector3.new(0, info.distance * 0.18, -info.distance)
	info.camera.CFrame = CFrame.lookAt(info.center + offset, info.center)
end

local function fill(job)
	local frame = job.frame
	if not frame.Parent then
		return
	end
	local model = getModel(job.id, job.mutation)
	-- getModel can yield the first time, so the frame may be gone by now.
	if not frame.Parent then
		if model then
			model:Destroy()
		end
		return
	end
	if not model then
		Theme.label({ Text = "?", Size = UDim2.fromScale(1, 1), Parent = frame })
		return
	end
	local boxCFrame, boxSize = model:GetBoundingBox()
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local info = {
		camera = camera,
		center = boxCFrame.Position,
		distance = math.max(boxSize.Magnitude, 1) * 0.5 / math.tan(math.rad(15)) * 0.92,
	}
	model.Parent = frame
	camera.Parent = frame
	frame.CurrentCamera = camera
	aim(info, math.rad(25))
	if job.spin then
		spinning[frame] = info
	end
end

local function work()
	if working then
		return
	end
	working = true
	task.spawn(function()
		while #queue > 0 do
			local job = table.remove(queue, 1)
			local ok, err = pcall(fill, job)
			if not ok then
				warn("[RotRush] preview failed: " .. tostring(err))
			end
			task.wait()
		end
		working = false
	end)
end

function Viewport.create(props, id, mutation, spin)
	local frame = Theme.new("ViewportFrame", {
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(170, 170, 185),
		LightColor = Color3.fromRGB(255, 250, 240),
		LightDirection = Vector3.new(-0.5, -1, 0.8),
	})
	for key, value in props do
		if key ~= "Parent" then
			frame[key] = value
		end
	end
	frame.Parent = props.Parent
	frame.Destroying:Connect(function()
		spinning[frame] = nil
	end)
	local job = { frame = frame, id = id, mutation = mutation or "Normal", spin = spin }
	if spin then
		table.insert(queue, 1, job) -- the reveal should not wait behind the index
	else
		table.insert(queue, job)
	end
	work()
	return frame
end

RunService.RenderStepped:Connect(function()
	for _, info in spinning do
		aim(info, os.clock() * 1.6)
	end
end)

return Viewport
