--!strict
-- CharacterBuilder.build(id, mutation) -> Model
-- Uses an imported Blender model from ReplicatedStorage.BrainrotModels when there is one,
-- otherwise builds the character from Parts. Finished templates are cached and cloned.
--
-- Placing a character with its feet on a surface CFrame:
--   model:PivotTo(surface * CFrame.new(0, model.PrimaryPart.Size.Y / 2, 0))
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Characters = require(script.Parent.Characters)
local Config = require(script.Parent.Config)

local CharacterBuilder = {}

local HEIGHT, MAX_WIDTH = 5, 7
local COSMIC_HEIGHT, COSMIC_MAX_WIDTH = 8, 10.5

type Spec = {
	name: string,
	shape: string, -- Block | Ball | Cylinder | Wedge
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	transparency: number,
}

--------------------------------------------------------------------------------------------------
-- Modelling helpers. Models face -Z, so +X is the character's own right.
-- Every helper appends to `out`, which buildFromParts swaps in.
--------------------------------------------------------------------------------------------------
local out: { Spec } = {}

local V = Vector3.new
local H = Color3.fromHex
local cos, sin, rad = math.cos, math.sin, math.rad

local Smooth = Enum.Material.SmoothPlastic
local Neon = Enum.Material.Neon
local Metal = Enum.Material.Metal
local Glass = Enum.Material.Glass
local Fabric = Enum.Material.Fabric

local WHITE, BLACK, DARK = H("ffffff"), H("15131c"), H("4a1226")
local PINK, RED, GOLD = H("ff7fa6"), H("e8283c"), H("ffc832")

-- Degrees, applied in X, Y, Z order.
local function R(x: number, y: number, z: number): CFrame
	return CFrame.Angles(rad(x), rad(y), rad(z))
end

local function add(name: string, shape: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, transparency: number?)
	table.insert(out, {
		name = name,
		shape = shape,
		size = size,
		cf = cf,
		color = color,
		material = material or Smooth,
		transparency = transparency or 0,
	})
end

local function block(name: string, size: Vector3, pos: Vector3, color: Color3, rot: CFrame?, material: Enum.Material?, transparency: number?)
	add(name, "Block", size, CFrame.new(pos) * (rot or CFrame.identity), color, material, transparency)
end

-- Any ellipsoid.
local function ball(name: string, size: Vector3, pos: Vector3, color: Color3, rot: CFrame?, material: Enum.Material?, transparency: number?)
	add(name, "Ball", size, CFrame.new(pos) * (rot or CFrame.identity), color, material, transparency)
end

-- Cylinder between two points. Roblox cylinders extend along their local X axis.
local function rod(name: string, a: Vector3, b: Vector3, diameter: number, color: Color3, material: Enum.Material?, transparency: number?)
	local x = (b - a).Unit
	local z = x:Cross(if math.abs(x.Y) > 0.99 then Vector3.zAxis else Vector3.yAxis).Unit
	local cf = CFrame.fromMatrix((a + b) / 2, x, z:Cross(x), z)
	add(name, "Cylinder", V((b - a).Magnitude, diameter, diameter), cf, color, material, transparency)
end

-- Rounded, optionally tapering tube through a list of points. The first end is usually buried in
-- the body, so it only gets a round cap on request.
local function tube(name: string, points: { Vector3 }, d0: number, d1: number, color: Color3, capStart: boolean?)
	local n = #points
	for i = 1, n do
		local d = d0 + (d1 - d0) * (i - 1) / (n - 1)
		if i > 1 or capStart then
			ball(name, V(d, d, d), points[i], color)
		end
		if i > 1 then
			rod(name, points[i - 1], points[i], d, color)
		end
	end
end

