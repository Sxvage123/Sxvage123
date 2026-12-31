--!strict
-- HUDController: feeds the interface with the current health, stamina,
-- movement and target information once per rendered frame.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage.HuntersHorizon.Shared
local Cleanup = require(Shared.Utilities.Cleanup)
local HUDConfig = require(Shared.Config.HUDConfig)
local MathUtils = require(Shared.Utilities.MathUtils)
local MovementConfig = require(Shared.Config.MovementConfig)
local ResourceConfig = require(Shared.Config.ResourceConfig)
local SharedTypes = require(Shared.Types.SharedTypes)

local interface = script.Parent.Parent.Interface
local HUDBuilder = require(interface.HUDBuilder)
local MobileControls = require(interface.MobileControls)

local InputController = require(script.Parent.InputController)
local LockOnController = require(script.Parent.LockOnController)
local MovementController = require(script.Parent.MovementController)
local ResourceController = require(script.Parent.ResourceController)

type CharacterContext = SharedTypes.CharacterContext

local SCREEN_GUI_NAME = "HuntersHUD"
local RENDER_STEP_NAME = "HuntersHorizonHUD"
local SCREEN_GUI_TIMEOUT = 10

local HUDController = {}

local bag = Cleanup.CreateBag()
local isStarted = false
local hud: HUDBuilder.HUD? = nil
local mobileControls: MobileControls.MobileControls? = nil
local context: CharacterContext? = nil
local needsSnap = true

local colors = HUDConfig.Colors

local function getScreenGui(): ScreenGui?
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui", SCREEN_GUI_TIMEOUT)
	if playerGui == nil then
		return nil
	end
	local screenGui = playerGui:WaitForChild(SCREEN_GUI_NAME, SCREEN_GUI_TIMEOUT)
	if screenGui == nil or not screenGui:IsA("ScreenGui") then
		return nil
	end
	return screenGui
end

-- Switches between the computer and touch arrangement and fits the size.
local function updateLayout(current: HUDBuilder.HUD)
	local layout = HUDConfig.Layout
	local size = current.Root.AbsoluteSize
	if size.X < 1 or size.Y < 1 then
		return
	end
	local isTouch = InputController.GetDevice() == "Touch"
	local scale = 1
	if isTouch then
		local fitting = size.X * layout.TouchPanelWidthFraction / layout.PanelWidth
		scale = math.clamp(fitting, layout.TouchMinimumScale, layout.TouchMaximumScale)
	else
		local reference = layout.ReferenceResolution
		local fitting = math.min(size.X / reference.X, size.Y / reference.Y)
		scale = math.clamp(fitting, layout.MinimumScale, layout.MaximumScale)
	end
	current.SetScale(scale)
	current.SetTouchLayout(isTouch)
end

local function updateInputLabels(current: HUDBuilder.HUD)
	current.DashHint.SetKey(InputController.GetLabel("Dash"))
	current.TreeHopHint.SetKey(InputController.GetLabel("TreeHop"))
	current.TreeHopMarker.SetInputLabel(InputController.GetLabel("TreeHop"))
	updateLayout(current)
end

local function updateHealth(current: HUDBuilder.HUD, deltaTime: number)
	local health = 0
	local maxHealth: number = ResourceConfig.Health.DefaultMaxHealth
	if context ~= nil then
		health = context.Humanoid.Health
		maxHealth = context.Humanoid.MaxHealth
	end
	local fraction = health / math.max(maxHealth, 1)
	current.HealthBar.SetValue(health, maxHealth)
	current.HealthBar.SetPulsing(health > 0 and fraction <= ResourceConfig.Health.CriticalFraction)
	if needsSnap then
		current.HealthBar.Snap()
	end
	current.HealthBar.Update(deltaTime)
end

local function updateStamina(current: HUDBuilder.HUD, deltaTime: number)
	local stamina = ResourceController.GetStamina()
	local maxStamina = ResourceController.GetMaxStamina()
	local bar = current.StaminaBar
	bar.SetValue(stamina, maxStamina)
	if ResourceController.IsExhausted() then
		bar.SetColors(colors.Critical, colors.HealthHighlight)
	elseif 100 * stamina / math.max(maxStamina, 1) < ResourceConfig.Stamina.LowStaminaThreshold then
		bar.SetColors(colors.Warning, colors.GoldAccent)
	else
		bar.SetColors(colors.StaminaPrimary, colors.StaminaHighlight)
	end
	if needsSnap then
		bar.Snap()
	end
	bar.Update(deltaTime)
