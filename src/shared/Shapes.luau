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

return Shapes
