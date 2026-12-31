--!strict
-- TreeHopIndicator: gold diamond with the input hint on the best branch.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local HUDConfig = require(Shared.Config.HUDConfig)
local MathUtils = require(Shared.Utilities.MathUtils)
local RaycastUtils = require(Shared.Utilities.RaycastUtils)

export type TreeHopIndicator = {
	-- Text of the input hint. An empty text shows only the diamond.
	SetInputLabel: (text: string) -> (),
	-- Call once per rendered frame, after the camera has moved.
	Update: (node: Attachment?, deltaTime: number) -> (),
}

local TreeHopIndicator = {}

function TreeHopIndicator.Create(container: Frame): TreeHopIndicator
	local colors = HUDConfig.Colors
	local size = HUDConfig.TreeHopIndicator.Size

	local root = Instance.new("Frame")
	root.Name = "TreeHopIndicator"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(size, size)
	root.Visible = false

	local diamond = Instance.new("Frame")
	diamond.Name = "Diamond"
	diamond.AnchorPoint = Vector2.new(0.5, 0.5)
	diamond.BackgroundColor3 = colors.GoldAccent
	diamond.BorderSizePixel = 0
	diamond.Position = UDim2.fromScale(0.5, 0.5)
	diamond.Rotation = 45
	diamond.Size = UDim2.fromOffset(size * 0.62, size * 0.62)
	diamond.Parent = root

	local outline = Instance.new("UIStroke")
	outline.Color = colors.Background
	outline.Thickness = 2
	outline.Parent = diamond

	local hint = Instance.new("TextLabel")
	hint.Name = "InputHint"
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.BackgroundTransparency = 1
	hint.Font = HUDConfig.Fonts.Bold
	hint.Position = UDim2.new(0.5, 0, 0, -4)
	hint.Size = UDim2.fromOffset(80, 18)
	hint.Text = ""
	hint.TextColor3 = colors.PrimaryText
	hint.TextSize = 14
	hint.TextStrokeColor3 = colors.Background
	hint.Parent = root

	root.Parent = container

	local opacity = 0
	-- Glides through the world from one branch to the next.
	local worldPosition: Vector3? = nil

	local indicator: TreeHopIndicator = {
		SetInputLabel = function(text: string)
			hint.Text = text
		end,

		Update = function(node: Attachment?, deltaTime: number)
			local config = HUDConfig.TreeHopIndicator
			local isAvailable = node ~= nil and RaycastUtils.IsValidNode(node)
			if node ~= nil and isAvailable then
				local goal = node.WorldPosition
				if worldPosition == nil then
					worldPosition = goal
				else
					worldPosition = worldPosition:Lerp(goal, MathUtils.DampAlpha(config.FollowResponse, deltaTime))
				end
			end
			opacity = MathUtils.Damp(opacity, if isAvailable then 1 else 0, config.FadeResponse, deltaTime)

			local camera = Workspace.CurrentCamera
			local position = worldPosition
			if opacity < 0.03 or position == nil or camera == nil then
				root.Visible = false
				if not isAvailable then
					worldPosition = nil
				end
				return
			end
			local point, isOnScreen = camera:WorldToViewportPoint(position)
			if not isOnScreen or point.Z <= 0 then
				root.Visible = false
				return
			end
			local offset = container.AbsolutePosition + GuiService:GetGuiInset()
			root.Position = UDim2.fromOffset(point.X - offset.X, point.Y - offset.Y)
			diamond.BackgroundTransparency = 1 - opacity
			outline.Transparency = 1 - opacity
			hint.TextTransparency = 1 - opacity
			hint.TextStrokeTransparency = 1 - opacity * 0.6
			root.Visible = true
		end,
	}
	return indicator
end

return table.freeze(TreeHopIndicator)
