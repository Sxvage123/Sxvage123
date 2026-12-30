--!strict
-- Puts the HUD together, keeps it up to date, and lays it out again whenever the screen changes.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Actions = require(script.Parent.Actions)
local Alarm = require(script.Alarm)
local Away = require(script.Windows.Away)
local BlobConfig = require(ReplicatedStorage.Shared.Config.BlobConfig)
local Book = require(script.Windows.Book)
local BreakOut = require(script.Windows.BreakOut)
local BreakOutView = require(script.Parent.Views.BreakOutView)
local Buttons = require(script.Buttons)
local Economy = require(ReplicatedStorage.Shared.Logic.Economy)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GiantView = require(script.Parent.Views.GiantView)
local HudLayout = require(script.HudLayout)
local Interaction = require(script.Parent.Interaction)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.LayoutConfig)
local Menu = require(script.Menu)
local Messages = require(script.Messages)
local Shop = require(ReplicatedStorage.Shared.Logic.Shop)
local ShopWindow = require(script.Windows.ShopWindow)
local Slots = require(script.Slots)
local State = require(script.Parent.State)
local TopBar = require(script.TopBar)
local Ui = require(script.Ui)
local Upgrades = require(script.Windows.Upgrades)
local Windows = require(script.Windows)

local Hud = {}

local COUNT_EVERY = 0.1

local topBar, slots, buttons, menu, windows, messages, alarm
local screen: ScreenGui

function Hud.pop(text: string)
	messages.pop(text)
end

-- What the U and B keys and the menu buttons do. While the hand is coming, a window closes again at once.
function Hud.toggle(window: string)
	if not BreakOutView.isWatching() and (window ~= "Shop" or Shop.isOpen()) then
		windows.toggle(window)
	end
end

-- True when a window was open.
function Hud.closeWindow(): boolean
	local wasOpen = windows.current ~= nil
	windows.close()
	return wasOpen
end

function Hud.openWindow(): string?
	return windows.current
end

local function device(): string
	local preferred = UserInputService.PreferredInput
	if preferred == Enum.PreferredInput.Touch then
		return "Touch"
	end
	return if preferred == Enum.PreferredInput.KeyboardAndMouse then "Keyboard" else "Gamepad"
end

local function jumpButton(): GuiObject?
	local touchGui = (Players.LocalPlayer :: any).PlayerGui:FindFirstChild("TouchGui")
	local button = touchGui and touchGui:FindFirstChild("JumpButton", true)
	return if button and button:IsA("GuiObject") and button.AbsoluteSize.X > 0 then button else nil
end

local function place()
	local size = screen.AbsoluteSize
	if size.X < 1 or size.Y < 1 then
		return
	end
	local jump, box = jumpButton(), nil :: HudLayout.Box?
	if jump then
		local at = jump.AbsolutePosition - screen.AbsolutePosition
		box = { X = at.X, Y = at.Y, W = jump.AbsoluteSize.X, H = jump.AbsoluteSize.Y }
	end
	local layout = HudLayout.compute(size.X, size.Y, device() == "Touch", box)
	topBar.place(layout)
	slots.place(layout)
	buttons.place(layout, slots.rows())
	menu.place(layout)
	windows.place(layout)
	messages.place(layout)
	if windows.current then
		messages.setOver(windows.headerY())
	end
	alarm.place(layout)
end

