--!nonstrict
-- A small Instance tree. Property and class names are checked against Roblox's real reflection
-- data, so a typo fails here instead of in Studio.
--
-- AVATAR GUARD: once a character is handed to the game, any code that restyles it, scales it,
-- parents something under it, or welds or attaches something to it throws "AVATAR TOUCHED".
local roblox = require("@lune/roblox")
local Signal = require("./signal")

local database = roblox.getReflectionDatabase()

local InstanceEngine = {}

-- The only things game code may change on a player's character.
local AVATAR_ALLOWED = { WalkSpeed = true }
-- Properties that tie one object to another.
local LINK_PROPERTIES = { Part0 = true, Part1 = true, Attachment0 = true, Attachment1 = true, Adornee = true }

-- Newer or script-only members missing from the bundled reflection data. Each was checked in the docs.
local EXTRA_PROPERTIES: { [string]: { [string]: boolean } } = {
	MeshPart = { MeshContent = true, TextureContent = true },
	Player = { Character = true },
	Players = { LocalPlayer = true },
	Workspace = { CurrentCamera = true },
	UserInputService = { PreferredInput = true },
}

local propertyCache = {}
local function propertyInfo(className: string, property: string): any
	local key = className .. "." .. property
	local cached = propertyCache[key]
	if cached ~= nil then
		return cached or nil
	end
	local current: string? = className
	local found: any = false
	while current and current ~= "" do
		local class = database:GetClass(current)
		if not class then
			break
		end
		if class.Properties[property] then
			found = class.Properties[property]
			break
		end
		if EXTRA_PROPERTIES[current] and EXTRA_PROPERTIES[current][property] then
			found = { Name = property, Extra = true }
			break
		end
		current = class.Superclass
	end
	propertyCache[key] = found
	return found or nil
end

local defaultCache = {}
local function defaultValue(className: string, property: string): any
	local key = className .. "." .. property
	local cached = defaultCache[key]
	if cached ~= nil then
		return cached.value
	end
	local current: string? = className
	local value = nil
	while current and current ~= "" do
		local class = database:GetClass(current)
		if not class then
			break
		end
		if class.DefaultProperties[property] ~= nil then
			value = class.DefaultProperties[property]
			break
		end
		current = class.Superclass
	end
	defaultCache[key] = { value = value }
	return value
end

local function isA(className: string, ancestor: string): boolean
	local current: string? = className
	while current and current ~= "" do
		if current == ancestor then
			return true
		end
		local class = database:GetClass(current)
		current = class and class.Superclass
	end
	return false
end
InstanceEngine.isA = isA
InstanceEngine.propertyInfo = propertyInfo

