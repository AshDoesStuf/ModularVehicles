--[[
	Docking
	The maths of the Loader module, shared so the server (which puts the vehicle there) and the build-mode
	preview (client/LoaderPreview) can never disagree. Pure maths on plain data.

	A blueprint can be loaded when it carries a Load Point on its main body and no Loader of its own.
	`measure` boils such a blueprint down to a `dock` table (plain numbers, so a DataStore and a remote
	take it as it is):
	  p, n       the Load Point's centre, and the way it faces, relative to the blueprint's core
	  min, max   the box around every part, in the same space

	`pose` says where the core of that blueprint goes on a given Loader: the Load Point faces the Loader,
	lined up with its middle, and the whole vehicle is pushed out far enough that nothing of it (wheels
	included) reaches back past the Loader's face. The vehicle's nose follows the carrier's where it can.
]]

local Catalog = require(script.Parent.Catalog)

local Docking = {}

export type Dock = { p: { number }, n: { number }, min: { number }, max: { number } }

Docking.LOADER = "loader"
Docking.LOAD_POINT = "load_point"

local CLEARANCE = 0.05 -- studs between the Loader's face and the loaded vehicle

local function array(v: Vector3): { number }
	return { v.X, v.Y, v.Z }
end

local function vector(list: { number }): Vector3
	return Vector3.new(list[1], list[2], list[3])
end

-- `data` is a blueprint as Blueprint.serialize makes it (unpacked). Returns its dock, or nil when it
-- can't be loaded.
function Docking.measure(data: any): Dock?
	local min = Vector3.one * math.huge
	local max = -min

	local function include(cframe: CFrame, size: Vector3)
		local half = size / 2
		local right, up, look = cframe.RightVector, cframe.UpVector, cframe.LookVector
		local reach = Vector3.new(
			math.abs(right.X) * half.X + math.abs(up.X) * half.Y + math.abs(look.X) * half.Z,
			math.abs(right.Y) * half.X + math.abs(up.Y) * half.Y + math.abs(look.Y) * half.Z,
			math.abs(right.Z) * half.X + math.abs(up.Z) * half.Y + math.abs(look.Z) * half.Z
		)
		min = min:Min(cframe.Position - reach)
		max = max:Max(cframe.Position + reach)
	end

	local point: CFrame? = nil
	for _, entry in data.parts do
		local def = Catalog.Items[entry.id]
		if not def then
			continue
		end
		if entry.id == Docking.LOADER then
			return nil -- a loaded vehicle can't carry another
		end
		local cframe = CFrame.new(table.unpack(entry.cf))
		include(cframe, if entry.size then vector(entry.size) else def.Size)
		if def.Head then
			include(cframe * def.Head.Offset, def.Head.Size)
		end
		if entry.id == Docking.LOAD_POINT and (entry.group or 0) == 0 then
			point = point or cframe
		end
	end
	if not point then
		return nil
	end

	-- a free build has no core of its own: its first block is one of the parts
	if data.body ~= "free" then
		local def = Catalog.bodyDef(data.body)
		local size = if data.bodySize then vector(data.bodySize) else def.Size
		include(CFrame.new(), size)
		if data.seat ~= false then
			include(CFrame.new(0, size.Y / 2 + 0.4, 0), Vector3.new(2, 0.8, 2))
		end
	end

	local anchor = point :: CFrame
	return { p = array(anchor.Position), n = array(anchor.UpVector), min = array(min), max = array(max) }
end

-- `v` with its part along the (unit) `axis` taken out, or nil when nothing is left
local function flatten(v: Vector3, axis: Vector3): Vector3?
	local flat = v - axis * v:Dot(axis)
	return if flat.Magnitude > 0.1 then flat.Unit else nil
end

local function frame(x: Vector3, y: Vector3): CFrame
	return CFrame.fromMatrix(Vector3.zero, x, y, x:Cross(y))
end

-- The CFrame for the core of the loaded vehicle. `carrier` is the carrier's body CFrame and `turn` the
-- Loader's Turn setting, in degrees about the way the Loader faces.
function Docking.pose(loader: CFrame, loaderSize: Vector3, carrier: CFrame, dock: Dock, turn: number): CFrame
	local out = loader.UpVector
	local normal = vector(dock.n).Unit
	local toward = -out -- the Load Point faces back at the Loader

	-- what "forward" means on each side. A Load Point on the nose or tail can't use the nose itself.
	local own, theirs = Vector3.new(0, 0, -1), carrier.LookVector
	if math.abs(normal.Z) > 0.9 then
		own, theirs = Vector3.yAxis, carrier.UpVector
	end
	local from = flatten(own, normal) or flatten(Vector3.yAxis, normal) :: Vector3
	local to = flatten(theirs, toward) or flatten(carrier.UpVector, toward) or flatten(carrier.RightVector, toward) :: Vector3

	local rotation = CFrame.fromAxisAngle(out, math.rad(turn)) * frame(toward, to) * frame(normal, from):Inverse()

	-- how far the vehicle reaches past its Load Point, the way the Load Point faces
	local min, max, p = vector(dock.min), vector(dock.max), vector(dock.p)
	local furthest = normal.X * (if normal.X > 0 then max.X else min.X)
		+ normal.Y * (if normal.Y > 0 then max.Y else min.Y)
		+ normal.Z * (if normal.Z > 0 then max.Z else min.Z)
	local contact = p + normal * math.max(furthest - p:Dot(normal), 0)

	local target = loader.Position + out * (loaderSize.Y / 2 + CLEARANCE)
	return CFrame.new(target) * rotation * CFrame.new(-contact)
end

-- The box around the loaded vehicle when its core is at `pose`: its CFrame and size
function Docking.box(pose: CFrame, dock: Dock): (CFrame, Vector3)
	local min, max = vector(dock.min), vector(dock.max)
	return pose * CFrame.new((min + max) / 2), max - min
end

return Docking
