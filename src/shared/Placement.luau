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
local Shapes = require(script.Parent.Shapes)
local Zones = require(script.Parent.Zones)

local Placement = {}

-- Blocks are plain boxes, so "turning" one only decides which of its three lengths points along each
-- of the three axes of the face it lands on. These are the six ways round it can sit; G steps
-- through the ones that actually look different for the shape in hand (a beam has three).
local HALF_TURN = math.pi / 2
local POSES = {
	CFrame.new(),
	CFrame.Angles(0, HALF_TURN, 0), -- spun on the face
	CFrame.Angles(HALF_TURN, 0, 0), -- tipped over
	CFrame.Angles(0, 0, HALF_TURN),
	CFrame.Angles(HALF_TURN, 0, 0) * CFrame.Angles(0, HALF_TURN, 0),
	CFrame.Angles(0, HALF_TURN, 0) * CFrame.Angles(HALF_TURN, 0, 0),
}

-- How long a box of `size` is along each axis once turned by a quarter-turn pose
local function turnedSize(pose: CFrame, size: Vector3): Vector3
	local r, u, l = pose.RightVector, pose.UpVector, pose.LookVector
	return Vector3.new(
		math.abs(r.X) * size.X + math.abs(u.X) * size.Y + math.abs(l.X) * size.Z,
		math.abs(r.Y) * size.X + math.abs(u.Y) * size.Y + math.abs(l.Y) * size.Z,
		math.abs(r.Z) * size.X + math.abs(u.Z) * size.Y + math.abs(l.Z) * size.Z
	)
end

local posesCache: { [string]: { CFrame } } = {}

-- The poses that give a block a different shape on the face, in the order G cycles them
local function blockPoses(itemId: string): { CFrame }
	local cached = posesCache[itemId]
	if cached then
		return cached
	end
	local def = Catalog.Items[itemId]
	if def.Module == "shape" then
		posesCache[itemId] = Shapes.poses(def)
		return posesCache[itemId]
	end
	local size = def.Size
	local list, seen = {}, {}
	for _, pose in POSES do
		local turned = turnedSize(pose, size)
		local key = string.format("%.3f,%.3f,%.3f", turned.X, turned.Y, turned.Z)
		if not seen[key] then
			seen[key] = true
			table.insert(list, pose)
		end
	end
	posesCache[itemId] = list
	return list
end

local braceCache: { [string]: { CFrame } } = {}

-- The extra ways round a shape can be put down: tilted so that a slanted face lies flat on the
-- surface (a wedge beam becomes a diagonal brace). Each comes with that face's middle.
local function bracePoses(itemId: string): { { rotation: CFrame, slope: Vector3 } }
	local cached = braceCache[itemId]
	if cached then
		return cached :: any
	end
	local def = Catalog.Items[itemId]
	local list, seen = {}, {}
	if def.Module == "shape" and not def.NoBrace then
		for _, slope in def.Slopes do
			local normal = slope.Unit
			local axis = normal:Cross(-Vector3.yAxis).Unit
			local flat = CFrame.fromAxisAngle(axis, math.acos(-normal.Y))
			for spin = 0, 3 do
				local rotation = CFrame.Angles(0, spin * HALF_TURN, 0) * flat
				local signature = Shapes.signature(rotation, def)
				if not seen[signature] then
					seen[signature] = true
					table.insert(list, { rotation = rotation, slope = slope })
				end
			end
		end
	end
	braceCache[itemId] = list :: any
	return list
end

-- How many different ways round the item can be put down (what the turn key cycles through)
function Placement.turnCount(itemId: string): number
	local def = Catalog.Items[itemId]
	if def and (def.Module == "block" or def.Module == "shape") then
		return #blockPoses(itemId) + #bracePoses(itemId)
	end
	return 4 -- modules only spin on the face: their behaviours rely on their own axes
end

local function invalid(reason: string)
	return { valid = false, reason = reason }
end

