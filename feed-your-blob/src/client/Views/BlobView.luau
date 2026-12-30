--!strict
-- Every player's blob in its pen: size, form, color, breathing, blinking and gulping.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BlobPose = require(script.Parent.BlobPose)
local BlobConfig = require(ReplicatedStorage.Shared.Config.BlobConfig)
local CarryView = require(script.Parent.CarryView)
local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local Interaction = require(script.Parent.Parent.Interaction)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Models = require(ReplicatedStorage.Shared.Models)
local Pool = require(script.Parent.Pool)
local Rig = require(ReplicatedStorage.Shared.Models.Rig)
local State = require(script.Parent.Parent.State)

local BlobView = {}

local Settings = ClientConfig.Blob
local random = Random.new()

type Blob = {
	Growth: number,
	Form: string,
	Body: Rig.Rig?,
	AddOn: Rig.Rig?,
	AddOnName: string?,
	Height: number,
	GulpAt: number,
	BlinkAt: number,
	Phase: number,
}
local blobs: { [number]: Blob } = {}

local forms = {}
for _, form in BlobConfig.Forms do
	forms[form.Id] = form
end

local function modelHeight(): number
	local info = Models.info("Blob")
	return if info and info.Body then info.Body.Size.Y else 10
end

local function dress(blob: Blob)
	local form = forms[blob.Form] or forms.Plain
	if blob.Body then
		blob.Body:tint(Color3.fromRGB(form.Color[1], form.Color[2], form.Color[3]))
	end
	local wanted = form.AddOn
	if blob.AddOnName == wanted then
		return
	end
	if blob.AddOn and blob.AddOnName then
		Pool.giveBack(blob.AddOnName, blob.AddOn)
	end
	blob.AddOn, blob.AddOnName = nil, wanted
	if wanted then
		Pool.borrow(wanted, function()
			return blob.AddOnName == wanted and blob.Body ~= nil
		end, function(rig)
			blob.AddOn = rig
			rig.Model.Parent = Pool.folder()
		end)
	end
end

local function remove(pen: number)
	local blob = blobs[pen]
	if blob then
		blobs[pen] = nil
		if blob.Body then
			Pool.giveBack("Blob", blob.Body)
			blob.Body = nil
		end
		if blob.AddOn and blob.AddOnName then
			Pool.giveBack(blob.AddOnName, blob.AddOn)
		end
		blob.AddOn, blob.AddOnName = nil, nil
	end
end

local function refresh(pen: number)
	local info = State.pens[pen]
	-- No growth means their save is still loading: the pen waits, empty.
	if not info or not info.Growth then
		remove(pen)
		return
	end
	local blob = blobs[pen]
	if not blob then
		local made: Blob = {
			Growth = info.Growth,
			Form = info.Form or "Plain",
			Body = nil,
			AddOn = nil,
			AddOnName = nil,
			Height = BlobPose.height(info.Growth),
			GulpAt = -math.huge,
			BlinkAt = os.clock() + random:NextNumber(Settings.BlinkEveryMin, Settings.BlinkEveryMax),
			Phase = pen * 1.3,
		}
		blobs[pen] = made
		Pool.borrow("Blob", function()
			return blobs[pen] == made
		end, function(rig)
			made.Body = rig
			rig.Model.Parent = Pool.folder()
			dress(made)
		end)
		return
	end
	blob.Growth, blob.Form = info.Growth, info.Form or "Plain"
	dress(blob)
end

local function animate(pen: number, blob: Blob, now: number, delta: number)
	local body = blob.Body
	if not body then
		return
	end
	local goal = BlobPose.height(blob.Growth)
	blob.Height += (goal - blob.Height) * math.min(1, delta * Settings.GrowSpeed)

	local breath = math.sin(now * Settings.BreathSpeed + blob.Phase) * Settings.BreathAmount
	-- A gulp squashes down first, then springs up past normal and settles.
	local gulp, sinceGulp = 0, (now - blob.GulpAt) / Settings.GulpSeconds
	if sinceGulp < 1 then
		gulp = -math.sin(sinceGulp * math.pi * 2) * (1 - sinceGulp) * Settings.GulpAmount
	end
	local up = 1 + breath + gulp
	local stretch = Vector3.new(2 - up, up, 2 - up)

	local facing = BlobPose.place(pen)
	local scale = blob.Height / modelHeight()

	local lids = Settings.LidSleepyDegrees
	local blink = (now - blob.BlinkAt) / Settings.BlinkSeconds
	if blink >= 1 then
		blob.BlinkAt = now + random:NextNumber(Settings.BlinkEveryMin, Settings.BlinkEveryMax)
	elseif blink > 0 then
		lids = Settings.LidClosedDegrees * math.sin(blink * math.pi)
	end
	local lidTurn = CFrame.Angles(-math.rad(lids), 0, 0)
	body.Turns.LidL, body.Turns.LidR = lidTurn, lidTurn
	body:place(facing, scale, stretch)
	if blob.AddOn then
		blob.AddOn:place(facing, scale, stretch)
	end
end

function BlobView.get(pen: number): Blob?
	return blobs[pen]
end

function BlobView.start()
	State.penChanged:connect(refresh)
	CarryView.swallowed:connect(function(pen: number)
		local blob = blobs[pen]
		if blob then
			blob.GulpAt = os.clock()
		end
	end)
	RunService.PreRender:Connect(function(delta)
		local viewer = Interaction.myPosition()
		local now = os.clock()
		for pen, blob in blobs do
			local far = viewer and (LayoutConfig.Pens[pen].Center - viewer).Magnitude > Settings.AnimateDistance
			if not far then
				animate(pen, blob, now, delta)
			end
		end
	end)
end

return BlobView
