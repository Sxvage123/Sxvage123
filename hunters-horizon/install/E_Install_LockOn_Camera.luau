--[[ HUNTER'S HORIZON - MILESTONE 1 - PACKAGE E (4 scripts)
Paste everything into the Studio Command Bar and press Enter while the game is NOT running. ]]

--[[ Set this to true only to replace scripts that you or an older version have changed. ]]
local OVERWRITE_EXISTING = false

local PACKAGE = "E"
local NEXT_STEP = "package F."
local FOLDERS = {
	"ReplicatedStorage/HuntersHorizon",
	"ReplicatedStorage/HuntersHorizon/Shared",
	"ReplicatedStorage/HuntersHorizon/Shared/Config",
	"ReplicatedStorage/HuntersHorizon/Shared/Types",
	"ReplicatedStorage/HuntersHorizon/Shared/Constants",
	"ReplicatedStorage/HuntersHorizon/Shared/Utilities",
	"ReplicatedStorage/HuntersHorizon/Remotes",
	"ReplicatedStorage/HuntersHorizon/Remotes/Movement",
	"ReplicatedStorage/HuntersHorizon/Assets",
	"ReplicatedStorage/HuntersHorizon/Assets/Animations",
	"ReplicatedStorage/HuntersHorizon/Assets/Animations/Movement",
	"ReplicatedStorage/HuntersHorizon/Assets/Sounds",
	"ReplicatedStorage/HuntersHorizon/Assets/Sounds/Movement",
	"ReplicatedStorage/HuntersHorizon/Assets/VFX",
	"ReplicatedStorage/HuntersHorizon/Assets/VFX/Movement",
	"ServerScriptService/HuntersHorizon",
	"ServerScriptService/HuntersHorizon/Services",
	"ServerScriptService/HuntersHorizon/Security",
	"ServerScriptService/HuntersHorizon/Testing",
	"ServerStorage/HuntersHorizon",
	"ServerStorage/HuntersHorizon/BlenderAssets",
	"ServerStorage/HuntersHorizon/BlenderAssets/Testing",
	"StarterPlayer/StarterPlayerScripts/HuntersHorizon",
	"StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers",
	"StarterPlayer/StarterPlayerScripts/HuntersHorizon/Movement",
	"StarterPlayer/StarterPlayerScripts/HuntersHorizon/Interface",
	"Workspace/World",
	"Workspace/World/ArcZones",
	"Workspace/World/ArcZones/WhaleIsland",
	"Workspace/World/ArcZones/WhaleIsland/Traversal",
	"Workspace/World/ArcZones/WhaleIsland/Traversal/TreeHopNodes",
	"Workspace/World/ArcZones/WhaleIsland/Traversal/WallRunSurfaces",
	"Workspace/World/ArcZones/WhaleIsland/Traversal/MovementCourse",
	"Workspace/World/ArcZones/WhaleIsland/Traversal/Checkpoints",
	"Workspace/Characters",
	"Workspace/Characters/Enemies",
	"Workspace/Characters/Bosses",
	"Workspace/Characters/TrainingDummies",
	"Workspace/Characters/FriendlyNPCs",
	"Workspace/Runtime",
	"Workspace/Runtime/VisualEffects",
	"Workspace/Testing",
	"Workspace/Testing/MovementCourse",
	"Workspace/Testing/CameraTargets",
	"Workspace/Testing/CombatArena",
	"Workspace/Testing/TestSpawnPoints",
}
local OTHERS = {
	{ Class = "RemoteEvent", Path = "ReplicatedStorage/HuntersHorizon/Remotes/Movement/MovementRequest" },
	{ Class = "RemoteEvent", Path = "ReplicatedStorage/HuntersHorizon/Remotes/Movement/MovementResponse" },
	{ Class = "ScreenGui", Path = "StarterGui/HuntersHUD" },
}
local SCRIPTS = {
{ Number = 35, Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers/LockOnController", Source = [==[
--!strict
-- LockOnController: finds, scores, switches and releases lock-on targets.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local CameraConfig = require(Shared.Config.CameraConfig)
local CameraTypes = require(Shared.Types.CameraTypes)
local Cleanup = require(Shared.Utilities.Cleanup)
local MathUtils = require(Shared.Utilities.MathUtils)
local RaycastUtils = require(Shared.Utilities.RaycastUtils)
local SharedTypes = require(Shared.Types.SharedTypes)
local TagNames = require(Shared.Constants.TagNames)
local TargetUtils = require(Shared.Utilities.TargetUtils)

local InputController = require(script.Parent.InputController)
local MovementController = require(script.Parent.MovementController)

type CharacterContext = SharedTypes.CharacterContext
type InputActionName = SharedTypes.InputActionName
type Signal<T...> = SharedTypes.Signal<T...>
type TargetCandidate = CameraTypes.TargetCandidate
type TargetInfo = CameraTypes.TargetInfo
type TargetReleaseReason = CameraTypes.TargetReleaseReason

type Binding = {
	Context: CharacterContext,
	Params: RaycastParams,
	IsDead: boolean,
}

local LockOnController = {
	TargetAcquired = Cleanup.CreateSignal() :: Signal<TargetInfo>,
	TargetReleased = Cleanup.CreateSignal() :: Signal<TargetReleaseReason>,
}

local bag = Cleanup.CreateBag()
local isStarted = false
-- Tagged models that exist on this client. Kept up to date by signals.
local taggedModels: { [Model]: boolean } = {}
local binding: Binding? = nil
local target: TargetInfo? = nil
local occludedTime = 0
local scanTime = 0
local lastSwitchTime = 0

local function getAllModels(): { Model }
	local models: { Model } = {}
	for model in taggedModels do
		table.insert(models, model)
	end
	if CameraConfig.AllowPlayerTargets then
		for _, player in Players:GetPlayers() do
			local character = player.Character
			if character ~= nil then
				table.insert(models, character)
			end
		end
	end
	return models
end

local function canSee(origin: Vector3, info: TargetInfo, params: RaycastParams): boolean
	return RaycastUtils.HasLineOfSight(origin, TargetUtils.GetAimPosition(info), info.Model, params)
end

-- Returns a scored candidate when the model may be locked on right now.
local function evaluate(bound: Binding, camera: Camera, model: Model, ignoreCone: boolean): TargetCandidate?
	local info = TargetUtils.Resolve(model)
	if
		info == nil
		or not TargetUtils.IsEligible(info, bound.Context.Character, CameraConfig.AllowPlayerTargets)
	then
		return nil
	end
	local aimPosition = TargetUtils.GetAimPosition(info)
	local rootPart = bound.Context.RootPart
	local offset = aimPosition - rootPart.Position
	if offset.Magnitude > CameraConfig.MaximumTargetDistance then
		return nil
	end
	local cameraFrame = camera.CFrame
	local angle = MathUtils.AngleBetweenDegrees(cameraFrame.LookVector, aimPosition - cameraFrame.Position)
	if not ignoreCone and angle > CameraConfig.TargetAcquisitionConeDegrees then
		return nil
	end
	local viewportPoint, isOnScreen = camera:WorldToViewportPoint(aimPosition)
	if not isOnScreen or viewportPoint.Z <= 0 or not canSee(cameraFrame.Position, info, bound.Params) then
		return nil
	end

	-- Every part of the score is between 0 (worst) and 1 (best).
	local center = camera.ViewportSize / 2
	local screenOffset = (Vector2.new(viewportPoint.X, viewportPoint.Y) - center).Magnitude
	local screenScore = 1 - MathUtils.Clamp01(screenOffset / math.max(center.Magnitude, 1))
	local distanceScore = 1 - MathUtils.Clamp01(offset.Magnitude / CameraConfig.MaximumTargetDistance)
	local facing = MathUtils.FlatUnit(rootPart.CFrame.LookVector, -Vector3.zAxis)
	local facingScore = (facing:Dot(MathUtils.FlatUnit(offset, facing)) + 1) / 2
	return {
		Info = info,
		Score = screenScore * CameraConfig.ScreenCenterWeight
			+ distanceScore * CameraConfig.DistanceWeight
			+ facingScore * CameraConfig.FacingWeight,
		ScreenX = viewportPoint.X,
	}
end

local function findCandidates(bound: Binding, camera: Camera, ignoreCone: boolean): { TargetCandidate }
	local candidates: { TargetCandidate } = {}
	for _, model in getAllModels() do
		local candidate = evaluate(bound, camera, model, ignoreCone)
		if candidate ~= nil then
			table.insert(candidates, candidate)
		end
	end
	return candidates
end

local function setTarget(info: TargetInfo)
	target = info
	occludedTime = 0
	MovementController.SetLockOnProvider(function(): Vector3?
		if target ~= info or not TargetUtils.IsPresent(info) then
			return nil
		end
		return TargetUtils.GetAimPosition(info)
	end)
	LockOnController.TargetAcquired.Fire(info)
end

function LockOnController.Release(reason: TargetReleaseReason)
	if target == nil then
		return
	end
	target = nil
	occludedTime = 0
	MovementController.SetLockOnProvider(nil)
	LockOnController.TargetReleased.Fire(reason)
end

function LockOnController.GetTarget(): TargetInfo?
	return target
end

function LockOnController.Acquire()
	local bound = binding
	local camera = Workspace.CurrentCamera
	if bound == nil or camera == nil or bound.IsDead then
		return
	end
	local best: TargetCandidate? = nil
	for _, candidate in findCandidates(bound, camera, false) do
		if best == nil or candidate.Score > best.Score then
			best = candidate
		end
	end
	if best ~= nil then
		setTarget(best.Info)
	end
end

function LockOnController.Toggle()
	if target ~= nil then
		LockOnController.Release("Manual")
	else
		LockOnController.Acquire()
	end
end

-- Selects the neighbour on the screen: -1 = left, 1 = right. Past the last
-- target the selection continues on the other side.
function LockOnController.Switch(direction: number)
	local bound = binding
	local camera = Workspace.CurrentCamera
	local current = target
	local now = os.clock()
	if bound == nil or camera == nil or current == nil then
		return
	end
	if now - lastSwitchTime < CameraConfig.TargetSwitchCooldown then
		return
	end

	local currentX = camera:WorldToViewportPoint(TargetUtils.GetAimPosition(current)).X
	local nearest: TargetCandidate? = nil
	local farthest: TargetCandidate? = nil
	for _, candidate in findCandidates(bound, camera, true) do
		if candidate.Info.Model == current.Model then
			continue
		end
		local offset = (candidate.ScreenX - currentX) * direction
		if offset > 0 and (nearest == nil or offset < (nearest.ScreenX - currentX) * direction) then
			nearest = candidate
		end
		if farthest == nil or offset < (farthest.ScreenX - currentX) * direction then
			farthest = candidate
		end
	end
	local selected = nearest or farthest
	if selected ~= nil then
		lastSwitchTime = now
		setTarget(selected.Info)
	end
end

-- Checks whether the current target may be kept.
local function validateTarget(bound: Binding, info: TargetInfo, deltaTime: number)
	if not TargetUtils.IsPresent(info) then
		LockOnController.Release("TargetRemoved")
	elseif not TargetUtils.IsAlive(info) then
		LockOnController.Release("TargetDied")
	elseif not TargetUtils.IsEligible(info, bound.Context.Character, CameraConfig.AllowPlayerTargets) then
		LockOnController.Release("NotEligible")
	elseif
		(TargetUtils.GetAimPosition(info) - bound.Context.RootPart.Position).Magnitude
		> CameraConfig.TargetReleaseDistance
	then
		LockOnController.Release("OutOfRange")
	else
		local camera = Workspace.CurrentCamera
		local rootPart = bound.Context.RootPart
		local headPosition = rootPart.Position + Vector3.yAxis * rootPart.Size.Y * 0.75
		local isVisible = canSee(headPosition, info, bound.Params)
			or (camera ~= nil and canSee(camera.CFrame.Position, info, bound.Params))
		occludedTime = if isVisible then 0 else occludedTime + deltaTime
		if occludedTime > CameraConfig.OcclusionGracePeriod then
			LockOnController.Release("Occluded")
		end
	end
end

local function onHeartbeat(deltaTime: number)
	local info = target
	local bound = binding
	if info == nil or bound == nil then
		scanTime = 0
		return
	end
	scanTime += deltaTime
	if scanTime >= 1 / CameraConfig.TargetScanRate then
		validateTarget(bound, info, scanTime)
		scanTime = 0
	end
end

local function onInput(action: InputActionName)
	if action == "LockOn" then
		LockOnController.Toggle()
	elseif action == "PreviousTarget" then
		LockOnController.Switch(-1)
	elseif action == "NextTarget" then
		LockOnController.Switch(1)
	end
end

function LockOnController.Start()
	if isStarted then
		return
	end
	isStarted = true
	local function addModel(instance: Instance)
		if instance:IsA("Model") then
			taggedModels[instance] = true
		end
	end
	local function removeModel(instance: Instance)
		if instance:IsA("Model") then
			taggedModels[instance] = nil
			if target ~= nil and target.Model == instance then
				LockOnController.Release("TargetRemoved")
			end
		end
	end
	bag.AddConnection(CollectionService:GetInstanceAddedSignal(TagNames.LockOnTarget):Connect(addModel))
	bag.AddConnection(CollectionService:GetInstanceRemovedSignal(TagNames.LockOnTarget):Connect(removeModel))
	for _, instance in CollectionService:GetTagged(TagNames.LockOnTarget) do
		addModel(instance)
	end
	bag.AddSignalConnection(InputController.ActionBegan.Connect(onInput))
	bag.AddConnection(RunService.Heartbeat:Connect(onHeartbeat))
end

function LockOnController.BindCharacter(context: CharacterContext)
	LockOnController.Release("CharacterRemoved")
	binding = {
		Context = context,
		Params = RaycastUtils.CreateCharacterParams(context.Character, context.RootPart),
		IsDead = context.Humanoid.Health <= 0,
	}
end

function LockOnController.CharacterDied()
	if binding ~= nil then
		binding.IsDead = true
	end
	LockOnController.Release("CharacterDied")
end

function LockOnController.UnbindCharacter()
	LockOnController.Release("CharacterRemoved")
	binding = nil
end

function LockOnController.Destroy()
	LockOnController.UnbindCharacter()
	bag.Clean()
	table.clear(taggedModels)
	isStarted = false
end

return table.freeze(LockOnController)
]==] },
{ Number = 36, Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers/CameraController", Source = [==[
--!strict
-- CameraController: field of view, wall-run tilt and the lock-on camera.
-- Roblox's own camera stays responsible whenever nothing is locked on. This
-- script adds one render step after it and never runs a second camera loop.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local CameraConfig = require(Shared.Config.CameraConfig)
local CameraTypes = require(Shared.Types.CameraTypes)
local Cleanup = require(Shared.Utilities.Cleanup)
local HUDConfig = require(Shared.Config.HUDConfig)
local MathUtils = require(Shared.Utilities.MathUtils)
local MovementTypes = require(Shared.Types.MovementTypes)
local RaycastUtils = require(Shared.Utilities.RaycastUtils)
local SharedTypes = require(Shared.Types.SharedTypes)
local TargetUtils = require(Shared.Utilities.TargetUtils)

local LockOnController = require(script.Parent.LockOnController)
local MovementController = require(script.Parent.MovementController)

type CharacterContext = SharedTypes.CharacterContext
type TargetInfo = CameraTypes.TargetInfo

type Binding = {
	Context: CharacterContext,
	Params: RaycastParams,
}

-- Mouse settings from before the lock-on, restored afterwards.
type SavedMouse = {
	Behavior: Enum.MouseBehavior,
	IconEnabled: boolean,
}

local RENDER_STEP_NAME = "HuntersHorizonCamera"
local DASH_FOV_ATTACK_TIME = 0.06
local MINIMUM_CAMERA_DISTANCE = 1.5

local CameraController = {}

local bag = Cleanup.CreateBag()
local isStarted = false
local binding: Binding? = nil

local lockedTarget: TargetInfo? = nil
local savedMouse: SavedMouse? = nil
local lockFrame = CFrame.identity
local lockDirection = -Vector3.zAxis

-- Offset between the lock-on camera and the normal camera after unlocking.
local blendOffset = Vector3.zero
local blendTime = 0

local baseFieldOfView: number = CameraConfig.DefaultFOV
local dashHoldTime = 0
local dashWeight = 0

local roll = 0
-- The frame before and after tilting. If nobody updated the camera since the
-- last frame, the tilt starts from the clean frame again and cannot add up.
local untiltedFrame = CFrame.identity
local tiltedFrame = CFrame.identity

------------------------------------------------------------------------------
-- Field of view and tilt
------------------------------------------------------------------------------

local function updateFieldOfView(camera: Camera, deltaTime: number)
	local effects = HUDConfig.Effects
	local goal = CameraConfig.DefaultFOV
	if effects.EnableFOVEffects then
		if lockedTarget ~= nil then
			goal = CameraConfig.LockOnFOV
		end
		if MovementController.IsSprinting() then
			goal = math.max(goal, CameraConfig.SprintFOV)
		end
	end
	baseFieldOfView = MathUtils.Damp(baseFieldOfView, goal, CameraConfig.FOVResponse, deltaTime)

	if dashHoldTime > 0 then
		dashHoldTime -= deltaTime
		dashWeight = MathUtils.MoveTowards(dashWeight, 1, deltaTime / DASH_FOV_ATTACK_TIME)
	else
		dashWeight = MathUtils.MoveTowards(dashWeight, 0, deltaTime / CameraConfig.DashFOVRecoveryTime)
	end
	local strength = if effects.ReducedEffects then 0.4 else 1
	local fieldOfView = baseFieldOfView
		+ math.max(0, CameraConfig.DashFOV - baseFieldOfView) * dashWeight * strength
	if math.abs(camera.FieldOfView - fieldOfView) > 0.01 then
		camera.FieldOfView = fieldOfView
	end
end

local function updateRoll(deltaTime: number)
	local goal = 0
	if HUDConfig.Effects.EnableCameraRoll then
		local side = MovementController.GetWallRunSide()
		-- The view leans away from the wall.
		if side == "Right" then
			goal = CameraConfig.WallRunRollDegrees
		elseif side == "Left" then
			goal = -CameraConfig.WallRunRollDegrees
		end
		if HUDConfig.Effects.ReducedEffects then
			goal *= 0.4
		end
	end
	roll = MathUtils.Damp(roll, goal, CameraConfig.CameraRollResponse, deltaTime)
	if goal == 0 and math.abs(roll) < 0.01 then
		roll = 0
	end
end

------------------------------------------------------------------------------
-- Lock-on camera
------------------------------------------------------------------------------

-- Shortens the way from the character to the camera when scenery is between.
local function avoidClipping(bound: Binding, pivot: Vector3, position: Vector3): Vector3
	local offset = position - pivot
	local distance = offset.Magnitude
	if distance < 1e-3 then
		return position
	end
	local direction = offset / distance
	local radius = CameraConfig.CollisionRadius
	local result = Workspace:Spherecast(pivot, radius, direction * distance, bound.Params)
	if result == nil then
		return position
	end
	return pivot + direction * math.min(distance, math.max(result.Distance - 0.1, MINIMUM_CAMERA_DISTANCE))
end

local function updateLockCamera(bound: Binding, info: TargetInfo, deltaTime: number)
	local rootPosition = bound.Context.RootPart.Position
	local aimPosition = TargetUtils.GetAimPosition(info)
	local toTarget = aimPosition - rootPosition
	local flat = MathUtils.Flatten(toTarget)
	-- Directly above or below a target the last direction stays in use.
	if flat.Magnitude > 2 then
		lockDirection = flat.Unit
	end
	local pitch = math.clamp(
		math.deg(math.atan2(toTarget.Y, math.max(flat.Magnitude, 4))),
		-CameraConfig.LockOnMaximumPitchDown,
		CameraConfig.LockOnMaximumPitchUp
	)

	-- Behind and above the shoulder, tilted with half of the target's angle.
	local halfPitch = math.rad(pitch / 2)
	local backward = -(lockDirection * math.cos(halfPitch) + Vector3.yAxis * math.sin(halfPitch))
	local right = lockDirection:Cross(Vector3.yAxis)
	local pivot = rootPosition + Vector3.yAxis * CameraConfig.LockOnHeight
	local shoulder = pivot + right * CameraConfig.LockOnShoulderOffset
	local goalPosition = shoulder + backward * CameraConfig.LockOnDistance

	-- Looks between the player and the target, so both stay on the screen.
	local distance = math.clamp(flat.Magnitude, 4, CameraConfig.MaximumTargetDistance)
	local clampedAim = rootPosition
		+ lockDirection * distance
		+ Vector3.yAxis * (math.tan(math.rad(pitch)) * distance)
	local focus = (rootPosition + Vector3.yAxis * 1.5):Lerp(clampedAim, 0.7)

	local alpha = MathUtils.DampAlpha(CameraConfig.LockOnResponse, deltaTime)
	lockFrame = lockFrame:Lerp(CFrame.lookAt(goalPosition, focus), alpha)
	lockFrame = lockFrame.Rotation + avoidClipping(bound, pivot, lockFrame.Position)
end

local function beginLock(info: TargetInfo)
	local camera = Workspace.CurrentCamera
	lockedTarget = info
	if savedMouse ~= nil then
		-- Only the target changed. The camera glides to the new one.
		return
	end
	savedMouse = {
		Behavior = UserInputService.MouseBehavior,
		IconEnabled = UserInputService.MouseIconEnabled,
	}
	if camera ~= nil then
		lockFrame = camera.CFrame
		lockDirection = MathUtils.FlatUnit(camera.CFrame.LookVector, -Vector3.zAxis)
		camera.CameraType = Enum.CameraType.Scriptable
	end
	if CameraConfig.LockMouseWhileLockedOn and UserInputService.MouseEnabled then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = false
	end
end

-- Hands the camera back to Roblox and restores every changed setting.
local function endLock()
	lockedTarget = nil
	local mouse = savedMouse
	if mouse == nil then
		return
	end
	savedMouse = nil
	UserInputService.MouseBehavior = mouse.Behavior
	UserInputService.MouseIconEnabled = mouse.IconEnabled

	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	-- Without the tilt, so the normal camera starts perfectly level.
	camera.CFrame = lockFrame
	untiltedFrame = lockFrame
	tiltedFrame = lockFrame
	camera.CameraType = Enum.CameraType.Custom
	local bound = binding
	if bound ~= nil and bound.Context.Humanoid:IsDescendantOf(Workspace) then
		camera.CameraSubject = bound.Context.Humanoid
	end
	blendTime = CameraConfig.UnlockBlendTime
end

------------------------------------------------------------------------------
-- Render step
------------------------------------------------------------------------------

local function onRenderStep(deltaTime: number)
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	updateFieldOfView(camera, deltaTime)
	updateRoll(deltaTime)

	local frame = camera.CFrame
	local bound = binding
	local info = lockedTarget
	if info ~= nil and bound ~= nil and TargetUtils.IsPresent(info) then
		if camera.CameraType ~= Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Scriptable
		end
		updateLockCamera(bound, info, deltaTime)
		frame = lockFrame
		camera.Focus = CFrame.new(TargetUtils.GetAimPosition(info))
	else
		if frame == tiltedFrame then
			frame = untiltedFrame
		end
		if blendTime > 0 then
			if blendTime == CameraConfig.UnlockBlendTime then
				blendOffset = lockFrame.Position - frame.Position
			end
			blendTime = math.max(0, blendTime - deltaTime)
			frame += blendOffset * (blendTime / CameraConfig.UnlockBlendTime)
		end
	end

	untiltedFrame = frame
	tiltedFrame = if roll ~= 0 then frame * CFrame.Angles(0, 0, math.rad(roll)) else frame
	if camera.CFrame ~= tiltedFrame then
		camera.CFrame = tiltedFrame
	end
end

local function onCameraReplaced()
	local camera = Workspace.CurrentCamera
	if camera ~= nil and lockedTarget ~= nil then
		camera.CameraType = Enum.CameraType.Scriptable
	end
end

function CameraController.Start()
	if isStarted then
		return
	end
	isStarted = true
	local player = Players.LocalPlayer
	player.CameraMinZoomDistance = CameraConfig.MinimumZoom
	player.CameraMaxZoomDistance = CameraConfig.MaximumZoom

	bag.AddSignalConnection(LockOnController.TargetAcquired.Connect(beginLock))
	bag.AddSignalConnection(LockOnController.TargetReleased.Connect(function()
		endLock()
	end))
	bag.AddSignalConnection(
		MovementController.ActionStarted.Connect(function(event: MovementTypes.MovementActionEvent)
			local isDash = event.Action == "GroundDash" or event.Action == "AirDash"
			if isDash and HUDConfig.Effects.EnableFOVEffects then
				dashHoldTime = event.Duration
			end
		end)
	)
	bag.AddConnection(Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(onCameraReplaced))

	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 1, onRenderStep)
	bag.AddTask(function()
		RunService:UnbindFromRenderStep(RENDER_STEP_NAME)
	end)
