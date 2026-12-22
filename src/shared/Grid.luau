--[[
	Grid
	Tiny helpers for snapping a placement to the build grid. Everything works in the core's own
	space, where the grid axes are just X / Y / Z, and the grid starts at the core's low corner so
	blocks line up flush with the core's edges.

	Axes are passed around by name ("X" | "Y" | "Z") so one snap function covers all three.
]]

local Config = require(script.Parent.Config)

local Grid = {}

local EPSILON = 1e-3
local AXES = { "X", "Y", "Z" }

-- What a placement or edit snaps to:
--   cell    grid size in studs (one of Config.Build.GridSizes), or 0 for "free": no snapping at all
--   anchor  "core": the grid starts at the core's low corner
--           "part": it starts at the low corner of the part being aimed at, so new parts line up with
--                   it even when it sits off the core's grid (see Grid.origin)
export type Snap = { cell: number, anchor: string }

function Grid.default(): Snap
	return { cell = Config.Build.Grid, anchor = Config.Build.Anchor }
end

-- Turns whatever a client sent into a legal Snap. Anything that isn't one of the allowed sizes (or 0 for
-- free) or anchors just means the default for that field.
function Grid.sanitize(value: any): Snap
	local snap = Grid.default()
	if typeof(value) ~= "table" then
		return snap
	end
	local cell = value.cell
	if typeof(cell) == "number" and cell == cell then
		if cell <= 0 then
			snap.cell = 0
		else
			for _, size in Config.Build.GridSizes do
				if math.abs(cell - size) < EPSILON then
					snap.cell = size
				end
			end
		end
	end
	if value.anchor == "core" or value.anchor == "part" then
		snap.anchor = value.anchor
	end
	return snap
end

-- How far one "cell" moves a part (nudging, stepping): the grid size, or the finest size when free
function Grid.step(snap: Snap?): number
	local cell = if snap then snap.cell else Config.Build.Grid
	if cell > 0 then
		return cell
	end
	return math.min(table.unpack(Config.Build.GridSizes))
end

-- The axis a vector points along most, as a name plus the unit vector (with its sign).
function Grid.dominant(vector: Vector3): (string, Vector3)
	local x, y, z = math.abs(vector.X), math.abs(vector.Y), math.abs(vector.Z)
	if x >= y and x >= z then
		return "X", Vector3.new(if vector.X >= 0 then 1 else -1, 0, 0)
	elseif y >= z then
		return "Y", Vector3.new(0, if vector.Y >= 0 then 1 else -1, 0)
	end
	return "Z", Vector3.new(0, 0, if vector.Z >= 0 then 1 else -1)
end

-- A copy of `vector` with one component replaced
function Grid.with(vector: Vector3, axis: string, value: number): Vector3
	return Vector3.new(
		if axis == "X" then value else vector.X,
		if axis == "Y" then value else vector.Y,
		if axis == "Z" then value else vector.Z
	)
end

-- How far a part reaches along one core axis from its centre. `relative` is the part's CFrame in
-- the core's space. Works for any axis-aligned part, however it is turned.
function Grid.reach(relative: CFrame, size: Vector3, axis: string): number
	local half = size / 2
	return math.abs(relative.RightVector[axis]) * half.X
		+ math.abs(relative.UpVector[axis]) * half.Y
		+ math.abs(relative.LookVector[axis]) * half.Z
end

-- A part's centre (in the core's space) and its size measured along the core's axes, whichever
-- way round the part's own axes happen to be. Rounded to a thousandth to shed float noise.
function Grid.measure(core: CFrame, part: BasePart): (Vector3, Vector3)
	local relative = core:ToObjectSpace(part.CFrame)
	local function extent(axis: string): number
		return math.round(Grid.reach(relative, part.Size, axis) * 2 * 1000) / 1000
	end
	return relative.Position, Vector3.new(extent("X"), extent("Y"), extent("Z"))
end

-- Is a part square to the core (turned only by quarter turns)?
function Grid.isAligned(core: CFrame, cframe: CFrame): boolean
	local relative = core:ToObjectSpace(cframe)
	for _, vector in { relative.RightVector, relative.UpVector, relative.LookVector } do
		if math.max(math.abs(vector.X), math.abs(vector.Y), math.abs(vector.Z)) < 0.999 then
			return false
		end
	end
	return true
end

-- Rewrites a block so its own axes match the core's (Size is then in core order). A plain box
-- looks identical either way, but this makes resizing and handles line up with the vehicle.
function Grid.squareUp(core: CFrame, part: BasePart)
	local centre, size = Grid.measure(core, part)
	part.Size = size
	part.CFrame = CFrame.new(core:PointToWorldSpace(centre)) * core.Rotation
end

-- Is this length a whole number of grid cells? (never, when free)
function Grid.isWhole(extent: number, cell: number?): boolean
	local size = cell or Config.Build.Grid
	if size <= 0 then
		return false
	end
	local cells = extent / size
	return math.abs(cells - math.round(cells)) < EPSILON
end

-- Where the grid starts, per axis (core space), for a part aimed at `host`.
-- "core" anchor: the core's low corner. "part" anchor: the low corner of the host, but only along the
-- axes where the host is a whole number of cells wide (a part of any other width has no lattice that
-- looks the same from both of its ends, so a mirrored copy would land in a different place), and only
-- when the host lies along the core's axes. Anything else falls back to the core's corner.
function Grid.origin(core: CFrame, body: BasePart, host: BasePart?, snap: Snap): Vector3
	local origin = -(body:GetAttribute("GridBox") or body.Size) / 2
	if snap.anchor ~= "part" or snap.cell <= 0 or not host or host == body then
		return origin
	end
	local relative = core:ToObjectSpace(host.CFrame)
	for _, vector in { relative.RightVector, relative.UpVector, relative.LookVector } do
		local axis = Grid.dominant(vector)
		if math.abs(vector[axis]) < 0.999 then
			return origin -- tilted against the core: its edges aren't on the core's axes
		end
	end
	local centre, size = Grid.measure(core, host)
	for _, axis in AXES do
		if Grid.isWhole(size[axis], snap.cell) then
			origin = Grid.with(origin, axis, centre[axis] - size[axis] / 2)
		end
	end
	return origin
end

-- Snaps a coordinate along one axis.
--   value   where the player aimed
--   extent  how wide the part is along this axis
--   origin  where the grid starts on this axis
--   cell    grid size (default Config.Build.Grid); 0 = free: the value is used as it is
-- Parts that are a whole number of cells wide snap by their edges, so they sit flush against
-- their neighbours. Anything else (a wheel, say) snaps its centre.
function Grid.snap(value: number, extent: number, origin: number, cell: number?): number
	local size = cell or Config.Build.Grid
	if size <= 0 then
		return value
	end
	local relative = value - origin
	if Grid.isWhole(extent, size) then
		return origin + math.round((relative - extent / 2) / size) * size + extent / 2
	end
	return origin + math.round(relative / size) * size
end

return Grid