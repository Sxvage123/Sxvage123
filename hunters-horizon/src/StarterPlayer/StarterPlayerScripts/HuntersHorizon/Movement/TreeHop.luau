--!strict
-- TreeHop: finds the best branch in view and flies there on a real ballistic
-- arc. The arc is calculated from Workspace.Gravity before take-off.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local CharacterUtils = require(Shared.Utilities.CharacterUtils)
local Cleanup = require(Shared.Utilities.Cleanup)
local CooldownUtils = require(Shared.Utilities.CooldownUtils)
local MathUtils = require(Shared.Utilities.MathUtils)
local MovementConfig = require(Shared.Config.MovementConfig)
local MovementTypes = require(Shared.Types.MovementTypes)
local RaycastUtils = require(Shared.Utilities.RaycastUtils)
local SharedTypes = require(Shared.Types.SharedTypes)
local TagNames = require(Shared.Constants.TagNames)

type CharacterContext = SharedTypes.CharacterContext
type Reason = MovementTypes.Reason
type TreeHopPlan = MovementTypes.TreeHopPlan
type TreeHopResult = MovementTypes.TreeHopResult

export type TreeHopExit = "Landed" | "Obstructed" | "NodeLost"

type Binding = {
	Context: CharacterContext,
	Params: RaycastParams,
	Constraint: LinearVelocity,
}

type HopSession = {
	Plan: TreeHopPlan,
	Origin: Vector3,
	Elapsed: number,
	HasLanded: boolean,
}

type ScoredNode = { Node: Attachment, Score: number }

local TreeHop = {}

local config = MovementConfig.TreeHop
local COOLDOWN_KEY = "TreeHop"

local bag = Cleanup.CreateBag()
local nodes: { [Attachment]: boolean } = {}
local binding: Binding? = nil
local session: HopSession? = nil
local cooldowns = CooldownUtils.CreateTracker()
local chainCount = 0
local lastHopEndedAt = -math.huge
local candidate: Attachment? = nil
local isStarted = false

-- Keeps a list of streamed-in nodes, so the world is never searched.
function TreeHop.Start()
	if isStarted then
		return
	end
	isStarted = true
	local function addNode(instance: Instance)
		if instance:IsA("Attachment") then
			nodes[instance] = true
		end
	end
	local function removeNode(instance: Instance)
		if instance:IsA("Attachment") then
			nodes[instance] = nil
			if candidate == instance then
				candidate = nil
			end
		end
	end
	bag.AddConnection(CollectionService:GetInstanceAddedSignal(TagNames.TreeHopNode):Connect(addNode))
	bag.AddConnection(CollectionService:GetInstanceRemovedSignal(TagNames.TreeHopNode):Connect(removeNode))
	for _, instance in CollectionService:GetTagged(TagNames.TreeHopNode) do
		addNode(instance)
	end
end

function TreeHop.Destroy()
	bag.Clean()
	table.clear(nodes)
	candidate = nil
	isStarted = false
end

function TreeHop.BindCharacter(context: CharacterContext, params: RaycastParams)
	local attachment = Instance.new("Attachment")
	attachment.Name = "HH_TreeHopAttachment"
	attachment.Parent = context.RootPart
	context.Cleanup.AddInstance(attachment)

	local velocity = Instance.new("LinearVelocity")
	velocity.Name = "HH_TreeHopVelocity"
	velocity.Attachment0 = attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.ForceLimitsEnabled = false
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	velocity.Enabled = false
	velocity.Parent = context.RootPart
	context.Cleanup.AddInstance(velocity)

	binding = { Context = context, Params = params, Constraint = velocity }
	cooldowns.ClearAll()
	chainCount = 0
	lastHopEndedAt = -math.huge
end

function TreeHop.UnbindCharacter()
	TreeHop.Stop(false)
	cooldowns.ClearAll()
	candidate = nil
	binding = nil
end

function TreeHop.IsActive(): boolean
	return session ~= nil
end

-- The best reachable branch from the latest scan, or nil.
function TreeHop.GetCandidate(): Attachment?
	return candidate
end

function TreeHop.ClearCandidate()
	candidate = nil
end

function TreeHop.GetTravelDirection(): Vector3?
	local active = session
	if active == nil then
		return nil
	end
	return MathUtils.FlatUnit(active.Plan.LaunchVelocity, -Vector3.zAxis)
end

function TreeHop.GetBlocker(): Reason?
	if not config.Enabled then
		return "Disabled"
	end
	local now = os.clock()
	if session ~= nil or not cooldowns.IsReady(COOLDOWN_KEY, now) then
		return "Cooldown"
	end
	if chainCount >= config.MaximumChainCount and now - lastHopEndedAt < config.ChainResetTime then
		return "ChainLimit"
	end
	return nil
end

local function planHop(bound: Binding, node: Attachment): TreeHopResult
	local rootPart = bound.Context.RootPart
	local rootHeight = CharacterUtils.GetRootHeight(bound.Context.Humanoid, rootPart)
	return RaycastUtils.PlanTreeHop(rootPart, rootHeight, node, 0, 1, bound.Params)
end

