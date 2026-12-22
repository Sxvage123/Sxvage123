--!nocheck
-- A headless stand-in for the parts of the Roblox engine that this game's server uses. Virtual time, no rendering.
-- `Mock.new(options)` returns an independent world, so several "servers" can share one fake DataStore cloud.
--
-- How it differs from the engine:
--  * Reading or writing a member that CLASSES does not list raises, as Roblox does for a typo. If the member is real, add it.
--  * No physics: players move only when a test moves them, walls do not stop them and Touched does not exist.
--  * WeldConstraints are inert (only a model's Root matters here). Welds between two models are followed each step.
return function(T)
	local expect, typeof, valueType, TYPE, G = T.expect, T.typeof, T.valueType, T.TYPE, T.globals
	local Vector3, CFrame, Color3, Enum, UDim2 = G.Vector3, G.CFrame, G.Color3, G.Enum, G.UDim2
	local realType = type
	local ZERO, white, black = Vector3.zero, Color3.new(1, 1, 1), Color3.new(0, 0, 0)

	-------------------------------------------------------------------------------------------------
	-- Classes: base, property defaults (NIL marks a default of nil), signals.
	-------------------------------------------------------------------------------------------------
	local NIL = {}
	local CLASSES = {
		Instance = { nil, { Name = "", Archivable = true }, { "ChildAdded", "ChildRemoved", "DescendantAdded", "AncestryChanged", "Destroying" } },
		Folder = { "Instance", {} },
		ModuleScript = { "Instance", {} },
		Script = { "Instance", {} },
		Model = { "Instance", { PrimaryPart = NIL, WorldPivot = CFrame.identity } },
		Tool = { "Model", { RequiresHandle = true, CanBeDropped = true, ToolTip = "", Grip = CFrame.identity, Enabled = true }, { "Activated", "Equipped", "Unequipped" } },
		Workspace = { "Model", { Gravity = 196.2, StreamingEnabled = false } },
		BasePart = { "Instance", {
			Anchored = false, CanCollide = true, CanTouch = true, CanQuery = true, CastShadow = true, Massless = false, Size = Vector3.new(4, 1.2, 2),
			CFrame = CFrame.identity, Position = NIL, Orientation = NIL, Rotation = NIL, Color = Color3.new(0.64, 0.64, 0.65), Material = Enum.Material.Plastic,
			Transparency = 0, Reflectance = 0, AssemblyLinearVelocity = ZERO, AssemblyAngularVelocity = ZERO, CollisionGroup = "Default", RootPriority = 0,
			TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth,
		} },
		Part = { "BasePart", { Shape = Enum.PartType.Block } },
		WedgePart = { "BasePart", {} },
		MeshPart = { "BasePart", { MeshId = "", TextureID = "", DoubleSided = false } },
		SpawnLocation = { "Part", { Enabled = true, Neutral = true, Duration = 10, AllowTeamChangeOnTouch = false } },
		SpecialMesh = { "Instance", { MeshType = Enum.MeshType.Head, MeshId = "", TextureId = "", Scale = Vector3.one, Offset = ZERO, VertexColor = Vector3.one } },
		Attachment = { "Instance", { CFrame = CFrame.identity, Position = NIL, Orientation = NIL, Rotation = NIL, Visible = false } },
		Weld = { "Instance", { Part0 = NIL, Part1 = NIL, C0 = CFrame.identity, C1 = CFrame.identity, Enabled = true } },
		Motor6D = { "Weld", {} },
		WeldConstraint = { "Instance", { Part0 = NIL, Part1 = NIL, Enabled = true } },
		LinearVelocity = { "Instance", { Attachment0 = NIL, Attachment1 = NIL, Enabled = true, VectorVelocity = ZERO, MaxForce = 0, RelativeTo = Enum.ActuatorRelativeTo.World } },
		Humanoid = { "Instance", {
			Health = 100, MaxHealth = 100, WalkSpeed = 16, JumpPower = 50, JumpHeight = 7.2, HipHeight = 2, AutoRotate = true, PlatformStand = false, Sit = false,
			RigType = Enum.HumanoidRigType.R15, DisplayName = "",
		}, { "Died", "HealthChanged" } },
		ProximityPrompt = { "Instance", {
			ActionText = "Interact", ObjectText = "", Enabled = true, HoldDuration = 0, MaxActivationDistance = 10, RequiresLineOfSight = true,
			KeyboardKeyCode = Enum.KeyCode.E, GamepadKeyCode = Enum.KeyCode.ButtonX, UIOffset = G.Vector2.zero,
		}, { "Triggered", "TriggerEnded", "PromptButtonHoldBegan", "PromptButtonHoldEnded" } },
		ParticleEmitter = { "Instance", {
			Texture = "", Color = G.ColorSequence.new(white), Size = G.NumberSequence.new(1), Transparency = G.NumberSequence.new(0), Lifetime = G.NumberRange.new(5, 10),
			Rate = 20, Speed = G.NumberRange.new(5), Rotation = G.NumberRange.new(0), RotSpeed = G.NumberRange.new(0), SpreadAngle = G.Vector2.zero, Acceleration = ZERO,
			LightEmission = 0, LightInfluence = 0, Drag = 0, Enabled = true, ZOffset = 0, LockedToPart = false, EmissionDirection = Enum.NormalId.Top, Brightness = 1, Squash = G.NumberSequence.new(0),
		} },
		Beam = { "Instance", {
			Attachment0 = NIL, Attachment1 = NIL, Color = G.ColorSequence.new(white), Transparency = G.NumberSequence.new(0), Width0 = 1, Width1 = 1, LightEmission = 0, LightInfluence = 0,
			Texture = "", TextureLength = 1, TextureSpeed = 1, TextureMode = Enum.TextureMode.Stretch, FaceCamera = false, Segments = 10, CurveSize0 = 0, CurveSize1 = 0, Enabled = true, ZOffset = 0,
		} },
		PointLight = { "Instance", { Brightness = 1, Color = white, Enabled = true, Shadows = false, Range = 8 } },
		RemoteEvent = { "Instance", {}, { "OnServerEvent" } },
		IntValue = { "Instance", { Value = 0 } },
		StringValue = { "Instance", { Value = "" } },
		Player = { "Instance", { UserId = 0, DisplayName = "", Character = NIL, RespawnLocation = NIL }, { "CharacterAdded", "CharacterRemoving", "Chatted" } },
		Backpack = { "Instance", {} },
		PlayerGui = { "Instance", {} },
		BillboardGui = { "Instance", {
			Enabled = true, Adornee = NIL, Size = UDim2.new(), StudsOffset = ZERO, StudsOffsetWorldSpace = ZERO, AlwaysOnTop = false, MaxDistance = math.huge, LightInfluence = 0, Brightness = 1,
		} },
		SurfaceGui = { "Instance", {
			Enabled = true, Adornee = NIL, Face = Enum.NormalId.Front, PixelsPerStud = 50, SizingMode = Enum.SurfaceGuiSizingMode.FixedSize, LightInfluence = 0, Brightness = 1, AlwaysOnTop = false, MaxDistance = 1000,
		} },
		GuiObject = { "Instance", {
			Size = UDim2.new(), Position = UDim2.new(), AnchorPoint = G.Vector2.zero, BackgroundColor3 = white, BackgroundTransparency = 0, BorderSizePixel = 1, Visible = true, ZIndex = 1, LayoutOrder = 0, Rotation = 0,
		} },
		Frame = { "GuiObject", {} },
		TextLabel = { "GuiObject", {
			Text = "Label", TextColor3 = black, TextSize = 8, TextScaled = false, TextWrapped = false, RichText = false, Font = Enum.Font.Legacy, TextTransparency = 0,
			TextStrokeTransparency = 1, TextStrokeColor3 = black, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center,
		} },
		UIStroke = { "Instance", { Color = black, Thickness = 1, Transparency = 0 } },
		UIListLayout = { "Instance", {
			Padding = G.UDim.new(), SortOrder = Enum.SortOrder.Name, FillDirection = Enum.FillDirection.Vertical, HorizontalAlignment = Enum.HorizontalAlignment.Left, VerticalAlignment = Enum.VerticalAlignment.Top,
		} },
		Sky = { "Instance", { StarCount = 3000, CelestialBodiesShown = true, SunAngularSize = 21, MoonAngularSize = 11 } },
		Atmosphere = { "Instance", { Density = 0.395, Offset = 0, Color = white, Decay = white, Glare = 0, Haze = 0 } },
		BloomEffect = { "Instance", { Enabled = true, Intensity = 1, Size = 24, Threshold = 2 } },
		SunRaysEffect = { "Instance", { Enabled = true, Intensity = 0.25, Spread = 1 } },
		ColorCorrectionEffect = { "Instance", { Enabled = true, Brightness = 0, Contrast = 0, Saturation = 0, TintColor = white } },
		-- services
		DataModel = { "Instance", { PlaceId = 1, GameId = 1, JobId = "" } },
		Players = { "Instance", { MaxPlayers = 8, RespawnTime = 5, CharacterAutoLoads = true }, { "PlayerAdded", "PlayerRemoving" } },
		Lighting = { "Instance", {
			Ambient = black, OutdoorAmbient = black, Brightness = 3, ClockTime = 14.5, GeographicLatitude = 0, GlobalShadows = true, ShadowSoftness = 0.2, EnvironmentDiffuseScale = 1,
			EnvironmentSpecularScale = 1, ExposureCompensation = 0, FogStart = 0, FogEnd = 100000, FogColor = white,
		} },
		RunService = { "Instance", {}, { "Heartbeat", "Stepped", "PreSimulation", "PostSimulation" } },
		ReplicatedStorage = { "Instance", {} }, ServerScriptService = { "Instance", {} }, ServerStorage = { "Instance", {} },
		CollectionService = { "Instance", {} }, DataStoreService = { "Instance", {} }, GlobalDataStore = { "Instance", {} },
		Debris = { "Instance", {} }, HttpService = { "Instance", {} }, PhysicsService = { "Instance", {} },
	}
	local ABSTRACT = { Instance = true, BasePart = true, GuiObject = true, Player = true, DataModel = true, GlobalDataStore = true }

	local resolved = {}
	local function resolve(class)
		if resolved[class] or not CLASSES[class] then
			return resolved[class]
		end
		local base, props, signals = CLASSES[class][1], CLASSES[class][2], CLASSES[class][3] or {}
		local out = { props = {}, signals = {}, chain = { class }, is = { [class] = true } }
		if base then
			local parent = resolve(base)
			for k, v in parent.props do
				out.props[k] = v
			end
			for k in parent.signals do
				out.signals[k] = true
			end
			for _, name in parent.chain do
				table.insert(out.chain, name)
				out.is[name] = true
			end
		end
		for k, v in props do
			out.props[k] = v
		end
		for _, name in signals do
			out.signals[name] = true
		end
		resolved[class] = out
		return out
	end

	-- Data crossing a DataStore or a remote is copied, and rejected where the engine would mangle it.
	local function copyPlain(v, what, isRemote, depth)
		depth = depth or 0
		assert(depth < 50, `{what}: cyclic or too deep`)
		local t = typeof(v)
		if t == "table" then
			assert(getmetatable(v) == nil, `{what}: metatables are lost`)
			local out, strings, numbers, highest = {}, 0, 0, 0
			for k, x in v do
				if realType(k) == "string" then
					strings += 1
				elseif realType(k) == "number" then
					numbers += 1
					highest = math.max(highest, k)
				else
					error(`{what}: {typeof(k)} table key`, 0)
				end
				out[k] = copyPlain(x, `{what}.{tostring(k)}`, isRemote, depth + 1)
			end
			if strings > 0 and numbers > 0 then
				error(`{what}: mixes string and number keys, some would be lost`, 0)
			elseif numbers > 0 and highest ~= numbers then
				error(`{what}: array has holes, entries would be lost`, 0)
			end
			return out
		elseif t == "string" or t == "boolean" or t == "nil" then
			return v
		elseif t == "number" then
			if not isRemote and (v ~= v or math.abs(v) == math.huge) then
				error(`{what}: {v} cannot be stored`, 0)
			end
			return v
		elseif isRemote and t ~= "function" and t ~= "thread" then
			return v
		end
		error(`{what}: {t} cannot be sent`, 0)
	end

	local Mock = {}

	-- The part of Roblox's service that outlives a server. Give one cloud to several worlds.
	function Mock.newCloud()
		return {
			data = {}, -- [store][key] = value
			mode = "ok", -- "ok" | "noaccess" (Studio API access off) | "unpublished" (GetDataStore itself errors)
			fail = nil, -- function(op, key) -> true makes that request error; "lostReply" writes, then errors
			latency = 0.1,
		}
	end

	function Mock.new(options)
		local W = {
			clock = 0,
			epoch = options.epoch or 1800000000,
			errors = {}, -- uncaught errors in game threads
			warnings = {},
			cloud = options.cloud or Mock.newCloud(),
			dt = options.dt or 1 / 20,
			onSent = nil, -- function(player, remoteName, args) for every server -> client message
		}
		local mainThread = coroutine.running()

		-- Scheduler ---------------------------------------------------------------------------------
		local sleeping, deferred, cancelled = {}, {}, setmetatable({}, { __mode = "k" })
		local order = 0
		local function resume(thread, ...)
			if cancelled[thread] or coroutine.status(thread) ~= "suspended" then
				return
			end
			local ok, err = coroutine.resume(thread, ...)
			if not ok then
				table.insert(W.errors, `{tostring(err)}\n{debug.traceback(thread)}`)
			end
		end
		local function toThread(f)
			return if realType(f) == "thread" then f else coroutine.create(expect(f, "function", "task library"))
		end
		local function schedule(at, thread, args)
			order += 1
			table.insert(sleeping, { at = at, order = order, thread = thread, args = args, since = W.clock })
		end
		local function drain()
			for _ = 1, 200 do
				if #deferred == 0 then
					return
				end
				local batch = deferred
				deferred = {}
				for _, item in batch do
					resume(item.thread, table.unpack(item.args, 1, item.args.n))
				end
			end
			table.insert(W.errors, "deferred threads re-entered more than 200 times in one frame")
			deferred = {}
		end
		local task = {}
		function task.spawn(f, ...)
			local thread = toThread(f)
			resume(thread, ...)
			return thread
		end
		function task.defer(f, ...)
			local thread = toThread(f)
			table.insert(deferred, { thread = thread, args = table.pack(...) })
			return thread
		end
		function task.delay(seconds, f, ...)
			local thread = toThread(f)
			schedule(W.clock + math.max(0, seconds or 0), thread, table.pack(...))
			return thread
		end
		function task.wait(seconds)
			local thread = coroutine.running()
			assert(thread ~= mainThread, "mock: the harness thread must step the world, not yield")
			schedule(W.clock + math.max(0, seconds or 0), thread)
			return coroutine.yield()
		end
		function task.cancel(thread)
			cancelled[expect(thread, "thread", "task.cancel")] = true
		end
		W.task = task

		-- Signals -----------------------------------------------------------------------------------
		local connMt = valueType("RBXScriptConnection", {}, {
			Disconnect = function(self)
				rawset(self, "Connected", false)
				local at = table.find(rawget(self, "list"), self)
				if at then
					table.remove(rawget(self, "list"), at)
				end
			end,
		})
		local function connect(self, fn, once)
			expect(fn, "function", `{rawget(self, "name")}:Connect`)
			local list = rawget(self, "list")
			local c = setmetatable({ Connected = true, fn = fn, once = once or false, list = list }, connMt)
			table.insert(list, c)
			return c
		end
		local signalMt = valueType("RBXScriptSignal", {}, {
			Connect = function(self, fn)
				return connect(self, fn)
			end,
			Once = function(self, fn)
				return connect(self, fn, true)
			end,
			Wait = function(self)
				local thread = coroutine.running()
				assert(thread ~= mainThread, "mock: the harness thread cannot wait for a signal")
				connect(self, function(...)
					resume(thread, ...)
				end, true)
				return coroutine.yield()
			end,
		})
		local function newSignal(name)
			return setmetatable({ list = {}, name = name }, signalMt)
		end
		local function fire(signal, ...)
			if not signal then
				return
			end
			for _, c in table.clone(rawget(signal, "list")) do
				if rawget(c, "Connected") then
					if rawget(c, "once") then
						c:Disconnect()
					end
					local run = if options.deferredSignals then task.defer else task.spawn
					run(rawget(c, "fn"), ...)
				end
			end
		end

		-- Instances ---------------------------------------------------------------------------------
		-- Raw fields: class, info, props, children, parent, attrs, sigs, attrSigs.
		local instMt = { [TYPE] = "Instance" }
		local methods = {} -- [class][name]
		local newInstance, worldRoot

		W.newForTest = function(...)
			return newInstance(...)
		end
		local function fireOn(inst, name, ...)
			fire(rawget(inst, "sigs")[name], ...) -- signals are created on first use, so unused ones cost nothing
		end
		W.fireOn = fireOn
		local function isA(inst, class)
			return rawget(inst, "info").is[class] == true
		end
		local function eachDescendant(inst, fn)
			for _, child in table.clone(rawget(inst, "children")) do
				fn(child)
				eachDescendant(child, fn)
			end
		end
		local function fullName(inst)
			local names = {}
			while inst and rawget(inst, "class") ~= "DataModel" do
				table.insert(names, 1, rawget(inst, "props").Name)
				inst = rawget(inst, "parent")
			end
			return table.concat(names, ".")
		end
		local function isUnder(inst, root)
			while inst do
				if inst == root then
					return true
				end
				inst = rawget(inst, "parent")
			end
			return false
		end
		local function setParent(inst, parent)
			local old = rawget(inst, "parent")
			if old == parent then
				return
			end
			if rawget(inst, "destroyed") or rawget(inst, "locked") then
				error(`The Parent property of {fullName(inst)} is locked`, 3)
			end
			if parent and isUnder(parent, inst) then
				error(`Attempt to set parent of {fullName(inst)} to {fullName(parent)} would result in circular reference`, 3)
			end
			if old then
				local siblings = rawget(old, "children")
				table.remove(siblings, table.find(siblings, inst))
			end
			rawset(inst, "parent", parent)
			if old then
				fireOn(old, "ChildRemoved", inst)
			end
			if parent then
				table.insert(rawget(parent, "children"), inst)
				fireOn(parent, "ChildAdded", inst)
				local up = parent
				while up do
					local signal = rawget(up, "sigs").DescendantAdded
					if signal then
						fire(signal, inst)
						eachDescendant(inst, function(d)
							fire(signal, d)
						end)
					end
					up = rawget(up, "parent")
				end
			end
			fireOn(inst, "AncestryChanged", inst, parent)
		end

		local carryWelds = {} -- Weld instances; those joining two models are followed by stepWelds

		local function orientation(frame)
			local x, y, z = frame:ToOrientation()
			return Vector3.new(math.deg(x), math.deg(y), math.deg(z))
		end
		instMt.__index = function(self, key)
			local v = rawget(self, "props")[key]
			if v ~= nil then
				return v
			elseif key == "Parent" then
				return rawget(self, "parent")
			elseif key == "ClassName" then
				return rawget(self, "class")
			end
			local info = rawget(self, "info")
			if info.props[key] == NIL then
				local frame = rawget(self, "props").CFrame
				if key == "Position" and frame then
					return frame.Position
				elseif (key == "Orientation" or key == "Rotation") and frame then
					return orientation(frame)
				end
				return nil
			elseif info.signals[key] then
				local signal = rawget(self, "sigs")[key]
				if not signal then
					signal = newSignal(key)
					rawget(self, "sigs")[key] = signal
				end
				return signal
			end
			for _, class in info.chain do
				local m = methods[class] and methods[class][key]
				if m then
					return m
				end
			end
			for _, child in rawget(self, "children") do
				if rawget(child, "props").Name == key then
					return child
				end
			end
			error(`{tostring(key)} is not a valid member of {rawget(self, "class")} "{fullName(self)}"`, 2)
		end
		instMt.__newindex = function(self, key, value)
			local info, props, class = rawget(self, "info"), rawget(self, "props"), rawget(self, "class")
			if key == "Parent" then
				if value ~= nil then
					expect(value, "Instance", `{class}.Parent`)
				end
				setParent(self, value)
				return
			end
			local default = info.props[key]
			if default == nil then
				error(`{tostring(key)} is not a valid property of {class} (or the mock does not list it)`, 2)
			elseif default == NIL then
				if (key == "Position" or key == "Orientation" or key == "Rotation") and props.CFrame then
					expect(value, "Vector3", `{class}.{key}`)
					if key == "Position" then
						self.CFrame = props.CFrame.Rotation + value
					else
						self.CFrame = T.eulerYXZ(math.rad(value.X), math.rad(value.Y), math.rad(value.Z)) + props.CFrame.Position
					end
					return
				elseif value ~= nil then
					expect(value, "Instance", `{class}.{key}`)
				end
			elseif typeof(default) ~= typeof(value) then
				if realType(default) == "string" and realType(value) == "number" then
					value = tostring(value)
				else
					error(`Unable to assign property {key}. {typeof(default)} expected, got {typeof(value)}`, 2)
				end
			elseif typeof(value) == "EnumItem" and rawget(default, "enumName") ~= rawget(value, "enumName") then
				error(`Unable to assign property {key}. {tostring(value)} is not a {rawget(default, "enumName")}`, 2)
			end
			if class == "IntValue" and key == "Value" then
				-- The engine stores a 64-bit integer; NaN or a huge double would come out as garbage.
				assert(value == value and math.abs(value) < 2 ^ 63, "IntValue.Value: does not fit an integer")
			end
			if class == "Humanoid" and key == "Health" then
				local before = props.Health
				props.Health = math.clamp(value, 0, props.MaxHealth)
				if props.Health ~= before then
					fireOn(self, "HealthChanged", props.Health)
					if props.Health <= 0 then
						fireOn(self, "Died")
					end
				end
				return
			end
			props[key] = value
			if class == "Weld" and key == "Part1" then
				carryWelds[self] = true
			end
		end
		instMt.__tostring = function(self)
			return rawget(self, "props").Name
		end
		function newInstance(class, name)
			local info = resolve(class)
			if not info then
				error(`Unable to create an Instance of type "{tostring(class)}" (or the mock does not list it)`, 3)
			end
			local props = {}
			for k, v in info.props do
				if v ~= NIL then
					props[k] = v
				end
			end
			props.Name = name or class
			return setmetatable({ class = class, info = info, props = props, children = {}, attrs = {}, sigs = {}, attrSigs = {} }, instMt)
		end

		-- Instance methods --------------------------------------------------------------------------
		local I = { IsA = isA, GetFullName = fullName }
		methods.Instance = I
		function I.GetChildren(self)
			return table.clone(rawget(self, "children"))
		end
		function I.GetDescendants(self)
			local out = {}
			eachDescendant(self, function(d)
				table.insert(out, d)
			end)
			return out
		end
		local function findWhere(self, test, recursive)
			for _, child in rawget(self, "children") do
				if test(child) then
					return child
				end
				local found = if recursive then findWhere(child, test, true) else nil
				if found then
					return found
				end
			end
			return nil
		end
		function I.FindFirstChild(self, name, recursive)
			expect(name, "string", "FindFirstChild")
			return findWhere(self, function(c)
				return rawget(c, "props").Name == name
			end, recursive)
		end
		function I.FindFirstChildOfClass(self, class)
			return findWhere(self, function(c)
				return rawget(c, "class") == class
			end)
		end
		function I.FindFirstChildWhichIsA(self, class, recursive)
			return findWhere(self, function(c)
				return isA(c, class)
			end, recursive)
		end
		function I.IsDescendantOf(self, other)
			return self ~= other and isUnder(self, other)
		end
		function I.WaitForChild(self, name, timeout)
			local started, warned = W.clock, false
			while true do
				local found = I.FindFirstChild(self, name)
				if found or (timeout and W.clock - started >= timeout) then
					return found
				end
				if not timeout and not warned and W.clock - started > 5 then
					warned = true
					table.insert(W.errors, `Infinite yield possible on '{fullName(self)}:WaitForChild("{name}")'`)
				end
				task.wait()
			end
		end
		function I.Destroy(self)
			if rawget(self, "destroyed") then
				return
			end
			fireOn(self, "Destroying")
			setParent(self, nil)
			local function kill(inst)
				rawset(inst, "destroyed", true)
				carryWelds[inst] = nil
				for _, signals in { rawget(inst, "sigs"), rawget(inst, "attrSigs") } do
					for _, s in signals do
						for _, c in rawget(s, "list") do
							rawset(c, "Connected", false)
						end
						table.clear(rawget(s, "list"))
					end
				end
				local children = rawget(inst, "children")
				rawset(inst, "children", {})
				for _, child in children do
					rawset(child, "parent", nil)
					kill(child)
				end
			end
			kill(self)
		end
		function I.Clone(self)
			local map = {}
			local function copy(inst)
				local out = newInstance(rawget(inst, "class"))
				map[inst] = out
				rawset(out, "props", table.clone(rawget(inst, "props")))
				rawset(out, "attrs", table.clone(rawget(inst, "attrs")))
				for _, child in rawget(inst, "children") do
					if rawget(child, "props").Archivable then
						local c = copy(child)
						rawset(c, "parent", out)
						table.insert(rawget(out, "children"), c)
					end
				end
				return out
			end
			local root = copy(self)
			for _, out in map do
				local props = rawget(out, "props")
				for k, v in table.clone(props) do
					if map[v] then
						props[k] = map[v]
					end
				end
			end
			return root
		end
		local ATTRIBUTE_TYPES = {
			string = true, boolean = true, number = true, ["nil"] = true, Color3 = true, Vector2 = true, Vector3 = true, CFrame = true, UDim = true, UDim2 = true, EnumItem = true,
		}
		function I.SetAttribute(self, name, value)
			expect(name, "string", "SetAttribute")
			assert(string.match(name, "^[%w_]+$"), "SetAttribute: bad attribute name")
			assert(ATTRIBUTE_TYPES[typeof(value)], `SetAttribute: {typeof(value)} is not a supported attribute type`)
			local attrs = rawget(self, "attrs")
			if attrs[name] ~= value then
				attrs[name] = value
				fire(rawget(self, "attrSigs")[name])
			end
		end
		function I.GetAttribute(self, name)
			return rawget(self, "attrs")[name]
		end
		function I.GetAttributes(self)
			return table.clone(rawget(self, "attrs"))
		end
		function I.GetAttributeChangedSignal(self, name)
			local signals = rawget(self, "attrSigs")
			signals[name] = signals[name] or newSignal(name)
			return signals[name]
		end

		local function pivotOf(model)
			return if model.PrimaryPart then model.PrimaryPart.CFrame else model.WorldPivot
		end
		local function moveBy(model, delta)
			eachDescendant(model, function(d)
				if isA(d, "BasePart") then
					d.CFrame = delta * d.CFrame
				end
			end)
		end
		methods.Model = {
			GetPivot = pivotOf,
			PivotTo = function(self, target)
				expect(target, "CFrame", "PivotTo")
				moveBy(self, target * pivotOf(self):Inverse())
				self.WorldPivot = target
				if self.PrimaryPart then
					self.PrimaryPart.CFrame = target -- exact, or rounding errors double with every move
				end
			end,
		}
		methods.Workspace = { GetServerTimeNow = function()
			return W.epoch + W.clock
		end }

		local function send(remote, player, ...)
			local args = table.pack(...)
			for i = 1, args.n do
				args[i] = copyPlain(args[i], `{remote.Name}:FireClient argument {i}`, true)
			end
			if W.onSent then
				W.onSent(player, remote.Name, args)
			end
		end

		-- Services ----------------------------------------------------------------------------------
		local game = newInstance("DataModel", "Game")
		rawget(game, "props").JobId = options.jobId or "job"
		local services = {}
		local function service(class)
			if not services[class] then
				local s = newInstance(class)
				services[class] = s
				rawset(s, "parent", game)
				rawset(s, "locked", true)
				table.insert(rawget(game, "children"), s)
			end
			return services[class]
		end
		W.service = service
		worldRoot = service("Workspace")
		local Players = service("Players")
		local function getPlayers()
			local out = {}
			for _, p in rawget(Players, "children") do
				table.insert(out, p)
			end
			return out
		end
		methods.RemoteEvent = {
			FireClient = function(self, player, ...)
				if typeof(player) ~= "Instance" or not isA(player, "Player") then
					error("FireClient: player argument must be a Player object", 2)
				end
				if rawget(player, "parent") then
					send(self, player, ...)
				end
			end,
			FireAllClients = function(self, ...)
				for _, p in getPlayers() do
					send(self, p, ...)
				end
			end,
		}
		local closeCallbacks = {}
		methods.DataModel = {
			GetService = function(_, name)
				expect(name, "string", "GetService")
				return service(name)
			end,
			BindToClose = function(_, fn)
				table.insert(closeCallbacks, expect(fn, "function", "BindToClose"))
			end,
		}
		methods.RunService = {
			IsServer = function()
				return true
			end,
			IsClient = function()
				return false
			end,
			IsStudio = function()
				return options.studio or false
			end,
		}
		methods.Debris = { AddItem = function(_, item, lifetime)
			expect(item, "Instance", "Debris:AddItem")
			task.delay(lifetime or 10, I.Destroy, item)
		end }
		local guids = 0
		methods.HttpService = { GenerateGUID = function()
			guids += 1
			return `{options.jobId or "job"}-{W.epoch}-{guids}`
		end }
		methods.CollectionService = { AddTag = function() end }
		local groups = {}
		methods.PhysicsService = {
			RegisterCollisionGroup = function(_, name)
				assert(not groups[name], `collision group {name} already exists`)
				groups[name] = true
			end,
			IsCollisionGroupRegistered = function(_, name)
				return groups[name] == true
			end,
			CollisionGroupSetCollidable = function(_, a, b)
				assert(groups[a] and groups[b], "unknown collision group")
			end,
		}

		-- DataStores: every request takes `cloud.latency` virtual seconds and may be told to fail.
		local cloud = W.cloud
		local function request(op, store, key)
			expect(key, "string", `{op} key`)
			assert(#key > 0 and #key <= 50, `{op}: key must be 1 to 50 characters`)
			task.wait(cloud.latency)
			if cloud.mode == "noaccess" then
				error("403: Studio does not have access to API services.", 0)
			end
			local failure = if cloud.fail then cloud.fail(op, key) else false
			if failure == true then
				error(`502: injected {op} failure`, 0)
			end
			local name = rawget(store, "props").Name
			cloud.data[name] = cloud.data[name] or {}
			return cloud.data[name], failure
		end
		methods.GlobalDataStore = {
			GetAsync = function(self, key)
				return copyPlain(request("GetAsync", self, key)[key], "GetAsync")
			end,
			SetAsync = function(self, key, value)
				value = copyPlain(value, "SetAsync")
				request("SetAsync", self, key)[key] = value
			end,
			UpdateAsync = function(self, key, transform)
				expect(transform, "function", "UpdateAsync")
				local data, failure = request("UpdateAsync", self, key)
				-- The engine forbids yielding inside the transform.
				local thread = coroutine.create(transform)
				local ok, new, userIds = coroutine.resume(thread, copyPlain(data[key], "UpdateAsync"))
				if not ok then
					error(new, 0)
				elseif coroutine.status(thread) ~= "dead" then
					error("UpdateAsync: the transform function yielded", 0)
				elseif new == nil then
					return nil -- cancelled by the game, nothing written
				end
				for _, id in userIds or {} do
					assert(id > 0, "UpdateAsync: user ids must be positive")
				end
				data[key] = copyPlain(new, "UpdateAsync")
				if failure == "lostReply" then
					error("504: injected timeout after the write went through", 0)
				end
				return copyPlain(new, "UpdateAsync")
			end,
		}
		methods.DataStoreService = { GetDataStore = function(_, name)
			expect(name, "string", "GetDataStore")
			if cloud.mode == "unpublished" then
				error("You must publish this place to the web to access DataStore.", 2)
			end
			return newInstance("GlobalDataStore", name)
		end }

		-- Players -----------------------------------------------------------------------------------
		methods.Players = {
			GetPlayers = getPlayers,
			GetPlayerFromCharacter = function(_, character)
				for _, p in getPlayers() do
					if character ~= nil and p.Character == character then
						return p
					end
				end
				return nil
			end,
		}
		local function removeCharacter(player)
			local character = player.Character
			if character then
				fireOn(player, "CharacterRemoving", character)
				player.Character = nil
				character:Destroy()
			end
		end
		local LIMBS = { Head = Vector3.new(0, 1.5, 0), UpperTorso = Vector3.new(0, 0.2, 0), RightHand = Vector3.new(1.5, -0.5, 0) }
		local function loadCharacter(player)
			removeCharacter(player)
			local model = newInstance("Model", player.Name)
			local root = newInstance("Part", "HumanoidRootPart")
			root.Size = Vector3.new(2, 2, 1)
			root.Parent = model
			for name, at in LIMBS do
				local part = newInstance("Part", name)
				part.Size = Vector3.one
				part.Position = at
				part.Parent = model
			end
			local humanoid = newInstance("Humanoid")
			humanoid.Parent = model
			model.PrimaryPart = root
			local spawnAt = Vector3.new(0, 5, 0)
			eachDescendant(worldRoot, function(d)
				if rawget(d, "class") == "SpawnLocation" then
					spawnAt = d.Position + Vector3.new(0, 3 + d.Size.Y / 2, 0)
				end
			end)
			player.Character = model
			model.Parent = worldRoot
			humanoid.Died:Connect(function()
				task.delay(Players.RespawnTime, function()
					if rawget(player, "parent") and player.Character == model then
						loadCharacter(player)
					end
				end)
			end)
			fireOn(player, "CharacterAdded", model)
			model:PivotTo(CFrame.new(spawnAt)) -- the engine places it after CharacterAdded handlers start
		end
		function W.addPlayer(userId, name, onCreated)
			local player = newInstance("Player", name)
			player.UserId, player.DisplayName = userId, name
			newInstance("Backpack").Parent = player
			newInstance("PlayerGui").Parent = player
			onCreated(player) -- before the server can send this player anything
			player.Parent = Players
			fireOn(Players, "PlayerAdded", player)
			task.delay(0.1, function()
				if rawget(player, "parent") then
					loadCharacter(player)
				end
			end)
			return player
		end
		function W.removePlayer(player)
			if not rawget(player, "parent") or rawget(player, "leaving") then
				return
			end
			rawset(player, "leaving", true)
			fireOn(Players, "PlayerRemoving", player)
			drain() -- deferred handlers still see the character
			removeCharacter(player)
			setParent(player, nil)
			rawset(player, "destroyed", true)
		end
		methods.Player = { Kick = function(self, message)
			rawset(self, "kicked", message or "")
			W.removePlayer(self)
		end }
		function W.kickReason(player)
			return rawget(player, "kicked")
		end

		-- Scripts -----------------------------------------------------------------------------------
		local globals = {}
		local function compileScript(inst)
			return options.compile(rawget(inst, "source"), `={fullName(inst)}`, setmetatable({ script = inst }, { __index = globals }))
		end
		local LOADING, moduleCache = {}, {}
		function W.require(inst)
			assert(typeof(inst) == "Instance" and rawget(inst, "class") == "ModuleScript", "require: not a ModuleScript")
			if moduleCache[inst] == LOADING then
				error(`Requested module was required recursively: {fullName(inst)}`, 2)
			elseif not moduleCache[inst] then
				moduleCache[inst] = LOADING
				local result = table.pack(compileScript(inst)())
				assert(result.n == 1 and result[1] ~= nil, `{fullName(inst)}: Module code did not return exactly one value`)
				moduleCache[inst] = { result[1] }
			end
			return moduleCache[inst][1]
		end
		-- files: { ["server/Main.server.luau"] = source }. Same mapping as tools/build_place.py; client files are skipped.
		function W.mountSources(files)
			newInstance("Folder", "BrainrotModels").Parent = service("ReplicatedStorage")
			local folders = { shared = newInstance("Folder", "Shared"), server = newInstance("Folder", "Server") }
			folders.shared.Parent = service("ReplicatedStorage")
			folders.server.Parent = service("ServerScriptService")
			for path, source in files do
				local top, name = string.match(path, "^(%w+)/([^/]+)%.luau$")
				if folders[top] then
					local scriptName = string.match(name, "^(.+)%.server$")
					local inst = newInstance(if scriptName then "Script" else "ModuleScript", scriptName or name)
					rawset(inst, "source", source)
					inst.Parent = folders[top]
				end
			end
		end
		function W.runServerScripts()
			for _, d in service("ServerScriptService"):GetDescendants() do
				if rawget(d, "class") == "Script" then
					task.spawn(compileScript(d))
				end
			end
		end

		-- Globals the game sees ---------------------------------------------------------------------
		local rngState = ((options.seed or 1) * 7919 + 17) % 2147483646 + 1
		local function random() -- Park-Miller: exact in doubles, so runs repeat on every platform
			rngState = (rngState * 48271) % 2147483647
			return (rngState - 1) / 2147483646
		end
		local function randomInt(a, b)
			assert(a <= b, "interval is empty")
			return math.min(b, a + math.floor(random() * (b - a + 1)))
		end
		W.random, W.randomInt = random, randomInt
		local randomMt = valueType("Random", {}, {
			NextNumber = function(_, a, b)
				return if a then a + random() * (b - a) else random()
			end,
			NextInteger = function(_, a, b)
				return randomInt(a, b)
			end,
		})
		local mathLib = table.clone(math)
		mathLib.random = function(a, b)
			if a == nil then
				return random()
			end
			return if b == nil then randomInt(1, a) else randomInt(a, b)
		end
		local function virtualClock()
			return W.clock
		end
		for k, v in G do
			globals[k] = v
		end
		for k, v in {
			assert = assert, error = error, ipairs = ipairs, pairs = pairs, next = next, pcall = pcall, xpcall = xpcall, select = select, rawequal = rawequal, rawget = rawget,
			rawset = rawset, rawlen = rawlen, setmetatable = setmetatable, getmetatable = getmetatable, tonumber = tonumber, tostring = tostring,
			string = string, table = table, coroutine = coroutine, utf8 = utf8, bit32 = bit32, debug = debug, math = mathLib,
			os = { clock = virtualClock, time = function()
				return math.floor(W.epoch + W.clock)
			end },
			type = T.type, typeof = typeof, task = task, game = game, workspace = worldRoot, require = W.require, time = virtualClock,
			print = function() end,
			warn = function(...)
				local parts = {}
				for i, v in { ... } do
					parts[i] = tostring(v)
				end
				table.insert(W.warnings, table.concat(parts, " "))
			end,
			Instance = { new = function(class, parent)
				if ABSTRACT[class] or services[class] then
					error(`Unable to create an Instance of type "{class}"`, 2)
				end
				local inst = newInstance(class)
				if parent then
					inst.Parent = parent
				end
				return inst
			end },
			Random = { new = function()
				return setmetatable({}, randomMt)
			end },
		} do
			globals[k] = v
		end

		-- Stepping ----------------------------------------------------------------------------------
		local function stepWelds()
			for weld in carryWelds do
				local a, b = weld.Part0, weld.Part1
				if a and b and weld.Enabled and not b.Anchored and isUnder(a, worldRoot) and isUnder(b, worldRoot) then
					b.CFrame = a.CFrame * weld.C0 * weld.C1:Inverse()
				end
			end
		end
		function W.step(dt)
			dt = dt or W.dt
			assert(coroutine.running() == mainThread, "only the harness thread may step the world")
			W.clock += dt
			local now, due, later = W.clock + 1e-9, {}, {}
			for _, item in sleeping do
				table.insert(if item.at <= now then due else later, item)
			end
			sleeping = later
			table.sort(due, function(a, b)
				return if a.at == b.at then a.order < b.order else a.at < b.at
			end)
			for _, item in due do
				if item.args then
					resume(item.thread, table.unpack(item.args, 1, item.args.n))
				else
					resume(item.thread, W.clock - item.since)
				end
			end
			drain()
			stepWelds()
			local run = service("RunService")
			fireOn(run, "Stepped", W.clock, dt)
			fireOn(run, "Heartbeat", dt)
			drain()
		end
		-- Works from the harness thread (steps the world) and from bot threads (yields).
		function W.sleep(seconds)
			if coroutine.running() ~= mainThread then
				task.wait(seconds)
				return
			end
			local stop = W.clock + seconds
			repeat
				W.step(math.max(1e-6, math.min(W.dt, stop - W.clock)))
			until W.clock >= stop - 1e-9
		end
		-- Orderly shutdown: BindToClose callbacks start, players are removed, and the engine allows 30 seconds.
		function W.shutdown()
			local pending = #closeCallbacks
			for _, fn in closeCallbacks do
				task.spawn(function()
					local ok, err = pcall(fn)
					if not ok then
						table.insert(W.errors, `BindToClose: {tostring(err)}`)
					end
					pending -= 1
				end)
			end
			for _, player in getPlayers() do
				W.removePlayer(player)
			end
			local started = W.clock
			repeat
				W.step()
			until pending == 0 or W.clock - started > 30
			if pending > 0 then
				table.insert(W.errors, "BindToClose did not finish within 30 seconds")
			end
		end
		return W
	end

	return Mock
end
