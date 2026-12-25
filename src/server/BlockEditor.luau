--[[
	BlockEditor
	Resizing, rotating and scaling blocks that are already on the vehicle.

	Blocks are plain boxes lined up with the core, so every edit is just "this block now occupies a
	different box": a new centre and size, worked out in the core's own space where the grid axes are
	X / Y / Z. Each edit is checked the way a placement is (nothing in the way, on the grid) and must
	leave every part still connected to the core. If it doesn't, everything is put back exactly as it
	was and the player is told why.

	Rotate and scale keep the block stuck to the face it is attached to and grow away from it, so a
	beam bolted onto a wall pivots about its base instead of sinking into the wall.

	Every edit takes the player's grid (a Grid.Snap, last argument; nil = the default): lengths round to
	its cell size, or are kept as they are when it is free (cell 0). With a "part" anchor a block's other
	edges stay on its own grid rather than being pulled onto the core's.

	Every function returns true, or false plus a reason to show the player.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Drivetrain = require(Shared.Drivetrain)
local Grid = require(Shared.Grid)
local Catalog = require(Shared.Catalog)
local Placement = require(Shared.Placement)
local Shapes = require(Shared.Shapes)
local Zones = require(Shared.Zones)

local Assembly = require(script.Parent.Assembly)

local BlockEditor = {}

local AXES = { "X", "Y", "Z" }
local FLUSH = 0.15 -- faces closer than this count as touching

local MAX_MOVE = 32 -- studs one move can cover

-- A length rounded to whole grid cells and kept within the allowed block sizes (free: just kept within)
local function snapExtent(length: number, cell: number): number
	local build = Config.Build
	if cell <= 0 then
		return math.clamp(math.round(length * 1000) / 1000, build.MinBlockSize, build.MaxBlockSize)
	end
	return math.clamp(math.round(length / cell) * cell, math.max(cell, build.MinBlockSize), build.MaxBlockSize)
end

-- How much two intervals (centre + length each) overlap; zero or less when they don't
local function overlap(centreA: number, lengthA: number, centreB: number, lengthB: number): number
	return math.min(centreA + lengthA / 2, centreB + lengthB / 2)
		- math.max(centreA - lengthA / 2, centreB - lengthB / 2)
end

-- The face a block is stuck to: which axis it is on, and which way the block lies from what it is
-- stuck to (+1 or -1 along that axis). Picks the neighbour it shares the most face area with.
local function anchorFace(
	vehicle: Model,
	part: BasePart,
	centre: Vector3,
	size: Vector3,
	ignore: { BasePart }?,
	reach: ((string, number) -> number)? -- how far the part really goes along an axis, if not to its box
): (string?, number?)
	local core = vehicle.PrimaryPart.CFrame
	local bestAxis, bestSign, bestArea = nil, nil, 0
	for _, other in Assembly.touching(vehicle, part) do
		if other ~= part and not (ignore and table.find(ignore, other)) then
			local otherCentre, otherSize = Grid.measure(core, other)
			for _, axis in AXES do
				local offset = centre[axis] - otherCentre[axis]
				local own = if reach then reach(axis, if offset >= 0 then -1 else 1) else size[axis] / 2
				local gap = math.abs(offset) - own - otherSize[axis] / 2
				if math.abs(gap) < FLUSH then
					local area = 1
					for _, across in AXES do
						if across ~= axis then
							local shared = overlap(centre[across], size[across], otherCentre[across], otherSize[across])
							area *= math.max(shared, 0)
						end
					end
					if area > bestArea then
						bestAxis, bestSign, bestArea = axis, if offset >= 0 then 1 else -1, area
					end
				end
			end
		end
	end
	return bestAxis, bestSign
end

-- Puts the block into a new box, or leaves it exactly as it was.
local function apply(vehicle: Model, part: BasePart, centre: Vector3, size: Vector3): (boolean, string?)
	local core = vehicle.PrimaryPart.CFrame
	local oldCFrame, oldSize = part.CFrame, part.Size
	local newCFrame = CFrame.new(core:PointToWorldSpace(centre)) * core.Rotation

	if not Zones.fits(vehicle:GetAttribute("OwnerId") or 0, newCFrame, size) then
		return false, "Outside your build zone"
	end
	if Placement.isBlocked(vehicle, newCFrame, size, part) then
		return false, "Something is in the way"
	end

	-- cut its welds first: moving a part that is still welded would drag the whole vehicle with it
	local welds = Assembly.saveWelds(vehicle, { part })
	Assembly.cutWelds(vehicle, part)
	part.Size = size
	part.CFrame = newCFrame
	Assembly.weldToTouching(vehicle, part)

	if not Assembly.isConnected(vehicle) then
		Assembly.cutWelds(vehicle, part)
		part.Size = oldSize
		part.CFrame = oldCFrame
		Assembly.restoreWelds(vehicle, welds)
		return false, "That would cut parts off"
	end

	Drivetrain.refresh(vehicle) -- the centre of mass moved
	return true
end

-- Changes a block's shape while keeping it stuck to the face it sits on
local function reshape(
	vehicle: Model,
	part: BasePart,
	centre: Vector3,
	size: Vector3,
	newSize: Vector3,
	snap: Grid.Snap
)
	local anchorAxis, anchorSign = anchorFace(vehicle, part, centre, size)
	local origin = -(vehicle.PrimaryPart:GetAttribute("GridBox") or vehicle.PrimaryPart.Size) / 2
	local newCentre = centre
	if anchorAxis then
		-- the contact plane stays put and the block grows away from it
		local plane = centre[anchorAxis] - anchorSign * size[anchorAxis] / 2
		newCentre = Grid.with(newCentre, anchorAxis, plane + anchorSign * newSize[anchorAxis] / 2)
	end
	-- along every other axis, put its edges back on the grid (free: leave it where it is)
	for _, axis in AXES do
		if axis ~= anchorAxis and snap.cell > 0 then
			-- with a part anchor the block keeps the grid its own edges were on, so it isn't pulled onto the core's
			local start = origin[axis]
			if snap.anchor == "part" and Grid.isWhole(size[axis], snap.cell) then
				start = centre[axis] - size[axis] / 2
			end
			newCentre = Grid.with(newCentre, axis, Grid.snap(newCentre[axis], newSize[axis], start, snap.cell))
		end
	end
	return apply(vehicle, part, newCentre, newSize)
end

-- Drags one face of the block to `target` studs along `axis`; the opposite face stays where it is.
-- `sign` says which face: +1 is the one on the positive side of the axis.
function BlockEditor.resize(
	vehicle: Model,
	part: BasePart,
	axis: string,
	sign: number,
	target: number,
	snap: Grid.Snap?
)
	if not Grid.isAligned(vehicle.PrimaryPart.CFrame, part.CFrame) then
		return false, "Turn it square before resizing"
	end
	local centre, size = Grid.measure(vehicle.PrimaryPart.CFrame, part)
	local extent = snapExtent(target, (snap or Grid.default()).cell)
	local def = Catalog.Items[part:GetAttribute("ItemId")]
	if def and def.Stretch then
		-- only the long way: the 2 x 2 cross-section is fixed (the shortest length is still longer than 2)
		if size[axis] <= 2.5 then
			return false, "Only its length can change"
		end
		extent = Shapes.stretched(def.Stretch, target)
	end
	local change = extent - size[axis]
	if math.abs(change) < 1e-3 then
		return true
	end
	return apply(vehicle, part, Grid.with(centre, axis, centre[axis] + sign * change / 2), Grid.with(size, axis, extent))
end

local AXIS_VECTOR = { X = Vector3.xAxis, Y = Vector3.yAxis, Z = Vector3.zAxis }

local SNAP_ANGLE = 20 -- degrees: a slanted face this close to flat on a surface is pulled onto it
local SNAP_RANGE = 3 -- studs: how far from the face that surface may be

-- If turning a shape has brought a slanted face nearly flat against something, returns the CFrame with
-- that face flush on it. Only when the turn brought it closer, so you can always turn away again.
local function snapSlope(vehicle: Model, def: any, old: CFrame, new: CFrame, group: { BasePart }): CFrame?
	local core = vehicle.PrimaryPart.CFrame
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local others = {}
	for _, child in vehicle:GetChildren() do
		if child:IsA("BasePart") and not table.find(group, child) then
			table.insert(others, child)
		end
	end
	params.FilterDescendantsInstances = others

	local best, bestDistance = nil, math.huge
	for _, slope in if def.NoBrace then {} else def.Slopes do
		local normal = new:VectorToWorldSpace(slope.Unit)
		local _, unit = Grid.dominant(core:VectorToObjectSpace(normal))
		local target = core:VectorToWorldSpace(unit)
		local off = math.acos(math.clamp(normal:Dot(target), -1, 1))
		local before = math.acos(math.clamp(old:VectorToWorldSpace(slope.Unit):Dot(target), -1, 1))
		if off > math.rad(SNAP_ANGLE) or off > before - 0.001 then
			continue
		end

		local axis = normal:Cross(target)
		local level = if axis.Magnitude > 1e-4 then CFrame.fromAxisAngle(axis.Unit, off) * new.Rotation else new.Rotation
		level += new.Position
		local _, middle = Shapes.face(def, slope)
		local point = level:PointToWorldSpace(middle)
		local hit = workspace:Raycast(point - target * SNAP_RANGE, target * SNAP_RANGE * 2, params)
		if hit and hit.Normal:Dot(target) < -0.99 then
			local move = (hit.Position - point):Dot(target)
			if math.abs(move) < bestDistance then
				best, bestDistance = level + target * move, math.abs(move)
			end
		end
	end
	return best
end

-- Turns any placed part by `degrees` about one of the core's axes (X across the vehicle, Y up, Z along
-- it). The face it is stuck to stays on the same plane. Anything only held on through it (including a
-- joint's head and arm) turns with it as one rigid piece.
function BlockEditor.rotate(vehicle: Model, part: BasePart, axis: string, degrees: number, snap: Grid.Snap?): (boolean, string?)
	local settings = snap or Grid.default()
	local core = vehicle.PrimaryPart.CFrame
	local centre, size = Grid.measure(core, part)

	local group = Assembly.heldBy(vehicle, part)
	table.insert(group, 1, part)
	local def = if part:GetAttribute("Kind") == "shape" then Catalog.Items[part:GetAttribute("ItemId")] else nil
	if def and def.Stretch then
		def = nil -- a plain box, and no longer the Catalog's size once stretched
	end
	-- how far the part, turned like `rotation`, really goes from its centre along a core axis
	local function reachOf(rotation: CFrame, along: string, sign: number): number
		local relative = core:ToObjectSpace(rotation)
		if def then
			return Shapes.reach(def, relative.Rotation, AXIS_VECTOR[along] * sign)
		end
		return Grid.reach(relative, part.Size, along)
	end
	local anchorAxis, anchorSign = anchorFace(vehicle, part, centre, size, group, function(along, sign)
		return reachOf(part.CFrame, along, sign)
	end)

	local turn = CFrame.fromAxisAngle(core:VectorToWorldSpace(AXIS_VECTOR[axis]), math.rad(degrees))
	local turned = CFrame.new(part.Position) * turn * part.CFrame.Rotation

	-- how big it is along the core's axes once turned
	local relative = core:ToObjectSpace(turned)
	local newSize = Vector3.new(
		Grid.reach(relative, part.Size, "X") * 2,
		Grid.reach(relative, part.Size, "Y") * 2,
		Grid.reach(relative, part.Size, "Z") * 2
	)

	local newCentre = centre
	if anchorAxis then
		local plane = centre[anchorAxis] - anchorSign * reachOf(part.CFrame, anchorAxis, -anchorSign)
		newCentre = Grid.with(newCentre, anchorAxis, plane + anchorSign * reachOf(turned, anchorAxis, -anchorSign))
	end
	local isBlock = part:GetAttribute("Kind") == "block"
	local aligned = Grid.isAligned(core, turned)
	if isBlock and aligned and settings.cell > 0 then
		local origin = -(vehicle.PrimaryPart:GetAttribute("GridBox") or vehicle.PrimaryPart.Size) / 2
		for _, other in AXES do
			if other ~= anchorAxis then
				local start = origin[other]
				if settings.anchor == "part" and Grid.isWhole(size[other], settings.cell) then
					start = centre[other] - size[other] / 2
				end
				newCentre = Grid.with(newCentre, other, Grid.snap(newCentre[other], newSize[other], start, settings.cell))
			end
		end
	end

	local target = turned.Rotation + core:PointToWorldSpace(newCentre)
	if def then
		target = snapSlope(vehicle, def, part.CFrame, target, group) or target
	end
	local delta = target * part.CFrame:Inverse()

	local oldCFrames, oldSize = {}, part.Size
	for i, member in group do
		oldCFrames[i] = member.CFrame
		if not Zones.fits(vehicle:GetAttribute("OwnerId") or 0, delta * member.CFrame, member.Size) then
			return false, "Outside your build zone"
		end
		if Placement.isBlocked(vehicle, delta * member.CFrame, member.Size, group) then
			return false, "Something is in the way"
		end
	end

	local function reweld(place: () -> ())
		for _, member in group do
			Assembly.cutWelds(vehicle, member)
		end
		place()
		for _, member in group do
			Assembly.weldToTouching(vehicle, member)
		end
	end

	local welds = Assembly.saveWelds(vehicle, group)
	reweld(function()
		for i, member in group do
			member.CFrame = delta * oldCFrames[i]
		end
		if isBlock and aligned then
			Grid.squareUp(core, part) -- keeps the resize handles lined up with the vehicle
		end
	end)

	if not Assembly.isConnected(vehicle) then
		for _, member in group do
			Assembly.cutWelds(vehicle, member)
		end
		part.Size = oldSize
		for i, member in group do
			member.CFrame = oldCFrames[i]
		end
		Assembly.restoreWelds(vehicle, welds)
		return false, "That would cut parts off"
	end

	for _, member in group do
		if member:GetAttribute("Kind") == "wheel" then
			Drivetrain.setupRollSign(vehicle, member)
		end
	end
	Drivetrain.refresh(vehicle)
	return true
end

-- Scales every side by `factor` (rounded to whole grid cells unless the grid is free, within Config.Build min / max)
function BlockEditor.scale(vehicle: Model, part: BasePart, factor: number, snap: Grid.Snap?)
	local settings = snap or Grid.default()
	if not Grid.isAligned(vehicle.PrimaryPart.CFrame, part.CFrame) then
		return false, "Turn it square before scaling"
	end
	local centre, size = Grid.measure(vehicle.PrimaryPart.CFrame, part)
	local cell = settings.cell
	local newSize = Vector3.new(snapExtent(size.X * factor, cell), snapExtent(size.Y * factor, cell), snapExtent(size.Z * factor, cell))
	if newSize == size then
		return false, if factor > 1 then "Already as big as it goes" else "Already as small as it goes"
	end
	return reshape(vehicle, part, centre, size, newSize, settings)
end

-- Slides a part `distance` studs along a core axis. Everything that is only attached through it goes
-- along. Put back exactly as it was if the move is blocked or would cut parts off.
-- `others` are more parts to take along (a selection moves as one).
function BlockEditor.shift(
	vehicle: Model,
	part: BasePart,
	axis: string,
	distance: number,
	others: { BasePart }?
): (boolean, string?)
	local core = vehicle.PrimaryPart.CFrame
	local group, inGroup = {}, {}
	local function add(member: BasePart)
		if not inGroup[member] then
			inGroup[member] = true
			table.insert(group, member)
		end
	end
	local roots = { part }
	for _, other in others or {} do
		table.insert(roots, other)
	end
	for _, root in roots do
		-- a part already in the group was held by an earlier one, and so is everything it holds
		if not inGroup[root] then
			add(root)
			for _, held in Assembly.heldBy(vehicle, root) do
				add(held)
			end
		end
	end

	local delta = core:VectorToWorldSpace(Grid.with(Vector3.zero, axis, distance))
	local old = {}
	for i, member in group do
		old[i] = member.CFrame
		if not Zones.fits(vehicle:GetAttribute("OwnerId") or 0, member.CFrame + delta, member.Size) then
			return false, "Outside your build zone"
		end
		if Placement.isBlocked(vehicle, member.CFrame + delta, member.Size, group) then
			return false, "Something is in the way"
		end
	end

	-- cut every weld first: moving a part that is still welded would drag the whole vehicle with it
	local welds = Assembly.saveWelds(vehicle, group)
	for _, member in group do
		Assembly.cutWelds(vehicle, member)
	end
	for i, member in group do
		member.CFrame = old[i] + delta
	end
	for _, member in group do
		Assembly.weldToTouching(vehicle, member)
	end

	if not Assembly.isConnected(vehicle) then
		for _, member in group do
			Assembly.cutWelds(vehicle, member)
		end
		for i, member in group do
			member.CFrame = old[i]
		end
		Assembly.restoreWelds(vehicle, welds)
		return false, "That would cut parts off"
	end

	Drivetrain.refresh(vehicle) -- the centre of mass moved
	return true
end

-- Slides a part `steps` grid cells along a core axis (sign is +1 or -1). A free grid steps by the
-- finest grid size.
function BlockEditor.move(
	vehicle: Model,
	part: BasePart,
	axis: string,
	sign: number,
	steps: number?,
	snap: Grid.Snap?,
	others: { BasePart }?
): (boolean, string?)
	return BlockEditor.shift(vehicle, part, axis, sign * (steps or 1) * Grid.step(snap), others)
end

-- Moves a part so its centre ends up on `target` (core space, studs) along one axis, snapped to the
-- grid. If the full distance is blocked it settles for the furthest cell it can reach. With a free
-- grid it goes exactly there, or not at all.
function BlockEditor.moveTo(
	vehicle: Model,
	part: BasePart,
	axis: string,
	target: number,
	snap: Grid.Snap?,
	others: { BasePart }?
): (boolean, string?)
	local settings = snap or Grid.default()
	local centre = Grid.measure(vehicle.PrimaryPart.CFrame, part)
	if settings.cell <= 0 then
		local distance = math.clamp(target - centre[axis], -MAX_MOVE, MAX_MOVE)
		if math.abs(distance) < 1e-3 then
			return true
		end
		return BlockEditor.shift(vehicle, part, axis, distance, others)
	end
	local steps = math.clamp(math.round((target - centre[axis]) / settings.cell), -MAX_MOVE / settings.cell, MAX_MOVE / settings.cell)
	if steps == 0 then
		return true
	end
	local sign = math.sign(steps)
	local lastReason
	-- halve the distance on each failure: a handful of tries, and the next drag message carries on
	local n = math.floor(math.abs(steps))
	while n >= 1 do
		local ok, reason = BlockEditor.move(vehicle, part, axis, sign, n, settings, others)
		if ok then
			return true
		end
		lastReason = reason
		n = math.floor(n / 2)
	end
	return false, lastReason
end

return BlockEditor