-- Does anything on the vehicle (other than `ignore`) already occupy this spot?
-- Also used by block editing, which passes the part(s) being edited as `ignore` (one part or a list).
local function blocked(vehicle: Model, cframe: CFrame, size: Vector3, ignore: any): boolean
	if Config.Build.AllowOverlap then
		return false -- parts are welded into one assembly, so they can sit inside each other
	end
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

-- `snap` is the grid to use (Grid.Snap; nil = the default): its size, or 0 for no grid, and where it starts.
-- `turns` counts presses of the turn key: for modules it is quarter turns on the face (0..3), for
-- blocks it picks one of the ways round (see Placement.turnCount); it wraps, so any number is fine
function Placement.resolve(
	vehicle: Model,
	itemId: string,
	hitPart: BasePart?,
	hitPos: Vector3,
	hitNormal: Vector3,
	turns: number?,
	snap: Grid.Snap?
)
	local def = Catalog.Items[itemId]
	if not def then
		return invalid("Unknown item")
	end
	local snapping = snap or Grid.default()
	local body = vehicle.PrimaryPart
	if not body or not hitPart or not hitPart:IsDescendantOf(vehicle) then
		return invalid("Aim at your vehicle")
	end
	local hitKind = hitPart:GetAttribute("Kind")
	if hitKind == "seat" or hitKind == "passenger" then
		return invalid("Can't build on a seat")
	end
	-- a hinge head is round, but it is the one round part that can be built on
	if hitPart:IsA("Part") and hitPart.Shape ~= Enum.PartType.Block and hitPart:GetAttribute("Kind") ~= "hingehead" then
		return invalid("Can't attach to a round part")
	end

	-- slopes and tilted parts have no grid face to sit on (round joint heads are still fine)
	if hitKind ~= "hingehead" then
		local direction = body.CFrame:VectorToObjectSpace(hitNormal)
		if math.max(math.abs(direction.X), math.abs(direction.Y), math.abs(direction.Z)) < 0.99 then
			return invalid("Can't attach to a slope or tilted face")
		end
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
	local isBlock = def.Module == "block" or def.Module == "shape"
	local turn = math.floor(turns or 0)
	local pose = CFrame.new() -- how a block sits on the face (blocks only)
	local spin = 0
	local brace = nil -- set when the turn key has a slanted face lying on the surface
	if isBlock then
		local poses, braces = blockPoses(itemId), bracePoses(itemId)
		local index = turn % (#poses + #braces) + 1
		brace = braces[index - #poses]
		pose = if brace then brace.rotation else poses[index]
	else
		spin = turn % 4
	end
	local tangent = forward:Cross(normal)
	if def.KeepUp and tangent.Y > 0.5 then
		-- On a side face the tangent points up on one side and down on the other, which turned a
		-- mirrored wing upside down. Items with KeepUp always take the downward one, which puts
		-- their local +Y (the "top" of an Axis = "X" item) up on both sides.
		tangent = -tangent
	end
	local orientation = CFrame.fromMatrix(Vector3.zero, tangent, normal)
		* CFrame.Angles(0, spin * math.pi / 2, 0)

	-- snap the footprint to the grid along the two directions lying on the face
	local footX, footZ = ModuleFactory.footprint(itemId)
	local turned = turnedSize(pose, def.Size)
	if isBlock then
		footX, footZ = turned.X, turned.Z
	end
	local middle = Vector3.zero -- of the slanted face, once posed
	if brace then
		local face, centre = Shapes.face(def, brace.slope)
		middle = pose * centre
		footX, footZ = 0, 0
		for _, vertex in face do
			local offset = pose * vertex - middle
			footX = math.max(footX, math.abs(offset.X) * 2)
			footZ = math.max(footZ, math.abs(offset.Z) * 2)
		end
	end
	local axisX = Grid.dominant(orientation.RightVector)
	local axisZ = Grid.dominant(orientation.LookVector)
	local origin = Grid.origin(core, body, hitPart, snapping)
	local contact = core:PointToObjectSpace(hitPos)

	local position = Grid.with(contact, normalAxis, faceCoordinate)
	position = Grid.with(position, axisX, Grid.snap(contact[axisX], footX, origin[axisX], snapping.cell))
	position = Grid.with(position, axisZ, Grid.snap(contact[axisZ], footZ, origin[axisZ], snapping.cell))

	local cframe
	if brace then
		cframe = core * CFrame.new(position) * orientation * CFrame.new(-middle) * pose
	elseif isBlock then
		-- the block's face that touches the surface is whichever one the pose put underneath
		cframe = core * CFrame.new(position) * orientation * CFrame.new(0, turned.Y / 2, 0) * pose
	else
		cframe = core * CFrame.new(position) * orientation * ModuleFactory.mountCFrame(itemId):Inverse()
	end
	if not Zones.fits(vehicle:GetAttribute("OwnerId") or 0, cframe, def.Size) then
		return { valid = false, reason = "Outside your build zone", cframe = cframe, host = hitPart }
	end
	if blocked(vehicle, cframe, def.Size) then
		return { valid = false, reason = "Something is in the way", cframe = cframe, host = hitPart }
	end
	return { valid = true, cframe = cframe, host = hitPart }
end

-- Free building: where a part goes when the player clicks the ground, starting a new build.
-- `floor` is the point clicked, `look` the way the player faces (the build faces the same way, to the
-- nearest quarter turn of their zone). Returns valid, reason, and:
--   cframe  where the part goes
--   frame   the new build's origin
--   size    the part's size measured along the frame's axes
function Placement.resolveStart(
	userId: number,
	itemId: string,
	floor: Vector3,
	look: Vector3,
	turns: number?,
	snap: Grid.Snap?
)
	local def = Catalog.Items[itemId]
	if not def then
		return invalid("Unknown item")
	end
	local pose = CFrame.new()
	local size = def.Size
	local spin = 0
	if def.Module == "block" or def.Module == "shape" then
		local poses = blockPoses(itemId)
		pose = poses[math.floor(turns or 0) % #poses + 1]
		size = turnedSize(pose, def.Size)
	else
		-- modules stand upright on the floor (wheels on their edge) and only spin
		spin = math.floor(turns or 0) % 4
		if spin % 2 == 1 then
			size = Vector3.new(def.Size.Z, def.Size.Y, def.Size.X)
		end
		pose = CFrame.Angles(0, spin * HALF_TURN, 0)
	end
	local snapping = snap or Grid.default()

	local zone = Zones.owned(userId)
	local base = if zone then zone.CFrame.Rotation + zone.Position else CFrame.identity
	local facing = base:VectorToObjectSpace(look)
	local yaw = math.round(math.atan2(-facing.X, -facing.Z) / HALF_TURN) * HALF_TURN
	-- a quarter turn swaps which of the part's sides runs along which of the zone's
	local sideways = math.abs(math.sin(yaw)) > 0.5
	local widthX = if sideways then size.Z else size.X
	local widthZ = if sideways then size.X else size.Z

	local contact = base:PointToObjectSpace(floor)
	local edgeX = if zone then -zone.Size.X / 2 else 0
	local edgeZ = if zone then -zone.Size.Z / 2 else 0
	local position = Vector3.new(
		Grid.snap(contact.X, widthX, edgeX, snapping.cell),
		contact.Y + size.Y / 2 + 0.02,
		Grid.snap(contact.Z, widthZ, edgeZ, snapping.cell)
	)
	local frame = base * CFrame.new(position) * CFrame.Angles(0, yaw, 0)
	local cframe = frame * pose
	if not Zones.fits(userId, cframe, def.Size) then
		return { valid = false, reason = "Outside your build zone", cframe = cframe, frame = frame, size = size }
	end
	return { valid = true, cframe = cframe, frame = frame, size = size }
end

-- Cheap sanity check used by the server: is the claimed hit point actually on the part?
function Placement.hitIsPlausible(part: BasePart, position: Vector3): boolean
	local localPos = part.CFrame:PointToObjectSpace(position)
	local half = part.Size / 2 + Vector3.new(0.75, 0.75, 0.75)
	return math.abs(localPos.X) <= half.X and math.abs(localPos.Y) <= half.Y and math.abs(localPos.Z) <= half.Z
end

return Placement