function Hud.start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	screen = Ui.make("ScreenGui", {
		Name = "Hud",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = playerGui,
	})
	-- Later ones are drawn on top. The alarm beats everything.
	slots = Slots.new(screen)
	buttons = Buttons.new(screen)
	local function close()
		windows.close()
	end
	windows = Windows.new(screen, {
		Upgrades = Upgrades.build,
		Book = Book.build,
		Shop = ShopWindow.build,
		BreakOut = function(parent)
			return BreakOut.build(parent, close)
		end,
		Away = function(parent)
			return Away.build(parent, close)
		end,
	})
	menu = Menu.new(screen, Hud.toggle)
	topBar = TopBar.new(screen)
	messages = Messages.new(screen)
	alarm = Alarm.new(screen, playerGui)

	local function showAlarm()
		local danger = GiantView.danger
		if danger == "Move" or danger == "Stop" then
			windows.close()
		end
		-- Hidden and shopping: they know they are safe.
		alarm.setDanger(if windows.current and danger == "Safe" then nil else danger)
	end
	local function updateQuiet()
		local watching = BreakOutView.isWatching()
		local quiet = windows.current ~= nil or watching
		topBar.setQuiet(watching)
		menu.setQuiet(watching)
		Interaction.enabled = not quiet
		buttons.setQuiet(quiet)
		slots.setQuiet(quiet)
		messages.setOver(windows.headerY())
		showAlarm()
	end
	windows.changed:connect(updateQuiet)
	BreakOutView.watchingChanged:connect(function(watching: boolean)
		if watching then
			windows.close()
		else
			messages.pop(`Trophy! +{math.round(GameConfig.Trophy.IncomeBonus * 100)}% coins forever`)
		end
		updateQuiet()
	end)
	Interaction.askedToBreakOut:connect(function()
		windows.open("BreakOut")
	end)
	Actions.buyingChanged:connect(function()
		topBar.tick()
		windows.tick()
	end)

	Actions.askingChanged:connect(windows.tick)
	State.bought:connect(function(item: string, isWaiting: boolean)
		messages.pop(Messages.forBought(item, isWaiting))
	end)

	local sizeBefore: number?
	local formBefore: string?
	local welcomed = false
	State.meChanged:connect(function()
		windows.update()
		topBar.update()
		slots.update()
		buttons.update()
		place()
		local me = State.me :: State.Me
		local size = Economy.sizeFor(me.Growth)
		if sizeBefore and size > sizeBefore then
			local opened = ""
			for _, room in GameConfig.Rooms do
				if room.UnlockSize > sizeBefore and room.UnlockSize <= size then
					opened = ` {room.Name} unlocked!`
				end
			end
			messages.pop(`Size {size}!{opened}`)
			if size == Economy.MaxSize then
				messages.popNext("Time to break out!")
			end
		end
		if formBefore and me.Form ~= formBefore and size >= BlobConfig.FormFromSize then
			messages.popNext(`Your blob is a {me.Form} Blob now!`)
		end
		sizeBefore, formBefore = size, me.Form
		if me.Away and not welcomed then
			welcomed = true
			windows.open("Away")
		end
	end)
	Actions.carryChanged:connect(function()
		slots.update()
		buttons.update()
	end)
	Actions.modeChanged:connect(buttons.update)
	Interaction.changed:connect(buttons.update)
	Actions.refused:connect(function(request, reason, spot)
		local text = Messages.forRefusal(request, reason, spot)
		if text then
			messages.pop(text)
		end
	end)

	local function updateNoise()
		local here = Interaction.myPosition()
		topBar.updateNoise(here ~= nil and LayoutConfig.isInside(here))
	end
	State.noiseChanged:connect(updateNoise)
	State.giantChanged:connect(function(before)
		updateNoise()
		local giant = State.giant
		if giant.Phase == "Awake" then
			messages.pop(if giant.By then `{giant.By} woke the giant!` else "THE GIANT IS AWAKE!")
		elseif giant.By then
			messages.pop(`{giant.By} sang a lullaby. Zzz...`)
		elseif before == "Awake" then
			messages.pop("Phew! He fell asleep again")
		end
	end)
	GiantView.dangerChanged:connect(showAlarm)
	State.brokeOut:connect(function(pen)
		local info = State.pens[pen]
		if info and pen ~= State.myPen() then
			messages.popNext(`{info.Name}'s blob broke out!`)
		end
	end)
	State.caught:connect(function(pen)
		if pen == State.myPen() then
			windows.close()
			alarm.caught()
		end
	end)

	local function changeDevice()
		buttons.setDevice(device())
		menu.setDevice(device())
		windows.setDevice(device())
		place()
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(changeDevice)
	screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	changeDevice()

	-- Roblox builds its own touch buttons after us, and may move them when the screen turns.
	local function watch(instance: Instance)
		if instance.Name == "JumpButton" and instance:IsA("GuiObject") then
			instance:GetPropertyChangedSignal("AbsolutePosition"):Connect(place)
			instance:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
			place()
		end
	end
	playerGui.DescendantAdded:Connect(watch)
	for _, instance in playerGui:GetDescendants() do
		watch(instance)
	end

	task.spawn(function()
		while true do
			task.wait(COUNT_EVERY)
			topBar.tick()
			buttons.tick()
			windows.tick()
			menu.setDot("Upgrades", Upgrades.anyAffordable())
			updateNoise()
		end
	end)
end

return Hud
