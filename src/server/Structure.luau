--[[
	Structure
	What holds a build together.

	A free build (`Virtual` attribute) has no core. Its PrimaryPart is an invisible "origin" that only
	gives the build grid its frame; it is welded to one real part, the HEART: the driver seat, else an
	RC receiver, else any part. A build made from a ready-made core uses that core as its heart.

	A build counts as a vehicle only if it has a driver seat or an RC receiver.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Grid = require(Shared.Grid)

local Structure = {}

local ORIGIN_WELD = "OriginWeld"

function Structure.isVirtual(vehicle: Model): boolean
	return vehicle:GetAttribute("Virtual") == true
end

function Structure.isVehicle(vehicle: Model): boolean
	if vehicle:FindFirstChild("DriverSeat") then
		return true
	end
	for _, child in vehicle:GetChildren() do
		if child:GetAttribute("Kind") == "rc" then
			return true
		end
	end
	return false
end

local function isPart(vehicle: Model, child: Instance): boolean
	return child:IsA("BasePart")
		and child:GetAttribute("Uid") ~= nil
		and not (Structure.isVirtual(vehicle) and child == vehicle.PrimaryPart)
end

-- Which parts hold which, by welds and joints. The origin's own weld doesn't count.
function Structure.links(vehicle: Model, skip: BasePart?): { [BasePart]: { BasePart } }
	local links: { [BasePart]: { BasePart } } = {}
	local origin = if Structure.isVirtual(vehicle) then vehicle.PrimaryPart else nil
	for _, descendant in vehicle:GetDescendants() do
		local a, b
		if descendant:IsA("WeldConstraint") then
			a, b = descendant.Part0, descendant.Part1
		elseif
			descendant:IsA("HingeConstraint")
			or descendant:IsA("PrismaticConstraint")
			or descendant:IsA("CylindricalConstraint")
		then
			-- a joint holds its arm on just as well as a weld does
			a = descendant.Attachment0 and descendant.Attachment0.Parent
			b = descendant.Attachment1 and descendant.Attachment1.Parent
		end
		if
			a
			and b
			and a ~= skip
			and b ~= skip
			and a ~= origin
			and b ~= origin
			and a:IsDescendantOf(vehicle)
			and b:IsDescendantOf(vehicle)
		then
			links[a] = links[a] or {}
			links[b] = links[b] or {}
			table.insert(links[a], b)
			table.insert(links[b], a)
		end
	end
	return links
end

-- Everything reachable from `start`
function Structure.reach(links: { [BasePart]: { BasePart } }, start: BasePart): { [BasePart]: boolean }
	local reached = { [start] = true }
	local queue = { start }
	local head = 1
	while head <= #queue do
		for _, neighbour in links[queue[head]] or {} do
			if not reached[neighbour] then
				reached[neighbour] = true
				table.insert(queue, neighbour)
			end
		end
		head += 1
	end
	return reached
end

-- The separate pieces of a build, biggest first
function Structure.pieces(vehicle: Model, skip: BasePart?): { { [BasePart]: boolean } }
	local links = Structure.links(vehicle, skip)
	local seen, pieces, sizes = {}, {}, {}
	for _, child in vehicle:GetChildren() do
		if child ~= skip and isPart(vehicle, child) and not seen[child] then
			local piece = Structure.reach(links, child :: BasePart)
			local size = 0
			for part in piece do
				seen[part] = true
				size += 1
			end
			sizes[piece] = size
			table.insert(pieces, piece)
		end
	end
	table.sort(pieces, function(a, b)
		return sizes[a] > sizes[b]
	end)
	return pieces
end

function Structure.heart(vehicle: Model): BasePart?
	if not Structure.isVirtual(vehicle) then
		return vehicle.PrimaryPart
	end
	local best, bestRank = nil, math.huge
	for _, child in vehicle:GetChildren() do
		if isPart(vehicle, child) then
			local kind = child:GetAttribute("Kind")
			local rank = if kind == "seat" then 0 elseif kind == "rc" then 1e6 elseif child:GetAttribute("Heart") then 2e6 else 3e6
			-- the origin must not hang off a swinging arm
			if (child:GetAttribute("Group") or 0) ~= 0 or kind == "hingehead" then
				rank += 1e7
			end
			rank += child:GetAttribute("Uid")
			if rank < bestRank then
				best, bestRank = child, rank
			end
		end
	end
	return best :: BasePart?
end

-- Welds the origin to the heart. Call after anything that changes a free build's parts.
function Structure.tie(vehicle: Model)
	local origin = vehicle.PrimaryPart
	if not Structure.isVirtual(vehicle) or not origin then
		return
	end
	local heart = Structure.heart(vehicle)
	for _, child in vehicle:GetChildren() do
		if child ~= heart and child:GetAttribute("Heart") then
			child:SetAttribute("Heart", nil)
		end
	end
	local weld = origin:FindFirstChild(ORIGIN_WELD) :: WeldConstraint?
	if weld and weld.Part1 == heart then
		return
	end
	if weld then
		weld:Destroy()
	end
	if heart then
		heart:SetAttribute("Heart", true)
		local joint = Instance.new("WeldConstraint")
		joint.Name = ORIGIN_WELD
		joint.Part0 = origin
		joint.Part1 = heart
		joint.Parent = origin
	end
end

-- The driver seat decides which way is forward: turns the origin (by quarter turns) to face with it.
-- With `centre` the origin also moves onto the seat (left / right and front / back, not up / down), so
-- the mirror planes run through it. Only for an anchored build.
function Structure.face(vehicle: Model, centre: boolean?)
	local origin = vehicle.PrimaryPart
	local seat = vehicle:FindFirstChild("DriverSeat") :: BasePart?
	if not Structure.isVirtual(vehicle) or not origin or not origin.Anchored or not seat then
		return
	end
	local look = origin.CFrame:VectorToObjectSpace(seat.CFrame.LookVector)
	local quarters = math.round(math.atan2(-look.X, -look.Z) / (math.pi / 2)) % 4
	if quarters == 0 and not centre then
		return
	end
	local weld = origin:FindFirstChild(ORIGIN_WELD)
	if weld then
		weld:Destroy() -- or turning the origin would turn the whole build
	end
	origin.CFrame *= CFrame.Angles(0, quarters * math.pi / 2, 0)
	local box = origin:GetAttribute("GridBox")
	if box and quarters % 2 == 1 then
		origin:SetAttribute("GridBox", Vector3.new(box.Z, box.Y, box.X))
	end
	if centre then
		local position, size = Grid.measure(origin.CFrame, seat)
		origin.CFrame *= CFrame.new(position.X, 0, position.Z)
		local current = origin:GetAttribute("GridBox") or size
		origin:SetAttribute("GridBox", Vector3.new(size.X, current.Y, size.Z)) -- keeps the grid lined up with the seat
	end

	-- blocks keep their own axes lined up with the build's (for resizing). Their welds come off while
	-- they are re-written and go back exactly as they were.
	local welds = {}
	for _, descendant in vehicle:GetDescendants() do
		if descendant:IsA("WeldConstraint") then
			table.insert(welds, { descendant.Part0, descendant.Part1, descendant.Parent })
			descendant:Destroy()
		end
	end
	for _, child in vehicle:GetChildren() do
		if child:GetAttribute("Kind") == "block" and Grid.isAligned(origin.CFrame, child.CFrame) then
			Grid.squareUp(origin.CFrame, child)
		end
	end
	for _, entry in welds do
		local joint = Instance.new("WeldConstraint")
		joint.Part0 = entry[1]
		joint.Part1 = entry[2]
		joint.Parent = entry[3]
	end
	Structure.tie(vehicle)
end

return Structure
