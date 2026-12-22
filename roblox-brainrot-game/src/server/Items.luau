--!strict
-- Physical side of a brainrot: model, billboard, prompts, walking, pedestal placement.
-- Ownership changes happen in Conveyor, Stealing and Economy.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local Characters = require(Shared:WaitForChild("Characters"))
local CharacterBuilder = require(Shared:WaitForChild("CharacterBuilder")) :: any
local Format = require(Shared:WaitForChild("Format")) :: any
local State = require(script.Parent.State)

type Item = State.Item
type Session = State.Session

local WALK_SPEED = 16
local PROMPT_DISTANCE = 10
local DISTANCE_TOLERANCE = 6 -- latency allowance for server-side range checks

local Items = {}

-- Filled in by the modules that own each action.
Items.onBuy = nil :: ((Player, Item) -> ())?
Items.onSteal = nil :: ((Player, Item) -> ())?
Items.onSell = nil :: ((Player, Item) -> ())?

local walking: { [Item]: boolean } = {}

local folder = workspace:FindFirstChild("Brainrots")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "Brainrots"
	folder.Parent = workspace
end

function Items.new(id: string, mutation: string): Item
	return {
		id = id,
		mutation = mutation,
		state = "Belt",
		owner = nil,
		slot = nil,
		thief = nil,
		holds = {},
		gone = false,
		model = nil,
		root = nil,
		partCount = 0,
		conns = {},
		holdStarts = {},
		dist = 0,
		path = {},
	}
end

-- Appearance -------------------------------------------------------------------------------------

local function label(parent: Instance, order: number, height: number, text: string, color: Color3)
	local text1 = Instance.new("TextLabel")
	text1.BackgroundTransparency = 1
	text1.Size = UDim2.fromScale(1, height)
	text1.LayoutOrder = order
	text1.Font = Enum.Font.FredokaOne
	text1.TextScaled = true
	text1.TextColor3 = color
	text1.TextStrokeTransparency = 0
	text1.Text = text
	text1.Parent = parent
end

local function refreshBillboard(item: Item)
	local model, root = item.model, item.root
	if not model or not root then
		return
	end
	local old = root:FindFirstChild("Info")
	if old then
		old:Destroy()
	end

	local def = Characters.ById[item.id]
	local rarity = Config.Rarities[def.rarity]

	local gui = Instance.new("BillboardGui")
	gui.Name = "Info"
	gui.Size = UDim2.fromScale(8, 3.6)
	gui.StudsOffsetWorldSpace = Vector3.new(0, root.Size.Y / 2 + 2.2, 0)
	gui.MaxDistance = 80
	gui.LightInfluence = 0
	gui.Adornee = root

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = gui

	if item.mutation ~= "Normal" then
		label(gui, 1, 0.18, string.upper(item.mutation), Config.Mutations[item.mutation].color)
	end
	label(gui, 2, 0.26, def.name, Color3.new(1, 1, 1))
	label(gui, 3, 0.18, def.rarity, rarity.color)
	label(gui, 4, 0.18, "$" .. Format.short(State.baseIncome(item)) .. "/s", Color3.fromRGB(110, 255, 120))
	if item.state == "Belt" then
		label(gui, 5, 0.2, "$" .. Format.short(def.price), Color3.fromRGB(255, 225, 80))
	end
	gui.Parent = root
end

local function clearPrompts(item: Item)
	State.disconnectAll(item.conns)
	table.clear(item.holdStarts)
	if item.root then
		for _, child in item.root:GetChildren() do
			if child:IsA("ProximityPrompt") then
				child:Destroy()
			end
		end
	end
end

local function addPrompt(
	item: Item,
	name: string,
	action: string,
	key: Enum.KeyCode,
	pad: Enum.KeyCode,
	hold: number,
	handler: (Player) -> ()
): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.ObjectText = Characters.ById[item.id].name
	prompt.ActionText = action
	prompt.KeyboardKeyCode = key
	prompt.GamepadKeyCode = pad
	prompt.HoldDuration = hold
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	table.insert(item.conns, prompt.Triggered:Connect(handler))
	prompt.Parent = item.root
	return prompt
