--!strict
-- Shows a new player the way: a big bouncing arrow over the food, and arrows on the floor from their
-- feet to wherever they should go. When the countertop opens, the camera takes a quick look at it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BlobView = require(script.Parent.BlobView)
local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local Cutscene = require(script.Parent.Cutscene)
local Economy = require(ReplicatedStorage.Shared.Logic.Economy)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GiantView = require(script.Parent.GiantView)
local Guide = require(script.Parent.Parent.Guide)
local Interaction = require(script.Parent.Parent.Interaction)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Pool = require(script.Parent.Pool)
local Rig = require(ReplicatedStorage.Shared.Models.Rig)
local Route = require(ReplicatedStorage.Shared.Logic.Route)
local State = require(script.Parent.Parent.State)

local GuideView = {}

local Settings, PenSettings = ClientConfig.Guide, ClientConfig.Pens

local arrow: Rig.Rig?
local beacon: Highlight?
local chevrons: { Rig.Rig } = {}
local panUntil = 0

-- While he is awake only one arrow counts: the one over the nearest hiding spot.
local function goalNow(viewer: Vector3?): Guide.Goal?
	local isHunted = State.giant.Phase == "Awake" and viewer and LayoutConfig.isInside(viewer)
	return if isHunted then nil else Guide.goal
end

local function moveArrow(now: number)
	local rig, viewer = arrow, Interaction.myPosition()
	local goal = goalNow(viewer)
	if not rig then
		return
	end
	if not goal or goal.Kind ~= "Food" or not viewer or Cutscene.eye then
		rig:show(nil)
		return
	end
	local far = math.min(1, (goal.At - viewer).Magnitude / Settings.ArrowFarStuds)
	local size = Settings.ArrowNear + (Settings.ArrowFar - Settings.ArrowNear) * far
	local hop = math.abs(math.sin(now * PenSettings.ArrowSpeed)) * PenSettings.ArrowHop * size
	-- Always seen from its broad side.
	local flat = Vector3.new(viewer.X, goal.At.Y, viewer.Z)
	local facing = if (flat - goal.At).Magnitude > 0.5 then CFrame.lookAt(goal.At, flat) else CFrame.new(goal.At)
	rig:place(facing + Vector3.new(0, Settings.ArrowOver * size + hop, 0), size)
	rig:show(Pool.folder())
end

local function moveChevrons(now: number)
	local goal, path = goalNow(Interaction.myPosition()), Guide.path
	local pen = State.myPen()
	local color = if goal and goal.Kind == "Home" and pen then PenSettings.Colors[pen] else PenSettings.ArrowColor
	local length = if goal then Route.length(path) else 0
	-- Stop short of food, but lead right up to the bowl.
	local stop = if goal and goal.Kind == "Food" then Settings.ChevronStopBefore else 0
	local last = math.min(length - stop, Settings.ChevronFrom + Settings.Chevrons * Settings.ChevronGap)
	for index, rig in chevrons do
		local along = Settings.ChevronFrom + (index - 1) * Settings.ChevronGap + now * Settings.ChevronSpeed % Settings.ChevronGap
		local spot, way = nil :: Vector3?, nil :: Vector3?
		if goal and along < last then
			spot, way = Route.along(path, along)
		end
		local ground = if spot then LayoutConfig.groundUnder(spot + Vector3.new(0, 2, 0)) else nil
		if not ground or not way then
			rig:show(nil)
			continue
		end
		-- They grow in front of the feet and shrink away at the end.
		local size = math.clamp(math.min(along - Settings.ChevronFrom, last - along) / 3, 0.05, 1)
		local up = ground.UpVector
		local ahead = way - up * way:Dot(up)
		if ahead.Magnitude < 0.05 then
			rig:show(nil)
			continue
		end
		rig:place(CFrame.lookAlong(ground.Position + up * 0.16, ahead.Unit, up), size * Settings.ChevronScale)
		rig:tint(color)
		rig:show(Pool.folder())
	end
