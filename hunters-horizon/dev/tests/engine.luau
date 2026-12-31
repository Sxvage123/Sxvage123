-- A small offline imitation of the Roblox engine. It runs the real, unchanged
-- project scripts, so that logic mistakes are found before Studio is opened.
-- It is an approximation: Roblox Studio stays the final judge.
local Types, CLASSES, ENUMS = ...
local Vector3, Vector2, CFrame, UDim2 = Types.Vector3, Types.Vector2, Types.CFrame, Types.UDim2
local Enum = Types.createEnum(ENUMS)
local typeof = Types.typeof

local Engine = {
	Latency = 0, -- one-way network delay in seconds
	Deferred = false, -- Workspace.SignalBehavior = Deferred
	Errors = {},
	Warnings = {},
	Prints = {},
	Enum = Enum,
}

------------------------------------------------------------------ scheduler
local clock = 1000
local SIDE = "server"
local timeline = {}
local sequence = 0
local deferredQueue = {}
local threadSide = setmetatable({}, { __mode = "k" })
local cancelled = setmetatable({}, { __mode = "k" })

function Engine.Now() return clock end
function Engine.Side() return SIDE end

local function resume(thread, ...)
	if cancelled[thread] or coroutine.status(thread) == "dead" then return end
	local previous = SIDE
	SIDE = threadSide[thread] or SIDE
	local ok, message = coroutine.resume(thread, ...)
	SIDE = previous
	if not ok then
		table.insert(Engine.Errors, tostring(message) .. "\n" .. debug.traceback(thread))
	end
end
local function spawnThread(side, fn, ...)
	local thread = if type(fn) == "thread" then fn else coroutine.create(fn)
	threadSide[thread] = threadSide[thread] or side
	resume(thread, ...)
	return thread
end
local function schedule(time, side, fn, ...)
	sequence += 1
	local entry = { Time = time, Order = sequence, Side = side, Fn = fn, Args = table.pack(...) }
	-- Insertion sort from the end: most entries are added in order.
	local index = #timeline
	while index > 0 and timeline[index].Time > time do index -= 1 end
	table.insert(timeline, index + 1, entry)
	return entry
end
function Engine.AsSide(side, fn, ...)
	return spawnThread(side, fn, ...)
end
local function flushDeferred()
	local guard = 0
	while #deferredQueue > 0 do
		guard += 1
		assert(guard < 1000, "deferred events never settle")
		local batch = deferredQueue
		deferredQueue = {}
		for _, entry in batch do spawnThread(entry.Side, entry.Fn, table.unpack(entry.Args, 1, entry.Args.n)) end
	end
end
Engine.Flush = flushDeferred

local task = {}
function task.spawn(fn, ...) return spawnThread(SIDE, fn, ...) end
function task.defer(fn, ...)
	local thread = if type(fn) == "thread" then fn else coroutine.create(fn)
	threadSide[thread] = SIDE
	schedule(clock, SIDE, thread, ...)
	return thread
end
function task.delay(seconds, fn, ...)
	local thread = if type(fn) == "thread" then fn else coroutine.create(fn)
	threadSide[thread] = SIDE
	schedule(clock + seconds, SIDE, thread, ...)
	return thread
end
function task.wait(seconds)
	local started = clock
	local thread = coroutine.running()
	schedule(clock + math.max(seconds or 0, 1e-6), SIDE, thread)
	coroutine.yield()
	return clock - started
end
function task.cancel(thread) cancelled[thread] = true end
Engine.task = task

------------------------------------------------------------------ signals
local signalMethods = {}
local signalMt = { __typeName = "RBXScriptSignal", __index = signalMethods }
local connectionMt = { __typeName = "RBXScriptConnection" }
local openConnections = 0
connectionMt.__index = {
	Disconnect = function(self)
		if self.Connected then
			self.Connected = false
			openConnections -= 1
			local list = self.Signal.List
			local index = table.find(list, self)
			if index ~= nil then
				list = table.clone(list)
				table.remove(list, index)
				self.Signal.List = list
			end
		end
	end,
}
function Engine.OpenConnections() return openConnections end
local function newSignal(name) return setmetatable({ Name = name, List = {} }, signalMt) end
function signalMethods.Connect(self, fn)
	assert(type(fn) == "function", "Connect needs a function")
	local connection = setmetatable({ Signal = self, Fn = fn, Side = SIDE, Connected = true }, connectionMt)
	openConnections += 1
	self.List = table.clone(self.List)
	table.insert(self.List, connection)
	return connection
end
function signalMethods.Once(self, fn)
	local connection
	connection = self:Connect(function(...)
		connection:Disconnect()
		fn(...)
	end)
	return connection
end
function signalMethods.Wait(self)
	local thread = coroutine.running()
	self:Once(function(...) task.spawn(thread, ...) end)
	return coroutine.yield()
end
local function fire(signal, side, ...)
	for _, connection in signal.List do
		if connection.Connected and (side == nil or connection.Side == side) then
			if Engine.Deferred then
				local args = table.pack(...)
				table.insert(deferredQueue, {
					Side = connection.Side,
					Fn = function(...) if connection.Connected then connection.Fn(...) end end,
					Args = args,
				})
			else
				spawnThread(connection.Side, connection.Fn, ...)
			end
		end
	end
end
Engine.Fire = fire
Engine.NewSignal = newSignal

------------------------------------------------------------------ instances
local data = setmetatable({}, { __mode = "k" })
local instMt = { __typeName = "Instance" }
local methods = {}
local tagged = {}
local tagSignals = {}
local collidersDirty = true
local worldVersion = 0
local Workspace

