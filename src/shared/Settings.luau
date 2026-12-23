--[[
	Settings
	The list of switches in the Settings menu (client/SettingsMenu), as data, so the menu, the server
	and the code that obeys a switch all agree on what exists and what its default is.

	  Settings.Vehicle  one switch per VEHICLE. It is stored on the vehicle as an attribute named after
	                    `key` (so every client sees it, and the server owns it, see server/VehicleSettings).
	                    The attribute is only set while it differs from `default`.
	  Settings.Client   one switch per PLAYER, kept on that player's own client (see SettingsMenu).

	To add a switch: put an entry in one of the two lists, then make the code it is about read it:
	  vehicle:  Settings.get(vehicle, "YourKey")
	  client:   add an applier for "YourKey" in client/SettingsMenu
	`custom = true` marks a vehicle switch that has its own remote and server code (KeepRunning).
]]

export type Setting = {
	key: string,
	label: string,
	info: string,
	default: boolean,
	custom: boolean?,
}

local Settings = {}

Settings.Vehicle = {
	{
		key = "KeepRunning",
		label = "Keep running when out",
		info = "Thrust, the stabilizer and a locked throttle carry on after you leave the seat.",
		default = false,
		custom = true,
	},
	{
		key = "Stabilizer",
		label = "Stabilizer",
		info = "Lets the Stabilizer modules level the vehicle and damp its spin. Off, they do nothing.",
		default = true,
	},
	{
		key = "HoverAssist",
		label = "Hover assist",
		info = "Wing-less rotor craft trim their own throttle into a hover when W / S are released.",
		default = true,
	},
	{
		key = "LevelAssist",
		label = "Self-levelling",
		info = "Gently rolls a flying vehicle back level (and pitches a rotor craft level) when you are not steering it.",
		default = true,
	},
	{
		key = "RiderMass",
		label = "Players add weight",
		info = "Players sitting in or standing on the vehicle weigh on it. Off, they weigh nothing to it; people can still stand and walk on top.",
		default = true,
	},
} :: { Setting }

Settings.Client = {
	{
		key = "Hints",
		label = "Control hints",
		info = "The key prompts along the bottom of the screen.",
		default = true,
	},
	{
		key = "HUD",
		label = "Driving readout",
		info = "Speed, gear, wheels and flight numbers while you drive.",
		default = true,
	},
	{
		key = "Sprint",
		label = "Sprint on foot",
		info = "Hold Shift to run faster when you are outside a vehicle.",
		default = true,
	},
	{
		key = "Effects",
		label = "Sound & effects",
		info = "Engine and thruster sounds, exhaust flames, tyre smoke, crash shake and hit markers.",
		default = true,
	},
} :: { Setting }

local vehicleByKey: { [string]: Setting } = {}
for _, setting in Settings.Vehicle do
	vehicleByKey[setting.key] = setting
end

-- The vehicle switch called `key`, or nil
function Settings.vehicleSetting(key: any): Setting?
	if typeof(key) ~= "string" then
		return nil
	end
	return vehicleByKey[key]
end

-- Whether a vehicle switch is on for this vehicle
function Settings.get(vehicle: Instance, key: string): boolean
	local value = vehicle:GetAttribute(key)
	if typeof(value) == "boolean" then
		return value
	end
	local setting = vehicleByKey[key]
	return if setting then setting.default else false
end

return Settings
