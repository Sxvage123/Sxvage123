--!nonstrict
-- Screens, fingers and keys for the fake engine: works out where every UI object really ends up
-- (UDim2, anchors, UIScale, UIPadding) and lets tests press things.
local roblox = require("@lune/roblox")
local Vector2 = roblox.Vector2

local Gui = {}

-- Screen sizes in pixels. Top is Roblox's own bar; the sides are camera notches.
Gui.Screens = {
	SmallPhone = { Width = 640, Height = 360, Top = 58, Left = 0, Right = 0, Bottom = 0, Input = "Touch" },
	Phone = { Width = 844, Height = 390, Top = 58, Left = 47, Right = 47, Bottom = 21, Input = "Touch" },
	Tablet = { Width = 1180, Height = 820, Top = 58, Left = 0, Right = 0, Bottom = 20, Input = "Touch" },
	SmallTablet = { Width = 1024, Height = 768, Top = 58, Left = 0, Right = 0, Bottom = 0, Input = "Touch" },
	Laptop = { Width = 1366, Height = 768, Top = 58, Left = 0, Right = 0, Bottom = 0, Input = "KeyboardAndMouse" },
	Desktop = { Width = 1920, Height = 1080, Top = 58, Left = 0, Right = 0, Bottom = 0, Input = "KeyboardAndMouse" },
	Console = { Width = 1920, Height = 1080, Top = 58, Left = 0, Right = 0, Bottom = 0, Input = "Gamepad" },
}