local DEFAULTS = {
	Instance = { Archivable = true },
	Humanoid = {
		Health = 100, MaxHealth = 100, WalkSpeed = 16, JumpPower = 50, JumpHeight = 7.2, UseJumpPower = true,
		HipHeight = 2, AutoRotate = true, FloorMaterial = Enum.Material.Air, RigType = Enum.HumanoidRigType.R15,
		DisplayName = "", Jump = false,
	},
	BasePart = {
		Size = Vector3.new(4, 1, 2), CFrame = CFrame.identity, CanCollide = true, CanQuery = true, CanTouch = true,
		Anchored = false, Transparency = 0, CollisionGroup = "Default", AssemblyLinearVelocity = Vector3.zero,
		AssemblyAngularVelocity = Vector3.zero, Material = Enum.Material.Plastic,
	},
	MeshPart = { TextureID = "" },
	Camera = { CFrame = CFrame.identity, Focus = CFrame.identity, FieldOfView = 70, ViewportSize = Vector2.new(1920, 1080), CameraType = Enum.CameraType.Custom },
	GuiObject = {
		Size = UDim2.new(0, 100, 0, 100), Position = UDim2.new(), AnchorPoint = Vector2.zero, Visible = true, BackgroundTransparency = 0,
		AbsoluteSize = Vector2.new(1920, 1022), AbsolutePosition = Vector2.zero, ZIndex = 1, BorderSizePixel = 1,
		AutomaticSize = Enum.AutomaticSize.None, BackgroundColor3 = Types.Color3.fromHex("a3a2a5"),
	},
	ScreenGui = { ResetOnSpawn = true, Enabled = true },
	UIScale = { Scale = 1 }, UIStroke = { Thickness = 1, Enabled = true },
	BaseScript = { Enabled = true }, LuaSourceContainer = {}, Script = { Source = "" }, ModuleScript = { Source = "" },
	Constraint = { Enabled = true }, LinearVelocity = { VectorVelocity = Vector3.zero, PlaneVelocity = Vector2.zero, VelocityConstraintMode = Enum.VelocityConstraintMode.Vector },
	Attachment = { CFrame = CFrame.identity },
	Workspace = { Gravity = 196.2, StreamingEnabled = true, FallenPartsDestroyHeight = -500 },
	Player = { DisplayName = "Test Hunter", CameraMinZoomDistance = 0.5, CameraMaxZoomDistance = 128 },
	StarterPlayer = { CharacterUseJumpPower = true, CharacterJumpPower = 50, CharacterWalkSpeed = 16, EnableMouseLockOption = true, CameraMaxZoomDistance = 128, CameraMinZoomDistance = 0.5 },
	UserInputService = { MouseBehavior = Enum.MouseBehavior.Default, MouseIconEnabled = true, KeyboardEnabled = true, MouseEnabled = true, TouchEnabled = false, GamepadEnabled = false },
}
local BY_TYPE = {
	number = 0, boolean = false, string = "", Vector3 = Vector3.zero, Vector2 = Vector2.zero, CFrame = CFrame.identity,
	UDim2 = UDim2.new(), UDim = Types.UDim.new(), Color3 = Types.Color3.new(1, 1, 1),
}

local function isA(className, target)
	local current = className
	while current ~= nil do
		if current == target then return true end
		local class = CLASSES[current]
		current = if class ~= nil then class.Super else nil
	end
	return false
end
local function findMember(className, key)
	local current = className
	while current ~= nil do
		local class = CLASSES[current]
		if class == nil then return nil end
		if class.Members[key] ~= nil then return class.Members[key] end
		current = class.Super
	end
	return nil
end
local function getDefault(className, key)
	local current = className
	while current ~= nil do
		local defaults = DEFAULTS[current]
		if defaults ~= nil and defaults[key] ~= nil then return defaults[key] end
		current = CLASSES[current].Super
	end
	return BY_TYPE[findMember(className, key)]
end

local function getSignal(self, key)
	local signals = data[self].Signals
	if signals[key] == nil then signals[key] = newSignal(key) end
	return signals[key]
end
Engine.GetSignal = getSignal

local function isInWorkspace(self)
	while self ~= nil do
		if self == Workspace then return true end
		self = data[self].Parent
	end
	return false
end

local function eachDescendant(self, fn)
	for _, child in table.clone(data[self].Children) do
		fn(child)
		eachDescendant(child, fn)
	end
end

local function setParent(self, parent)
	local d = data[self]
	assert(not d.Destroyed or parent == nil, "The Parent property of " .. d.Props.Name .. " is locked")
	local old = d.Parent
	if old == parent then return end
	if old ~= nil then
		local children = data[old].Children
		table.remove(children, table.find(children, self))
	end
	-- Tag signals describe membership in the DataModel.
	d.Parent = parent
	collidersDirty = true
	worldVersion += 1
	if parent ~= nil then
		table.insert(data[parent].Children, self)
		if data[parent].Signals.ChildAdded then fire(data[parent].Signals.ChildAdded, nil, self) end
		local ancestor = parent
		while ancestor ~= nil do
			local signal = data[ancestor].Signals.DescendantAdded
			if signal ~= nil then
				fire(signal, nil, self)
				eachDescendant(self, function(child) fire(signal, nil, child) end)
			end
			ancestor = data[ancestor].Parent
		end
	end
	local function refresh(instance)
		local entry = data[instance]
		local inGame = Engine.game ~= nil and instance ~= Engine.game and methods.IsDescendantOf(instance, Engine.game)
		if inGame ~= entry.InGame then
			entry.InGame = inGame
			for tag in entry.Tags do
				local signals = tagSignals[tag]
				if inGame then
					tagged[tag] = tagged[tag] or {}
					tagged[tag][instance] = true
					if signals then fire(signals.Added, nil, instance) end
				else
					if tagged[tag] then tagged[tag][instance] = nil end
					if signals then fire(signals.Removed, nil, instance) end
				end
			end
		end
	end
	refresh(self)
	eachDescendant(self, refresh)
	if d.Signals.AncestryChanged then fire(d.Signals.AncestryChanged, nil, self, parent) end
end

-- What the server sees of a character arrives late, like in a real game.
local function getServerView(self, key)
	local history = data[self].History
	if history == nil or SIDE ~= "server" or Engine.Latency <= 0 then return nil end
	local time = clock - Engine.Latency
	for index = #history, 1, -1 do
		if history[index].Time <= time then return history[index][key] end
	end
	return if history[1] then history[1][key] else nil
end

local computed = {}
computed.BasePart = {
	Position = { function(self) return self.CFrame.Position end, function(self, value) self.CFrame = self.CFrame.Rotation + value end },
}
local function attachmentWorld(self)
	local parent = data[self].Parent
	local frame = data[self].Props.CFrame or CFrame.identity
	if parent ~= nil and isA(data[parent].Class, "BasePart") then return parent.CFrame * frame end
	return frame
end
computed.Attachment = {
	Position = { function(self) return self.CFrame.Position end, function(self, v) self.CFrame = self.CFrame.Rotation + v end },
	WorldCFrame = { attachmentWorld, function(self, v)
		local parent = data[self].Parent
		self.CFrame = if parent ~= nil and isA(data[parent].Class, "BasePart") then parent.CFrame:ToObjectSpace(v) else v
	end },
	WorldPosition = { function(self) return attachmentWorld(self).Position end, function(self, v)
		local world = attachmentWorld(self)
		self.WorldCFrame = world.Rotation + v
	end },
}
local function getComputed(className, key)
	for base, list in computed do
		if list[key] ~= nil and isA(className, base) then return list[key] end
	end
	return nil
end

