--[[
	Placement
	Pure geometry: "if the player aims here with this item, where does it go and is it legal?"
	The client uses it for the ghost preview, the server uses the same code to validate and build,
	so what you see is what you get.

	Every part attaches to a flat face of a part that is already on the vehicle. The face's normal
	is snapped to the nearest axis of the core, the item is turned to lie flat on it, and its
	position on the face is snapped to the build grid (see Grid).

	resolve() returns a table:
	  valid        boolean
	  reason       string (when invalid)
	  cframe       where the item goes (also given for "something is in the way", so the ghost can
	               be drawn red where it would have gone)
	  host         the part under the cursor
]]

local Catalog = require(script.Parent.Catalog)
local Config = require(script.Parent.Config)
local Grid = require(script.Parent.Grid)
local ModuleFactory = require(script.Parent.ModuleFactory)

local Placement = {}

local function invalid(reason: string)
	return { valid = false, reason = reason }
end

-- Does anything on the vehicle (other than `ignore`) already occupy this spot?
-- Also used by block editing, which passes the part(s) being edited as `ignore` (one part or a list).
local function blocked(vehicle: Model, cframe: CFrame, size: Vector3, ignore: any): boolean
	local shrink = Config.Build.OverlapShrink
	local probe = Vector3.new(
		math.max(size.X - shrink, 0.05),
		math.max(size.Y - shrink, 0.05),
		math.max(size.Z - shrink, 0.05)
	)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { vehicle }
	for _, part in workspace:GetPartBoundsInBox(cframe, probe, params) do
		local skip = if typeof(ignore) == "table" then table.find(ignore, part) ~= nil else part == ignore
		if not skip then
			return true
		end
	end
	return false
end

Placement.isBlocked = blocked

-- `turns` is how many quarter turns to spin the item on the face it lands on (0..3)
function Placement.resolve(
	vehicle: Model,
	itemId: string,
	hitPart: BasePart?,
	hitPos: Vector3,
	hitNormal: Vector3,
	turns: number?
)
	local def = Catalog.Items[itemId]
	if not def then
		return invalid("Unknown item")
	end
	local body = vehicle.PrimaryPart
	if not body or not hitPart or not hitPart:IsDescendantOf(vehicle) then
		return invalid("Aim at your vehicle")
	end
	if hitPart:GetAttribute("Kind") == "seat" then
		return invalid("Can't build on the seat")
	end
	if hitPart:IsA("Part") and hitPart.Shape ~= Enum.PartType.Block then
		return invalid("Can't attach to a round part")
	end

	-- everything below happens in the core's own space, where the grid axes are X / Y / Z
	local core = body.CFrame
	local normalAxis, normal = Grid.dominant(core:VectorToObjectSpace(hitNormal))
	if def.Module == "wheel" and normalAxis == "Y" then
		return invalid("Wheels mount on the sides")
	end

	-- the plane of the face being attached to
	local relative = core:ToObjectSpace(hitPart.CFrame)
	local faceCoordinate = relative.Position[normalAxis]
		+ normal[normalAxis] * Grid.reach(relative, hitPart.Size, normalAxis)

	-- a frame lying on that face: Y out of it, Z towards the back of the vehicle where it can be
	local forward = Vector3.new(0, 0, -1)
	forward -= normal * forward:Dot(normal)
	if forward.Magnitude < 0.05 then
		-- the face points at the nose or tail, so use "up" instead
		forward = Vector3.yAxis - normal * Vector3.yAxis:Dot(normal)
	end
	forward = forward.Unit
	local orientation = CFrame.fromMatrix(Vector3.zero, forward:Cross(normal), normal)
		* CFrame.Angles(0, ((turns or 0) % 4) * math.pi / 2, 0)

	-- snap the footprint to the grid along the two directions lying on the face
	local footX, footZ = ModuleFactory.footprint(itemId)
	local axisX = Grid.dominant(orientation.RightVector)
	local axisZ = Grid.dominant(orientation.LookVector)
	local origin = -body.Size / 2
	local contact = core:PointToObjectSpace(hitPos)

	local position = Grid.with(contact, normalAxis, faceCoordinate)
	position = Grid.with(position, axisX, Grid.snap(contact[axisX], footX, origin[axisX]))
	position = Grid.with(position, axisZ, Grid.snap(contact[axisZ], footZ, origin[axisZ]))

	local cframe = core * CFrame.new(position) * orientation * ModuleFactory.mountCFrame(itemId):Inverse()
	if blocked(vehicle, cframe, def.Size) then
		return { valid = false, reason = "Something is in the way", cframe = cframe, host = hitPart }
	end
	return { valid = true, cframe = cframe, host = hitPart }
end

-- Mirror a hit across the vehicle's centre plane (left <-> right) and find what is under it.
-- Returns hitPart, position, normal or nil when the hit is on the centre line or misses.
function Placement.mirrorHit(vehicle: Model, hitPos: Vector3, hitNormal: Vector3)
	local body = vehicle.PrimaryPart
	if not body then
		return nil
	end
	local cf = body.CFrame
	local localPos = cf:PointToObjectSpace(hitPos)
	if math.abs(localPos.X) < 0.75 then
		return nil
	end
	local localNormal = cf:VectorToObjectSpace(hitNormal)
	local mirroredPos = cf:PointToWorldSpace(Vector3.new(-localPos.X, localPos.Y, localPos.Z))
	local mirroredNormal = cf:VectorToWorldSpace(Vector3.new(-localNormal.X, localNormal.Y, localNormal.Z))

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { vehicle }
	local result = workspace:Raycast(mirroredPos + mirroredNormal * 2, -mirroredNormal * 4, params)
	if not result then
		return nil
	end
	return result.Instance, result.Position, result.Normal
end

-- Cheap sanity check used by the server: is the claimed hit point actually on the part?
function Placement.hitIsPlausible(part: BasePart, position: Vector3): boolean
	local localPos = part.CFrame:PointToObjectSpace(position)
	local half = part.Size / 2 + Vector3.new(0.75, 0.75, 0.75)
	return math.abs(localPos.X) <= half.X and math.abs(localPos.Y) <= half.Y and math.abs(localPos.Z) <= half.Z
end

return Placement