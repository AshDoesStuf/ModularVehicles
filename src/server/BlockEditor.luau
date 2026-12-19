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

	Every function returns true, or false plus a reason to show the player.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Drivetrain = require(Shared.Drivetrain)
local Grid = require(Shared.Grid)
local Placement = require(Shared.Placement)

local Assembly = require(script.Parent.Assembly)

local BlockEditor = {}

local AXES = { "X", "Y", "Z" }
local FLUSH = 0.15 -- faces closer than this count as touching
local ACROSS = { X = { "Y", "Z" }, Y = { "X", "Z" }, Z = { "X", "Y" } } -- the two axes a turn swaps

-- A length rounded to whole grid cells and kept within the allowed block sizes
local function snapExtent(length: number): number
	local cell = Config.Build.Grid
	return math.clamp(math.round(length / cell) * cell, Config.Build.MinBlockSize, Config.Build.MaxBlockSize)
end

-- How much two intervals (centre + length each) overlap; zero or less when they don't
local function overlap(centreA: number, lengthA: number, centreB: number, lengthB: number): number
	return math.min(centreA + lengthA / 2, centreB + lengthB / 2)
		- math.max(centreA - lengthA / 2, centreB - lengthB / 2)
end

-- The face a block is stuck to: which axis it is on, and which way the block lies from what it is
-- stuck to (+1 or -1 along that axis). Picks the neighbour it shares the most face area with.
local function anchorFace(vehicle: Model, part: BasePart, centre: Vector3, size: Vector3): (string?, number?)
	local core = vehicle.PrimaryPart.CFrame
	local bestAxis, bestSign, bestArea = nil, nil, 0
	for _, other in Assembly.touching(vehicle, part) do
		if other ~= part then
			local otherCentre, otherSize = Grid.measure(core, other)
			for _, axis in AXES do
				local offset = centre[axis] - otherCentre[axis]
				local gap = math.abs(offset) - (size[axis] + otherSize[axis]) / 2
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

	if Placement.isBlocked(vehicle, newCFrame, size, part) then
		return false, "Something is in the way"
	end

	-- cut its welds first: moving a part that is still welded would drag the whole vehicle with it
	Assembly.cutWelds(vehicle, part)
	part.Size = size
	part.CFrame = newCFrame
	Assembly.weldToTouching(vehicle, part)

	if not Assembly.isConnected(vehicle) then
		Assembly.cutWelds(vehicle, part)
		part.Size = oldSize
		part.CFrame = oldCFrame
		Assembly.weldToTouching(vehicle, part)
		return false, "That would cut parts off"
	end

	Drivetrain.refresh(vehicle) -- the centre of mass moved
	return true
end

-- Changes a block's shape while keeping it stuck to the face it sits on
local function reshape(vehicle: Model, part: BasePart, centre: Vector3, size: Vector3, newSize: Vector3)
	local anchorAxis, anchorSign = anchorFace(vehicle, part, centre, size)
	local origin = -vehicle.PrimaryPart.Size / 2
	local newCentre = centre
	if anchorAxis then
		-- the contact plane stays put and the block grows away from it
		local plane = centre[anchorAxis] - anchorSign * size[anchorAxis] / 2
		newCentre = Grid.with(newCentre, anchorAxis, plane + anchorSign * newSize[anchorAxis] / 2)
	end
	-- along every other axis, put its edges back on the grid
	for _, axis in AXES do
		if axis ~= anchorAxis then
			newCentre = Grid.with(newCentre, axis, Grid.snap(newCentre[axis], newSize[axis], origin[axis]))
		end
	end
	return apply(vehicle, part, newCentre, newSize)
end

-- Drags one face of the block to `target` studs along `axis`; the opposite face stays where it is.
-- `sign` says which face: +1 is the one on the positive side of the axis.
function BlockEditor.resize(vehicle: Model, part: BasePart, axis: string, sign: number, target: number)
	local centre, size = Grid.measure(vehicle.PrimaryPart.CFrame, part)
	local extent = snapExtent(target)
	local change = extent - size[axis]
	if math.abs(change) < 1e-3 then
		return true
	end
	return apply(vehicle, part, Grid.with(centre, axis, centre[axis] + sign * change / 2), Grid.with(size, axis, extent))
