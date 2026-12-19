--[[
	VehicleScan
	Reads a vehicle and returns the modules that actually count.

	The controller never cares how a vehicle is shaped, only what it carries. A module counts only if
	it is genuinely attached: its Host chain (each part records the uid of the part it was welded to)
	must lead back to the body, and it must be in the same physics assembly as the body.
	A wheel hanging off a destroyed socket therefore simply stops working.

	To support a new module kind, add it to KINDS and give it a behaviour on the client.
]]

local VehicleScan = {}

VehicleScan.KINDS = {
	"engine", "transmission", "spring", "servo", "handbrake", "turbo",
	"wheel", "wing", "propeller", "jet", "spoiler",
}

export type Scan = {
	body: BasePart?,
	modules: { [string]: { BasePart } },
	count: number,
}

function VehicleScan.scan(vehicle: Model): Scan
	local body = vehicle.PrimaryPart
	local modules = {}
	for _, kind in VehicleScan.KINDS do
		modules[kind] = {}
	end
	local scan = { body = body, modules = modules, count = 0 }
	if not body then
		return scan
	end

	local byUid: { [number]: BasePart } = {}
	for _, child in vehicle:GetChildren() do
		local uid = child:GetAttribute("Uid")
		if child:IsA("BasePart") and uid ~= nil then
			byUid[uid] = child
		end
	end

	local bodyRoot = body.AssemblyRootPart
	local function isAttached(part: BasePart): boolean
		local current = part
		for _ = 1, 64 do
			local host = current:GetAttribute("Host")
			if host == nil then
				return false
			end
			if host == 0 then
				return part.AssemblyRootPart == bodyRoot
			end
			local nextPart = byUid[host]
			if not nextPart then
				return false
			end
			current = nextPart
		end
		return false
	end

	for _, child in vehicle:GetChildren() do
		local bucket = modules[child:GetAttribute("Kind")]
		if bucket and child:IsA("BasePart") and isAttached(child) then
			table.insert(bucket, child)
			scan.count += 1
		end
	end
	return scan
end

return VehicleScan