end

-- Contract attributes, billboard and the prompts that suit the current state.
function Items.refresh(item: Item)
	local model = item.model
	if not model or not item.root then
		return
	end
	local owner = item.owner
	model:SetAttribute("CharacterId", item.id)
	model:SetAttribute("Mutation", item.mutation)
	model:SetAttribute("State", item.state)
	model:SetAttribute("OwnerUserId", if owner then owner.player.UserId else 0)
	model:SetAttribute("SlotIndex", item.slot or 0)

	clearPrompts(item)
	refreshBillboard(item)

	if item.state == "Belt" then
		local price = Characters.ById[item.id].price
		addPrompt(
			item, "BuyPrompt", "Buy $" .. Format.short(price),
			Enum.KeyCode.E, Enum.KeyCode.ButtonX, 0.25,
			function(player)
				if Items.onBuy then
					Items.onBuy(player, item)
				end
			end
		)
	elseif item.state == "Placed" and owner then
		-- One prompt cannot read differently per player, so both exist and the client hides the one
		-- that does not apply. The handlers enforce ownership whatever the client shows.
		local steal = addPrompt(
			item, "StealPrompt", "Steal",
			Enum.KeyCode.E, Enum.KeyCode.ButtonX, Config.StealHoldTime,
			function(player)
				if Items.onSteal then
					Items.onSteal(player, item)
				end
			end
		)
		steal.Enabled = not State.isLocked(owner)
		table.insert(item.conns, steal.PromptButtonHoldBegan:Connect(function(player)
			item.holdStarts[player] = os.clock()
		end))
		local sell = addPrompt(
			item, "SellPrompt", "Sell $" .. Format.short(State.sellPrice(item)),
			Enum.KeyCode.F, Enum.KeyCode.ButtonY, 1,
			function(player)
				if Items.onSell then
					Items.onSell(player, item)
				end
			end
		)
		sell.UIOffset = Vector2.new(0, -80)
	end
end

function Items.setStealEnabled(session: Session, enabled: boolean)
	for _, item in session.items do
		local prompt = item.root and item.root:FindFirstChild("StealPrompt")
		if prompt and prompt:IsA("ProximityPrompt") then
			prompt.Enabled = enabled
		end
	end
end

function Items.inReach(item: Item, playerRoot: BasePart): boolean
	local root = item.root
	return root ~= nil and (root.Position - playerRoot.Position).Magnitude <= PROMPT_DISTANCE + DISTANCE_TOLERANCE
end

-- Model lifecycle --------------------------------------------------------------------------------

local function countParts(model: Model): number
	local count = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			count += 1
		end
	end
	return count
end

-- Stand-in so that a broken character build never costs a player the item.
local function placeholder(id: string): Model
	local model = Instance.new("Model")
	model.Name = id
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(3, 5, 3)
	root.Anchored = true
	root.CanCollide = false
	root.Color = Color3.fromRGB(255, 0, 255)
	root.Parent = model
	model.PrimaryPart = root
	return model
end

function Items.unmount(item: Item)
	walking[item] = nil
	clearPrompts(item)
	if item.model then
		item.model:Destroy()
	end
	item.model = nil
	item.root = nil
end

-- Permanently removes an item. The caller clears it from any inventory.
function Items.destroy(item: Item)
	item.gone = true
	Items.unmount(item)
end

-- Moves the model so its feet stand at cf.
function Items.setFeet(item: Item, cf: CFrame)
	local model, root = item.model, item.root
	if model and root then
		local target = cf * CFrame.new(0, root.Size.Y / 2, 0)
		if model.Parent then
			root.CFrame = target -- the welds bring the rest along, so only one part replicates
		else
			model:PivotTo(target) -- welds are inert until the model is in the world
		end
	end
end