end

-- Quarter turn about one of the core's axes (X across the vehicle, Y up, Z along it)
function BlockEditor.rotate(vehicle: Model, part: BasePart, axis: string)
	local centre, size = Grid.measure(vehicle.PrimaryPart.CFrame, part)
	local first, second = ACROSS[axis][1], ACROSS[axis][2]
	local newSize = Grid.with(Grid.with(size, first, size[second]), second, size[first])
	if newSize == size then
		return false, "It's the same shape that way round"
	end
	return reshape(vehicle, part, centre, size, newSize)
end

-- Scales every side by `factor` (rounded to whole grid cells, within Config.Build min / max)
function BlockEditor.scale(vehicle: Model, part: BasePart, factor: number)
	local centre, size = Grid.measure(vehicle.PrimaryPart.CFrame, part)
	local newSize = Vector3.new(snapExtent(size.X * factor), snapExtent(size.Y * factor), snapExtent(size.Z * factor))
	if newSize == size then
		return false, if factor > 1 then "Already as big as it goes" else "Already as small as it goes"
	end
	return reshape(vehicle, part, centre, size, newSize)
end

-- Slides a part `steps` grid cells along a core axis (sign is +1 or -1). Everything that is only
-- attached through it goes along. Put back exactly as it was if the move is blocked or would cut
-- parts off.
function BlockEditor.move(
	vehicle: Model,
	part: BasePart,
	axis: string,
	sign: number,
	steps: number?
): (boolean, string?)
	local core = vehicle.PrimaryPart.CFrame
	local group = Assembly.heldBy(vehicle, part)
	table.insert(group, 1, part)

	local delta = core:VectorToWorldSpace(Grid.with(Vector3.zero, axis, sign * (steps or 1) * Config.Build.Grid))
	local old = {}
	for i, member in group do
		old[i] = member.CFrame
		if Placement.isBlocked(vehicle, member.CFrame + delta, member.Size, group) then
			return false, "Something is in the way"
		end
	end

	-- cut every weld first: moving a part that is still welded would drag the whole vehicle with it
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
		for _, member in group do
			Assembly.weldToTouching(vehicle, member)
		end
		return false, "That would cut parts off"
	end

	Drivetrain.refresh(vehicle) -- the centre of mass moved
	return true
end

-- Moves a part so its centre ends up on `target` (core space, studs) along one axis, snapped to the
-- grid. If the full distance is blocked it settles for the furthest cell it can reach.
function BlockEditor.moveTo(vehicle: Model, part: BasePart, axis: string, target: number): (boolean, string?)
	local centre = Grid.measure(vehicle.PrimaryPart.CFrame, part)
	local steps = math.clamp(math.round((target - centre[axis]) / Config.Build.Grid), -32, 32)
	if steps == 0 then
		return true
	end
	local sign = math.sign(steps)
	local lastReason
	for n = math.abs(steps), 1, -1 do
		local ok, reason = BlockEditor.move(vehicle, part, axis, sign, n)
		if ok then
			return true
		end
		lastReason = reason
	end
	return false, lastReason
end

-- The block on the other side of the vehicle that mirrors this one, if there is one. Work this out
-- before editing, since it compares the two as they are now.
function BlockEditor.twinOf(vehicle: Model, part: BasePart): BasePart?
	local core = vehicle.PrimaryPart.CFrame
	local centre, size = Grid.measure(core, part)
	if math.abs(centre.X) < 0.05 then
		return nil -- on the centre line: it is its own twin
	end
	local wanted = Vector3.new(-centre.X, centre.Y, centre.Z)
	for _, other in vehicle:GetChildren() do
		if other ~= part and other:IsA("BasePart") and other:GetAttribute("Kind") == part:GetAttribute("Kind") then
			local otherCentre, otherSize = Grid.measure(core, other)
			if (otherCentre - wanted).Magnitude < 0.1 and (otherSize - size).Magnitude < 0.1 then
				return other
			end
		end
	end
	return nil
end

return BlockEditor