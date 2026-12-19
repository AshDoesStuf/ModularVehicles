--[[
	VehicleScan
	Reads a vehicle and returns the modules that actually count.

	The controller never cares how a vehicle is shaped, only what it carries. A module counts only if
	it is genuinely attached: it must be in the same physics assembly as the core. (The server also
	deletes anything that comes loose when a part is removed, so this is a second line of defence.)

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

	local bodyRoot = body.AssemblyRootPart
	for _, child in vehicle:GetChildren() do
		local bucket = modules[child:GetAttribute("Kind")]
		if bucket and child:IsA("BasePart") and child.AssemblyRootPart == bodyRoot then
			table.insert(bucket, child)
			scan.count += 1
		end
	end
	return scan
end

return VehicleScan