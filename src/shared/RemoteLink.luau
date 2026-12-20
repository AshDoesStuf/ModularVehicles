--[[
	RemoteLink
	Remote control is a module, not a built-in: a vehicle can only be driven without sitting in it if
	it carries an RC Receiver (Kind "rc"). This is the one place that answers "may this vehicle be
	remote controlled, and from how far away?", used by the server (VehicleService.startRemote,
	GarageService) and the client (DriveController keeps the link while you drive).

	Only receivers that are genuinely attached count (see VehicleScan). Each has a `Range` attribute
	in studs (0 = no limit); with several receivers the longest range wins.
]]

local VehicleScan = require(script.Parent.VehicleScan)

local RemoteLink = {}

-- The range a scan's receivers give: nil when there is no receiver, 0 for unlimited, else studs
function RemoteLink.rangeOf(scan: VehicleScan.Scan): number?
	local best: number? = nil
	for _, part in scan.modules.rc do
		local range = part:GetAttribute("Range")
		range = if typeof(range) == "number" then math.max(range, 0) else 0
		if range == 0 then
			return 0
		end
		best = math.max(best or 0, range)
	end
	return best
end

-- Same, for a vehicle Model (scans it)
function RemoteLink.range(vehicle: Model): number?
	return RemoteLink.rangeOf(VehicleScan.scan(vehicle))
end

-- Whether a character `distance` studs away is within `range` (as returned above)
function RemoteLink.inRange(range: number, distance: number): boolean
	return range <= 0 or distance <= range
end

return RemoteLink
