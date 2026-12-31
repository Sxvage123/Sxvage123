--!strict
-- MovementTestSetup: builds the movement test course in Roblox Studio.
-- Everything visible is a copy of the seven imported Blender models. The
-- script only adds invisible helpers: colliders, triggers, markers, a spawn.
--
-- Course coordinates used below: right (+X), up (+Y) and forward (-Z), in
-- studs, starting at the top center of the spawn platform.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local AttributeNames = require(Shared.Constants.AttributeNames)
local HUDConfig = require(Shared.Config.HUDConfig)
local ResourceConfig = require(Shared.Config.ResourceConfig)
local TagNames = require(Shared.Constants.TagNames)
local TargetUtils = require(Shared.Utilities.TargetUtils)
local TestingConfig = require(Shared.Config.TestingConfig)

local services = script.Parent.Parent.Services
local MovementService = require(services.MovementService)
local ResourceService = require(services.ResourceService)

type Template = {
	Model: Model,
	-- World-aligned center of the template and its pivot relative to it.
	PivotOffset: CFrame,
	Size: Vector3,
}

type PlayerHandler = (player: Player) -> ()

type TargetSetup = {
	Name: string,
	Position: Vector3,
	IsNear: boolean,
	Model: Model?,
}

local GENERATED_NAME = "GeneratedCourse"
local TEMPLATE_PATH = "ServerStorage > HuntersHorizon > BlenderAssets > Testing"
local PAD_COOLDOWN = 1.5
local RECOVERY_INTERVAL = 0.25
local TRIPWIRE_INTERVAL = 0.05
local STUD = Vector3.one

local names = TestingConfig.Templates
local course = TestingConfig.Course
local startTop = TestingConfig.Origin + Vector3.yAxis

local templates: { [string]: Template } = {}
local checkpoints: { CFrame } = {}
local lastCheckpoint: { [Player]: CFrame } = {}
local targets: { TargetSetup } = {}

------------------------------------------------------------------------------
-- Templates
------------------------------------------------------------------------------

local function getMeshParts(model: Instance): { MeshPart }
	local meshParts: { MeshPart } = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("MeshPart") then
			table.insert(meshParts, descendant)
		end
	end
	return meshParts
end

-- Center and size of a model, measured along the world axes. The result does
-- not depend on how the importer rotated the individual meshes.
local function measure(model: Model): (Vector3, Vector3)
	local low = Vector3.one * math.huge
	local high = -low
	for _, part in getMeshParts(model) do
		local half = part.Size / 2
		local frame = part.CFrame
		local x = frame.XVector:Abs() * half.X
		local y = frame.YVector:Abs() * half.Y
		local z = frame.ZVector:Abs() * half.Z
		local extent = x + y + z
		low = low:Min(part.Position - extent)
		high = high:Max(part.Position + extent)
	end
	return (low + high) / 2, high - low
end

local function applyStyle(part: MeshPart)
	local styles = TestingConfig.PartStyles
	local hasOwnLook = part.TextureID ~= "" or part:FindFirstChildOfClass("SurfaceAppearance") ~= nil
	-- Studio may add an ending such as ".001" to a mesh name.
	local style: TestingConfig.PartStyle? = styles[part.Name]
		or styles[string.match(part.Name, "^[%w_]+") or part.Name]
	if style ~= nil and not hasOwnLook then
		part.Color = style.Color
		part.Material = style.Material
	end
end

-- Uniformly corrects a wrong import scale, for example centimeters.
local function correctScale(name: string, model: Model)
	local wanted: Vector3? = TestingConfig.TemplateSizes[name]
	local _, size = measure(model)
	if wanted == nil or size.X <= 0 or size.Y <= 0 or size.Z <= 0 then
		return
	end
	local ratio = size / wanted
	local average = (ratio.X + ratio.Y + ratio.Z) / 3
	local deviation = (ratio / average - Vector3.one):Abs()
	local isDistorted = math.max(deviation.X, deviation.Y, deviation.Z) > TestingConfig.SizeTolerance
	if isDistorted then
		warn(
			string.format(
				"[HuntersHorizon] %s measures %.1f x %.1f x %.1f studs, but should be %.1f x %.1f x %.1f. Import it again.",
				name, size.X, size.Y, size.Z, wanted.X, wanted.Y, wanted.Z
			)
		)
	elseif math.abs(average - 1) > TestingConfig.SizeTolerance then
		model:ScaleTo(model:GetScale() / average)
		warn(
			string.format(
				"[HuntersHorizon] %s was imported %.3f times too large. The test course corrects this automatically.",
				name, average
			)
		)
	end
