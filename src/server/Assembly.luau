--[[
	Assembly
	The server-side "how do I actually add / remove a part" logic, with no remote or player
	handling in it. BuildService validates requests and then calls into this.

	A new part is welded to every part it touches (not just the one it was aimed at), so the
	structure is a web, not a tree. Taking a part out therefore only drops what that part was
	really holding up: anything still connected to the core through another route stays.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Drivetrain = require(Shared.Drivetrain)
local Grid = require(Shared.Grid)
local ModuleFactory = require(Shared.ModuleFactory)
local Placement = require(Shared.Placement)

local Hinges = require(script.Parent.Hinges)
local ModuleSetup = require(script.Parent.ModuleSetup)

local Assembly = {}

local function takeUid(vehicle: Model): number
	local uid = vehicle:GetAttribute("NextUid")
	vehicle:SetAttribute("NextUid", uid + 1)
	return uid
end

-- Number of player-placed parts (everything except the core and seat)
function Assembly.countParts(vehicle: Model): number
	local count = 0
	for _, child in vehicle:GetChildren() do
		if (child:GetAttribute("Uid") or 0) > 1 then
			count += 1
		end
	end
	return count
end

-- Vehicle parts that touch the given part (its box made a hair bigger, so flush faces count).
-- The part itself is in the list if it is already on the vehicle.
local function touching(vehicle: Model, part: BasePart): { BasePart }
	local margin = Config.Build.TouchMargin * 2
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { vehicle }
	return workspace:GetPartBoundsInBox(part.CFrame, part.Size + Vector3.new(margin, margin, margin), params)
end

Assembly.touching = touching

local function weld(part: BasePart, other: BasePart)
	local joint = Instance.new("WeldConstraint")
	joint.Part0 = part
	joint.Part1 = other
	joint.Parent = part
end

-- Deletes every weld that has this part on either end
function Assembly.cutWelds(vehicle: Model, part: BasePart)
	for _, descendant in vehicle:GetDescendants() do
		if descendant:IsA("WeldConstraint") and (descendant.Part0 == part or descendant.Part1 == part) then
			descendant:Destroy()
		end
	end
end

-- Which rigid group a part belongs to: 0 is the main body, anything else is the arm that hangs off
-- one hinge head (see Hinges). Only parts of the same group are ever welded together.
local function groupOf(part: BasePart): number
	return part:GetAttribute("Group") or 0
end

-- Welds a part (already in the vehicle) to every part of its own group that it touches. Returns how
-- many welds it made.
function Assembly.weldToTouching(vehicle: Model, part: BasePart): number
	local count = 0
	local group = groupOf(part)
	for _, neighbour in touching(vehicle, part) do
		if neighbour ~= part and groupOf(neighbour) == group then
			weld(part, neighbour)
			count += 1
		end
	end
	return count
end

-- Creates a part, positions it and welds it to everything it touches.
local function attach(vehicle: Model, itemId: string, cframe: CFrame, host: BasePart, materialId: string?): BasePart
	local part = ModuleFactory.create(itemId, false, materialId)
	part.CFrame = cframe
	if part:GetAttribute("Kind") == "block" then
		-- blocks always use the core's axes, so resizing and the edit handles line up with the vehicle
		Grid.squareUp(vehicle.PrimaryPart.CFrame, part)
	end
	part:SetAttribute("Uid", takeUid(vehicle))
	if part:GetAttribute("Kind") == "passenger" then
		part.Disabled = true -- parts are only placed while building, and seats don't work then (see VehicleService)
	end

	-- a part joins the group of whatever it was built on (see Hinges)
	local group = groupOf(host)
	part:SetAttribute("Group", group)
	part.CollisionGroup = if group ~= 0 then Config.Collision.Arm else Config.Collision.Body

	part.Parent = vehicle
	if Assembly.weldToTouching(vehicle, part) == 0 then
		weld(part, host)
	end

	CollectionService:AddTag(part, Config.Tags.Module)
	ModuleSetup.setup(vehicle, part)
	if Hinges.isJoint(itemId) then
		Hinges.create(vehicle, part, takeUid(vehicle))
	end
	return part
end

-- The part everything of a group is ultimately held by: the core for the main body, otherwise the
-- head of the joint that makes that arm
local function groupRoot(vehicle: Model, group: number): BasePart?
	if group == 0 then
		return vehicle.PrimaryPart
	end
	for _, child in vehicle:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("Kind") == "hingehead" and child:GetAttribute("Uid") == group then
			return child
		end
	end
	return nil
end

-- Attributes that belong to the vehicle rather than to the saved part (see restore)
local NOT_RESTORED = { Uid = true, Group = true, Kind = true, ItemId = true, Health = true, MaxHealth = true }

local function restoreAttributes(part: BasePart, attributes: { [string]: any }, only: { string }?)
	for name, value in attributes do
		local plain = typeof(value) == "number" or typeof(value) == "string" or typeof(value) == "boolean"
		if type(name) == "string" and not NOT_RESTORED[name] and plain then
			if not only or table.find(only, name) then
				part:SetAttribute(name, value)
			end
		end
	end
end

-- Rebuilds a part from a saved blueprint (see Blueprint): the same steps as attach, but the position,
-- size, settings and group are given instead of worked out from where the player aimed.
--   size        only used for blocks
--   attributes  the saved settings (Channel, Thrust, ...), copied over what the Catalog gave the part
--   group       0 = the main body, otherwise the Uid of the joint head whose arm it is on
-- Returns the part, and the head that was made for it when it is a joint.
function Assembly.restore(
	vehicle: Model,
	itemId: string,
	cframe: CFrame,
	size: Vector3?,
	attributes: { [string]: any },
	group: number
): (BasePart, BasePart?)
	local part = ModuleFactory.create(itemId, false, attributes.MaterialId)
	part.CFrame = cframe
	local kind = part:GetAttribute("Kind")
	if size and kind == "block" then
		part.Size = size
	end
	-- before the part exists on the vehicle, so a joint is built from the saved limits and friction
	restoreAttributes(part, attributes)

	part:SetAttribute("Uid", takeUid(vehicle))
	if kind == "passenger" then
		part.Disabled = true
	end
	part:SetAttribute("Group", group)
	part.CollisionGroup = if group ~= 0 then Config.Collision.Arm else Config.Collision.Body

	part.Parent = vehicle
	if Assembly.weldToTouching(vehicle, part) == 0 then
		local root = groupRoot(vehicle, group)
		if root then
			weld(part, root)
		end
	end

	CollectionService:AddTag(part, Config.Tags.Module)
	ModuleSetup.setup(vehicle, part)
	if kind == "wheel" then
		-- setting a wheel up works its flags out again; what was saved (a hand-set Driven / Steers) wins
		restoreAttributes(part, attributes, { "Driven", "Steers", "Manual", "RollSign" })
	end

	local head
	if Hinges.isJoint(itemId) then
		head = Hinges.create(vehicle, part, takeUid(vehicle))
	end
	return part, head
end

-- Places one item where the player aimed. Returns true, or false plus a reason to show them.
function Assembly.place(
	vehicle: Model,
	itemId: string,
	hitPart: BasePart,
	position: Vector3,
	normal: Vector3,
	turns: number?,
	snap: Grid.Snap?,
	materialId: string?
): (boolean, string?)
	local result = Placement.resolve(vehicle, itemId, hitPart, position, normal, turns, snap)
	if not result.valid then
		return false, result.reason
	end
	if Assembly.countParts(vehicle) + 1 > Config.Build.MaxPartsPerVehicle then
		return false, "Part limit reached"
	end

	attach(vehicle, itemId, result.cframe, result.host, materialId)
	Drivetrain.refresh(vehicle)
	return true
end

-- Every part reachable from the core by following welds
local function connectedToCore(vehicle: Model, skip: BasePart?): { [BasePart]: boolean }
	local links: { [BasePart]: { BasePart } } = {}
	local function link(a: BasePart, b: BasePart)
		links[a] = links[a] or {}
		links[b] = links[b] or {}
		table.insert(links[a], b)
		table.insert(links[b], a)
	end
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
		if a and b and a ~= skip and b ~= skip and a:IsDescendantOf(vehicle) and b:IsDescendantOf(vehicle) then
			link(a, b)
		end
	end

	local reached: { [BasePart]: boolean } = {}
	local core = vehicle.PrimaryPart
	if not core then
		return reached
	end
	reached[core] = true
	local queue = { core }
	local head = 1
	while head <= #queue do
		local current = queue[head]
		head += 1
		for _, neighbour in links[current] or {} do
			if not reached[neighbour] then
				reached[neighbour] = true
				table.insert(queue, neighbour)
			end
		end
	end
	return reached
end

-- True when every part of the vehicle can still be reached from the core through welds
function Assembly.isConnected(vehicle: Model): boolean
	local reached = connectedToCore(vehicle)
	for _, child in vehicle:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("Uid") ~= nil and not reached[child] then
			return false
		end
	end
	return true
end

-- Parts that are only attached to the vehicle through `part` (they would come loose without it)
function Assembly.heldBy(vehicle: Model, part: BasePart): { BasePart }
	local reached = connectedToCore(vehicle, part)
	local held = {}
	for _, child in vehicle:GetChildren() do
		if child ~= part and child:IsA("BasePart") and child:GetAttribute("Uid") ~= nil and not reached[child] then
			table.insert(held, child)
		end
	end
	return held
end

-- Snaps every weld a part has, without destroying anything. Returns the parts that are no longer
-- attached to the core: the part itself, plus whatever was only attached through it. (Damage turns
-- them into debris.)
function Assembly.snap(vehicle: Model, part: BasePart): { BasePart }
	Assembly.cutWelds(vehicle, part)
	local reached = connectedToCore(vehicle)
	local loose = {}
	for _, child in vehicle:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("Uid") ~= nil and not reached[child] then
			table.insert(loose, child)
		end
	end
	return loose
end

-- Removes a part. Anything that was only attached through it comes loose and is removed too.
-- Returns how many other parts went with it.
function Assembly.remove(vehicle: Model, part: BasePart): number
	local head = Hinges.headOf(part) -- a joint's head goes with its base, and isn't counted as a loose part
	Assembly.cutWelds(vehicle, part)
	part:Destroy()

	local reached = connectedToCore(vehicle)
	local lost = 0
	for _, child in vehicle:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("Uid") ~= nil and not reached[child] then
			child:Destroy()
			if child ~= head then
				lost += 1
			end
		end
	end
	Drivetrain.refresh(vehicle)
	return lost
end

return Assembly