--!strict
-- Starts the server. Services are added here in order as each prompt builds them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

require(ReplicatedStorage.Shared.Remotes)
local PlayerData = require(script.Parent.Data)

PlayerData.start()
print("Feed Your Blob: server ready")
