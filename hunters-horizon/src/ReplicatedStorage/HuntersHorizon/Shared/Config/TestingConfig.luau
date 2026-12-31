--!strict
-- TestingConfig: settings for the Studio-only movement course.
-- Set Enabled to false to play without the course.

export type PartStyle = { Color: Color3, Material: Enum.Material }

local function style(hex: string, material: Enum.Material): PartStyle
	return { Color = Color3.fromHex(hex), Material = material }
end

-- Correct size of every template in studs (X = width, Y = height, Z = depth).
local templateSizes: { [string]: Vector3 } = {
	HH_TestPlatform = Vector3.new(20, 2, 20),
	HH_TestWall = Vector3.new(2, 20, 40),
	HH_TestTree = Vector3.new(22, 35, 22),
	HH_TestBranch = Vector3.new(12, 2, 5),
	HH_TestTarget = Vector3.new(4, 6, 3),
	HH_TestArch = Vector3.new(16, 16, 3),
	HH_TestRock = Vector3.new(8, 7, 8),
}
table.freeze(templateSizes)

-- Colors and materials of the Blender meshes, found by mesh name. The
-- Studio importer does not always keep the colors of simple materials.
local partStyles: { [string]: PartStyle } = {
	HH_TestPlatform_Stone = style("#6F7683", Enum.Material.Slate),
	HH_TestPlatform_Edge = style("#8D94A1", Enum.Material.Slate),
	HH_TestWall_Rock = style("#5E6675", Enum.Material.Rock),
	HH_TestWall_Trim = style("#C39A4C", Enum.Material.Metal),
	HH_TestTree_Trunk = style("#6B4A32", Enum.Material.Wood),
	HH_TestTree_Foliage = style("#3F7A4C", Enum.Material.Grass),
	HH_TestTree_FoliageLight = style("#5C9A57", Enum.Material.Grass),
	HH_TestBranch_Wood = style("#7A5639", Enum.Material.Wood),
	HH_TestBranch_Top = style("#94A05C", Enum.Material.Grass),
	HH_TestTarget_Wood = style("#8A6240", Enum.Material.Wood),
	HH_TestTarget_White = style("#E9E3D3", Enum.Material.SmoothPlastic),
	HH_TestTarget_Red = style("#C2433F", Enum.Material.SmoothPlastic),
	HH_TestTarget_Gold = style("#E5B85A", Enum.Material.Metal),
	HH_TestArch_Wood = style("#6E4B31", Enum.Material.Wood),
	HH_TestArch_Gold = style("#E5B85A", Enum.Material.Metal),
	HH_TestRock_Dark = style("#646A72", Enum.Material.Slate),
	HH_TestRock_Mid = style("#7A8088", Enum.Material.Slate),
	HH_TestRock_Light = style("#929890", Enum.Material.Slate),
}
table.freeze(partStyles)

local TestingConfig = {
	Enabled = true,

	-- Center of the spawn platform. The course extends in the -Z direction and
	-- floats high above the default baseplate, away from permanent content.
	Origin = Vector3.new(0, 60, 900),

	-- Names of the seven Blender models, exactly as they must appear in
	-- ServerStorage > HuntersHorizon > BlenderAssets > Testing.
	Templates = table.freeze({
		Platform = "HH_TestPlatform",
		Wall = "HH_TestWall",
		Tree = "HH_TestTree",
		Branch = "HH_TestBranch",
		Target = "HH_TestTarget",
		Arch = "HH_TestArch",
		Rock = "HH_TestRock",
	}),

	TemplateSizes = templateSizes,

	-- Imported models within this fraction of the correct size are accepted.
	SizeTolerance = 0.06,

	Course = table.freeze({
		SprintLaneLength = 100,
		DistanceMarkerSpacing = 20,
		DoubleJumpHeight = 10,
		DashGap = 14,
		WallRunLength = 35,
		TreeHopSpacing = 20,
		TreeHopRise = 3.5,
		NearTargetDistances = table.freeze({ 20, 32, 45 }),
		FarTargetDistance = 120,
		-- Players who fall this far below the course are brought back.
		RecoveryDepth = 35,
		-- Seconds until a destroyed or defeated test target returns.
		TargetRespawnTime = 6,
	}),

	-- Trunk half-width of the Blender tree at branch height, in studs.
	TreeTrunkRadius = 1.6,
	-- Height of a branch's walking surface above the ground of its tree.
	TreeBranchHeight = 11,

	PartStyles = partStyles,
}

return table.freeze(TestingConfig)