-- Cheap checks and scoring. Returns nil when the node cannot be used.
local function scoreNode(bound: Binding, camera: Camera, node: Attachment, now: number): number?
	if not RaycastUtils.IsValidNode(node) or not cooldowns.IsReady(node, now) then
		return nil
	end
	local nodePosition = node.WorldPosition
	local rootPart = bound.Context.RootPart
	local offset = nodePosition - rootPart.Position
	local distance = offset.Magnitude
	if distance > config.MaximumDetectionDistance + 5 or distance < config.MinimumDetectionDistance then
		return nil
	end
	local cameraFrame = camera.CFrame
	if MathUtils.AngleBetweenDegrees(cameraFrame.LookVector, nodePosition - cameraFrame.Position) > config.TargetConeDegrees then
		return nil
	end
	local viewportPoint, isOnScreen = camera:WorldToViewportPoint(nodePosition)
	if not isOnScreen or viewportPoint.Z <= 0 then
		return nil
	end
	-- The branch itself may hide the landing point when seen from below.
	local headPosition = rootPart.Position + Vector3.yAxis * rootPart.Size.Y * 0.75
	if not RaycastUtils.HasLineOfSight(headPosition, nodePosition + Vector3.yAxis * 0.5, node.Parent, bound.Params) then
		return nil
	end

	local center = camera.ViewportSize / 2
	local screenOffset = (Vector2.new(viewportPoint.X, viewportPoint.Y) - center).Magnitude
	local screenScore = 1 - MathUtils.Clamp01(screenOffset / math.max(center.Magnitude, 1))
	local distanceScore = 1 - MathUtils.Clamp01(distance / config.MaximumDetectionDistance)
	local facing = MathUtils.FlatUnit(rootPart.CFrame.LookVector, -Vector3.zAxis)
	local facingScore = (facing:Dot(MathUtils.FlatUnit(offset, facing)) + 1) / 2
	return screenScore * config.ScreenCenterWeight
		+ distanceScore * config.DistanceWeight
		+ facingScore * config.FacingWeight
end

-- Picks the best branch. Only the highest-scoring few get a full arc check.
function TreeHop.Scan(camera: Camera)
	candidate = nil
	local bound = binding
	if bound == nil then
		return
	end
	local now = os.clock()
	local scored: { ScoredNode } = {}
	for node in nodes do
		local score = scoreNode(bound, camera, node, now)
		if score ~= nil then
			table.insert(scored, { Node = node, Score = score })
		end
	end
	table.sort(scored, function(a: ScoredNode, b: ScoredNode): boolean
		return a.Score > b.Score
	end)
	for index = 1, math.min(#scored, config.PathChecksPerScan) do
		local node = scored[index].Node
		if planHop(bound, node).Plan ~= nil then
			candidate = node
			return
		end
	end
end

-- Takes off toward a node. Returns the plan, or nil when it became invalid.
function TreeHop.Begin(node: Attachment): TreeHopPlan?
	local bound = binding
	if bound == nil then
		return nil
	end
	local plan = planHop(bound, node).Plan
	if plan == nil then
		return nil
	end
	local now = os.clock()
	if now - lastHopEndedAt >= config.ChainResetTime then
		chainCount = 0
	end
	chainCount += 1
	cooldowns.Start(COOLDOWN_KEY, config.Cooldown, now)
	cooldowns.Start(node, config.ChainResetTime, now)
	candidate = nil

	session = { Plan = plan, Origin = bound.Context.RootPart.Position, Elapsed = 0, HasLanded = false }
	bound.Context.Humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	return plan
end

-- Runs before every physics step. Returns why the hop ended, or nil.
function TreeHop.Step(deltaTime: number): TreeHopExit?
	local active = session
	local bound = binding
	if active == nil or bound == nil then
		return nil
	end
	local plan = active.Plan
	if active.Elapsed >= plan.TravelTime then
		active.HasLanded = true
		return "Landed"
	end
	-- The branch may be destroyed or streamed out during the flight.
	if not RaycastUtils.IsValidNode(plan.Node) then
		return "NodeLost"
	end

	local rootPart = bound.Context.RootPart
	local position = rootPart.Position
	local gravity = Workspace.Gravity
	local expected = MathUtils.GetArcPosition(active.Origin, plan.LaunchVelocity, gravity, active.Elapsed)
	if (position - expected).Magnitude > config.MaximumDeviation then
		return "Obstructed"
	end

	-- Aim at the point on the arc that belongs to the end of this step. The
	-- path is therefore the same at every frame rate.
	local nextElapsed = math.min(active.Elapsed + deltaTime, plan.TravelTime)
	local nextPosition = MathUtils.GetArcPosition(active.Origin, plan.LaunchVelocity, gravity, nextElapsed)
	local movement = nextPosition - position
	local rootHeight = CharacterUtils.GetRootHeight(bound.Context.Humanoid, rootPart)
	if not RaycastUtils.IsPathClear(position, movement, rootPart, rootHeight, 0.9, bound.Params) then
		return "Obstructed"
	end
	active.Elapsed += deltaTime
	bound.Constraint.VectorVelocity = movement / math.max(deltaTime, 1e-3)
	bound.Constraint.Enabled = true
	return nil
end

-- Ends the hop. After a landing, a little forward momentum remains.
function TreeHop.Stop(hasLanded: boolean)
	local active = session
	session = nil
	local bound = binding
	if bound == nil then
		return
	end
	bound.Constraint.Enabled = false
	if active == nil then
		return
	end
	lastHopEndedAt = os.clock()
	local rootPart = bound.Context.RootPart
	local velocity = rootPart.AssemblyLinearVelocity
	local horizontal = MathUtils.Flatten(velocity) * config.LandingMomentumMultiplier
	local vertical = if hasLanded then math.min(velocity.Y, 0) * 0.25 else math.min(velocity.Y, 0)
	rootPart.AssemblyLinearVelocity = horizontal + Vector3.yAxis * vertical
end

-- The server refused the hop. The chain and cooldown are given back.
function TreeHop.Rollback(node: Attachment?, reason: Reason)
	TreeHop.Stop(false)
	if reason == "ChainLimit" then
		chainCount = config.MaximumChainCount
	else
		chainCount = math.max(0, chainCount - 1)
	end
	if node ~= nil and reason ~= "Cooldown" then
		cooldowns.Clear(node)
	end
end

return table.freeze(TreeHop)
