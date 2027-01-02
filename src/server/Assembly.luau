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
local Shapes = require(Shared.Shapes)
local Catalog = require(Shared.Catalog)
local ModuleFactory = require(Shared.ModuleFactory)
local Placement = require(Shared.Placement)

local Hinges = require(script.Parent.Hinges)
local ModuleSetup = require(script.Parent.ModuleSetup)
local Structure = require(script.Parent.Structure)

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

function Assembly.hasLoader(vehicle: Model): boolean
	for _, child in vehicle:GetChildren() do
		if child:GetAttribute("Kind") == "loader" then
			return true
		end
	end
	return false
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

type SavedWeld = { BasePart | Instance }

-- The welds on any of these parts, so a rejected edit can put back exactly what was there
function Assembly.saveWelds(vehicle: Model, parts: { BasePart }): { SavedWeld }
	local saved = {}
	for _, weld in vehicle:GetDescendants() do
		-- the origin's weld is Structure.tie's job
		if weld:IsA("WeldConstraint") and weld.Name ~= "OriginWeld" then
			if table.find(parts, weld.Part0) or table.find(parts, weld.Part1) then
				table.insert(saved, { weld.Part0, weld.Part1, weld.Parent })
			end
		end
	end
	return saved
end

-- Call with the parts back where they were and their welds cut
function Assembly.restoreWelds(vehicle: Model, saved: { SavedWeld })
	for _, entry in saved do
		local joint = Instance.new("WeldConstraint")
		joint.Part0 = entry[1]
		joint.Part1 = entry[2]
		joint.Parent = entry[3]
	end
	Structure.tie(vehicle)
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
	Structure.tie(vehicle)
	return count
end

-- Creates a part, positions it and welds it to everything it touches.
local function attach(vehicle: Model, itemId: string, cframe: CFrame, host: BasePart?, materialId: string?, paint: string?): BasePart
	local part = ModuleFactory.create(itemId, false, materialId, paint)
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
	local group = if host then groupOf(host) else 0
	part:SetAttribute("Group", group)
	part.CollisionGroup = if group ~= 0 then Config.Collision.Arm else Config.Collision.Body

	part.Parent = vehicle
	if Assembly.weldToTouching(vehicle, part) == 0 and host then
		weld(part, host)
	end

	CollectionService:AddTag(part, Config.Tags.Module)
	ModuleSetup.setup(vehicle, part)
	if Hinges.isJoint(itemId) then
		Hinges.create(vehicle, part, takeUid(vehicle))
	end
	return part
end

-- One end of a two-click pair (see shared/Links), where Placement.resolve put it
function Assembly.paired(vehicle: Model, itemId: string, result: any, pair: number)
	local part = attach(vehicle, itemId, result.cframe, result.host)
	part:SetAttribute("Pair", pair)
end

-- A part stretched between two others (a brace). Welded to both, and to anything else it touches.
function Assembly.span(vehicle: Model, itemId: string, cframe: CFrame, size: Vector3, first: BasePart, second: BasePart)
	local part = ModuleFactory.create(itemId, false)
	part.Size = size
	part.CFrame = cframe
	part:SetAttribute("Uid", takeUid(vehicle))
	local group = groupOf(first)
	part:SetAttribute("Group", group)
	part.CollisionGroup = if group ~= 0 then Config.Collision.Arm else Config.Collision.Body
	part.Parent = vehicle
	Assembly.weldToTouching(vehicle, part)
	for _, host in { first, second } do
		weld(part, host)
	end
	CollectionService:AddTag(part, Config.Tags.Module)
	ModuleSetup.setup(vehicle, part)
end

-- The part everything of a group is ultimately held by: the core for the main body, otherwise the
-- head of the joint that makes that arm
local function groupRoot(vehicle: Model, group: number): BasePart?
	if group == 0 then
		return Structure.heart(vehicle)
	end
	for _, child in vehicle:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("Kind") == "hingehead" and child:GetAttribute("Uid") == group then
			return child
		end
	end
	return nil
end

