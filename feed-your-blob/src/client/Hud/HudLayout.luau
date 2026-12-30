--!strict
-- Where everything goes, as plain numbers, for any screen. Sizes are in pixels inside the safe area
-- (below Roblox's own buttons and clear of camera notches).
export type Box = { X: number, Y: number, W: number, H: number }
export type Circle = { X: number, Y: number, Size: number }
export type Layout = {
	Scale: number,
	Jump: Box,
	Main: Circle,
	Sprint: Circle,
	Sneak: Circle,
	Drop: Circle,
	-- Middle of the carry slots, and how many fit side by side.
	SlotsX: number,
	SlotsPerRow: number,
	-- The left thumb can land anywhere in here, so nothing important goes inside.
	Thumb: Box,
	-- The buttons that open windows: the first one's corner, their size, and the space between them.
	Menu: { X: number, Y: number, Size: number, Gap: number },
	-- Where a window may go: under the coins and the noise meter.
	Window: Box,
}

local HudLayout = {
	-- Before scaling.
	SlotSize = 56,
	SlotGap = 7,
	TopWidth = 400,
	MenuButtons = 3,
}

-- Where Roblox puts its jump button, for the moments before it exists.
function HudLayout.usualJump(width: number, height: number): Box
	if math.min(width, height) <= 500 then
		return { X = width - 95, Y = height - 90, W = 70, H = 70 }
	end
	return { X = width - 170, Y = height - 210, W = 120, H = 120 }
end

function HudLayout.compute(width: number, height: number, touch: boolean, jump: Box?): Layout
	local place = jump or HudLayout.usualJump(width, height)
	local size = place.W
	local x, y = place.X + size / 2, place.Y + size / 2
	-- Everything the right thumb needs fans out around the jump button.
	local function around(right: number, down: number, across: number): Circle
		local across2 = across * size
		return {
			X = math.min(x + right * size, width - across2 / 2 - 4),
			Y = math.min(y + down * size, height - across2 / 2 - 4),
			Size = across2,
		}
	end
	local main = around(-1.3, -0.12, 1.15)
	local thumb = { X = 0, Y = height / 3, W = width * 0.4, H = height * 2 / 3 }
	local scale = math.clamp(math.min(height / 760, width / 1050), 0.66, 1.7)
	local slotsX, slotsPerRow = width / 2, 6
	if touch then
		-- Between the two thumbs.
		local left, right = thumb.W, main.X - main.Size / 2 - 6
		slotsX = (left + right) / 2
		local each = (HudLayout.SlotSize + HudLayout.SlotGap) * scale
		slotsPerRow = math.clamp(math.floor((right - left + HudLayout.SlotGap * scale) / each), 2, 6)
	end
	-- On touch screens the menu sits left of the coins, out of the thumb's way. With a keyboard or a
	-- gamepad it goes to the bottom left, because Roblox's chat fills the top left.
	local gap = 6
	local menuSize = math.max(50, 62 * scale)
	if touch then
		local room = width / 2 - HudLayout.TopWidth / 2 * scale - 14 - gap * (HudLayout.MenuButtons - 1)
		menuSize = math.min(menuSize, room / HudLayout.MenuButtons)
	end
	local windowTop = 6 + math.ceil(80 * scale)
	return {
		Menu = {
			X = if touch then 6 else 12,
			Y = if touch then 6 else height - 12 - menuSize,
			Size = menuSize,
			Gap = gap,
		},
		Window = { X = 6, Y = windowTop, W = width - 12, H = height - windowTop - 6 },
		Scale = scale,
		Jump = place,
		Main = main,
		Sprint = around(0.04, -1.12, 0.8),
		Sneak = around(-1, -1.3, 0.8),
		Drop = around(-2.12, -1.05, 0.66),
		SlotsX = slotsX,
		SlotsPerRow = slotsPerRow,
		Thumb = thumb,
	}
end

return HudLayout
