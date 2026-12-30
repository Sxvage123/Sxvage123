--!strict
-- Food waiting on its spots: hovering, swaying, always turned toward you, and only drawn nearby.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Actions = require(script.Parent.Parent.Actions)
local Cutscene = require(script.Parent.Cutscene)
local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local FoodPose = require(script.Parent.FoodPose)
local Interaction = require(script.Parent.Parent.Interaction)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Pool = require(script.Parent.Pool)
local Rig = require(ReplicatedStorage.Shared.Models.Rig)
local Sight = require(script.Parent.Sight)
local State = require(script.Parent.Parent.State)

local FoodView = {}

local Settings = ClientConfig.Food
local CHECK_EVERY = 0.25
local FOOD_RADIUS = 6

type Shown = { Food: number, Rig: Rig.Rig?, Near: boolean, Scale: number }
local shown: { [number]: Shown } = {}
local highlight: Highlight?

local function hide(spot: number)
	local entry = shown[spot]
	if entry then
		shown[spot] = nil
		if entry.Rig then
			Pool.giveBack(FoodPose.get(entry.Food).Name, entry.Rig)
		end
	end
end

local function pose(spot: number, entry: Shown, viewer: Vector3, now: number)
	local rig = entry.Rig
	if not rig then
		return
	end
	local look = FoodPose.get(entry.Food)
	local place = LayoutConfig.Spots[spot].Position
	local flat = Vector3.new(viewer.X, place.Y, viewer.Z)
	local facing = if (flat - place).Magnitude > 0.1 then CFrame.lookAt(place, flat) else CFrame.new(place)
	-- Each spot is a little out of step with its neighbors.
	local phase = now + spot * 1.7
	local sway = math.rad(Settings.SwayDegrees) * math.sin(phase * Settings.SwaySpeed)
	local hover = Settings.HoverHeight + Settings.HoverAmount * math.sin(phase * Settings.HoverSpeed)
	rig:place(
		facing * CFrame.Angles(0, sway, 0) * CFrame.new(0, look.Lift * entry.Scale + hover, 0) * look.Tilt,
		entry.Scale
	)
end

local function refresh(spot: number, viewer: Vector3)
	local food = State.foods[spot] or 0
	local distance = (LayoutConfig.Spots[spot].Position - viewer).Magnitude
	local wanted = food > 0 and not Actions.isTaking(spot) and distance <= Settings.ViewDistance
	local entry = shown[spot]
	if entry and (not wanted or entry.Food ~= food) then
		hide(spot)
		entry = nil :: any
	end
	if not wanted then
		return
	end
	if not entry then
		local made: Shown = { Food = food, Rig = nil, Near = false, Scale = 1 }
		shown[spot] = made
		Pool.borrow(FoodPose.get(food).Name, function()
			return shown[spot] == made
		end, function(rig)
			made.Rig = rig
			pose(spot, made, viewer, os.clock())
			rig.Model.Parent = Pool.folder()
		end)
		entry = made
	end
	entry.Near = distance <= Settings.AnimateDistance
	if not entry.Near then
		pose(spot, entry, viewer, os.clock())
	end
end

function FoodView.shownCount(): number
	local count = 0
	for _, entry in shown do
		if entry.Rig then
			count += 1
		end
	end
	return count
end

function FoodView.start()
	local glow = Instance.new("Highlight")
	glow.Name = "Target"
	glow.FillTransparency = 1
	glow.OutlineColor = Color3.new(1, 1, 1)
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Enabled = false
	glow.Parent = Pool.folder()
	highlight = glow

	State.foodChanged:connect(function(spot: number)
		local viewer = Cutscene.eye or Interaction.myPosition()
		if viewer then
			refresh(spot, viewer)
		end
	end)

	local sinceCheck = math.huge
	RunService.PreRender:Connect(function(delta)
		local viewer = Cutscene.eye or Interaction.myPosition()
		if not viewer then
			return
		end
		sinceCheck += delta
		if sinceCheck >= CHECK_EVERY then
			sinceCheck = 0
			for spot in LayoutConfig.Spots do
				refresh(spot, viewer)
			end
		end
		local target = Interaction.target
		local now = os.clock()
		for spot, entry in shown do
			if entry.Near and Sight.sees(LayoutConfig.Spots[spot].Position, FOOD_RADIUS) then
				local aimed = target.Spot == spot and target.Kind == "Grab"
				local goal = if aimed then Settings.TargetScale else 1
				entry.Scale += (goal - entry.Scale) * math.min(1, delta * 12)
				pose(spot, entry, viewer, now)
			end
		end
		local aimed = if target.Kind == "Grab" and target.Spot then shown[target.Spot] else nil
		local rig = aimed and aimed.Rig
		local model = if rig then rig.Model else nil
		if highlight and highlight.Adornee ~= model then
			highlight.Enabled = model ~= nil
			highlight.Adornee = model
		end
	end)
end

return FoodView