-- Attributes that belong to the vehicle rather than to the saved part (see restore)
local NOT_RESTORED = { Uid = true, Group = true, Kind = true, ItemId = true, Health = true, MaxHealth = true, Heart = true }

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
	local part = ModuleFactory.create(itemId, false, attributes.MaterialId, attributes.Paint)
	part.CFrame = cframe
	local kind = part:GetAttribute("Kind")
	local def = Catalog.Items[itemId]
	if size and def.Stretch then
		local axis = Shapes.longAxis(size)
		local length = Shapes.stretched(def.Stretch, (size :: any)[axis])
		part.Size = if axis == "X" then Vector3.new(length, 2, 2)
			elseif axis == "Y" then Vector3.new(2, length, 2)
			else Vector3.new(2, 2, length)
	elseif size and def.TwoPoint and def.TwoPoint.Span then
		local spec = def.TwoPoint
		part.Size = Vector3.new(spec.Thickness, spec.Thickness, math.clamp(size.Z, spec.MinLength, spec.MaxLength))
	elseif size and kind == "block" then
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
		if root and root ~= part then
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

-- The first part of a free build: it goes exactly where Placement.resolveStart put it
function Assembly.first(vehicle: Model, itemId: string, cframe: CFrame, materialId: string?, paint: string?)
	attach(vehicle, itemId, cframe, nil, materialId, paint)
	if itemId == "driver_seat" then
		Structure.face(vehicle, true)
	end
	Drivetrain.refresh(vehicle)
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
	materialId: string?,
	paint: string?
): (boolean, string?)
	local result = Placement.resolve(vehicle, itemId, hitPart, position, normal, turns, snap)
	if not result.valid then
		return false, result.reason
	end
	if Assembly.countParts(vehicle) + 1 > Config.Build.MaxPartsPerVehicle then
		return false, "Part limit reached"
	end

	if itemId == "driver_seat" and vehicle:FindFirstChild("DriverSeat") then
		return false, "Only one driver seat per vehicle"
	end
	if itemId == "loader" and Assembly.hasLoader(vehicle) then
		return false, "Only one Loader per vehicle"
	end

	attach(vehicle, itemId, result.cframe, result.host, materialId, paint)
	if itemId == "driver_seat" then
		Structure.face(vehicle, true) -- the seat sets forward and the mirror planes as soon as it is placed
	end
	Drivetrain.refresh(vehicle)
	return true
end

-- Every part still held: what can be reached from the heart. With `skip` taken out, a free build
-- whose heart is that very part keeps its biggest piece instead.
local function connectedToCore(vehicle: Model, skip: BasePart?): { [BasePart]: boolean }
	local heart = Structure.heart(vehicle)
	if not heart then
		return {}
	end
	if heart == skip then
		return Structure.pieces(vehicle, skip)[1] or {}
	end
	return Structure.reach(Structure.links(vehicle, skip), heart)
end

-- True when every part of the vehicle can still be reached from the core through welds
function Assembly.isConnected(vehicle: Model): boolean
	local reached = connectedToCore(vehicle)
	for _, child in vehicle:GetChildren() do
		if (child:GetAttribute("Uid") or 0) > 0 and child:IsA("BasePart") and not reached[child] then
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
		if child ~= part and child:IsA("BasePart") and (child:GetAttribute("Uid") or 0) > 0 and not reached[child] then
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
		if child:IsA("BasePart") and (child:GetAttribute("Uid") or 0) > 0 and not reached[child] then
			table.insert(loose, child)
		end
	end
	return loose
end

-- Removes a part (and a joint's head with it). Nothing else is deleted: what was only attached through
-- it is left for Builds.split to turn into builds of their own.
function Assembly.remove(vehicle: Model, part: BasePart)
	local head = Hinges.headOf(part)
	Assembly.cutWelds(vehicle, part)
	part:Destroy()

	if head then
		-- the arm that hung off the head is ordinary parts again
		local uid = head:GetAttribute("Uid")
		Assembly.cutWelds(vehicle, head)
		head:Destroy()
		local arm = {}
		for _, child in vehicle:GetChildren() do
			if child:IsA("BasePart") and child:GetAttribute("Group") == uid then
				child:SetAttribute("Group", 0)
				child.CollisionGroup = Config.Collision.Body
				child.Anchored = false
				table.insert(arm, child)
			end
		end
		for _, child in arm do
			Assembly.weldToTouching(vehicle, child)
		end
	end
	Structure.tie(vehicle)
	Drivetrain.refresh(vehicle)
end

return Assembly