function Items.mount(item: Item, feet: CFrame)
	Items.unmount(item)
	local ok, built = pcall(CharacterBuilder.build, item.id, item.mutation)
	if not ok or typeof(built) ~= "Instance" or not built:IsA("Model") or not built.PrimaryPart then
		warn(`[Items] could not build {item.id}: {tostring(built)}`)
		built = placeholder(item.id)
	end
	local model = built :: Model
	if item.gone or item.model then
		model:Destroy()
		return
	end
	local root = model.PrimaryPart :: BasePart
	root.Anchored = true
	item.model = model
	item.root = root
	item.partCount = countParts(model)
	Items.setFeet(item, feet)
	Items.refresh(item)
	model.Parent = folder
end

-- A thief can carry a model into the void, where the engine deletes parts.
local function isIntact(item: Item): boolean
	local model, root = item.model, item.root
	return model ~= nil
		and root ~= nil
		and model.Parent ~= nil
		and root.Parent ~= nil
		and countParts(model) >= item.partCount
end

-- Stands an owned item on its pedestal (also ends a walk or a carry).
function Items.place(item: Item)
	local owner, slot = item.owner, item.slot
	if not owner or not slot or item.gone then
		return
	end
	walking[item] = nil
	table.clear(item.path)
	item.state = "Placed"
	local feet = owner.plot.slots[slot]
	local root = item.root
	if not isIntact(item) or not root then
		Items.mount(item, feet)
		return
	end
	local weld = root:FindFirstChild("CarryWeld")
	if weld then
		weld:Destroy()
	end
	root.Anchored = true
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	Items.setFeet(item, feet)
	Items.refresh(item)
end

-- Welds the item above the thief's head.
function Items.carry(item: Item, thiefRoot: BasePart)
	local root = item.root
	if not root then
		return
	end
	local offset = CFrame.new(0, 2.8 + root.Size.Y / 2, 0)
	root.CFrame = thiefRoot.CFrame * offset
	root.CanCollide = false
	root.Massless = true
	root.RootPriority = -10 -- the character must stay the assembly root
	local weld = Instance.new("Weld")
	weld.Name = "CarryWeld"
	weld.Part0 = thiefRoot
	weld.Part1 = root
	weld.C0 = offset
	weld.Parent = root
	root.Anchored = false
	Items.refresh(item)
end

-- Walking ----------------------------------------------------------------------------------------

function Items.startWalk(item: Item)
	local owner, slot, root = item.owner, item.slot, item.root
	if not owner or not slot then
		return
	end
	item.state = "Walking"
	if not root then
		Items.place(item)
		return
	end
	-- Through the entrance, up the centre aisle, sideways in the gap before the slot's row, then up.
	local plot = owner.plot
	local shield = plot.shield
	local out = State.outward(plot)
	local top = shield.Position
	local ground = Vector3.new(top.X, top.Y - shield.Size.Y / 2, top.Z)
	local target = plot.slots[slot]
	local front = target.Position + target.LookVector * 5
	local beside = Vector3.new(front.X, ground.Y, front.Z)
	local aisle = ground - out * (ground - beside):Dot(out)
	item.path = { ground + out * 6, aisle, beside, target.Position }
	walking[item] = true
	Items.refresh(item)
end

function Items.step(dt: number)
	for item in walking do
		local root = item.root
		if item.gone or item.state ~= "Walking" or not root then
			walking[item] = nil
			continue
		end
		local feet = root.Position - Vector3.new(0, root.Size.Y / 2, 0)
		local budget = WALK_SPEED * dt
		local facing = root.CFrame.LookVector
		while budget > 0 and #item.path > 0 do
			local delta = item.path[1] - feet
			local distance = delta.Magnitude
			local flat = Vector3.new(delta.X, 0, delta.Z)
			if flat.Magnitude > 0.05 then
				facing = flat.Unit
			end
			if distance <= budget then
				feet = item.path[1]
				budget -= distance
				table.remove(item.path, 1)
			else
				feet += delta.Unit * budget
				budget = 0
			end
		end
		if #item.path == 0 then
			Items.place(item)
		else
			Items.setFeet(item, CFrame.lookAt(feet, feet + facing))
		end
	end
end

return Items