end

local function loadTemplate(folder: Instance?, name: string): string?
	local source = if folder ~= nil then folder:FindFirstChild(name) else nil
	if source == nil then
		return name .. " (not found)"
	elseif not source:IsA("Model") then
		return name .. " (is a " .. source.ClassName .. ", run the normalization command)"
	elseif #getMeshParts(source) == 0 then
		return name .. " (contains no MeshPart)"
	end

	local model = source:Clone()
	for _, part in getMeshParts(model) do
		part.Anchored = true
		applyStyle(part)
	end
	correctScale(name, model)
	local center, size = measure(model)
	templates[name] = {
		Model = model,
		PivotOffset = CFrame.new(center):ToObjectSpace(model:GetPivot()),
		Size = size,
	}
	return nil
end

-- Returns false when the course cannot be built at all.
local function loadTemplates(): boolean
	local root = ServerStorage:FindFirstChild("HuntersHorizon")
	local assets = if root ~= nil then root:FindFirstChild("BlenderAssets") else nil
	local folder = if assets ~= nil then assets:FindFirstChild("Testing") else nil
	local problems: { string } = {}
	local allNames: { string } =
		{ names.Platform, names.Wall, names.Tree, names.Branch, names.Target, names.Arch, names.Rock }
	for _, name in allNames do
		local problem = loadTemplate(folder, name)
		if problem ~= nil then
			table.insert(problems, problem)
		end
	end
	if #problems == 0 then
		return true
	end
	table.sort(problems)
	warn(
		"[HuntersHorizon] Missing Blender models:\n    "
			.. table.concat(problems, "\n    ")
			.. "\nImport them with the 3D Importer and move them to "
			.. TEMPLATE_PATH
			.. ". Movement, camera and interface keep working without them."
	)
	return templates[names.Platform] ~= nil
end

------------------------------------------------------------------------------
-- Building blocks
------------------------------------------------------------------------------

local function createFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing ~= nil then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local testingRoot: Instance = Workspace:FindFirstChild("Testing") or Workspace
local courseFolder: Folder
local targetFolder: Folder

-- Converts course coordinates into a world position.
local function at(right: number, up: number, forward: number): Vector3
	return startTop + Vector3.new(right, up, -forward)
end

-- Copies a Blender model so that its bounding box is centered on `frame`.
local function placeModel(name: string, frame: CFrame, scale: number, parent: Instance): Model?
	local template = templates[name]
	if template == nil then
		return nil
	end
	local model = template.Model:Clone()
	model:ScaleTo(model:GetScale() * scale)
	model:PivotTo(frame * CFrame.new(template.PivotOffset.Position * scale) * template.PivotOffset.Rotation)
	-- All meshes of one model arrive on the client together.
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model.Parent = parent
	return model
end

local function createInvisiblePart(name: string, frame: CFrame, size: Vector3, canCollide: boolean): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = canCollide
	part.CanQuery = canCollide
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = frame
	part.Material = Enum.Material.Slate
	part.Size = size
	part.Transparency = 1
	part.Parent = courseFolder
	return part
end

-- A platform. `top` is the center of its walking surface.
local function placePlatform(top: Vector3, scale: number, isCheckpoint: boolean)
	local size = TestingConfig.TemplateSizes.HH_TestPlatform * scale
	local frame = CFrame.new(top - Vector3.yAxis * (size.Y / 2))
	placeModel(names.Platform, frame, scale, courseFolder)
	createInvisiblePart("PlatformCollider", frame, size, true)
	if isCheckpoint then
		table.insert(checkpoints, CFrame.new(top))
	end
end

-- A wall. Without rotation its large faces look along the X axis.
local function placeWall(center: Vector3, rotationDegrees: number, scale: number, isRunnable: boolean)
	local frame = CFrame.new(center) * CFrame.Angles(0, math.rad(rotationDegrees), 0)
	local model = placeModel(names.Wall, frame, scale, courseFolder)
	if model == nil then
		return
	end
	local size = TestingConfig.TemplateSizes.HH_TestWall * scale
	local collider = createInvisiblePart("WallCollider", frame, size, true)
	if isRunnable then
		CollectionService:AddTag(collider, TagNames.WallRunnable)
		for _, part in getMeshParts(model) do
			CollectionService:AddTag(part, TagNames.WallRunnable)
		end
	end
