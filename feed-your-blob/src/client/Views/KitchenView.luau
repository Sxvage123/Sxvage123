--!strict
-- Draws the giant's kitchen, the yard and everything that only stands there, on this device. What
-- players stand on is the server's invisible blocks; this only has to look the same. Plain blocks
-- come first, then the Blender pieces, nearest first.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Models = require(ReplicatedStorage.Shared.Models)
local Pool = require(script.Parent.Pool)
local Rig = require(ReplicatedStorage.Shared.Models.Rig)
local Settings = require(ReplicatedStorage.Shared.Config.ClientConfig).Kitchen

local KitchenView = {}

local shown: { [string]: Rig.Rig } = {}

type Job = { Model: string, CFrame: CFrame, Scale: number }

local function coreColor(name: string): Color3
	local best, color = "", Settings.CoreColors.Kitchen
	for start, value in Settings.CoreColors :: { [string]: Color3 } do
		if #start > #best and string.sub(name, 1, #start) == start then
			best, color = start, value
		end
	end
	return color
end

-- Smaller than the solid on every side, so the model always covers it.
function KitchenView.coreSize(size: Vector3): Vector3
	local inset = Settings.CoreInset
	local thin = math.min(size.X, size.Y, size.Z)
	local deep = math.min(thin * inset.Share, inset.Most)
	local function shrink(side: number): number
		return side - 2 * (if side <= thin * 1.3 then deep else inset.Ends)
	end
	return Vector3.new(shrink(size.X), shrink(size.Y), shrink(size.Z))
end

-- Roblox's camera stops at things that are solid and can be seen, so these must be both. They are
-- inside the server's own blocks: nobody can ever touch one.
local function core(name: string, cframe: CFrame, size: Vector3, parent: Instance)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic
	part.Color = coreColor(name)
	part.Size = KitchenView.coreSize(size)
	part.CFrame = cframe
	part.Parent = parent
end

local function buildCores()
	local folder = Instance.new("Model")
	folder.Name = "KitchenCores"
	for _, solid in LayoutConfig.Solids do
		if solid.Modeled and not solid.Open and not string.find(solid.Name, "^Giant") then
			core(solid.Name, CFrame.new((solid.Min + solid.Max) / 2), solid.Max - solid.Min, folder)
		end
	end
	for _, ramp in LayoutConfig.Ramps do
		if ramp.Modeled then
			local top = CFrame.lookAt((ramp.From + ramp.To) / 2, ramp.To)
			local size = Vector3.new(ramp.Width, LayoutConfig.RampThickness, (ramp.To - ramp.From).Magnitude)
			core(ramp.Name, top * CFrame.new(0, -LayoutConfig.RampThickness / 2, 0), size, folder)
		end
	end
	folder.Parent = Pool.folder()
end

local function whereIAm(): Vector3
	local character = Players.LocalPlayer.Character
	return if character then character:GetPivot().Position else LayoutConfig.Door.Center
end

local function distanceTo(job: Job, from: Vector3): number
	local nearest = math.huge
	local here = job.CFrame:PointToObjectSpace(from) / job.Scale
	for _, part in Models.info(job.Model) or {} do
		local middle = part.Offset + part.Center
		local low, high = middle - part.Size / 2, middle + part.Size / 2
		nearest = math.min(nearest, (here:Max(low):Min(high) - here).Magnitude * job.Scale)
	end
	return nearest
end

local function addLamps(model: string, part: BasePart)
	for _, lamp in Settings.Lamps do
		if `Kitchen_{lamp.Piece}` == model then
			local spot = Instance.new("Attachment")
			spot.Name = "Lamp"
			spot.Position = part.CFrame:PointToObjectSpace(lamp.Position)
			local light = Instance.new("PointLight")
			light.Range, light.Brightness, light.Color = lamp.Range, lamp.Brightness, lamp.Color
			light.Parent = spot
			spot.Parent = part
		end
	end
end

local function show(job: Job)
	local rig = Models.build(job.Model)
	local noShadow = (Settings.NoShadow :: { [string]: boolean })[job.Model]
	for _, part in rig.Parts do
		-- A gray stand-in as big as the room would hide everything. The plain blocks are better.
		if CollectionService:HasTag(part, "Placeholder") then
			rig:destroy()
			return
		end
		part.CastShadow = not noShadow
		addLamps(job.Model, part)
	end
	rig:place(job.CFrame, job.Scale)
	rig.Model.Parent = Pool.folder()
	shown[job.Model] = rig
end

function KitchenView.isShown(name: string): boolean
	return shown[`Kitchen_{name}`] ~= nil
end

function KitchenView.start()
	buildCores()
	task.spawn(function()
		local waiting: { Job } = {}
		for _, name in Settings.Pieces do
			-- Modeled right where it belongs, so it only has to stand at the origin.
			table.insert(waiting, { Model = `Kitchen_{name}`, CFrame = CFrame.identity, Scale = 1 })
		end
		for _, prop in LayoutConfig.Props do
			table.insert(waiting, { Model = prop.Model, CFrame = prop.CFrame, Scale = prop.Scale or 1 })
		end
		while #waiting > 0 do
			local from = whereIAm()
			local nearest, best = 1, math.huge
			for index, job in waiting do
				local distance = distanceTo(job, from)
				if distance < best then
					nearest, best = index, distance
				end
			end
			show(table.remove(waiting, nearest) :: Job)
			-- Let the phone breathe between pieces.
			task.wait()
		end
	end)
end

return KitchenView
