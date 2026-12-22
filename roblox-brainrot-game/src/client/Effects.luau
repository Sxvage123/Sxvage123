--!nonstrict
-- World and screen juice. Everything here is local and cosmetic.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Characters = require(Shared:WaitForChild("Characters"))
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))
local Settings = require(script.Parent.Settings)
local Sounds = require(script.Parent.Sounds)
local Theme = require(script.Parent.Theme)
local Viewport = require(script.Parent.Viewport)

local Effects = {}

local player = Players.LocalPlayer
local random = Random.new()
local MAX_DISTANCE = 140

---------------------------------------------------------------- camera shake
local shakePower = 0

function Effects.shake(power)
	if Settings.Shake then
		shakePower = math.min(math.max(shakePower, power), 1.5)
	end
end

-- Translation only: the default camera reads back its own rotation each frame, so rotating it would drift.
RunService:BindToRenderStep("RotRushShake", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if shakePower < 0.01 then
		shakePower = 0
		return
	end
	local camera = workspace.CurrentCamera
	if camera and Settings.Shake then
		local t = os.clock() * 28
		local offset = Vector3.new(math.noise(t, 0.5), math.noise(0.5, t), 0) * shakePower * 1.6
		camera.CFrame *= CFrame.new(offset)
	end
	shakePower *= math.exp(-6 * dt)
end)

---------------------------------------------------------------- world effects
local function distanceTo(position)
	local camera = workspace.CurrentCamera
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local from = if root then root.Position elseif camera then camera.CFrame.Position else position
	return (from - position).Magnitude
end

local function anchorAt(position, life)
	local part = Theme.new("Part", {
		Name = "RotRushFx",
		Anchored = true,
		CanCollide = false,
		CanTouch = false,
		CanQuery = false,
		Transparency = 1,
		Size = Vector3.new(0.2, 0.2, 0.2),
		CFrame = CFrame.new(position),
		Parent = workspace,
	})
	Debris:AddItem(part, life)
	return part
end

local function sparkle(position, color, count, speed)
	local part = anchorAt(position, 2.5)
	local emitter = Theme.new("ParticleEmitter", {
		Enabled = false,
		Color = ColorSequence.new(color, Color3.new(1, 1, 1)),
		Size = NumberSequence.new(0.9, 0),
		Lifetime = NumberRange.new(0.5, 1.1),
		Speed = NumberRange.new(speed * 0.5, speed),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, -18, 0),
		Drag = 2,
		LightEmission = 0.6,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-200, 200),
		Parent = part,
	})
	-- A brand-new emitter can swallow an Emit made on its first frame.
	task.delay(0.03, emitter.Emit, emitter, count)
end

local function worldText(position, text, color, life, big)
	local part = anchorAt(position, life + 0.2)
	local scale = Theme.new("UIScale", { Scale = 0.2 })
	local label = Theme.label({
		Text = text,
		Font = Theme.TitleFont,
		TextColor3 = color,
		Stroke = 3,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.8, 0.6),
		Rotation = random:NextNumber(-12, 12),
	})
	scale.Parent = label
	local billboard = Theme.new("BillboardGui", {
		Size = if big then UDim2.fromScale(9, 5) else UDim2.fromScale(6, 2.6),
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = MAX_DISTANCE,
		Parent = part,
	}, { label })
	Theme.tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	Theme.tween(billboard, life, { StudsOffsetWorldSpace = Vector3.new(0, 3.5, 0) })
	task.delay(life * 0.6, function()
		local stroke = label:FindFirstChildOfClass("UIStroke")
		Theme.tween(label, life * 0.4, { TextTransparency = 1 })
		if stroke then
			Theme.tween(stroke, life * 0.4, { Transparency = 1 })
		end
	end)
end

local function cashBurst(position, count)
	for _ = 1, count do
		local bill = Theme.new("Part", {
			Name = "RotRushFx",
			Size = Vector3.new(0.9, 0.1, 0.5),
			Color = if random:NextNumber() < 0.25 then Theme.Yellow else Theme.Green,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanTouch = false,
			CanQuery = false,
			CastShadow = false,
			CFrame = CFrame.new(position) * CFrame.Angles(
				random:NextNumber(0, 6),
				random:NextNumber(0, 6),
				random:NextNumber(0, 6)
			),
			Parent = workspace,
		})
		bill.AssemblyLinearVelocity =
			Vector3.new(random:NextNumber(-14, 14), random:NextNumber(28, 46), random:NextNumber(-14, 14))
		bill.AssemblyAngularVelocity =
			Vector3.new(random:NextNumber(-15, 15), random:NextNumber(-15, 15), random:NextNumber(-15, 15))
		Debris:AddItem(bill, 1.1)
	end
