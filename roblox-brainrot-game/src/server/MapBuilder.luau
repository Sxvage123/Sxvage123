--!strict
-- Builds the whole map from code. See CONTRACT.md for the returned shapes.
--
-- World layout (top view): the belt runs along +Z (factory at -Z, shredder at +Z, lobby past the shredder).
-- Plots 1-4 sit on the -X side and 5-8 on the +X side, both numbered from the factory end.
-- Each plot is built in a local frame whose origin is the centre of its entrance on the ground:
--   local -Z points out of the entrance towards the belt, local +Z goes deeper into the base.
-- So every slot/spawn CFrame is plotFrame * CFrame.new(offset) and automatically looks at the belt side.
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

export type Plot = {
	index: number,
	model: Model,
	spawn: CFrame,
	slots: { CFrame },
	slotParts: { BasePart },
	collectPart: BasePart,
	lockPart: BasePart,
	shield: BasePart,
	zone: BasePart,
	sign: TextLabel,
	cashLabel: TextLabel,
	lockLabel: TextLabel,
}
export type MapInfo = {
	plots: { Plot },
	conveyorStart: CFrame,
	conveyorEnd: CFrame,
	conveyorPart: BasePart,
	lobbySpawn: CFrame,
}

local MapBuilder = {}

---------------------------------------------------------------------------------------------------
-- Dimensions (studs)
---------------------------------------------------------------------------------------------------
-- Belt
local BELT_TOP = 1
local BELT_WIDTH = 12
local RIM_WIDTH = 1.5
local BUILDING_Z = 126 -- |z| of the factory / shredder faces
local BELT_HALF = BUILDING_Z + 4 -- the belt runs 4 studs into each mouth
local CHEVRON_STEP = 10

-- Plots
local PER_SIDE = Config.MaxPlayers / 2
local ENTRANCE_X = 34 -- distance from belt centre to the front wall centre line
local WALL = 1.5
local HALF_W = 24 -- interior half width
local DEPTH = 46 -- interior back wall position (local z)
local OUTER_W = 2 * (HALF_W + WALL)
local ALLEY = 8
local PITCH = OUTER_W + ALLEY
local GATE_HALF = 7
local GATE_H = 12
local WALL_H = 14
local BARRIER_TOP = 60 -- invisible continuation of the walls, so nobody hops or gets slapped in
local FLOOR = 0.4

local PED_BASE = 6
local PED_TOP_SIZE = 5
local PED_TOP = 2
local COLUMNS = { -8, 8, -18, 18 } -- inner pair first: the aisle between them stays open
local FIRST_ROW = 20
local ROW_STEP = 10
local PAD_X, PAD_Z, PAD_SIZE = 15, 7.5, 8

-- World
local ROAD_HALF = ENTRANCE_X - WALL / 2
local EDGE_X = 112
local EDGE_Z_MIN = -162
local EDGE_Z_MAX = 200
local LOBBY_Z = 172

---------------------------------------------------------------------------------------------------
-- Palette
---------------------------------------------------------------------------------------------------
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local ACCENTS = {
	rgb(255, 70, 90),
	rgb(255, 150, 40),
	rgb(255, 220, 50),
	rgb(90, 225, 80),
	rgb(40, 220, 205),
	rgb(60, 140, 255),
	rgb(160, 90, 255),
	rgb(255, 95, 205),
}
local WHITE = rgb(250, 250, 250)
local BLACK = rgb(25, 22, 35)
local GRASS = rgb(110, 215, 85)
local ROAD = rgb(82, 80, 105)
local PORCELAIN = rgb(240, 245, 255)
local GOLD = rgb(255, 205, 60)
local PINK = rgb(255, 120, 200)
local ORANGE = rgb(255, 125, 30)
local TWO_PI = math.pi * 2

---------------------------------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------------------------------
type Options = {
	material: Enum.Material?,
	transparency: number?,
	collide: boolean?, -- default true
	shadow: boolean?, -- default false (phones)
	touch: boolean?, -- default false
	shape: Enum.PartType?,
	ellipsoid: boolean?,
}

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, options: Options?): Part
	local o: Options = options or {}
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Shape = o.shape or Enum.PartType.Block
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = o.material or Enum.Material.SmoothPlastic
	p.Transparency = o.transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = o.collide ~= false
	p.CanQuery = o.collide ~= false
	p.CanTouch = o.touch == true
	p.CastShadow = o.shadow == true
	if o.ellipsoid then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	p.Parent = parent
	return p
end

local function model(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- cylinders point along X; this stands them up

-- cf is the centre of the cylinder, with its axis along cf's Y.
local function cylinder(parent: Instance, name: string, height: number, diameter: number, cf: CFrame, color: Color3, options: Options?): Part
	local o: Options = options or {}
	o.shape = Enum.PartType.Cylinder
	return part(parent, name, Vector3.new(height, diameter, diameter), cf * UPRIGHT, color, o)
end

local function ball(parent: Instance, name: string, diameter: number, cf: CFrame, color: Color3, options: Options?): Part
	local o: Options = options or {}
	o.shape = Enum.PartType.Ball
	return part(parent, name, Vector3.new(diameter, diameter, diameter), cf, color, o)
end

local function styleText(label: TextLabel, color: Color3)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.LuckiestGuy
	label.TextScaled = true
	label.TextColor3 = color
	local stroke = Instance.new("UIStroke")
	stroke.Color = BLACK
	stroke.Thickness = 4
	stroke.Parent = label
end

local function surfaceText(target: BasePart, face: Enum.NormalId, text: string, color: Color3, pixels: number, maxDistance: number): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Gui"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = pixels
	gui.LightInfluence = 0
	gui.MaxDistance = maxDistance
	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.94, 0.86)
	label.Text = text
	styleText(label, color)
	label.Parent = gui
	gui.Parent = target
	return label
