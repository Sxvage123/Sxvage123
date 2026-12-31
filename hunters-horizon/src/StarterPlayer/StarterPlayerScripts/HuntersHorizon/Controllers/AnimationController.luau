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
