--!nonstrict
-- Builds a pretend Roblox server with pretend players, loads the real game code into it, and
-- gives tests a remote control: step time, join, move, fire remotes, break the DataStore.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local Gui = require("./gui")
local InstanceEngine = require("./instance")
local Scheduler = require("./scheduler")
local Signal = require("./signal")

local World = {}
World.__index = World

local CFrame, Vector3 = roblox.CFrame, roblox.Vector3
local EPOCH = 1767225600 -- a fixed start date keeps every run identical

-- Counted across every world, because two real servers never make the same ID.
local guidCount = 0

-- Roblox's Random, with a fixed sequence so a failing test fails the same way every time.
local randomCount = 0
local Random = {}
function Random.new(seed: number?): any
	randomCount += 1
	local state = ((seed or randomCount * 7919) * 48271 + 11) % 2147483647
	if state == 0 then
		state = 1
	end
	local self = {}
	local function roll(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
	for _ = 1, 5 do
		roll()
	end
	function self:NextNumber(min: number?, max: number?): number
		return (min or 0) + roll() * ((max or 1) - (min or 0))
	end
	function self:NextInteger(min: number, max: number): number
		return min + math.floor(roll() * (max - min + 1))
	end
	function self:Shuffle(list: { any })
		for index = #list, 2, -1 do
			local other = self:NextInteger(1, index)
			list[index], list[other] = list[other], list[index]
		end
	end
	return self
end

-- Mesh data is large and never changes during a run, so read each file once.
local textCache = {}
local function readText(path: string): string
	textCache[path] = textCache[path] or fs.readFile(path)
	return textCache[path]
end

-- What survives a trip through a RemoteEvent, following Roblox's rules.
local function overTheWire(world: any, value: any, depth: number?): any
	local kind = type(value)
	if kind == "function" or kind == "thread" then
		return nil
	elseif kind == "table" and not world.instances.isInstance(value) then
		if (depth or 0) > 50 then
			error("tables cannot be cyclic", 0)
		end
		local copy = {}
		local hasArray, hasKeys = #value > 0, false
		for key, item in value do
			if type(key) ~= "number" then
				hasKeys = true
			end
			copy[key] = overTheWire(world, item, (depth or 0) + 1)
		end
		if hasArray and hasKeys then
			error("remote argument mixes list and dictionary keys, which Roblox silently drops", 0)
		end
		return copy
	end
	return value
end

-- DataStores only hold JSON-like values.
local function assertStorable(world: any, value: any, path: string)
	local kind = type(value)
	if kind == "table" and not world.instances.isInstance(value) then
		local hasArray, hasKeys = #value > 0, false
		for key, item in value do
			if type(key) == "string" then
				hasKeys = true
			elseif type(key) ~= "number" then
				error(`DataStore key at {path} is a {type(key)}`, 0)
			end
			assertStorable(world, item, `{path}.{key}`)
		end
		if hasArray and hasKeys then
			error(`DataStore table at {path} mixes list and dictionary keys`, 0)
		end
	elseif kind == "number" then
		if value ~= value or value == math.huge or value == -math.huge then
			error(`DataStore number at {path} is not finite`, 0)
		end
	elseif kind ~= "string" and kind ~= "boolean" and kind ~= "nil" then
		error(`DataStore cannot save a {world.typeof(value)} at {path}`, 0)
	end
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = deepCopy(item)
	end
	return copy
end

function World.new(options: any?)
	options = options or {}
	local self = setmetatable({}, World)
	self.options = options
	self.scheduler = Scheduler.new()
	self.serverContext = { name = "server", isServer = true, modules = {} }
	self.scheduler.current = self.serverContext
	self.task = self.scheduler:taskLibrary()
	self.logs = {}
	self.warnings = {}
	self.clients = {}
	self.isStudio = options.isStudio or false
	-- Pass another world's `stores` to act like a second server sharing the same cloud data.
	self.stores = options.stores or {}
	self.renderSteps = {}
	self.epoch = options.epoch or EPOCH
	self.dataStoreFailure = nil :: ((string, string) -> boolean)?
	self.closing = {}

	self.typeof = function(value: any): string
		if type(value) == "table" then
			if self.instances and self.instances.isInstance(value) then
				return "Instance"
			elseif rawget(value, "isSignal") then
				return "RBXScriptSignal"
			elseif rawget(value, "isConnection") then
				return "RBXScriptConnection"
			end
			return "table"
		end
		return typeof(value)
	end

	self.collection = { sets = {}, added = {}, removed = {} }
	function self.collection.signal(group: any, tag: string)
		group[tag] = group[tag] or Signal.new(self.scheduler, tag)
		return group[tag]
	end
	function self.collection.add(instance: any, tag: string)
		local tags = self.instances.data[instance].tags
		if tags[tag] then
			return
		end
		tags[tag] = true
		self.collection.sets[tag] = self.collection.sets[tag] or {}
		table.insert(self.collection.sets[tag], instance)
		if self.collection.added[tag] then
			self.collection.added[tag]:fire(instance)
		end
	end
	function self.collection.remove(instance: any, tag: string)
		self.instances.data[instance].tags[tag] = nil
		local set = self.collection.sets[tag]
		local index = set and table.find(set, instance)
		if index then
			table.remove(set, index)
			if self.collection.removed[tag] then
				self.collection.removed[tag]:fire(instance)
			end
		end
	end

	self.instances = InstanceEngine.new(self)
	self:buildServices()
	Gui.install(self)
	self:buildEnvironment()
	return self
end

function World.service(self: any, name: string)
	local existing = self.services[name]
	if not existing then
		if not roblox.getReflectionDatabase():GetClass(name) then
			error(`'{name}' is not a valid Service name`, 0)
		end
		existing = self.instances.create(name)
		self.instances.asHarness(function()
			existing.Parent = self.game
		end)
		self.services[name] = existing
	end
	return existing
end

function World.buildServices(self: any)
	local engine, scheduler = self.instances, self.scheduler
	local data = engine.data
	self.services = {}
	self.game = engine.create("DataModel")
	data[self.game].name = "Game"
	local methods = engine.classMethods

	methods.DataModel = {
		GetService = function(_, name)
			return self:service(name)
		end,
		BindToClose = function(_, fn)
			table.insert(self.closing, fn)
		end,
		IsLoaded = function()
			return true
		end,
	}
	data[self.game].getters = {
		JobId = function()
			return self.options.jobId or "job-1"
		end,
		PlaceId = function()
			return self.options.placeId or 1
		end,
		PrivateServerId = function()
			return ""
		end,
		Workspace = function()
			return self:service("Workspace")
		end,
	}

	methods.RunService = {
		IsServer = function()
			return scheduler.current.isServer
		end,
		IsClient = function()
			return not scheduler.current.isServer
		end,
		IsStudio = function()
			return self.isStudio
		end,
		IsRunning = function()
			return not self.isEdit
		end,
		BindToRenderStep = function(_, name, priority, fn)
			assert(type(name) == "string" and type(priority) == "number", "BindToRenderStep wants a name and a number")
			local player = scheduler.current.player
			self.renderSteps[player] = self.renderSteps[player] or {}
			table.insert(self.renderSteps[player], { name = name, link = engine.eventOf(self:service("RunService"), "PreRender"):Connect(fn) })
		end,
		-- Like Roblox, forgetting a name that was never bound is fine, and it forgets every function
		-- that was bound with that name.
		UnbindFromRenderStep = function(_, name)
			local steps = self.renderSteps[scheduler.current.player] or {}
			for index = #steps, 1, -1 do
				if steps[index].name == name then
					steps[index].link:Disconnect()
					table.remove(steps, index)
				end
			end
		end,
	}
	local run = self:service("RunService")
	table.insert(scheduler.steps, function(dt)
		for _, name in { "PreRender", "RenderStepped", "PreSimulation", "Stepped", "PostSimulation", "Heartbeat" } do
			local signal = data[run].events[name]
			if signal then
				if name == "Stepped" then
					signal:fire(scheduler.now, dt)
				else
					signal:fire(dt)
				end
			end
		end
	end)

	methods.CollectionService = {
		GetTagged = function(_, tag)
			-- Like Roblox, only things that are actually in the game count.
			local found = {}
			for _, instance in self.collection.sets[tag] or {} do
				if instance:IsDescendantOf(self.game) then
					table.insert(found, instance)
				end
			end
			return found
		end,
		HasTag = function(_, instance, tag)
			return data[instance].tags[tag] == true
		end,
		AddTag = function(_, instance, tag)
			instance:AddTag(tag)
		end,
		RemoveTag = function(_, instance, tag)
			instance:RemoveTag(tag)
		end,
		GetInstanceAddedSignal = function(_, tag)
			return self.collection.signal(self.collection.added, tag)
		end,
		GetInstanceRemovedSignal = function(_, tag)
			return self.collection.signal(self.collection.removed, tag)
		end,
	}

	-- Players ----------------------------------------------------------------------------------
	local players = self:service("Players")
	data[players].getters = {
		LocalPlayer = function()
			return scheduler.current.player
		end,
	}
	data[players].props.MaxPlayers = 6
	methods.Players = {
		GetPlayers = function()
			local list = {}
			for _, child in data[players].children do
				if data[child].className == "Player" then
					table.insert(list, child)
				end
			end
			return list
		end,
		GetPlayerByUserId = function(_, id)
			for _, child in data[players].children do
				if data[child].props.UserId == id then
					return child
				end
			end
			return nil
		end,
		GetPlayerFromCharacter = function(_, character)
			for _, child in data[players].children do
				if data[child].props.Character == character then
					return child
				end
			end
			return nil
		end,
	}
	methods.Player = {
		Kick = function(player, reason)
			self.kicked = self.kicked or {}
			self.kicked[player] = reason or ""
			self:leave(player)
		end,
		LoadCharacter = function(player)
			self:spawnCharacter(player)
		end,
		LoadCharacterAsync = function(player)
			self:spawnCharacter(player)
		end,
		DistanceFromCharacter = function(player, point)
			local character = data[player].props.Character
			return if character then (character:GetPivot().Position - point).Magnitude else 0
		end,
	}

	-- Remotes ----------------------------------------------------------------------------------
	local function deliver(fn)
		local lag = self.options.lag or 0
		if lag > 0 then
			scheduler:push(scheduler.now + lag, fn)
		else
			fn()
		end
	end
	local remote = {
		FireServer = function(event, ...)
			local context = scheduler.current
			if context.isServer then
				error("FireServer can only be called from the client", 2)
			end
			local args = table.pack(...)
			for index = 1, args.n do
				args[index] = overTheWire(self, args[index])
			end
			if self.loseMessage and self.loseMessage(data[event].name) then
				return
			end
			deliver(function()
				if data[context.player].parent then
					engine.eventOf(event, "OnServerEvent"):fire(context.player, table.unpack(args, 1, args.n))
				end
			end)
		end,
		FireClient = function(event, player, ...)
			if not scheduler.current.isServer then
				error("FireClient can only be called from the server", 2)
			end
			if not engine.isInstance(player) or data[player].className ~= "Player" then
				error("FireClient: player argument must be a Player object", 2)
			end
			local args = table.pack(...)
			for index = 1, args.n do
				args[index] = overTheWire(self, args[index])
			end
			local client = self.clients[player]
			-- Tests can set `loseMessage = function(name)` to return true, and it never arrives.
			if client and not (self.loseMessage and self.loseMessage(data[event].name)) then
				table.insert(client.received, { event = data[event].name, args = args })
				deliver(function()
					engine.eventOf(event, "OnClientEvent"):fireTo(client.context, table.unpack(args, 1, args.n))
				end)
			end
		end,
	}
	remote.FireAllClients = function(event, ...)
		for _, player in methods.Players.GetPlayers() do
			remote.FireClient(event, player, ...)
		end
	end
	methods.RemoteEvent = remote
	methods.UnreliableRemoteEvent = remote
	methods.BindableEvent = {
		Fire = function(event, ...)
			engine.eventOf(event, "Event"):fire(...)
		end,
	}

	-- DataStores -------------------------------------------------------------------------------
	-- Tests can set `dataStoreFailure = function(action, key)` to return true (the request fails)
	-- or "after" (the write works, but Roblox reports a failure, which really happens).
	self.storeCalls = {}
	local function storeCall(action: string, name: string, key: string, commit: (() -> ())?)
		local delay = self.options.dataStoreDelay or 0.1
		if type(delay) == "function" then
			delay = delay(action, key)
		end
		table.insert(self.storeCalls, { action = action, key = key, at = self.scheduler.now })
		self.task.wait(delay)
		local failure = self.dataStoreFailure and self.dataStoreFailure(action, key)
		if failure ~= true and commit then
			commit()
		end
		if failure then
			error(`502: API Services rejected request with error: {action} {name}/{key}`, 0)
		end
	end
	methods.DataStoreService = {
		GetDataStore = function(_, name)
			if self.options.unpublished then
				error("You must publish this place to the web to access DataStore.", 0)
			end
			self.stores[name] = self.stores[name] or {}
			local store = engine.create("DataStore")
			data[store].name = name
			return store
		end,
	}
	methods.GlobalDataStore = {
		GetAsync = function(store, key)
			storeCall("Get", store.Name, key)
			return deepCopy(self.stores[store.Name][key])
		end,
		SetAsync = function(store, key, value)
			assertStorable(self, value, key)
			local copy = deepCopy(value)
			storeCall("Set", store.Name, key, function()
				self.stores[store.Name][key] = copy
			end)
		end,
		UpdateAsync = function(store, key, transform)
			local values = self.stores[store.Name]
			local result
			storeCall("Update", store.Name, key, function()
				while true do
					local before = values[key]
					local finished = false
					local thread = coroutine.create(function()
						result = transform(deepCopy(before))
						finished = true
					end)
					local ok, message = coroutine.resume(thread)
					if not ok then error(message, 0) end
					assert(finished, "the UpdateAsync function paused, which Roblox does not allow")
					if result == nil then
						return
					end
					assertStorable(self, result, key)
					result = deepCopy(result)
					-- Another server can write in between. Roblox then runs the function again.
					if self.beforeCommit then
						self.beforeCommit(key)
					end
					if values[key] == before then
						values[key] = result
						return
					end
				end
			end)
			return deepCopy(result)
		end,
		RemoveAsync = function(store, key)
			storeCall("Remove", store.Name, key, function()
				self.stores[store.Name][key] = nil
			end)
		end,
	}

	-- Lighting ---------------------------------------------------------------------------------
	-- Roblox does not publish how it places the sun. This one circles east to west over the day and
	-- leans with the latitude, which is close enough to test code that asks where the sun is.
	methods.Lighting = {
		GetSunDirection = function(lighting)
			if self.sunStuck then
				return Vector3.yAxis
			end
			local turn = 2 * math.pi * lighting.ClockTime / 24
			local path = CFrame.fromAxisAngle(Vector3.xAxis, math.rad(23.5 - lighting.GeographicLatitude))
			return path * Vector3.new(math.sin(turn), -math.cos(turn), 0)
		end,
	}

	-- Meshes -----------------------------------------------------------------------------------
	-- Set to "denied" (published game without the setting) or "budget" (phone out of memory).
	self.meshMode = "ok"
	self.meshesAlive = 0
	self.uploads = {}
	local function meshBounds(mesh)
		local low, high
		for _, vertex in data[mesh].mesh.Vertex do
			low = if low then low:Min(vertex) else vertex
			high = if high then high:Max(vertex) else vertex
		end
		return low, high
	end
	local function meshAllowed()
		if self.meshMode == "denied" then
			error("EditableMesh is not enabled for this experience", 0)
		end
	end
	local content = {
		none = { SourceType = "None" },
		fromObject = function(object)
			assert(object ~= nil, "Content.fromObject needs an object")
			return { SourceType = "Object", Object = object }
		end,
		fromUri = function(uri)
			return { SourceType = "Uri", Uri = uri }
		end,
		fromAssetId = function(id)
			return { SourceType = "Uri", Uri = `rbxassetid://{id}` }
		end,
	}
	self.content = content
	methods.EditableMesh = {
		BatchAdd = function(mesh, attribute, values, alphas)
			local kind = attribute.Name
			local store = data[mesh].mesh
			local list = store[kind]
			assert(list, `BatchAdd does not support {kind}`)
			local ids = {}
			for index, value in values do
				if kind == "Vertex" or kind == "Normal" then
					assert(typeof(value) == "Vector3" and value == value, `{kind} {index} is not a valid Vector3`)
				elseif kind == "Color" then
					assert(typeof(value) == "Color3", `Color {index} is not a Color3`)
					assert(alphas and #alphas == #values, "colors need a matching list of alphas")
				elseif kind == "Face" then
					assert(#value == 3 or #value == 4, "a face needs 3 or 4 corners")
					local seen = {}
					for _, id in value do
						assert(store.Vertex[id], `face {index} uses a vertex that does not exist`)
						assert(not seen[id], `face {index} uses the same vertex twice`)
						seen[id] = true
					end
				end
				store.nextId += 1
				list[store.nextId] = value
				ids[index] = store.nextId
			end
			local vertices, faces = 0, 0
			for _ in store.Vertex do vertices += 1 end
			for _ in store.Face do faces += 1 end
			assert(vertices <= 60000 and faces <= 20000, "mesh is over Roblox's limits")
			return ids
		end,
		BatchSetFaceAttributes = function(mesh, faceIds, lists)
			local store = data[mesh].mesh
			assert(#faceIds == #lists, "face and attribute lists differ in length")
			for index, faceId in faceIds do
				assert(store.Face[faceId], "unknown face")
				for _, id in lists[index] do
					local kind = if store.Normal[id] then "Normal" elseif store.Color[id] then "Color" else nil
					assert(kind, "unknown normal or color ID")
					store.corners[kind] = store.corners[kind] or {}
					store.corners[kind][faceId] = lists[index]
				end
			end
		end,
		RemoveUnused = function()
			return {}
		end,
		Destroy = function(mesh)
			if not data[mesh].gone then
				data[mesh].gone = true
				self.meshesAlive -= 1
			end
		end,
	}
	methods.AssetService = {
		CreateEditableMesh = function()
			meshAllowed()
			if self.meshMode == "budget" or self.meshesAlive >= (self.options.meshBudget or math.huge) then
				return nil
			end
			local mesh = engine.create("EditableMesh")
			data[mesh].mesh = { Vertex = {}, Normal = {}, Color = {}, Face = {}, corners = {}, nextId = 1000 }
			self.meshesAlive += 1
			return mesh
		end,
		CreateDataModelContentAsync = function(_, source)
			meshAllowed()
			self.task.wait(0.01)
			local results = self.environment.Enum.CreateContentResult
			if self.options.noOpaqueMeshes then
				return results.StorageLimitExceeded, content.none
			end
			local low, high = meshBounds(source.Object)
			return results.Success, { SourceType = "Opaque", low = low, high = high }
		end,
		CreateMeshPartAsync = function(_, source, options)
			self.task.wait(0.01)
			local low, high
			if source.SourceType == "Object" then
				meshAllowed()
				assert(not data[source.Object].gone, "the EditableMesh was already destroyed")
				low, high = meshBounds(source.Object)
			elseif source.SourceType == "Opaque" then
				low, high = source.low, source.high
			else
				local upload = self.uploads[source.Uri]
				assert(upload, `failed to load {source.Uri}`)
				low, high = upload.low, upload.high
			end
			if source.SourceType ~= "Uri" and scheduler.current.isServer and not self.isEdit then
				error("CHECKERBOARD: runtime meshes built on the server do not reach players", 0)
			end
			local part = engine.create("MeshPart")
			data[part].props.Size = high - low
			data[part].props.MeshContent = source
			for key, value in options or {} do
				data[part].props[key] = value
			end
			return part
		end,
		CreatePlatformContentAsync = function(_, mesh, _, options)
			assert(self.isEdit, "UnsupportedContext")
			self.task.wait(0.1)
			self.uploadCalls = (self.uploadCalls or 0) + 1
			local failure = self.uploadFailure and self.uploadFailure(self.uploadCalls, options.Name)
			if failure then
				error(failure, 0)
			end
			local low, high = meshBounds(mesh)
			local uri = `rbxassetid://{1000 + self.uploadCalls}&version=1`
			self.uploads[uri] = { name = options.Name, low = low, high = high }
			return content.fromUri(uri)
		end,
	}

	-- Marketplace ------------------------------------------------------------------------------
	-- `options.account` is what Roblox itself remembers, shared by all servers: who owns which pass,
	-- and payments that nobody confirmed yet.
	self.account = self.options.account or { passes = {}, unpaid = {} }
	self.passAnswers = {}
	self.prompts = {}
	self.prices = {}
	methods.MarketplaceService = {
		UserOwnsGamePassAsync = function(_, userId, passId)
			self.task.wait(0.05)
			if self.marketFailure then
				error("HTTP 500 (Internal Server Error)", 0)
			end
			assert(type(passId) == "number" and passId > 0, "there is no such pass")
			-- Like the real one, it remembers its first answer for as long as the server lives.
			local key = `{userId}/{passId}`
			if self.passAnswers[key] == nil then
				self.passAnswers[key] = (self.account.passes[userId] or {})[passId] == true
			end
			return self.passAnswers[key]
		end,
		GetProductInfoAsync = function(_, id, kind)
			self.task.wait(0.05)
			if self.marketFailure then
				error("HTTP 500 (Internal Server Error)", 0)
			end
			assert(tostring(kind) == "Enum.InfoType.GamePass" or tostring(kind) == "Enum.InfoType.Product", "wrong kind of item")
			return { Name = `Item {id}`, PriceInRobux = self.prices[id], IsForSale = true }
		end,
		PromptGamePassPurchase = function(_, player, passId)
			table.insert(self.prompts, { player = player, pass = passId })
		end,
		PromptProductPurchase = function(_, player, productId)
			table.insert(self.prompts, { player = player, product = productId })
		end,
	}

	self.analytics = {}
	local function record(kind)
		return function(_, player, ...)
			if self.analyticsFailure then
				error("HTTP 429 (Too Many Requests)", 0)
			end
			table.insert(self.analytics, { kind = kind, player = player, args = { ... } })
		end
	end
	methods.AnalyticsService = {
		LogOnboardingFunnelStepEvent = record("onboarding"),
		LogFunnelStepEvent = record("funnel"),
		LogEconomyEvent = record("economy"),
		LogCustomEvent = record("custom"),
		LogProgressionEvent = record("progression"),
	}

	methods.TweenService = {
		Create = function(_, target, info, goal)
			for property in goal do
				if not engine.propertyInfo(data[target].className, property) then
					error(`TweenService:Create no property named '{property}' for object '{target.Name}'`, 2)
				end
			end
			local tween = engine.create("Tween")
			data[tween].props.TweenInfo = info
			data[tween].target, data[tween].goal = target, goal
			return tween
		end,
		GetValue = function(_, alpha)
			return alpha
		end,
	}
	methods.Tween = {
		Play = function(tween)
			local state = data[tween]
			state.run = (state.run or 0) + 1
			local thisRun = state.run
			local context = scheduler.current
			local duration = state.props.TweenInfo and state.props.TweenInfo.Time or 1
			scheduler:push(scheduler.now + duration, function()
				if state.run ~= thisRun then
					return
				end
				if not data[state.target].destroyed then
					local before = scheduler.current
					scheduler.current = context
					for property, value in state.goal do
						state.target[property] = value
					end
					scheduler.current = before
				end
				engine.eventOf(tween, "Completed"):fire(self.environment.Enum.PlaybackState.Completed)
			end)
		end,
		Cancel = function(tween)
			data[tween].run = (data[tween].run or 0) + 1
		end,
	}
	-- What each player heard and felt, in order.
	self.heard, self.felt = {}, {}
	methods.Sound = {
		Play = function(sound)
			data[sound].plays = (data[sound].plays or 0) + 1
			local context = scheduler.current
			local parent = data[sound].parent
			table.insert(self.heard, {
				Player = context and context.player, Name = data[sound].name, At = scheduler.now, Pitch = sound.PlaybackSpeed,
				Place = if parent and data[parent].className == "Attachment" then parent.Position else nil, Sound = sound,
			})
		end,
		Stop = function(sound)
			data[sound].stops = (data[sound].stops or 0) + 1
		end,
	}
	methods.ContentProvider = {
		PreloadAsync = function(_, list)
			if self.preloadFails then
				error("could not load", 0)
			end
			self.preloaded = list
		end,
	}
	methods.HapticEffect = {
		Play = function(effect)
			if self.noHaptics then
				error("Haptics are not available", 0)
			end
			if not data[effect].parent then
				error("a HapticEffect does nothing outside of the world", 0)
			end
			local context = scheduler.current
			table.insert(self.felt, { Player = context and context.player, Type = effect.Type.Name, At = scheduler.now })
		end,
		Stop = function() end,
	}
	methods.ParticleEmitter = {
		Emit = function(emitter, amount)
			data[emitter].emitted = (data[emitter].emitted or 0) + amount
		end,
	}
	methods.HttpService = {
		GenerateGUID = function(_, braces)
			guidCount += 1
			local id = string.format("%s-%08d", self.options.jobId or "job-1", guidCount)
			return if braces == false then id else `\{{id}\}`
		end,
	}
	methods.Humanoid = {
		GetState = function()
			return self.environment.Enum.HumanoidStateType.Running
		end,
	}
	local workspace = self:service("Workspace")
	methods.Workspace = {
		GetServerTimeNow = function()
			return self.epoch + scheduler.now
		end,
	}
	data[workspace].props.CurrentCamera = engine.create("Camera")
end

function World.buildEnvironment(self: any)
	local engine, scheduler = self.instances, self.scheduler
	local function join(...: any): string
		local parts = {}
		for index = 1, select("#", ...) do
			table.insert(parts, tostring((select(index, ...))))
		end
		return table.concat(parts, " ")
	end
	local fakeOs = setmetatable({
		clock = function()
			return scheduler.now
		end,
		time = function(when: any?)
			return if when then os.time(when) else math.floor(self.epoch + scheduler.now)
		end,
	}, { __index = os })

	self.environment = {
		game = self.game,
		workspace = self:service("Workspace"),
		task = self.task,
		typeof = self.typeof,
		os = fakeOs,
		time = function()
			return scheduler.now
		end,
		tick = function()
			return self.epoch + scheduler.now
		end,
		print = function(...)
			table.insert(self.logs, join(...))
		end,
		warn = function(...)
			table.insert(self.warnings, join(...))
		end,
		require = function(module)
			return self:requireModule(module)
		end,
		Instance = { new = engine.publicNew },
		Content = self.content,
		Random = Random,
		-- Lune's own Color3 cannot do this one.
		Color3 = setmetatable({
			fromHSV = function(hue: number, saturation: number, value: number)
				assert(hue >= 0 and hue <= 1 and saturation >= 0 and saturation <= 1 and value >= 0 and value <= 1, "HSV goes from 0 to 1")
				local function part(n: number): number
					local k = (n + hue * 6) % 6
					return value - value * saturation * math.max(0, math.min(k, 4 - k, 1))
				end
				return roblox.Color3.new(part(5), part(3), part(1))
			end,
		}, { __index = roblox.Color3 }),
		TweenInfo = {
			new = function(seconds: number?, style: any?, direction: any?, repeats: number?, reverses: boolean?, delay: number?)
				assert(style == nil or tostring(style):find("^Enum%.EasingStyle%."), "TweenInfo.new wants an EasingStyle second")
				assert(direction == nil or tostring(direction):find("^Enum%.EasingDirection%."), "TweenInfo.new wants an EasingDirection third")
				return table.freeze({ Time = seconds or 1, RepeatCount = repeats or 0, Reverses = reverses or false, DelayTime = delay or 0 })
			end,
		},
	}
	for name, value in roblox :: any do
		if self.environment[name] == nil and type(value) ~= "function" then
			self.environment[name] = value
		end
	end
end

function World.run(self: any, source: string, name: string, scriptInstance: any): any
	local environment = table.clone(self.environment)
	environment.script = scriptInstance
	return luau.load(source, { debugName = name, environment = environment, injectGlobals = true })
end

-- Like Roblox, each module runs once per machine: the server and every client get their own copy.
function World.requireModule(self: any, module: any): any
	local engine, context = self.instances, self.scheduler.current
	if not engine.isInstance(module) or module.ClassName ~= "ModuleScript" then
		error("Attempted to call require with invalid argument(s).", 2)
	end
	local cached = context.modules[module]
	if cached then
		if cached.loading then
			error(`Requested module was required recursively: {module:GetFullName()}`, 0)
		end
		return cached.value
	end
	context.modules[module] = { loading = true }
	local ok, value = pcall(self:run(engine.data[module].source, module:GetFullName(), module))
	if not ok then
		context.modules[module] = nil
		error(`{module:GetFullName()} failed to load: {value}`, 0)
	end
	if value == nil then
		error(`Module code did not return exactly one value: {module:GetFullName()}`, 0)
	end
	context.modules[module] = { value = value }
	return value
end

-- Mirrors how Rojo turns a folder of files into instances.
function World.mount(self: any, path: string, parent: any, name: string): any
	local engine = self.instances
	local function script(file: string, className: string, scriptName: string)
		local instance = engine.create(className)
		engine.data[instance].name = scriptName
		engine.data[instance].source = fs.readFile(file)
		return instance
	end
	local function build(folder: string, folderName: string)
		local root
		if fs.isFile(`{folder}/init.luau`) then
			root = script(`{folder}/init.luau`, "ModuleScript", folderName)
		else
			root = engine.create("Folder")
			engine.data[root].name = folderName
		end
		local entries = fs.readDir(folder)
		table.sort(entries)
		for _, entry in entries do
			local full = `{folder}/{entry}`
			local child
			if fs.isDir(full) then
				child = build(full, entry)
			elseif entry == "init.luau" then
				continue
			elseif entry:match("%.server%.luau$") then
				child = script(full, "Script", (entry:gsub("%.server%.luau$", "")))
			elseif entry:match("%.client%.luau$") then
				child = script(full, "LocalScript", (entry:gsub("%.client%.luau$", "")))
			elseif entry:match("%.luau$") then
				child = script(full, "ModuleScript", (entry:gsub("%.luau$", "")))
			elseif entry:match("%.txt$") then
				child = engine.create("StringValue")
				engine.data[child].name = entry:gsub("%.txt$", "")
				engine.data[child].props.Value = readText(full)
			end
			if child then
				child.Parent = root
			end
		end
		return root
	end
	local root = engine.asHarness(function()
		local built = build(path, name)
		built.Parent = parent
		return built
	end)
	return root
end

function World.runScripts(self: any, root: any, className: string, context: any)
	local before = self.scheduler.current
	self.scheduler.current = context
	for _, descendant in root:GetDescendants() do
		if descendant.ClassName == className then
			local source = self.instances.data[descendant].source
			local fn = self:run(source, descendant:GetFullName(), descendant)
			self.scheduler:resume(coroutine.create(fn), context)
		end
	end
	self.scheduler.current = before
end

-- Loads the whole game the same way default.project.json does, and starts the server.
-- `skipScripts` loads the code without starting the game, to test one part by itself.
function World.boot(self: any, skipScripts: boolean?)
	self.shared = self:mount("src/shared", self:service("ReplicatedStorage"), "Shared")
	self.server = self:mount("src/server", self:service("ServerScriptService"), "Server")
	self.client = self:mount("src/client", self:service("StarterPlayer"), "Client")
	if self.options.shop then
		-- The numbers that the game's owner pastes in: 101, 102 and so on, in order.
		local config = self.instances.data[self.shared.Config.ShopConfig]
		local id = 100
		config.source = config.source:gsub("RobloxId = 0", function()
			id += 1
			return `RobloxId = {id}`
		end)
	end
	if self.options.sounds then
		-- Same for the uploaded sounds: 501, 502 and so on.
		local config = self.instances.data[self.shared.Config.SoundConfig]
		local id = 500
		config.source = config.source:gsub("SoundId = 0", function()
			id += 1
			return `SoundId = {id}`
		end)
	end
	if not skipScripts then
		self:runScripts(self.server, "Script", self.serverContext)
	end
	self:step(0.5)
	return self
end

-- Test controls --------------------------------------------------------------------------------
function World.step(self: any, seconds: number, frame: number?)
	self.scheduler:advance(seconds, frame)
end

function World.asServer(self: any, fn: () -> ...any): ...any
	return self:asContext(self.serverContext, fn)
end

function World.asContext(self: any, context: any, fn: () -> ...any): ...any
	local before = self.scheduler.current
	self.scheduler.current = context
	local result = table.pack(pcall(fn))
	self.scheduler.current = before
	if not result[1] then
		error(result[2], 0)
	end
	return table.unpack(result, 2, result.n)
end

local R15 = { "Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "RightUpperArm", "LeftUpperLeg", "RightUpperLeg" }
local R6 = { "Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }

function World.spawnCharacter(self: any, player: any)
	local engine = self.instances
	local data = engine.data
	engine.asHarness(function()
		local options = self.clients[player].options
		local old = data[player].props.Character
		if old then
			local removing = data[player].events.CharacterRemoving
			if removing then
				removing:fire(old)
			end
			old:Destroy()
		end
		local scale = options.scale or 1
		local character = engine.create("Model")
		character.Name = player.Name
		local root = engine.create("Part")
		root.Name = "HumanoidRootPart"
		root.Size = Vector3.new(2, 2, 1) * scale
		local home = data[player].props.RespawnLocation
		root.CFrame = if home and not options.ignoreRespawnLocation
			then home.CFrame * CFrame.new(0, 3, 0)
			else CFrame.new(self.spawnPoint or Vector3.new(0, 3, 0))
		root.Parent = character
		for _, name in if options.rig == "R6" then R6 else R15 do
			local limb = engine.create(if options.rig == "R6" then "Part" else "MeshPart")
			limb.Name = name
			-- Real proportions: the feet are 3 studs below the middle of the root part.
			local height = if name == "Head" then 1.5 elseif name:find("Leg") then -2 else 0
			limb.Size = (if name == "Head" then Vector3.new(1.2, 1.2, 1.2) else Vector3.new(1, 2, 1)) * scale
			limb.CFrame = root.CFrame * CFrame.new(0, height * scale, 0)
			limb.Parent = character
		end
		local humanoid = engine.create("Humanoid")
		humanoid.WalkSpeed = 16
		data[humanoid].props.Health = 100
		-- Old-style R6 bodies really do report 0 here, even though they have legs.
		humanoid.HipHeight = if options.rig == "R6" then 0 else 2 * scale
		humanoid.Parent = character
		local hat = engine.create("Accessory")
		hat.Name = "TheirFavoriteHat"
		hat.Parent = character
		character.PrimaryPart = root
		character.Parent = self:service("Workspace")
		data[player].props.Character = character
		-- From here on the game may look, but not touch.
		data[character].isAvatar = true
	end)
	local added = data[player].events.CharacterAdded
	if added then
		added:fire(data[player].props.Character)
	end
end

-- The avatar dies, and Roblox brings it back a few seconds later.
function World.kill(self: any, player: any)
	local character = player.Character
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	self.instances.asHarness(function()
		humanoid.Health = 0
	end)
	local died = self.instances.data[humanoid].events.Died
	if died then
		died:fire()
	end
	self.scheduler:push(self.scheduler.now + 5, function()
		if self.clients[player] then
			self:spawnCharacter(player)
		end
	end)
end

-- options: name, userId, rig ("R6" or "R15"), scale, runClient, screen (see gui.luau), passes, ignoreRespawnLocation
function World.join(self: any, options: any?): any
	options = options or {}
	local engine = self.instances
	local data = engine.data
	self.nextUser = (self.nextUser or 0) + 1
	local player = engine.create("Player")
	data[player].name = options.name or `Player{self.nextUser}`
	data[player].props.UserId = options.userId or self.nextUser
	data[player].props.DisplayName = data[player].name
	local gui = engine.create("PlayerGui")
	engine.asHarness(function()
		gui.Parent = player
	end)
	local context = { name = data[player].name, player = player, isServer = false, modules = {} }
	self.clients[player] = { context = context, options = options, received = {}, screen = Gui.Screens[options.screen or "Desktop"] }
	if options.passes then
		self.account.passes[data[player].props.UserId] = options.passes
	end
	engine.asHarness(function()
		player.Parent = self:service("Players")
	end)
	local added = data[self:service("Players")].events.PlayerAdded
	if added then
		added:fire(player)
	end
	if not self.clients[player] then
		return player -- kicked while joining
	end
	self:spawnCharacter(player)
	for _, receipt in table.clone(self.account.unpaid) do
		if receipt.PlayerId == player.UserId then
			self:deliver(receipt)
		end
	end
	if options.runClient then
		self:runScripts(self.client, "LocalScript", context)
		self:setScreen(player, options.screen or "Desktop")
	end
	return player
end

function World.leave(self: any, player: any)
	local engine = self.instances
	local data = engine.data
	if not data[player].parent then
		return
	end
	local removing = data[self:service("Players")].events.PlayerRemoving
	if removing then
		removing:fire(player)
	end
	engine.asHarness(function()
		if data[player].props.Character then
			data[player].props.Character:Destroy()
			data[player].props.Character = nil
		end
		player:Destroy()
		-- What their device drew goes with it.
		for _, name in { "Workspace", "SoundService" } do
			for _, child in self:service(name):GetChildren() do
				if data[child].madeBy == self.clients[player].context then
					child:Destroy()
				end
			end
		end
	end)
	self.clients[player].context.gone = true
	self.clients[player] = nil
end

-- Buying, the way Roblox does it. The player pressed "Buy" in Roblox's own window.
function World.buyPass(self: any, player: any, passId: number)
	local passes = self.account.passes
	passes[player.UserId] = passes[player.UserId] or {}
	passes[player.UserId][passId] = true
	self.instances.eventOf(self:service("MarketplaceService"), "PromptGamePassPurchaseFinished"):fire(player, passId, true)
end

-- The money is gone now. Roblox keeps asking until the game says "granted".
function World.buyProduct(self: any, player: any, productId: number): any
	self.account.count = (self.account.count or 0) + 1
	local receipt = { PlayerId = player.UserId, ProductId = productId, PurchaseId = `receipt-{self.account.count}`, CurrencySpent = 35, PlaceIdWherePurchased = 1 }
	table.insert(self.account.unpaid, receipt)
	self:deliver(receipt)
	return receipt
end

function World.deliver(self: any, receipt: any)
	local before = self.scheduler.current
	self.scheduler.current = self.serverContext
	self.task.spawn(function()
		local answer = self.instances.data[self:service("MarketplaceService")].processReceipt(table.freeze(table.clone(receipt)))
		assert(tostring(answer):find("^Enum%.ProductPurchaseDecision%."), "ProcessReceipt must return a decision")
		receipt.Answer = answer.Name
		local index = table.find(self.account.unpaid, receipt)
		if index and answer.Name == "PurchaseGranted" then
			table.remove(self.account.unpaid, index)
		end
	end)
	self.scheduler.current = before
end

-- Runs shutdown handlers like a closing server (each gets up to 30 seconds).
-- Roblox does not promise whether players leave before or after BindToClose starts, so tests can
-- choose: "first" (default), "last" or "never".
function World.close(self: any, playersLeave: string?)
	local function everyoneLeaves()
		for _, player in self:service("Players"):GetPlayers() do
			self:leave(player)
		end
	end
	if (playersLeave or "first") == "first" then
		everyoneLeaves()
	end
	local running = 0
	for _, fn in self.closing do
		running += 1
		self:asServer(function()
			self.task.spawn(function()
				fn()
				running -= 1
			end)
		end)
	end
	if playersLeave == "last" then
		everyoneLeaves()
	end
	local started = self.scheduler.now
	while running > 0 and self.scheduler.now - started < 30 do
		self:step(0.1)
	end
	return running == 0
end

function World.fire(self: any, player: any, remote: any, ...: any)
	local args = table.pack(...)
	self:asContext(self.clients[player].context, function()
		remote:FireServer(table.unpack(args, 1, args.n))
	end)
end

function World.position(self: any, player: any): any
	return player.Character:GetPivot().Position
end

function World.teleport(self: any, player: any, position: any)
	self.instances.asHarness(function()
		player.Character:PivotTo(CFrame.new(position))
	end)
end

-- Walks in a straight line at the humanoid's real WalkSpeed while the game keeps running.
function World.walkTo(self: any, player: any, target: any, limit: number?): boolean
	local dt, elapsed = 1 / 30, 0
	while elapsed < (limit or 60) do
		if not player.Character then
			return false
		end
		local here = self:position(player)
		local offset = target - here
		local stride = player.Character:FindFirstChildOfClass("Humanoid").WalkSpeed * dt
		if offset.Magnitude <= stride then
			self:teleport(player, target)
			self:step(dt)
			return true
		end
		self:teleport(player, here + offset.Unit * stride)
		self:step(dt)
		elapsed += dt
	end
	return false
end

function World.received(self: any, player: any, event: string): { any }
	local list = {}
	for _, message in self.clients[player].received do
		if message.event == event then
			table.insert(list, message.args)
		end
	end
	return list
end

-- Every test should end with this: background errors must never pass silently.
function World.assertClean(self: any)
	if #self.scheduler.errors > 0 then
		error(`{#self.scheduler.errors} background error(s):\n` .. table.concat(self.scheduler.errors, "\n", 1, math.min(3, #self.scheduler.errors)), 0)
	end
end

return World