instMt.__index = function(self, key)
	local d = data[self]
	if methods[key] ~= nil then return methods[key] end
	if key == "Parent" then return d.Parent end
	if key == "ClassName" then return d.Class end
	local late = getServerView(self, key)
	if late ~= nil then return late end
	local special = getComputed(d.Class, key)
	if special ~= nil then return special[1](self) end
	local value = d.Props[key]
	if value ~= nil then return value end
	local member = findMember(d.Class, key)
	if member ~= nil then
		if string.sub(member, 1, 15) == "RBXScriptSignal" then return getSignal(self, key) end
		return getDefault(d.Class, key)
	end
	for _, child in d.Children do
		if data[child].Props.Name == key then return child end
	end
	error(string.format("%s is not a valid member of %s \"%s\"", tostring(key), d.Class, d.Props.Name), 2)
end
instMt.__newindex = function(self, key, value)
	local d = data[self]
	if key == "Parent" then setParent(self, value) return end
	if findMember(d.Class, key) == nil then
		error(string.format("%s is not a valid member of %s \"%s\"", tostring(key), d.Class, d.Props.Name), 2)
	end
	local wanted = findMember(d.Class, key)
	if (wanted == "number" or wanted == "string" or wanted == "boolean" or BY_TYPE[wanted] ~= nil) and typeof(value) ~= wanted then
		error(string.format("%s.%s expects %s, got %s", d.Class, key, wanted, typeof(value)), 2)
	end
	if wanted == "number" and value ~= value then
		error(string.format("%s.%s was set to NaN", d.Class, key), 2)
	end
	if typeof(value) == "Vector3" and value.X ~= value.X then
		error(string.format("%s.%s was set to a NaN vector", d.Class, key), 2)
	end
	local special = getComputed(d.Class, key)
	if special ~= nil then special[2](self, value) return end
	local old = self[key]
	if key == "Health" and d.Class == "Humanoid" then
		value = math.clamp(value, 0, self.MaxHealth)
	end
	d.Props[key] = value
	if old ~= value then
		if key == "CanCollide" or key == "CanQuery" or key == "Size" or (key == "CFrame" and isA(d.Class, "BasePart") and self.Anchored) then
			collidersDirty = true
		end
		local signal = d.PropSignals[key]
		if signal ~= nil then fire(signal, nil) end
		if key == "Health" and d.Class == "Humanoid" and value <= 0 then Engine.OnHumanoidDied(self) end
	end
end
instMt.__tostring = function(self) return data[self].Props.Name end

local function create(className)
	assert(CLASSES[className] ~= nil, "Unknown class " .. tostring(className))
	local self = setmetatable({}, instMt)
	data[self] = {
		Class = className, Props = { Name = className }, Children = {}, Parent = nil,
		Attrs = { server = {}, client = {} }, AttrSignals = {}, PropSignals = {}, Signals = {}, Tags = {}, InGame = false,
	}
	return self
end
Engine.Create = create
Engine.Data = data
Engine.IsA = isA

function methods.IsA(self, className) return isA(data[self].Class, className) end
function methods.GetChildren(self) return table.clone(data[self].Children) end
function methods.GetDescendants(self)
	local list = {}
	eachDescendant(self, function(child) table.insert(list, child) end)
	return list
end
function methods.FindFirstChild(self, name, recursive)
	for _, child in data[self].Children do
		if data[child].Props.Name == name then return child end
	end
	if recursive then
		for _, child in data[self].Children do
			local found = methods.FindFirstChild(child, name, true)
			if found ~= nil then return found end
		end
	end
	return nil
end
function methods.FindFirstChildOfClass(self, className)
	for _, child in data[self].Children do
		if data[child].Class == className then return child end
	end
	return nil
end
function methods.FindFirstChildWhichIsA(self, className, recursive)
	for _, child in if recursive then methods.GetDescendants(self) else data[self].Children do
		if methods.IsA(child, className) then return child end
	end
	return nil
end
function methods.GetBoundingBox(self) -- models in the tests are never rotated
	local low, high
	for _, part in methods.GetDescendants(self) do
		if methods.IsA(part, "BasePart") then
			local a, b = part.Position - part.Size / 2, part.Position + part.Size / 2
			low = if low then low:Min(a) else a
			high = if high then high:Max(b) else b
		end
	end
	return CFrame.new((low + high) / 2), high - low
end
function methods.FindFirstAncestor(self, name)
	local current = data[self].Parent
	while current ~= nil do
		if data[current].Props.Name == name then return current end
		current = data[current].Parent
	end
	return nil
end
function methods.FindFirstAncestorOfClass(self, className)
	local current = data[self].Parent
	while current ~= nil do
		if data[current].Class == className then return current end
		current = data[current].Parent
	end
	return nil
end
function methods.WaitForChild(self, name, timeout)
	local deadline = clock + (timeout or 1e9)
	while true do
		local child = methods.FindFirstChild(self, name)
		if child ~= nil then return child end
		if clock >= deadline then return nil end
		task.wait(0.03)
	end
end
function methods.IsDescendantOf(self, ancestor)
	local current = data[self].Parent
	while current ~= nil do
		if current == ancestor then return true end
		current = data[current].Parent
	end
	return false
end
function methods.GetFullName(self)
	local parts = { data[self].Props.Name }
	local current = data[self].Parent
	while current ~= nil and current ~= Engine.game do
		table.insert(parts, 1, data[current].Props.Name)
		current = data[current].Parent
	end
	return table.concat(parts, ".")
end
function methods.Destroy(self)
	local d = data[self]
	if d.Destroyed then return end
	setParent(self, nil)
	for _, child in table.clone(d.Children) do methods.Destroy(child) end
	d.Destroyed = true
	for _, signals in { d.Signals, d.PropSignals, d.AttrSignals } do
		for _, signal in signals do
			for _, connection in signal.List do
				if connection.Connected then connection:Disconnect() end
			end
		end
	end
end
function methods.Clone(self)
	local d = data[self]
	local copy = create(d.Class)
	local c = data[copy]
	c.Props = table.clone(d.Props)
	c.Attrs = { server = table.clone(d.Attrs.server), client = table.clone(d.Attrs.client) }
	c.Tags = table.clone(d.Tags)
	c.ModelScale = d.ModelScale
	c.WorldPivot = d.WorldPivot
	local map = { [self] = copy }
	for _, child in d.Children do
		local childCopy = methods.Clone(child)
		map[child] = childCopy
		setParent(childCopy, copy)
	end
	if c.Props.PrimaryPart ~= nil then c.Props.PrimaryPart = map[c.Props.PrimaryPart] end
	return copy
end
function methods.GetPropertyChangedSignal(self, key)
	assert(findMember(data[self].Class, key), key .. " is not a property")
	local signals = data[self].PropSignals
	if signals[key] == nil then signals[key] = newSignal(key) end
	return signals[key]
