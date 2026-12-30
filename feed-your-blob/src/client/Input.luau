--!strict
-- Keyboard and gamepad. Touch buttons live in the HUD and call the same functions.
local UserInputService = game:GetService("UserInputService")

local Actions = require(script.Parent.Actions)
local Hud = require(script.Parent.Hud)
local Interaction = require(script.Parent.Interaction)

local Input = {}

local function back()
	if not Hud.closeWindow() then
		Actions.drop()
	end
end

local PRESS: { [Enum.KeyCode]: () -> () } = {
	[Enum.KeyCode.E] = Interaction.press,
	[Enum.KeyCode.ButtonX] = Interaction.press,
	[Enum.KeyCode.Q] = Actions.drop,
	[Enum.KeyCode.ButtonB] = back,
	[Enum.KeyCode.U] = function()
		Hud.toggle("Upgrades")
	end,
	[Enum.KeyCode.ButtonY] = function()
		Hud.toggle("Upgrades")
	end,
	[Enum.KeyCode.B] = function()
		Hud.toggle("Book")
	end,
	[Enum.KeyCode.DPadUp] = function()
		Hud.toggle("Book")
	end,
	[Enum.KeyCode.P] = function()
		Hud.toggle("Shop")
	end,
	[Enum.KeyCode.DPadDown] = function()
		Hud.toggle("Shop")
	end,
}
local HOLD: { [Enum.KeyCode]: Actions.Mode } = {
	[Enum.KeyCode.LeftShift] = "Sprint",
	[Enum.KeyCode.ButtonL2] = "Sprint",
	[Enum.KeyCode.LeftControl] = "Sneak",
	[Enum.KeyCode.C] = "Sneak",
	[Enum.KeyCode.ButtonR2] = "Sneak",
}

-- Keys held right now, oldest first. The newest one wins.
local held: { Enum.KeyCode } = {}

local function useHeld()
	local newest = held[#held]
	Actions.setMode(if newest then HOLD[newest] else "Walk")
end

local function letGo(key: Enum.KeyCode)
	local index = table.find(held, key)
	if index then
		table.remove(held, index)
		useHeld()
	end
end

function Input.start()
	UserInputService.InputBegan:Connect(function(input, typing)
		-- A selected button swallows gamepad presses, but B must still close the window.
		if typing and not (input.KeyCode == Enum.KeyCode.ButtonB and Hud.openWindow()) then
			return
		end
		local press = PRESS[input.KeyCode]
		if press then
			press()
		elseif HOLD[input.KeyCode] and not table.find(held, input.KeyCode) then
			table.insert(held, input.KeyCode)
			useHeld()
		end
	end)
	-- Letting go always counts, even if a chat box opened in the meantime.
	UserInputService.InputEnded:Connect(function(input)
		letGo(input.KeyCode)
	end)
	-- Switching to another window swallows the key release, so start fresh.
	UserInputService.WindowFocusReleased:Connect(function()
		if #held > 0 then
			table.clear(held)
			useHeld()
		end
	end)
end

return Input
