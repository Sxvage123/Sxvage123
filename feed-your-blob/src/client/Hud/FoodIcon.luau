--!strict
-- A little picture of a food, made from the same model as in the world. No image uploads needed.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FoodPose = require(script.Parent.Parent.Views.FoodPose)
local Models = require(ReplicatedStorage.Shared.Models)
local Ui = require(script.Parent.Ui)

local FoodIcon = {}

local FIELD_OF_VIEW = 24
local made: { [number]: ViewportFrame } = {}

local function build(food: number): ViewportFrame
	local pose = FoodPose.get(food)
	local camera = Instance.new("Camera")
	camera.FieldOfView = FIELD_OF_VIEW
	local frame = Ui.make("ViewportFrame", {
		Name = "Icon",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Ambient = Color3.fromRGB(190, 185, 200),
		LightColor = Color3.fromRGB(255, 250, 240),
		LightDirection = Vector3.new(0.5, -1, 0.7),
		CurrentCamera = camera,
	}, { camera })
	frame:SetAttribute("Food", food)
	task.spawn(function()
		local rig = Models.build(pose.Name)
		rig:place(CFrame.new(0, pose.Lift - pose.Middle, 0) * pose.Tilt, 1)
		rig.Model.Parent = frame
		local distance = pose.Length * 0.6 / math.tan(math.rad(FIELD_OF_VIEW / 2))
		-- Models face -Z, so the camera sits on that side, a little above.
		camera.CFrame = CFrame.lookAt(Vector3.new(0, 0.3, -1).Unit * distance, Vector3.zero)
	end)
	return frame
end

function FoodIcon.new(food: number): ViewportFrame
	local first = made[food]
	if not first then
		first = build(food)
		made[food] = first
		return first
	end
	-- One of each kind is enough until two are shown at once.
	return if first.Parent then build(food) else first
end

return FoodIcon