end

-- Attributes: the server value reaches the client after the network delay.
local function applyAttribute(self, side, key, value)
	local store = data[self].Attrs[side]
	if store[key] == value then return end
	store[key] = value
	local signal = data[self].AttrSignals[key]
	if signal ~= nil then fire(signal, side) end
end
function methods.SetAttribute(self, key, value)
	assert(string.match(key, "^[%w_]+$"), "invalid attribute name")
	local kind = typeof(value)
	assert(value == nil or kind == "number" or kind == "string" or kind == "boolean" or kind == "Vector3", "unsupported attribute type " .. kind)
	if SIDE == "server" then
		applyAttribute(self, "server", key, value)
		if Engine.Latency > 0 then
			schedule(clock + Engine.Latency, "client", applyAttribute, self, "client", key, value)
		else
			applyAttribute(self, "client", key, value)
		end
	else
		applyAttribute(self, "client", key, value)
	end
end
function methods.GetAttribute(self, key) return data[self].Attrs[SIDE][key] end
function methods.GetAttributes(self) return table.clone(data[self].Attrs[SIDE]) end
function methods.GetAttributeChangedSignal(self, key)
	local signals = data[self].AttrSignals
	if signals[key] == nil then signals[key] = newSignal(key) end
	return signals[key]
end

------------------------------------------------------------------ models
local function parts(self)
	local list = {}
	eachDescendant(self, function(child)
		if isA(data[child].Class, "BasePart") then table.insert(list, child) end
	end)
	return list
end
local function modelBounds(self)
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, part in parts(self) do
		local half, frame = part.Size / 2, part.CFrame
		local extent = frame.XVector:Abs() * half.X + frame.YVector:Abs() * half.Y + frame.ZVector:Abs() * half.Z
		low = low:Min(frame.Position - extent)
		high = high:Max(frame.Position + extent)
	end
	return low, high
end
function methods.GetPivot(self)
	local d = data[self]
	if isA(d.Class, "BasePart") then return self.CFrame end
	local primary = d.Props.PrimaryPart
	if primary ~= nil then return primary.CFrame end
	if d.WorldPivot == nil then
		local low, high = modelBounds(self)
		d.WorldPivot = CFrame.new((low + high) / 2)
	end
	return d.WorldPivot
end
function methods.PivotTo(self, frame)
	assert(typeof(frame) == "CFrame", "CFrame expected")
	local offset = frame * methods.GetPivot(self):Inverse()
	if isA(data[self].Class, "BasePart") then self.CFrame = frame return end
	for _, part in parts(self) do
		local target = offset * (data[part].Props.CFrame or CFrame.identity)
		part.CFrame = target
		if data[part].History ~= nil then
			for _, entry in data[part].History do entry.CFrame = target end
		end
	end
	data[self].WorldPivot = frame
end
function methods.GetScale(self) return data[self].ModelScale or 1 end
function methods.ScaleTo(self, scale)
	assert(scale > 0, "scale must be positive")
	local factor = scale / methods.GetScale(self)
	local pivot = methods.GetPivot(self)
	for _, part in parts(self) do
		local relative = pivot:ToObjectSpace(part.CFrame)
		part.Size = part.Size * factor
		part.CFrame = pivot * (relative.Rotation + relative.Position * factor)
	end
	data[self].ModelScale = scale
end
function methods.GetExtentsSize(self)
	local low, high = modelBounds(self)
	return high - low
end

------------------------------------------------------------------ collision queries
local colliders = {}
local function refreshColliders()
	if not collidersDirty then return end
	collidersDirty = false
	table.clear(colliders)
	eachDescendant(Workspace, function(child)
		if isA(data[child].Class, "BasePart") and child.CanQuery then
			local size = child.Size
			table.insert(colliders, {
				Part = child, CFrame = child.CFrame, Half = size / 2, Radius = size.Magnitude / 2, Moves = not child.Anchored,
			})
		end
	end)
end
local function passes(part, params)
	if params == nil then return true end
	if params.RespectCanCollide and not part.CanCollide then return false end
	local listed = false
	for _, instance in params.FilterDescendantsInstances do
		if part == instance or methods.IsDescendantOf(part, instance) then listed = true break end
	end
	return if params.FilterType == Enum.RaycastFilterType.Exclude then not listed else listed
end

-- Sweeps a box (or a ray, when `half` is zero) along `displacement`.
local function sweep(frame, half, displacement, params)
	assert(displacement.Magnitude <= 1024, "cast is too long")
	refreshColliders()
	local best, bestTime, bestNormal = nil, math.huge, nil
	local length = displacement.Magnitude
	local reach = half.Magnitude + length
	for _, collider in colliders do
		local other = if collider.Moves then collider.Part.CFrame else collider.CFrame
		local between = other.Position - frame.Position
		if between.Magnitude > reach + collider.Radius then continue end
		if not passes(collider.Part, params) then continue end
		local axes = { other.XVector, other.YVector, other.ZVector }
		local isBox = half.Magnitude > 1e-6
		if isBox then
			table.insert(axes, frame.XVector) table.insert(axes, frame.YVector) table.insert(axes, frame.ZVector)
			for a = 1, 3 do
				for b = 4, 6 do
					local cross = axes[a]:Cross(axes[b])
					if cross.Magnitude > 1e-4 then table.insert(axes, cross.Unit) end
				end
			end
		end
		local enter, leave, normal = -math.huge, math.huge, nil
		for _, axis in axes do
			local radius = math.abs(axis:Dot(other.XVector)) * collider.Half.X
				+ math.abs(axis:Dot(other.YVector)) * collider.Half.Y
				+ math.abs(axis:Dot(other.ZVector)) * collider.Half.Z
				+ math.abs(axis:Dot(frame.XVector)) * half.X
				+ math.abs(axis:Dot(frame.YVector)) * half.Y
				+ math.abs(axis:Dot(frame.ZVector)) * half.Z
			local start = axis:Dot(between)
			local speed = axis:Dot(displacement)
			if math.abs(speed) < 1e-9 then
				if math.abs(start) >= radius then enter = math.huge break end
			else
				local t0, t1 = (start - radius) / speed, (start + radius) / speed
				if t0 > t1 then t0, t1 = t1, t0 end
				if t0 > enter then
					enter = t0
					normal = if speed > 0 then -axis else axis
				end
				leave = math.min(leave, t1)
			end
		end
		-- Like Roblox: something that already overlaps is not reported.
		if enter > 0 and enter <= 1 and enter < leave and enter < bestTime then
			best, bestTime, bestNormal = collider.Part, enter, normal
		end
	end
	if best == nil then return nil end
	return {
		Instance = best, Distance = bestTime * length, Normal = bestNormal,
		Position = frame.Position + displacement * bestTime, Material = best.Material,
	}
