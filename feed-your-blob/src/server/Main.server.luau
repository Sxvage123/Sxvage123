--!strict
-- Starts the server. The order matters: the map and food exist before anyone gets a pen, and
-- saves load last, once everything that listens for them is ready.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

require(ReplicatedStorage.Shared.Remotes)
local Services = script.Parent.Services

require(Services.MapService).start()
require(Services.FoodService).start()
require(Services.Broadcast).start()
require(Services.CarryService).start()
require(Services.BlobService).start()
require(Services.AwayService).start()
require(Services.GiantService).start()
require(Services.PotService).start()
require(Services.ShopService).start()
require(Services.Analytics).start()
require(Services.TutorialService).start()
require(Services.RequestService).start()
require(Services.PenService).start()
require(script.Parent.Data).start()

print("Feed Your Blob: server ready")
