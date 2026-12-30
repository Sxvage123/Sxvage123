--!strict
-- Every player's blob in its pen: size, form, color, hat, breathing, blinking and gulping.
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
local Shop = require(ReplicatedStorage.Shared.Logic.Shop)
local State = require(script.Parent.Parent.State)

local BlobView = {}

local Settings, Drop = ClientConfig.Blob, ClientConfig.BreakOut
local random = Random.new()

-- Something on the body: the flames of its form, a hat, a skin. `Up` lifts it, on a 10 stud blob.
type Extra = { Name: string, Rig: Rig.Rig?, Up: number }
type Blob = {
	Growth: number,
	Form: string,
	Hat: string?,
	Skin: string?,
	Body: Rig.Rig?,
	Extras: { [string]: Extra },
	Height: number,
	GulpAt: number,
	BlinkAt: number,
	Phase: number,
}
local blobs: { [number]: Blob } = {}
-- Pens where a new blob is about to drop in, and when.
local arrivals: { [number]: number } = {}

export type Taken = { Body: Rig.Rig, Extras: { [string]: Extra }, Height: number }

local forms = {}
for _, form in BlobConfig.Forms do
	forms[form.Id] = form
end

local function modelHeight(): number
	local info = Models.info("Blob")
	return if info and info.Body then info.Body.Size.Y else 10
end

local function giveBackExtras(extras: { [string]: Extra })
	for _, extra in extras do
		if extra.Rig then
			Pool.giveBack(extra.Name, extra.Rig)
		end
	end
end

local function putOn(blob: Blob, slot: string, model: string?, up: number)
	local before = blob.Extras[slot]
	if before and before.Name == model then
		before.Up = up
		return
	end
	blob.Extras[slot] = nil
	if before then
		giveBackExtras({ before })
	end
	if model then
		local extra: Extra = { Name = model, Rig = nil, Up = up }
		blob.Extras[slot] = extra
		Pool.borrow(model, function()
			return blob.Extras[slot] == extra
		end, function(rig)
			extra.Rig = rig
			rig.Model.Parent = Pool.folder()
		end)
	end
end

local function dress(blob: Blob)
	local form = forms[blob.Form] or forms.Plain
	local hat, skin = Shop.look(blob.Hat), Shop.look(blob.Skin)
	if blob.Body then
		local color = if skin and skin.Color then skin.Color else form.Color
		blob.Body:tint(Color3.fromRGB(color[1], color[2], color[3]))
	end
	putOn(blob, "Form", form.AddOn, 0)
	putOn(blob, "Hat", hat and hat.Model, if hat and hat.Face then 0 else form.HatUp or 0)
	putOn(blob, "Skin", skin and skin.Model, 0)
end

local function placeExtras(extras: { [string]: Extra }, at: CFrame, scale: number, stretch: Vector3)
	for _, extra in extras do
		local rig = extra.Rig
		if rig then
			if rig.Parts.Propeller then
				rig.Turns.Propeller = CFrame.Angles(0, os.clock() * Settings.PropellerSpeed, 0)
			end
			rig:place(at * CFrame.new(0, extra.Up * scale * stretch.Y, 0), scale, stretch)
		end
	end
end

local function remove(pen: number)
	local blob = blobs[pen]
	arrivals[pen] = nil
	if blob then
		blobs[pen] = nil
		if blob.Body then
			Pool.giveBack("Blob", blob.Body)
			blob.Body = nil
		end
		giveBackExtras(blob.Extras)
		blob.Extras = {}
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
			Hat = info.Hat,
			Skin = info.Skin,
			Body = nil,
			Extras = {},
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
			rig.Model.Parent = if arrivals[pen] then nil else Pool.folder()
			dress(made)
		end)
		return
	end
	blob.Growth, blob.Form = info.Growth, info.Form or "Plain"
	blob.Hat, blob.Skin = info.Hat, info.Skin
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
	local arrival = arrivals[pen]
	if arrival then
		local falling = (now - arrival) / Drop.DropSeconds
		body.Model.Parent = if falling < 0 then nil else Pool.folder()
		if falling >= 1 then
			arrivals[pen] = nil
			blob.GulpAt = now
		else
			facing += Vector3.new(0, (1 - math.max(0, falling) ^ 2) * Drop.DropHeight, 0)
		end
	end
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
	local skin = Shop.look(blob.Skin)
	if skin and skin.Rainbow then
		body:tint(BlobPose.rainbow(now))
	end
	body:place(facing, scale, stretch)
	placeExtras(blob.Extras, facing, scale, stretch)
end

function BlobView.get(pen: number): Blob?
	return blobs[pen]
end

-- Hands a blob over to a show. Its pen counts as empty until the server says what is in it now.
function BlobView.takeOver(pen: number): Taken?
	local blob = blobs[pen]
	if not blob or not blob.Body then
		return nil
	end
	blobs[pen] = nil
	local taken: Taken = { Body = blob.Body, Extras = blob.Extras, Height = blob.Height }
	-- A hat that is still being built must not show up later.
	blob.Body, blob.Extras = nil, {}
	return taken
end

function BlobView.pose(taken: Taken, at: CFrame, size: number, stretch: Vector3)
	local scale = taken.Height / modelHeight() * size
	taken.Body:place(at, scale, stretch)
	placeExtras(taken.Extras, at, scale, stretch)
end

function BlobView.giveBack(taken: Taken)
	Pool.giveBack("Blob", taken.Body)
	giveBackExtras(taken.Extras)
end

-- The next blob in this pen drops from the sky at this moment.
function BlobView.expect(pen: number, at: number)
	arrivals[pen] = at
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
			if not far or arrivals[pen] then
				animate(pen, blob, now, delta)
			end
		end
	end)
end

return BlobView
