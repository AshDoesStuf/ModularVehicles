--[[
	Properties
	Which numbers on a module the player may change in build mode, and how far. Pure data plus a few
	small helpers, shared by the client (the Properties panel draws one row per entry) and the server
	(which checks every edit against the same entry, so a client can only ever set what is listed here).

	An entry (a Spec):
	  name     the attribute on the part (see `Attributes` in Catalog)
	  label    what the panel calls it
	  type     "number" (default) | "integer" | "boolean" | "key" (a KeyCode name, "" = none set)
	         | "blueprint" (the name of a saved blueprint, "" = none; the server checks it, see Loader.check)
	  min/max  the allowed range; a value outside it is clamped
	  step     what the panel's - / + buttons move it by
	  unit     shown after the label ("deg/s", "studs")
	  default  what Reset puts back, for a setting the Catalog doesn't give a value for
	  flag     a wheel flag (Driven / Steers): setting one marks the wheel as set by hand, so the
	           drivetrain buttons leave it alone, and Reset hands it back to them
	  channel  the value is a joint group: the panel tints it in that group's colour
	  shown    fn(part, cache) -> false to leave the row out of the panel (the server still accepts the
	           setting). `cache` is a table that lives for one pass over the selection.

	An entry applies to a part when the part has that attribute (or the entry has a `default`), so a
	Screw Piston shows SpinPerStud and a plain Piston doesn't, though both are Kind "piston".

	To make a new module's numbers editable, add its Kind to BY_KIND below.

	Every placed part (blocks and modules alike) also gets Weightless, a checkbox: a weightless part
	adds no mass to the vehicle (the server sets Massless on it, see ModuleSetup.applyMass), so it
	doesn't change the weight, the centre of mass or the handling. It still collides and is still welded.
]]

local Catalog = require(script.Parent.Catalog)
local Config = require(script.Parent.Config)
local Crew = require(script.Parent.Crew)

local Properties = {}

export type Spec = {
	name: string,
	label: string,
	type: string?,
	min: number?,
	max: number?,
	step: number?,
	unit: string?,
	default: any?,
	flag: boolean?,
	channel: boolean?,
	names: { string }?,
	shown: ((Instance, { [any]: any }) -> boolean)?,
}

local function number(name: string, label: string, min: number, max: number, step: number, unit: string?): Spec
	return { name = name, label = label, min = min, max = max, step = step, unit = unit }
end

local function integer(name: string, label: string, min: number, max: number): Spec
	return { name = name, label = label, type = "integer", min = min, max = max, step = 1 }
end

local function flag(name: string, label: string): Spec
	return { name = name, label = label, type = "boolean", flag = true }
end

-- Rope settings mean nothing on a Ball or Control Hitch
local function ropeOnly(spec: Spec): Spec
	spec.shown = function(part: Instance): boolean
		return part:GetAttribute("Ball") ~= true
	end
	return spec
end

-- Joint groups (see Config.Channels)
local GROUP = {
	name = "Channel",
	label = "Group",
	type = "integer",
	min = 1,
	max = Config.Channels.Count,
	step = 1,
	channel = true,
}