end
Engine.Sweep = sweep
function methods.Raycast(_, origin, direction, params)
	return sweep(CFrame.new(origin), Vector3.zero, direction, params)
end
function methods.Blockcast(_, frame, size, direction, params) return sweep(frame, size / 2, direction, params) end
function methods.Spherecast(_, position, radius, direction, params)
	return sweep(CFrame.new(position), Vector3.one * (radius * 0.8), direction, params)
end

------------------------------------------------------------------ humanoid
function methods.GetState(self)
	return getServerView(self, "State") or data[self].State or Enum.HumanoidStateType.Running
end
local function setState(self, new)
	local old = data[self].State or Enum.HumanoidStateType.Running
	if old ~= new then
		data[self].State = new
		fire(getSignal(self, "StateChanged"), nil, old, new)
	end
end
function methods.ChangeState(self, new)
	if new == Enum.HumanoidStateType.Jumping then
		data[self].JumpRequested = true
	else
		setState(self, new)
	end
end
function methods.TakeDamage(self, amount) self.Health = self.Health - amount end
function Engine.OnHumanoidDied(self)
	setState(self, Enum.HumanoidStateType.Dead)
	fire(getSignal(self, "Died"), nil)
	Engine.OnCharacterDied(data[self].Parent)
end

local function getConstraint(root, class)
	local result = nil
	for _, child in data[root].Children do
		if data[child].Class == class and child.Enabled then
			assert(result == nil, "two active " .. class .. " constraints fight each other")
			result = child
		end
	end
	return result
end

local BODY = Vector3.new(1.8, 3.6, 0.9)
local function stepCharacter(character, dt)
	local humanoid = methods.FindFirstChildOfClass(character, "Humanoid")
	local root = methods.FindFirstChild(character, "HumanoidRootPart")
	if humanoid == nil or root == nil then return end
	local h = data[humanoid]
	local params = { FilterDescendantsInstances = { character }, FilterType = Enum.RaycastFilterType.Exclude, RespectCanCollide = true }
	local height = humanoid.HipHeight + root.Size.Y / 2
	local velocity = root.AssemblyLinearVelocity
	local position = root.CFrame.Position
	local rotation = root.CFrame.Rotation
	local state = h.State or Enum.HumanoidStateType.Running
	local linear = getConstraint(root, "LinearVelocity")
	local gravity = Workspace.Gravity
	local isDead = state == Enum.HumanoidStateType.Dead

	-- Ground
	local isGrounded = false
	if not isDead then
		local ground = sweep(CFrame.new(position), Vector3.new(0.9, 0.05, 0.45), Vector3.new(0, -(height + 0.35), 0), params)
		if ground ~= nil and ground.Normal.Y > 0.6 and velocity.Y <= 0.5 then
			isGrounded = true
			local isHeld = linear ~= nil and linear.VelocityConstraintMode == Enum.VelocityConstraintMode.Vector
			if not isHeld then
				position = Vector3.new(position.X, position.Y + (height - ground.Distance - 0.05), position.Z)
				velocity = Vector3.new(velocity.X, 0, velocity.Z)
			end
			humanoid.FloorMaterial = ground.Material
		else
			humanoid.FloorMaterial = Enum.Material.Air
		end
		if isGrounded and state == Enum.HumanoidStateType.Freefall then
			setState(humanoid, Enum.HumanoidStateType.Landed)
			setState(humanoid, Enum.HumanoidStateType.Running)
		elseif not isGrounded and (state == Enum.HumanoidStateType.Running or state == Enum.HumanoidStateType.Jumping) then
			setState(humanoid, Enum.HumanoidStateType.Freefall)
		end
	end

	-- Walking and jumping
	if not isDead then
		local move = humanoid.MoveDirection * humanoid.WalkSpeed
		local flat = Vector3.new(velocity.X, 0, velocity.Z)
		local limit = (if isGrounded then 300 else 140) * dt
		local change = move - flat
		if change.Magnitude > limit then change = change.Unit * limit end
		velocity += change
		if (humanoid.Jump and isGrounded and humanoid.JumpPower > 0) or h.JumpRequested then
			h.JumpRequested = false
			if humanoid.JumpPower > 0 then
				setState(humanoid, Enum.HumanoidStateType.Jumping)
				velocity = Vector3.new(velocity.X, humanoid.JumpPower, velocity.Z)
				isGrounded = false
			end
		end
	end
	if not isGrounded then velocity -= Vector3.new(0, gravity * dt, 0) end
	if linear ~= nil then
		if linear.VelocityConstraintMode == Enum.VelocityConstraintMode.Vector then
			velocity = linear.VectorVelocity
		else
			assert(linear.PrimaryTangentAxis == Vector3.xAxis and linear.SecondaryTangentAxis == Vector3.zAxis, "unexpected plane")
			velocity = Vector3.new(linear.PlaneVelocity.X, velocity.Y, linear.PlaneVelocity.Y)
		end
	end

	-- Movement with sliding along obstacles
	local remaining = velocity * dt
	local center = Vector3.new(0, 0.2, 0)
	for _ = 1, 3 do
		if remaining.Magnitude < 1e-6 then break end
		local hit = sweep(CFrame.new(position + center) * rotation, BODY / 2, remaining, params)
		if hit == nil then
			position += remaining
			break
		end
		local travelled = remaining.Unit * math.max(hit.Distance - 0.01, 0)
		position += travelled
		remaining -= travelled
		remaining -= hit.Normal * remaining:Dot(hit.Normal)
		velocity -= hit.Normal * math.min(velocity:Dot(hit.Normal), 0)
		Engine.LastHit = { Part = hit.Instance, Time = clock }
	end

	-- Facing
	local align = getConstraint(root, "AlignOrientation")
	if align ~= nil then
		rotation = align.CFrame.Rotation
	elseif humanoid.AutoRotate and humanoid.MoveDirection.Magnitude > 0.1 then
		rotation = CFrame.lookAlong(Vector3.zero, humanoid.MoveDirection).Rotation
	end
	root.CFrame = rotation + position
	root.AssemblyLinearVelocity = velocity
	local head = methods.FindFirstChild(character, "Head")
	if head ~= nil then head.CFrame = root.CFrame * CFrame.new(0, 1.6, 0) end

	-- Touch events
	for _, trigger in Engine.Triggers() do
		local offset = trigger.CFrame:PointToObjectSpace(position)
		local half = trigger.Size / 2 + Vector3.new(1, 2.5, 0.5)
		local inside = math.abs(offset.X) < half.X and math.abs(offset.Y) < half.Y and math.abs(offset.Z) < half.Z
		local touching = data[trigger].Touching or {}
		data[trigger].Touching = touching
		if inside and not touching[root] then fire(getSignal(trigger, "Touched"), nil, root) end
		touching[root] = inside or nil
	end
