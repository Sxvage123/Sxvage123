--!strict
-- A little 3D picture made from the same models as in the world. No image uploads needed.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BlobConfig = require(ReplicatedStorage.Shared.Config.BlobConfig)
local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local Models = require(ReplicatedStorage.Shared.Models)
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
}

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
	for _, name in shot.Models do
		task.spawn(function()
			local rig = Models.build(name)
			if shot.Tint then
				rig:tint(shot.Tint)
			end
			rig:place(shot.Place or CFrame.identity, 1)
			rig.Model.Parent = frame
		end)
	end
	return frame
end

-- A blob the way it looks in the given form.
function Picture.blob(formId: string): ViewportFrame
	local settings = ClientConfig.Pictures.Blob
	for _, form in BlobConfig.Forms do
		if form.Id == formId then
			return Picture.new({
				Key = `Blob_{formId}`,
				Models = { "Blob", form.AddOn },
				LookAt = settings.LookAt,
				From = settings.From,
				Half = settings.Half,
				Tint = Color3.fromRGB(form.Color[1], form.Color[2], form.Color[3]),
			})
		end
	end
	error(`There is no form called {formId}`)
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
