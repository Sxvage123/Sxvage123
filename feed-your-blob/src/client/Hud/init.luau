--!strict
-- Puts the HUD together, keeps it up to date, and lays it out again whenever the screen changes.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Actions = require(script.Parent.Actions)
local Buttons = require(script.Buttons)
local Economy = require(ReplicatedStorage.Shared.Logic.Economy)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HudLayout = require(script.HudLayout)
local Interaction = require(script.Parent.Interaction)
local Messages = require(script.Messages)
local Slots = require(script.Slots)
local State = require(script.Parent.State)
local TopBar = require(script.TopBar)
local Ui = require(script.Ui)

local Hud = {}

local COINS_EVERY = 0.1

local topBar, slots, buttons, messages
local screen: ScreenGui

function Hud.pop(text: string)
	messages.pop(text)
end

-- `level` is 0 to 1, or nil outside the kitchen.
function Hud.setNoise(level: number?, words: string?)
	topBar.setNoise(level, words)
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
	messages.place(layout)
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
	topBar = TopBar.new(screen)
	slots = Slots.new(screen)
	buttons = Buttons.new(screen)
	messages = Messages.new(screen)

	local sizeBefore: number?
	State.meChanged:connect(function()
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
		end
		sizeBefore = size
	end)
	Actions.carryChanged:connect(function()
		slots.update()
		buttons.update()
	end)
	Actions.modeChanged:connect(buttons.update)
	Interaction.changed:connect(buttons.update)
	Actions.refused:connect(function(_, reason, spot)
		local text = Messages.forRefusal(reason, spot)
		if text then
			messages.pop(text)
		end
	end)

	local function changeDevice()
		buttons.setDevice(device())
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
			task.wait(COINS_EVERY)
			topBar.tick()
		end
	end)
end

return Hud
