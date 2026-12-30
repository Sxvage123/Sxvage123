--!strict
-- One window at a time, in the middle of the screen. Tapping next to it closes it.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Shared.Signal)
local Ui = require(script.Parent.Ui)

export type Content = {
	Width: number,
	Height: number,
	title: () -> string,
	update: () -> (),
	-- What a gamepad should have selected first.
	focus: () -> GuiObject?,
	-- Several times per second while open.
	tick: (() -> ())?,
}
type Entry = { Build: (Instance) -> Content, Body: any?, Content: Content? }

local Windows = {}

Windows.HEADER = 48


function Windows.new(parent: Instance, builders: { [string]: (Instance) -> Content })
	local outside = Ui.make("TextButton", {
		Name = "Outside",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Selectable = false,
		Size = UDim2.fromScale(1, 1),
		Text = "",
		Visible = false,
		Parent = parent,
	})
	local scale = Ui.make("UIScale", {})
	local title = Ui.text({ Name = "Title", TextSize = 28, Edge = 2.5, Text = "" })
	local header = Ui.frame({
		Name = "Header",
		Position = UDim2.fromOffset(6, 6),
		Size = UDim2.new(1, -12, 0, Windows.HEADER - 8),
		BackgroundColor3 = Ui.color("Header"),
	}, { Ui.round(14), title })
	local holder = Ui.frame({
		Name = "Window",
		Active = true,
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Ui.color("Paper"),
		Visible = false,
		Parent = parent,
	}, { Ui.round(20), Ui.outline(4), header, scale })

	local entries: { [string]: Entry } = {}
	for name, build in builders do
		entries[name] = { Build = build }
	end

	local view = { current = nil :: string?, changed = Signal.new() }
	local area = { X = 0, Y = 0, W = 100, H = 100 }
	local gamepad = false

	local function fit()
		local entry = view.current and entries[view.current]
		local content = entry and entry.Content
		if content then
			-- All the room there is on phones, half of the extra room on bigger screens.
			local most = math.min(area.W / content.Width, area.H / content.Height)
			scale.Scale = if most > 1 then 1 + (most - 1) / 2 else most
			holder.Size = UDim2.fromOffset(content.Width, content.Height)
			holder.Position = UDim2.fromOffset(math.floor(area.X + area.W / 2), math.floor(area.Y + area.H / 2))
		end
	end

	local function selectFirst()
		local entry = view.current and entries[view.current]
		local content = entry and entry.Content
		GuiService.SelectedObject = if gamepad and content then content.focus() else nil
	end

	function view.close()
		local entry = view.current and entries[view.current]
		if entry then
			view.current = nil
			entry.Body.Visible = false
			holder.Visible, outside.Visible = false, false
			selectFirst()
			view.changed:fire()
		end
	end

	function view.open(name: string)
		if view.current == name then
			return
		end
		view.close()
		local entry = entries[name]
		if not entry.Content then
			-- Built the first time someone wants to see it.
			entry.Body = Ui.make("Frame", {
				Name = name,
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(0, Windows.HEADER),
				Size = UDim2.new(1, 0, 1, -Windows.HEADER),
				Parent = holder,
			})
			entry.Content = entry.Build(entry.Body)
		end
		view.current = name
		entry.Body.Visible = true
		holder.Visible, outside.Visible = true, true
		fit()
		view.update()
		selectFirst()
		view.changed:fire()
	end

	-- The middle of the title bar, for messages about what is in the window.
	function view.headerY(): number?
		local entry = view.current and entries[view.current]
		local content = entry and entry.Content
		if not content then
			return nil
		end
		return holder.Position.Y.Offset - (content.Height / 2 - Windows.HEADER / 2) * scale.Scale
	end

	function view.toggle(name: string)
		if view.current == name then
			view.close()
		else
			view.open(name)
		end
	end

	function view.update()
		local entry = view.current and entries[view.current]
		local content = entry and entry.Content
		if content then
			content.update()
			title.Text = content.title()
		end
	end

	function view.tick()
		local entry = view.current and entries[view.current]
		local content = entry and entry.Content
		if content and content.tick then
			content.tick()
		end
	end

	function view.place(layout: any)
		area = layout.Window
		fit()
	end

	function view.setDevice(device: string)
		gamepad = device == "Gamepad"
		selectFirst()
	end

	outside.Activated:Connect(view.close)
	local close = Ui.button({
		Name = "Close",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -22, 0, 22),
		Size = UDim2.fromOffset(58, 58),
		Text = "X",
		TextSize = 32,
		Color = "Danger",
		Parent = holder,
	}, view.close)
	-- Frees the mouse for people who play with a locked one.
	close.Button.Modal = true

	return view
end

return Windows