function Gui.install(world: any)
	local engine = world.instances
	local data = engine.data

	local function screenOf(gui: any): any
		local player = data[gui].parent and data[data[gui].parent].parent
		local client = player and world.clients[player]
		return (client and client.screen) or Gui.Screens.Desktop
	end

	local function component(instance: any, className: string): any
		for _, child in data[instance].children do
			if data[child].className == className then
				return child
			end
		end
		return nil
	end

	-- Returns top-left corner, size, and the scale handed down to children.
	local function resolve(instance: any): (any, any, number)
		local state = data[instance]
		if state.className == "ScreenGui" then
			local screen = screenOf(instance)
			local insets = instance.ScreenInsets.Name
			local left = if insets == "None" then 0 else screen.Left
			local right = if insets == "None" then 0 else screen.Right
			local bottom = if insets == "None" then 0 else screen.Bottom
			local top = if insets == "CoreUISafeInsets" then screen.Top else 0
			-- Roblox counts (0, 0) from just under its top bar.
			return Vector2.new(left, top - screen.Top), Vector2.new(screen.Width - left - right, screen.Height - top - bottom), 1
		end
		if not state.parent or not (engine.isA(data[state.parent].className, "GuiObject") or data[state.parent].className == "ScreenGui") then
			return Vector2.new(0, 0), Vector2.new(0, 0), 1
		end
		local corner, space, scale = resolve(state.parent)
		local padding = component(state.parent, "UIPadding")
		if padding then
			local l = padding.PaddingLeft.Scale * space.X + padding.PaddingLeft.Offset * scale
			local r = padding.PaddingRight.Scale * space.X + padding.PaddingRight.Offset * scale
			local t = padding.PaddingTop.Scale * space.Y + padding.PaddingTop.Offset * scale
			local b = padding.PaddingBottom.Scale * space.Y + padding.PaddingBottom.Offset * scale
			corner += Vector2.new(l, t)
			space -= Vector2.new(l + r, t + b)
		end
		local own = component(instance, "UIScale")
		local ownScale = if own then own.Scale else 1
		local size, position, anchor = instance.Size, instance.Position, instance.AnchorPoint
		local pixels = Vector2.new(
			(size.X.Scale * space.X + size.X.Offset * scale) * ownScale,
			(size.Y.Scale * space.Y + size.Y.Offset * scale) * ownScale
		)
		local at = corner
			+ Vector2.new(position.X.Scale * space.X + position.X.Offset * scale, position.Y.Scale * space.Y + position.Y.Offset * scale)
			- Vector2.new(anchor.X * pixels.X, anchor.Y * pixels.Y)
		return at, pixels, scale * ownScale
	end

	engine.classGetters.GuiBase2d = {
		AbsolutePosition = function(self)
			return (resolve(self))
		end,
		AbsoluteSize = function(self)
			local _, size = resolve(self)
			return size
		end,
	}

	local input = world:service("UserInputService")
	data[input].getters = {
		PreferredInput = function()
			local player = world.scheduler.current.player
			local client = player and world.clients[player]
			local screen = (client and client.screen) or Gui.Screens.Desktop
			return roblox.Enum.PreferredInput[screen.Input]
		end,
	}
	-- Every player has their own camera, following from behind like Roblox's default one.
	local workspace = world:service("Workspace")
	data[workspace].getters = {
		CurrentCamera = function()
			local player = world.scheduler.current.player
			local client = player and world.clients[player]
			if not client then
				return data[workspace].props.CurrentCamera
			end
			if not client.camera then
				client.camera = engine.create("Camera")
				data[client.camera].props.CameraType = roblox.Enum.CameraType.Custom
			end
			local character = data[player].props.Character
			-- A game that films something itself keeps the camera where it put it.
			if character and client.camera.CameraType.Name ~= "Scriptable" then
				local root = character.HumanoidRootPart.CFrame
				data[client.camera].props.CFrame = roblox.CFrame.lookAt((root * roblox.CFrame.new(3, 7, 17)).Position, (root * roblox.CFrame.new(0, 1.5, -6)).Position)
			end
			return client.camera
		end,
	}
	engine.classMethods.StarterGui = {
		SetCoreGuiEnabled = function() end,
		SetCore = function() end,
	}

	local function shown(instance: any): boolean
		local current = instance
		while current and data[current].className ~= "ScreenGui" do
			if not current.Visible then
				return false
			end
			current = data[current].parent
		end
		return current ~= nil and current.Enabled
	end

	-- Everything on one player's screen, back to front, as plain numbers.
	function world.screenshot(_, player: any): { any }
		local screen = world.clients[player].screen or Gui.Screens.Desktop
		local list = {}
		local function visit(instance: any)
			if engine.isA(data[instance].className, "GuiObject") then
				if not instance.Visible then
					return
				end
				local at, size, scale = resolve(instance)
				table.insert(list, { Instance = instance, X = at.X, Y = at.Y + screen.Top, W = size.X, H = size.Y, Scale = scale })
			end
			-- Siblings are drawn in ZIndex order, and in the order they were added within that.
			local order = {}
			for index, child in data[instance].children do
				local z = if engine.isA(data[child].className, "GuiObject") then child.ZIndex else 0
				table.insert(order, { child = child, z = z, index = index })
			end
			table.sort(order, function(a, b)
				return if a.z ~= b.z then a.z < b.z else a.index < b.index
			end)
			for _, item in order do
				visit(item.child)
			end
		end
		for _, name in { "Heat", "Hud", "Cover" } do
			local gui = player.PlayerGui:FindFirstChild(name)
			if gui and gui.Enabled then
				visit(gui)
			end
		end
		return list
	end

	-- Like Roblox's own touch controls: they appear a moment after the game's interface.
	local function placeJumpButton(player: any, screen: any)
		local gui = player.PlayerGui
		local touch = gui:FindFirstChild("TouchGui")
		if screen.Input ~= "Touch" then
			if touch then
				touch:Destroy()
			end
			return
		end
		local button = touch and touch:FindFirstChild("JumpButton", true)
		if not touch then
			touch = engine.create("ScreenGui")
			touch.Name = "TouchGui"
			touch.ScreenInsets = roblox.Enum.ScreenInsets.DeviceSafeInsets
			local frame = engine.create("Frame")
			frame.Name = "TouchControlFrame"
			frame.Size = roblox.UDim2.fromScale(1, 1)
			frame.Parent = touch
			button = engine.create("ImageButton")
			button.Name = "JumpButton"
			button.Parent = frame
		end
		local small = math.min(screen.Width, screen.Height) <= 500
		local size = if small then 70 else 120
		button.Size = roblox.UDim2.fromOffset(size, size)
		button.Position = roblox.UDim2.new(1, -(size * 1.5 - 10), 1, if small then -size - 20 else -size * 1.75)
		touch.Parent = gui
	end

	local function firePropertyTo(player: any, instance: any, name: string)
		local signal = data[instance].propertySignals[name]
		if signal then
			signal:fireTo(world.clients[player].context)
		end
	end

	-- Turns the phone, resizes the window, or plugs in a gamepad.
	function world.setScreen(_, player: any, name: string)
		local client = world.clients[player]
		client.screen = Gui.Screens[name]
		engine.asHarness(function()
			placeJumpButton(player, client.screen)
		end)
		firePropertyTo(player, input, "PreferredInput")
		for _, instance in player.PlayerGui:GetDescendants() do
			firePropertyTo(player, instance, "AbsoluteSize")
			firePropertyTo(player, instance, "AbsolutePosition")
		end
	end

	local function inputObject(kind: any, key: any)
		return { UserInputType = kind, KeyCode = key }
	end

	function world.keyDown(_, player: any, key: string, typing: boolean?)
		engine.eventOf(input, "InputBegan"):fireTo(world.clients[player].context, inputObject(roblox.Enum.UserInputType.Keyboard, roblox.Enum.KeyCode[key]), typing == true)
	end
	function world.keyUp(_, player: any, key: string)
		engine.eventOf(input, "InputEnded"):fireTo(world.clients[player].context, inputObject(roblox.Enum.UserInputType.Keyboard, roblox.Enum.KeyCode[key]), false)
	end
	function world.loseFocus(_, player: any)
		engine.eventOf(input, "WindowFocusReleased"):fireTo(world.clients[player].context)
	end

	-- Touches the middle of a button, but only if a finger could really hit it.
	function world.tap(_, player: any, name: string)
		local button = player.PlayerGui.Hud:FindFirstChild(name, true)
		if not button then
			error(`there is no button called {name}`, 2)
		end
		if not shown(button) then
			error(`{name} is hidden, so nobody can tap it`, 2)
		end
		-- Whatever is drawn on top there gets the touch, if it listens to touches at all.
		local at, size = resolve(button)
		local x, y = at.X + size.X / 2, at.Y + size.Y / 2 + (world.clients[player].screen or Gui.Screens.Desktop).Top
		local top = nil
		for _, item in world:screenshot(player) do
			local object = item.Instance
			if (engine.isA(data[object].className, "GuiButton") or object.Active) and x >= item.X and x <= item.X + item.W and y >= item.Y and y <= item.Y + item.H then
				top = object
			end
		end
		if top ~= button then
			error(`{name} is covered by {top and top.Name}, so nobody can tap it`, 2)
		end
		local touch = inputObject(roblox.Enum.UserInputType.Touch)
		engine.eventOf(button, "InputBegan"):fireTo(nil, touch)
		world:step(0.05)
		if data[button].parent then
			engine.eventOf(button, "InputEnded"):fireTo(nil, touch)
			if shown(button) then
				engine.eventOf(button, "Activated"):fireTo(nil, touch)
				world:step(0.05)
			end
		end
	end
	world.isShown = function(_, instance: any)
		return shown(instance)
	end
end

return Gui