-- Flat triangle made of two wedges (a wedge's tall face is its local +Z side).
local function tri(name: string, a: Vector3, b: Vector3, c: Vector3, thickness: number, color: Color3, material: Enum.Material?)
	local ab, bc, ca = (b - a).Magnitude, (c - b).Magnitude, (a - c).Magnitude
	if bc >= ab and bc >= ca then
		a, b, c = b, c, a
	elseif ca >= ab and ca >= bc then
		a, b, c = c, a, b
	end
	local along = (b - a).Unit
	local foot = a + along * (c - a):Dot(along)
	local up = (c - foot).Unit
	local h = (c - foot).Magnitude
	for _, half in { { p = a, back = along }, { p = b, back = -along } } do
		local length = (foot - half.p).Magnitude
		if length > 0.05 then
			local cf = CFrame.fromMatrix((half.p + foot) / 2 + up * h / 2, up:Cross(half.back), up, half.back)
			add(name, "Wedge", V(thickness, h, length), cf, color, material)
		end
	end
end

-- Point on an ellipsoid's surface; yaw 0 is the front, positive yaw turns towards +X.
local function surf(center: Vector3, size: Vector3, yaw: number, pitch: number): Vector3
	local y, p = rad(yaw), rad(pitch)
	return center + V(sin(y) * cos(p) * size.X, sin(p) * size.Y, -cos(y) * cos(p) * size.Z) / 2
end

local function eye(pos: Vector3, s: number, gaze: Vector3, iris: Color3?)
	local g = gaze.Unit
	ball("Eye", V(s, s, s), pos, WHITE)
	if iris then
		ball("Iris", V(s * 0.72, s * 0.72, s * 0.72), pos + g * (s * 0.18), iris)
		ball("Pupil", V(s * 0.5, s * 0.5, s * 0.5), pos + g * (s * 0.32), BLACK)
	else
		ball("Pupil", V(s * 0.66, s * 0.66, s * 0.66), pos + g * (s * 0.22), BLACK)
	end
	if s >= 0.8 then
		ball("Shine", V(s * 0.2, s * 0.2, s * 0.2), pos + g * (s * 0.44) + V(s * 0.12, s * 0.15, 0), WHITE, nil, Neon)
	end
end

-- Two mirrored eyes.
local function eyes(x: number, y: number, z: number, s: number, gx: number, gy: number, iris: Color3?)
	eye(V(-x, y, z), s, V(gx, gy, -1), iris)
	eye(V(x, y, z), s, V(gx, gy, -1), iris)
end

-- tilt > 0 is angry, tilt < 0 is worried.
local function brows(x: number, y: number, z: number, w: number, tilt: number, d: number, color: Color3)
	for _, s in { -1, 1 } do
		rod("Brow", V(s * (x - w / 2), y - tilt, z), V(s * (x + w / 2), y + tilt, z), d, color)
	end
end

local function mouth(y: number, z: number, w: number, h: number)
	ball("Mouth", V(w, h, 0.3), V(0, y, z), DARK)
	ball("Tongue", V(w * 0.6, h * 0.45, 0.3), V(0, y - h * 0.22, z - 0.05), PINK)
end

--------------------------------------------------------------------------------------------------
-- The roster. Sizes are design units; every model is normalised to its target height afterwards.
--------------------------------------------------------------------------------------------------
local builders: { [string]: () -> () } = {}

--@BUILDERS
builders.ToastyMcGlorp = function()
	local crust, crumb, frog = H("b4662a"), H("ffdf9e"), H("4fc34a")
	block("Crust", V(3, 2.3, 0.8), V(0, 2.75, 0), crust)
	block("Crumb", V(2.55, 2.1, 0.8), V(0, 2.8, -0.1), crumb)
	for _, s in { -1, 1 } do
		rod("Crust", V(s * 0.8, 4, -0.4), V(s * 0.8, 4, 0.4), 1.75, crust)
		rod("Crumb", V(s * 0.8, 3.95, -0.5), V(s * 0.8, 3.95, 0.3), 1.35, crumb)
		ball("Cheek", V(0.5, 0.32, 0.2), V(s * 0.98, 2.75, -0.48), PINK)
		ball("Thigh", V(0.85, 1.25, 1), V(s * 1.35, 1.35, 0.1), frog, R(0, 0, s * 35))
		rod("Shin", V(s * 1.7, 1.1, 0.1), V(s * 1.15, 0.2, -0.1), 0.38, frog)
		for _, t in { -1, 0, 1 } do
			ball("Toe", V(0.34, 0.24, 1), V(s * 1.25 + t * 0.3, 0.14, -0.5), frog, R(0, t * -28, 0))
		end
		rod("Arm", V(s * 1.45, 3, 0), V(s * 2.05, 3.7, -0.2), 0.25, frog)
		ball("Hand", V(0.5, 0.5, 0.4), V(s * 2.1, 3.8, -0.2), frog)
	end
	block("Butter", V(1, 0.35, 0.95), V(0.35, 4.95, -0.05), H("ffee58"), R(0, 15, -8))
	eyes(0.62, 3.65, -0.6, 1.05, 0.25, 0.1, H("63d14f"))
	mouth(2.6, -0.45, 1.2, 0.65)
end

builders.Sockodile = function()
	local green, light, stripe, wool = H("3fae4c"), H("a8e07a"), H("ff5a5a"), H("fff3dc")
	-- A sock puppet crocodile: ankle tube upright, foot of the sock is the snout.
	rod("Cuff", V(0, 0.55, 0.4), V(0, 1.05, 0.4), 2.1, stripe, Fabric)
	for i = 0, 2 do
		rod("Sock", V(0, 1.05 + i * 0.8, 0.4), V(0, 1.5 + i * 0.8, 0.4), 1.8, wool, Fabric)
		rod("Stripe", V(0, 1.5 + i * 0.8, 0.4), V(0, 1.85 + i * 0.8, 0.4), 1.84, stripe, Fabric)
	end
	ball("Heel", V(2, 1.9, 2), V(0, 3.75, 0.5), green, nil, Fabric)
	ball("UpperJaw", V(1.9, 0.95, 3.2), V(0, 3.95, -1.1), green, R(8, 0, 0), Fabric)
	ball("LowerJaw", V(1.7, 0.6, 2.9), V(0, 3.05, -0.9), light, R(-10, 0, 0), Fabric)
	ball("Tongue", V(1.1, 0.4, 2.3), V(0, 3.32, -1), PINK, R(-8, 0, 0))
	ball("ToePatch", V(1.5, 0.85, 1.1), V(0, 4.1, -2.25), stripe, R(8, 0, 0), Fabric)
	for _, s in { -1, 1 } do
		ball("Nostril", V(0.2, 0.16, 0.2), V(s * 0.3, 4.45, -2.5), BLACK)
		for i = 0, 2 do
			ball("Tooth", V(0.24, 0.5, 0.24), V(s * (0.52 + i * 0.13), 3.65, -2.25 + i * 0.55), WHITE)
		end
		ball("Foot", V(0.95, 0.65, 1.5), V(s * 0.95, 0.32, -0.15), green)
		rod("Arm", V(s * 0.85, 2.3, 0), V(s * 1.45, 1.95, -0.6), 0.32, green)
		ball("Hand", V(0.5, 0.45, 0.5), V(s * 1.5, 1.95, -0.7), green)
	end
	tube("Tail", { V(0, 0.8, 1.2), V(0, 0.5, 2.1), V(0.3, 0.8, 2.9) }, 0.9, 0.3, green)
	eyes(0.55, 4.8, -0.35, 1.05, -0.2, 0.05, H("ffd23c"))
end

builders.BananurseKevin = function()
	local peel, tip, ripe = H("ffd92e"), H("6b4a1e"), H("fff2a8")
	tube("Banana", { V(0.55, 1.25, 0), V(0, 1.9, 0), V(-0.2, 2.8, 0), V(-0.05, 3.7, 0), V(0.45, 4.5, 0) }, 1.4, 1.05, peel, true)
	rod("Stem", V(0.55, 4.7, 0), V(0.95, 5.3, 0), 0.42, tip)
	for _, s in { -1, 1 } do
		-- Peel flapping open around the waist.
		ball("PeelFlap", V(0.7, 1.7, 0.3), V(s * 1 + 0.1, 1.5, -0.25), peel, R(-10, 0, s * 42))
		rod("Leg", V(s * 0.4 + 0.35, 0.25, 0), V(s * 0.3 + 0.35, 1, 0), 0.26, ripe)
		ball("Shoe", V(0.65, 0.45, 1), V(s * 0.45 + 0.35, 0.22, -0.2), WHITE)
	end
	rod("Arm", V(0.55, 2.5, 0), V(1.6, 3, -0.3), 0.24, peel)
	ball("Hand", V(0.45, 0.45, 0.45), V(1.65, 3, -0.3), WHITE)
	rod("Arm", V(-0.85, 2.5, 0), V(-1.6, 1.95, -0.3), 0.24, peel)
	ball("Hand", V(0.45, 0.45, 0.45), V(-1.65, 1.95, -0.3), WHITE)
	-- Syringe.
	rod("Syringe", V(1.65, 2.7, -0.55), V(1.65, 3.7, -0.55), 0.42, H("8fe6ff"), Glass, 0.25)
	rod("Medicine", V(1.65, 2.75, -0.55), V(1.65, 3.3, -0.55), 0.32, H("ff4fa0"), Neon)
	rod("Needle", V(1.65, 3.7, -0.55), V(1.65, 4.4, -0.55), 0.09, H("c8d0d8"), Metal)
	rod("Plunger", V(1.65, 2.35, -0.55), V(1.65, 2.72, -0.55), 0.24, WHITE)
	-- Nurse hat.
	block("Hat", V(1.6, 0.75, 1.1), V(0.2, 4.75, -0.1), WHITE, R(0, 0, -14))
	block("HatBrim", V(1.85, 0.25, 1.3), V(0.12, 4.42, -0.1), H("e6eef5"), R(0, 0, -14))
	block("Cross", V(0.55, 0.18, 0.1), V(0.2, 4.8, -0.68), RED, R(0, 0, -14))
	block("Cross", V(0.18, 0.55, 0.1), V(0.2, 4.8, -0.68), RED, R(0, 0, -14))
	eye(V(-0.52, 3.62, -0.55), 0.85, V(0.2, 0.05, -1), H("3aa0ff"))
	eye(V(0.32, 3.62, -0.55), 0.85, V(0.2, 0.05, -1), H("3aa0ff"))
	ball("Mouth", V(0.8, 0.45, 0.3), V(-0.12, 2.85, -0.62), DARK)
	ball("Tongue", V(0.45, 0.2, 0.3), V(-0.12, 2.74, -0.66), PINK)
end

builders.PigeonBriefcase = function()
	local leather, trim, grey, slate = H("8a4b22"), H("5b2e12"), H("9fb0c4"), H("66788f")
	block("Case", V(3.4, 2.1, 1.3), V(0, 1.95, 0), leather)
	block("Seam", V(3.5, 0.14, 1.4), V(0, 2.2, 0), trim)
	for _, s in { -1, 1 } do
		block("Corner", V(0.5, 0.5, 1.42), V(s * 1.52, 1.12, 0), GOLD, nil, Metal)
		block("Latch", V(0.4, 0.55, 0.15), V(s * 1, 2.2, -0.72), GOLD, nil, Metal)
		-- Layered wings.
		ball("Wing", V(0.5, 1.7, 1.5), V(s * 2, 2.5, 0.1), grey, R(0, 0, s * 28))
		ball("Feather", V(0.35, 1.7, 0.75), V(s * 2.4, 2.1, -0.05), slate, R(0, 0, s * 42))
		ball("Feather", V(0.35, 1.5, 0.75), V(s * 2.55, 2.55, 0.25), WHITE, R(0, 0, s * 58))
		rod("Leg", V(s * 0.7, 0.15, 0), V(s * 0.7, 0.95, 0), 0.22, H("ff7a5c"))
		for _, t in { -1, 0, 1 } do
			rod("Toe", V(s * 0.7, 0.12, 0), V(s * 0.7 + t * 0.32, 0.1, -0.65), 0.2, H("ff7a5c"))
		end
	end
	rod("Handle", V(-1.1, 3, 0.3), V(-1.1, 3.5, 0.3), 0.22, trim)
	rod("Handle", V(1.1, 3, 0.3), V(1.1, 3.5, 0.3), 0.22, trim)
	rod("Handle", V(-1.2, 3.5, 0.3), V(1.2, 3.5, 0.3), 0.26, trim)
	block("Paper", V(0.9, 0.7, 0.05), V(-1, 3.1, -0.25), WHITE, R(0, 0, 12))
	rod("Neck", V(0, 2.9, -0.1), V(0, 3.5, -0.15), 1.05, H("2fb38a"))
	rod("NeckRing", V(0, 3.4, -0.15), V(0, 3.7, -0.15), 1.1, H("9a5be0"))
	ball("Head", V(1.5, 1.4, 1.5), V(0, 4.25, -0.2), slate)
	ball("Beak", V(0.42, 0.34, 1.1), V(0, 4.02, -1.15), H("ffb03a"))
	ball("Cere", V(0.5, 0.3, 0.35), V(0, 4.22, -0.92), WHITE)
	eyes(0.52, 4.5, -0.6, 0.85, 0.2, 0, H("ff7a1e"))
	block("Tie", V(0.4, 1.2, 0.1), V(0, 2.15, -0.75), RED)
	block("TieKnot", V(0.5, 0.3, 0.14), V(0, 2.8, -0.73), H("b51428"))
end

builders.Noodlephant = function()
	local skin, ear, noodle, bowl = H("8fb4e8"), H("ffa9c4"), H("ffd765"), H("e2372f")
	ball("Bowl", V(4.3, 2.5, 4.3), V(0, 1.4, 0), bowl)
	rod("Bowl", V(0, 1.4, 0), V(0, 2.4, 0), 4.3, bowl)
	rod("Rim", V(0, 2.3, 0), V(0, 2.6, 0), 4.6, WHITE)
	rod("Broth", V(0, 2.55, 0), V(0, 2.68, 0), 4.2, H("e08a2c"))
	for _, s in { -1, 1 } do
		for _, z in { -1, 1 } do
			rod("Foot", V(s * 1.15, 0, z * 0.9), V(s * 1.05, 0.9, z * 0.8), 0.95, skin)
		end
		ball("Ear", V(2, 2.1, 0.35), V(s * 1.75, 3.75, 0.2), skin, R(0, s * -15, 0))
		ball("InnerEar", V(1.35, 1.45, 0.3), V(s * 1.8, 3.75, 0.08), ear, R(0, s * -15, 0))
		ball("Tusk", V(0.26, 0.26, 0.9), V(s * 0.62, 3.0, -1.3), WHITE, R(20, 0, 0))
		rod("Chopstick", V(1.15 + s * 0.14, 2.2, 1.2), V(1.8 + s * 0.3, 4.9, 1.6), 0.14, H("8a4b22"))
		-- Loose noodles on the broth.
		tube("Noodle", { V(s * 1.8, 2.65, -0.4), V(s * 1.4, 2.8, -1.2), V(s * 0.6, 2.7, -1.75) }, 0.24, 0.24, noodle)
	end
	ball("Head", V(2.5, 2.4, 2.1), V(0, 3.55, 0), skin)
	-- The trunk is a fat noodle that slurps out over the rim.
	tube("NoodleTrunk", { V(0, 3.2, -0.95), V(0, 3, -1.9), V(0, 2, -2.65), V(0.4, 0.75, -3), V(0.6, 1.2, -3.3) }, 0.62, 0.36, noodle)
	ball("Egg", V(0.95, 0.4, 0.8), V(-1.45, 2.75, -0.3), WHITE)
	ball("Yolk", V(0.45, 0.35, 0.45), V(-1.45, 2.85, -0.3), H("ff9d1e"))
	eyes(0.62, 3.95, -0.8, 0.9, 0.1, -0.15)
	brows(0.65, 4.62, -0.9, 0.6, -0.12, 0.14, H("56749f"))
end

builders.ToiletTurtle = function()
	local skin, dark, china = H("6fc95a"), H("3f8f43"), H("f6fbff")
	ball("Body", V(3.2, 1.2, 3.6), V(0, 0.95, 0.1), dark)
	ball("Belly", V(2.9, 0.9, 3.3), V(0, 0.7, 0), H("ffe9a0"))
	-- Toilet shell: bowl, seat, water, tank, raised lid.
	ball("Pedestal", V(2.2, 1.6, 2.3), V(0, 1.6, 0.2), china)
	rod("Bowl", V(0, 1.9, 0), V(0, 2.4, 0), 2.6, china)
	rod("Seat", V(0, 2.4, 0), V(0, 2.58, 0), 2.8, H("7fd3ff"))
	rod("Water", V(0, 2.5, 0), V(0, 2.61, 0), 1.9, H("2b8cff"), Neon)
	block("Tank", V(2.6, 2, 0.9), V(0, 3.4, 1.55), china)
	block("TankLid", V(2.85, 0.25, 1.1), V(0, 4.5, 1.55), H("7fd3ff"))
	rod("Lid", V(0, 3.45, 0.92), V(0, 3.45, 1.08), 2.1, H("7fd3ff"))
	rod("FlushHandle", V(-0.75, 4.1, 0.95), V(-1.5, 4.0, 0.95), 0.18, GOLD, Metal)
	ball("Duck", V(0.65, 0.5, 0.75), V(0.3, 2.8, 0.1), H("ffe02e"))
	ball("DuckHead", V(0.42, 0.42, 0.42), V(0.3, 3.12, -0.15), H("ffe02e"))
	ball("DuckBeak", V(0.24, 0.1, 0.26), V(0.3, 3.08, -0.4), H("ff8a1e"))
	for _, s in { -1, 1 } do
		ball("FrontFlipper", V(1.5, 0.45, 0.95), V(s * 1.75, 0.45, -1), skin, R(0, s * 25, s * -14))
		ball("BackFlipper", V(1.5, 0.45, 0.85), V(s * 1.4, 0.45, 1.25), skin, R(0, s * -30, 0))
		ball("Cheek", V(0.35, 0.22, 0.2), V(s * 0.68, 1.75, -2.72), PINK)
	end
	rod("Neck", V(0, 1.1, -1.3), V(0, 1.7, -2), 0.85, skin)
	ball("Head", V(1.8, 1.5, 1.6), V(0, 2, -2.1), skin)
	eyes(0.52, 2.45, -2.6, 0.95, 0, 0.35)
	mouth(1.62, -2.75, 0.8, 0.32)
	-- Paper trail.
	rod("PaperRoll", V(1.3, 3.5, 1.5), V(2.05, 3.5, 1.5), 0.85, WHITE)
	block("Paper", V(0.55, 1.5, 0.06), V(1.75, 2.8, 1.1), WHITE)
end

builders.CactoBoxer = function()
	local green, rib, glove = H("3db35a"), H("2a8745"), H("f02d3f")
	rod("Body", V(0, 1.3, 0), V(0, 4, 0), 1.9, green)
	ball("Top", V(1.9, 1.7, 1.9), V(0, 4, 0), green)
	for i = 0, 4 do
		local a = rad(i * 72 + 36)
		rod("Rib", V(sin(a) * 0.9, 1.6, -cos(a) * 0.9), V(sin(a) * 0.9, 4.1, -cos(a) * 0.9), 0.24, rib)
	end
	rod("Headband", V(0, 4.12, 0), V(0, 4.42, 0), 2, WHITE)
	ball("Flower", V(0.95, 0.4, 0.95), V(0.2, 4.95, 0), H("ff5fc0"))
	ball("FlowerHeart", V(0.4, 0.4, 0.4), V(0.2, 5.1, 0), H("ffe14a"))
	rod("Shorts", V(0, 0.95, 0), V(0, 1.75, 0), 2.1, H("2f62ff"), Fabric)
	rod("Belt", V(0, 1.7, 0), V(0, 1.98, 0), 2.15, GOLD)
	ball("Buckle", V(0.7, 0.55, 0.25), V(0, 1.84, -1.08), H("fff0a0"), nil, Metal)
	for _, s in { -1, 1 } do
		rod("Arm", V(s * 0.8, 2.6, 0), V(s * 1.55, 2.5, -0.25), 0.65, green)
		ball("Elbow", V(0.65, 0.65, 0.65), V(s * 1.55, 2.5, -0.25), green)
		rod("Arm", V(s * 1.55, 2.5, -0.25), V(s * 1.6, 3, -0.7), 0.62, green)
		ball("Glove", V(1.25, 1.2, 1.3), V(s * 1.55, 3.45, -0.95), glove)
		ball("Thumb", V(0.45, 0.65, 0.5), V(s * 0.98, 3.4, -1.15), glove)
		rod("GloveCuff", V(s * 1.6, 2.72, -0.65), V(s * 1.58, 2.98, -0.75), 0.85, WHITE)
		rod("Leg", V(s * 0.5, 0.3, 0), V(s * 0.45, 1.1, 0), 0.6, green)
		ball("Boot", V(0.8, 0.6, 1.25), V(s * 0.55, 0.3, -0.2), glove)
		rod("Spike", V(s * 0.6, 4.55, -0.1), V(s * 0.95, 4.95, -0.15), 0.09, WHITE)
		rod("Spike", V(s * 0.35, 2.35, -0.85), V(s * 0.5, 2.4, -1.3), 0.09, WHITE)
		rod("Spike", V(s * 0.9, 3.9, 0.1), V(s * 1.35, 4.15, 0.15), 0.09, WHITE)
	end
	eyes(0.45, 3.65, -0.72, 0.85, 0, 0)
	brows(0.45, 4.02, -1.13, 0.75, 0.13, 0.17, H("12401f"))
	block("Teeth", V(0.75, 0.26, 0.15), V(0, 2.92, -0.92), WHITE)
	block("Plaster", V(0.6, 0.2, 0.08), V(-0.42, 3.12, -0.92), H("ffc79a"), R(0, 25, 25))
end

builders.SirWafflesaurus = function()
	local waffle, ridge, butter, syrup = H("f0b04a"), H("b86c1c"), H("ffef6a"), H("7a3208")
	block("Body", V(2.3, 2.3, 1.5), V(0, 2.1, 0.1), waffle)
	for i = -1, 1 do
		block("Grid", V(0.16, 2.35, 1.62), V(i * 0.75, 2.1, 0.1), ridge)
	end
	for i = -1, 1 do
		block("Grid", V(2.36, 0.16, 1.62), V(0, 2.1 + i * 0.75, 0.1), ridge)
	end
	block("Head", V(2.1, 1.25, 1.6), V(0, 4, -0.35), waffle)
	block("HeadGrid", V(2.16, 0.14, 1.66), V(0, 4.1, -0.35), ridge)
	for _, s in { -1, 1 } do
		block("HeadGrid", V(0.14, 1.28, 1.66), V(s * 0.5, 4, -0.35), ridge)
	end
	block("Snout", V(1.8, 0.75, 1.1), V(0, 3.8, -1.5), waffle)
	block("SnoutGrid", V(1.86, 0.14, 1.14), V(0, 3.95, -1.5), ridge)
	block("Jaw", V(1.6, 0.3, 1.5), V(0, 3.15, -1.2), waffle, R(-10, 0, 0))
	block("MouthInside", V(1.4, 0.3, 1.3), V(0, 3.33, -1.1), DARK)
	for _, s in { -1, 1 } do
		block("Tooth", V(0.26, 0.32, 0.2), V(s * 0.55, 3.35, -1.92), WHITE)
		ball("Nostril", V(0.2, 0.2, 0.14), V(s * 0.4, 4.0, -2.06), ridge)
		rod("Arm", V(s * 1.05, 2.6, -0.5), V(s * 1, 2.2, -1.15), 0.32, waffle)
		block("Leg", V(0.8, 1.1, 1), V(s * 0.75, 0.7, 0.1), waffle)
		block("Foot", V(0.95, 0.35, 1.5), V(s * 0.75, 0.18, -0.2), ridge)
	end
	block("Tail", V(1.5, 1.2, 1), V(0, 1.6, 1.3), waffle)
	block("Tail", V(1, 0.8, 1), V(0, 1.4, 2.2), ridge)
	block("Tail", V(0.55, 0.5, 0.9), V(0, 1.35, 3), waffle)
	-- Butter crown with syrup running down.
	block("Syrup", V(2.2, 0.15, 1.7), V(0, 4.66, -0.35), syrup)
	block("SyrupDrip", V(0.4, 0.9, 0.14), V(-0.85, 4.25, -1.16), syrup)
	block("Crown", V(1.5, 0.45, 1.3), V(0, 4.95, -0.3), butter)
	for _, s in { -1, 1 } do
		block("CrownPoint", V(0.35, 0.5, 0.35), V(s * 0.57, 5.3, -0.77), butter)
		block("CrownPoint", V(0.35, 0.5, 0.35), V(s * 0.57, 5.3, 0.17), butter)
	end
	block("CrownPoint", V(0.38, 0.7, 0.35), V(0, 5.35, -0.77), butter)
	ball("Jewel", V(0.3, 0.3, 0.2), V(0, 4.98, -0.97), RED, nil, Neon)
	eyes(0.5, 4.3, -1.2, 0.85, 0, 0.05, H("54b04a"))
end

builders.MicrowaveMoose = function()
	local steel, fur, antler, dark = H("d5dce4"), H("8a5630"), H("f0cf96"), H("2a2f3a")
	block("Microwave", V(3.6, 2.2, 1.9), V(0, 2.45, 0), steel, nil, Metal)
	block("Door", V(2.5, 1.85, 0.12), V(0.42, 2.45, -0.98), dark)
	block("Window", V(2.2, 1.5, 0.1), V(0.42, 2.5, -1.03), H("ffb52e"), nil, Neon)
	rod("DoorHandle", V(-0.75, 1.75, -1.15), V(-0.75, 3.15, -1.15), 0.18, WHITE, Metal)
	block("Display", V(0.6, 0.36, 0.1), V(-1.33, 3.2, -0.97), H("35ff7a"), nil, Neon)
	for i = 0, 2 do
		block("Button", V(0.24, 0.2, 0.12), V(-1.48, 2.7 - i * 0.36, -0.97), dark)
		block("Button", V(0.24, 0.2, 0.12), V(-1.16, 2.7 - i * 0.36, -0.97), dark)
	end
	-- Moose muzzle bursts through the door.
	ball("Muzzle", V(1.5, 1.05, 1.5), V(0.42, 2.05, -1.5), fur)
	ball("Nose", V(1.1, 0.6, 0.6), V(0.42, 2.3, -2.05), H("4a2a16"))
	for _, s in { -1, 1 } do
		ball("Nostril", V(0.2, 0.24, 0.14), V(0.42 + s * 0.24, 2.32, -2.33), BLACK)
		rod("Leg", V(s * 1.25, 0.4, 0), V(s * 1.2, 1.4, 0), 0.5, fur)
		block("Hoof", V(0.7, 0.42, 0.9), V(s * 1.25, 0.21, -0.1), H("3a2114"))
		ball("Ear", V(1, 0.45, 0.35), V(s * 1.95, 3.55, 0), fur, R(0, 0, s * 25))
		-- Palmate antlers.
		rod("Antler", V(s * 1, 3.5, 0.1), V(s * 1.7, 4.2, 0.1), 0.32, antler)
		ball("AntlerPalm", V(1.7, 0.95, 0.35), V(s * 2.05, 4.45, 0.1), antler, R(0, 0, s * 24))
		for i = 0, 2 do
			rod("Tine", V(s * (1.65 + i * 0.4), 4.6 + i * 0.12, 0.1), V(s * (1.6 + i * 0.6), 5.4 + i * 0.05, 0.1), 0.26, antler)
		end
	end
	eye(V(-0.08, 3.05, -1.2), 0.9, V(0.15, -0.1, -1))
	eye(V(0.92, 3.05, -1.2), 0.9, V(-0.15, -0.1, -1))
end

builders.DiscoShrimp = function()
	local shrimp, band, silver, shoe = H("ff8a6a"), H("ffc2a8"), H("c9d4e6"), H("2f7bff")
	-- Curled body behind the head, tail fan flicked back up.
	ball("Body", V(1.7, 1.2, 1.5), V(0, 2.9, 0.1), shrimp)
	ball("Body", V(1.65, 1.15, 1.5), V(0, 2.25, 0.35), band)
	ball("Body", V(1.5, 1.15, 1.5), V(0, 1.65, 0.75), shrimp)
	ball("Body", V(1.3, 1.1, 1.2), V(0, 1.35, 1.4), band)
	ball("Body", V(1.05, 0.95, 1), V(0, 1.5, 2), shrimp)
	for i = -1, 1 do
		ball("TailFan", V(0.55, 1.4, 0.3), V(i * 0.45, 2.3, 2.45), H("ff5a4a"), R(20, 0, i * -28))
	end
	ball("DiscoBall", V(2.3, 2.3, 2.3), V(0, 4.1, -0.2), silver, nil, Metal)
	-- Mirror tiles.
	local tints = { H("ff4fd8"), H("4fe3ff"), H("ffe94f"), H("7dff6a") }
	for i = 0, 7 do
		local yaw = i * 45 + 22
		block("Tile", V(0.4, 0.4, 0.1), surf(V(0, 4.1, -0.2), V(2.3, 2.3, 2.3), yaw, 42), tints[i % 4 + 1], R(0, -yaw, 0) * R(42, 0, 0), Neon)
	end
	for i = 0, 5 do
		local yaw = i * 45 + 67
		block("Tile", V(0.4, 0.4, 0.1), surf(V(0, 4.1, -0.2), V(2.3, 2.3, 2.3), yaw, -8), tints[(i + 2) % 4 + 1], R(0, -yaw, 0) * R(-8, 0, 0), Neon)
	end
	for _, s in { -1, 1 } do
		rod("Antenna", V(s * 0.35, 5.1, -0.4), V(s * 1.05, 5.9, -0.6), 0.12, shrimp)
		rod("Antenna", V(s * 1.05, 5.9, -0.6), V(s * 1.8, 5.75, -0.6), 0.12, shrimp)
		rod("Leg", V(s * 0.5, 1.6, 0.3), V(s * 0.65, 0.4, 0), 0.26, shrimp)
		ball("Sneaker", V(0.8, 0.65, 1.35), V(s * 0.65, 0.4, -0.2), shoe)
		block("Sole", V(0.8, 0.2, 1.35), V(s * 0.65, 0.1, -0.2), WHITE)
	end
	rod("Arm", V(0.7, 2.8, -0.2), V(1.7, 3.6, -0.4), 0.24, shrimp)
	ball("Claw", V(0.45, 0.6, 0.4), V(1.75, 3.75, -0.4), H("ff5a4a"))
	rod("Arm", V(-0.7, 2.8, -0.2), V(-1.6, 2.2, -0.4), 0.24, shrimp)
	ball("Claw", V(0.45, 0.6, 0.4), V(-1.65, 2.1, -0.4), H("ff5a4a"))
	eyes(0.48, 4.2, -1.15, 0.9, 0.2, 0.1)
	mouth(3.45, -1.12, 0.7, 0.36)
end

builders.BlenderBull = function()
	local hide, dark, steel, smoothie = H("8c3a26"), H("2b2730"), H("c4ccd6"), H("ff4f9a")
	block("Base", V(2.1, 0.9, 1.8), V(0, 1.35, 0), dark)
	for i = -1, 1 do
		rod("Button", V(i * 0.5, 1.35, -0.88), V(i * 0.5, 1.35, -1), 0.34, GOLD, Neon)
	end
	rod("Collar", V(0, 1.75, 0), V(0, 1.98, 0), 1.75, steel, Metal)
	rod("Smoothie", V(0, 1.98, 0), V(0, 2.95, 0), 1.6, smoothie)
	ball("Strawberry", V(0.5, 0.6, 0.5), V(-0.35, 3.05, -0.3), RED)
	ball("Blueberry", V(0.42, 0.42, 0.42), V(0.35, 3.05, -0.35), H("4a5cff"))
	rod("Jar", V(0, 1.96, 0), V(0, 3.5, 0), 2, H("c4f1ff"), Glass, 0.65)
	rod("Lid", V(0, 3.45, 0), V(0, 3.72, 0), 2.1, dark)
	-- Head.
	ball("Head", V(1.7, 1.55, 1.5), V(0, 4.4, -0.25), hide)
	ball("Muzzle", V(1.35, 0.8, 0.9), V(0, 4, -0.95), H("e8a98a"))
	rod("NoseRing", V(-0.22, 3.72, -1.38), V(0.22, 3.72, -1.38), 0.12, GOLD, Metal)
	for _, s in { -1, 1 } do
		rod("NoseRing", V(s * 0.22, 3.72, -1.38), V(s * 0.2, 4, -1.36), 0.12, GOLD, Metal)
		ball("Nostril", V(0.2, 0.16, 0.12), V(s * 0.28, 4.12, -1.37), DARK)
		rod("Horn", V(s * 0.6, 4.85, -0.2), V(s * 1.35, 5.1, -0.25), 0.42, H("fff0cf"))
		ball("Horn", V(0.4, 0.95, 0.4), V(s * 1.42, 5.42, -0.3), H("fff0cf"), R(0, 0, s * -8))
		ball("Ear", V(0.75, 0.4, 0.25), V(s * 1.05, 4.5, -0.15), hide, R(0, 0, s * -18))
		-- Huge arms, tiny legs.
		ball("Shoulder", V(1.1, 1.1, 1.1), V(s * 1.45, 3.05, 0), hide)
		rod("Arm", V(s * 1.6, 3, 0), V(s * 1.95, 2.1, -0.25), 0.7, hide)
		ball("Fist", V(0.95, 0.9, 0.95), V(s * 2, 1.85, -0.35), H("a8492f"))
		rod("Leg", V(s * 0.6, 0.3, 0), V(s * 0.6, 1, 0), 0.6, hide)
		block("Hoof", V(0.75, 0.38, 0.95), V(s * 0.62, 0.19, -0.1), dark)
	end
	eyes(0.4, 4.68, -0.78, 0.68, 0, -0.05)
	brows(0.4, 5.0, -1.06, 0.66, 0.12, 0.17, H("3b130b"))
end

builders.PizzaPterodactyl = function()
	local hide, crust, cheese, pep = H("ff7a3c"), H("c97a34"), H("ffd24a"), H("d02c22")
	ball("Body", V(1.5, 2.2, 1.4), V(0, 2.1, 0), hide)
	ball("Belly", V(1.1, 1.7, 0.6), V(0, 2, -0.5), H("ffd9a0"))
	rod("Neck", V(0, 2.9, -0.1), V(0, 3.7, -0.4), 0.6, hide)
	ball("Head", V(1.4, 1.2, 1.4), V(0, 4, -0.5), hide)
	ball("Beak", V(0.65, 0.42, 2.1), V(0, 3.92, -1.7), H("ffc23a"), R(-6, 0, 0))
	ball("LowerBeak", V(0.5, 0.26, 1.6), V(0, 3.55, -1.4), H("e89a20"), R(-16, 0, 0))
	tri("Crest", V(0, 4.3, -0.4), V(0, 5.5, 1.3), V(0, 3.9, 0.3), 0.35, pep)
	for _, s in { -1, 1 } do
		-- Pizza slice wings: tip at the shoulder, crust along the outer edge.
		tri("Cheese", V(s * 0.45, 2.75, 0.1), V(s * 3.1, 4.3, 0.35), V(s * 3.4, 1.75, 0.35), 0.26, cheese)
		tube("Crust", { V(s * 3.1, 4.35, 0.35), V(s * 3.5, 3.05, 0.35), V(s * 3.4, 1.7, 0.35) }, 0.55, 0.5, crust, true)
		rod("Pepperoni", V(s * 1.75, 3, 0), V(s * 1.75, 3, 0.45), 0.62, pep)
		rod("Pepperoni", V(s * 2.65, 3.5, 0), V(s * 2.65, 3.5, 0.55), 0.68, pep)
		rod("Pepperoni", V(s * 2.75, 2.45, 0), V(s * 2.75, 2.45, 0.55), 0.68, pep)
		rod("Leg", V(s * 0.4, 0.2, 0), V(s * 0.4, 1.3, 0), 0.24, H("ffc23a"))
		ball("Foot", V(0.65, 0.28, 1), V(s * 0.42, 0.14, -0.25), H("ffc23a"))
		ball("Olive", V(0.36, 0.36, 0.3), V(s * 2.15, 2.6, 0.12), H("3b5a28"))
	end
	eyes(0.45, 4.35, -0.95, 0.8, 0, 0, H("54c94a"))
end

builders.GrandpaRocket = function()
	local hull, red, hair, skin = H("e9eef6"), H("f0383f"), H("ffffff"), H("ffc9a0")
	rod("Hull", V(0, 1.1, 0), V(0, 4, 0), 2, hull)
	rod("Stripe", V(0, 1.2, 0), V(0, 1.5, 0), 2.06, red)
	ball("Nose", V(2, 2.8, 2), V(0, 4, 0), red)
	rod("NoseBand", V(0, 3.95, 0), V(0, 4.15, 0), 2.08, GOLD, Metal)
	ball("Tip", V(0.4, 0.4, 0.4), V(0, 5.45, 0), GOLD, nil, Neon)
	rod("Nozzle", V(0, 0.75, 0), V(0, 1.1, 0), 1.4, H("565d6b"), Metal)
	ball("Flame", V(1.1, 1.1, 1.1), V(0, 0.65, 0), H("ff8a1e"), nil, Neon)
	ball("FlameCore", V(0.6, 0.9, 1.2), V(0, 0.45, 0), H("fff07a"), nil, Neon)
	for _, s in { -1, 1 } do
		tri("Fin", V(s * 0.9, 2.3, 0.2), V(s * 0.9, 0.9, 0.2), V(s * 1.9, 0, 0.2), 0.3, red)
		-- Hair, moustache, glasses.
		ball("SideHair", V(0.5, 0.8, 0.8), V(s * 1.02, 3.55, -0.1), hair)
		ball("Moustache", V(1.05, 0.45, 0.45), V(s * 0.45, 2.72, -1.12), hair, R(0, 0, s * -18))
		ball("Brow", V(0.8, 0.32, 0.35), V(s * 0.48, 4, -1.08), hair, R(0, 0, s * -14))
		rod("Glasses", V(s * 0.48, 3.4, -0.98), V(s * 0.48, 3.4, -1.12), 0.98, GOLD, Metal)
	end
	tri("Fin", V(0, 2.3, 0.9), V(0, 0.9, 0.9), V(0, 0, 1.9), 0.3, red)
	ball("Beard", V(1.8, 1.4, 0.8), V(0, 2.15, -0.95), hair)
	ball("Beard", V(1.1, 1.3, 0.6), V(0, 1.45, -1.1), hair)
	ball("NoseSkin", V(0.5, 0.45, 0.5), V(0, 3, -1.25), skin)
	eyes(0.48, 3.4, -0.85, 0.82, 0, -0.05, H("3f8fe0"))
	rod("Arm", V(0.95, 2.5, 0), V(1.7, 2.1, -0.6), 0.3, hull)
	ball("Hand", V(0.5, 0.5, 0.5), V(1.75, 2.1, -0.65), skin)
	tube("Cane", { V(1.75, 0.1, -0.7), V(1.75, 2.5, -0.7), V(1.55, 2.8, -0.7), V(1.25, 2.6, -0.7) }, 0.22, 0.22, H("7a4218"))
	rod("Arm", V(-0.95, 2.5, 0), V(-1.6, 3.1, -0.4), 0.3, hull)
	ball("Hand", V(0.5, 0.5, 0.5), V(-1.65, 3.2, -0.4), skin)
end

builders.OctoDJ = function()
	local skin, sucker, dark, cyan, hot = H("8f4bea"), H("ffa0dc"), H("1f1c2e"), H("2ff0ff"), H("ff3fae")
	ball("Head", V(2.9, 2.9, 2.6), V(0, 3.7, 0.4), skin)
	ball("Skirt", V(2.5, 1.4, 2.2), V(0, 2.2, 0.5), skin)
	-- Headphones.
	rod("Band", V(-1.1, 5, 0.4), V(1.1, 5, 0.4), 0.34, dark)
	for _, s in { -1, 1 } do
		rod("Band", V(s * 1.1, 5, 0.4), V(s * 1.55, 4.1, 0.4), 0.34, dark)
		rod("EarCup", V(s * 1.3, 3.7, 0.4), V(s * 1.75, 3.7, 0.4), 1.25, dark)
		rod("EarGlow", V(s * 1.7, 3.7, 0.4), V(s * 1.82, 3.7, 0.4), 0.85, cyan, Neon)
		-- Turntables.
		rod("Vinyl", V(s * 1.15, 1.85, -1.5), V(s * 1.15, 1.97, -1.5), 1.35, hot, Neon)
		-- Two tentacles scratch the records, one pair raves, two pairs stand.
		tube("Tentacle", { V(s * 0.9, 2.2, 0), V(s * 1.7, 2.5, -0.6), V(s * 1.35, 2.1, -1.35) }, 0.5, 0.36, skin)
		tube("Tentacle", { V(s * 1, 2.1, 0.6), V(s * 2.2, 2.1, 0.5), V(s * 2.5, 3.2, 0.3) }, 0.5, 0.34, skin)
		rod("Tentacle", V(s * 0.7, 1.8, 1), V(s * 1.6, 0.25, 1.5), 0.5, skin)
		ball("TentacleTip", V(0.8, 0.5, 0.8), V(s * 1.7, 0.25, 1.6), sucker)
		rod("Tentacle", V(s * 0.4, 1.8, 0), V(s * 0.75, 0.25, 0.1), 0.5, skin)
	end
	block("Deck", V(3.9, 0.55, 1.6), V(0, 1.6, -1.5), dark)
	block("DeckFront", V(3.6, 1.2, 0.3), V(0, 0.75, -1.5), H("38335a"))
	for i = 0, 2 do
		local h = 0.4 + (i * 2 % 3) * 0.2
		block("Equaliser", V(0.7, h, 0.1), V(-1 + i, 0.3 + h / 2, -1.68), if i % 2 == 0 then cyan else hot, nil, Neon)
	end
	eyes(0.62, 3.9, -0.75, 1.1, 0.15, -0.1)
	ball("Mouth", V(1, 0.5, 0.3), V(0, 2.98, -0.72), DARK)
end

builders.GalaxyHamster = function()
	local fur, nebula, belly, cream = H("3b2a9c"), H("8a3fe0"), H("b9a4ff"), H("ffd9f2")
	local c, size = V(0, 3.6, 0), V(5.4, 6.4, 4.9)
	ball("Body", size, c, fur)
	ball("Belly", V(3.7, 3.4, 1.6), V(0, 2.5, -1.75), belly)
	ball("Nebula", V(3, 1.7, 2.6), V(-1.1, 5.5, 0.5), nebula, R(0, 0, 32))
	ball("Nebula", V(2.2, 2.6, 2.6), V(1.75, 3.4, 0.9), H("2a62d8"))
	for _, s in { -1, 1 } do
		ball("Ear", V(1.4, 1.4, 0.7), V(s * 1.65, 6.6, 0.1), fur)
		ball("InnerEar", V(0.9, 0.9, 0.5), V(s * 1.65, 6.6, -0.2), H("ff7fd0"))
		ball("CheekPouch", V(1.6, 1.3, 1.2), V(s * 1.15, 4, -1.95), cream)
		ball("Paw", V(0.8, 1.1, 0.8), V(s * 1.3, 2.75, -2.35), nebula, R(-30, 0, s * -30))
		ball("Foot", V(1.4, 0.75, 1.9), V(s * 1.35, 0.4, -1.5), H("ff7fd0"))
		block("Tooth", V(0.34, 0.6, 0.2), V(s * 0.18, 3.42, -2.5), WHITE)
	end
	ball("Nose", V(0.6, 0.42, 0.4), V(0, 4.42, -2.55), H("ff5fae"))
	-- Stars twinkling in the fur.
	local spots = { V(-52, 38, 0.3), V(58, 30, 0.36), V(18, 62, 0.28), V(75, -12, 0.3), V(-75, -5, 0.36), V(150, 30, 0.4), V(200, 5, 0.34) }
	for i = 1, 7 do
		local s = spots[i]
		ball("Star", V(s.Z, s.Z, s.Z), surf(c, size, s.X, s.Y), if i % 2 == 0 then H("fff6a0") else H("8ff6ff"), nil, Neon)
	end
	-- Tilted planet ring with a small moon riding on it.
	for i = 0, 11 do
		local a, b = rad(i * 30), rad(i * 30 + 31)
		local tone = if i % 2 == 0 then H("ffc84f") else H("ff8fd6")
		rod("Ring", V(cos(a) * 3.9, 2.55 + cos(a) * 1.05, sin(a) * 3.7), V(cos(b) * 3.9, 2.55 + cos(b) * 1.05, sin(b) * 3.7), 0.34, tone, Neon)
	end
	ball("Moon", V(1, 1, 1), V(3.45, 3.9, -1.8), H("5ff0e0"))
	eyes(0.95, 5.1, -1.95, 1.35, 0, 0.05, H("d05bff"))
end

builders.TheFinalSkibble = function()
	local jelly, deep, glow = H("35e0c0"), H("1aa7b8"), H("c8ff5a")
	local c, size = V(0, 3.1, 0), V(5.2, 5.8, 4.4)
	ball("Puddle", V(6.4, 1.2, 5.6), V(0, 0.5, 0), deep)
	ball("Jelly", size, c, jelly, nil, Smooth, 0.25)
	ball("Core", V(3.4, 3.8, 2.6), V(0, 2.9, 0.4), H("8a3fff"), nil, Neon)
	for _, s in { -1, 1 } do
		rod("Tentacle", V(s * 2.2, 2.3, -0.3), V(s * 3.3, 2.5, -0.7), 0.85, jelly)
		ball("Elbow", V(0.85, 0.85, 0.85), V(s * 3.3, 2.5, -0.7), jelly)
		rod("Tentacle", V(s * 3.3, 2.5, -0.7), V(s * 3.6, 3.8, -0.9), 0.6, jelly)
		ball("Sucker", V(0.7, 0.7, 0.7), V(s * 3.6, 4, -0.95), glow, nil, Neon)
	end
	-- One huge eye and a crowd of small ones.
	eye(V(0, 4.15, -1.75), 1.9, V(0, -0.05, -1), H("ff3f6e"))
	eye(V(-1.45, 4.5, -1.3), 0.95, V(-0.35, 0.3, -1))
	eye(V(1.45, 4.5, -1.3), 0.95, V(0.35, 0.3, -1))
	eye(V(-1.65, 3.4, -1.65), 0.75, V(-0.5, 0, -1))
	eye(V(1.65, 3.4, -1.65), 0.75, V(0.5, 0, -1))
	eye(V(2.15, 4.4, 0.1), 0.7, V(1, 0.2, -0.3))
	eye(V(-2.15, 4.4, 0.1), 0.7, V(-1, 0.2, -0.3))
	-- Boss grin.
	ball("Mouth", V(2.9, 1.3, 0.7), V(0, 2.2, -1.95), DARK)
	for i = 0, 3 do
		ball("Fang", V(0.4, 0.75, 0.3), V(i * 0.6 - 0.9, 2.52, -2.25), WHITE)
	end
	-- Crown.
	rod("Crown", V(0, 5.75, 0), V(0, 6.35, 0), 2.7, GOLD, Metal)
	for i = 0, 4 do
		local a = rad(i * 72)
		local x, z = sin(a) * 1.15, -cos(a) * 1.15
		ball("CrownPoint", V(0.5, 1.5, 0.5), V(x, 6.6, z), GOLD, nil, Metal)
		ball("Jewel", V(0.4, 0.4, 0.4), V(x * 1.05, 7.35, z * 1.05), if i % 2 == 0 then H("ff3f6e") else H("4fd8ff"), nil, Neon)
	end
end
--@END

--------------------------------------------------------------------------------------------------
-- Mutations. Eyes keep their colours so every variant stays readable.
--------------------------------------------------------------------------------------------------
local KEEP = { "eye", "pupil", "iris", "shine", "glint" }

local function isEye(name: string): boolean
	local lower = name:lower()
	if lower:find("eyebrow") or lower:find("eyelid") then
		return false
	end
	for _, word in KEEP do
		if lower:find(word, 1, true) then
			return true
		end
	end
	return false
end

local function luminance(c: Color3): number
	return c.R * 0.3 + c.G * 0.59 + c.B * 0.11
end

local function mutationColor(mutation: string, fallback: Color3): Color3
	local data = (Config.Mutations :: any)[mutation]
	return (data and data.color) or fallback
end

local function emitter(root: BasePart, props: { [string]: any })
	local e = Instance.new("ParticleEmitter") -- default texture is the engine's own sparkle
	e.Name = "MutationParticles"
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = root
end

local function light(root: BasePart, color: Color3)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Brightness = 1.2
	l.Range = 9
	l.Parent = root
end

local function stripTextures(part: BasePart)
	for _, child in part:GetChildren() do
		if child:IsA("SurfaceAppearance") or child:IsA("Decal") then -- Texture is a Decal
			child:Destroy()
		elseif child:IsA("SpecialMesh") then
			child.TextureId = ""
		end
	end
	if part:IsA("MeshPart") then
		part.TextureID = ""
	end
end

local function applyMutation(mutation: string, model: Model, root: BasePart, parts: { BasePart })
	local tint = mutationColor(mutation, WHITE)
	local body: { BasePart } = {}
	for _, part in parts do
		if not isEye(part.Name) then
			stripTextures(part)
			table.insert(body, part)
		end
	end

	if mutation == "Golden" then
		local shadow = H("a8620c")
		local bright = H("fff0a0")
		for _, part in body do
			local l = luminance(part.Color)
			part.Color = if l < 0.5 then shadow:Lerp(tint, l * 2) else tint:Lerp(bright, (l - 0.5) * 1.4)
			part.Material = Enum.Material.Metal
			part.Reflectance = 0.2
			part.Transparency = math.min(part.Transparency, 0.3)
		end
		emitter(root, {
			Color = ColorSequence.new(tint),
			LightEmission = 1,
			Rate = 5,
			Speed = NumberRange.new(0.3, 0.8),
			Lifetime = NumberRange.new(0.6, 1.2),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.5, 0.5),
				NumberSequenceKeypoint.new(1, 0),
			}),
		})
	elseif mutation == "Toxic" then
		local sludge = H("0d4a16")
		for _, part in body do
			local l = luminance(part.Color)
			part.Color = sludge:Lerp(tint, math.clamp(l * 1.25, 0, 1))
			-- Only the brighter half glows; all-neon would erase the shape.
			part.Material = if l > 0.55 then Enum.Material.Neon else Enum.Material.SmoothPlastic
		end
		light(root, tint)
		emitter(root, {
			Texture = "rbxasset://textures/particles/smoke_main.dds",
			Color = ColorSequence.new(tint),
			LightEmission = 0.6,
			Rate = 8,
			Speed = NumberRange.new(0.8, 1.6),
			Lifetime = NumberRange.new(1, 1.8),
			RotSpeed = NumberRange.new(-60, 60),
			SpreadAngle = Vector2.new(25, 25),
			Size = NumberSequence.new(0.5, 1.5),
			Transparency = NumberSequence.new(0.6, 1),
		})
	elseif mutation == "Glitched" then
		local cyan = H("22f0ff")
		local void = H("1c1030")
		local bySize = table.clone(body)
		table.sort(bySize, function(a, b)
			return a.Size.X * a.Size.Y * a.Size.Z > b.Size.X * b.Size.Y * b.Size.Z
		end)
		for i, part in body do
			local l = luminance(part.Color)
			local base = if i % 2 == 0 then cyan else tint
			part.Color = if l < 0.25 then void else base:Lerp(WHITE, math.max(0, l - 0.7))
			part.Material = if i % 3 == 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic
		end
		-- Colour-split ghosts of the biggest parts read as a frozen glitch frame.
		for i = 1, math.min(3, #bySize) do
			for _, side in { -1, 1 } do
				local ghost = bySize[i]:Clone()
				ghost.Name = "Ghost"
				ghost.Color = if side < 0 then tint else cyan
				ghost.Material = Enum.Material.Neon
				ghost.Transparency = 0.7
				ghost.CastShadow = false
				ghost.CFrame = CFrame.new(side * root.Size.Y * 0.045, side * root.Size.Y * 0.012, 0) * ghost.CFrame
				ghost.Parent = model
				table.insert(parts, ghost)
			end
		end
		light(root, tint)
		-- Very short-lived sparks give the flicker, with no script running.
		for _, color in { tint, cyan } do
			emitter(root, {
				Color = ColorSequence.new(color),
				LightEmission = 1,
				Rate = 14,
				Speed = NumberRange.new(0),
				Lifetime = NumberRange.new(0.06, 0.2),
				LockedToPart = true,
				Size = NumberSequence.new(0.9, 0.7),
				Squash = NumberSequence.new(-1.5), -- wide, flat streaks
			})
		end
	end
end

--------------------------------------------------------------------------------------------------
-- Assembly
--------------------------------------------------------------------------------------------------
-- Half extents of a block or round part along the model axes, exact for round shapes.
local function halfExtents(cf: CFrame, size: Vector3, shape: string): Vector3
	local x, y, z = cf.XVector * size.X / 2, cf.YVector * size.Y / 2, cf.ZVector * size.Z / 2
	if shape == "Ball" then
		return V(
			math.sqrt(x.X ^ 2 + y.X ^ 2 + z.X ^ 2),
			math.sqrt(x.Y ^ 2 + y.Y ^ 2 + z.Y ^ 2),
			math.sqrt(x.Z ^ 2 + y.Z ^ 2 + z.Z ^ 2)
		)
	elseif shape == "Cylinder" then
		return V(
			math.abs(x.X) + math.sqrt(y.X ^ 2 + z.X ^ 2),
			math.abs(x.Y) + math.sqrt(y.Y ^ 2 + z.Y ^ 2),
			math.abs(x.Z) + math.sqrt(y.Z ^ 2 + z.Z ^ 2)
		)
	end
	return V(
		math.abs(x.X) + math.abs(y.X) + math.abs(z.X),
		math.abs(x.Y) + math.abs(y.Y) + math.abs(z.Y),
		math.abs(x.Z) + math.abs(y.Z) + math.abs(z.Z)
	)
end

type Placed = { cf: CFrame, size: Vector3, shape: string }

-- Returns the scale and the bottom-centre point that maps to the origin, plus the final height.
local function fit(id: string, items: { Placed }): (number, Vector3, number)
	local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, item in items do
		if item.shape == "Wedge" then
			-- Only the six real corners count, or slanted fins would lift the feet off the floor.
			for _, x in { -0.5, 0.5 } do
				for _, corner in { V(x, -0.5, -0.5), V(x, -0.5, 0.5), V(x, 0.5, 0.5) } do
					local p = item.cf * (corner * item.size)
					lo = lo:Min(p)
					hi = hi:Max(p)
				end
			end
		else
			local e = halfExtents(item.cf, item.size, item.shape)
			lo = lo:Min(item.cf.Position - e)
			hi = hi:Max(item.cf.Position + e)
		end
	end
	local info = Characters.ById[id]
	local cosmic = info ~= nil and info.rarity == "Cosmic"
	local size = hi - lo
	local scale = math.min(
		(if cosmic then COSMIC_HEIGHT else HEIGHT) / math.max(size.Y, 0.001),
		(if cosmic then COSMIC_MAX_WIDTH else MAX_WIDTH) / math.max(size.X, size.Z, 0.001)
	)
	return scale, V((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2), size.Y * scale
end

local function newRoot(height: number): Part
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = V(3, height, 3)
	root.CFrame = CFrame.new(0, height / 2, 0)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = false
	root.CastShadow = false
	return root
end

local function buildFromParts(id: string): ({ BasePart }, number)
	local builder = builders[id]
	out = {}
	if builder then
		builder()
	else
		warn(`[CharacterBuilder] unknown character "{id}"`)
		ball("Body", V(4, 5, 4), V(0, 2.5, 0), H("ff00ff"))
		eyes(0.8, 3.3, -1.6, 1.3, 0, 0)
	end
	local specs = out
	out = {}

	local scale, origin, height = fit(id, specs :: any)
	local parts: { BasePart } = {}
	for _, spec in specs do
		local part: BasePart
		if spec.shape == "Wedge" then
			part = Instance.new("WedgePart")
		else
			local p = Instance.new("Part")
			local s = spec.size
			if spec.shape == "Cylinder" then
				p.Shape = Enum.PartType.Cylinder
			elseif spec.shape == "Ball" then
				if s.X == s.Y and s.Y == s.Z then
					p.Shape = Enum.PartType.Ball
				else
					-- Ball parts cannot be squashed, a sphere mesh fills its part's box.
					local mesh = Instance.new("SpecialMesh")
					mesh.MeshType = Enum.MeshType.Sphere
					mesh.Parent = p
				end
			end
			p.TopSurface = Enum.SurfaceType.Smooth
			p.BottomSurface = Enum.SurfaceType.Smooth
			part = p
		end
		part.Name = spec.name
		part.Size = (spec.size * scale):Max(Vector3.one * 0.05)
		part.CFrame = spec.cf.Rotation + (spec.cf.Position - origin) * scale
		part.Color = spec.color
		part.Material = spec.material
		part.Transparency = spec.transparency
		part.CastShadow = part.Size.Magnitude > 1.5
		table.insert(parts, part)
	end
	return parts, height
end

local function findImported(id: string): Instance?
	local folder = ReplicatedStorage:FindFirstChild("BrainrotModels")
	return folder and folder:FindFirstChild(id)
end

-- Optional colours exported next to the Blender models: { [id] = { [partName] = {color, material} } }
local function importedColors(id: string): { [string]: any }
	local module = script.Parent:FindFirstChild("ModelColors")
	if not module or not module:IsA("ModuleScript") then
		return {}
	end
	local ok, data = pcall(require, module :: any)
	if ok and type(data) == "table" and type((data :: any)[id]) == "table" then
		return (data :: any)[id]
	end
	return {}
end

-- Every visible part keeps its orientation as it sits in the container; the whole is rescaled and
-- re-seated. If an import faces the wrong way, set a number attribute "YawOffset" (degrees) on it.
local function buildFromImport(id: string, source: Instance): ({ BasePart }, number)
	local found: { BasePart } = {}
	if source:IsA("BasePart") then
		table.insert(found, source)
	end
	for _, d in source:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 then
			table.insert(found, d)
		end
	end

	local yaw = source:GetAttribute("YawOffset")
	local turn = R(0, if type(yaw) == "number" then yaw else 0, 0)
	local items: { Placed } = {}
	for _, original in found do
		table.insert(items, { cf = turn * original.CFrame, size = original.Size, shape = "Block" })
	end
	if #items == 0 then
		return {}, 0
	end

	local scale, origin, height = fit(id, items)
	local colors = importedColors(id)
	local parts: { BasePart } = {}
	for i, original in found do
		local part = original:Clone()
		for _, child in part:GetChildren() do
			if child:IsA("SpecialMesh") then
				if child.MeshType == Enum.MeshType.FileMesh then
					child.Scale *= scale
				end
				child.Offset *= scale
			elseif not (child:IsA("SurfaceAppearance") or child:IsA("Decal")) then
				child:Destroy() -- nested parts are handled on their own; drop joints and scripts
			end
		end
		part.Size = original.Size * scale
		part.CFrame = items[i].cf.Rotation + (items[i].cf.Position - origin) * scale

		-- Blender and the importer may append ".001" or "_1" to names.
		local style = colors[part.Name] or colors[(part.Name:gsub("[%._]%d+$", ""))]
		if style then
			part.Color = style.color or part.Color
			part.Material = style.material or part.Material
			part.Transparency = style.transparency or part.Transparency
		end
		table.insert(parts, part)
	end
	return parts, height
end

type Template = { model: Model, source: Instance? }
local templates: { [string]: Template } = {}

local function makeTemplate(id: string, mutation: string, source: Instance?): Model
	local parts: { BasePart } = {}
	local height = 0
	if source then
		parts, height = buildFromImport(id, source)
	end
	if #parts == 0 then
		parts, height = buildFromParts(id)
	end

	local model = Instance.new("Model")
	model.Name = id
	local root = newRoot(height)
	root.Parent = model
	model.PrimaryPart = root
	for _, part in parts do
		part.Parent = model
	end
	if mutation ~= "Normal" then
		applyMutation(mutation, model, root, parts)
	end
	for _, part in parts do
		part.Anchored = false
		part.Massless = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = part
		weld.Parent = part
	end
	model:SetAttribute("CharacterId", id)
	model:SetAttribute("Mutation", mutation)
	return model
end

function CharacterBuilder.build(id: string, mutation: string?): Model
	local kind = mutation or "Normal"
	if (Config.Mutations :: any)[kind] == nil then
		kind = "Normal"
	end
	local source = findImported(id)
	local key = id .. "|" .. kind
	local template = templates[key]
	-- Rebuild if an imported model showed up (or went away) since this was cached.
	if not template or template.source ~= source then
		template = { model = makeTemplate(id, kind, source), source = source }
		templates[key] = template
	end
	return template.model:Clone()
end

return CharacterBuilder