function InstanceEngine.new(world: any)
	local scheduler = world.scheduler
	local engine = { world = world }
	local data = setmetatable({}, { __mode = "k" }) -- instance -> private state
	local meta = {}
	local methods = {}
	local classMethods: { [string]: { [string]: any } } = {}
	engine.classMethods = classMethods
	-- Values that are worked out when read, such as where a button ended up on screen.
	local classGetters: { [string]: { [string]: (any) -> any } } = {}
	engine.classGetters = classGetters
	engine.isA = isA
	engine.propertyInfo = propertyInfo
	engine.data = data
	engine.count = 0
	-- When this is a table, it counts what gets set: "Fill.Size (Frame)" and how often it did nothing.
	engine.sets = nil :: any

	local EVENTS: { [string]: { string } } = {
		Instance = { "ChildAdded", "ChildRemoved", "DescendantAdded", "DescendantRemoving", "Destroying", "AncestryChanged", "Changed", "AttributeChanged" },
		BasePart = { "Touched", "TouchEnded" },
		Humanoid = { "Died", "StateChanged", "Running" },
		Player = { "CharacterAdded", "CharacterRemoving", "CharacterAppearanceLoaded", "Chatted" },
		Players = { "PlayerAdded", "PlayerRemoving" },
		DataModel = { "Loaded" },
		RemoteEvent = { "OnServerEvent", "OnClientEvent" },
		UnreliableRemoteEvent = { "OnServerEvent", "OnClientEvent" },
		BindableEvent = { "Event" },
		GuiButton = { "Activated", "MouseButton1Click", "MouseButton1Down", "MouseButton1Up" },
		GuiObject = { "InputBegan", "InputEnded", "InputChanged", "MouseEnter", "MouseLeave" },
		ProximityPrompt = { "Triggered", "PromptShown", "PromptHidden" },
		Sound = { "Ended", "Loaded" },
		Tween = { "Completed" },
		RunService = { "Heartbeat", "Stepped", "RenderStepped", "PreSimulation", "PostSimulation", "PreRender" },
		UserInputService = { "InputBegan", "InputEnded", "InputChanged", "LastInputTypeChanged", "WindowFocused", "WindowFocusReleased" },
		MarketplaceService = { "PromptGamePassPurchaseFinished", "PromptProductPurchaseFinished", "PromptPurchaseFinished" },
	}
	local function hasEvent(className: string, name: string): boolean
		for owner, names in EVENTS do
			if table.find(names, name) and isA(className, owner) then
				return true
			end
		end
		return false
	end

	local function eventOf(self: any, name: string)
		local state = data[self]
		local signal = state.events[name]
		if not signal then
			signal = Signal.new(scheduler, name)
			state.events[name] = signal
		end
		return signal
	end
	engine.eventOf = eventOf

	local function fire(self: any, name: string, ...: any)
		local signal = data[self].events[name]
		if signal then
			signal:fire(...)
		end
	end

	local function guarded(instance: any): boolean
		local current = instance
		while current do
			local state = data[current]
			if state.isAvatar then
				return true
			end
			current = state.parent
		end
		return false
	end
	engine.isInsideAvatar = guarded

	local function guard(instance: any, what: string)
		if not engine.harness and instance and guarded(instance) then
			error(`AVATAR TOUCHED: {what}. Player avatars must stay exactly as they joined.`, 0)
		end
	end

	-- The test harness (not the game) may build and move characters.
	function engine.asHarness(fn: () -> ...any): ...any
		local before = engine.harness
		engine.harness = true
		local result = table.pack(pcall(fn))
		engine.harness = before
		if not result[1] then
			error(result[2], 0)
		end
		return table.unpack(result, 2, result.n)
	end

	local function setParent(self: any, parent: any)
		local state = data[self]
		if state.destroyed then
			if parent == nil then
				return
			end
			error(`The Parent property of {state.name} is locked, current parent: NULL, new parent {parent.Name}`, 0)
		end
		if state.parent == parent then
			return
		end
		if parent then
			guard(parent, `parented {state.className} "{state.name}" under a character`)
			local ancestor = parent
			while ancestor do
				if ancestor == self then
					error(`Attempt to set parent of {state.name} to itself or its descendant`, 0)
				end
				ancestor = data[ancestor].parent
			end
		end
		guard(self, `moved "{state.name}" out of a character`)
		local old = state.parent
		if old then
			local ancestor = old
			while ancestor do
				if data[ancestor].events.DescendantRemoving then
					fire(ancestor, "DescendantRemoving", self)
				end
				ancestor = data[ancestor].parent
			end
			local siblings = data[old].children
			local index = table.find(siblings, self)
			if index then
				table.remove(siblings, index)
			end
			state.parent = nil
			fire(old, "ChildRemoved", self)
		end
		state.parent = parent
		if parent then
			table.insert(data[parent].children, self)
			fire(parent, "ChildAdded", self)
			local ancestor = parent
			while ancestor do
				if data[ancestor].events.DescendantAdded then
					fire(ancestor, "DescendantAdded", self)
					for _, descendant in methods.GetDescendants(self) do
						fire(ancestor, "DescendantAdded", descendant)
					end
				end
				ancestor = data[ancestor].parent
			end
		end
		fire(self, "AncestryChanged", self, parent)
	end

	function engine.create(className: string): any
		local class = database:GetClass(className)
		if not class then
			error(`Unable to create an Instance of type "{className}"`, 0)
		end
		engine.count += 1
		local self = setmetatable({}, meta)
		data[self] = {
			className = className,
			name = className,
			parent = nil,
			children = {},
			props = {},
			attributes = {},
			events = {},
			propertySignals = {},
			attributeSignals = {},
			tags = {},
			id = engine.count,
			-- The device (or the server) that made it.
			madeBy = world.scheduler.current,
		}
		return self
	end

	local NOT_CREATABLE = { "Service", "NotCreatable" }
	function engine.publicNew(className: string, parent: any?): any
		local class = database:GetClass(className)
		if not class then
			error(`Unable to create an Instance of type "{className}"`, 2)
		end
		for _, tag in NOT_CREATABLE do
			if table.find(class.Tags, tag) then
				error(`Unable to create an Instance of type "{className}"`, 2)
			end
		end
		local instance = engine.create(className)
		if parent then
			setParent(instance, parent)
		end
		return instance
	end

	-- Shared methods ---------------------------------------------------------------------------
	function methods.IsA(self, name)
		return isA(data[self].className, name)
	end
	function methods.GetChildren(self)
		return table.clone(data[self].children)
	end
	function methods.GetDescendants(self)
		local result = {}
		local function visit(instance)
			for _, child in data[instance].children do
				table.insert(result, child)
				visit(child)
			end
		end
		visit(self)
		return result
	end
	function methods.FindFirstChild(self, name, recursive)
		for _, child in data[self].children do
			if data[child].name == name then
				return child
			end
		end
		if recursive then
			for _, child in methods.GetDescendants(self) do
				if data[child].name == name then
					return child
				end
			end
		end
		return nil
	end
	function methods.FindFirstChildOfClass(self, name)
		for _, child in data[self].children do
			if data[child].className == name then
				return child
			end
		end
		return nil
	end
	function methods.FindFirstChildWhichIsA(self, name, recursive)
		for _, child in if recursive then methods.GetDescendants(self) else data[self].children do
			if isA(data[child].className, name) then
				return child
			end
		end
		return nil
	end
	function methods.FindFirstAncestor(self, name)
		local current = data[self].parent
		while current do
			if data[current].name == name then
				return current
			end
			current = data[current].parent
		end
		return nil
	end
	function methods.FindFirstAncestorOfClass(self, name)
		local current = data[self].parent
		while current do
			if data[current].className == name then
				return current
			end
			current = data[current].parent
		end
		return nil
	end
	function methods.WaitForChild(self, name, timeout)
		local started = scheduler.now
		while true do
			local child = methods.FindFirstChild(self, name)
			if child then
				return child
			end
			if timeout and scheduler.now - started >= timeout then
				return nil
			end
			if not timeout and scheduler.now - started > 60 then
				error(`Infinite yield possible on '{methods.GetFullName(self)}:WaitForChild("{name}")'`, 0)
			end
			world.task.wait(1 / 30)
		end
	end
	function methods.IsDescendantOf(self, ancestor)
		local current = data[self].parent
		while current do
			if current == ancestor then
				return true
			end
			current = data[current].parent
		end
		return ancestor == nil
	end
	function methods.IsAncestorOf(self, other)
		return methods.IsDescendantOf(other, self)
	end
	function methods.GetFullName(self)
		local names = {}
		local current = self
		while current and data[current].className ~= "DataModel" do
			table.insert(names, 1, data[current].name)
			current = data[current].parent
		end
		return table.concat(names, ".")
	end
	function methods.ClearAllChildren(self)
		for _, child in table.clone(data[self].children) do
			methods.Destroy(child)
		end
	end
	function methods.Destroy(self)
		local state = data[self]
		if state.destroyed then
			return
		end
		guard(state.parent, `destroyed "{state.name}" inside a character`)
		fire(self, "Destroying")
		setParent(self, nil)
		state.destroyed = true
		for _, child in table.clone(state.children) do
			methods.Destroy(child)
		end
		for _, group in { state.events, state.propertySignals, state.attributeSignals } do
			for _, signal in group do
				for _, entry in table.clone(signal.handlers) do
					entry.connection.Disconnect()
				end
			end
		end
	end
	function methods.Clone(self)
		local state = data[self]
		local copy = engine.create(state.className)
		local copyState = data[copy]
		copyState.name = state.name
		copyState.props = table.clone(state.props)
		copyState.attributes = table.clone(state.attributes)
		for tag in state.tags do
			world.collection.add(copy, tag)
		end
		copyState.source = state.source
		local map = { [self] = copy }
		for _, child in state.children do
			local childCopy = methods.Clone(child)
			setParent(childCopy, copy)
			map[child] = childCopy
		end
		if copyState.props.PrimaryPart and map[copyState.props.PrimaryPart] then
			copyState.props.PrimaryPart = map[copyState.props.PrimaryPart]
		end
		return copy
	end
	function methods.GetAttribute(self, name)
		return data[self].attributes[name]
	end
	function methods.GetAttributes(self)
		return table.clone(data[self].attributes)
	end
	local ATTRIBUTE_TYPES = {
		["nil"] = true, string = true, boolean = true, number = true, Vector3 = true, Vector2 = true,
		CFrame = true, Color3 = true, UDim = true, UDim2 = true, BrickColor = true, NumberRange = true,
		NumberSequence = true, ColorSequence = true, Rect = true, Font = true, EnumItem = true,
	}
	function methods.SetAttribute(self, name, value)
		guard(self, `set attribute "{name}" on a character`)
		if not ATTRIBUTE_TYPES[world.typeof(value)] then
			error(`{world.typeof(value)} is not a supported attribute type`, 2)
		end
		local state = data[self]
		if state.attributes[name] == value then
			return
		end
		state.attributes[name] = value
		if state.attributeSignals[name] then
			state.attributeSignals[name]:fire()
		end
		fire(self, "AttributeChanged", name)
	end
	function methods.GetAttributeChangedSignal(self, name)
		local signals = data[self].attributeSignals
		signals[name] = signals[name] or Signal.new(scheduler, name)
		return signals[name]
	end
	function methods.GetPropertyChangedSignal(self, name)
		if name ~= "Parent" and name ~= "Name" and not propertyInfo(data[self].className, name) then
			error(`{name} is not a valid property name.`, 2)
		end
		local signals = data[self].propertySignals
		signals[name] = signals[name] or Signal.new(scheduler, name)
		return signals[name]
	end
	function methods.AddTag(self, tag)
		guard(self, `tagged a character with "{tag}"`)
		world.collection.add(self, tag)
	end
	function methods.RemoveTag(self, tag)
		world.collection.remove(self, tag)
	end
	function methods.HasTag(self, tag)
		return data[self].tags[tag] == true
	end
	function methods.GetTags(self)
		local list = {}
		for tag in data[self].tags do
			table.insert(list, tag)
		end
		return list
	end

	-- Models and parts -------------------------------------------------------------------------
	local CFrame, Vector3 = roblox.CFrame, roblox.Vector3
	local function pivotOf(self): any
		local state = data[self]
		if isA(state.className, "BasePart") then
			return (state.props.CFrame or CFrame.new()) * (state.props.PivotOffset or CFrame.new())
		end
		local primary = state.props.PrimaryPart
		if primary then
			return pivotOf(primary)
		end
		if state.props.WorldPivot then
			return state.props.WorldPivot
		end
		local part = methods.FindFirstChildWhichIsA(self, "BasePart", true)
		return if part then pivotOf(part) else CFrame.new()
	end
	classMethods.PVInstance = {
		GetPivot = pivotOf,
		PivotTo = function(self, target)
			if world.typeof(target) ~= "CFrame" then
				error("PivotTo needs a CFrame", 2)
			end
			local state = data[self]
			if guarded(self) and not state.isAvatar then
				guard(self, "moved one piece of a character")
			end
			local from = pivotOf(self)
			local function move(part)
				local props = data[part].props
				props.CFrame = target * (from:Inverse() * (props.CFrame or CFrame.new()))
			end
			if isA(state.className, "BasePart") then
				move(self)
			end
			for _, descendant in methods.GetDescendants(self) do
				if isA(data[descendant].className, "BasePart") then
					move(descendant)
				end
			end
			state.props.WorldPivot = target
		end,
	}
	classMethods.Model = {
		ScaleTo = function(self, scale)
			guard(self, "scaled a character")
			local state = data[self]
			local old = state.scale or 1
			local ratio, pivot = scale / old, pivotOf(self)
			for _, part in methods.GetDescendants(self) do
				if isA(data[part].className, "BasePart") then
					local props = data[part].props
					props.Size = (props.Size or Vector3.new(4, 1, 2)) * ratio
					local relative = pivot:Inverse() * (props.CFrame or CFrame.new())
					props.CFrame = pivot * (CFrame.new(relative.Position * ratio) * (relative - relative.Position))
				end
			end
			state.scale = scale
		end,
		GetScale = function(self)
			return data[self].scale or 1
		end,
		GetExtentsSize = function(self)
			local low, high
			for _, part in methods.GetDescendants(self) do
				if isA(data[part].className, "BasePart") then
					local props = data[part].props
					local position = (props.CFrame or CFrame.new()).Position
					local half = (props.Size or Vector3.new(4, 1, 2)) / 2
					low = if low then low:Min(position - half) else position - half
					high = if high then high:Max(position + half) else position + half
				end
			end
			return if low then high - low else Vector3.zero
		end,
	}

	-- Property access --------------------------------------------------------------------------
	function meta.__index(self, key)
		local state = data[self]
		if key == "Name" then
			return state.name
		elseif key == "ClassName" then
			return state.className
		elseif key == "Parent" then
			return state.parent
		end
		-- A class's own version wins, such as EditableMesh:Destroy().
		for owner, set in classMethods do
			if set[key] and isA(state.className, owner) then
				return set[key]
			end
		end
		if methods[key] then
			return methods[key]
		end
		if hasEvent(state.className, key) then
			return eventOf(self, key)
		end
		if state.getters and state.getters[key] then
			return state.getters[key]()
		end
		for owner, getters in classGetters do
			if getters[key] and isA(state.className, owner) then
				return getters[key](self)
			end
		end
		if key == "Position" and isA(state.className, "BasePart") then
			return (state.props.CFrame or CFrame.new()).Position
		end
		if state.props[key] ~= nil then
			return state.props[key]
		end
		if propertyInfo(state.className, key) then
			return defaultValue(state.className, key)
		end
		local child = methods.FindFirstChild(self, key)
		if child then
			return child
		end
		error(`{key} is not a valid member of {state.className} "{methods.GetFullName(self)}"`, 2)
	end

	function meta.__newindex(self, key, value)
		local state = data[self]
		if engine.sets then
			local parent = state.parent and data[state.parent].name or "-"
			local label = `{parent}/{state.name}.{key}`
			local entry = engine.sets[label] or { Sets = 0, Same = 0 }
			engine.sets[label] = entry
			entry.Sets += 1
			local old = if key == "Parent" then state.parent elseif key == "Name" then state.name else state.props[key]
			if old == value then entry.Same += 1 end
		end
		if key == "Parent" then
			if value ~= nil and not data[value] then
				error(`invalid argument #3 (Instance expected, got {world.typeof(value)})`, 2)
			end
			setParent(self, value)
			return
		end
		if guarded(self) and not (AVATAR_ALLOWED[key] and state.className == "Humanoid") then
			guard(self, `set {state.className}.{key} on a character`)
		end
		if LINK_PROPERTIES[key] and value ~= nil and data[value] then
			guard(value, `linked {state.className}.{key} to a character`)
		end
		if key == "Name" then
			state.name = tostring(value)
			return
		end
		if state.className == "MarketplaceService" and key == "ProcessReceipt" then
			state.processReceipt = value
			return
		end
		local info = propertyInfo(state.className, key)
		if not info then
			error(`{key} is not a valid member of {state.className} "{methods.GetFullName(self)}"`, 2)
		end
		local before = state.props[key]
		if before == nil then
			before = defaultValue(state.className, key)
		end
		if before ~= nil and value ~= nil then
			local want, got = world.typeof(before), world.typeof(value)
			if want ~= got and want ~= "Content" and want ~= "ContentId" then
				error(`invalid argument #3 to {state.className}.{key} ({want} expected, got {got})`, 2)
			end
		end
		if type(value) == "number" and value ~= value then
			error(`{state.className}.{key} was set to NaN`, 2)
		end
		if key == "Position" and isA(state.className, "BasePart") then
			local current = state.props.CFrame or CFrame.new()
			state.props.CFrame = CFrame.new(value) * (current - current.Position)
		else
			state.props[key] = value
		end
		if before ~= value then
			if state.propertySignals[key] then
				state.propertySignals[key]:fire()
			end
			fire(self, "Changed", key)
		end
	end
	function meta.__tostring(self)
		return data[self].name
	end
	meta.__metatable = "The metatable is locked"

	function engine.isInstance(value: any): boolean
		return type(value) == "table" and data[value] ~= nil
	end
	return engine
end

return InstanceEngine
