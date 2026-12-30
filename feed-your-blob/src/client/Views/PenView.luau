--!strict
-- The six pens: a fence that gets fancier with every upgrade, a mat and bowl in the pen's own color,
-- a sign with the player's name and up to five trophies. Your own pen has a big arrow over it, and
-- arrows on the path to it.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BlobPose = require(script.Parent.BlobPose)
local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local Guide = require(script.Parent.Parent.Guide)
local Interaction = require(script.Parent.Parent.Interaction)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Pool = require(script.Parent.Pool)
local Rig = require(ReplicatedStorage.Shared.Models.Rig)
local State = require(script.Parent.Parent.State)

local PenView = {}

PenView.TROPHIES = 5

local Settings = ClientConfig.Pens
local LOOKS = 4

type Drawn = {
	Wanted: string?,
	Fence: Rig.Rig?,
	FenceModel: string?,
	Mat: Rig.Rig?,
	Bowl: Rig.Rig?,
	Sign: Rig.Rig?,
	Words: TextLabel?,
	Trophies: { [number]: Rig.Rig },
	Plain: Model?,
	-- While the blob breaks out: "Before" keeps the new trophy a secret, "Smashed" also has no fence.
	Show: string?,
}
local pens: { [number]: Drawn } = {}

local arrow: Rig.Rig?
local pathArrows: { Rig.Rig } = {}

local function put(model: string, cframe: CFrame, use: (Rig.Rig) -> ())
	Pool.borrow(model, function()
		return true
	end, function(rig)
		rig:place(cframe)
		rig.Model.Parent = Pool.folder()
		use(rig)
	end)
end

local function isGray(rig: Rig.Rig): boolean
	for _, part in rig.Parts do
		if CollectionService:HasTag(part, "Placeholder") then
			return true
		end
	end
	return false
end

-- Straight boards in the exact places players bump into. Shown until the real fence is ready.
local function buildPlain(pen: number): Model
	local model = Instance.new("Model")
	model.Name = "PlainPen"
	for _, block in LayoutConfig.penBlocks(LayoutConfig.Pens[pen]) do
		local part = Instance.new("Part")
		part.Name = block.Name
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Material = Enum.Material.SmoothPlastic
		part.Color = ClientConfig.Kitchen.CoreColors.Pen
		part.Size = block.Size
		part.CFrame = block.CFrame
		part.Parent = model
	end
	model.Parent = Pool.folder()
	return model
end

local function addWords(sign: Rig.Rig): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Words"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.MaxDistance = 260
	local label = Instance.new("TextLabel")
	label.Name = "Name"
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.9, 0.78)
	label.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.Text = ""
	local edge = Instance.new("UIStroke")
	edge.Thickness = 5
	edge.Color = Color3.fromRGB(43, 33, 64)
	edge.Parent = label
	label.Parent = gui
	gui.Parent = sign.Parts.Board
	return label
end

function PenView.signText(pen: number): string
	local info = State.pens[pen]
	if not info then
		return Settings.FreeText
	end
	return if pen == State.myPen() then Settings.MyText else info.Name
end

local function look(pen: number): string
	local info = State.pens[pen]
	return `Pen_{math.clamp(info and info.Level or 0, 0, LOOKS - 1)}`
end

local function showFence(pen: number, drawn: Drawn)
	local wanted = look(pen)
	if drawn.Wanted == wanted then
		return
	end
	drawn.Wanted = wanted
	Pool.borrow(wanted, function()
		return drawn.Wanted == wanted
	end, function(rig)
		if isGray(rig) then
			Pool.giveBack(wanted, rig)
			return
		end
		-- What stood here before stays up until this moment.
		if drawn.Fence and drawn.FenceModel then
			Pool.giveBack(drawn.FenceModel, drawn.Fence)
		end
		if drawn.Plain then
			drawn.Plain:Destroy()
			drawn.Plain = nil
		end
		rig:place(LayoutConfig.penFrame(LayoutConfig.Pens[pen]))
		rig.Model.Parent = if drawn.Show == "Smashed" then nil else Pool.folder()
		drawn.Fence, drawn.FenceModel = rig, wanted
	end)
end

local function paint(pen: number)
	local drawn = pens[pen]
	if not drawn then
		return
	end
	local info = State.pens[pen]
	local color = if info then Settings.Colors[pen] else Settings.Empty
	for _, rig in { drawn.Mat or false, drawn.Bowl or false, drawn.Sign or false } :: { any } do
		if rig then
			rig:tint(color)
		end
	end
	if drawn.Words then
		drawn.Words.Text = PenView.signText(pen)
	end
	for index, rig in drawn.Trophies do
		local secret = if drawn.Show then 1 else 0
		local won = info ~= nil and (info.Trophies or 0) - secret >= index
		rig:tint(if won then Settings.Won else Settings.NotWon)
		rig.Parts.Trophy.Material = if won then Enum.Material.Metal else Enum.Material.SmoothPlastic
		rig.Model.Parent = if info then Pool.folder() else nil
	end
	showFence(pen, drawn)
