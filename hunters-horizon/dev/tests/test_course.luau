local H = ...
local Check, Near = H.Check, H.Near

-- Course coordinates: right, up, forward from the spawn platform.
local function course(w)
	local c = {}
	function c.Place(right, up, forward)
		w.Place(right, 61 + up + 3.2, 900 - forward)
		w.OnServer(function() w.Service("ResourceService").RestoreStamina(w.Player, 1000) end)
		w.Step(0.6)
	end
	function c.At() local p = w.Position() return p.X, p.Y - 61 - 3, 900 - p.Z end
	function c.State() return w.Controller("MovementController").GetMovementState() end
	function c.Forward() w.Walk(0, -1) end
	function c.RunUntil(forward, limit)
		return w.Until(limit or 5, function() local _, _, f = c.At() return f >= forward end)
	end
	function c.OnTop(right, up, forward, half)
		local r, u, f = c.At()
		return math.abs(r - right) <= half + 1 and math.abs(f - forward) <= half + 1 and math.abs(u - up) < 0.4 and w.Humanoid().FloorMaterial.Name ~= "Air"
	end
	return c
end

H.Test("course is built once, only from Blender models", function()
	local w = H.Start({})
	Check(#w.Engine.Warnings == 0, "warning: " .. tostring(w.Engine.Warnings[1]))
	local folder = w.Workspace.Testing.MovementCourse.GeneratedCourse
	local visible, trees, branches, nodes, arches = 0, 0, 0, 0, 0
	local tags = w.Engine.game:GetService("CollectionService")
	for _, item in folder:GetDescendants() do
		if item:IsA("BasePart") and not item:IsA("MeshPart") then
			Check(item.Transparency == 1, "visible part " .. item:GetFullName())
		end
		if item:IsA("MeshPart") then visible += 1 Check(item.Anchored, "anchored") end
		if item.Name == "HH_TestTree" then trees += 1 end
		if item.Name == "HH_TestArch" then arches += 1 end
		if item.Name == "HH_TestBranch" then branches += 1 end
		if tags:HasTag(item, "TreeHopNode") then nodes += 1 end
	end
	Check(arches == 2, "start and finish arch")
	Check(visible > 40, "models " .. visible)
	Check(trees == 6 and branches == 7 and nodes == 7, string.format("trees %d branches %d nodes %d", trees, branches, nodes))
	Check(#tags:GetTagged("LockOnTarget") == 4, "targets")
	local x, y, z = w.Position().X, w.Position().Y, w.Position().Z
	Near(x, 0, 0.5, "spawn x") Near(y, 64, 0.5, "spawn y") Near(z, 900, 0.5, "spawn z")
	-- A second run replaces the first course.
	local count = #folder:GetChildren()
	local setup = w.Engine.game:GetService("ServerScriptService").HuntersHorizon.Testing.MovementTestSetup
	w.Engine.RunScript(setup, "server")
	Check(#w.Workspace.Testing.MovementCourse:GetChildren() == 1, "one course")
	Check(#w.Workspace.Testing.MovementCourse.GeneratedCourse:GetChildren() == count, "same size")
end)

H.Test("double-jump platform: one jump is too low, two are enough", function()
	for _, double in { false, true } do
		local w = H.Start({})
		local c = course(w)
		c.Place(0, 0, 102)
		c.Forward()
		w.Engine.KeyDown("Space") w.Step(0.1) w.Engine.KeyUp("Space")
		w.Step(0.12)
		if double then w.Engine.Tap("Space") end
		local reached = w.Until(2, function() return c.OnTop(0, 10, 121, 10) end) ~= nil
		Check(reached == double, "double " .. tostring(double) .. " reached " .. tostring(reached))
	end
end)

H.Test("dash gap: sprint jumps are too short, an air dash crosses it", function()
	for _, plan in { "sprint", "sprintjump", "doublejump", "dash", "walkdash" } do
		local w = H.Start({})
		local c = course(w)
		c.Place(0, 10, 114)
		c.Forward()
		if plan ~= "walkdash" then w.Engine.KeyDown("LeftShift") end
		c.RunUntil(130.5)
		local expected = plan == "dash" or plan == "walkdash"
		if plan ~= "sprint" then
			w.Engine.KeyDown("Space") w.Step(0.05) w.Engine.KeyUp("Space")
			w.Step(0.1)
		end
		if plan == "doublejump" then w.Step(0.04) w.Engine.Tap("Space") end
		if expected then w.Engine.Tap("Q") end
		local reached = w.Until(2, function() return c.OnTop(0, 10, 155, 10) end) ~= nil
		Check(reached == expected, plan .. ": reached " .. tostring(reached))
	end
end)

H.Test("thin wall stops the dash", function()
	local w = H.Start({})
	local c = course(w)
	c.Place(0, 10, 168)
	c.Forward()
	w.Engine.Tap("Q")
	w.Step(0.6)
	local _, _, forward = c.At()
	Check(forward < 175, "stopped at " .. forward)
end)

for index, section in {
	{ Name = "left corridor", From = { 0, 10, 172 }, Edge = 184, To = { 0, 7, 230 } },
	{ Name = "right corridor", From = { 0, 7, 224 }, Edge = 239, To = { 0, 4, 285 } },
} do
	H.Test("wall-run " .. section.Name, function()
		local w = H.Start({})
		local c = course(w)
		local offset = if index == 1 then -1.5 else 1.5
		if index == 1 then
			-- Walk around the thin wall first.
			c.Place(-1.5, 10, 177)
		else
			c.Place(offset, section.From[2], section.From[3])
		end
		c.Forward()
		w.Engine.KeyDown("LeftShift")
		c.RunUntil(section.Edge)
		w.Engine.KeyDown("Space")
		Check(w.Until(0.5, function() return c.State() == "WallRunning" end), "starts")
		w.Until(2, function() return c.State() ~= "WallRunning" end)
		w.Engine.KeyUp("Space")
		Check(w.Until(2, function() return c.OnTop(section.To[1], section.To[2], section.To[3], 10) end), "reaches the platform")
	end)
end

H.Test("wall jump reaches the side platform", function()
	local w = H.Start({})
	local c = course(w)
	c.Place(-1.5, 4, 279)
	c.Forward()
	w.Engine.KeyDown("LeftShift")
	c.RunUntil(294)
	w.Engine.KeyDown("Space")
	Check(w.Until(0.5, function() return c.State() == "WallRunning" end), "starts")
	c.RunUntil(313)
	Check(c.State() == "WallRunning", "still running")
	w.Engine.KeyUp("Space") w.Step(0.03) w.Engine.KeyDown("Space") w.Engine.KeyUp("Space")
	w.Engine.CameraYaw = math.rad(-35) -- steer to the right
	Check(w.Until(2, function() return c.OnTop(12, 8, 331, 10) end), "lands on the side platform")
end)

for _, hip in { 1.4, 2, 2.9 } do
	H.Test("five tree hops and the finish, hip height " .. hip, function()
		local w = H.Start({ Configure = function(world) world.Engine.AvatarHipHeight = hip end })
		local c = course(w)
		w.Place(12, 61 + 8 + hip + 1.2, 900 - 336)
		w.OnServer(function() w.Service("ResourceService").SetMaxStamina(w.Player, 200) w.Service("ResourceService").RestoreStamina(w.Player, 200) end)
		c.Forward() w.Walk()
		w.Step(0.5)
		w.Engine.CameraPitch = math.rad(-5)
		local cancels = {}
		w.Controller("MovementController").ActionCancelled.Connect(function(a, r) table.insert(cancels, a .. ":" .. r) end)
		for index = 1, 5 do
			local marked = w.Until(3, function() return w.Controller("MovementController").GetTreeHopCandidate() ~= nil end)
			Check(marked ~= nil, "branch " .. index .. " is marked")
			w.Engine.Tap("E")
			w.Until(0.2, function() return c.State() == "TreeHopping" end)
			w.Until(1, function() return c.State() ~= "TreeHopping" end)
			w.Step(0.4)
			local forward = 900 - w.Position().Z
			Near(forward, 353 + 20 * (index - 1), 2.6, "branch " .. index .. " forward")
			Near(w.Position().Y - 61 - hip - 1, 8 + 3.5 * index, 0.4, "branch " .. index .. " height")
		end
		Check(#cancels == 0, table.concat(cancels, ", "))
		c.Forward()
		w.Engine.KeyDown("LeftShift")
		w.Step(0.1)
		w.Engine.KeyDown("Space") w.Step(0.1) w.Engine.KeyUp("Space")
		local hint = w.Until(2, function() local p = w.Position() return math.abs(p.Y - 61 - hip - 1 - 21.5) < 0.4 and w.Humanoid().FloorMaterial.Name ~= "Air" end)
		Check(hint ~= nil, "reaches the finish")
		local pad = w.Until(3, function() return 900 - w.Position().Z < 20 end)
		Check(pad ~= nil, "back to the start through the open arch")
	end)
end

H.Test("test branches: blocked is never offered, breaking one ends the hop", function()
	local w = H.Start({})
	w.Place(84, 65, 900)
	w.Walk(0.8, 0.6) w.Walk()
	w.Step(0.5)
	local controller = w.Controller("MovementController")
	local seen = false
	w.Step(1, function() local node = controller.GetTreeHopCandidate() seen = seen or (node ~= nil and node.WorldPosition.Z > 900) end)
	Check(not seen, "blocked branch was offered")
	w.Walk(0.8, -0.6) w.Step(0.05) w.Walk()
	w.Step(0.5)
	Check(controller.GetTreeHopCandidate() ~= nil, "the other branch is offered")
	w.Engine.Tap("E")
	local hopped = controller.GetMovementState() == "TreeHopping" or w.Until(0.1, function() return controller.GetMovementState() == "TreeHopping" end)
	Check(hopped, "hop starts")
	w.Step(1.5)
	Check(controller.GetMovementState() == "Idle", "safe: " .. controller.GetMovementState())
	Check(w.Position().Y < 66, "fell")
	w.Step(2)
	w.Place(84, 65, 900)
	w.Walk(0.8, -0.6) w.Step(0.05) w.Walk()
	w.Step(0.5)
	Check(controller.GetTreeHopCandidate() ~= nil, "branch returns")
end)

H.Test("target range: all targets, hiding place, respawn", function()
	local w = H.Start({})
	w.Walk(-1, 0) w.Walk()
	w.Step(0.5)
	local lock = w.Controller("LockOnController")
	local names = {}
	w.Engine.Tap("R")
	Check(lock.GetTarget() ~= nil, "first target")
	for _ = 1, 3 do
		names[lock.GetTarget().Model.Name] = true
		w.Engine.Tap("X")
		w.Step(0.6)
	end
	Check(names["Near Target"] and names["Middle Target"] and names["Far Target"], "all three can be selected")
	Check(not names["Distant Target"], "distant target is out of range")
	-- Behind the rock
	local range = w.Workspace.Testing.CameraTargets.GeneratedCourse
	local released = nil
	lock.TargetReleased.Connect(function(reason) released = reason end)
	w.Place(-5, 65, 907)
	w.Step(2)
	Check(released == "Occluded", "released: " .. tostring(released))
	-- Pads
	w.Place(0, 65, 900)
	w.Walk(-1, 0) w.Walk() w.Step(0.5)
	w.Engine.Tap("R")
	w.Place(16, 65, 906)
	w.Step(0.5)
	local health
	w.OnServer(function() health = lock.GetTarget().Model:GetAttribute("TargetHealth") end)
	Check(health == 50, "pad hits targets: " .. tostring(health))
	w.Place(16, 65, 900)
	w.Step(1.6)
	w.Place(16, 65, 906)
	w.Step(0.5)
	Check(lock.GetTarget() == nil and released == "TargetDied", "died: " .. tostring(released))
	w.Step(8)
	Check(#range:GetChildren() == 4, "targets are back: " .. #range:GetChildren())
	w.Place(16, 65, 894)
	w.Step(0.3)
	Check(#range:GetChildren() == 1, "removed")
	w.Step(7)
	Check(#range:GetChildren() == 4, "back again")
end)

H.Test("pads: damage, heal, stun, slow, lock, stamina, new character", function()
	local w = H.Start({})
	local function pad(x, side) w.Place(x, 65, 900 - side * 6) w.Step(0.2) end
	pad(26, -1) Near(w.Humanoid().Health, 80, 0.1, "damage")
	pad(26, 1) Near(w.Humanoid().Health, 100, 0.1, "heal")
	pad(36, -1) Check(w.CharacterAttribute("IsStunned") == true, "stun") w.Step(2) Check(not w.CharacterAttribute("IsStunned"), "stun ends")
	pad(36, 1) w.Step(0.1) Near(w.Humanoid().WalkSpeed, 8, 0.1, "slow") w.Step(4) Near(w.Humanoid().WalkSpeed, 16, 0.1, "slow ends")
	pad(46, -1) Check(w.CharacterAttribute("IsMovementLocked") == true, "lock") w.Step(2) Check(not w.CharacterAttribute("IsMovementLocked"), "lock ends")
	pad(46, 1) Check(w.ServerStamina() < 11, "drained " .. w.ServerStamina())
	pad(56, -1) Near(w.ServerStamina(), 150, 0.1, "more stamina")
	local old = w.Character()
	pad(56, 1)
	w.Step(1)
	Check(w.Character() ~= old, "new character")
	Near(w.Position().Z, 900, 1, "back at the spawn")
end)

H.Test("falling brings the player back to the last platform", function()
	local w = H.Start({})
	w.Place(0, 75, 900 - 121)
	w.Step(0.5)
	w.Place(40, 60, 900 - 150)
	local back = w.Until(3, function() return math.abs(w.Position().Z - 779) < 3 and math.abs(w.Position().X) < 3 end)
	Check(back ~= nil, "returned")
	Check(w.Humanoid().Health == 100, "alive")
end)

H.Test("missing and badly scaled models are reported, the game still works", function()
	local w = H.Start({ NoModels = true })
	Check(#w.Engine.Warnings == 1 and string.find(w.Engine.Warnings[1], "HH_TestPlatform (not found)", 1, true), "report")
	w.Walk(0, -1) w.Step(0.5)
	Near(w.Velocity().Magnitude, 16, 0.5, "movement works")
	w = H.Start({ MissingModels = { "HH_TestArch", "HH_TestRock", "HH_TestTree", "HH_TestBranch", "HH_TestTarget", "HH_TestWall" } })
	Check(string.find(w.Engine.Warnings[1], "HH_TestTarget", 1, true), "lists them")
	Near(w.Position().Y, 64, 0.5, "course exists")
	w = H.Start({ ModelScale = 0.01 })
	Check(string.find(w.Engine.Warnings[1], "times too large", 1, true), "scale report: " .. tostring(w.Engine.Warnings[1]))
	Near(w.Position().Y, 64, 0.5, "course exists")
	for _, item in w.Workspace.Testing.MovementCourse.GeneratedCourse:GetChildren() do
		if item.Name == "HH_TestTree" then Near(item:GetExtentsSize().Y, 35, 0.5, "corrected") end
	end
end)

H.Test("commands and routes from the acceptance tests", function()
	local w = H.Start({})
	local game = w.Engine.game
	local function client(source)
		local fn = assert(loadstring(source))
		setfenv(fn, setmetatable({ game = game, Vector3 = w.Vector3 }, { __index = getfenv(0) }))
		w.Engine.AsSide("client", fn)
		w.Step(0.5)
	end
	-- 57: walk right from the farthest target.
	w.Walk(-1, 0) w.Walk() w.Step(0.5)
	local lock = w.Controller("LockOnController")
	w.Engine.Tap("R")
	for _ = 1, 3 do if lock.GetTarget().Model.Name ~= "Far Target" then w.Engine.Tap("X") w.Step(0.5) end end
	Check(lock.GetTarget().Model.Name == "Far Target", "far target")
	local reason
	lock.TargetReleased.Connect(function(r) reason = r end)
	w.Engine.CameraYaw = math.rad(90)
	w.Engine.Move = w.Vector3.new(0, 0, 1)
	w.Until(8, function() return reason ~= nil end)
	Check(reason == "OutOfRange", "released: " .. tostring(reason) .. " at " .. w.Position().X)
	w.Walk()
	w.Place(0, 65, 900)
	w.Step(1)
	-- 76: invalid requests
	client('game.ReplicatedStorage.HuntersHorizon.Remotes.Movement.MovementRequest:FireServer({Action = "GroundDash", RequestId = 0/0, CharacterGeneration = 1, Direction = Vector3.new(0/0, 0, 0)}) game.ReplicatedStorage.HuntersHorizon.Remotes.Movement.MovementRequest:FireServer("nonsense")')
	Near(w.ServerStamina(), 100, 0.01, "invalid requests are free")
	-- 75: duplicates
	client('local r = game.ReplicatedStorage.HuntersHorizon.Remotes.Movement.MovementRequest local g = game.Players.LocalPlayer.Character:GetAttribute("CharacterGeneration") for i = 1, 5 do r:FireServer({Action = "GroundDash", RequestId = 999999, CharacterGeneration = g, Direction = Vector3.zAxis}) end')
	Near(w.ServerStamina(), 78, 0.01, "one cost")
	-- 10: death from the server
	local old = w.Character()
	w.OnServer(function() for _, p in game:GetService("Players"):GetPlayers() do p.Character:FindFirstChildOfClass("Humanoid").Health = 0 end end)
	w.Step(6)
	Check(w.Character() ~= old and w.Humanoid().Health == 100, "respawned")
end)
