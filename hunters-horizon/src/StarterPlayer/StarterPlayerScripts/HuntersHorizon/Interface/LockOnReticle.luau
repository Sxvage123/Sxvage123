--!strict
-- LockOnReticle: gold diamond, name and health above the locked target.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local CameraTypes = require(Shared.Types.CameraTypes)
local HUDConfig = require(Shared.Config.HUDConfig)
local MathUtils = require(Shared.Utilities.MathUtils)
local TargetUtils = require(Shared.Utilities.TargetUtils)

type TargetInfo = CameraTypes.TargetInfo

export type LockOnReticle = {
	-- Call once per rendered frame, after the camera has moved.
	Update: (info: TargetInfo?, deltaTime: number) -> (),
}

local APPEAR_SCALE = 1.7
local APPEAR_RESPONSE = 14

local LockOnReticle = {}

function LockOnReticle.Create(container: Frame): LockOnReticle
	local colors = HUDConfig.Colors
	local size = HUDConfig.Reticle.Size

	local root = Instance.new("Frame")
	root.Name = "LockOnReticle"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(180, 100)
	root.Visible = false

	local diamond = Instance.new("Frame")
	diamond.Name = "Diamond"
	diamond.AnchorPoint = Vector2.new(0.5, 0.5)
	diamond.BackgroundTransparency = 1
	diamond.Position = UDim2.fromScale(0.5, 0.5)
	diamond.Rotation = 45
	diamond.Size = UDim2.fromOffset(size, size)
	diamond.Parent = root

	local outline = Instance.new("UIStroke")
	outline.Color = colors.GoldAccent
	outline.Thickness = 2
	outline.Parent = diamond

	local diamondScale = Instance.new("UIScale")
	diamondScale.Parent = diamond

	local center = Instance.new("Frame")
	center.Name = "Center"
	center.AnchorPoint = Vector2.new(0.5, 0.5)
	center.BackgroundColor3 = colors.GoldAccent
	center.BorderSizePixel = 0
	center.Position = UDim2.fromScale(0.5, 0.5)
	center.Size = UDim2.fromOffset(5, 5)
	center.Parent = diamond

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "TargetName"
	nameLabel.AnchorPoint = Vector2.new(0.5, 0)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = HUDConfig.Fonts.Bold
	nameLabel.Position = UDim2.new(0.5, 0, 0.5, size)
	nameLabel.Size = UDim2.new(1, 0, 0, 16)
	nameLabel.Text = ""
	nameLabel.TextColor3 = colors.PrimaryText
	nameLabel.TextSize = 14
	nameLabel.TextStrokeColor3 = colors.Background
	nameLabel.TextStrokeTransparency = 0.4
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	nameLabel.Parent = root

	local healthTrack = Instance.new("Frame")
	healthTrack.Name = "Health"
	healthTrack.AnchorPoint = Vector2.new(0.5, 0)
	healthTrack.BackgroundColor3 = colors.Background
	healthTrack.BorderSizePixel = 0
	healthTrack.Position = UDim2.new(0.5, 0, 0.5, size + 19)
	healthTrack.Size = UDim2.fromOffset(HUDConfig.Reticle.HealthBarWidth, 5)
	healthTrack.Parent = root

	local healthStroke = Instance.new("UIStroke")
	healthStroke.Color = colors.PanelBorder
	healthStroke.Parent = healthTrack

	local healthFill = Instance.new("Frame")
	healthFill.Name = "Fill"
	healthFill.BackgroundColor3 = colors.HealthPrimary
	healthFill.BorderSizePixel = 0
	healthFill.Size = UDim2.fromScale(1, 1)
	healthFill.Parent = healthTrack

	root.Parent = container

	local shownModel: Model? = nil
	local shownHealth = 1

	local reticle: LockOnReticle = {
		Update = function(info: TargetInfo?, deltaTime: number)
			local camera = Workspace.CurrentCamera
			if info == nil or camera == nil or not TargetUtils.IsPresent(info) then
				root.Visible = false
				shownModel = nil
				return
			end
			local health, maxHealth = TargetUtils.GetHealth(info)
			local fraction = MathUtils.Clamp01(health / math.max(maxHealth, 1))
			if info.Model ~= shownModel then
				shownModel = info.Model
				shownHealth = fraction
				diamondScale.Scale = APPEAR_SCALE
				nameLabel.Text = TargetUtils.GetDisplayName(info)
			end
			shownHealth = MathUtils.Damp(shownHealth, fraction, HUDConfig.Bars.FillResponse, deltaTime)
			healthFill.Size = UDim2.fromScale(shownHealth, 1)
			healthFill.Visible = shownHealth > 0.002
			diamondScale.Scale = MathUtils.Damp(diamondScale.Scale, 1, APPEAR_RESPONSE, deltaTime)

			local point, isOnScreen = camera:WorldToViewportPoint(TargetUtils.GetAimPosition(info))
			if not isOnScreen or point.Z <= 0 then
				root.Visible = false
				return
			end
			-- Viewport coordinates include the top bar, GUI coordinates do not.
			local inset = GuiService:GetGuiInset()
			local offset = container.AbsolutePosition + inset
			root.Position = UDim2.fromOffset(point.X - offset.X, point.Y - offset.Y)
			root.Visible = true
		end,
	}
	return reticle
end

return table.freeze(LockOnReticle)