local CONTROL = {
	name = "Control",
	label = "Key",
	type = "integer",
	min = 1,
	max = math.min(#Config.Thruster.Keys, Config.Channels.Count),
	step = 1,
	channel = true,
	names = Config.Thruster.KeyNames,
}

-- A joint rests at 0 while you build, so its limits always straddle it: the low one is 0 or less and
-- the high one 0 or more. That also means the two can never cross.
local MIN_ANGLE = number("MinAngle", "Min angle", -180, 0, 5, "deg")
local MAX_ANGLE = number("MaxAngle", "Max angle", 0, 180, 5, "deg")
local MIN_TRAVEL = number("MinTravel", "Min travel", -32, 0, 0.5, "studs")
local MAX_TRAVEL = number("MaxTravel", "Max travel", 0, 32, 0.5, "studs")

-- Speeds above what the joint's servo can follow (Config.Joints) would do nothing, so they stop there
local BY_KIND: { [string]: { Spec } } = {
	wheel = {
		flag("Driven", "Driven"),
		flag("Steers", "Steers"),
		{ name = "RideHeight", label = "Ride height", min = -0.4, max = 1.5, step = 0.1, unit = "studs", default = 0 },
	},
	engine = {
		number("Thrust", "Thrust", 0, 40000, 250),
		number("TopSpeed", "Top speed", 10, 500, 5, "studs/s"),
	},
	transmission = {
		integer("Gears", "Gears", 1, 8),
		number("LowRatio", "Low ratio", 0.5, 4, 0.05),
		number("HighRatio", "High ratio", 0.3, 2, 0.05),
	},
	wing = { number("Area", "Area", 1, 200, 1) },
	propeller = {
		number("Thrust", "Thrust", 0, 20000, 250),
		{
			name = "MaxSpeed",
			label = "Max speed",
			min = 20,
			max = 600,
			step = 10,
			unit = "studs/s",
			default = Config.Air.PropMaxSpeed,
		},
	},
	jet = {
		number("Thrust", "Thrust", 0, 40000, 250),
		number("MaxSpeed", "Max speed", 50, 1000, 10, "studs/s"),
	},
	thruster = {
		CONTROL,
		number("Thrust", "Thrust", 0, 20000, 100),
	},
	boatmotor = {
		number("Thrust", "Thrust", 0, 40000, 250),
		number("MaxSpeed", "Max speed", 20, 300, 10, "studs/s"),
	},
	rudder = { number("Turning", "Turning", 0, 3, 0.1) },
	spoiler = {
		number("Area", "Area", 1, 60, 1),
		number("CL", "Downforce", 0, 3, 0.05),
	},
	turbo = {
		number("Power", "Power", 0.1, 3, 0.05),
		number("Duration", "Duration", 0.5, 20, 0.5, "s"),
		number("Recharge", "Recharge", 0.5, 60, 0.5, "s"),
	},
	handbrake = { number("Grip", "Grip left", 0, 1, 0.05) },
	spring = {
		number("TravelBonus", "Travel", -1, 3, 0.1, "studs"),
		number("DampingBonus", "Damping", -0.5, 1, 0.05),
	},
	passenger = { -- co-op seat: what its sitter controls instead of the driver (see Crew)
		{ name = Crew.ATTRIBUTES.thrusters, label = "Run thrusters", type = "boolean", default = false },
		{ name = Crew.ATTRIBUTES.joints, label = "Move joints", type = "boolean", default = false },
		{ name = Crew.ATTRIBUTES.hitch, label = "Use hitch", type = "boolean", default = false },
		{ name = Crew.WEAPONS, label = "Fire weapons", type = "boolean", default = false },
		{ name = Crew.BOLTS, label = "Fire release bolts", type = "boolean", default = false },
		{ name = Crew.CAMERAS, label = "Use cameras", type = "boolean", default = false },
	},
	rangefinder = {
		integer("Port", "Port", 1, Config.Computer.Ports),
		number("MaxRange", "Max range", 10, 2000, 10, "studs"),
	},
	radar = { number("Range", "Range", 50, 5000, 50, "studs") },
	computer = { { name = "Enabled", label = "Run program", type = "boolean" } },
	rc = { number("Range", "Range (0 = no limit)", 0, 5000, 50, "studs") },
	camera = { number("FieldOfView", "Field of view", 30, 110, 5, "deg") },
	servo = {
		number("AngleBonus", "Angle bonus", 0, 1.5, 0.05),
		number("ResponseBonus", "Response bonus", 0, 3, 0.1),
	},
	limiter = {
		number("MaxTilt", "Max tilt", 5, 60, 5, "deg"),
	},
	light = {
		number("Range", "Range", 4, 60, 2, "studs"),
		number("Brightness", "Brightness", 0.5, 8, 0.5),
	},
	radio = {
		number("Volume", "Volume", 0, 1, 0.1),
	},
	stabilizer = {
		number("Strength", "Strength", 0, Config.Stabilizer.MaxStrength, 0.5, "rad/s^2"),
		number("Damping", "Damping", 0, Config.Stabilizer.MaxDamping, 0.5, "1/s"),
	},
	cannon = {
		{ name = "FireKey", label = "Fire key", type = "integer", min = 1, max = #Config.Keys.Fire, step = 1, channel = true, names = Config.Weapons.FireKeyNames },
	},
	saw = {},
	flamethrower = {},
	bolt = {
		{ name = "Control", label = "Key", type = "integer", min = 1, max = #Config.Keys.Release, step = 1, channel = true, names = Config.Weapons.KeyNames },
		{ name = "AsVehicle", label = "Release as vehicle (off = debris)", type = "boolean", default = false },
	},
	ram = {
		GROUP,
		integer("Link", "Link to mount", 1, 8),
		number("MinTravel", "Min extension", -10, 0, 0.5, "studs"),
		number("MaxTravel", "Max extension", 0, 20, 0.5, "studs"),
		number("Speed", "Speed", 0.5, 10, 0.5, "studs/s"),
	},
	rammount = { integer("Link", "Link", 1, 8) },
	ropeend = { number("Slack", "Rope slack", 0, 20, 0.5, "studs") },
	loader = {
		{ name = "Payload", label = "Vehicle to load", type = "blueprint", default = "" },
		number("Turn", "Turn it", -180, 180, 90, "deg"),
	},
	hitch = {
		ropeOnly(flag("Rope", "Rope (off = rigid bar)")),
		ropeOnly(number("Slack", "Rope slack", 0, 10, 0.5, "studs")),
	},
	door = { -- only the settings the part has are shown: a swing door has no OpenTravel
		number("OpenAngle", "Open angle", -150, 150, 5, "deg"),
		number("OpenTravel", "Slide distance", -8, 8, 0.5, "studs"),
		{ name = "OwnerOnly", label = "Owner only", type = "boolean" },
	},
	hinge = {
		GROUP,
		MIN_ANGLE,
		MAX_ANGLE,
		number("Speed", "Speed", 1, Config.Joints.HingeSpeed, 5, "deg/s"),
	},
	motor = {
		GROUP,
		number("Speed", "Top speed", 0, 1440, 30, "deg/s"),
		number("Accel", "Accel", 10, 2000, 10, "deg/s^2"),
	},
	pivot = {
		MIN_ANGLE,
		MAX_ANGLE,
		number("Friction", "Friction", 0, 50000, 250),
	},
	piston = {
		GROUP,
		MIN_TRAVEL,
		MAX_TRAVEL,
		number("Speed", "Speed", 0.5, Config.Joints.PistonSpeed, 0.5, "studs/s"),
		number("SpinPerStud", "Spin per stud", 0, 720, 15, "deg"),
	},
	slider = {
		MIN_TRAVEL,
		MAX_TRAVEL,
		number("Friction", "Friction", 0, 20000, 100),
	},
	strut = {
		number("Stroke", "Travel", 0.5, 6, 0.25, "studs"),
		number("Sag", "Ride sag", 0.1, 0.9, 0.05),
		number("DampingRatio", "Damping", 0.1, 1.5, 0.05),
	},
}

-- Saw and Flamethrower: how they switch on, and which fire key does it
for _, kind in { "saw", "flamethrower" } do
	table.insert(BY_KIND[kind], {
		name = "Activation",
		label = "Activation",
		type = "integer",
		min = 1,
		max = 3,
		step = 1,
		names = { "Hold", "Toggle", "Always on" },
	})
	table.insert(BY_KIND[kind], {
		name = "FireKey",
		label = "Fire key",
		type = "integer",
		min = 1,
		max = #Config.Keys.Fire,
		step = 1,
		channel = true,
		names = Config.Weapons.FireKeyNames,
		shown = function(part: Instance): boolean
			return part:GetAttribute("Activation") ~= 3
		end,
	})
end

-- Which key slots / joint groups the parts beside a seat listen to, as "thruster1", "joint2", ...
local function usedBeside(seat: Instance, cache: { [any]: any }): { [string]: boolean }
	local vehicle = seat.Parent
	if not vehicle then
		return {}
	end
	local used = cache[vehicle]
	if not used then
		used = {}
		local sources = {
			thruster = { "thruster", "Control" },
			cannon = { "cannon", "FireKey" },
			saw = { "cannon", "FireKey" },
			flamethrower = { "cannon", "FireKey" },
			bolt = { "bolt", "Control" },
			hinge = { "joint", "Channel" },
			motor = { "joint", "Channel" },
			piston = { "joint", "Channel" },
			ram = { "joint", "Channel" },
			hitch = { "hitch" },
		}
		for _, part in vehicle:GetChildren() do
			local source = sources[part:GetAttribute("Kind") or ""]
			if source then
				local name, attribute = source[1], source[2]
				used[name] = true
				if attribute then
					used[name .. (part:GetAttribute(attribute) or 1)] = true
				end
			end
		end
		cache[vehicle] = used
	end
	return used
end

-- The co-op seat's own keys. A row shows only while the seat has that control and the vehicle has
-- something for the key to work.
local function seatKey(action: string, label: string, toggle: string, needs: string?)
	table.insert(BY_KIND.passenger, {
		name = Crew.keyAttribute(action),
		label = label,
		type = "key",
		default = "",
		shown = function(seat: Instance, cache: { [any]: any }): boolean
			return seat:GetAttribute(toggle) == true and (needs == nil or usedBeside(seat, cache)[needs] == true)
		end,
	})
end

for slot = 1, #Config.Thruster.Keys do
	seatKey(`Thruster{slot}`, `Key: thrusters {slot}`, Crew.ATTRIBUTES.thrusters, `thruster{slot}`)
end
for group = 1, #Config.Keys.Hinge do
	-- group mode moves whichever group is selected with the first pair, so that one needs any joint
	local needs = if group == 1 then "joint" else `joint{group}`
	seatKey(`Group{group}Plus`, `Key: group {group} +`, Crew.ATTRIBUTES.joints, needs)
	seatKey(`Group{group}Minus`, `Key: group {group} -`, Crew.ATTRIBUTES.joints, needs)
end
seatKey("GroupMode", "Key: group mode", Crew.ATTRIBUTES.joints, "joint")
seatKey("GroupPrev", "Key: prev group", Crew.ATTRIBUTES.joints, "joint")
seatKey("GroupNext", "Key: next group", Crew.ATTRIBUTES.joints, "joint")
seatKey("Hitch", "Key: hitch", Crew.ATTRIBUTES.hitch, "hitch")
for slot = 1, #Config.Keys.Fire do
	seatKey(`Fire{slot}`, `Key: fire {slot}`, Crew.WEAPONS, `cannon{slot}`)
end
for slot = 1, #Config.Keys.Release do
	seatKey(`Release{slot}`, `Key: release {slot}`, Crew.BOLTS, `bolt{slot}`)
end
seatKey("Camera", "Key: camera", Crew.CAMERAS)

-- The Driver Seat's own keys (client/DriverKeys; Lights: client/AccessoryVisuals). Unset = default.
BY_KIND.seat = {}
for _, entry in {
	{ "DriveForward", "Ground: forward" },
	{ "DriveBack", "Ground: reverse" },
	{ "SteerLeft", "Ground: left" },
	{ "SteerRight", "Ground: right" },
	{ "AirThrottleUp", "Air: throttle up" },
	{ "AirThrottleDown", "Air: throttle down" },
	{ "RollLeft", "Air: roll left" },
	{ "RollRight", "Air: roll right" },
	{ "PitchUp", "Air: nose up" },
	{ "PitchDown", "Air: nose down" },
	{ "YawLeft", "Air: yaw left" },
	{ "YawRight", "Air: yaw right" },
	{ "Lights", "Lights" },
} do
	table.insert(BY_KIND.seat, { name = Crew.keyAttribute(entry[1]), label = entry[2], type = "key", default = "" })
end

-- On every placed part (anything with an ItemId): it adds no mass to the vehicle
local WEIGHTLESS: Spec = { name = "Weightless", label = "Weightless", type = "boolean", default = false }

-- The entries that apply to this part, in the order the panel shows them (none for the core and seat)
function Properties.forPart(part: Instance): { Spec }
	-- a ready-made core's seat has no Kind of its own
	local kind = part:GetAttribute("Kind") or (if part.Name == "DriverSeat" then "seat" else nil)
	local specs = if typeof(kind) == "string" then BY_KIND[kind] else nil
	local list: { Spec } = {}
	for _, spec in specs or {} do
		if spec.default ~= nil or part:GetAttribute(spec.name) ~= nil then
			table.insert(list, spec)
		end
	end
	if typeof(part:GetAttribute("ItemId")) == "string" then
		table.insert(list, WEIGHTLESS)
	end
	return list
end

-- One entry of a part by its attribute name (nil if the part has no such setting)
function Properties.find(part: Instance, name: string): Spec?
	for _, spec in Properties.forPart(part) do
		if spec.name == name then
			return spec
		end
	end
	return nil
end

-- What Reset puts back: the value in the part's Catalog entry, else the entry's own default (for a setting
-- the Catalog doesn't give). Catalog first, so a module that ships Weightless (camera, RC receiver,
-- stabilizer) stays weightless after Reset.
function Properties.defaultOf(part: Instance, spec: Spec): any?
	local def = Catalog.Items[part:GetAttribute("ItemId")]
	local catalogValue = if def and def.Attributes then def.Attributes[spec.name] else nil
	if catalogValue ~= nil then
		return catalogValue
	end
	return spec.default
end

-- The value a part has for an entry right now (its default if it hasn't been written yet)
function Properties.valueOf(part: Instance, spec: Spec): any?
	local value = part:GetAttribute(spec.name)
	if value == nil then
		return Properties.defaultOf(part, spec)
	end
	return value
end

-- Turns whatever a client sent into a legal value for the entry, or nil if it can't be one
-- (wrong type, NaN, infinite). Numbers are clamped into range; integers are rounded.
function Properties.sanitize(spec: Spec, value: any): any?
	if spec.type == "boolean" then
		return if typeof(value) == "boolean" then value else nil
	end
	if spec.type == "key" then
		return if value == "" or Crew.keyNamed(value) then value else nil
	end
	if spec.type == "blueprint" then
		return if typeof(value) == "string" and #value <= 24 then value else nil
	end
	if typeof(value) ~= "number" or value ~= value or math.abs(value) == math.huge then
		return nil
	end
	local clean = math.clamp(value, spec.min or -1e5, spec.max or 1e5)
	if spec.type == "integer" then
		return math.round(clean)
	end
	return math.round(clean * 1000) / 1000 -- no float noise like 0.30000000000000004
end

-- The value one step up (direction 1) or down (-1) from `current`, or nil if there is nothing to step
function Properties.nudge(spec: Spec, current: any, direction: number): any?
	if typeof(current) ~= "number" then
		return nil
	end
	return Properties.sanitize(spec, current + direction * (spec.step or 1))
end

return Properties