end

-- Only the most important state is displayed.
local function updateIndicator(current: HUDBuilder.HUD)
	local state = MovementController.GetMovementState()
	if MovementController.IsStunned() then
		current.SetIndicator("STUNNED", colors.Critical)
	elseif ResourceController.IsExhausted() then
		current.SetIndicator("EXHAUSTED", colors.Critical)
	elseif state == "TreeHopping" then
		current.SetIndicator("TREE HOP", colors.GoldAccent)
	elseif state == "Dashing" then
		current.SetIndicator("DASH", colors.GoldAccent)
	elseif state == "WallRunning" then
		current.SetIndicator("WALL RUN", colors.GoldAccent)
	elseif state == "Sprinting" then
		current.SetIndicator("SPRINTING", colors.StaminaHighlight)
	else
		current.SetIndicator("", colors.SecondaryText)
	end
end

local function onRenderStep(deltaTime: number)
	local current = hud
	if current == nil then
		return
	end
	updateHealth(current, deltaTime)
	updateStamina(current, deltaTime)
	needsSnap = false
	updateIndicator(current)

	local airActions = MovementController.GetAirActions()
	current.JumpPips.SetCount(airActions.JumpsRemaining)
	current.DashPips.SetCount(airActions.DashesRemaining)

	local cooldown = MovementController.GetDashCooldown()
	local dashProgress = 1 - MathUtils.Clamp01(cooldown / math.max(MovementConfig.Dash.DashCooldown, 0.01))
	local canAffordDash = ResourceController.CanSpend(MovementConfig.Dash.StaminaCost)
	local isGrounded = MovementController.IsGrounded()
	local canDash = isGrounded or airActions.DashesRemaining > 0
	current.DashHint.SetStatus(canDash, canAffordDash, dashProgress)

	local node = MovementController.GetTreeHopCandidate()
	local canAffordHop = ResourceController.CanSpend(MovementConfig.TreeHop.StaminaCost)
	current.TreeHopHint.SetStatus(node ~= nil, canAffordHop, 1)
	current.TreeHopMarker.Update(node, deltaTime)

	local target = LockOnController.GetTarget()
	current.Reticle.Update(target, deltaTime)

	if mobileControls ~= nil then
		mobileControls.Update({
			IsVisible = InputController.GetDevice() == "Touch",
			IsSprinting = MovementController.IsSprinting(),
			HasTarget = target ~= nil,
			HasTreeHop = node ~= nil,
			CanDash = canDash and canAffordDash,
			DashProgress = dashProgress,
		})
	end
end

-- Replaces only the Roblox health bar. Every other Roblox menu stays.
local function hideDefaultHealth()
	local success, message = pcall(function(): boolean
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
		return true
	end)
	if not success then
		warn("[HuntersHorizon] The default health bar could not be hidden: " .. tostring(message))
	end
end

function HUDController.Start()
	if isStarted then
		return
	end
	isStarted = true
	local screenGui = getScreenGui()
	if screenGui == nil then
		warn("[HuntersHorizon] StarterGui > HuntersHUD is missing. The game works, but without the custom interface.")
		return
	end
	if not isStarted then
		return
	end
	-- The interface is built once and survives every respawn.
	screenGui.ResetOnSpawn = false

	local newHud = HUDBuilder.Build(screenGui)
	hud = newHud
	newHud.SetPlayerName(Players.LocalPlayer.DisplayName)
	bag.AddInstance(newHud.Root)

	local controls = MobileControls.Create(newHud.TouchLayer)
	mobileControls = controls
	bag.AddTask(controls.Destroy)

	updateInputLabels(newHud)
	bag.AddSignalConnection(InputController.DeviceChanged.Connect(function()
		updateInputLabels(newHud)
	end))
	bag.AddConnection(newHud.Root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		updateLayout(newHud)
	end))

	-- After the camera step, so that markers never lag behind the view.
	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 2, onRenderStep)
	bag.AddTask(function()
		RunService:UnbindFromRenderStep(RENDER_STEP_NAME)
	end)
	hideDefaultHealth()
end

function HUDController.BindCharacter(newContext: CharacterContext)
	context = newContext
	needsSnap = true
end

function HUDController.UnbindCharacter()
	context = nil
end

function HUDController.Destroy()
	bag.Clean()
	hud = nil
	mobileControls = nil
	context = nil
	isStarted = false
end

return table.freeze(HUDController)
