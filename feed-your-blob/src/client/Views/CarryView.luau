--!strict
-- Carried food, floating along beside and behind each player like pets. These are separate objects that follow
-- by themselves. Nothing here ever touches an avatar; only its position is read.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Actions = require(script.Parent.Parent.Actions)
local BlobPose = require(script.Parent.BlobPose)
local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local FoodPose = require(script.Parent.FoodPose)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Pool = require(script.Parent.Pool)
local Rig = require(ReplicatedStorage.Shared.Models.Rig)
local Signal = require(ReplicatedStorage.Shared.Signal)
local State = require(script.Parent.Parent.State)

local CarryView = {}

CarryView.swallowed = Signal.new() -- (pen, food) one piece of food reached the blob

local Settings, Feeding = ClientConfig.Carry, ClientConfig.Feeding

type Item = { Food: number, Rig: Rig.Rig?, Position: Vector3, Scale: number, Goal: number, Live: boolean, Born: number }
type Flying = { Item: Item, Pen: number, From: Vector3, To: Vector3, Start: number }

local trails: { [number]: { Item } } = {}
local flying: { Flying } = {}
-- Food that just left someone's trail. If a "Fed" message follows it flies to the blob, else it
-- shrinks away.
local loose: { { Item: Item, Pen: number, At: number } } = {}
local LOOSE_SECONDS = 0.25

local function rootOf(pen: number): BasePart?
	local info = State.pens[pen]
	local player = info and Players:GetPlayerByUserId(info.UserId)
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function fullScale(food: number): number
	return math.min(1, Settings.MaxLength / FoodPose.get(food).Length)
end

local function newItem(food: number, position: Vector3): Item
	local item: Item =
		{ Food = food, Rig = nil, Position = position, Scale = 1, Goal = fullScale(food), Live = true, Born = os.clock() }
	Pool.borrow(FoodPose.get(food).Name, function()
		return item.Live
	end, function(rig)
		item.Rig = rig
	end)
	return item
end

local function discard(item: Item)
	item.Live = false
	if item.Rig then
		Pool.giveBack(FoodPose.get(item.Food).Name, item.Rig)
		item.Rig = nil
	end
end

local function draw(item: Item, facing: Vector3, now: number, hop: number?, stretch: Vector3?)
	if item.Rig then
		local pose = FoodPose.get(item.Food)
		local flat = Vector3.new(facing.X, item.Position.Y, facing.Z)
		local turn = if (flat - item.Position).Magnitude > 0.05
			then CFrame.lookAt(item.Position, flat)
			else CFrame.new(item.Position)
		local wobble = math.sin(now * 3 + item.Food) * 0.12
		-- Positions are the middle of the food, models start at their feet.
		local down = (pose.Lift - pose.Middle) * item.Scale
		item.Rig:place(turn * CFrame.new(0, down + wobble + (hop or 0), 0) * pose.Tilt, item.Scale, stretch)
		item.Rig:show(Pool.folder())
	end
end

-- Makes a trail match a list, keeping every piece that is still there.
local function update(pen: number, foods: { number }, cameFrom: Vector3?)
	local trail = trails[pen] or {}
	trails[pen] = trail
	local same = 0
	while trail[same + 1] and trail[same + 1].Food == foods[same + 1] do
		same += 1
	end
	while #trail > same do
		table.insert(loose, { Item = table.remove(trail) :: Item, Pen = pen, At = os.clock() })
	end
	for index = same + 1, #foods do
		local root = rootOf(pen)
		table.insert(trail, newItem(foods[index], cameFrom or (if root then root.Position else Vector3.zero)))
	end
	if #trail == 0 and not State.pens[pen] then
		trails[pen] = nil
	end
end

local function mouthOf(pen: number): Vector3
	local info = State.pens[pen]
	return BlobPose.mouth(pen, info and info.Growth or 0)
end

local function throw(pen: number, items: { Item })
	for index, item in items do
		table.insert(flying, {
			Item = item,
			Pen = pen,
			From = item.Position,
			To = mouthOf(pen),
			Start = os.clock() + (index - 1) * Feeding.Stagger,
		})
	end