end

local function createLabel(position: Vector3, title: string, subtitle: string)
	local anchor = createInvisiblePart("Marker", CFrame.new(position), STUD, false)
	local gui = Instance.new("BillboardGui")
	gui.Name = "MarkerGui"
	gui.Adornee = anchor
	gui.LightInfluence = 0
	gui.MaxDistance = 130
	gui.Size = UDim2.fromScale(9, 2.6)

	local function addText(text: string, height: number, offset: number, color: Color3)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Font = HUDConfig.Fonts.Bold
		label.Position = UDim2.fromScale(0, offset)
		label.Size = UDim2.fromScale(1, height)
		label.Text = text
		label.TextColor3 = color
		label.TextScaled = true
		label.TextStrokeColor3 = HUDConfig.Colors.Background
		label.TextStrokeTransparency = 0.3
		label.Parent = gui
	end
	addText(title, 0.55, 0, HUDConfig.Colors.GoldAccent)
	if subtitle ~= "" then
		addText(subtitle, 0.38, 0.58, HUDConfig.Colors.PrimaryText)
	end
	gui.Parent = anchor
end

-- Invisible trigger. The handler runs at most once per cooldown and player.
local function createTrigger(position: Vector3, size: Vector3, handler: PlayerHandler)
	local trigger = createInvisiblePart("Trigger", CFrame.new(position), size, false)
	trigger.CanTouch = true
	local readyAt: { [Player]: number } = {}
	trigger.Touched:Connect(function(part: BasePart)
		local character = part:FindFirstAncestorOfClass("Model")
		local player = if character ~= nil then Players:GetPlayerFromCharacter(character) else nil
		if player == nil or os.clock() < (readyAt[player] or 0) then
			return
		end
		readyAt[player] = os.clock() + PAD_COOLDOWN
		handler(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		readyAt[player] = nil
	end)
end

-- A small platform that does something when a player steps on it.
local function placePad(top: Vector3, title: string, subtitle: string, handler: PlayerHandler)
	placePlatform(top + Vector3.yAxis * 0.3, 0.25, false)
	createTrigger(top + Vector3.yAxis * 2, Vector3.new(4, 3.6, 4), handler)
	createLabel(top + Vector3.yAxis * 8, title, subtitle)
end

-- An arch to walk through. `ground` is the center between its posts.
local function placeArch(ground: Vector3)
	local size = TestingConfig.TemplateSizes.HH_TestArch
	local center = ground + Vector3.yAxis * (size.Y / 2)
	local model = placeModel(names.Arch, CFrame.new(center), 1, courseFolder)
	if model == nil then
		return
	end
	-- Two simple colliders keep the opening free.
	for _, part in getMeshParts(model) do
		part.CanCollide = false
		part.CanQuery = false
	end
	local postSize = Vector3.new(2, size.Y, size.Z * 0.8)
	for _, side in { -1, 1 } do
		local offset = Vector3.new(side * (size.X / 2 - 1.6), 0, 0)
		createInvisiblePart("ArchCollider", CFrame.new(center + offset), postSize, true)
	end
end

------------------------------------------------------------------------------
-- Trees
------------------------------------------------------------------------------

local function placeTree(base: Vector3)
	local model = placeModel(
		names.Tree,
		CFrame.new(base + Vector3.yAxis * (TestingConfig.TemplateSizes.HH_TestTree.Y / 2)),
		1,
		courseFolder
	)
	if model == nil then
		return
	end
	-- Leaves, roots and bark never block movement, rays or the camera. One
	-- simple invisible trunk does, so the automatic collision shape of the
	-- imported mesh cannot get in the way of a hop.
	for _, part in getMeshParts(model) do
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
	end
	local width = TestingConfig.TreeTrunkRadius * 1.8
	local height = TestingConfig.TreeBranchHeight + 7
	createInvisiblePart(
		"TrunkCollider",
		CFrame.new(base + Vector3.yAxis * (height / 2)),
		Vector3.new(width, height, width),
		true
	)
end

-- A branch that grows out of the trunk above `base` toward `direction`.
-- Returns everything that belongs to it, so that a test can remove it.
local function placeBranch(base: Vector3, direction: Vector3): { Instance }
	local size = TestingConfig.TemplateSizes.HH_TestBranch
	-- The branch starts slightly inside the trunk, so no gap is visible.
	local distance = TestingConfig.TreeTrunkRadius - 0.8 + size.X / 2
	local surface = base + Vector3.yAxis * TestingConfig.TreeBranchHeight + direction * distance
	-- The Blender branch points along its own +X axis.
	local rotation = CFrame.fromMatrix(Vector3.zero, direction, Vector3.yAxis)
	local frame = rotation + (surface - Vector3.yAxis * (size.Y / 2))
	local model = placeModel(names.Branch, frame, 1, courseFolder)
	if model == nil then
		return {}
	end
	local colliderFrame = rotation + (surface - Vector3.yAxis * 0.3)
	local collider = createInvisiblePart("BranchCollider", colliderFrame, Vector3.new(size.X - 1, 0.6, size.Z - 0.8), true)

	-- The landing point: a tagged attachment on the walking surface.
	local node = Instance.new("Attachment")
	node.Name = "TreeHopNode"
	node.Parent = collider
	node.WorldPosition = surface + direction * 1.5
	CollectionService:AddTag(node, TagNames.TreeHopNode)
	return { model, collider }
end

------------------------------------------------------------------------------
-- Lock-on targets
------------------------------------------------------------------------------

local function spawnTarget(setup: TargetSetup)
	local size = TestingConfig.TemplateSizes.HH_TestTarget
	-- The painted side of the Blender target looks along its own -Z axis.
	local center = setup.Position + Vector3.yAxis * (size.Y / 2)
	local lookPoint = Vector3.new(startTop.X, center.Y, startTop.Z)
	local model = placeModel(names.Target, CFrame.lookAt(center, lookPoint), 1, targetFolder)
	if model == nil then
		return
	end
	local rootPart = getMeshParts(model)[1]
	model.Name = setup.Name
	model.PrimaryPart = rootPart

	local aim = Instance.new("Attachment")
	aim.Name = TargetUtils.AimAttachmentName
	aim.Parent = rootPart
	aim.WorldPosition = setup.Position + Vector3.yAxis * (size.Y * 0.67)

	model:SetAttribute(AttributeNames.Target.DisplayName, setup.Name)
	model:SetAttribute(AttributeNames.Target.MaxHealth, 100)
	model:SetAttribute(AttributeNames.Target.Health, 100)
	CollectionService:AddTag(model, TagNames.LockOnTarget)
	setup.Model = model
end

-- Removes a target and brings it back after a while.
local function removeTarget(setup: TargetSetup, delayTime: number)
	local model = setup.Model
	if model == nil then
		return
	end
	setup.Model = nil
	task.delay(delayTime, function()
		model:Destroy()
	end)
	task.delay(delayTime + course.TargetRespawnTime, function()
		if targetFolder.Parent ~= nil and setup.Model == nil then
			spawnTarget(setup)
		end
	end)
end

local function hitNearTargets()
	for _, setup in targets do
		local model = setup.Model
		if model == nil or not setup.IsNear then
			continue
		end
		local value: unknown = model:GetAttribute(AttributeNames.Target.Health)
		local health = math.max(0, (if type(value) == "number" then value else 0) - 50)
		model:SetAttribute(AttributeNames.Target.Health, health)
		if health <= 0 then
			removeTarget(setup, 1)
		end
	end
end

local function buildTargetRange()
	placePlatform(at(-20, 0, 0), 1, false)
	placePlatform(at(-40, 0, 0), 1, false)
	-- Directions seen from the spawn platform, in degrees away from -X.
	local angles = { 20, -2, 4 }
	local labels = { "Near Target", "Middle Target", "Far Target" }
	for index, distance in course.NearTargetDistances do
		local angle = math.rad(angles[index] or 0)
		table.insert(targets, {
			Name = labels[index] or "Target",
			Position = at(-math.cos(angle) * distance, 0, math.sin(angle) * distance),
			IsNear = true,
			Model = nil,
		})
	end
	-- Behind this rock the targets are hidden.
	placeModel(
		names.Rock,
		CFrame.new(at(-13, TestingConfig.TemplateSizes.HH_TestRock.Y * 1.3 / 2 - 0.3, -7)),
		1.3,
		courseFolder
	)
	createLabel(at(-13, 12, -7), "HIDE HERE", "locked target is lost")

	local farAngle = math.rad(8)
	local far = course.FarTargetDistance
	local farPosition = at(-math.cos(farAngle) * far, 0, math.sin(farAngle) * far)
	placePlatform(farPosition, 1, false)
	table.insert(targets, { Name = "Distant Target", Position = farPosition, IsNear = false, Model = nil })
	for _, setup in targets do
		spawnTarget(setup)
	end
end

------------------------------------------------------------------------------
-- Test pads
------------------------------------------------------------------------------

local function getHumanoid(player: Player): Humanoid?
	local character = player.Character
	return if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil
end

local function buildTestPads()
	for index = 1, 3 do
		placePlatform(at(index * 20, 0, 0), 1, false)
	end
	placePad(at(16, 0, -6), "HIT TARGETS", "twice = defeated", function()
		hitNearTargets()
	end)
	placePad(at(16, 0, 6), "REMOVE TARGETS", "they return later", function()
		for _, setup in targets do
			if setup.IsNear then
				removeTarget(setup, 0)
			end
		end
	end)
	placePad(at(26, 0, -6), "DAMAGE", "-20 health", function(player: Player)
		local humanoid = getHumanoid(player)
		if humanoid ~= nil then
			humanoid:TakeDamage(20)
		end
	end)
	placePad(at(26, 0, 6), "HEAL", "full health", function(player: Player)
		local humanoid = getHumanoid(player)
		if humanoid ~= nil and humanoid.Health > 0 then
			humanoid.Health = humanoid.MaxHealth
		end
	end)
	placePad(at(36, 0, -6), "STUN", "2 seconds", function(player: Player)
		MovementService.SetStunned(player, true)
		task.delay(2, MovementService.SetStunned, player, false)
	end)
	placePad(at(36, 0, 6), "SLOW", "4 seconds", function(player: Player)
		MovementService.AddSpeedModifier(player, "TestPad", 0.5)
		task.delay(4, MovementService.RemoveSpeedModifier, player, "TestPad")
	end)
	placePad(at(46, 0, -6), "LOCK MOVEMENT", "2 seconds", function(player: Player)
		MovementService.SetMovementLocked(player, true)
		task.delay(2, MovementService.SetMovementLocked, player, false)
	end)
	placePad(at(46, 0, 6), "DRAIN STAMINA", "10 are left", function(player: Player)
		local excess = ResourceService.GetStamina(player) - 10
		if excess > 0 then
			ResourceService.TrySpendStamina(player, excess)
		end
	end)
	placePad(at(56, 0, -6), "MORE STAMINA", "150 / normal", function(player: Player)
		local normal = ResourceConfig.Stamina.MaxStamina
		local isRaised = ResourceService.GetMaxStamina(player) > normal
		ResourceService.SetMaxStamina(player, if isRaised then normal else normal * 1.5)
		ResourceService.RestoreStamina(player, normal * 1.5)
	end)
	placePad(at(56, 0, 6), "NEW CHARACTER", "replaces yours", function(player: Player)
		player:LoadCharacterAsync()
	end)

	-- A wall without the WallRunnable tag.
	placeWall(at(48, 8, -11), 90, 1, false)
	createLabel(at(48, 15, -9), "UNTAGGED WALL", "wall-run must not start")
end

-- One tree with a blocked branch and one with a branch that breaks away.
local function buildTreeHopTests()
	-- The tree stands lower, so its branches are one hop above the players.
	local base = at(100, course.TreeHopRise - TestingConfig.TreeBranchHeight, 0)
	placePlatform(at(80, 0, 0), 1, false)
	placePlatform(base, 1, false)
	placeTree(base)

	local backward = Vector3.zAxis
	placeBranch(base, backward)
	placePlatform(base + backward * 8 + Vector3.yAxis * (TestingConfig.TreeBranchHeight + 4), 0.4, false)
	createLabel(base + backward * 9 + Vector3.yAxis * 19, "BLOCKED BRANCH", "must not be marked")

	local forward = -Vector3.zAxis
	createLabel(base + forward * 9 + Vector3.yAxis * 19, "BREAKING BRANCH", "disappears in flight")
	local parts = placeBranch(base, forward)
	local landing = base + forward * 8 + Vector3.yAxis * TestingConfig.TreeBranchHeight
	local elapsed = 0
	local isBroken = false
	RunService.Heartbeat:Connect(function(deltaTime: number)
		elapsed += deltaTime
		if isBroken or elapsed < TRIPWIRE_INTERVAL or #parts == 0 then
			return
		end
		elapsed = 0
		for _, player in Players:GetPlayers() do
			local character = player.Character
			if character == nil or character:GetAttribute(AttributeNames.Character.IsTreeHopping) ~= true then
				continue
			end
			if (character:GetPivot().Position - landing).Magnitude > 40 then
				continue
			end
			isBroken = true
			-- Break in the middle of the flight.
			task.delay(0.15, function()
				for _, instance in parts do
					instance:Destroy()
				end
			end)
			task.delay(3, function()
				if courseFolder.Parent ~= nil then
					parts = placeBranch(base, forward)
					isBroken = false
				end
			end)
			return
		end
	end)
end

------------------------------------------------------------------------------
-- Main course
------------------------------------------------------------------------------

local function buildCourse()
	local platformLength = TestingConfig.TemplateSizes.HH_TestPlatform.Z
	local half = platformLength / 2

	-- 1. Spawn platform and sprint lane.
	placePlatform(at(0, 0, 0), 1, true)
	placeArch(at(0, 0, 13))
	createLabel(at(0, 18, 13), "SPRINT", "hold Shift")
	local laneSections = math.ceil(course.SprintLaneLength / platformLength)
	for index = 1, laneSections do
		placePlatform(at(0, 0, index * platformLength), 1, index % 2 == 0)
	end
	for distance = 0, course.SprintLaneLength, course.DistanceMarkerSpacing do
		createLabel(at(7, 3, half + distance), tostring(distance), "studs")
	end
	-- A long runnable wall beside the lane shows the maximum wall-run time.
	placeWall(at(-11, 8, 45), 0, 1, true)
	placeWall(at(-11, 8, 85), 0, 1, true)
	createLabel(at(-8, 14, 40), "PRACTICE WALL", "jump, then hold jump")
	local forward = half + laneSections * platformLength

	-- 2. Too high for one jump (6.4 studs), reachable with a double jump.
	local up = course.DoubleJumpHeight
	forward += 1 + half
	placePlatform(at(0, up, forward), 1, true)
	createLabel(at(0, up + 7, forward - half), "DOUBLE JUMP", "jump again in the air")
	forward += half

	-- 3. Gap below a low roof: jumps stay too short, an air dash is needed.
	local gap = course.DashGap
	placePlatform(at(0, up + 9.5, forward + gap / 2), 1, false)
	createLabel(at(0, up + 4, forward + gap / 2), "AIR DASH", "low roof: dash across")
	forward += gap + half
	placePlatform(at(0, up, forward), 1, true)
	forward += platformLength

	-- 4. Very thin obstacle: a dash must stop in front of it.
	placePlatform(at(0, up, forward), 1, false)
	placeWall(at(0, up + 3, forward), 90, 0.3, false)
	createLabel(at(0, up + 9, forward), "THIN WALL", "dash into it, then walk around")
	forward += half

	-- 5. and 6. One corridor with the wall on the left, one on the right.
	local length = course.WallRunLength
	for _, side in { -1, 1 } do
		placeWall(at(side * 5, up + 6, forward + length / 2), 0, 1, true)
		createLabel(
			at(0, up + 8, forward + 4),
			if side < 0 then "WALL RUN LEFT" else "WALL RUN RIGHT",
			"sprint, jump, hold jump"
		)
		forward += length
		up -= 3
		placePlatform(at(0, up, forward + half), 1, true)
		forward += platformLength
	end

	-- 7. The next platform is higher and to the side: a wall jump is needed.
	placeWall(at(-5, up + 6, forward + length / 2), 0, 1, true)
	createLabel(at(0, up + 9, forward + 4), "WALL JUMP", "release and press jump again")
	local right = 12
	up += 4
	forward += 26 + half
	placePlatform(at(right, up, forward), 1, true)
	forward += half

	-- 8. Five trees. Every branch is a little higher than the one before.
	createLabel(at(right, up + 9, forward - 2), "TREE HOP", "look at the gold diamond")
	forward += 12
	for index = 1, 5 do
		up += course.TreeHopRise
		local side = if index % 2 == 1 then -1 else 1
		local base = at(right + side * 8.3, up - TestingConfig.TreeBranchHeight, forward)
		placePlatform(base, 0.6, false)
		placeTree(base)
		placeBranch(base, Vector3.xAxis * -side)
		if index < 5 then
			forward += course.TreeHopSpacing
		end
	end

	-- 9. Finish.
	up -= 4
	forward += 8 + half
	placePlatform(at(right, up, forward), 1, true)
	placeArch(at(right, up, forward))
	createLabel(at(right, up + TestingConfig.TemplateSizes.HH_TestArch.Y + 2, forward), "FINISH", "well done, hunter!")
	placePad(at(right, up, forward + 6), "BACK TO START", "", function(player: Player)
		lastCheckpoint[player] = nil
		MovementService.TeleportCharacter(player, CFrame.new(startTop + Vector3.yAxis * 4))
	end)
end

------------------------------------------------------------------------------
-- Spawning and fall recovery
------------------------------------------------------------------------------

local function moveToCheckpoint(player: Player)
	local checkpoint = lastCheckpoint[player] or CFrame.new(startTop)
	MovementService.TeleportCharacter(player, checkpoint + Vector3.yAxis * 4)
end

local function buildSpawn()
	local spawnFolder = createFolder(testingRoot:FindFirstChild("TestSpawnPoints") or courseFolder, GENERATED_NAME)
	local spawnLocation = Instance.new("SpawnLocation")
	spawnLocation.Name = "CourseSpawn"
	spawnLocation.Anchored = true
	spawnLocation.CanCollide = false
	spawnLocation.CanQuery = false
	spawnLocation.CanTouch = false
	spawnLocation.CFrame = CFrame.new(startTop + Vector3.yAxis * 0.5)
	spawnLocation.Duration = 0
	spawnLocation.Neutral = true
	spawnLocation.Size = Vector3.new(6, 1, 6)
	spawnLocation.Transparency = 1
	spawnLocation.Parent = spawnFolder

	local function addPlayer(player: Player)
		player.RespawnLocation = spawnLocation
		player.CharacterAdded:Connect(function(character: Model)
			-- The very first character may appear before the course exists.
			task.delay(0.5, function()
				if player.Character == character and (character:GetPivot().Position - startTop).Magnitude > 60 then
					moveToCheckpoint(player)
				end
			end)
		end)
		if player.Character ~= nil then
			task.delay(0.5, moveToCheckpoint, player)
		end
	end
	Players.PlayerAdded:Connect(addPlayer)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastCheckpoint[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		addPlayer(player)
	end
end

local function startFallRecovery()
	local elapsed = 0
	local lowestAllowed = startTop.Y - course.RecoveryDepth
	RunService.Heartbeat:Connect(function(deltaTime: number)
		elapsed += deltaTime
		if elapsed < RECOVERY_INTERVAL then
			return
		end
		elapsed = 0
		for _, player in Players:GetPlayers() do
			local humanoid = getHumanoid(player)
			local character = player.Character
			if humanoid == nil or character == nil or humanoid.Health <= 0 then
				continue
			end
			local position = character:GetPivot().Position
			if position.Y < lowestAllowed then
				moveToCheckpoint(player)
				continue
			end
			for _, checkpoint in checkpoints do
				local offset = position - checkpoint.Position
				local isInside = math.abs(offset.X) < 9 and math.abs(offset.Z) < 9
				if isInside and offset.Y > 0 and offset.Y < 7 then
					lastCheckpoint[player] = checkpoint
				end
			end
		end
	end)
end

local function build()
	if not loadTemplates() then
		return
	end
	courseFolder = createFolder(testingRoot:FindFirstChild("MovementCourse") or testingRoot, GENERATED_NAME)
	targetFolder = createFolder(testingRoot:FindFirstChild("CameraTargets") or testingRoot, GENERATED_NAME)
	buildCourse()
	buildTargetRange()
	buildTestPads()
	buildTreeHopTests()
	buildSpawn()
	startFallRecovery()
	print("[HuntersHorizon] Movement test course ready.")
end

if RunService:IsStudio() and TestingConfig.Enabled then
	build()
end