end

function PenView.setShow(pen: number, show: string?)
	local drawn = pens[pen]
	drawn.Show = show
	for _, model in { drawn.Fence and drawn.Fence.Model or false, drawn.Plain or false } :: { any } do
		if model then
			model.Parent = if show == "Smashed" then nil else Pool.folder()
		end
	end
	paint(pen)
end

function PenView.trophiesLit(pen: number): number
	local lit = 0
	for _, rig in pens[pen].Trophies do
		if rig.Parts.Trophy.Color == Settings.Won then
			lit += 1
		end
	end
	return lit
end

local function build(pen: number)
	local place = LayoutConfig.Pens[pen]
	local frame = LayoutConfig.penFrame(place)
	local drawn: Drawn = { Trophies = {}, Plain = buildPlain(pen) }
	pens[pen] = drawn
	put("PenMat", frame, function(rig)
		drawn.Mat = rig
		paint(pen)
	end)
	put("PenBowl", frame * CFrame.new(0, 0, -LayoutConfig.PenBowl.Distance), function(rig)
		drawn.Bowl = rig
		paint(pen)
	end)
	put("PenSign", LayoutConfig.penSign(place), function(rig)
		drawn.Sign = rig
		drawn.Words = addWords(rig)
		paint(pen)
	end)
	for index = 1, PenView.TROPHIES do
		put("Trophy", LayoutConfig.penTrophy(place, index), function(rig)
			drawn.Trophies[index] = rig
			paint(pen)
		end)
	end
	paint(pen)
end

local function moveArrow(now: number)
	local pen = State.myPen()
	local info = pen and State.pens[pen]
	local rig = arrow
	if not rig then
		return
	end
	-- During the show it would only hang in front of the blob.
	local goal = Guide.goal
	-- A new player who should fetch food must not run to the blob instead.
	local isAway = goal ~= nil and goal.Kind == "Food"
	if not pen or not info or pens[pen].Show or isAway then
		rig.Model.Parent = nil
		return
	end
	local over = BlobPose.height(info.Growth or 0) + Settings.ArrowOver
	local hop = math.abs(math.sin(now * Settings.ArrowSpeed)) * Settings.ArrowHop
	local frame = LayoutConfig.penFrame(LayoutConfig.Pens[pen])
	rig:place(frame * CFrame.new(0, over + hop, 0), Settings.ArrowScale)
	rig.Model.Parent = Pool.folder()
end

local function movePathArrows(now: number, viewer: Vector3?)
	local pen = State.myPen()
	local place = pen and LayoutConfig.Pens[pen]
	local door = LayoutConfig.Door.Center + Vector3.new(0, 0, 6)
	local near = viewer ~= nil and viewer.Z > door.Z - 4 and (viewer - door).Magnitude < Settings.PathDistance
	local home = pen ~= nil and #(State.carry[pen] or {}) > 0
	local gap = (Settings.PathTo - Settings.PathFrom) / Settings.PathArrows
	for index, rig in pathArrows do
		if not place or not near or Guide.isOn() then
			rig.Model.Parent = nil
			continue
		end
		local way = (place.Spawn - door).Unit
		local shift = now * Settings.PathSpeed % gap
		local along = Settings.PathFrom + (index - 1) * gap + (if home then shift else gap - shift)
		rig:place(CFrame.lookAlong(door + way * along + Vector3.new(0, 0.13, 0), if home then way else -way))
		rig:tint(if home then Settings.Colors[pen :: number] else Settings.ArrowColor)
		rig.Model.Parent = Pool.folder()
	end
end

function PenView.start()
	for pen in LayoutConfig.Pens do
		build(pen)
	end
	put("Arrow", CFrame.identity, function(rig)
		rig:tint(Settings.ArrowColor)
		rig.Model.Parent = nil
		arrow = rig
	end)
	for _ = 1, Settings.PathArrows do
		put("Chevron", CFrame.identity, function(rig)
			rig.Model.Parent = nil
			table.insert(pathArrows, rig)
		end)
	end
	State.penChanged:connect(paint)
	-- We may learn which pen is ours after the pens themselves.
	State.meChanged:connect(function()
		local pen = State.myPen()
		if pen then
			paint(pen)
		end
	end)
	RunService.PreRender:Connect(function()
		local now = os.clock()
		moveArrow(now)
		movePathArrows(now, Interaction.myPosition())
	end)
end

return PenView