end

function CameraController.BindCharacter(context: CharacterContext)
	binding = {
		Context = context,
		Params = RaycastUtils.CreateCharacterParams(context.Character, context.RootPart),
	}
	local camera = Workspace.CurrentCamera
	if camera ~= nil and lockedTarget == nil then
		camera.CameraType = Enum.CameraType.Custom
		camera.CameraSubject = context.Humanoid
	end
end

function CameraController.UnbindCharacter()
	endLock()
	binding = nil
	dashHoldTime = 0
	blendTime = 0
end

function CameraController.Destroy()
	CameraController.UnbindCharacter()
	bag.Clean()
	isStarted = false
end

return table.freeze(CameraController)
]==] },
{ Number = 37, Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers/AnimationController", Source = [==[
--!strict
-- AnimationController: plays optional custom animations.
-- With empty settings in MovementConfig.Animations nothing is loaded, and the
-- normal Roblox R15 animations keep playing.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local CharacterUtils = require(Shared.Utilities.CharacterUtils)
local Cleanup = require(Shared.Utilities.Cleanup)
local MathUtils = require(Shared.Utilities.MathUtils)
local MovementConfig = require(Shared.Config.MovementConfig)
local MovementTypes = require(Shared.Types.MovementTypes)
local SharedTypes = require(Shared.Types.SharedTypes)

local MovementController = require(script.Parent.MovementController)

type CharacterContext = SharedTypes.CharacterContext
type MovementActionEvent = MovementTypes.MovementActionEvent
type MovementStateName = MovementTypes.MovementStateName

type AnimationName =
	"Sprint"
	| "DoubleJump"
	| "DashForward"
	| "DashBackward"
	| "DashLeft"
	| "DashRight"
	| "WallRunLeft"
	| "WallRunRight"
	| "WallJump"
	| "TreeHop"

local FADE_IN = 0.1
local FADE_OUT = 0.15

local assetIds: { [AnimationName]: string } = {
	Sprint = MovementConfig.Animations.Sprint,
	DoubleJump = MovementConfig.Animations.DoubleJump,
	DashForward = MovementConfig.Animations.DashForward,
	DashBackward = MovementConfig.Animations.DashBackward,
	DashLeft = MovementConfig.Animations.DashLeft,
	DashRight = MovementConfig.Animations.DashRight,
	WallRunLeft = MovementConfig.Animations.WallRunLeft,
	WallRunRight = MovementConfig.Animations.WallRunRight,
	WallJump = MovementConfig.Animations.WallJump,
	TreeHop = MovementConfig.Animations.TreeHop,
}

local AnimationController = {}

local bag = Cleanup.CreateBag()
local isStarted = false
local context: CharacterContext? = nil
-- Tracks of the current character. Each animation is loaded at most once.
local tracks: { [AnimationName]: AnimationTrack } = {}
local loopingName: AnimationName? = nil

local function loadTrack(
	animator: Animator,
	name: AnimationName,
	assetId: string,
	priority: Enum.AnimationPriority,
	isLooped: boolean
)
	local animation = Instance.new("Animation")
	animation.Name = "HH_" .. name
	animation.AnimationId = assetId
	local success, result = pcall(function(): AnimationTrack
		return animator:LoadAnimation(animation)
	end)
	animation:Destroy()
	if not success then
		warn(string.format("[HuntersHorizon] The %s animation could not be loaded: %s", name, tostring(result)))
		return
	end
	result.Priority = priority
	result.Looped = isLooped
	tracks[name] = result
end

local function play(name: AnimationName)
	local track: AnimationTrack? = tracks[name]
	if track ~= nil then
		track:Play(FADE_IN)
	end
end

local function stop(name: AnimationName)
	local track: AnimationTrack? = tracks[name]
	if track ~= nil and track.IsPlaying then
		track:Stop(FADE_OUT)
	end
end

local function setLooping(name: AnimationName?)
	if name == loopingName then
		return
	end
	if loopingName ~= nil then
		stop(loopingName)
	end
	loopingName = name
	if name ~= nil then
		play(name)
	end
end

-- Chooses the dash animation relative to where the character is facing.
local function getDashAnimation(direction: Vector3): AnimationName
	if context == nil then
		return "DashForward"
	end
	local frame = context.RootPart.CFrame
	local forward = MathUtils.FlatUnit(frame.LookVector, -Vector3.zAxis)
	local forwardAmount = direction:Dot(forward)
	local rightAmount = direction:Dot(forward:Cross(Vector3.yAxis))
	if math.abs(forwardAmount) >= math.abs(rightAmount) then
		return if forwardAmount >= 0 then "DashForward" else "DashBackward"
	end
	return if rightAmount >= 0 then "DashRight" else "DashLeft"
end

local function onActionStarted(event: MovementActionEvent)
	if event.Action == "GroundDash" or event.Action == "AirDash" then
		play(getDashAnimation(event.Direction))
	elseif event.Action == "DoubleJump" then
		play("DoubleJump")
	elseif event.Action == "WallJump" then
		play("WallJump")
	elseif event.Action == "TreeHop" then
		play("TreeHop")
	end
end

local function onStateChanged(state: MovementStateName)
	if state == "Sprinting" then
		setLooping("Sprint")
	elseif state == "WallRunning" then
		setLooping(if MovementController.GetWallRunSide() == "Left" then "WallRunLeft" else "WallRunRight")
	else
		setLooping(nil)
	end
end

function AnimationController.Start()
	if isStarted then
		return
	end
	isStarted = true
	bag.AddSignalConnection(MovementController.ActionStarted.Connect(onActionStarted))
	bag.AddSignalConnection(MovementController.StateChanged.Connect(onStateChanged))
end

function AnimationController.BindCharacter(newContext: CharacterContext)
	AnimationController.UnbindCharacter()
	context = newContext

	-- The Animator is only needed when at least one animation is set.
	local hasAnimations = false
	for _, value in assetIds do
		if CharacterUtils.ParseAssetId(value) ~= nil then
			hasAnimations = true
		end
	end
	if not hasAnimations then
		return
	end
	local animator = newContext.Humanoid:WaitForChild("Animator", 5)
	if animator == nil or not animator:IsA("Animator") or context ~= newContext then
		return
	end

	for name: AnimationName, value in assetIds do
		local assetId = CharacterUtils.ParseAssetId(value)
		if assetId ~= nil then
			local isLooped = name == "Sprint" or name == "WallRunLeft" or name == "WallRunRight"
			local priority = if isLooped then Enum.AnimationPriority.Movement else Enum.AnimationPriority.Action
			loadTrack(animator, name, assetId, priority, isLooped)
		end
	end
end

function AnimationController.UnbindCharacter()
	for _, track in tracks do
		track:Stop(0)
		track:Destroy()
	end
	table.clear(tracks)
	loopingName = nil
	context = nil
end

function AnimationController.Destroy()
	AnimationController.UnbindCharacter()
	bag.Clean()
	isStarted = false
end

return table.freeze(AnimationController)
]==] },
{ Number = 38, Class = "ModuleScript", Path = "StarterPlayer/StarterPlayerScripts/HuntersHorizon/Controllers/EffectsController", Source = [==[
--!strict
-- EffectsController: light movement effects made of trails, beams and
-- particles. It creates no visible parts: the only part is an invisible
-- anchor that holds the beam attachments.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local CharacterUtils = require(Shared.Utilities.CharacterUtils)
local Cleanup = require(Shared.Utilities.Cleanup)
local HUDConfig = require(Shared.Config.HUDConfig)
local MathUtils = require(Shared.Utilities.MathUtils)
local MovementConfig = require(Shared.Config.MovementConfig)
local MovementTypes = require(Shared.Types.MovementTypes)
local SharedTypes = require(Shared.Types.SharedTypes)

local MovementController = require(script.Parent.MovementController)

type CharacterContext = SharedTypes.CharacterContext
type CleanupBag = SharedTypes.CleanupBag
type MovementActionEvent = MovementTypes.MovementActionEvent

-- A ring made of four curved beams. Rings are reused, never recreated.
type Ring = {
	Attachments: { Attachment },
	Beams: { Beam },
	Center: Vector3,
	Radius: number,
	Duration: number,
	Elapsed: number,
	IsActive: boolean,
}

type CharacterEffects = {
	Context: CharacterContext,
	Bag: CleanupBag,
	Trail: Trail,
	Burst: ParticleEmitter,
	Streaks: ParticleEmitter,
	StreakAttachment: Attachment,
	Sounds: { [string]: Sound },
}

local RING_COUNT = 3
-- Bezier handle length for a quarter circle with radius 1.
local QUARTER_CIRCLE_HANDLE = 0.5523

local EffectsController = {}

local bag = Cleanup.CreateBag()
local isStarted = false
local rings: { Ring } = {}
local nextRing = 1
local effects: CharacterEffects? = nil
local trailTime = 0
local wasTreeHopping = false

local function isEnabled(): boolean
	return HUDConfig.Effects.EnableMovementEffects
end

local function createRing(anchor: BasePart): Ring
	local attachments: { Attachment } = {}
	local beams: { Beam } = {}
	for index = 1, 4 do
		local attachment = Instance.new("Attachment")
		attachment.Name = "RingPoint" .. index
		attachment.Parent = anchor
		attachments[index] = attachment
	end
	for index = 1, 4 do
		local beam = Instance.new("Beam")
		beam.Name = "RingBeam" .. index
		beam.Attachment0 = attachments[index]
		beam.Attachment1 = attachments[index % 4 + 1]
		beam.FaceCamera = true
		beam.Segments = 8
		beam.LightEmission = 0.6
		beam.LightInfluence = 0
		beam.Enabled = false
		beam.Parent = anchor
		beams[index] = beam
	end
	return {
		Attachments = attachments,
		Beams = beams,
		Center = Vector3.zero,
		Radius = 0,
		Duration = 1,
		Elapsed = 0,
		IsActive = false,
	}
end

local function playRing(center: Vector3, radius: number, duration: number, color: Color3)
	if not isEnabled() or HUDConfig.Effects.ReducedEffects or #rings == 0 then
		return
	end
	local ring = rings[nextRing]
	nextRing = nextRing % #rings + 1
	ring.Center = center
	ring.Radius = radius
	ring.Duration = duration
	ring.Elapsed = 0
	ring.IsActive = true
	for _, beam in ring.Beams do
		beam.Color = ColorSequence.new(color)
	end
end

local function updateRing(ring: Ring, deltaTime: number)
	if not ring.IsActive then
		return
	end
	ring.Elapsed += deltaTime
	local progress = MathUtils.Clamp01(ring.Elapsed / ring.Duration)
	local isVisible = progress < 1
	-- Fast at first, then slower.
	local radius = ring.Radius * (1 - (1 - progress) ^ 2)
	for index, attachment in ring.Attachments do
		local angle = (index - 1) * math.pi / 2
		local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
		attachment.WorldCFrame = CFrame.fromMatrix(ring.Center + outward * radius, tangent, Vector3.yAxis)
	end
	local handle = radius * QUARTER_CIRCLE_HANDLE
	local width = 0.45 * (1 - progress)
	for _, beam in ring.Beams do
		beam.CurveSize0 = handle
		beam.CurveSize1 = handle
		beam.Width0 = width
		beam.Width1 = width
		beam.Transparency = NumberSequence.new(0.25 + 0.75 * progress)
		beam.Enabled = isVisible
	end
	ring.IsActive = isVisible
end

local function startTrail(duration: number, color: Color3)
	local current = effects
	if current == nil or not isEnabled() then
		return
	end
	current.Trail.Color = ColorSequence.new(color, HUDConfig.Colors.PrimaryText)
	current.Trail.Enabled = true
	trailTime = if HUDConfig.Effects.ReducedEffects then duration * 0.5 else duration
end

local function playSound(name: string)
	local current = effects
	if current == nil then
		return
	end
	local sound: Sound? = current.Sounds[name]
	if sound ~= nil then
		sound:Play()
	end
end

local function getFeetPosition(context: CharacterContext): Vector3
	local rootHeight = CharacterUtils.GetRootHeight(context.Humanoid, context.RootPart)
	return context.RootPart.Position - Vector3.yAxis * (rootHeight - 0.3)
end

local function onActionStarted(event: MovementActionEvent)
	local current = effects
	if current == nil then
		return
	end
	local colors = HUDConfig.Colors
	if event.Action == "GroundDash" or event.Action == "AirDash" then
		startTrail(event.Duration, colors.GoldAccent)
		playSound("Dash")
	elseif event.Action == "DoubleJump" then
		playRing(getFeetPosition(current.Context), 4, 0.35, colors.PrimaryText)
		if isEnabled() and not HUDConfig.Effects.ReducedEffects then
			current.Burst:Emit(8)
		end
		playSound("DoubleJump")
	elseif event.Action == "WallJump" then
		startTrail(0.2, colors.PrimaryText)
		playSound("WallJump")
	elseif event.Action == "TreeHop" then
		startTrail(event.Duration, colors.StaminaHighlight)
		playSound("TreeHop")
	end
end

local function onHeartbeat(deltaTime: number)
	for _, ring in rings do
		updateRing(ring, deltaTime)
	end
	local current = effects
	if current == nil then
		return
	end
	if trailTime > 0 then
		trailTime -= deltaTime
		if trailTime <= 0 then
			current.Trail.Enabled = false
		end
	end

	local state = MovementController.GetMovementState()
	local contact = MovementController.GetWallContactPosition()
	local showStreaks = contact ~= nil and isEnabled() and not HUDConfig.Effects.ReducedEffects
	if contact ~= nil and showStreaks then
		current.StreakAttachment.WorldPosition = contact - Vector3.yAxis * 1.5
	end
	if current.Streaks.Enabled ~= showStreaks then
		current.Streaks.Enabled = showStreaks
	end

	-- A small ring marks the landing after a tree-hop.
	local isTreeHopping = state == "TreeHopping"
	if wasTreeHopping and not isTreeHopping and state ~= "Dead" then
		playRing(getFeetPosition(current.Context), 2.5, 0.3, HUDConfig.Colors.GoldAccent)
	end
	wasTreeHopping = isTreeHopping
end

function EffectsController.Start()
	if isStarted then
		return
	end
	isStarted = true

	local anchor = Instance.new("Part")
	anchor.Name = "HH_EffectAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanTouch = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	local runtime = Workspace:FindFirstChild("Runtime")
	local folder = if runtime ~= nil then runtime:FindFirstChild("VisualEffects") else nil
	anchor.Parent = folder or Workspace
	bag.AddInstance(anchor)

	for index = 1, RING_COUNT do
		rings[index] = createRing(anchor)
	end
	bag.AddSignalConnection(MovementController.ActionStarted.Connect(onActionStarted))
	bag.AddConnection(RunService.Heartbeat:Connect(onHeartbeat))
end

local function createParticles(parent: Instance, name: string): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name
	emitter.Enabled = false
	emitter.LightEmission = 0.5
	emitter.LightInfluence = 0
	emitter.Color = ColorSequence.new(HUDConfig.Colors.PrimaryText)
	emitter.Transparency = NumberSequence.new(0.3, 1)
	emitter.Parent = parent
	return emitter
end

function EffectsController.BindCharacter(context: CharacterContext)
	EffectsController.UnbindCharacter()
	local rootPart = context.RootPart
	local characterBag = Cleanup.CreateBag()

	local function addAttachment(name: string, position: Vector3): Attachment
		local attachment = Instance.new("Attachment")
		attachment.Name = name
		attachment.Position = position
		attachment.Parent = rootPart
		characterBag.AddInstance(attachment)
		return attachment
	end

	local trail = Instance.new("Trail")
	trail.Name = "HH_Trail"
	trail.Attachment0 = addAttachment("HH_TrailTop", Vector3.new(0, 1, 0))
	trail.Attachment1 = addAttachment("HH_TrailBottom", Vector3.new(0, -1.2, 0))
	trail.FaceCamera = true
	trail.Lifetime = if HUDConfig.Effects.ReducedEffects then 0.12 else 0.25
	trail.LightEmission = 0.6
	trail.LightInfluence = 0
	trail.Transparency = NumberSequence.new(0.45, 1)
	trail.WidthScale = NumberSequence.new(1, 0.1)
	trail.Enabled = false
	trail.Parent = rootPart
	characterBag.AddInstance(trail)

	local burst = createParticles(addAttachment("HH_BurstPoint", Vector3.new(0, -2, 0)), "HH_JumpBurst")
	burst.Speed = NumberRange.new(8, 14)
	burst.SpreadAngle = Vector2.new(25, 25)
	burst.Lifetime = NumberRange.new(0.2, 0.35)
	burst.Size = NumberSequence.new(0.35, 0)

	local streakAttachment = addAttachment("HH_StreakPoint", Vector3.zero)
	local streaks = createParticles(streakAttachment, "HH_WallStreaks")
	streaks.Rate = 28
	streaks.Speed = NumberRange.new(2, 5)
	streaks.SpreadAngle = Vector2.new(40, 40)
	streaks.Lifetime = NumberRange.new(0.15, 0.3)
	streaks.Size = NumberSequence.new(0.25, 0)

	-- Sounds exist only when an asset was entered in MovementConfig.Sounds.
	local sounds: { [string]: Sound } = {}
	local soundIds: { [string]: string } = {
		DoubleJump = MovementConfig.Sounds.DoubleJump,
		Dash = MovementConfig.Sounds.Dash,
		WallJump = MovementConfig.Sounds.WallJump,
		TreeHop = MovementConfig.Sounds.TreeHop,
	}
	for name, value in soundIds do
		local assetId = CharacterUtils.ParseAssetId(value)
		if assetId ~= nil then
			local sound = Instance.new("Sound")
			sound.Name = "HH_" .. name
			sound.SoundId = assetId
			sound.Volume = 0.5
			sound.Parent = rootPart
			characterBag.AddInstance(sound)
			sounds[name] = sound
		end
	end

	effects = {
		Context = context,
		Bag = characterBag,
		Trail = trail,
		Burst = burst,
		Streaks = streaks,
		StreakAttachment = streakAttachment,
		Sounds = sounds,
	}
end

function EffectsController.UnbindCharacter()
	local current = effects
	effects = nil
	trailTime = 0
	wasTreeHopping = false
	if current ~= nil then
		current.Bag.Clean()
	end
end

function EffectsController.Destroy()
	EffectsController.UnbindCharacter()
	bag.Clean()
	table.clear(rings)
	isStarted = false
end

return table.freeze(EffectsController)
]==] },
}

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local RunService = game:GetService("RunService")
local ScriptEditorService = game:GetService("ScriptEditorService")

