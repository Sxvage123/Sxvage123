--!strict
-- Turns every packed mesh into a permanent asset on YOUR Roblox account, so the game no longer
-- depends on building meshes while people play. Run it once in Studio's Command Bar:
--
--   require(game.ReplicatedStorage.Shared.Models.Installer).run()
--
-- It is safe to stop and run again: pieces already in ReplicatedStorage.Assets are skipped.
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MeshBuilder = require(script.Parent.MeshBuilder)
local Models = require(script.Parent)
local MeshData = script.Parent.Parent.MeshData
local Manifest = require(MeshData.Manifest) :: { [string]: any }

local Installer = {}

local MAX_TRIES = 6

-- Problems that will be the same for every piece, so there is no point in carrying on.
local STOP = { NotAllowed = true, PermissionDenied = true, UnsupportedContext = true }

-- Returns the finished asset, or nil and whether the whole install should stop.
local function upload(mesh: EditableMesh, name: string): (Content?, boolean)
	for _ = 1, MAX_TRIES do
		local ok, result = pcall(function()
			return AssetService:CreatePlatformContentAsync(mesh, Enum.AssetType.Mesh, {
				Name = name,
				Description = "Feed Your Blob model",
			})
		end)
		if ok then
			return result, false
		end
		-- Roblox raises a table with a Code here, or plain text for a call it will not even start.
		local problem = if typeof(result) == "table" then result else { Code = "NotAllowed", Message = tostring(result) }
		if problem.Code == "RateLimited" then
			local pause = problem.RetryAfter or 60
			print(`Roblox asked us to slow down. Waiting {math.ceil(pause)} seconds...`)
			task.wait(pause)
		elseif problem.Code == "UploadFailed" and problem.Retryable then
			task.wait(5)
		else
			warn(`Could not upload {name}: {problem.Code}: {problem.Message}`)
			return nil, STOP[problem.Code] == true
		end
	end
	warn(`Gave up on {name} after {MAX_TRIES} tries. Run the installer again later.`)
	return nil, false
end

function Installer.run(): (number, number)
	assert(not RunService:IsRunning(), "Stop the playtest first, then run this in the Command Bar.")
	local folder = ReplicatedStorage:FindFirstChild("Assets") or Instance.new("Folder")
	folder.Name = "Assets"
	folder.Parent = ReplicatedStorage

	local names = {}
	for name in Manifest do
		table.insert(names, name)
	end
	table.sort(names)

	local installed, failed, skipped = 0, 0, 0
	for index, name in names do
		for partName, info in Models.info(name) :: { [string]: any } do
			local assetName = Models.assetName(name, partName)
			if folder:FindFirstChild(assetName, true) then
				skipped += 1
				continue
			end
			local value = MeshData[name][partName] :: StringValue
			local built, mesh = pcall(MeshBuilder.editable, value.Value, info.Size)
			local content, stop = nil :: Content?, false
			if built then
				content, stop = upload(mesh :: EditableMesh, assetName);
				(mesh :: EditableMesh):Destroy()
			else
				warn(`Could not build {assetName}: {mesh}`)
			end
			if stop then
				warn("Stopped, because Roblox would refuse the rest too. Fix the problem above and run it again.")
				return installed, failed + 1
			end
			local made, part = false, nil :: any
			if content then
				made, part = pcall(MeshBuilder.fromContent, content)
			end
			if made then
				part.Name = assetName
				part.Size = info.Size
				part.Anchored = true
				part.Color = Color3.new(1, 1, 1)
				part.Material = Enum.Material.SmoothPlastic
				part.Parent = folder
				installed += 1
			else
				failed += 1
			end
		end
		print(`Models: {index} of {#names} ({name})`)
	end
	print(`Done: {installed} added, {skipped} already there, {failed} failed. Now save with Ctrl+S.`)
	return installed, failed
end

return Installer
