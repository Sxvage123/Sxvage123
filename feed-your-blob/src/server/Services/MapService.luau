--!strict
-- Builds what players stand on, from LayoutConfig. What you see there is drawn on each device from
-- the Blender models. Blocks without a model yet are visible, gray and tagged "Placeholder".
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)

local MapService = {}

local spawns: { SpawnLocation } = {}

local function block(name: string, cframe: CFrame, size: Vector3, visible: boolean, parent: Instance)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Color = Color3.fromRGB(163, 162, 165)
	part.Material = Enum.Material.SmoothPlastic
	part.CastShadow = visible
	part.Transparency = if visible then 0 else 1
	-- Roblox's camera looks through invisible blocks anyway, so do not make it check them.
	part.CanQuery = visible
	if visible then
		CollectionService:AddTag(part, "Placeholder")
	end
	part.Parent = parent
end

function MapService.spawnFor(pen: number): SpawnLocation
	return spawns[pen]
end

function MapService.start()
	local folder = Instance.new("Model")
	folder.Name = "Map"
	-- Always sent in full: the ground must never be missing under a player on a slow phone.
	folder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	for _, solid in LayoutConfig.Solids do
		local size = solid.Max - solid.Min
		block(solid.Name, CFrame.new(solid.Min + size / 2), size, not (solid.Barrier or solid.Modeled), folder)
	end
	for _, ramp in LayoutConfig.Ramps do
		local length = (ramp.To - ramp.From).Magnitude
		local top = CFrame.lookAt((ramp.From + ramp.To) / 2, ramp.To)
		local size = Vector3.new(ramp.Width, LayoutConfig.RampThickness, length)
		block(ramp.Name, top * CFrame.new(0, -LayoutConfig.RampThickness / 2, 0), size, not ramp.Modeled, folder)
	end
	-- Stand-ins for the upside-down cups and bowls: a roof on three walls.
	for _, hideout in LayoutConfig.Hideouts do
		local radius, height = hideout.Radius, hideout.Height
		local base = CFrame.lookAlong(hideout.Position, hideout.Open)
		block("HideoutRoof", base * CFrame.new(0, height, 0), Vector3.new(radius * 2, 1, radius * 2), true, folder)
		for _, side in { -1, 1 } do
			local wall = base * CFrame.new(side * radius, height / 2, 0)
			block("HideoutWall", wall, Vector3.new(1, height, radius * 2), true, folder)
		end
		block(
			"HideoutWall",
			base * CFrame.new(0, height / 2, radius),
			Vector3.new(radius * 2, height, 1),
			true,
			folder
		)
	end
	for index, pen in LayoutConfig.Pens do
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = `Spawn{index}`
		spawn.Anchored = true
		spawn.CanCollide = false
		spawn.CanTouch = false
		spawn.CanQuery = false
		spawn.Transparency = 1
		spawn.Size = Vector3.new(6, 1, 6)
		spawn.CFrame = CFrame.lookAt(pen.Spawn, pen.Center) * CFrame.new(0, 0.5, 0)
		-- A spawn shield would show up on the player's avatar.
		spawn.Duration = 0
		spawn.Neutral = true
		spawn.Parent = folder
		spawns[index] = spawn
	end
	folder.Parent = workspace
end

return MapService
