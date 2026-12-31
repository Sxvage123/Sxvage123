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
