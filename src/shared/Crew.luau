--[[
	Crew
	Co-op seats: which systems of a vehicle a Passenger Seat takes over. Each is an on / off setting of
	the seat (see Properties), all off by default. Shared by the seat's sitter, the server relay and
	the driver's client, so the three agree.
]]

local Crew = {}

-- system name -> the seat attribute that hands it over
Crew.ATTRIBUTES = {
	thrusters = "ControlsThrusters",
	joints = "ControlsJoints",
	hitch = "ControlsHitch",
}

export type Systems = { thrusters: boolean, joints: boolean, hitch: boolean }

-- What this seat controls
function Crew.systemsOf(seat: Instance): Systems
	local attributes = Crew.ATTRIBUTES
	return {
		thrusters = seat:GetAttribute(attributes.thrusters) == true,
		joints = seat:GetAttribute(attributes.joints) == true,
		hitch = seat:GetAttribute(attributes.hitch) == true,
	}
end

function Crew.any(systems: Systems): boolean
	return systems.thrusters or systems.joints or systems.hitch
end

return Crew
