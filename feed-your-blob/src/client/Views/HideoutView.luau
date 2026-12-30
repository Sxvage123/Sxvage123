--!strict
-- The upside-down cups, bowls and pots to hide in. The edge of the way in glows, so everyone sees
-- there is a door. Your own cup turns to glass while you are inside, only on your screen.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local Interaction = require(script.Parent.Parent.Interaction)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Pool = require(script.Parent.Pool)
local Rig = require(ReplicatedStorage.Shared.Models.Rig)
local Signal = require(ReplicatedStorage.Shared.Signal)

local HideoutView = {}

-- Which hiding spot this player is in right now, or nil.
HideoutView.inside = nil :: number?
HideoutView.insideChanged = Signal.new() -- (hideout or nil)

local Settings = ClientConfig.Hideouts
local rigs: { [number]: Rig.Rig } = {}
local clear: { [number]: number } = {}
local plain: { [number]: Model } = {}

-- Simple walls and a lid, in the exact places players bump into. Shown until the real cup is ready.
local function buildPlain(index: number, spot: LayoutConfig.Hideout)
	local model = Instance.new("Model")
	model.Name = "PlainHideout"
	for _, wall in LayoutConfig.hideoutWalls(spot) do
		local part = Instance.new("Part")
		part.Name = wall.Name
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Material = Enum.Material.SmoothPlastic
		part.Color = ClientConfig.Kitchen.CoreColors.Hideout
		part.Size = wall.Size
		part.CFrame = wall.CFrame
		part.Parent = model
	end
	model.Parent = Pool.folder()
	plain[index] = model
end

local function setClear(index: number, amount: number)
	clear[index] = amount
	local rig = rigs[index]
	if rig then
		rig.Parts.Shell.Transparency = amount
	elseif plain[index] then
		for _, part in plain[index]:GetChildren() do
			(part :: BasePart).Transparency = amount
		end
	end
end

function HideoutView.start()
	for index, spot in LayoutConfig.Hideouts do
		buildPlain(index, spot)
		Pool.borrow(`Hideout_{spot.Look}`, function()
			return true
		end, function(rig)
			-- The plain walls show the way in. A gray block would not.
			if CollectionService:HasTag(rig.Parts.Shell, "Placeholder") then
				return
			end
			rig:place(CFrame.lookAlong(spot.Position, spot.Open))
			rig.Model.Parent = Pool.folder()
			rig.Parts.Glow.CastShadow = false
			rigs[index] = rig
			plain[index]:Destroy()
			plain[index] = nil
			setClear(index, clear[index] or 0)
		end)
	end

	RunService.PreRender:Connect(function(delta)
		local me = Interaction.myPosition()
		local inside: number? = nil
		local pulse = 0.5 + 0.5 * math.sin(os.clock() * math.pi * 2 / Settings.PulseSeconds)
		for index, spot in LayoutConfig.Hideouts do
			if me and LayoutConfig.isUnder(spot, me) then
				inside = index
			end
			local goal = if inside == index then Settings.SeeThrough else 0
			local now = clear[index] or 0
			if now ~= goal then
				local next = now + (goal - now) * math.min(1, delta * Settings.FadeSpeed)
				setClear(index, if math.abs(next - goal) < 0.01 then goal else next)
			end
			local rig = rigs[index]
			if rig then
				local color = if inside == index then Settings.SafeColor else Settings.Color
				rig.Parts.Glow.Color = color:Lerp(Color3.new(1, 1, 1), pulse * Settings.PulseAmount)
			end
		end
		if inside ~= HideoutView.inside then
			HideoutView.inside = inside
			HideoutView.insideChanged:fire(inside)
		end
	end)
end

return HideoutView
