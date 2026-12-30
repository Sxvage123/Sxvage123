--!strict
-- A ring of dust that spreads out where something heavy lands.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ClientConfig = require(ReplicatedStorage.Shared.Config.ClientConfig)
local Pool = require(script.Parent.Pool)
local Rig = require(ReplicatedStorage.Shared.Models.Rig)

local Dust = {}

local MODEL = "Dust"
local SECONDS = ClientConfig.Giant.DustSeconds

type Puff = { Rig: Rig.Rig, At: CFrame, Since: number, Size: number }
local puffs: { Puff } = {}

function Dust.puff(at: CFrame, size: number?)
	Pool.borrow(MODEL, function()
		return true
	end, function(rig)
		rig.Model.Parent = Pool.folder()
		table.insert(puffs, { Rig = rig, At = at, Since = os.clock(), Size = size or 1 })
	end)
end

function Dust.start()
	RunService.PreRender:Connect(function()
		for index = #puffs, 1, -1 do
			local puff = puffs[index]
			local age = (os.clock() - puff.Since) / SECONDS
			if age >= 1 then
				Pool.giveBack(MODEL, puff.Rig)
				table.remove(puffs, index)
			else
				-- Spreads out fast, then sinks away.
				local wide = 0.75 + 0.75 * (1 - (1 - age) ^ 3)
				local stretch = Vector3.new(wide, math.max(0.02, 1.1 * (1 - age ^ 2)), wide)
				puff.Rig:place(puff.At, puff.Size, stretch)
			end
		end
	end)
end

return Dust