end

local triggerCache, triggerVersion = {}, -1
function Engine.Triggers()
	if triggerVersion ~= worldVersion then
		triggerVersion = worldVersion
		triggerCache = {}
		eachDescendant(Workspace, function(child)
			local signal = data[child].Signals.Touched
			if signal ~= nil and #signal.List > 0 then table.insert(triggerCache, child) end
		end)
	end
	return triggerCache
end
function Engine.WorldVersion() return worldVersion end

------------------------------------------------------------------ data model
local game = create("DataModel")
Engine.game = game
data[game].Props.Name = "Game"
local services = {}
function methods.GetService(self, name)
	assert(self == game)
	if services[name] == nil then
		local service = create(name)
		services[name] = service
		setParent(service, game)
	end
	return services[name]
end
function methods.IsLoaded() return true end
Workspace = methods.GetService(game, "Workspace")
data[Workspace].InGame = true
local Players = methods.GetService(game, "Players")
for _, name in { "ReplicatedStorage", "ServerScriptService", "ServerStorage", "StarterGui", "StarterPlayer", "CollectionService", "RunService", "UserInputService", "ContextActionService", "GuiService", "ChangeHistoryService", "ScriptEditorService", "Selection" } do
	methods.GetService(game, name)
end
local starterScripts = create("StarterPlayerScripts")
setParent(starterScripts, services.StarterPlayer)
local camera = create("Camera")
setParent(camera, Workspace)
Workspace.CurrentCamera = camera

-- Studio-only services used by the installers
function methods.UpdateSourceAsync(_, target, callback) target.Source = callback(target.Source) end
function methods.Get(_) return Engine.Selected or {} end
function methods.TryBeginRecording(_, name) assert(type(name) == "string") return name end
function methods.FinishRecording(_, id, operation) assert(id ~= nil and operation.Name) end

-- CollectionService
function methods.AddTag(_, instance, tag)
	local d = data[instance]
	if d.Tags[tag] then return end
	d.Tags[tag] = true
	if d.InGame then
		tagged[tag] = tagged[tag] or {}
		tagged[tag][instance] = true
		if tagSignals[tag] then fire(tagSignals[tag].Added, nil, instance) end
	end
end
function methods.RemoveTag(_, instance, tag)
	local d = data[instance]
	if not d.Tags[tag] then return end
	d.Tags[tag] = nil
	if tagged[tag] then tagged[tag][instance] = nil end
	if tagSignals[tag] then fire(tagSignals[tag].Removed, nil, instance) end
end
function methods.HasTag(_, instance, tag) return data[instance].Tags[tag] == true end
function methods.GetTagged(_, tag)
	local list = {}
	for instance in tagged[tag] or {} do table.insert(list, instance) end
	return list
end
local function getTagSignals(tag)
	tagSignals[tag] = tagSignals[tag] or { Added = newSignal("Added"), Removed = newSignal("Removed") }
	return tagSignals[tag]
end
function methods.GetInstanceAddedSignal(_, tag) return getTagSignals(tag).Added end
function methods.GetInstanceRemovedSignal(_, tag) return getTagSignals(tag).Removed end

-- RunService
local renderSteps = {}
function methods.IsStudio() return true end
function methods.IsServer() return SIDE == "server" end
function methods.IsClient() return SIDE == "client" end
function methods.IsRunning() return Engine.Running == true end
function methods.BindToRenderStep(_, name, priority, fn)
	for _, step in renderSteps do assert(step.Name ~= name, "render step " .. name .. " is bound twice") end
	table.insert(renderSteps, { Name = name, Priority = priority, Fn = fn })
	table.sort(renderSteps, function(a, b) return a.Priority < b.Priority end)
end
function methods.UnbindFromRenderStep(_, name)
	for index, step in renderSteps do
		if step.Name == name then table.remove(renderSteps, index) return end
	end
	error("render step " .. name .. " is not bound")
end
function Engine.RenderSteps() return renderSteps end

-- ContextActionService and UserInputService
local actions = {}
local keysDown = {}
function methods.BindActionAtPriority(_, name, fn, _, priority, ...)
	actions[name] = { Name = name, Fn = fn, Priority = priority, Inputs = { ... }, Side = SIDE }
end
function methods.UnbindAction(_, name) actions[name] = nil end
function Engine.Actions() return actions end
function methods.GetKeysPressed()
	local list = {}
	for _, input in keysDown do table.insert(list, input) end
	return list
end
local focusedBox = nil
function methods.GetFocusedTextBox() return focusedBox end
function Engine.FocusTextBox(box)
	focusedBox = box
	if box ~= nil then fire(getSignal(services.UserInputService, "TextBoxFocused"), nil, box) end
end
Engine.DefaultJumpHeld = false
local function dispatch(input, state)
	input.UserInputState = state
	local ordered = {}
	for _, action in actions do table.insert(ordered, action) end
	table.sort(ordered, function(a, b) return a.Priority > b.Priority end)
	local sunk = false
	for _, action in ordered do
		local matches = false
		for _, wanted in action.Inputs do
			if wanted == input.KeyCode or wanted == input.UserInputType then matches = true end
		end
		if matches and not sunk then
			local result
			spawnThread("client", function() result = action.Fn(action.Name, state, input) end)
			sunk = result ~= Enum.ContextActionResult.Pass
		end
	end
	if not sunk and focusedBox == nil then
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
			Engine.DefaultJumpHeld = state == Enum.UserInputState.Begin
		end
	end
	local event = if state == Enum.UserInputState.Begin then "InputBegan" else "InputEnded"
	fire(getSignal(services.UserInputService, event), nil, input, sunk)
	flushDeferred()
end
local function newInput(keyCode, inputType)
	local input = { KeyCode = keyCode, UserInputType = inputType, UserInputState = Enum.UserInputState.Begin }
	return input
end
local function inputTypeOf(keyCode)
	return if string.sub(keyCode.Name, 1, 6) == "Button" then Enum.UserInputType.Gamepad1 else Enum.UserInputType.Keyboard
end
function Engine.KeyDown(name)
	local keyCode = Enum.KeyCode[name]
	local input = newInput(keyCode, inputTypeOf(keyCode))
	if input.UserInputType == Enum.UserInputType.Keyboard then keysDown[name] = input end
	fire(getSignal(services.UserInputService, "LastInputTypeChanged"), nil, input.UserInputType)
	dispatch(input, Enum.UserInputState.Begin)
