--!strict
-- A built model that code can move, stretch, tint and pose. Everything is positioned from the
-- manifest, so it does not matter where an importer happened to leave each piece.
export type PartInfo = { Size: Vector3, Offset: Vector3, Center: Vector3, Tint: boolean }

local Rig = {}
Rig.__index = Rig

type RigData = {
	Model: Model,
	Parts: { [string]: BasePart },
	Info: { [string]: PartInfo },
	Turns: { [string]: CFrame },
	Stretches: { [string]: Vector3 },
	CFrame: CFrame,
	Scale: number,
	Stretch: Vector3,
	Color: Color3?,
}
export type Rig = typeof(setmetatable({} :: RigData, Rig))

function Rig.new(name: string, parts: { [string]: BasePart }, info: { [string]: PartInfo }): Rig
	local model = Instance.new("Model")
	model.Name = name
	local self = setmetatable({
		Model = model,
		Parts = parts,
		Info = info,
		Turns = {},
		Stretches = {},
		CFrame = CFrame.identity,
		Scale = 1,
		Stretch = Vector3.one,
		Color = nil :: Color3?,
	}, Rig)
	for partName, part in parts do
		part.Name = partName
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Parent = model
	end
	self:place(CFrame.identity, 1)
	return self
end

-- `stretch` squashes the whole model, such as (1.1, 0.8, 1.1) for a landing blob.
function Rig.place(self: Rig, cframe: CFrame, scale: number?, stretch: Vector3?)
	local newScale = scale or self.Scale
	local newStretch = stretch or Vector3.one
	local resized = newScale ~= self.Scale or newStretch ~= self.Stretch
	self.CFrame, self.Scale, self.Stretch = cframe, newScale, newStretch
	for name, part in self.Parts do
		self:_pose(name, part, resized)
	end
end

function Rig._pose(self: Rig, name: string, part: BasePart, resized: boolean)
	local info = self.Info[name]
	local whole = self.Stretch * self.Scale
	local own = self.Stretches[name] or Vector3.one
	local pivot = self.CFrame * CFrame.new(info.Offset * whole)
	local turn = self.Turns[name]
	if turn then
		pivot *= turn
	end
	part.CFrame = pivot * CFrame.new(info.Center * whole * own)
	if resized then
		part.Size = info.Size * whole * own
	end
end

-- Turns one piece around its own pivot, such as an eyelid closing.
function Rig.turn(self: Rig, name: string, rotation: CFrame)
	local part = self.Parts[name]
	if part then
		self.Turns[name] = rotation
		self:_pose(name, part, false)
	end
end

-- Resizes one piece around its own pivot, such as a mouth opening wide.
function Rig.stretchPart(self: Rig, name: string, stretch: Vector3)
	local part = self.Parts[name]
	if part then
		self.Stretches[name] = stretch
		self:_pose(name, part, true)
	end
end

-- Puts it into the world, or takes it out with nil. Free when it is there already.
function Rig.show(self: Rig, parent: Instance?)
	if self.Model.Parent ~= parent then
		self.Model.Parent = parent
	end
end

-- Only pieces painted for tinting take the color; eyes and mouths keep theirs.
function Rig.tint(self: Rig, color: Color3)
	if self.Color == color then
		return
	end
	self.Color = color
	for name, part in self.Parts do
		if self.Info[name].Tint then
			part.Color = color
		end
	end
end

function Rig.destroy(self: Rig)
	self.Model:Destroy()
end

return Rig