if RunService:IsRunning() then
	error("Stop the game first (Shift + F5). The installer works only in Edit mode.", 0)
end

--[[ Returns the child with this name and class, and a child that blocks the name. ]]
local function find(parent, name, class)
	local match, blocker, count = nil, nil, 0
	for _, child in parent:GetChildren() do
		if child.Name == name then
			if child.ClassName == class then
				match = match or child
				count += 1
			else
				blocker = child
			end
		end
	end
	return match, blocker, count
end

--[[ Walks to the parent of a path. Missing folders are created if `create` is set. ]]
local function getParent(path, create)
	local parts = string.split(path, "/")
	local current = game:GetService(parts[1])
	for index = 2, #parts - 1 do
		local child = current:FindFirstChildOfClass("StarterPlayerScripts")
		if parts[index] ~= "StarterPlayerScripts" then
			child = find(current, parts[index], "Folder")
		end
		if child == nil and create then
			child = Instance.new("Folder")
			child.Name = parts[index]
			child.Parent = current
		end
		if child == nil then
			return nil, parts[#parts]
		end
		current = child
	end
	return current, parts[#parts]
end

local wanted = {}
for _, path in FOLDERS do
	table.insert(wanted, { Class = "Folder", Path = path })
end
for _, entry in OTHERS do
	table.insert(wanted, entry)
end
for _, entry in SCRIPTS do
	table.insert(wanted, entry)
end

--[[ 1. Look for conflicts before anything is changed. ]]
local conflicts = {}
for _, entry in wanted do
	local parent, name = getParent(entry.Path, false)
	if parent ~= nil then
		local match, blocker, count = find(parent, name, entry.Class)
		if match == nil and blocker ~= nil then
			table.insert(conflicts, string.format("%s is a %s, but a %s is needed. Rename or delete it.", blocker:GetFullName(), blocker.ClassName, entry.Class))
		elseif count > 1 then
			table.insert(conflicts, string.format("%s exists %d times. Keep only one.", match:GetFullName(), count))
		end
	end
end
if #conflicts > 0 then
	error("Package " .. PACKAGE .. " was NOT installed. Nothing was changed. Please fix:\n- " .. table.concat(conflicts, "\n- "), 0)
end

local DEFAULTS = {
	[""] = true,
	['print("Hello world!")'] = true,
	["local module = {}\n\nreturn module"] = true,
}
local function normalize(source)
	return (string.gsub(string.gsub(source, "\r\n", "\n"), "%s+$", ""))
end

local created, updated, unchanged, kept = 0, 0, 0, {}

local function installScript(entry)
	local parent, name = getParent(entry.Path, true)
	local target = find(parent, name, entry.Class)
	if target == nil then
		target = Instance.new(entry.Class)
		target.Name = name
		if target:IsA("BaseScript") then
			target.Enabled = false
		end
		target.Source = entry.Source
		target.Parent = parent
		created += 1
		return
	end
	local current = normalize(target.Source)
	if current == normalize(entry.Source) then
		unchanged += 1
		return
	end
	if not DEFAULTS[current] and not OVERWRITE_EXISTING then
		table.insert(kept, target:GetFullName())
		return
	end
	if target:IsA("BaseScript") then
		target.Enabled = false
	end
	ScriptEditorService:UpdateSourceAsync(target, function()
		return entry.Source
	end)
	updated += 1
end

--[[ 2. Install. One Undo (Ctrl + Z) removes everything again. ]]
local recording = ChangeHistoryService:TryBeginRecording("HuntersHorizonPackage" .. PACKAGE, "Hunter's Horizon package " .. PACKAGE)
local ok, message = pcall(function()
	for _, path in FOLDERS do
		getParent(path .. "/", true)
	end
	for _, entry in OTHERS do
		local parent, name = getParent(entry.Path, true)
		if find(parent, name, entry.Class) == nil then
			local instance = Instance.new(entry.Class)
			instance.Name = name
			instance.Parent = parent
		end
	end
	for _, entry in SCRIPTS do
		installScript(entry)
	end
end)
if recording ~= nil then
	local operation = if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel
	ChangeHistoryService:FinishRecording(recording, operation)
end
if not ok then
	error("Package " .. PACKAGE .. " failed and was undone: " .. tostring(message), 0)
end

--[[ 3. Report. ]]
print(string.format("[Hunter's Horizon] Package %s: %d scripts created, %d updated, %d already up to date.", PACKAGE, created, updated, unchanged))
if #kept > 0 then
	warn("[Hunter's Horizon] These scripts contain other code and were NOT changed:\n- " .. table.concat(kept, "\n- ")
		.. "\nTo replace them, write OVERWRITE_EXISTING = true at the top of the package and run it again.")
end
print("[Hunter's Horizon] Next: " .. NEXT_STEP)
return true