end
function Engine.KeyUp(name)
	local keyCode = Enum.KeyCode[name]
	keysDown[name] = nil
	dispatch(newInput(keyCode, inputTypeOf(keyCode)), Enum.UserInputState.End)
end
-- The key goes up, but the game never hears about it.
function Engine.LoseKeyUp(name) keysDown[name] = nil Engine.DefaultJumpHeld = false end
function Engine.Tap(name) Engine.KeyDown(name) Engine.KeyUp(name) end
function Engine.TouchDown(button)
	local input = newInput(Enum.KeyCode.World0, Enum.UserInputType.Touch)
	fire(getSignal(services.UserInputService, "LastInputTypeChanged"), nil, input.UserInputType)
	fire(getSignal(button, "InputBegan"), nil, input)
	flushDeferred()
	return input
end
function Engine.TouchUp(input)
	input.UserInputState = Enum.UserInputState.End
	fire(getSignal(services.UserInputService, "InputEnded"), nil, input, true)
	flushDeferred()
end

function methods.GetGuiInset() return Vector2.new(0, 58), Vector2.zero end
Engine.CoreGui = {}
function methods.SetCoreGuiEnabled(_, kind, enabled) Engine.CoreGui[kind.Name] = enabled end

-- Camera projection
function methods.WorldToViewportPoint(self, point)
	local p = self.CFrame:PointToObjectSpace(point)
	local size = self.ViewportSize
	local depth = -p.Z
	local scale = size.Y / 2 / math.tan(math.rad(self.FieldOfView) / 2)
	local safe = if math.abs(depth) < 1e-3 then 1e-3 else depth
	local x, y = size.X / 2 + p.X / safe * scale, size.Y / 2 - p.Y / safe * scale
	return Vector3.new(x, y, depth), depth > 0 and x >= 0 and x <= size.X and y >= 0 and y <= size.Y
end

-- Animations and sounds are only counted.
Engine.Played = {}
function methods.LoadAnimation(_, animation)
	local track = create("AnimationTrack")
	track.Name = animation.Name
	return track
end
function methods.Play(self) Engine.Played[self.Name] = (Engine.Played[self.Name] or 0) + 1 if data[self].Class == "AnimationTrack" then data[self].Props.IsPlaying = true end end
function methods.Stop(self) data[self].Props.IsPlaying = false end
function methods.Emit(self, count) Engine.Played[self.Name] = (Engine.Played[self.Name] or 0) + count end

------------------------------------------------------------------ remotes
local function copyValue(value, depth)
	if type(value) == "table" and getmetatable(value) == nil then
		assert(depth < 5, "remote table is too deep")
		local copy = {}
		for key, item in value do copy[key] = copyValue(item, depth + 1) end
		return copy
	end
	assert(type(value) ~= "function", "functions cannot be sent through remotes")
	return value
end
Engine.Traffic = { ToServer = 0, ToClient = 0 }
Engine.DropResponses = false
function methods.FireServer(self, ...)
	assert(SIDE == "client", "FireServer called on the server")
	Engine.Traffic.ToServer += 1
	local args = copyValue({ ... }, 0)
	schedule(clock + Engine.Latency, "server", function()
		fire(getSignal(self, "OnServerEvent"), nil, Engine.LocalPlayer, table.unpack(args))
	end)
end
function Engine.SendRaw(remote, player, ...)
	fire(getSignal(remote, "OnServerEvent"), nil, player, ...)
end
Engine.Sent = {}
function methods.FireClient(self, player, ...)
	assert(SIDE == "server", "FireClient called on the client")
	Engine.Traffic.ToClient += 1
	table.insert(Engine.Sent, { Player = player, Args = { ... } })
	if player ~= Engine.LocalPlayer or Engine.DropResponses then return end
	local args = copyValue({ ... }, 0)
	schedule(clock + Engine.Latency, "client", function()
		fire(getSignal(self, "OnClientEvent"), nil, table.unpack(args))
	end)
end

------------------------------------------------------------------ players
local players = {}
function methods.GetPlayers() return table.clone(players) end
function methods.GetPlayerFromCharacter(_, character)
	for _, player in players do
		if data[player].Props.Character == character then return player end
	end
	return nil