end

-- Floating "TITLE / value" display over a pad. Returns the value label.
local function padDisplay(target: BasePart, title: string, value: string, color: Color3): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Name = "Display"
	gui.Size = UDim2.fromScale(9, 3.6)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 7, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 90

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.Size = UDim2.fromScale(1, 0.4)
	titleLabel.Text = title
	styleText(titleLabel, WHITE)
	titleLabel.Parent = gui

	local valueLabel = Instance.new("TextLabel")
	valueLabel.Name = "Value"
	valueLabel.Position = UDim2.fromScale(0, 0.42)
	valueLabel.Size = UDim2.fromScale(1, 0.58)
	valueLabel.Text = value
	styleText(valueLabel, color)
	valueLabel.Parent = gui

	gui.Parent = target
	return valueLabel
end

local function light(target: BasePart, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = target
end

local function sparkles(target: BasePart, color: Color3, rate: number, speed: number, size: number)
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color, WHITE)
	e.LightEmission = 0.8
	e.Rate = rate
	e.Speed = NumberRange.new(speed * 0.6, speed)
	e.Lifetime = NumberRange.new(0.8, 1.6)
	e.Size = NumberSequence.new(size, 0)
	e.EmissionDirection = Enum.NormalId.Top
	e.SpreadAngle = Vector2.new(20, 20)
	e.Parent = target
end

local function smoke(target: BasePart, color: Color3)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(color)
	e.Rate = 5
	e.Speed = NumberRange.new(6, 9)
	e.Lifetime = NumberRange.new(3, 4)
	e.Size = NumberSequence.new(4, 11)
	e.Transparency = NumberSequence.new(0.35, 1)
	e.EmissionDirection = Enum.NormalId.Right -- cylinder axis
	e.SpreadAngle = Vector2.new(10, 10)
	e.Parent = target
end

-- Flat arrow made of two bars; cf's -Z is where it points.
local function chevron(parent: Instance, name: string, cf: CFrame, halfWidth: number, color: Color3): { Part }
	local tip = Vector3.new(0, 0, -halfWidth * 0.4)
	local bars = {}
	for i, side in ipairs({ -1, 1 }) do
		local tail = Vector3.new(side * halfWidth, 0, halfWidth * 0.4)
		local length = (tip - tail).Magnitude
		-- The second bar is a hair lower so the tips do not flicker.
		local at = CFrame.lookAt((tip + tail) / 2, tip) + Vector3.new(0, -0.02 * (i - 1), 0)
		table.insert(bars, part(parent, name, Vector3.new(1.1, 0.12, length), cf * at, color, {
			material = Enum.Material.Neon,
			collide = false,
		}))
	end
	return bars
end

---------------------------------------------------------------------------------------------------
-- Props. cf is centre-bottom, front is -Z.
---------------------------------------------------------------------------------------------------
local function googlyEye(parent: Instance, cf: CFrame, diameter: number)
	ball(parent, "Eye", diameter, cf, WHITE, { collide = false })
	ball(parent, "Pupil", diameter * 0.55, cf * CFrame.new(diameter * 0.06, -diameter * 0.05, -diameter * 0.32), BLACK, { collide = false })
end

local function toilet(parent: Instance, cf: CFrame, s: number, seatColor: Color3)
	local m = model(parent, "GiantToilet")
	cylinder(m, "Foot", 3 * s, 5 * s, cf * CFrame.new(0, 1.5 * s, 0), PORCELAIN, { shadow = true })
	cylinder(m, "Bowl", 3 * s, 8 * s, cf * CFrame.new(0, 4.5 * s, 0), PORCELAIN, { shadow = true })
	cylinder(m, "Seat", 0.7 * s, 8.6 * s, cf * CFrame.new(0, 6.35 * s, 0), seatColor)
	local water = cylinder(m, "Water", 0.2 * s, 6 * s, cf * CFrame.new(0, 6.8 * s, 0), rgb(70, 200, 255), {
		material = Enum.Material.Neon,
		collide = false,
	})
	part(m, "Tank", Vector3.new(8 * s, 7 * s, 3 * s), cf * CFrame.new(0, 9 * s, 5.2 * s), PORCELAIN, { shadow = true })
	part(m, "TankBase", Vector3.new(5 * s, 5.5 * s, 2.6 * s), cf * CFrame.new(0, 2.75 * s, 5.2 * s), PORCELAIN)
	part(m, "TankLid", Vector3.new(8.6 * s, 0.8 * s, 3.6 * s), cf * CFrame.new(0, 12.9 * s, 5.2 * s), seatColor)
	part(m, "Flush", Vector3.new(2 * s, 0.6 * s, 0.6 * s), cf * CFrame.new(-2.4 * s, 11.6 * s, 3.4 * s), GOLD, { collide = false })
	googlyEye(m, cf * CFrame.new(-1.7 * s, 9.4 * s, 3.5 * s), 2.6 * s)
	googlyEye(m, cf * CFrame.new(1.7 * s, 9.4 * s, 3.5 * s), 2.6 * s)
	-- "Bubbles" escaping from the bowl.
	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Color = ColorSequence.new(rgb(120, 220, 255))
	bubbles.Rate = 6
	bubbles.Speed = NumberRange.new(4, 7)
	bubbles.Lifetime = NumberRange.new(1, 2)
	bubbles.Size = NumberSequence.new(1.2 * s, 0)
	bubbles.EmissionDirection = Enum.NormalId.Right
	bubbles.SpreadAngle = Vector2.new(25, 25)
	bubbles.Parent = water
end

