--[[
	Shapes
	Sloped blocks (Catalog entries with Module = "shape"). Unlike a box, a shape looks different
	depending on which way round it is, so it is described by the directions its sloped faces point
	(`Slopes` in the Catalog, in the item's own space). Two orientations are the same when they give
	the same box with the slopes facing the same ways.
]]

local Shapes = {}

local function rounded(value: number): number
	return math.round(value * 100) + 0 -- + 0 turns -0 into 0, so both print alike
end

local function key(vector: Vector3): string
	return `{rounded(vector.X)},{rounded(vector.Y)},{rounded(vector.Z)}`
end

local function reflect(vector: Vector3, axes: { [string]: boolean }): Vector3
	return Vector3.new(
		if axes.X then -vector.X else vector.X,
		if axes.Y then -vector.Y else vector.Y,
		if axes.Z then -vector.Z else vector.Z
	)
end

-- What an item turned like `rotation` looks like, as a string. With `axes`, what its mirror image
-- across those axes looks like.
function Shapes.signature(rotation: CFrame, def: any, axes: { [string]: boolean }?): string
	local r, u, l, size = rotation.RightVector, rotation.UpVector, rotation.LookVector, def.Size
	local box = Vector3.new(
		math.abs(r.X) * size.X + math.abs(u.X) * size.Y + math.abs(l.X) * size.Z,
		math.abs(r.Y) * size.X + math.abs(u.Y) * size.Y + math.abs(l.Y) * size.Z,
		math.abs(r.Z) * size.X + math.abs(u.Z) * size.Y + math.abs(l.Z) * size.Z
	)
	local slopes = {}
	for _, slope in def.Slopes do
		local direction = rotation:VectorToWorldSpace(slope.Unit)
		table.insert(slopes, key(if axes then reflect(direction, axes) else direction))
	end
	table.sort(slopes)
	return key(box) .. "|" .. table.concat(slopes, "|")
end

-- The corners of a shape's solid, in its own space (its box has corners that aren't really there)
function Shapes.vertices(def: any): { Vector3 }
	local h = def.Size / 2
	local list = {}
	if def.Union == "half" then
		for i = 0, 12 do
			local angle = math.pi * i / 12
			for _, z in { -h.Z, h.Z } do
				table.insert(list, Vector3.new(h.X * math.cos(angle), -h.Y + def.Size.Y * math.sin(angle), z))
			end
		end
		return list
	end
	for _, x in { -h.X, h.X } do
		for _, z in { -h.Z, h.Z } do
			table.insert(list, Vector3.new(x, -h.Y, z))
		end
		if def.Class == "WedgePart" then
			table.insert(list, Vector3.new(x, h.Y, h.Z))
		elseif def.Union == "quarter" then
			for i = 1, 6 do
				local angle = math.pi / 2 * i / 6
				table.insert(list, Vector3.new(x, -h.Y + def.Size.Y * math.sin(angle), h.Z - def.Size.Z * math.cos(angle)))
			end
		elseif def.Union == "beam" then -- wedge beam: the top is shorter by the beam's height at both ends
			local top = h.Z - def.Size.Y
			table.insert(list, Vector3.new(x, h.Y, top))
			table.insert(list, Vector3.new(x, h.Y, -top))
		end
	end
	if def.Union == "inner" then -- a box with one top corner cut away
		table.insert(list, Vector3.new(-h.X, h.Y, h.Z))
		table.insert(list, Vector3.new(h.X, h.Y, h.Z))
		table.insert(list, Vector3.new(h.X, h.Y, -h.Z))
	end
	if def.Class == "CornerWedgePart" then
		table.insert(list, Vector3.new(h.X, h.Y, -h.Z))
	end
	return list
end

-- The corners of one sloped face, and their middle
function Shapes.face(def: any, slope: Vector3): ({ Vector3 }, Vector3)
	local normal, vertices = slope.Unit, Shapes.vertices(def)
	local furthest = -math.huge
	for _, vertex in vertices do
		furthest = math.max(furthest, vertex:Dot(normal))
	end
	local face, sum = {}, Vector3.zero
	for _, vertex in vertices do
		if vertex:Dot(normal) > furthest - 0.001 then
			table.insert(face, vertex)
			sum += vertex
		end
	end
	return face, sum / #face
end

-- How far the solid, turned like `rotation`, reaches from its centre in a unit direction
function Shapes.reach(def: any, rotation: CFrame, direction: Vector3): number
	local furthest = -math.huge
	for _, vertex in Shapes.vertices(def) do
		furthest = math.max(furthest, rotation:VectorToWorldSpace(vertex):Dot(direction))
	end
	return furthest
end

-- Every different way round a shape can sit, unturned first
function Shapes.poses(def: any): { CFrame }
	local list, seen = {}, {}
	local quarter = math.pi / 2
	for x = 0, 3 do
		for z = 0, 3 do
			for y = 0, 3 do
				local pose = CFrame.Angles(x * quarter, 0, z * quarter) * CFrame.Angles(0, y * quarter, 0)
				local signature = Shapes.signature(pose, def)
				if not seen[signature] then
					seen[signature] = true
					table.insert(list, pose)
				end
			end
		end
	end
	return list
end

-- For items with `Stretch`: the local axis the part is long along, and a length it is allowed to have
function Shapes.longAxis(size: Vector3): string
	return if size.X >= size.Y and size.X >= size.Z then "X" elseif size.Y >= size.Z then "Y" else "Z"
end

function Shapes.stretched(stretch: { Min: number, Max: number, Step: number }, length: number): number
	return math.clamp(math.round(length / stretch.Step) * stretch.Step, stretch.Min, stretch.Max)
end

return Shapes
