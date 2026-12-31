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
