--[[
	Assembly
	The server-side "how do I actually add / remove a part" logic, with no remote or player
	handling in it. BuildService validates requests and then calls into this.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Catalog = require(Shared.Catalog)
local ModuleFactory = require(Shared.ModuleFactory)
local Placement = require(Shared.Placement)

local ModuleSetup = require(script.Parent.ModuleSetup)

local Assembly = {}

local function takeUid(vehicle: Model): number
	local uid = vehicle:GetAttribute("NextUid")
	vehicle:SetAttribute("NextUid", uid + 1)
	return uid
end

-- Number of player-placed parts (everything except the body and seat)
function Assembly.countParts(vehicle: Model): number
	local count = 0
	for _, child in vehicle:GetChildren() do
		if (child:GetAttribute("Uid") or 0) > 1 then
			count += 1
		end
	end
	return count
end

-- Creates a part, positions it and welds it to its host.
local function attach(vehicle: Model, itemId: string, cframe: CFrame, host: BasePart): BasePart
	local def = Catalog.Items[itemId]
	local part = ModuleFactory.create(itemId, false)
	part.CFrame = cframe
	part:SetAttribute("Uid", takeUid(vehicle))
	part:SetAttribute("Host", host:GetAttribute("Uid"))
	part.Parent = vehicle

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = part
	weld.Part1 = host
	weld.Parent = part

	if def.Kind == "module" and host:GetAttribute("Kind") == "socket" then
		host:SetAttribute("Occupied", true)
	end
	CollectionService:AddTag(part, def.Kind == "socket" and Config.Tags.Socket or Config.Tags.Module)
	ModuleSetup.setup(vehicle, part)
	return part
end

-- Places one item where the player aimed. Returns true, or false plus a reason to show them.
function Assembly.place(vehicle: Model, itemId: string, hitPart: BasePart, position: Vector3, normal: Vector3): (boolean, string?)
	local result = Placement.resolve(vehicle, itemId, hitPart, position, normal)
	if not result.valid then
		return false, result.reason
	end

	local needed = if result.socketItemId then 2 else 1
	if Assembly.countParts(vehicle) + needed > Config.Build.MaxPartsPerVehicle then
		return false, "Part limit reached"
	end

	local host = result.host
	if result.socketItemId then
		host = attach(vehicle, result.socketItemId, result.socketCFrame, host)
	end
	attach(vehicle, itemId, result.cframe, host)
	return true
end

-- Removes a part and everything that hangs off it (a socket takes its module with it).
function Assembly.remove(vehicle: Model, part: BasePart)
	local doomed: { [number]: BasePart } = { [part:GetAttribute("Uid")] = part }
	local changed = true
	while changed do
		changed = false
		for _, child in vehicle:GetChildren() do
			local uid = child:GetAttribute("Uid")
			if uid and not doomed[uid] and doomed[child:GetAttribute("Host")] then
				doomed[uid] = child
				changed = true
			end
		end
	end

	-- free the socket this part was plugged into
	local hostUid = part:GetAttribute("Host")
	for _, child in vehicle:GetChildren() do
		if child:GetAttribute("Uid") == hostUid and child:GetAttribute("Kind") == "socket" then
			child:SetAttribute("Occupied", false)
		end
	end

	for _, doomedPart in doomed do
		doomedPart:Destroy()
	end
end

return Assembly