local function duck(parent: Instance, cf: CFrame, s: number, body: Color3)
	local m = model(parent, "RubberDuck")
	part(m, "Body", Vector3.new(8 * s, 6 * s, 10 * s), cf * CFrame.new(0, 3 * s, 0), body, { ellipsoid = true, shadow = true })
	ball(m, "Head", 5.6 * s, cf * CFrame.new(0, 7.4 * s, -2.6 * s), body, { shadow = true })
	part(m, "Beak", Vector3.new(3 * s, 1 * s, 2.4 * s), cf * CFrame.new(0, 6.7 * s, -5.8 * s), ORANGE, { ellipsoid = true, collide = false })
	part(m, "Tail", Vector3.new(3 * s, 1.4 * s, 3 * s), cf * CFrame.new(0, 4.6 * s, 4.6 * s) * CFrame.Angles(0.6, 0, 0), body, { ellipsoid = true, collide = false })
	for _, side in ipairs({ -1, 1 }) do
		part(m, "Wing", Vector3.new(1.4 * s, 3 * s, 5 * s), cf * CFrame.new(side * 3.8 * s, 3.4 * s, 0.6 * s), body, { ellipsoid = true, collide = false })
		part(m, "Shades", Vector3.new(2 * s, 1.4 * s, 0.4 * s), cf * CFrame.new(side * 1.2 * s, 8.3 * s, -5.1 * s), BLACK, { collide = false })
	end
	part(m, "ShadesBridge", Vector3.new(1 * s, 0.4 * s, 0.3 * s), cf * CFrame.new(0, 8.6 * s, -5.1 * s), BLACK, { collide = false })
end

local function donut(parent: Instance, cf: CFrame, radius: number, icing: Color3)
	local m = model(parent, "GiantDonut")
	local thick = radius * 0.6
	local centre = cf * CFrame.new(0, radius + thick * 0.4, 0) -- sunk slightly so it "stands"
	local segments = 14
	local length = TWO_PI * (radius + thick / 2) / segments
	for i = 1, segments do
		local a = i / segments * TWO_PI
		local at = CFrame.new(math.cos(a) * radius, math.sin(a) * radius, 0) * CFrame.Angles(0, 0, a + math.pi / 2)
		part(m, "Dough", Vector3.new(length, thick, thick), centre * at, rgb(225, 160, 90), { shape = Enum.PartType.Cylinder, shadow = true })
		part(m, "Icing", Vector3.new(length, thick * 0.92, thick * 0.92), centre * CFrame.new(0, 0, -thick * 0.18) * at, icing, {
			shape = Enum.PartType.Cylinder,
			collide = false,
		})
		if i % 2 == 0 then
			local tilt = CFrame.Angles(0, 0, i * 1.7)
			part(m, "Sprinkle", Vector3.new(thick * 0.35, thick * 0.1, thick * 0.1), centre * CFrame.new(math.cos(a) * radius, math.sin(a) * radius, -thick * 0.64) * tilt, ACCENTS[i % #ACCENTS + 1], {
				material = Enum.Material.Neon,
				collide = false,
			})
		end
	end
end

local function trafficCone(parent: Instance, cf: CFrame, s: number)
	local m = model(parent, "TrafficCone")
	part(m, "Base", Vector3.new(3.4 * s, 0.4 * s, 3.4 * s), cf * CFrame.new(0, 0.2 * s, 0), ORANGE)
	for i = 0, 4 do
		local stripe = i == 1 or i == 3
		cylinder(m, "Ring", 0.9 * s, (2.5 - i * 0.48) * s, cf * CFrame.new(0, (0.85 + i * 0.9) * s, 0), stripe and WHITE or ORANGE, { collide = i < 3 })
	end
	googlyEye(m, cf * CFrame.new(-0.42 * s, 2.7 * s, -0.75 * s), 0.8 * s)
	googlyEye(m, cf * CFrame.new(0.42 * s, 2.7 * s, -0.75 * s), 0.8 * s)
end

local function lollipopTree(parent: Instance, cf: CFrame, s: number, color: Color3)
	local m = model(parent, "LollipopTree")
	cylinder(m, "Trunk", 9 * s, 1.6 * s, cf * CFrame.new(0, 4.5 * s, 0), rgb(150, 95, 60))
	ball(m, "Crown", 9 * s, cf * CFrame.new(0, 11 * s, 0), color, { collide = false, shadow = true })
	ball(m, "Puff", 5.5 * s, cf * CFrame.new(2.6 * s, 14.5 * s, 1.2 * s), color, { collide = false })
end

local function lamp(parent: Instance, cf: CFrame, color: Color3)
	local m = model(parent, "Lamp")
	cylinder(m, "Post", 11, 0.7, cf * CFrame.new(0, 5.5, 0), BLACK)
	local bulb = ball(m, "Bulb", 2.6, cf * CFrame.new(0, 12, 0), color, { material = Enum.Material.Neon, collide = false })
	light(bulb, color, 26, 1)
end

local function cloud(parent: Instance, at: Vector3, s: number)
	local m = model(parent, "Cloud")
	for i, offset in ipairs({ Vector3.new(0, 0, 0), Vector3.new(11, -2, 2), Vector3.new(-11, -2, -1) }) do
		part(m, "Puff", Vector3.new(20, 11, 14) * (i == 1 and s or s * 0.8), CFrame.new(at + offset * s), WHITE, { ellipsoid = true, collide = false })
	end
end

