--!strict
-- ClientBootstrap: starts every client system once, in a fixed order.

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local STARTED_ATTRIBUTE = "HuntersHorizonStarted"
local root = script.Parent

local function reportProblem(systemName: string, message: unknown)
	warn(string.format("[HuntersHorizon] %s failed: %s", systemName, tostring(message)))
end

-- A problem in one system must not stop the others.
local function runSafely(systemName: string, callback: () -> ())
	local success, message = pcall(function(): boolean
		callback()
		return true
	end)
	if not success then
		reportProblem(systemName, message)
	end
end

local function start(): boolean
	local controllers = root.Controllers
	local InputController = require(controllers.InputController)
	local ResourceController = require(controllers.ResourceController)
	local CharacterController = require(controllers.CharacterController)
	local MovementController = require(controllers.MovementController)
	local LockOnController = require(controllers.LockOnController)
	local CameraController = require(controllers.CameraController)
	local AnimationController = require(controllers.AnimationController)
	local EffectsController = require(controllers.EffectsController)
	local HUDController = require(controllers.HUDController)
	local SharedTypes = require(game:GetService("ReplicatedStorage").HuntersHorizon.Shared.Types.SharedTypes)

	runSafely("InputController", InputController.Init)
	runSafely("InputController", InputController.Start)
	runSafely("ResourceController", ResourceController.Start)
	runSafely("MovementController", MovementController.Start)
	runSafely("LockOnController", LockOnController.Start)
	runSafely("CameraController", CameraController.Start)
	runSafely("AnimationController", AnimationController.Start)
	runSafely("EffectsController", EffectsController.Start)
	-- The interface may have to wait for its ScreenGui.
	task.spawn(runSafely, "HUDController", HUDController.Start)

	CharacterController.CharacterBound.Connect(function(context: SharedTypes.CharacterContext)
		runSafely("MovementController", function()
			MovementController.BindCharacter(context)
		end)
		runSafely("LockOnController", function()
			LockOnController.BindCharacter(context)
		end)
		runSafely("CameraController", function()
			CameraController.BindCharacter(context)
		end)
		runSafely("EffectsController", function()
			EffectsController.BindCharacter(context)
		end)
		runSafely("HUDController", function()
			HUDController.BindCharacter(context)
		end)
		-- Loading optional animations may take a moment.
		task.spawn(runSafely, "AnimationController", function()
			AnimationController.BindCharacter(context)
		end)
	end)
	CharacterController.CharacterDied.Connect(function()
		runSafely("MovementController", MovementController.CharacterDied)
		runSafely("LockOnController", LockOnController.CharacterDied)
	end)
	CharacterController.CharacterUnbound.Connect(function()
		runSafely("LockOnController", LockOnController.UnbindCharacter)
		runSafely("CameraController", CameraController.UnbindCharacter)
		runSafely("AnimationController", AnimationController.UnbindCharacter)
		runSafely("EffectsController", EffectsController.UnbindCharacter)
		runSafely("HUDController", HUDController.UnbindCharacter)
		runSafely("MovementController", MovementController.UnbindCharacter)
		runSafely("ResourceController", ResourceController.UnbindCharacter)
	end)
	-- Last, because an existing character is delivered immediately.
	runSafely("CharacterController", CharacterController.Start)
	return true
end

if script:GetAttribute(STARTED_ATTRIBUTE) == true then
	reportProblem("ClientBootstrap", "It is running twice. Delete the extra copy.")
else
	script:SetAttribute(STARTED_ATTRIBUTE, true)
	local success, message = pcall(start)
	if success then
		print("[HuntersHorizon] Client ready.")
	else
		reportProblem("ClientBootstrap", message)
	end
end