end

local function amountFrom(data)
	if type(data) == "number" then
		return data
	elseif type(data) == "table" then
		local amount = data.amount or data.cash
		return if type(amount) == "number" then amount else nil
	end
	return nil
end

local handlers = {
	buy = function(position, _, near)
		cashBurst(position, 5)
		sparkle(position, Theme.Yellow, 14, 14)
		Sounds.jingle({ 1, 1.35 }, 0.07, near)
	end,
	collect = function(position, data, near)
		local amount = amountFrom(data)
		cashBurst(position, 10)
		sparkle(position, Theme.Green, 16, 16)
		if amount and amount > 0 then
			worldText(position + Vector3.new(0, 3, 0), "+$" .. Format.short(amount), Theme.Green, 1.2)
		end
		Sounds.jingle({ 1.2, 1.5, 1.9 }, 0.06, near)
	end,
	steal = function(position, data, near, distance)
		sparkle(position, Theme.Pink, 26, 20)
		worldText(position + Vector3.new(0, 4, 0), if type(data) == "table" and data.delivered then "STOLEN!" else "YOINK!", Theme.Pink, 1.3, true)
		Sounds.play("steal", 1, near)
		if distance < 20 then
			Effects.shake(0.35)
		end
	end,
	slap = function(position, _, near, distance)
		sparkle(position, Theme.Yellow, 30, 30)
		local words = { "SLAP!", "BONK!", "SPLAT!", "WAP!" }
		worldText(position + Vector3.new(0, 2, 0), words[random:NextInteger(1, #words)], Theme.Yellow, 0.8, true)
		Sounds.play("slap", random:NextNumber(0.9, 1.15), near)
		if distance < 14 then
			Effects.shake(1)
		end
	end,
	rebirth = function(position, _, near, distance)
		for index, color in { Theme.Pink, Theme.Yellow, Theme.Blue } do
			task.delay((index - 1) * 0.2, sparkle, position, color, 40, 40)
		end
		worldText(position + Vector3.new(0, 5, 0), "REBIRTH!", Theme.Pink, 1.8, true)
		Sounds.jingle({ 0.8, 1, 1.2, 1.6, 2 }, 0.09, near)
		if distance < 30 then
			Effects.shake(0.8)
		end
	end,
	jackpot = function(position, _, near, distance)
		cashBurst(position, 14)
		sparkle(position, Theme.Yellow, 50, 38)
		worldText(position + Vector3.new(0, 5, 0), "JACKPOT!", Theme.Yellow, 1.8, true)
		Sounds.jingle({ 1, 1.25, 1.5, 2, 2.5 }, 0.08, near)
		if distance < 30 then
			Effects.shake(0.5)
		end
	end,
}

function Effects.fx(name, position, data)
	local handler = handlers[name]
	if not handler or typeof(position) ~= "Vector3" then
		return
	end
	local distance = distanceTo(position)
	if distance > MAX_DISTANCE then
		return
	end
	handler(position, data, math.clamp(1 - distance / 90, 0, 1), distance)
end

---------------------------------------------------------------- slap swing
local swinging = false

-- Overrides the shoulder pose after the Animator ran, for a quarter of a second.
function Effects.swing()
	Sounds.play("swing", random:NextNumber(0.95, 1.1))
	local character = player.Character
	if swinging or not character then
		return
	end
	local upperArm = character:FindFirstChild("RightUpperArm")
	local torso = character:FindFirstChild("Torso")
	local isR15 = upperArm ~= nil
	local shoulder = if upperArm
		then upperArm:FindFirstChild("RightShoulder")
		else torso and torso:FindFirstChild("Right Shoulder")
	if not shoulder or not shoulder:IsA("Motor6D") then
		return
	end
	swinging = true
	local started = os.clock()
	local connection
	connection = RunService.PreSimulation:Connect(function()
		local alpha = (os.clock() - started) / 0.28
		if alpha >= 1 or not shoulder.Parent then
			connection:Disconnect()
			swinging = false
			return
		end
		local raise = math.sin(alpha * math.pi) * math.rad(105)
		local sweep = (alpha - 0.5) * math.rad(110)
		shoulder.Transform = if isR15
			then CFrame.Angles(0, sweep, 0) * CFrame.Angles(raise, 0, 0)
			else CFrame.Angles(0, 0, raise)
	end)
end

---------------------------------------------------------------- rare find reveal
local revealGui = Theme.screen("RotRushReveal", 20, Enum.ScreenInsets.None)
local revealQueue = {}
local revealing = false

local function showReveal(id, mutation)
	local info = Characters.ById[id]
	local rarity = info and Config.Rarities[info.rarity]
	if not info or not rarity then
		return
	end

	-- Non-interactive backdrop: movement and camera keep working underneath it.
	local backdrop = Theme.new("Frame", {
		BackgroundColor3 = Theme.Ink,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = revealGui,
	})
	Theme.tween(backdrop, 0.25, { BackgroundTransparency = 0.45 })

	local size = revealGui.AbsoluteSize
	local fit = math.clamp(math.min(size.X / 460, size.Y / 480), 0.4, 1.3)
	local scale = Theme.new("UIScale", { Scale = 0.05 })
	local stage = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(420, 440),
		Parent = backdrop,
	}, { scale })

	local rays = Theme.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.fromOffset(10, 10),
		Parent = stage,
	})
	for index = 1, 8 do
		Theme.new("Frame", {
			BackgroundColor3 = if index % 2 == 0 then rarity.color else Theme.White,
			BackgroundTransparency = 0.55,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(34, 640),
			Rotation = index * 22.5,
			Parent = rays,
		})
	end

	Theme.label({
		Text = "NEW DISCOVERY!",
		Font = Theme.TitleFont,
		Stroke = 4,
		Size = UDim2.new(1, 0, 0, 54),
		ZIndex = 3,
		Parent = stage,
	})
	Viewport.create({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.fromOffset(280, 280),
		ZIndex = 2,
		Parent = stage,
	}, id, mutation, true)
	Theme.label({
		Text = info.name,
		Font = Theme.TitleFont,
		Stroke = 4,
		Position = UDim2.new(0, 0, 1, -98),
		Size = UDim2.new(1, 0, 0, 54),
		ZIndex = 3,
		Parent = stage,
	})
	Theme.label({
		Text = string.upper(if mutation ~= "Normal" then mutation .. " " .. info.rarity else info.rarity),
		Font = Theme.TitleFont,
		TextColor3 = rarity.color,
		Stroke = 4,
		Position = UDim2.new(0, 0, 1, -42),
		Size = UDim2.new(1, 0, 0, 40),
		ZIndex = 3,
		Parent = stage,
	})

	local done = false
	local tapper = Theme.new("TextButton", {
		Text = "",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(300, 300),
		ZIndex = 5,
		Parent = stage,
	})
	tapper.Activated:Connect(function()
		done = true
	end)

	Theme.tween(scale, 0.5, { Scale = fit }, Enum.EasingStyle.Back)
	Sounds.jingle({ 0.8, 1, 1.25, 1.6, 2, 2.4 }, 0.09)
	Effects.shake(0.3 + rarity.order * 0.12)
	local started = os.clock()
	while not done and os.clock() - started < 3.4 do
		rays.Rotation = (os.clock() - started) * 40
		RunService.RenderStepped:Wait()
	end
	Theme.tween(scale, 0.2, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	Theme.tween(backdrop, 0.2, { BackgroundTransparency = 1 })
	task.wait(0.22)
	backdrop:Destroy()
end

function Effects.reveal(id, mutation)
	table.insert(revealQueue, { id, mutation or "Normal" })
	if revealing then
		return
	end
	revealing = true
	task.spawn(function()
		while #revealQueue > 0 do
			local entry = table.remove(revealQueue, 1)
			local ok, err = pcall(showReveal, entry[1], entry[2])
			if not ok then
				warn("[RotRush] reveal failed: " .. tostring(err))
				revealGui:ClearAllChildren()
			end
		end
		revealing = false
	end)
end

return Effects