---------------------------------------------------------------------------------------------------
-- Ground, roads, boundary
---------------------------------------------------------------------------------------------------
local function buildGround(map: Instance)
	local m = model(map, "Ground")
	local sizeX, sizeZ = EDGE_X * 2, EDGE_Z_MAX - EDGE_Z_MIN
	local midZ = (EDGE_Z_MAX + EDGE_Z_MIN) / 2
	part(m, "Grass", Vector3.new(sizeX, 6, sizeZ), CFrame.new(0, -3, midZ), GRASS, { material = Enum.Material.Grass })

	part(m, "Road", Vector3.new(ROAD_HALF * 2, 0.6, BUILDING_Z * 2), CFrame.new(0, -0.1, 0), ROAD)
	local lobbyDepth = EDGE_Z_MAX - 6 - BUILDING_Z
	part(m, "Plaza", Vector3.new(80, 0.6, lobbyDepth), CFrame.new(0, -0.1, BUILDING_Z + lobbyDepth / 2), rgb(120, 95, 200))

	-- Cartoon fence with an invisible wall behind it.
	local panels = 14
	local function fence(from: Vector3, to: Vector3)
		local step = (to - from) / panels
		for i = 1, panels do
			local tall = i % 2 == 0
			local a = from + step * (i - 0.5)
			local h = tall and 12 or 9
			part(m, "Fence", Vector3.new(2, h, step.Magnitude), CFrame.lookAt(a, a + step) + Vector3.new(0, h / 2, 0), ACCENTS[i % #ACCENTS + 1])
		end
		local mid = (from + to) / 2
		part(m, "Boundary", Vector3.new(2, 100, (to - from).Magnitude), CFrame.lookAt(mid, to) + Vector3.new(0, 50, 0), WHITE, { transparency = 1 })
	end
	local x, z0, z1 = EDGE_X - 1, EDGE_Z_MIN + 2, EDGE_Z_MAX - 2
	fence(Vector3.new(-x, 0, z0), Vector3.new(-x, 0, z1))
	fence(Vector3.new(x, 0, z0), Vector3.new(x, 0, z1))
	fence(Vector3.new(-EDGE_X, 0, z0 - 1), Vector3.new(EDGE_X, 0, z0 - 1))
	fence(Vector3.new(-EDGE_X, 0, z1 + 1), Vector3.new(EDGE_X, 0, z1 + 1))
end

---------------------------------------------------------------------------------------------------
-- Belt
---------------------------------------------------------------------------------------------------
local function buildBelt(map: Instance): BasePart
	local m = model(map, "Conveyor")
	local belt = part(m, "Belt", Vector3.new(BELT_WIDTH, BELT_TOP, BELT_HALF * 2), CFrame.new(0, BELT_TOP / 2, 0), rgb(45, 42, 62), { touch = true })
	-- Anchored parts with a velocity carry whoever stands on them.
	belt.AssemblyLinearVelocity = Vector3.new(0, 0, Config.ConveyorSpeed)
	belt:SetAttribute("ChevronStep", CHEVRON_STEP)

	for _, side in ipairs({ -1, 1 }) do
		local x = side * (BELT_WIDTH + RIM_WIDTH) / 2
		local rim = part(m, "Rim", Vector3.new(RIM_WIDTH, BELT_TOP + 0.3, BELT_HALF * 2), CFrame.new(x, (BELT_TOP + 0.3) / 2, 0), GOLD)
		-- Glows that stream along the rims on every client without any script.
		local from = Instance.new("Attachment")
		from.Position = Vector3.new(0, 0.9, -BUILDING_Z)
		from.Parent = rim
		local to = Instance.new("Attachment")
		to.Position = Vector3.new(0, 0.9, BUILDING_Z)
		to.Parent = rim
		local beam = Instance.new("Beam")
		beam.Attachment0 = from
		beam.Attachment1 = to
		beam.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		beam.TextureMode = Enum.TextureMode.Static
		beam.TextureLength = 6
		beam.TextureSpeed = Config.ConveyorSpeed / 6
		beam.Color = ColorSequence.new(rgb(90, 255, 240), PINK)
		beam.Transparency = NumberSequence.new(0)
		beam.LightEmission = 1
		beam.FaceCamera = true
		beam.Segments = 1
		beam.Width0 = 1.4
		beam.Width1 = 1.4
		beam.Parent = rim
	end

	-- Tagged so a client can scroll them: z offset = (time * speed) % ChevronStep looks seamless,
	-- because both ends of the pattern are hidden inside the mouths.
	local facing = CFrame.Angles(0, math.pi, 0) -- point along +Z
	local z = -BUILDING_Z
	local i = 0
	while z <= BUILDING_Z - CHEVRON_STEP / 2 do
		i = i + 1
		for _, bar in ipairs(chevron(m, "Chevron", CFrame.new(0, BELT_TOP + 0.04, z) * facing, 3.6, i % 2 == 0 and PINK or rgb(90, 255, 240))) do
			CollectionService:AddTag(bar, "BeltChevron")
		end
		z = z + CHEVRON_STEP
	end
	return belt
end

---------------------------------------------------------------------------------------------------
-- Factory (belt start) and shredder (belt end): the same monster building in two moods.
-- cf is the ground centre of its face; -Z looks out of the mouth.
---------------------------------------------------------------------------------------------------
local MOUTH_HALF = BELT_WIDTH / 2 + RIM_WIDTH
local MOUTH_H = 13
local BUILDING_HALF = 17
local BUILDING_H = 19
local BUILDING_DEPTH = 20

local function buildMonster(map: Instance, name: string, cf: CFrame, body: Color3, glow: Color3, title: string): Model
	local m = model(map, name)
	local sideW = BUILDING_HALF - MOUTH_HALF
	for _, side in ipairs({ -1, 1 }) do
		part(m, "Cheek", Vector3.new(sideW, BUILDING_H, BUILDING_DEPTH), cf * CFrame.new(side * (MOUTH_HALF + sideW / 2), BUILDING_H / 2, BUILDING_DEPTH / 2), body, { shadow = true })
		-- Bulging eyes with angry brows on top of the face.
		googlyEye(m, cf * CFrame.new(side * 5, BUILDING_H + 2, 0.5), 7)
		part(m, "Brow", Vector3.new(7.5, 1.4, 1.6), cf * CFrame.new(side * 5, BUILDING_H + 6, -1.5) * CFrame.Angles(0, 0, side * 0.35), BLACK, { collide = false })
		part(m, "MouthTrim", Vector3.new(1, MOUTH_H, 0.6), cf * CFrame.new(side * (MOUTH_HALF + 0.5), MOUTH_H / 2, -0.3), glow, { material = Enum.Material.Neon, collide = false })
		local chimney = cylinder(m, "Chimney", 13, 4, cf * CFrame.new(side * 12.5, BUILDING_H + 6.5, 14), rgb(110, 105, 130), { shadow = true })
		smoke(chimney, glow)
		cylinder(m, "ChimneyRing", 1.4, 4.8, cf * CFrame.new(side * 12.5, BUILDING_H + 11, 14), glow, { material = Enum.Material.Neon })
	end
	part(m, "Forehead", Vector3.new(MOUTH_HALF * 2, BUILDING_H - MOUTH_H, BUILDING_DEPTH), cf * CFrame.new(0, (BUILDING_H + MOUTH_H) / 2, BUILDING_DEPTH / 2), body, { shadow = true })
	part(m, "Throat", Vector3.new(MOUTH_HALF * 2, MOUTH_H, BUILDING_DEPTH - 6), cf * CFrame.new(0, MOUTH_H / 2, 6 + (BUILDING_DEPTH - 6) / 2), BLACK)
	part(m, "MouthTrimTop", Vector3.new(MOUTH_HALF * 2 + 2, 1, 0.6), cf * CFrame.new(0, MOUTH_H + 0.5, -0.3), glow, { material = Enum.Material.Neon, collide = false })
	for i = -2, 2 do
		part(m, "Tooth", Vector3.new(1.9, 1.8, 0.8), cf * CFrame.new(i * 2.8, MOUTH_H - 0.9, 0.5), WHITE, { collide = false })
	end

	local glowPlane = part(m, "Portal", Vector3.new(MOUTH_HALF * 2, MOUTH_H, 0.4), cf * CFrame.new(0, MOUTH_H / 2, 1.6), glow, {
		material = Enum.Material.Neon,
		transparency = 0.4,
		collide = false,
	})
	light(glowPlane, glow, 30, 2.5)
	sparkles(glowPlane, glow, 14, 6, 1)

	local board = part(m, "Board", Vector3.new(30, 7, 1), cf * CFrame.new(0, BUILDING_H + 15, 6), BLACK)
	part(m, "BoardGlow", Vector3.new(31.4, 8.4, 0.6), cf * CFrame.new(0, BUILDING_H + 15, 6), glow, { material = Enum.Material.Neon, collide = false })
	part(m, "BoardPost", Vector3.new(2, 11, 0.5), cf * CFrame.new(0, BUILDING_H + 5.4, 6), BLACK)
	surfaceText(board, Enum.NormalId.Front, title, glow, 20, 500)
	surfaceText(board, Enum.NormalId.Back, title, glow, 20, 500)
	return m
end

local function buildEnds(map: Instance)
	local start = CFrame.new(0, 0, -BUILDING_Z) * CFrame.Angles(0, math.pi, 0)
	buildMonster(map, "Factory", start, rgb(130, 80, 230), rgb(90, 255, 160), "ROT FACTORY")
	local finish = CFrame.new(0, 0, BUILDING_Z)
	local shredder = buildMonster(map, "Shredder", finish, rgb(225, 55, 70), rgb(255, 150, 40), "THE SHREDDER")

	-- Rollers at the back of the mouth.
	for i = 0, 2 do
		part(shredder, "Roller", Vector3.new(MOUTH_HALF * 2, 1.8, 1.8), finish * CFrame.new(0, 1.4 + i * 2.4, 5), rgb(190, 195, 210), {
			shape = Enum.PartType.Cylinder,
			material = Enum.Material.Metal,
		})
	end
end

---------------------------------------------------------------------------------------------------
-- Plot
---------------------------------------------------------------------------------------------------
-- cf: centre-bottom of a wall running along its X axis.
local function wall(m: Instance, cf: CFrame, length: number, accent: Color3)
	part(m, "Wall", Vector3.new(length, 5, WALL), cf * CFrame.new(0, 2.5, 0), accent, { shadow = true })
	part(m, "Window", Vector3.new(length, WALL_H - 6, WALL), cf * CFrame.new(0, 5 + (WALL_H - 6) / 2, 0), accent:Lerp(WHITE, 0.6), { transparency = 0.65 })
	part(m, "WallTrim", Vector3.new(length, 1, WALL), cf * CFrame.new(0, WALL_H - 0.5, 0), WHITE)
	local barrier = BARRIER_TOP - WALL_H
	part(m, "Barrier", Vector3.new(length, barrier, WALL), cf * CFrame.new(0, WALL_H + barrier / 2, 0), WHITE, { transparency = 1 })
end

local function buildArch(m: Instance, frame: CFrame, z: number, color: Color3)
	local segments = 6
	local function point(i: number): Vector3
		local a = math.pi - i / segments * math.pi
		return Vector3.new(math.cos(a) * (HALF_W + WALL / 2), WALL_H - 0.4 + math.sin(a) * 9, z)
	end
	for i = 1, segments do
		local a, b = point(i - 1), point(i)
		part(m, "Arch", Vector3.new(1.2, 1.2, (b - a).Magnitude + 0.5), frame * CFrame.lookAt((a + b) / 2, b), color, { collide = false })
	end
end

local function buildPlot(map: Instance, index: number, frame: CFrame): Plot
	local m = model(map, "Plot" .. index)
	m:SetAttribute("PlotIndex", index)
	local accent = ACCENTS[(index - 1) % #ACCENTS + 1]
	local neon = { material = Enum.Material.Neon, collide = false }

	-- Floor, doorstep, carpets
	local first, thickness = WALL / 2, 0.8
	part(m, "Floor", Vector3.new(HALF_W * 2, thickness, DEPTH - first), frame * CFrame.new(0, FLOOR - thickness / 2, (DEPTH + first) / 2), accent:Lerp(WHITE, 0.75))
	part(m, "Doorstep", Vector3.new(GATE_HALF * 2, thickness, WALL), frame * CFrame.new(0, FLOOR - thickness / 2, 0), accent)
	local carpetLength = ROAD_HALF - MOUTH_HALF
	part(m, "Carpet", Vector3.new(12, 0.35, carpetLength), frame * CFrame.new(0, 0.175, -WALL / 2 - carpetLength / 2), accent)
	part(m, "Aisle", Vector3.new(7, 0.12, DEPTH - 4), frame * CFrame.new(0, FLOOR + 0.06, 2 + (DEPTH - 4) / 2), accent)
	for i = 0, 1 do
		chevron(m, "Arrow", frame * CFrame.new(0, 0.4, -8 - i * 9) * CFrame.Angles(0, math.pi, 0), 3, WHITE)
	end

	-- Walls: back spans the full width, sides fit between front and back
	wall(m, frame * CFrame.new(0, 0, DEPTH + WALL / 2), OUTER_W, accent)
	local sideLength = DEPTH - first
	local frontLength = OUTER_W / 2 - GATE_HALF
	for _, side in ipairs({ -1, 1 }) do
		wall(m, frame * CFrame.new(side * (HALF_W + WALL / 2), 0, (DEPTH + first) / 2) * CFrame.Angles(0, math.pi / 2, 0), sideLength, accent)
		wall(m, frame * CFrame.new(side * (GATE_HALF + frontLength / 2), 0, 0), frontLength, accent)
		part(m, "GatePost", Vector3.new(1.4, WALL_H, 1), frame * CFrame.new(side * (GATE_HALF + 0.9), WALL_H / 2, -WALL / 2 - 0.5), WHITE, { material = Enum.Material.Neon, collide = false })
	end
	part(m, "Lintel", Vector3.new(GATE_HALF * 2, WALL_H - GATE_H, WALL), frame * CFrame.new(0, (WALL_H + GATE_H) / 2, 0), accent)
	part(m, "Barrier", Vector3.new(GATE_HALF * 2, BARRIER_TOP - WALL_H, WALL), frame * CFrame.new(0, (BARRIER_TOP + WALL_H) / 2, 0), WHITE, { transparency = 1 })

	-- Open roof: arches keep it airy and never block the camera
	for i, z in ipairs({ 6, 25, 44 }) do
		buildArch(m, frame, z, i == 2 and WHITE or accent)
	end

	-- Sign
	local board = part(m, "Sign", Vector3.new(28, 6, 1), frame * CFrame.new(0, WALL_H + 3.6, 0), BLACK, { shadow = true })
	part(m, "SignGlow", Vector3.new(29.2, 7.1, 0.6), frame * CFrame.new(0, WALL_H + 3.6, 0.5), accent, neon)
	local sign = surfaceText(board, Enum.NormalId.Front, "EMPTY BASE", WHITE, 24, 300)
	sign.Name = "OwnerName"

	-- Pads. They poke through the floor and do not collide, so feet always overlap them.
	local function pad(name: string, x: number, color: Color3): Part
		local at = frame * CFrame.new(x, FLOOR, PAD_Z)
		part(m, name .. "Rim", Vector3.new(PAD_SIZE + 1.2, 0.2, PAD_SIZE + 1.2), at * CFrame.new(0, 0.1, 0), BLACK)
		local p = part(m, name, Vector3.new(PAD_SIZE, 0.9, PAD_SIZE), at * CFrame.new(0, 0.05, 0), color, {
			material = Enum.Material.Neon,
			collide = false,
			touch = true,
		})
		sparkles(p, color, 5, 5, 0.6)
		return p
	end
	local collectPart = pad("CollectPad", PAD_X, rgb(70, 255, 110))
	local lockPart = pad("LockPad", -PAD_X, rgb(255, 80, 80))
	light(collectPart, rgb(70, 255, 110), 14, 1.2)
	local cashLabel = padDisplay(collectPart, "COLLECT", "$0", rgb(110, 255, 130))
	local lockLabel = padDisplay(lockPart, "LOCK BASE", "READY", rgb(255, 215, 90))

	-- Pedestals
	local slots: { CFrame } = {}
	local slotParts: { BasePart } = {}
	for i = 1, Config.MaxSlots do
		local row = math.floor((i - 1) / #COLUMNS)
		local x = COLUMNS[(i - 1) % #COLUMNS + 1]
		local at = frame * CFrame.new(x, 0, FIRST_ROW + row * ROW_STEP)
		local locked = i > Config.BaseSlots
		part(m, "PedestalBase", Vector3.new(PED_BASE, 0.5, PED_BASE), at * CFrame.new(0, FLOOR + 0.25, 0), accent)
		part(m, "PedestalGlow", Vector3.new(PED_TOP_SIZE + 0.4, 0.2, PED_TOP_SIZE + 0.4), at * CFrame.new(0, FLOOR + 0.6, 0), WHITE, { material = Enum.Material.Neon })
		local bottom = FLOOR + 0.7
		local top = part(m, "Slot" .. i, Vector3.new(PED_TOP_SIZE, PED_TOP - bottom, PED_TOP_SIZE), at * CFrame.new(0, (PED_TOP + bottom) / 2, 0), locked and rgb(120, 115, 140) or WHITE, { shadow = true })
		top:SetAttribute("SlotIndex", i)
		local rebirth = math.ceil((i - Config.BaseSlots) / Config.SlotsPerRebirth)
		surfaceText(top, Enum.NormalId.Front, locked and ("REBIRTH " .. rebirth) or ("SLOT " .. i), locked and rgb(255, 190, 80) or accent, 60, 70)
		slots[i] = at * CFrame.new(0, PED_TOP, 0)
		slotParts[i] = top
	end

	local bulb = ball(m, "BaseLight", 2.4, frame * CFrame.new(0, WALL_H + 7.2, 25), WHITE, { material = Enum.Material.Neon, collide = false })
	light(bulb, accent:Lerp(WHITE, 0.5), 45, 1)

	-- Gate shield: fills the opening exactly. The server flips Transparency and CanCollide.
	local shield = part(m, "Shield", Vector3.new(GATE_HALF * 2, GATE_H - FLOOR, 0.8), frame * CFrame.new(0, (GATE_H + FLOOR) / 2, 0), accent, {
		material = Enum.Material.Neon,
		transparency = 1,
		collide = false,
		touch = true,
	})
	local zone = part(m, "Zone", Vector3.new(HALF_W * 2, 24, DEPTH - first), frame * CFrame.new(0, 12, (DEPTH + first) / 2), accent, {
		transparency = 1,
		collide = false,
		touch = true,
	})

	return {
		index = index,
		model = m,
		spawn = frame * CFrame.new(0, FLOOR + 3.2, 10),
		slots = slots,
		slotParts = slotParts,
		collectPart = collectPart,
		lockPart = lockPart,
		shield = shield,
		zone = zone,
		sign = sign,
		cashLabel = cashLabel,
		lockLabel = lockLabel,
	}
end

local function buildPlots(map: Instance): { Plot }
	local plots: { Plot } = {}
	for index = 1, Config.MaxPlayers do
		local side = index <= PER_SIDE and -1 or 1
		local order = (index - 1) % PER_SIDE
		local z = (order - (PER_SIDE - 1) / 2) * PITCH
		local origin = Vector3.new(side * ENTRANCE_X, 0, z)
		plots[index] = buildPlot(map, index, CFrame.lookAt(origin, Vector3.new(0, 0, z)))
	end
	return plots
end

---------------------------------------------------------------------------------------------------
-- Lobby and scenery
---------------------------------------------------------------------------------------------------
local function buildLobby(map: Instance): CFrame
	local m = model(map, "Lobby")
	local top = 0.7
	cylinder(m, "SpawnRing", 0.3, 24, CFrame.new(0, 0.35, LOBBY_Z), GOLD)
	local spawnLocation = Instance.new("SpawnLocation")
	spawnLocation.Name = "LobbySpawn"
	spawnLocation.Anchored = true
	spawnLocation.Neutral = true
	spawnLocation.Duration = 0
	spawnLocation.Size = Vector3.new(14, 0.5, 14)
	spawnLocation.CFrame = CFrame.new(0, top - 0.25, LOBBY_Z)
	spawnLocation.Color = PINK
	spawnLocation.Material = Enum.Material.SmoothPlastic
	spawnLocation.TopSurface = Enum.SurfaceType.Smooth
	spawnLocation.CastShadow = false
	spawnLocation.Parent = m

	-- Game title on the back of the shredder, right in front of the spawn.
	local backZ = BUILDING_Z + BUILDING_DEPTH
	local title = part(m, "Title", Vector3.new(30, 9, 1), CFrame.new(0, 9, backZ + 0.9), BLACK)
	part(m, "TitleGlow", Vector3.new(31.6, 10.6, 0.6), CFrame.new(0, 9, backZ + 0.35), rgb(90, 255, 240), { material = Enum.Material.Neon, collide = false })
	surfaceText(title, Enum.NormalId.Back, Config.GameName, GOLD, 24, 300)

	-- Boards angled at the spawn point
	local boards = {
		{ x = -30, text = "1. BUY WEIRDOS OFF THE BELT\n2. THEY EARN CASH IN YOUR BASE\n3. STEP ON COLLECT", color = rgb(110, 255, 130) },
		{ x = 30, text = "STEAL FROM UNLOCKED BASES\nSLAP THIEVES\nLOCK YOUR GATE", color = rgb(255, 120, 130) },
	}
	for _, info in ipairs(boards) do
		local at = Vector3.new(info.x, 6.5, LOBBY_Z)
		local cf = CFrame.lookAt(at, Vector3.new(0, 6.5, LOBBY_Z))
		local board = part(m, "HelpBoard", Vector3.new(18, 9, 1), cf, BLACK, { shadow = true })
		part(m, "HelpGlow", Vector3.new(19.2, 10.2, 0.6), cf * CFrame.new(0, 0, 0.5), info.color, { material = Enum.Material.Neon, collide = false })
		for _, side in ipairs({ -1, 1 }) do
			part(m, "HelpLeg", Vector3.new(1, 2, 1), cf * CFrame.new(side * 7, -5.5, 0), BLACK)
		end
		surfaceText(board, Enum.NormalId.Front, info.text, info.color, 24, 150)
	end

	-- Arrows leading around both sides of the shredder
	for _, side in ipairs({ -1, 1 }) do
		for i = 0, 3 do
			chevron(m, "PathArrow", CFrame.new(side * 25, 0.3, 156 - i * 8), 3, GOLD)
		end
	end
	return CFrame.new(0, top + 3.2, LOBBY_Z) -- identity rotation: looks down -Z at the title and the belt
end

local function buildScenery(map: Instance)
	local m = model(map, "Scenery")

	-- Lamps, cones and road dashes in line with the alleys between plots, clear of every entrance
	for _, side in ipairs({ -1, 1 }) do
		for i = 0, PER_SIDE do
			local z = (i - PER_SIDE / 2) * PITCH
			local inward = CFrame.Angles(0, side * math.pi / 2, 0) -- -Z towards the belt
			lamp(m, CFrame.new(side * 31, 0.2, z - 2.6), ACCENTS[i % #ACCENTS + 1])
			trafficCone(m, CFrame.new(side * 30.5, 0.2, z + 1.6) * inward, 1.1)
			for d = -1, 1 do
				part(m, "RoadDash", Vector3.new(0.9, 0.2, 5), CFrame.new(side * 20, 0.22, z + d * 8 - (i == PER_SIDE and 4 or 0) + (i == 0 and 4 or 0)), WHITE, { collide = false })
			end
		end
	end

	-- Back gardens
	for _, side in ipairs({ -1, 1 }) do
		local inward = CFrame.Angles(0, side * math.pi / 2, 0)
		local x = side * 97
		donut(m, CFrame.new(x, 0, 0) * inward, 10, side < 0 and PINK or rgb(90, 220, 255))
		toilet(m, CFrame.new(x, 0, side * 80) * inward, 1.5, side < 0 and PINK or GOLD)
		duck(m, CFrame.new(x, 0, side * -80) * inward, 1.9, rgb(255, 225, 50))
		local z = -145
		local i = 0
		while z <= 190 do
			-- skip the spots taken by the big props
			if math.abs(z) > 16 and math.abs(math.abs(z) - 80) > 16 then
				i = i + 1
				lollipopTree(m, CFrame.new(side * (94 + (i % 3) * 3), 0, z), 0.9 + (i % 3) * 0.15, ACCENTS[(i + (side < 0 and 0 or 3)) % #ACCENTS + 1])
			end
			z = z + 19
		end
	end

	-- Lobby mascots and factory yard
	toilet(m, CFrame.new(-60, 0, LOBBY_Z) * CFrame.Angles(0, -math.pi / 2, 0), 1.6, rgb(90, 255, 240))
	duck(m, CFrame.new(60, 0, LOBBY_Z) * CFrame.Angles(0, math.pi / 2, 0), 2, PINK)
	duck(m, CFrame.new(-45, 0, -143) * CFrame.Angles(0, math.pi, 0), 1.4, rgb(90, 220, 255))
	toilet(m, CFrame.new(45, 0, -143) * CFrame.Angles(0, math.pi, 0), 1.1, ORANGE)
	for i = 0, 3 do
		trafficCone(m, CFrame.new(-24 + i * 16, 0.2, 189), 1.4)
	end

	for i, at in ipairs({
		Vector3.new(-80, 85, -110),
		Vector3.new(70, 95, -60),
		Vector3.new(-60, 100, 10),
		Vector3.new(85, 88, 60),
		Vector3.new(-85, 92, 120),
		Vector3.new(30, 105, 150),
	}) do
		cloud(m, at, 1 + (i % 3) * 0.3)
	end
end

---------------------------------------------------------------------------------------------------
-- Lighting
---------------------------------------------------------------------------------------------------
local function setLighting()
	-- Reuse whatever the place already has, so rebuilding never stacks effects.
	local function effect(className: string): any
		local found = Lighting:FindFirstChildOfClass(className)
		if not found then
			found = Instance.new(className)
			found.Parent = Lighting
		end
		return found
	end

	Lighting.ClockTime = 14.2
	Lighting.GeographicLatitude = 25
	Lighting.Brightness = 2.4
	Lighting.Ambient = rgb(120, 110, 150)
	Lighting.OutdoorAmbient = rgb(150, 145, 175)
	Lighting.EnvironmentDiffuseScale = 0.5
	Lighting.EnvironmentSpecularScale = 0.3
	Lighting.GlobalShadows = true
	Lighting.FogEnd = 100000

	local sky = effect("Sky") -- a fresh Sky uses the engine's built-in skybox
	sky.SunAngularSize = 14

	local atmosphere = effect("Atmosphere")
	atmosphere.Density = 0.25
	atmosphere.Offset = 0.2
	atmosphere.Color = rgb(205, 225, 255)
	atmosphere.Decay = rgb(255, 190, 225)
	atmosphere.Glare = 0.1
	atmosphere.Haze = 0.8

	local bloom = effect("BloomEffect")
	bloom.Intensity = 0.5
	bloom.Size = 24
	bloom.Threshold = 1.6

	local grade = effect("ColorCorrectionEffect")
	grade.Brightness = 0.02
	grade.Contrast = 0.1
	grade.Saturation = 0.25
	grade.TintColor = rgb(255, 250, 245)
end

---------------------------------------------------------------------------------------------------
-- Public
---------------------------------------------------------------------------------------------------
local built: MapInfo? = nil

function MapBuilder.build(): MapInfo
	local existing = workspace:FindFirstChild("Map")
	if built and existing and built.plots[1].model.Parent == existing then
		return built
	end
	if existing then
		existing:Destroy()
	end
	-- The Studio templates ship a Baseplate and SpawnLocation at our ground height.
	for _, name in ipairs({ "Baseplate", "SpawnLocation" }) do
		local leftover = workspace:FindFirstChild(name)
		if leftover and leftover:IsA("BasePart") then
			leftover:Destroy()
		end
	end

	local map = Instance.new("Model")
	map.Name = "Map"
	buildGround(map)
	local belt = buildBelt(map)
	buildEnds(map)
	local plots = buildPlots(map)
	local lobbySpawn = buildLobby(map)
	buildScenery(map)
	setLighting()
	map.Parent = workspace -- parent last: one replication burst, no half-built map

	-- Both ends sit behind the glowing planes. They look along the direction of travel (+Z).
	local travel = CFrame.Angles(0, math.pi, 0)
	local info: MapInfo = {
		plots = plots,
		conveyorStart = CFrame.new(0, BELT_TOP, -(BUILDING_Z + 3)) * travel,
		conveyorEnd = CFrame.new(0, BELT_TOP, BUILDING_Z + 3) * travel,
		conveyorPart = belt,
		lobbySpawn = lobbySpawn,
	}
	built = info
	return info
end

return MapBuilder
