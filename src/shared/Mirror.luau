--[[
	Mirror
	Mirroring across the vehicle's centre planes, worked out in the core's own space: X is left /
	right, Z is front / back and Y is up / down. A plane name says which copies one build action makes:

	  "X"   one copy, reflected left <-> right
	  "Z"   one copy, reflected front <-> back
	  "Y"   one copy, reflected up <-> down
	  "XZ"  three copies (left / right, front / back and both), so four of everything

	A copy lands on the part that mirrors the one under the cursor (its "twin"). That part is found by
	geometry, not by raycasting: it is the part of the same kind and size that sits exactly where
	the reflection puts it. When there is no such part (the build isn't symmetric there) the copy is
	skipped, instead of landing on whatever happens to be at the mirrored spot. A part that sits on
	the plane is its own twin.

	Shared by the server (which does the building) and the client (which draws the ghosts), so the
	preview matches what the server will do.
]]

local Catalog = require(script.Parent.Catalog)
local Config = require(script.Parent.Config)
local Grid = require(script.Parent.Grid)
local Placement = require(script.Parent.Placement)
local Shapes = require(script.Parent.Shapes)

local Mirror = {}

export type Axes = { [string]: boolean } -- the core axes a copy is reflected across, e.g. { X = true }
export type Target = { host: BasePart, position: Vector3, normal: Vector3, turns: number?, result: any }
export type Twin = { part: BasePart, axes: Axes }

-- The planes, in the order the plane key steps through them
Mirror.PLANES = { "X", "Z", "Y", "XZ" }
Mirror.LABELS = { X = "left / right", Z = "front / back", Y = "up / down", XZ = "4-way" }
Mirror.SHORT = { X = "L/R", Z = "F/B", Y = "U/D", XZ = "4-way" } -- for the narrow panel buttons

-- Every plane's extra copies, each as the set of axes it is reflected across
local COPIES: { [string]: { Axes } } = {
	X = { { X = true } },
	Z = { { Z = true } },
	Y = { { Y = true } },
	XZ = { { X = true }, { Z = true }, { X = true, Z = true } },
}

-- Turns whatever a client sent into a plane name, or nil for "no mirroring".
-- `true` is the old on / off flag and means the default plane.
function Mirror.normalize(value: any): string?
	if value == true then
		return Config.Mirror.DefaultPlane
	end
	if typeof(value) == "string" and COPIES[value] then
		return value
	end
	return nil
end

local function reflect(vector: Vector3, axes: Axes): Vector3
	return Vector3.new(
		if axes.X then -vector.X else vector.X,
		if axes.Y then -vector.Y else vector.Y,
		if axes.Z then -vector.Z else vector.Z
	)
end

-- The part on the vehicle that mirrors `part` across `axes`. The second result is true when the
-- part sits on the plane itself, which makes it its own twin (the first result is then nil).
function Mirror.twinOf(vehicle: Model, part: BasePart, axes: Axes): (BasePart?, boolean)
	local core = vehicle.PrimaryPart.CFrame
	local centre, size = Grid.measure(core, part)
	local wanted = reflect(centre, axes)
	if (wanted - centre).Magnitude < Config.Mirror.PlaneTolerance then
		return nil, true
	end

	local kind = part:GetAttribute("Kind")
	local tolerance = Config.Mirror.MatchTolerance
	for _, other in vehicle:GetChildren() do
		if
			other ~= part
			and other:IsA("BasePart")
			and other:GetAttribute("Kind") == kind
			-- a wedge and a corner wedge can fill the same box, but aren't each other's twin
			and (kind ~= "shape" or other:GetAttribute("ItemId") == part:GetAttribute("ItemId"))
		then
			local otherCentre, otherSize = Grid.measure(core, other)
			if (otherCentre - wanted).Magnitude < tolerance and (otherSize - size).Magnitude < tolerance then
				return other, false
			end
		end
	end
	return nil, false
end

-- Every distinct twin of `part` for a plane, each with the axes it is reflected across (an edit
-- uses those to flip its direction). Work these out before changing anything: they compare the
-- parts as they are now. With `onlyMirrorable`, parts whose catalog item isn't Mirrorable have none.
function Mirror.twins(vehicle: Model, part: BasePart, plane: string?, onlyMirrorable: boolean): { Twin }
	local list: { Twin } = {}
	local copies = if plane then COPIES[plane] else nil
	if not copies or not vehicle.PrimaryPart then
		return list
	end
	if onlyMirrorable then
		local def = Catalog.Items[part:GetAttribute("ItemId")]
		if not def or not def.Mirrorable then
			return list
		end
	end

	local seen: { [BasePart]: boolean } = { [part] = true }
	for _, axes in copies do
		local twin = Mirror.twinOf(vehicle, part, axes)
		if twin and not seen[twin] then
			seen[twin] = true
			table.insert(list, { part = twin, axes = axes })
		end
	end
	return list
end

-- The mirrored copies of one placement. `hitPart`, `hitPos` and `hitNormal` are what the player
-- aimed at: each copy aims at the reflection of that, on the part that mirrors `hitPart`.
-- Returns the copies worth placing (each with Placement.resolve's answer for it) and, if a copy had
-- to be skipped because nothing mirrors `hitPart`, a short reason. A copy that would land on the
-- original, or on another copy (a spot on the plane), is left out.
function Mirror.targets(
	vehicle: Model,
	itemId: string,
	hitPart: BasePart,
	hitPos: Vector3,
	hitNormal: Vector3,
	turns: number?,
	plane: string?,
	snap: Grid.Snap?
): ({ Target }, string?)
	local list: { Target } = {}
	local def = Catalog.Items[itemId]
	local copies = if plane then COPIES[plane] else nil
	if not copies or not def or not def.Mirrorable or not vehicle.PrimaryPart then
		return list, nil
	end

	local core = vehicle.PrimaryPart.CFrame
	local taken: { Vector3 } = {} -- where something is already going
	local original = Placement.resolve(vehicle, itemId, hitPart, hitPos, hitNormal, turns, snap)
	if original.cframe then
		table.insert(taken, original.cframe.Position)
	end

	local missing: string? = nil
	for _, axes in copies do
		local host, onPlane = Mirror.twinOf(vehicle, hitPart, axes)
		if onPlane then
			host = hitPart
		end
		if not host then
			missing = "nothing to mirror onto"
			continue
		end

		local position = core:PointToWorldSpace(reflect(core:PointToObjectSpace(hitPos), axes))
		local normal = core:VectorToWorldSpace(reflect(core:VectorToObjectSpace(hitNormal), axes))
		local result = Placement.resolve(vehicle, itemId, host, position, normal, turns, snap)
		local copyTurns = turns
		if def.Module == "shape" and original.cframe then
			-- the same turn count doesn't give a mirror image of a slope: find the way round that does
			local wanted = Shapes.signature(core:ToObjectSpace(original.cframe), def, axes)
			for turn = 0, Placement.turnCount(itemId) - 1 do
				local candidate = Placement.resolve(vehicle, itemId, host, position, normal, turn, snap)
				if candidate.cframe and Shapes.signature(core:ToObjectSpace(candidate.cframe), def) == wanted then
					result = candidate
					copyTurns = turn
					break
				end
			end
		end

		local spot = if result.cframe then result.cframe.Position else position
		local duplicate = false
		for _, other in taken do
			if (other - spot).Magnitude < Config.Mirror.PlaneTolerance then
				duplicate = true
				break
			end
		end
		if not duplicate then
			table.insert(taken, spot)
			table.insert(list, { host = host, position = position, normal = normal, turns = copyTurns, result = result })
		end
	end
	return list, missing
end

return Mirror
