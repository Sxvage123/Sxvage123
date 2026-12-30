--!strict
-- Starts the client. Controllers are added here in order as each prompt builds them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))
print("Feed Your Blob: client ready")
