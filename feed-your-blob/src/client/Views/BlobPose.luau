--!strict
-- How big a blob looks and where its mouth is.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BlobConfig = require(ReplicatedStorage.Shared.Config.BlobConfig)
local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local Economy = require(ReplicatedStorage.Shared.Logic.Economy)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)

local BlobPose = {}

-- Height in studs. Always a little taller after every bite.
function BlobPose.height(growth: number): number
	local size = Economy.sizeFor(growth)
	local now, after = BlobConfig.Sizes[size], BlobConfig.Sizes[size + 1]
	if not after then
		return now.Scale
	end
	local shown = Economy.progress(growth) * ClientConfig.Blob.GrowthShown
	return now.Scale + (after.Scale - now.Scale) * shown
end

-- Blobs sit in the middle of their pen and look toward the house, where their player comes from.
function BlobPose.place(pen: number): CFrame
	local place = LayoutConfig.Pens[pen]
	return CFrame.lookAt(place.Center, Vector3.new(place.Spawn.X, place.Center.Y, place.Spawn.Z))
end

function BlobPose.mouth(pen: number, growth: number): Vector3
	local height = BlobPose.height(growth)
	return BlobPose.place(pen) * Vector3.new(0, height * 0.28, -height * 0.4)
end

-- The rainbow skin's color at this moment, the same for everyone who looks.
function BlobPose.rainbow(now: number): Color3
	return Color3.fromHSV(now * ClientConfig.Blob.RainbowSpeed % 1, 0.55, 1)
end

return BlobPose