end

function CarryView.trail(pen: number): { Item }
	return trails[pen] or {}
end

function CarryView.start()
	local lastGrabbed: Vector3?
	local function mine()
		local pen = State.myPen()
		if pen then
			update(pen, Actions.carrying(), lastGrabbed)
			lastGrabbed = nil
		end
	end
	State.foodChanged:connect(function(spot: number)
		if Actions.isTaking(spot) then
			lastGrabbed = LayoutConfig.Spots[spot].Position + Vector3.new(0, 2, 0)
		end
	end)
	Actions.feeding:connect(function()
		local pen = State.myPen()
		if pen then
			throw(pen, trails[pen] or {})
			trails[pen] = {}
		end
	end)
	Actions.carryChanged:connect(mine)
	State.meChanged:connect(mine)
	State.carryChanged:connect(function(pen: number)
		if pen ~= State.myPen() then
			local spot = State.lastTaken
			update(pen, State.carry[pen] or {}, if spot then LayoutConfig.Spots[spot].Position else nil)
		end
	end)
	State.fed:connect(function(pen: number)
		local items = {}
		for index = #loose, 1, -1 do
			if loose[index].Pen == pen then
				table.insert(items, loose[index].Item)
				table.remove(loose, index)
			end
		end
		throw(pen, items)
	end)

	RunService.PreRender:Connect(function(delta)
		local now = os.clock()
		-- Food shows its good side to whoever is watching.
		local camera = workspace.CurrentCamera
		local viewer = if camera then camera.CFrame.Position else Vector3.zero
		for pen, trail in trails do
			local root = rootOf(pen)
			if not root then
				-- Their avatar is not here right now. Food without anyone in front of it would look odd.
				for _, item in trail do
					if item.Rig then
						item.Rig:show(nil)
					end
				end
				continue
			end
			-- Bigger avatars get more room.
			local wide = math.max(1, root.Size.X / 2)
			local _, yaw = root.CFrame:ToOrientation()
			local around = CFrame.new(root.Position) * CFrame.fromOrientation(0, yaw, 0)
			for index, item in trail do
				local spot = Settings.Places[math.min(index, #Settings.Places)]
				local goal = around * Vector3.new(spot[1] * wide, Settings.Height, spot[2] * wide)
				local speed = math.max(4, Settings.FollowSpeed - index * Settings.SlowerEach)
				local follow = 1 - math.exp(-speed * delta)
				if (goal - item.Position).Magnitude > Settings.SnapDistance then
					follow = 1
				end
				item.Position = item.Position:Lerp(goal, follow)
				item.Scale += (item.Goal - item.Scale) * follow
				local age = (now - item.Born) / Settings.PopSeconds
				if age < 1 then
					local up = 1 + math.sin(age * math.pi * 2) * (1 - age) * Settings.PopStretch
					draw(item, viewer, now, math.sin(age * math.pi) * Settings.PopHop, Vector3.new(2 - up, up, 2 - up))
				else
					draw(item, viewer, now)
				end
			end
		end
		for index = #flying, 1, -1 do
			local flight = flying[index]
			local progress = (now - flight.Start) / Feeding.FlySeconds
			if progress >= 1 then
				table.remove(flying, index)
				discard(flight.Item)
				CarryView.swallowed:fire(flight.Pen, flight.Item.Food)
			elseif progress > 0 then
				local arc = math.sin(progress * math.pi) * Feeding.ArcHeight
				flight.Item.Position = flight.From:Lerp(flight.To, progress) + Vector3.new(0, arc, 0)
				flight.Item.Scale = flight.Item.Goal * (1 - 0.6 * progress ^ 3)
				draw(flight.Item, viewer, now)
			end
		end
		for index = #loose, 1, -1 do
			local entry = loose[index]
			local left = 1 - (now - entry.At) / LOOSE_SECONDS
			if left <= 0 then
				table.remove(loose, index)
				discard(entry.Item)
			else
				entry.Item.Scale = entry.Item.Goal * left
				draw(entry.Item, viewer, now)
			end
		end
	end)
end

return CarryView
