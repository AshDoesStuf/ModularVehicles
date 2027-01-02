--[[
	Links
	Items placed with two clicks (a Catalog entry with `TwoPoint`). Shared by the client, for the preview,
	and the server, which checks and builds with the same code.

	TwoPoint = { First = id, Second = id }   a pair: one part at each click, tied by a `Pair` attribute
	TwoPoint = { Span = true, Thickness }    one part stretched from the first click to the second
	Both take MinLength and MaxLength (studs).

	Also finds the two ends of a pair again (rams, ropes).
]]

local Catalog = require(script.Parent.Catalog)
local Grid = require(script.Parent.Grid)
local Placement = require(script.Parent.Placement)
local Zones = require(script.Parent.Zones)

local Links = {}

-- A click: the part it hit, where, and the face's normal
export type Click = { part: BasePart, position: Vector3, normal: Vector3 }

function Links.spec(itemId: string): any
	local def = Catalog.Items[itemId]
	return def and def.TwoPoint
end

local function invalid(reason: string)
	return { valid = false, reason = reason }
end

-- Where a click puts the end of a span: on the clicked face, on the grid lines across it
function Links.point(vehicle: Model, click: Click, snap: Grid.Snap): (Vector3?, string?)
	local body, part = vehicle.PrimaryPart, click.part
	if not body or not part:IsDescendantOf(vehicle) then
		return nil, "Aim at your vehicle"
	end
	local kind = part:GetAttribute("Kind")
	if kind == "seat" or kind == "passenger" then
		return nil, "Can't build on a seat"
	end
	if part:IsA("Part") and part.Shape ~= Enum.PartType.Block and kind ~= "hingehead" then
		return nil, "Can't attach to a round part"
	end

	local core = body.CFrame
	local position = core:PointToObjectSpace(click.position)
	local direction = core:VectorToObjectSpace(click.normal)
	local normalAxis, normal = Grid.dominant(direction)
	if math.abs(direction:Dot(normal)) >= 0.99 then -- tilted faces have no grid: use the exact spot
		local origin = Grid.origin(core, body, part, snap)
		for _, axis in { "X", "Y", "Z" } do
			if axis ~= normalAxis then
				position = Grid.with(position, axis, Grid.snap((position :: any)[axis], 0, (origin :: any)[axis], snap.cell))
			end
		end
	end
	return core:PointToWorldSpace(position)
end

local function planSpan(vehicle: Model, spec: any, first: Click, second: Click, snap: Grid.Snap)
	local a, reasonA = Links.point(vehicle, first, snap)
	local b, reasonB = Links.point(vehicle, second, snap)
	if not a or not b then
		return invalid(reasonA or reasonB or "Can't attach there")
	end
	local offset = b - a
	local length = offset.Magnitude
	if length < spec.MinLength then
		return invalid("Click further from the first point")
	end
	local up = if math.abs(offset.Unit.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	local plan = {
		valid = true,
		reason = nil :: string?,
		cframe = CFrame.lookAt((a + b) / 2, b, up),
		size = Vector3.new(spec.Thickness, spec.Thickness, length),
		length = length,
	}
	if (first.part:GetAttribute("Group") or 0) ~= (second.part:GetAttribute("Group") or 0) then
		plan.valid, plan.reason = false, "A brace can't cross a joint"
	elseif length > spec.MaxLength then
		plan.valid, plan.reason = false, `Too long ({spec.MaxLength} studs at most)`
	elseif not Zones.fits(vehicle:GetAttribute("OwnerId") or 0, plan.cframe, plan.size) then
		plan.valid, plan.reason = false, "Outside your build zone"
	end
	return plan
end

local function planPair(vehicle: Model, spec: any, first: Click, second: Click, snap: Grid.Snap)
	local a = Placement.resolve(vehicle, spec.First, first.part, first.position, first.normal, 0, snap)
	if not a.valid then
		return invalid(a.reason)
	end
	local b = Placement.resolve(vehicle, spec.Second, second.part, second.position, second.normal, 0, snap)
	if not b.valid then
		return { valid = false, reason = b.reason, first = a, second = b }
	end
	local length = (a.cframe.Position - b.cframe.Position).Magnitude
	local plan = { valid = true, reason = nil :: string?, first = a, second = b, length = length }
	if length < spec.MinLength then
		plan.valid, plan.reason = false, "Click further from the first point"
	elseif length > spec.MaxLength then
		plan.valid, plan.reason = false, `Too long ({spec.MaxLength} studs at most)`
	end
	return plan
end

-- What two clicks would build. Span items give cframe / size, pairs give first / second (as resolve does)
function Links.plan(vehicle: Model, itemId: string, first: Click, second: Click, snap: Grid.Snap): any
	local spec = Links.spec(itemId)
	if not spec then
		return invalid("Unknown item")
	end
	return (if spec.Span then planSpan else planPair)(vehicle, spec, first, second, snap)
end

-- The pairs on a vehicle between parts of kind `a` and kind `b` (which may be the same): each part of
-- `a` takes the nearest unused `b` with its Pair number (two copies of a blueprint can share numbers)
function Links.pairs(vehicle: Instance, a: string, b: string): { { BasePart } }
	local ends = {}
	for _, child in vehicle:GetChildren() do
		local kind = child:GetAttribute("Kind")
		if child:IsA("BasePart") and child:GetAttribute("Pair") and (kind == a or kind == b) then
			table.insert(ends, child)
		end
	end
	table.sort(ends, function(x, y)
		return (x:GetAttribute("Uid") or 0) < (y:GetAttribute("Uid") or 0)
	end)

	local used, found = {}, {}
	for _, first in ends do
		if used[first] or first:GetAttribute("Kind") ~= a then
			continue
		end
		local best, distance = nil, math.huge
		for _, other in ends do
			if other ~= first and not used[other] and other:GetAttribute("Kind") == b and other:GetAttribute("Pair") == first:GetAttribute("Pair") then
				local away = (other.Position - first.Position).Magnitude
				if away < distance then
					best, distance = other, away
				end
			end
		end
		if best then
			used[first], used[best] = true, true
			table.insert(found, { first, best })
		end
	end
	return found
end

-- The other end of a paired part, if it still has one
function Links.partner(vehicle: Instance, part: BasePart): BasePart?
	local kind = part:GetAttribute("Kind")
	local a = if kind == "rammount" then "ram" else kind
	local b = if kind == "ram" or kind == "rammount" then "rammount" else kind
	if not part:GetAttribute("Pair") or (a ~= "ram" and a ~= "ropeend") then
		return nil
	end
	for _, pair in Links.pairs(vehicle, a, b) do
		if pair[1] == part then
			return pair[2]
		elseif pair[2] == part then
			return pair[1]
		end
	end
	return nil
end

return Links
