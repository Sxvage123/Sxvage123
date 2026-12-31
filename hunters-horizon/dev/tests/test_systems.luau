local H = ...
local Check, Near = H.Check, H.Near

local function addTarget(w, name, position, options)
	options = options or {}
	local model = w.Engine.Create("Model")
	model.Name = name
	local part = w.Engine.Create("MeshPart")
	part.Name = "Body"
	part.Anchored = true
	part.Size = w.Vector3.new(4, 6, 2)
	part.CFrame = w.CFrame.new(position)
	part.Parent = model
	model.PrimaryPart = part
	local aim = w.Engine.Create("Attachment")
	aim.Name = "LockOnAim"
	aim.Parent = part
	w.OnServer(function()
		model:SetAttribute("TargetHealth", 100)
		model:SetAttribute("TargetMaxHealth", 100)
		model:SetAttribute("TargetDisplayName", name)
	end)
	local tags = w.Engine.game:GetService("CollectionService")
	tags:AddTag(model, "LockOnTarget")
	if options.Friendly then tags:AddTag(model, "FriendlyNPC") end
	model.Parent = w.Workspace
	return model
end

local function addNpc(w, name, position)
	local model = w.Engine.Create("Model")
	model.Name = name
	local root = w.Engine.Create("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Size = w.Vector3.new(2, 2, 1)
	root.CFrame = w.CFrame.new(position)
	root.Parent = model
	local humanoid = w.Engine.Create("Humanoid")
	humanoid.Parent = model
	w.Engine.game:GetService("CollectionService"):AddTag(model, "LockOnTarget")
	model.Parent = w.Workspace
	return model, humanoid
end

local function names(w)
	local target = w.Controller("LockOnController").GetTarget()
	return if target then target.Model.Name else nil
end

H.Test("lock-on: acquire, switch, camera, release", function()
	local w = H.Start({ NoCourse = true })
	addTarget(w, "Left", w.Vector3.new(-15, 3, -30))
	addTarget(w, "Middle", w.Vector3.new(0, 3, -30))
	addTarget(w, "Right", w.Vector3.new(15, 3, -30))
	addTarget(w, "Friend", w.Vector3.new(6, 3, -22), { Friendly = true })
	addTarget(w, "Distant", w.Vector3.new(3, 3, -110))
	w.Step(0.2)
	local input = w.Engine.game:GetService("UserInputService")
	w.Engine.Tap("R")
	Check(names(w) == "Middle", "best target, got " .. tostring(names(w)))
	Check(input.MouseBehavior.Name == "LockCenter" and input.MouseIconEnabled == false, "mouse locked")
	w.Step(0.7)
	Check(w.Workspace.CurrentCamera.CameraType.Name == "Scriptable", "scriptable camera")
	local cam = w.Workspace.CurrentCamera.CFrame
	Check(cam.LookVector:Dot((w.Vector3.new(0, 3, -30) - cam.Position).Unit) > 0.95, "looks at the target")
	Near((cam.Position - w.Position()).Magnitude, 12.5, 2, "camera distance")
	Check(w.Root().CFrame.LookVector:Dot(-w.Vector3.zAxis) > 0.99, "character faces the target")
	Check(w.Humanoid().AutoRotate == false, "AutoRotate off")
	w.Engine.Tap("Z") Check(names(w) == "Left", "previous, got " .. tostring(names(w)))
	w.Step(0.5)
	w.Engine.Tap("X") Check(names(w) == "Middle", "next, got " .. tostring(names(w)))
	w.Step(0.5)
	w.Engine.Tap("X") Check(names(w) == "Right", "next again, got " .. tostring(names(w)))
	w.Step(0.5)
	w.Engine.Tap("X") w.Step(0.5)
	Check(names(w) == "Left", "wraps around, got " .. tostring(names(w)))
	w.Engine.Tap("R")
	Check(names(w) == nil, "released")
	w.Step(1)
	Check(w.Workspace.CurrentCamera.CameraType.Name == "Custom", "camera restored")
	Check(w.Workspace.CurrentCamera.CameraSubject == w.Humanoid(), "subject restored")
	Check(input.MouseBehavior.Name == "Default" and input.MouseIconEnabled == true, "mouse restored")
	Check(w.Humanoid().AutoRotate == true, "AutoRotate restored")
	Near(w.Workspace.CurrentCamera.FieldOfView, 70, 0.2, "FOV restored")
	Check(#w.Engine.Warnings == 0, "warning: " .. tostring(w.Engine.Warnings[1]))
end)

H.Test("lock-on: death, removal, distance, occlusion, own death", function()
	local w = H.Start({ NoCourse = true })
	local reasons = {}
	w.Controller("LockOnController").TargetReleased.Connect(function(reason) table.insert(reasons, reason) end)
	local target = addTarget(w, "A", w.Vector3.new(0, 3, -30))
	w.Step(0.2)
	w.Engine.Tap("R") w.Step(0.3)
	w.OnServer(function() target:SetAttribute("TargetHealth", 0) end)
	w.Step(0.3)
	Check(reasons[1] == "TargetDied", "died: " .. tostring(reasons[1]))
	w.Engine.Tap("R") Check(names(w) == nil, "dead targets are ignored")
	w.OnServer(function() target:SetAttribute("TargetHealth", 100) end)
	w.Step(1)
	w.Engine.Tap("R") Check(names(w) == "A", "alive again")
	target:Destroy()
	w.Step(0.1)
	Check(reasons[2] == "TargetRemoved", "removed: " .. tostring(reasons[2]))
	local npc, humanoid = addNpc(w, "Guard", w.Vector3.new(0, 3, -40))
	w.Step(0.5)
	w.Engine.Tap("R") Check(names(w) == "Guard", "humanoid target")
	local wall = w.Box("Wall", w.Vector3.new(0, 15, -20), w.Vector3.new(60, 40, 1))
	w.Step(0.4)
	Check(names(w) == "Guard", "short occlusion is tolerated")
	w.Step(0.8)
	Check(reasons[3] == "Occluded", "occluded: " .. tostring(reasons[3]))
	wall:Destroy()
	w.Step(0.5)
	w.Engine.Tap("R") Check(names(w) == "Guard", "again")
	w.Place(0, 4, 80)
	Check(reasons[4] == "OutOfRange", "range: " .. tostring(reasons[4]))
	w.Place(0, 4, 0)
	w.Step(0.5)
	w.Engine.Tap("R") Check(names(w) == "Guard", "again")
	w.OnServer(function() humanoid.Health = 0 end)
	w.Step(0.2)
	Check(names(w) == nil, "npc death")
	npc:Destroy()
	addTarget(w, "B", w.Vector3.new(0, 3, -30))
	w.Step(0.5)
	w.Engine.Tap("R") Check(names(w) == "B", "B")
	w.OnServer(function() w.Humanoid().Health = 0 end)
	w.Step(0.1)
	Check(names(w) == nil and reasons[#reasons] == "CharacterDied", "own death: " .. reasons[#reasons])
	Check(w.Workspace.CurrentCamera.CameraType.Name == "Custom", "camera restored")
	w.Step(4)
	Check(w.Workspace.CurrentCamera.CameraSubject == w.Humanoid(), "camera follows the new character")
end)

H.Test("lock-on: players can never be targeted", function()
	local w = H.Start({ NoCourse = true })
	local other = w.Engine.AddPlayer("Other")
	w.Engine.SpawnPlayer(other)
	w.Step(0.5)
	other.Character:PivotTo(w.CFrame.new(0, 3, -20))
	w.Engine.game:GetService("CollectionService"):AddTag(other.Character, "LockOnTarget")
	w.Step(0.5)
	w.Engine.Tap("R")
	Check(names(w) == nil, "player was targeted")
end)

H.Test("lock-on: dash is relative to the target", function()
	local w = H.Start({ NoCourse = true })
	addTarget(w, "A", w.Vector3.new(0, 3, -40))
	w.Step(0.2)
	w.Engine.Tap("R")
	w.Step(1)
	local from = w.Position()
	w.Engine.Move = w.Vector3.new(0, 0, -1)
	w.Step(0.1)
	w.Engine.Tap("Q")
	w.Step(0.15)
	Check((w.Position() - from).Unit:Dot(-w.Vector3.zAxis) > 0.995, "forward goes to the target")
	w.Engine.Move = w.Vector3.new(1, 0, 0)
	w.Step(1)
	local distance = (w.Position() - w.Vector3.new(0, 3, -40)).Magnitude
	w.Step(1)
	Near((w.Position() - w.Vector3.new(0, 3, -40)).Magnitude, distance, 3, "strafes around the target")
	Check(w.Position().X > 5, "moved to the right")
end)

H.Test("camera: roll, FOV and collision do not accumulate", function()
	local w = H.Start({ NoCourse = true })
	w.Box("RunWall", w.Vector3.new(5, 15, -300), w.Vector3.new(2, 30, 200), "WallRunnable")
	w.Place(1.5, 4, -220)
	w.Walk(0, -1)
	w.Engine.KeyDown("LeftShift")
	w.Step(0.5)
	Near(w.Workspace.CurrentCamera.FieldOfView, 79, 1, "sprint FOV")
	w.Engine.KeyDown("Space")
	local most = 0
	w.Step(1.2, function() most = math.max(most, math.abs(w.Workspace.CurrentCamera.CFrame.XVector.Y)) end)
	Near(math.deg(math.asin(most)), 7, 1, "roll while wall-running")
	w.Engine.KeyUp("Space")
	w.Engine.KeyUp("LeftShift")
	w.Walk()
	w.Step(3)
	Near(w.Workspace.CurrentCamera.CFrame.XVector.Y, 0, 0.002, "level again")
	Near(w.Workspace.CurrentCamera.FieldOfView, 70, 0.1, "FOV again")
	local widest = 0
	w.Engine.Tap("Q")
	w.Step(0.5, function() widest = math.max(widest, w.Workspace.CurrentCamera.FieldOfView) end)
	Check(widest > 83, "dash FOV " .. widest)
	w.Step(1)
	Near(w.Workspace.CurrentCamera.FieldOfView, 70, 0.1, "FOV after the dash")
end)

H.Test("camera: lock-on camera stays in front of walls", function()
	local w = H.Start({ NoCourse = true })
	addTarget(w, "A", w.Vector3.new(0, 3, -20))
	w.Step(0.3)
	w.Engine.Tap("R")
	w.Box("Behind", w.Vector3.new(0, 10, 6), w.Vector3.new(60, 30, 1))
	w.Step(1)
	Check(w.Workspace.CurrentCamera.CFrame.Position.Z < 5.6, "camera is behind the wall: " .. w.Workspace.CurrentCamera.CFrame.Position.Z)
end)

H.Test("HUD: bars, indicators, hints", function()
	local w = H.Start({ NoCourse = true })
	local gui = w.Player.PlayerGui.HuntersHUD
	local content = gui.HUDRoot.ResourcePanel.Content
	Check(gui.ResetOnSpawn == false, "survives respawns")
	Check(content.Header.PlayerName.Text == "Test Hunter", "name")
	Check(content.HealthBar.Value.Text == "100/100", "health text " .. content.HealthBar.Value.Text)
	Check(content.StaminaBar.Value.Text == "100/100", "stamina text")
	w.OnServer(function() w.Humanoid():TakeDamage(40.5) end)
	w.Step(0.1)
	local bar = content.HealthBar.Track
	Check(bar.Trail.Visible and bar.Trail.Size.X.Scale > bar.Fill.Size.X.Scale, "damage trail")
	w.Step(2)
	Near(bar.Fill.Size.X.Scale, 0.595, 0.01, "health fill")
	Check(content.HealthBar.Value.Text == "60/100", "rounds up: " .. content.HealthBar.Value.Text)
	Near(bar.Trail.Size.X.Scale, 0.595, 0.02, "trail caught up")
	w.OnServer(function() w.Humanoid():TakeDamage(40) end)
	local pulse = 0
	w.Step(1.5, function() pulse = math.max(pulse, bar.Fill.BackgroundTransparency) end)
	Check(pulse > 0.2, "pulses at critical health")
	w.OnServer(function() w.Humanoid().Health = 100 end)
	w.Step(1)
	Near(bar.Fill.BackgroundTransparency, 0, 0.001, "pulse ends")
	Near(bar.Fill.Size.X.Scale, 1, 0.01, "healed")

	w.Walk(0, -1)
	w.Engine.KeyDown("LeftShift")
	w.Step(0.5)
	Check(content.Footer.Indicator.Text == "SPRINTING", "indicator " .. content.Footer.Indicator.Text)
	w.OnServer(function() w.Service("ResourceService").TrySpendStamina(w.Player, w.ServerStamina() - 1) end)
	w.Step(0.5)
	Check(content.Footer.Indicator.Text == "EXHAUSTED", "exhausted " .. content.Footer.Indicator.Text)
	w.Engine.KeyUp("LeftShift")
	w.Walk()
	w.Step(1.25 + 1.4)
	Check(content.Footer.Indicator.Text == "", "recovered: " .. content.Footer.Indicator.Text)
	w.Step(5)
	local hint = gui.HUDRoot.ControlHints.DashHint
	Check(hint.Content.Key.Text == "Q", "key")
	w.Engine.Tap("Q")
	w.Step(0.05)
	Check(content.StaminaBar.Value.Text == "78/100", "spending is shown at once: " .. content.StaminaBar.Value.Text)
	Check(hint.Progress.Size.X.Scale < 0.2, "cooldown " .. hint.Progress.Size.X.Scale)
	w.Step(1)
	Near(hint.Progress.Size.X.Scale, 1, 0.001, "ready")
	w.Engine.Tap("ButtonL3")
	w.Step(0.1)
	Check(hint.Content.Key.Text == "B", "gamepad key")
	w.Engine.Tap("Space")
	w.Engine.DefaultJumpHeld = true w.Step(1 / 60) w.Engine.DefaultJumpHeld = false
	w.Step(0.2)
	w.Engine.Tap("Space")
	w.Step(0.1)
	Check(content.Footer.AirActions.JumpPips.Pip1.Shape.BackgroundTransparency == 1, "jump pip is empty")
	Check(content.Footer.AirActions.DashPips.Pip1.Shape.BackgroundTransparency == 0, "dash pip is full")
end)

H.Test("HUD: reticle and tree-hop marker positions", function()
	local w = H.Start({ NoCourse = true })
	local target = addTarget(w, "Training Post", w.Vector3.new(6, 3, -30))
	w.Step(0.2)
	w.Engine.Tap("R")
	w.Step(0.5)
	local layer = w.Player.PlayerGui.HuntersHUD.HUDRoot.WorldLayer
	local reticle = layer.LockOnReticle
	Check(reticle.Visible and reticle.TargetName.Text == "Training Post", "reticle")
	local point = w.Workspace.CurrentCamera:WorldToViewportPoint(target.PrimaryPart.LockOnAim.WorldPosition)
	Near(reticle.Position.X.Offset, point.X, 1, "x")
	Near(reticle.Position.Y.Offset, point.Y - 58, 1, "y without the top bar")
	w.Engine.Tap("R")
	w.Step(0.1)
	Check(not reticle.Visible, "hidden")
	Check(layer.TreeHopIndicator.Visible == false, "no branch, no marker")
end)

H.Test("mobile: buttons, jump button and layout", function()
	local w
	w = H.Start({ NoCourse = true, Viewport = function(engine)
		local input = engine.game:GetService("UserInputService")
		input.TouchEnabled = true
		input.KeyboardEnabled = false
		return engine.CreateEnvironment(nil, "server").Vector2.new(844, 390)
	end })
	local gui = w.Player.PlayerGui
	local touchGui = w.Engine.Create("ScreenGui")
	touchGui.Name = "TouchGui"
	local jump = w.Engine.Create("ImageButton")
	jump.Name = "JumpButton"
	jump.AbsoluteSize = w.Env.Vector2.new(70, 70)
	jump.AbsolutePosition = w.Env.Vector2.new(749, 242)
	jump.Parent = touchGui
	touchGui.Parent = gui
	w.Step(0.2)
	local layer = gui.HuntersHUD.HUDRoot.TouchLayer
	Check(layer.Visible, "touch layer")
	Check(gui.HuntersHUD.HUDRoot.ControlHints.Visible == false, "no keyboard hints")
	Check(layer.Jump.Visible == false, "no second jump button")
	Check(layer.PreviousTarget.Visible == false, "target buttons only while locked on")
	local shown = {}
	for _, name in { "Dash", "TreeHop", "Sprint", "LockOn", "PreviousTarget", "NextTarget" } do
		local button = layer[name]
		local size = button.Size.X.Offset
		Check(size >= 40, name .. " is large enough")
		Check(button.Position.X.Offset + size / 2 <= 844 and button.Position.Y.Offset - size / 2 >= 0, name .. " is on the screen")
		Check(button.Position.X.Offset - size / 2 > 844 * 0.4, name .. " does not cover the thumbstick")
		for other, box in shown do
			local distance = math.sqrt((box.X - button.Position.X.Offset) ^ 2 + (box.Y - button.Position.Y.Offset) ^ 2)
			Check(distance >= (box.Size + size) / 2, name .. " overlaps " .. other)
		end
		shown[name] = { X = button.Position.X.Offset, Y = button.Position.Y.Offset, Size = size }
	end
	-- Sprint toggle and dash
	w.Walk(0, -1)
	local finger = w.Engine.TouchDown(layer.Sprint) w.Step(0.05) w.Engine.TouchUp(finger)
	w.Step(0.5)
	Near(w.Velocity().Magnitude, 28, 0.5, "sprinting")
	finger = w.Engine.TouchDown(layer.Dash) w.Engine.TouchUp(finger)
	w.Step(0.1)
	Check(w.Controller("MovementController").GetMovementState() == "Dashing", "dash")
	w.Step(1)
	-- The Roblox jump button jumps by itself, a second press is the double jump.
	local traffic = w.Engine.Traffic.ToServer
	w.Engine.DefaultJumpHeld = true
	finger = w.Engine.TouchDown(jump) w.Step(0.1) w.Engine.TouchUp(finger)
	w.Engine.DefaultJumpHeld = false
	w.Step(0.1)
	Check(w.Velocity().Y > 0 and w.Engine.Traffic.ToServer == traffic, "one normal jump, no double jump")
	finger = w.Engine.TouchDown(jump) w.Engine.TouchUp(finger)
	w.Step(0.1)
	Check(w.Engine.Traffic.ToServer == traffic + 1, "double jump")
	w.Step(1)
	Check(not w.Controller("InputController").IsHeld("Jump"), "nothing stays pressed")
end)

H.Test("effects: used, reused and cleaned up", function()
	local w = H.Start({ NoCourse = true })
	local folder = w.Workspace.Runtime.VisualEffects
	Check(#folder:GetChildren() == 1, "one anchor")
	Check(folder.HH_EffectAnchor.Transparency == 1 and folder.HH_EffectAnchor.CanQuery == false, "invisible")
	local count = #folder:GetDescendants()
	w.OnServer(function() w.Service("ResourceService").SetMaxStamina(w.Player, 500) w.Service("ResourceService").RestoreStamina(w.Player, 500) end)
	w.Walk(0, -1)
	for _ = 1, 10 do
		w.Engine.Tap("Q")
		w.Step(0.05)
		Check(w.Root().HH_Trail.Enabled, "trail during the dash")
		w.Step(1.4)
		Check(not w.Root().HH_Trail.Enabled, "trail ends")
	end
	Check(#folder:GetDescendants() == count, "no leftovers")
	for _, part in w.Workspace:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "Floor" and not part:IsDescendantOf(w.Character()) then
			Check(part.Transparency == 1, "visible part " .. part:GetFullName())
		end
	end
end)

H.Test("text boxes never move the character", function()
	local w = H.Start({ NoCourse = true })
	w.Engine.FocusTextBox(w.Engine.Create("TextBox"))
	w.Walk(0, -1)
	local traffic = w.Engine.Traffic.ToServer
	w.Engine.Tap("Q") w.Engine.KeyDown("LeftShift") w.Engine.Tap("R")
	w.Step(0.5)
	Check(w.Engine.Traffic.ToServer == traffic, "requests while typing")
end)

------------------------------------------------------------------ security
local function remote(w) return w.Engine.game:GetService("ReplicatedStorage").HuntersHorizon.Remotes.Movement.MovementRequest end
local function send(w, player, request) w.OnServer(function() w.Engine.SendRaw(remote(w), player, request) end) end

H.Test("security: malformed requests are ignored", function()
	local w = H.Start({ NoCourse = true })
	local bad = {
		false, 5, "Dash", {}, { Action = "Fly" }, { Action = "GroundDash" },
		{ Action = "GroundDash", RequestId = 0 / 0, CharacterGeneration = 1, Direction = w.Vector3.xAxis },
		{ Action = "GroundDash", RequestId = math.huge, CharacterGeneration = 1, Direction = w.Vector3.xAxis },
		{ Action = "GroundDash", RequestId = -5, CharacterGeneration = 1, Direction = w.Vector3.xAxis },
		{ Action = "GroundDash", RequestId = 1.5, CharacterGeneration = 1, Direction = w.Vector3.xAxis },
		{ Action = "GroundDash", RequestId = 11, CharacterGeneration = 1, Direction = w.Vector3.new(0 / 0, 0, 0) },
		{ Action = "GroundDash", RequestId = 12, CharacterGeneration = 1, Direction = w.Vector3.zero },
		{ Action = "GroundDash", RequestId = 13, CharacterGeneration = 1, Direction = "north" },
		{ Action = "GroundDash", RequestId = 14, CharacterGeneration = 99, Direction = w.Vector3.xAxis },
		{ Action = "TreeHop", RequestId = 15, CharacterGeneration = 1, TargetNode = w.Player },
		{ Action = "TreeHop", RequestId = 16, CharacterGeneration = 1 },
		{ Action = "WallRunStart", RequestId = 17, CharacterGeneration = 1, WallSide = "Up" },
		{ Action = {}, RequestId = 18, CharacterGeneration = 1 },
	}
	for _, request in bad do send(w, w.Player, request) w.Step(0.3) end
	Near(w.ServerStamina(), 100, 0.01, "no costs")
	Check(w.CharacterAttribute("IsDashing") ~= true, "no dash")
	-- The player can still play afterwards.
	w.Walk(0, -1)
	w.Engine.Tap("Q")
	w.Step(0.3)
	Check(w.Engine.Traffic.ToServer > 0, "still works")
end)

H.Test("security: duplicates, floods and impossible actions", function()
	local w = H.Start({ NoCourse = true })
	local dash = { Action = "GroundDash", RequestId = 1000, CharacterGeneration = 1, Direction = w.Vector3.xAxis }
	send(w, w.Player, dash) send(w, w.Player, dash) send(w, w.Player, dash)
	w.Step(0.2)
	Near(w.ServerStamina(), 78, 0.01, "duplicate paid once")
	send(w, w.Player, { Action = "DoubleJump", RequestId = 1001, CharacterGeneration = 1 })
	send(w, w.Player, { Action = "WallRunStart", RequestId = 1002, CharacterGeneration = 1, WallSide = "Left" })
	send(w, w.Player, { Action = "WallJump", RequestId = 1003, CharacterGeneration = 1 })
	send(w, w.Player, { Action = "GroundDash", RequestId = 1004, CharacterGeneration = 1, Direction = w.Vector3.xAxis })
	w.Step(0.5)
	Near(w.ServerStamina(), 78, 0.01, "impossible actions cost nothing")
	local before = w.Engine.Traffic.ToClient
	for index = 1, 500 do
		send(w, w.Player, { Action = "SprintStart", RequestId = 2000 + index, CharacterGeneration = 1 })
	end
	w.Step(0.5)
	Check(w.Engine.Traffic.ToClient - before < 40, "flood is answered rarely: " .. w.Engine.Traffic.ToClient - before)
end)

H.Test("two players: separate stamina, cooldowns and cleanup", function()
	local w = H.Start({ NoCourse = true })
	local other = w.Engine.AddPlayer("Other")
	w.Engine.SpawnPlayer(other)
	w.Step(0.5)
	other.Character:PivotTo(w.CFrame.new(50, 3, 50))
	w.Step(0.5)
	w.Engine.Tap("Q")
	w.Step(0.2)
	local function stamina(player)
		local value
		w.OnServer(function() value = player:GetAttribute("Stamina") end)
		return value
	end
	Near(stamina(w.Player), 78, 0.01, "first player paid")
	Near(stamina(other), 100, 0.01, "second player did not")
	send(w, other, { Action = "GroundDash", RequestId = 1, CharacterGeneration = 1, Direction = w.Vector3.xAxis })
	w.Step(0.1)
	Near(stamina(other), 78, 0.01, "own cooldown")
	Near(stamina(w.Player), 78, 0.01, "unchanged")
	local before = w.Engine.OpenConnections()
	w.Engine.RemovePlayer(other)
	w.Step(0.5)
	Check(w.Engine.OpenConnections() < before, "connections of the leaving player are closed")
	send(w, w.Player, { Action = "SprintStop", RequestId = 5000, CharacterGeneration = 1 })
	w.Step(1)
end)

H.Test("speed cheat is pulled back", function()
	local w = H.Start({ NoCourse = true })
	w.Walk(0, -1)
	w.Step(2)
	Near(-w.Velocity().Z, 16, 0.5, "normal walking is not touched")
	local from = w.Position().Z
	w.Step(2, function()
		local root = w.Root()
		root.CFrame = root.CFrame + w.Vector3.new(0, 0, -2.5)
	end)
	Check(from - w.Position().Z < 200, "moved " .. from - w.Position().Z .. " studs with a 150 studs/s cheat")
end)
