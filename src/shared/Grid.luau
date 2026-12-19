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

-- Rewrites a block so its own axes match the core's (Size is then in core order). A plain box
-- looks identical either way, but this makes resizing and handles line up with the vehicle.
function Grid.squareUp(core: CFrame, part: BasePart)
	local centre, size = Grid.measure(core, part)
	part.Size = size
	part.CFrame = CFrame.new(core:PointToWorldSpace(centre)) * core.Rotation
end

-- Is this length a whole number of grid cells?
function Grid.isWhole(extent: number): boolean
	local cells = extent / Config.Build.Grid
	return math.abs(cells - math.round(cells)) < EPSILON
end

-- Snaps a coordinate along one axis.
--   value   where the player aimed
--   extent  how wide the part is along this axis
--   origin  where the grid starts on this axis
-- Parts that are a whole number of cells wide snap by their edges, so they sit flush against
-- their neighbours. Anything else (a wheel, say) snaps its centre.
function Grid.snap(value: number, extent: number, origin: number): number
	local size = Config.Build.Grid
	local relative = value - origin
	if Grid.isWhole(extent) then
		return origin + math.round((relative - extent / 2) / size) * size + extent / 2
	end
	return origin + math.round(relative / size) * size
end

return Grid