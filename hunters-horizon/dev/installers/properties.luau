	local StarterPlayer = game:GetService("StarterPlayer")
	local properties = {
		{ StarterPlayer, "CharacterUseJumpPower", true },
		{ StarterPlayer, "CharacterJumpPower", 50 },
		{ StarterPlayer, "CharacterWalkSpeed", 16 },
		{ StarterPlayer, "EnableMouseLockOption", false },
		{ StarterPlayer, "CameraMinZoomDistance", 5 },
		{ StarterPlayer, "CameraMaxZoomDistance", 24 },
		{ game:GetService("StarterGui"):FindFirstChild("HuntersHUD"), "ResetOnSpawn", false },
	}
	for _, property in properties do
		local instance, name, value = property[1], property[2], property[3]
		local before = instance[name]
		if before ~= value then
			instance[name] = value
			print(string.format("[Hunter's Horizon] %s.%s: %s -> %s", instance.Name, name, tostring(before), tostring(value)))
		end
	end
