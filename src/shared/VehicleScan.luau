--[[
	VehicleScan
	Reads a vehicle and returns the modules that actually count.

	The controller never cares how a vehicle is shaped, only what it carries. A module counts only if
	it is genuinely attached: it must be in the same physics assembly as the core, or in one that is
	joined to it through hinges, motors, pistons and the like (an arm). (The server also
	deletes anything that comes loose when a part is removed, so this is a second line of defence.)

	To support a new module kind, add it to KINDS and give it a behaviour on the client (or, for a
	module with no physics like rc / camera, read scan.modules[kind] where it is used).
]]

local VehicleScan = {}

VehicleScan.KINDS = {
	"engine", "transmission", "spring", "servo", "handbrake", "turbo",
	"wheel", "track", "hoverpad", "stabilizer", "limiter", "wing", "propeller", "jet", "thruster", "spoiler", "hinge", "motor", "piston", "ram",
	"boatmotor", "rudder", -- read by client/Marine
	"light", "radio", "rc", "camera", "hitch", "passenger", "bolt", "seeker", "cannon", "saw", "flamethrower", "loader", -- no physics behaviour: DriveController / RemoteControl / CameraView / CrewLink read these
	"computer", "altimeter", "speedometer", "gyro", "gps", "rangefinder", "radar", -- read by client/Computer
}

export type Scan = {
	body: BasePart?,
	modules: { [string]: { BasePart } },
	count: number,
	extraMass: number, -- mass of the swinging arms, which the body's AssemblyMass leaves out
}

-- The physics assemblies that belong to the vehicle: the core's, plus every assembly reached from
-- it through a joint (joints join separate assemblies; welds don't). Returns them with the mass of
-- the ones that aren't the core's own.
local function vehicleRoots(vehicle: Model, bodyRoot: BasePart): ({ [BasePart]: boolean }, number)
	local roots: { [BasePart]: boolean } = { [bodyRoot] = true }
	local hinges = {}
	for _, descendant in vehicle:GetDescendants() do
		if
			descendant:IsA("HingeConstraint")
			or descendant:IsA("PrismaticConstraint")
			or descendant:IsA("CylindricalConstraint")
		then
			table.insert(hinges, descendant)
		end
	end

	local extraMass = 0
	local changed = true
	while changed do
		changed = false
		for _, hinge in hinges do
			local a = hinge.Attachment0 and hinge.Attachment0.Parent
			local b = hinge.Attachment1 and hinge.Attachment1.Parent
			local rootA = a and a:IsA("BasePart") and a.AssemblyRootPart
			local rootB = b and b:IsA("BasePart") and b.AssemblyRootPart
			if rootA and rootB then
				local added = nil
				if roots[rootA] and not roots[rootB] then
					added = rootB
				elseif roots[rootB] and not roots[rootA] then
					added = rootA
				end
				if added then
					roots[added] = true
					extraMass += added.AssemblyMass
					changed = true
				end
			end
		end
	end
	return roots, extraMass
end

function VehicleScan.scan(vehicle: Model): Scan
	local body = vehicle.PrimaryPart
	local modules = {}
	for _, kind in VehicleScan.KINDS do
		modules[kind] = {}
	end
	local scan = { body = body, modules = modules, count = 0, extraMass = 0 }
	if not body then
		return scan
	end

	local roots, extraMass = vehicleRoots(vehicle, body.AssemblyRootPart)
	scan.extraMass = extraMass
	for _, child in vehicle:GetChildren() do
		local bucket = modules[child:GetAttribute("Kind")]
		if bucket and child:IsA("BasePart") and roots[child.AssemblyRootPart] then
			table.insert(bucket, child)
			scan.count += 1
		end
	end
	return scan
end

return VehicleScan