--!strict
-- ServerBootstrap: starts every server system once, in a fixed order.

local Players = game:GetService("Players")

local STARTED_ATTRIBUTE = "HuntersHorizonStarted"

local function fail(stage: string, message: unknown)
	warn(
		string.format(
			"[HuntersHorizon] The server could not start (%s): %s\nRun the final activation command again to check the installation.",
			stage,
			tostring(message)
		)
	)
end

local function start(): boolean
	local services = script.Parent.Services
	local CharacterService = require(services.CharacterService)
	local ResourceService = require(services.ResourceService)
	local MovementService = require(services.MovementService)

	-- Order matters: movement listens to characters and spends resources.
	ResourceService.Start()
	MovementService.Start()

	local function addPlayer(player: Player)
		ResourceService.AddPlayer(player)
		MovementService.AddPlayer(player)
		-- Last, because an existing character is registered immediately.
		CharacterService.AddPlayer(player)
	end

	local function removePlayer(player: Player)
		CharacterService.RemovePlayer(player)
		MovementService.RemovePlayer(player)
		ResourceService.RemovePlayer(player)
	end

	Players.PlayerAdded:Connect(addPlayer)
	Players.PlayerRemoving:Connect(removePlayer)
	for _, player in Players:GetPlayers() do
		addPlayer(player)
	end
	return true
end

if script:GetAttribute(STARTED_ATTRIBUTE) == true then
	fail("startup", "ServerBootstrap is running twice. Delete the extra copy.")
else
	script:SetAttribute(STARTED_ATTRIBUTE, true)
	local success, message = pcall(start)
	if success then
		print("[HuntersHorizon] Server ready.")
	else
		fail("startup", message)
	end
end