end

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- "This is your blob, and it is hungry. The food is over there."
local function hello(pen: number)
	local place = LayoutConfig.penFrame(LayoutConfig.Pens[pen])
	local patience = os.clock() + Settings.HelloPatienceSeconds
	local function isHome(): boolean
		local here = Interaction.myPosition()
		return here ~= nil and (here - place.Position).Magnitude < LayoutConfig.PenDistance / 2
	end
	-- Their avatar and the blob have to be there first.
	while not (isHome() and BlobView.isReady(pen)) do
		task.wait(0.1)
		if os.clock() > patience then
			return
		end
	end
	if not Guide.isFirstTrip() then
		return
	end
	local start = Interaction.myPosition() or place.Position
	local close = CFrame.lookAt(place * Settings.HelloFrom, place * Settings.HelloLook)
	local door = LayoutConfig.Door.Center
	Cutscene.play(Settings.HelloSeconds, Settings.HelloGlideSeconds, function(now)
		local here = Interaction.myPosition() or start
		local way = Vector3.new(door.X - here.X, 0, door.Z - here.Z).Unit
		local behind = CFrame.lookAt(here - way * Settings.HelloBehind + Vector3.new(0, Settings.HelloAbove, 0), here + way * 6)
		if (here - start).Magnitude > Settings.HelloWalkedStuds then
			-- Already running: do not keep them from it.
			return behind, true
		end
		return close:Lerp(behind, smooth((now - Settings.HelloTurnAt) / (Settings.HelloSeconds - Settings.HelloTurnAt - 0.3)))
	end)
end

local function isCalm(): boolean
	return State.giant.Phase ~= "Awake" and GiantView.danger == nil and Interaction.enabled
end

-- A look around the countertop, the first time it opens.
local function pan()
	task.wait(Settings.PanWaitSeconds)
	local patience = os.clock() + Settings.PanPatienceSeconds
	while not isCalm() do
		task.wait(0.25)
		if os.clock() > patience then
			-- The arrows will do.
			return
		end
	end
	local from = CFrame.lookAt(Settings.PanFrom, Settings.PanFromLook)
	local to = CFrame.lookAt(Settings.PanTo, Settings.PanToLook)
	panUntil = os.clock() + Settings.PanSeconds
	Cutscene.play(Settings.PanSeconds, 0, function(now)
		-- Slow at both ends, and it stays for a moment to look at the food.
		return from:Lerp(to, smooth(now / (Settings.PanSeconds * 0.72)))
	end)
end

function GuideView.start()
	Pool.borrow("Arrow", function()
		return true
	end, function(rig)
		rig:tint(PenSettings.ArrowColor)
		arrow = rig
		-- Shines through walls, so it also works from the yard.
		local glow = Instance.new("Highlight")
		glow.Name = "Beacon"
		glow.FillColor = PenSettings.ArrowColor
		glow.FillTransparency = 0.35
		glow.OutlineColor = Color3.new(1, 1, 1)
		glow.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		glow.Adornee = rig.Model
		glow.Parent = Pool.folder()
		beacon = glow
	end)
	for _ = 1, Settings.Chevrons do
		Pool.borrow("Chevron", function()
			return true
		end, function(rig)
			table.insert(chevrons, rig)
		end)
	end
	RunService.PreRender:Connect(function()
		local now = os.clock()
		moveArrow(now)
		moveChevrons(now)
		local isShown = arrow ~= nil and arrow.Model.Parent ~= nil
		if beacon and beacon.Enabled ~= isShown then
			beacon.Enabled = isShown
		end
	end)

	local sizeBefore: number?
	State.meChanged:connect(function()
		local me = State.me :: State.Me
		if not sizeBefore and me.Growth == 0 and Guide.isFirstTrip() then
			task.spawn(hello, me.Pen)
		end
		local size = Economy.sizeFor(me.Growth)
		local isOpen = Economy.isRoomUnlocked(GameConfig.Tutorial.NextRoom, size)
		local wasClosed = sizeBefore ~= nil and not Economy.isRoomUnlocked(GameConfig.Tutorial.NextRoom, sizeBefore)
		sizeBefore = size
		if isOpen and wasClosed and Guide.isOn() then
			pan()
		end
	end)
	State.giantChanged:connect(function()
		if State.giant.Phase == "Awake" and os.clock() < panUntil then
			Cutscene.stop()
		end
	end)
end

return GuideView
