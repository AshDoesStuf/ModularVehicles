--[[
	Crew
	Co-op seats: which systems of a vehicle a Passenger Seat takes over. Each is an on / off setting of
	the seat (see Properties), all off by default. Shared by the seat's sitter, the server relay and
	the driver's client, so the three agree.

	A seat can also have extras (weapons, release bolts, cameras). They don't move the vehicle, so they aren't "systems":
	nothing is relayed to the owner and the owner's client doesn't have to simulate for them.
]]

local Config = require(script.Parent.Config)

local Crew = {}

-- system name -> the seat attribute that hands it over
Crew.ATTRIBUTES = {
	thrusters = "ControlsThrusters",
	joints = "ControlsJoints",
	hitch = "ControlsHitch",
}

Crew.WEAPONS = "ControlsWeapons" -- fire the Cannons (server/Weapons decides)
Crew.BOLTS = "ControlsBolts" -- fire the Release Bolts (server/Weapons decides)
Crew.CAMERAS = "UsesCameras" -- look through the vehicle's Camera modules

-- Keys that can't be given to a seat: they jump out of it, belong to Roblox, or open the menus.
-- W / A / S / D and the arrows are fine, as they don't drive anything from a Passenger Seat.
Crew.RESERVED = {
	Space = true,
	I = true,
	O = true,
	Escape = true,
	Slash = true,
	Backspace = true, -- clears a seat's key in the Properties panel
}
for _, action in { "Build", "Enter", "Reset", "Garage", "Settings", "Remote" } do
	Crew.RESERVED[Config.Keys[action].Name] = true
end

-- The seat attribute holding its own key for an action ("Thruster3", "Group1Plus", "Fire1", "Camera" ...)
function Crew.keyAttribute(action: string): string
	return `Key{action}`
end

-- The KeyCode of that name, if a seat may have it
function Crew.keyNamed(name: any): Enum.KeyCode?
	if type(name) ~= "string" or Crew.RESERVED[name] then
		return nil
	end
	local found, key = pcall(function()
		return (Enum.KeyCode :: any)[name]
	end)
	return if found and key ~= Enum.KeyCode.Unknown then key else nil
end

-- The key for an action in this seat: the seat's own if it has one, else `fallback` (the sitter's)
function Crew.key(seat: Instance, action: string, fallback: Enum.KeyCode): Enum.KeyCode
	return Crew.keyNamed(seat:GetAttribute(Crew.keyAttribute(action))) or fallback
end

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

function Crew.hasExtras(seat: Instance): boolean
	return seat:GetAttribute(Crew.WEAPONS) == true
		or seat:GetAttribute(Crew.BOLTS) == true
		or seat:GetAttribute(Crew.CAMERAS) == true
end

-- The humanoids sitting in the vehicle's Passenger Seats that have `attribute` on. While there are
-- any, weapons / bolts are theirs and not the owner's.
function Crew.sitters(vehicle: Instance, attribute: string): { Humanoid }
	local list = {}
	for _, child in vehicle:GetChildren() do
		if child:IsA("Seat") and child:GetAttribute(attribute) == true and child.Occupant then
			table.insert(list, child.Occupant)
		end
	end
	return list
end

return Crew
