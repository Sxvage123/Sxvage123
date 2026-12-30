--!strict
-- What a bite looks like: crumbs fly, and "+3" floats up from the blob's mouth. Several bites in a row
-- make one number that counts up, so it can be read.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BlobPose = require(script.Parent.BlobPose)
local CarryView = require(script.Parent.CarryView)
local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local FoodConfig = require(ReplicatedStorage.Shared.Config.FoodConfig)
local Format = require(ReplicatedStorage.Shared.Logic.Format)
local Interaction = require(script.Parent.Parent.Interaction)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Pool = require(script.Parent.Pool)
local State = require(script.Parent.Parent.State)

local Bites = {}

local Settings = ClientConfig.Bites

type Number = { Gui: BillboardGui, Label: TextLabel, Edge: UIStroke, Hook: Attachment, Since: number, Sum: number }
local numbers: { [number]: Number } = {}
local crumbs: { [number]: ParticleEmitter } = {}
local block: Part

local function hookAt(name: string): Attachment
	local hook = Instance.new("Attachment")
	hook.Name = name
	hook.Parent = block
	return hook
end

local function newNumber(): Number
	local hook = hookAt("Number")
	local gui = Instance.new("BillboardGui")
	gui.Name = "Bite"
	gui.Adornee = hook
	gui.AlwaysOnTop = true
	gui.Enabled = false
	gui.LightInfluence = 0
	gui.MaxDistance = Settings.SeeDistance
	gui.Size = UDim2.fromOffset(180, 60)
	local label = Instance.new("TextLabel")
	label.Name = "Words"
	label.BackgroundTransparency = 1
	label.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
	label.Size = UDim2.fromScale(1, 1)
	label.TextColor3 = Settings.TextColor
	label.TextSize = Settings.TextSize
	local edge = Instance.new("UIStroke")
	edge.Color = Settings.EdgeColor
	edge.Thickness = 3
	edge.Parent = label
	label.Parent = gui
	gui.Parent = hook
	return { Gui = gui, Label = label, Edge = edge, Hook = hook, Since = -math.huge, Sum = 0 }
end

local function crumbsFor(pen: number): ParticleEmitter
	local ready = crumbs[pen]
	if ready then
		return ready
	end
	local made = Instance.new("ParticleEmitter")
	made.Name = "Crumbs"
	made.Enabled = false
	made.Rate = 0
	made.Lifetime = NumberRange.new(0.35, 0.65)
	made.Speed = NumberRange.new(9, 17)
	made.SpreadAngle = Vector2.new(65, 65)
	made.Acceleration = Vector3.new(0, -45, 0)
	made.Rotation = NumberRange.new(0, 360)
	made.LightEmission = 0.2
	made.Parent = hookAt("Mouth")
	crumbs[pen] = made
	return made
end

local function bite(pen: number, food: number)
	local viewer = Interaction.myPosition()
	local info = State.pens[pen]
	local growth = info and info.Growth or 0
	local mouth, height = BlobPose.mouth(pen, growth), BlobPose.height(growth)
	if not viewer or (viewer - mouth).Magnitude > Settings.SeeDistance then
		return
	end
	local kind = FoodConfig.List[food]
	local size = math.sqrt(height / 10)
	local emitter = crumbsFor(pen)
	local hook = emitter.Parent :: Attachment
	hook.Position = mouth
	emitter.Color = ColorSequence.new(Settings.Colors[kind.Type or "Plain"])
	emitter.Size = NumberSequence.new(Settings.CrumbSize * size, 0)
	emitter:Emit(if pen == State.myPen() then Settings.Crumbs else Settings.CrumbsOthers)

	local number = numbers[pen]
	number.Sum = (if number.Gui.Enabled then number.Sum else 0) + kind.Growth
	number.Since = os.clock()
	-- Over its head, so its happy face stays in view.
	number.Hook.Position = BlobPose.place(pen).Position + Vector3.new(0, height * 0.9, 0)
	number.Label.Text = `+{Format.short(number.Sum)}`
	number.Label.TextTransparency, number.Edge.Transparency = 0, 0
	number.Gui.Enabled = true
end

function Bites.start()
	block = Instance.new("Part")
	block.Name = "Bites"
	block.Anchored = true
	block.CanCollide = false
	block.CanTouch = false
	block.CanQuery = false
	block.CastShadow = false
	block.Transparency = 1
	block.Size = Vector3.one
	block.CFrame = CFrame.identity
	block.Parent = Pool.folder()
	for pen in LayoutConfig.Pens do
		numbers[pen] = newNumber()
	end
	CarryView.swallowed:connect(bite)
	RunService.PreRender:Connect(function()
		local now = os.clock()
		for _, number in numbers do
			if not number.Gui.Enabled then
				continue
			end
			local age = (now - number.Since) / Settings.Seconds
			if age >= 1 then
				number.Gui.Enabled = false
				continue
			end
			-- Big at first, shoots up, hangs there, and fades.
			number.Gui.StudsOffsetWorldSpace = Vector3.new(0, Settings.Rise * (1 - (1 - age) ^ 3), 0)
			number.Label.TextSize = Settings.TextSize * (1 + 0.45 * math.max(0, 1 - age * 6))
			if age > Settings.FadeAt then
				local faded = (age - Settings.FadeAt) / (1 - Settings.FadeAt)
				number.Label.TextTransparency, number.Edge.Transparency = faded, faded
			end
		end
	end)
end

return Bites
