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
