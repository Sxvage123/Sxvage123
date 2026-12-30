--!strict
-- A bouncing hand that points at one button. It is only a picture: taps go right through it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local Ui = require(script.Parent.Ui)

local Pointer = {}

export type Side = "Above" | "Below" | "Left"

local Settings = ClientConfig.Guide
-- The hand, and where its middle is, seen from the edge of the button.
local LOOKS: { [string]: { Hand: string, Edge: Vector2, Away: Vector2 } } = {
	Above = { Hand = "👇", Edge = Vector2.new(0.5, 0), Away = Vector2.new(0, -1) },
	Below = { Hand = "👆", Edge = Vector2.new(0.5, 1), Away = Vector2.new(0, 1) },
	Left = { Hand = "👉", Edge = Vector2.new(0, 0.5), Away = Vector2.new(-1, 0) },
}

function Pointer.new(parent: ScreenGui)
	local hand = Ui.text({
		Name = "Hand",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(Settings.HandSize, Settings.HandSize),
		Text = "",
		Visible = false,
		ZIndex = 50,
		Parent = parent,
	})
	local view = {}
	local target: GuiObject?
	local side: Side = "Above"
	local scale = 1

	local function place()
		local at = target
		hand.Visible = at ~= nil
		if not at then
			return
		end
		local look = LOOKS[side]
		local size = Settings.HandSize * scale
		local hop = math.abs(math.sin(os.clock() * Settings.HandSpeed)) * Settings.HandHop * scale
		local edge = at.AbsolutePosition - parent.AbsolutePosition + at.AbsoluteSize * look.Edge
		local middle = edge + look.Away * (size * 0.5 + hop)
		hand.Position = UDim2.fromOffset(middle.X, middle.Y)
		hand.Size = UDim2.fromOffset(size, size)
		hand.TextSize = size * 0.75
		hand.Text = look.Hand
	end

	function view.point(at: GuiObject?, from: Side?)
		target, side = at, from or side
		place()
	end

	function view.place(layout: any)
		scale = math.max(0.75, layout.Scale)
	end

	RunService.PreRender:Connect(function()
		if target then
			place()
		end
	end)
	return view
end

return Pointer
