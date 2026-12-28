--[[
	Blueprint
	Turns a vehicle into plain data and back, so it can be saved and built again later.

	A blueprint is a table of numbers, strings and booleans (so a DataStore takes it as it is):
	  { v = 1, body = "chassis", seat = true, drivetrain = "AWD", parts = { <part>, ... } }
	with one entry per placed part, in the order they were placed:
	  { id = "wheel", uid = 7, group = 0, cf = { 12 numbers }, size = { x, y, z },
	    attrs = { Channel = 2, ... }, head = 8 }
	  id      the Catalog item
	  uid     the part's Uid on the vehicle it was saved from
	  group   0 for the main body, otherwise the Uid of the joint head whose arm the part is on
	  cf      the part's CFrame relative to the core, as CFrame:GetComponents()
	  size    only read back for blocks and stretchable items (the only parts that can be resized)
	  attrs   the part's settings: every plain attribute except the ones the vehicle works out itself
	  head    for a joint: the Uid of the head it was given, so the parts on its arm can find it again

	Uids are handed out fresh when a blueprint is built, so `group` and `head` are only ever used to
	match the parts of an arm up with their joint.

	serialize needs the vehicle in build mode: that is when every arm is at rest and every part sits
	where it was placed. restore expects a brand new vehicle that is still in build mode too.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local Drivetrain = require(Shared.Drivetrain)

local Assembly = require(script.Parent.Assembly)
local Hinges = require(script.Parent.Hinges)

local Blueprint = {}

local VERSION = 1
local NOT_SAVED = { Uid = true, Group = true, Kind = true, ItemId = true, Health = true, MaxHealth = true, Heart = true }

local function isFinite(value: any): boolean
	return typeof(value) == "number" and value == value and math.abs(value) < 1e6
end

local function isPlain(value: any): boolean
	return typeof(value) == "number" or typeof(value) == "string" or typeof(value) == "boolean"
end

function Blueprint.serialize(vehicle: Model): any
	local body = vehicle.PrimaryPart :: BasePart

	local list = {}
	for _, child in vehicle:GetChildren() do
		local uid = child:GetAttribute("Uid")
		if child:IsA("BasePart") and type(uid) == "number" and uid > 1 and child:GetAttribute("Kind") ~= "hingehead" then
			if child:GetAttribute("ItemId") then
				table.insert(list, child)
			end
		end
	end
	table.sort(list, function(a, b)
		return a:GetAttribute("Uid") < b:GetAttribute("Uid")
	end)

	local parts = {}
	for _, part in list do
		local attrs = {}
		for name, value in part:GetAttributes() do
			if not NOT_SAVED[name] and isPlain(value) then
				attrs[name] = value
			end
		end
		local head = Hinges.headOf(part)
		table.insert(parts, {
			id = part:GetAttribute("ItemId"),
			uid = part:GetAttribute("Uid"),
			group = part:GetAttribute("Group") or 0,
			cf = { body.CFrame:ToObjectSpace(part.CFrame):GetComponents() },
			size = { part.Size.X, part.Size.Y, part.Size.Z },
			attrs = attrs,
			head = head and head:GetAttribute("Uid") or nil,
		})
	end

	-- `seat` means the one that comes with a core (Uid 1). A placed Driver Seat is saved with the parts.
	local seat = vehicle:FindFirstChild("DriverSeat")
	local box = body:GetAttribute("GridBox") or body.Size
	return {
		v = VERSION,
		body = vehicle:GetAttribute("BodyId"),
		bodySize = { box.X, box.Y, box.Z },
		material = body:GetAttribute("MaterialId"),
		paint = body:GetAttribute("Paint"),
		seat = seat ~= nil and seat:GetAttribute("Uid") == 1,
		drivetrain = vehicle:GetAttribute("Drivetrain"),
		parts = parts,
	}
end

-- A blueprint's CFrame back from its 12 numbers (nil if it isn't one)
local function readCFrame(value: any): CFrame?
	if type(value) ~= "table" or #value ~= 12 then
		return nil
	end
	for index = 1, 12 do
		if not isFinite(value[index]) then
			return nil
		end
	end
	return CFrame.new(table.unpack(value))
end

local function readSize(value: any): Vector3?
	if type(value) ~= "table" or #value ~= 3 then
		return nil
	end
	local build = Config.Build
	local axes = {}
	for index = 1, 3 do
		if not isFinite(value[index]) then
			return nil
		end
		axes[index] = math.clamp(value[index], build.MinBlockSize, build.MaxBlockSize)
	end
	return Vector3.new(axes[1], axes[2], axes[3])
end

-- How many parts a blueprint holds
function Blueprint.partCount(data: any): number
	return if type(data) == "table" and type(data.parts) == "table" then #data.parts else 0
end

-- Builds the saved parts onto a brand new vehicle (in the workspace, in build mode). Returns how many
-- parts were placed and how many had to be left out: ones whose item is no longer in the Catalog,
-- ones that did not read back right, and the parts on the arm of a joint that was left out.
function Blueprint.restore(vehicle: Model, data: any): (number, number)
	local body = vehicle.PrimaryPart :: BasePart
	local entries = if type(data) == "table" and type(data.parts) == "table" then data.parts else {}

	local placed, skipped = 0, 0
	local limit = Config.Build.MaxPartsPerVehicle
	local arms: { [number]: number } = {} -- saved head Uid -> the Uid that head has now

	for index, entry in entries do
		if index > limit then
			skipped += 1
			continue
		end
		local def = if type(entry) == "table" and type(entry.id) == "string" then Catalog.Items[entry.id] else nil
		local cframe = if def then readCFrame(entry.cf) else nil
		if not def or not cframe then
			skipped += 1
			continue
		end

		local group = 0
		if type(entry.group) == "number" and entry.group ~= 0 then
			local arm = arms[entry.group]
			if arm == nil then
				skipped += 1 -- it hung off an arm that no longer exists
				continue
			end
			group = arm
		end

		local attrs = if type(entry.attrs) == "table" then entry.attrs else {}
		local _, head = Assembly.restore(vehicle, entry.id, body.CFrame * cframe, readSize(entry.size), attrs, group)
		placed += 1
		if head and type(entry.head) == "number" then
			arms[entry.head] = head:GetAttribute("Uid")
		end
	end

	Drivetrain.refresh(vehicle)
	return placed, skipped
end

return Blueprint
