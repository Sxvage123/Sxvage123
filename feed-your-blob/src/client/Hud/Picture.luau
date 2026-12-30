--!strict
-- A little 3D picture made from the same models as in the world. No image uploads needed.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BlobConfig = require(ReplicatedStorage.Shared.Config.BlobConfig)
local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local Models = require(ReplicatedStorage.Shared.Models)
local Rig = require(ReplicatedStorage.Shared.Models.Rig)
local Shop = require(ReplicatedStorage.Shared.Logic.Shop)
local Ui = require(script.Parent.Ui)

local Picture = {}

local FIELD_OF_VIEW = 24

export type Shot = {
	-- Names the picture, for tests and previews.
	Key: string,
	Models: { string },
	-- Where the models stand, what the camera looks at, from which side, and how much must fit.
	Place: CFrame?,
	LookAt: Vector3,
	From: Vector3,
	Half: number,
	Tint: Color3?,
	-- How much higher some of the models stand.
	Up: { [string]: number }?,
	Pose: ((Rig.Rig) -> ())?,
}
-- The models in every picture, for pictures that move.
local rigs: { [ViewportFrame]: { Rig.Rig } } = setmetatable({}, { __mode = "k" }) :: any

function Picture.new(shot: Shot): ViewportFrame
	local camera = Instance.new("Camera")
	camera.FieldOfView = FIELD_OF_VIEW
	local distance = shot.Half / math.tan(math.rad(FIELD_OF_VIEW / 2))
	camera.CFrame = CFrame.lookAt(shot.LookAt + shot.From.Unit * distance, shot.LookAt)
	local frame = Ui.make("ViewportFrame", {
		Name = "Picture",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Ambient = Color3.fromRGB(190, 185, 200),
		LightColor = Color3.fromRGB(255, 250, 240),
		LightDirection = Vector3.new(0.5, -1, 0.7),
		CurrentCamera = camera,
	}, { camera })
	frame:SetAttribute("Picture", shot.Key)
	rigs[frame] = {}
	for _, name in shot.Models do
		task.spawn(function()
			local rig = Models.build(name)
			if shot.Tint then
				rig:tint(shot.Tint)
			end
			if shot.Pose then
				shot.Pose(rig)
			end
			local up = shot.Up and shot.Up[name] or 0
			rig:place((shot.Place or CFrame.identity) + Vector3.new(0, up, 0), 1)
			rig.Model.Parent = frame
			if rigs[frame] then
				table.insert(rigs[frame], rig)
			end
		end)
	end
	return frame
end

function Picture.tint(frame: ViewportFrame, color: Color3)
	for _, rig in rigs[frame] or {} do
		rig:tint(color)
	end
end

-- A blob the way it looks in the given form, and wearing something from the shop.
function Picture.blob(formId: string, lookId: string?): ViewportFrame
	local look = Shop.look(lookId)
	local settings = if look then ClientConfig.Pictures.Style else ClientConfig.Pictures.Blob
	for _, form in BlobConfig.Forms do
		if form.Id == formId then
			local color = if look and look.Color then look.Color else form.Color
			local models, up = { "Blob" }, {}
			if form.AddOn then
				table.insert(models, form.AddOn)
			end
			if look and look.Model then
				table.insert(models, look.Model)
				up[look.Model] = if look.Face or look.Slot == "Skin" then 0 else form.HatUp or 0
			end
			return Picture.new({
				Key = if lookId then `Blob_{formId}_{lookId}` else `Blob_{formId}`,
				Models = models,
				LookAt = settings.LookAt,
				From = settings.From,
				Half = settings.Half,
				Tint = Color3.fromRGB(color[1], color[2], color[3]),
				Up = up,
			})
		end
	end
	error(`There is no form called {formId}`)
end

-- The giant's face in one of his moods.
function Picture.giant(mood: "Asleep" | "Awake"): ViewportFrame
	local settings, look = ClientConfig.Pictures.Giant, ClientConfig.Giant.Moods[mood]
	return Picture.new({
		Key = `Giant_{mood}`,
		Models = settings.Models,
		LookAt = settings.LookAt,
		From = settings.From,
		Half = settings.Half,
		Pose = function(rig)
			for letter, side in { L = -1, R = 1 } do
				rig.Turns[`Lid{letter}`] = CFrame.Angles(-math.rad(look[`Lid{letter}`]), 0, 0)
				rig.Turns[`Brow{letter}`] = CFrame.new(0, look.BrowLift, 0) * CFrame.Angles(0, 0, math.rad(side * look.BrowTilt))
			end
			rig.Turns.Jaw = CFrame.Angles(-math.rad(look.Jaw), 0, 0)
			if rig.Parts.Bubble then
				rig.Parts.Bubble.Transparency = 1
			end
		end,
	})
end

function Picture.partyHat(): ViewportFrame
	local settings = ClientConfig.Pictures.PartyHat
	return Picture.new({
		Key = "PartyHat",
		Models = settings.Models,
		LookAt = settings.LookAt,
		From = settings.From,
		Half = settings.Half,
	})
end

function Picture.pen(level: number): ViewportFrame
	local settings = ClientConfig.Pictures.Pen
	return Picture.new({
		Key = `Pen_{level}`,
		Models = { `Pen_{level}` },
		LookAt = settings.LookAt,
		From = settings.From,
		Half = settings.Half,
	})
end

function Picture.slippers(): ViewportFrame
	local settings = ClientConfig.Pictures.Slippers
	return Picture.new({
		Key = "Slippers",
		Models = settings.Models,
		LookAt = settings.LookAt,
		From = settings.From,
		Half = settings.Half,
	})
end

return Picture