end
Engine.AvatarHipHeight = 2
local function buildCharacter(player)
	local model = create("Model")
	model.Name = player.Name
	local root = create("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.CanCollide = false
	setParent(root, model)
	local head = create("Part")
	head.Name = "Head"
	head.Size = Vector3.new(1, 1, 1)
	setParent(head, model)
	local humanoid = create("Humanoid")
	humanoid.HipHeight = Engine.AvatarHipHeight
	setParent(humanoid, model)
	data[root].History = {}
	data[humanoid].History = {}
	model.PrimaryPart = root
	return model
end
function methods.LoadCharacterAsync(self)
	local d = data[self]
	local old = d.Props.Character
	if old ~= nil then
		fire(getSignal(self, "CharacterRemoving"), nil, old)
		d.Props.Character = nil
		methods.Destroy(old)
	end
	local character = buildCharacter(self)
	local spawn = d.Props.RespawnLocation
	local position = if spawn ~= nil then spawn.CFrame.Position + Vector3.new(0, 4, 0) else Vector3.new(0, 5, 0)
	methods.PivotTo(character, CFrame.new(position))
	d.Props.Character = character
	setParent(character, Workspace)
	fire(getSignal(self, "CharacterAdded"), nil, character)
end
Engine.RespawnTime = 2
function Engine.OnCharacterDied(character)
	local player = methods.GetPlayerFromCharacter(nil, character)
	if player ~= nil then
		schedule(clock + Engine.RespawnTime, "server", function()
			if data[player].Props.Character == character and table.find(players, player) then
				methods.LoadCharacterAsync(player)
			end
		end)
	end
end
local nextUserId = 1
function Engine.AddPlayer(name)
	local player = create("Player")
	player.Name = name
	data[player].Props.UserId = nextUserId
	nextUserId += 1
	local playerGui = create("PlayerGui")
	setParent(playerGui, player)
	setParent(player, Players)
	table.insert(players, player)
	return player
end
function Engine.SpawnPlayer(player)
	fire(getSignal(Players, "PlayerAdded"), nil, player)
	flushDeferred()
	Engine.AsSide("server", methods.LoadCharacterAsync, player)
	flushDeferred()
end
function Engine.RemovePlayer(player)
	fire(getSignal(Players, "PlayerRemoving"), nil, player)
	local character = data[player].Props.Character
	table.remove(players, table.find(players, player))
	if character ~= nil then
		fire(getSignal(player, "CharacterRemoving"), nil, character)
		data[player].Props.Character = nil
		methods.Destroy(character)
	end
	flushDeferred()
	methods.Destroy(player)
end

------------------------------------------------------------------ script environment
local RaycastParams = {
	new = function()
		return { FilterDescendantsInstances = {}, FilterType = Enum.RaycastFilterType.Exclude, RespectCanCollide = false, IgnoreWater = false, CollisionGroup = "Default" }
	end,
}
local caches = { server = {}, client = {}, command = {} }
local loadScript
local function createEnvironment(scriptObject, side)
	local env = {}
	for _, name in { "Vector3", "Vector2", "CFrame", "Color3", "UDim", "UDim2", "NumberSequence", "ColorSequence", "NumberRange" } do
		env[name] = Types[name]
	end
	env.Enum = Enum
	env.game = game
	env.workspace = Workspace
	env.script = scriptObject
	env.task = task
	env.typeof = typeof
	env.RaycastParams = RaycastParams
	env.Instance = { new = function(className, parent)
		assert(parent == nil, "Instance.new with a parent argument")
		return create(className)
	end }
	env.os = setmetatable({ clock = function() return clock end }, { __index = os })
	env.print = function(...) table.insert(Engine.Prints, table.concat({ tostring((...)) }, " ")) end
	env.warn = function(...) table.insert(Engine.Warnings, tostring((...))) end
	env.require = function(module)
		assert(typeof(module) == "Instance" and data[module].Class == "ModuleScript", "require needs a ModuleScript")
		local entry = caches[side][module]
		if entry == nil then
			entry = { Loading = true }
			caches[side][module] = entry
			local result = loadScript(module, side)()
			assert(result ~= nil, "Module code did not return exactly one value")
			entry.Value = result
			entry.Loading = false
		elseif entry.Loading then
			error("circular require of " .. methods.GetFullName(module))
		end
		return entry.Value
	end
	return setmetatable(env, { __index = function(_, key)
		local value = getfenv(0)[key]
		if value == nil and key ~= "_G" then error("undefined global " .. tostring(key), 2) end
		return value
	end, __newindex = function(_, key) error("script writes global " .. tostring(key), 2) end })
end
loadScript = function(scriptObject, side)
	local fn, message = loadstring(scriptObject.Source, methods.GetFullName(scriptObject))
	if fn == nil then error(message) end
	return setfenv(fn, createEnvironment(scriptObject, side))
end
Engine.CreateEnvironment = createEnvironment
function Engine.RunScript(scriptObject, side)
	Engine.AsSide(side, loadScript(scriptObject, side))
	flushDeferred()
end
function Engine.Require(module, side)
	local env = createEnvironment(module, side)
	local result
	Engine.AsSide(side, function() result = env.require(module) end)
	return result
end
-- Full-screen interface frames end below the 58 pixel top bar.
function Engine.SetScreenSize(size) DEFAULTS.GuiObject.AbsoluteSize = Vector2.new(size.X, size.Y - 58) end
-- Runs text like the Studio Command Bar does.
function Engine.RunCommand(source, name)
	local fn, message = loadstring(source, name)
	if fn == nil then error(message) end
	setfenv(fn, createEnvironment(nil, "command"))
	local before = #Engine.Errors
	Engine.AsSide("server", fn)
	flushDeferred()
	if #Engine.Errors > before then error(table.remove(Engine.Errors), 0) end
end

------------------------------------------------------------------ main loop
Engine.Move = Vector3.zero -- movement keys in camera space: X = right, Z = back
Engine.CameraYaw = 0 -- radians, 0 looks along -Z
Engine.CameraPitch = math.rad(-12)
local function defaultControls()
	local player = Engine.LocalPlayer
	local character = player and data[player].Props.Character
	local humanoid = character and methods.FindFirstChildOfClass(character, "Humanoid")
	if humanoid == nil then return end
	local look = Workspace.CurrentCamera.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z).Unit
	local right = flat:Cross(Vector3.yAxis)
	local move = right * Engine.Move.X - flat * Engine.Move.Z
	humanoid.MoveDirection = if move.Magnitude > 1e-3 then move.Unit else Vector3.zero
	humanoid.Jump = Engine.DefaultJumpHeld
end
local function defaultCamera()
	local cam = Workspace.CurrentCamera
	local subject = data[cam].Props.CameraSubject
	if cam.CameraType ~= Enum.CameraType.Custom or subject == nil or data[subject].Parent == nil then return end
	local root = methods.FindFirstChild(data[subject].Parent, "HumanoidRootPart")
	if root == nil then return end
	local rotation = CFrame.Angles(0, Engine.CameraYaw, 0) * CFrame.Angles(Engine.CameraPitch, 0, 0)
	local focus = root.CFrame.Position + Vector3.new(0, 1.5, 0)
	cam.CFrame = (rotation + focus) * CFrame.new(0, 0, 12)
end

function Engine.Step(dt)
	-- Network and timers
	while #timeline > 0 and timeline[1].Time <= clock do
		local entry = table.remove(timeline, 1)
		if type(entry.Fn) == "thread" then
			resume(entry.Fn, table.unpack(entry.Args, 1, entry.Args.n))
		else
			spawnThread(entry.Side, entry.Fn, table.unpack(entry.Args, 1, entry.Args.n))
		end
	end
	flushDeferred()
	-- Rendering
	Engine.AsSide("client", defaultControls)
	local cameraDone = false
	for _, step in table.clone(renderSteps) do
		if step.Priority > 200 and not cameraDone then
			cameraDone = true
			Engine.AsSide("client", defaultCamera)
		end
		Engine.AsSide("client", step.Fn, dt)
	end
	if not cameraDone then Engine.AsSide("client", defaultCamera) end
	flushDeferred()
	-- Physics
	fire(getSignal(services.RunService, "PreSimulation"), nil, dt)
	flushDeferred()
	-- The network owner of a character simulates it: the client.
	local previous = SIDE
	SIDE = "client"
	for _, player in players do
		local character = data[player].Props.Character
		if character ~= nil then
			stepCharacter(character, dt)
			for _, name in { "HumanoidRootPart", "Humanoid" } do
				local part = methods.FindFirstChild(character, name)
				if part ~= nil then
					local d = data[part]
					table.insert(d.History, {
						Time = clock, CFrame = d.Props.CFrame, State = d.State,
						AssemblyLinearVelocity = d.Props.AssemblyLinearVelocity, FloorMaterial = d.Props.FloorMaterial,
					})
					if #d.History > 120 then table.remove(d.History, 1) end
				end
			end
		end
	end
	SIDE = previous
	flushDeferred()
	fire(getSignal(services.RunService, "Heartbeat"), nil, dt)
	flushDeferred()
	clock += dt
end

return Engine
