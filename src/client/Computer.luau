--[[
	Computer
	Runs the programs on a vehicle's Computer modules, once a frame, on the driver's client (where
	the physics runs). It reads the sensor modules for them and puts what they set on top of the
	player's own input, before any behaviour sees it.

	  Computer.new()                        one per VehicleSession
	  computer:step(ctx, input, dt)         changes `input` in place; returns the rotor throttle level
	                                        (0..1) if a program set `lift`, else nil
	  computer:toggle()                     pause / resume every program (Config.Keys.Computer)
	  computer.report                       what the programs have to say, for ComputerPanel

	A reading is only available while the vehicle carries the sensor for it. A program that fails
	while running has all of that frame's controls thrown away, so the player's own input applies.

	The language is in shared/Program.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Program = require(Shared.Program)
local Remotes = require(Shared.Remotes)
local DroneLink = require(script.Parent.DroneLink)

local Computer = {}
Computer.__index = Computer

local MAX_LINES = 6
local MAX_SHOWS = 10
local FIRE_INTERVAL = 0.15 -- seconds between fire requests, as for a held key (see Gunner)

-- reading -> the sensor Kind it needs, and that sensor's name for the error
local SENSORS = {
	altimeter = { "Altimeter", "altitude", "vspeed", "height" },
	speedometer = { "Speed Sensor", "speed", "forward_speed", "side_speed" },
	gyro = { "Gyro Sensor", "pitch", "roll", "pitch_rate", "roll_rate", "yaw_rate" },
	gps = { "GPS", "x", "z", "heading" },
	radar = { "Radar", "target", "bearing", "rise" },
}

local NEEDS: { [string]: { kind: string, name: string } } = {}
for kind, list in SENSORS do
	for index = 2, #list do
		NEEDS[list[index]] = { kind = kind, name = list[1] }
	end
end

local function byUid(a: BasePart, b: BasePart): boolean
	return (a:GetAttribute("Uid") or 0) < (b:GetAttribute("Uid") or 0)
end

local function finite(value: any, what: string): number
	if typeof(value) ~= "number" or value ~= value or math.abs(value) == math.huge then
		error(`{what} needs a number (did you divide by zero?)`, 0)
	end
	return value
end

local function on(value: any): boolean
	return value == true or (typeof(value) == "number" and value > 0.5)
end

local function slot(value: any, count: number, what: string): number
	local number = finite(value, what)
	if number ~= math.floor(number) or number < 1 or number > count then
		error(`{what} takes a number from 1 to {count}`, 0)
	end
	return number
end

function Computer.new()
	return setmetatable({
		units = {}, -- per computer part: compiled program, variables, output text
		paused = false,
		fired = {}, -- when each cannon key / release slot was last asked for
		report = nil,
	}, Computer)
end

function Computer:toggle()
	self.paused = not self.paused
end

-- The unit for a part, compiled again (with fresh variables) whenever its code changes
function Computer:_unit(part: BasePart)
	local source = part:GetAttribute("Code") or ""
	local unit = self.units[part]
	if not unit or unit.source ~= source then
		local program, message = Program.compile(source)
		unit = {
			source = source,
			program = program,
			compileError = message,
			vars = {},
			time = 0,
			shows = {},
			order = {},
			lines = {},
		}
		self.units[part] = unit
	end
	return unit
end

-- Distance to the nearest thing along a ray, or `range` when there is nothing
local function cast(ctx, origin: Vector3, direction: Vector3, range: number): number
	local result = workspace:Raycast(origin, direction * range, ctx.rayParams)
	return if result then (result.Position - origin).Magnitude else range
end

-- Free building also leaves static builds in the world; only ones that can be driven show on radar
local function isVehicle(model: Model): boolean
	if model:FindFirstChild("DriverSeat") then
		return true
	end
	for _, child in model:GetChildren() do
		if child:GetAttribute("Kind") == "rc" then
			return true
		end
	end
	return false
end

-- The nearest other vehicle in radar range: distance (-1 = none), bearing (right = +), height above us
local function radar(ctx): (number, number, number)
	local range = 0
	for _, part in ctx.scan.modules.radar do
		range = math.max(range, part:GetAttribute("Range") or 0)
	end
	local origin = ctx.scan.modules.radar[1].Position
	local best, found = range, nil
	for _, model in CollectionService:GetTagged(Config.Tags.Vehicle) do
		local body = model ~= ctx.vehicle and model:IsA("Model") and model.PrimaryPart
		if body and model:IsDescendantOf(workspace) then
			local distance = (body.Position - origin).Magnitude
			if distance <= best and isVehicle(model) then
				best, found = distance, body
			end
		end
	end
	if not found then
		return -1, 0, 0
	end
	local offset = ctx.cf:VectorToObjectSpace(found.Position - origin)
	return best, math.deg(math.atan2(offset.X, -offset.Z)), found.Position.Y - origin.Y
end

-- Every sensor reading, worked out only when a program asks for it
local function reading(ctx, name: string): number
	local need = NEEDS[name]
	if need and #ctx.scan.modules[need.kind] == 0 then
		error(`'{name}' needs a {need.name} on the vehicle`, 0)
	end

	local cf = ctx.cf
	if name == "altitude" then
		return ctx.scan.modules.altimeter[1].Position.Y
	elseif name == "vspeed" then
		return ctx.velocity.Y
	elseif name == "height" then
		local sensor = ctx.scan.modules.altimeter[1]
		return cast(ctx, sensor.Position, -Vector3.yAxis, Config.Computer.MaxHeight)
	elseif name == "speed" then
		return ctx.velocity.Magnitude
	elseif name == "forward_speed" then
		return ctx.velocity:Dot(cf.LookVector)
	elseif name == "side_speed" then
		return ctx.velocity:Dot(cf.RightVector)
	elseif name == "pitch" then
		return math.deg(math.asin(math.clamp(cf.LookVector.Y, -1, 1)))
	elseif name == "roll" then
		return math.deg(math.atan2(-cf.RightVector.Y, cf.UpVector.Y))
	elseif name == "pitch_rate" or name == "roll_rate" or name == "yaw_rate" then
		local turning = cf:VectorToObjectSpace(ctx.body.AssemblyAngularVelocity)
		-- the body's X is "pitch up", Y "yaw left", Z "roll left"; programs have right as positive
		local value = if name == "pitch_rate" then turning.X elseif name == "yaw_rate" then -turning.Y else -turning.Z
		return math.deg(value)
	elseif name == "x" then
		return ctx.scan.modules.gps[1].Position.X
	elseif name == "z" then
		return ctx.scan.modules.gps[1].Position.Z
	elseif name == "heading" then
		return math.deg(math.atan2(cf.LookVector.X, -cf.LookVector.Z)) % 360
	elseif name == "target" or name == "bearing" or name == "rise" then
		local distance, bearing, rise = radar(ctx)
		return if name == "target" then distance elseif name == "bearing" then bearing else rise
	end
	error(`there is no reading called '{name}'`, 0)
end

local function rangeFinder(ctx, port: number): number
	local nearest = nil
	for _, part in ctx.scan.modules.rangefinder do
		if (part:GetAttribute("Port") or 1) == port then
			local look = part.CFrame.UpVector -- out of the face it is mounted on, like a camera
			local origin = part.Position + look * (part.Size.Y / 2 + 0.05)
			local distance = cast(ctx, origin, look, part:GetAttribute("MaxRange") or 200)
			nearest = math.min(nearest or distance, distance)
		end
	end
	if not nearest then
		error(`range({port}) needs a Range Finder on port {port}`, 0)
	end
	return nearest
end

-- Where the joint in a group is: degrees for a hinge or motor, studs for a piston. With several in the
-- group, the one placed first answers.
local function jointPosition(ctx, group: number): number
	local first, constraint = nil, nil
	for _, kind in { "hinge", "motor", "piston" } do
		for _, part in ctx.scan.modules[kind] do
			if (part:GetAttribute("Channel") or 1) == group and (not first or byUid(part, first)) then
				local found = part:FindFirstChild("Joint")
				if found then
					first, constraint = part, found
				end
			end
		end
	end
	if not constraint then
		error(`joint({group}) needs a Hinge, Motor or Piston in group {group}`, 0)
	end
	if constraint:IsA("HingeConstraint") then
		return constraint.CurrentAngle
	end
	return constraint.CurrentPosition
end

-- Readings don't change within a frame, so each is worked out once (raycasts and radar cost something)
local function cached(cache: { [string]: number }, key: string, work: () -> number): number
	local value = cache[key]
	if value == nil then
		value = work()
		cache[key] = value
	end
	return value
end

-- Runs one unit. Returns the controls it set, or nil when it failed.
local function run(unit, ctx, player: { [string]: number }, cache: { [string]: number }, dt: number)
	local out = { values = {}, groups = {}, thrusters = {}, fire = {}, release = {} }
	local printed = {}

	local calls = {
		print = function(args)
			local words = {}
			for index = 1, args.n do
				words[index] = Program.text(args[index])
			end
			if #printed >= MAX_LINES then
				table.remove(printed, 1)
			end
			table.insert(printed, string.sub(table.concat(words, " "), 1, Config.Computer.MaxText))
		end,
		show = function(args)
			local label = string.sub(Program.text(args[1]), 1, 32)
			if unit.shows[label] == nil then
				if #unit.order >= MAX_SHOWS then
					return
				end
				table.insert(unit.order, label)
			end
			unit.shows[label] = Program.text(args[2])
		end,
		range = function(args)
			local port = if args.n == 0 then 1 else slot(args[1], Config.Computer.Ports, "range")
			return cached(cache, "range" .. port, function()
				return rangeFinder(ctx, port)
			end)
		end,
		joint = function(args)
			local group = slot(args[1], Config.Channels.Count, "group")
			return cached(cache, "joint" .. group, function()
				return jointPosition(ctx, group)
			end)
		end,
		group = function(args)
			local group = slot(args[1], Config.Channels.Count, "group")
			out.groups[group] = math.clamp(finite(args[2], "group"), -1, 1)
		end,
		thruster = function(args)
			local key = slot(args[1], #Config.Thruster.Keys, "thruster")
			out.thrusters[key] = on(args[2])
		end,
		fire = function(args)
			out.fire[slot(args[1], #Config.Keys.Fire, "fire")] = true
		end,
		release = function(args)
			out.release[slot(args[1], #Config.Keys.Release, "release")] = true
		end,
	}

	local host = {
		read = function(name: string): number
			if name == "time" then
				return unit.time
			elseif name == "dt" then
				return dt
			elseif name == "mass" then
				return ctx.mass
			elseif name == "orders" or string.sub(name, 1, 5) == "home_" then
				return DroneLink.read(ctx.vehicle, ctx.body.CFrame, name)
			elseif name == "current_gear" then
				return ctx.gearIndex or 0 -- as of the last frame
			elseif name == "temperature" then
				return ctx.heat or 0
			elseif name == "launched" then
				return if ctx.vehicle:GetAttribute("Drone") then 1 else 0
			end
			return player[name] or cached(cache, name, function()
				return reading(ctx, name)
			end)
		end,
		write = function(name: string, value: any)
			if typeof(value) == "number" then
				finite(value, name)
			end
			out.values[name] = value
		end,
		readOutput = function(name: string): any
			return out.values[name] or 0
		end,
		call = function(name: string, args)
			return calls[name](args)
		end,
	}

	local ok, message = unit.program:run(host, unit.vars)
	unit.runtimeError = if ok then nil else message
	if #printed > 0 then
		unit.lines = printed -- the latest frame that printed anything, so it doesn't scroll away
	end
	return if ok then out else nil
end

function Computer:_fire(vehicle: Model, what: string, key: number, interval: number, remote: RemoteEvent)
	local id = what .. key
	local now = os.clock()
	if now - (self.fired[id] or 0) >= interval then
		self.fired[id] = now
		remote:FireServer(vehicle, key)
	end
end

local function apply(input, out)
	local values = out.values
	local function axis(name: string): number?
		local value = values[name]
		if value == nil then
			return nil
		end
		if typeof(value) ~= "number" then
			return if value then 1 else 0
		end
		return math.clamp(value, -1, 1)
	end

	local throttle = axis("throttle")
	if throttle then
		input.throttle, input.rawThrottle = throttle, throttle -- the same as holding W / S
	end
	input.steer = axis("steer") or input.steer
	input.pitch = axis("elevator") or input.pitch
	input.yaw = axis("rudder") or input.yaw
	if values.brake ~= nil then
		input.handbrake = on(values.brake)
	end
	if typeof(values.gear) == "number" then
		input.gear = values.gear -- 0 (or anything under 1) is automatic
	end
	if typeof(values.power) == "number" then
		input.power = math.clamp(values.power, 1, 2)
	end
	if typeof(values.ride_height) == "number" then
		input.rideHeight = math.clamp(values.ride_height, -0.4, 1.5)
	end
	if values.boost ~= nil then
		input.boost = on(values.boost)
	end
	if next(out.groups) then
		input.hinge = table.clone(input.hinge or {})
		for group, value in out.groups do
			input.hinge[group] = value
		end
	end
	if next(out.thrusters) then
		input.thrusters = table.clone(input.thrusters or {})
		for key, held in out.thrusters do
			input.thrusters[key] = held
		end
	end
end

function Computer:step(ctx, input, dt: number): number?
	local parts = table.clone(ctx.scan.modules.computer)
	if #parts == 0 then
		self.report = nil
		return nil
	end
	table.sort(parts, byUid) -- with several computers, the one placed last wins

	-- what the player is pressing, from before any program changes it
	local player = {
		key_throttle = input.throttle,
		key_steer = input.steer,
		key_elevator = input.pitch,
		key_rudder = input.yaw,
	}

	local lift = nil
	local wanted = {} -- light switches the programs set this frame
	local cache = {}
	local report = { paused = self.paused, units = {} }
	for index, part in parts do
		local unit = self:_unit(part)
		local enabled = part:GetAttribute("Enabled") ~= false
		if enabled and not self.paused and unit.program then
			unit.time += dt
			local out = run(unit, ctx, player, cache, dt)
			if out then
				apply(input, out)
				if typeof(out.values.command) == "number" then
					DroneLink.send(ctx.vehicle, out.values.command)
				end
				for name, attribute in { lights = "LightsOn", beacon = "BeaconOn" } do
					if out.values[name] ~= nil then
						wanted[attribute] = on(out.values[name])
					end
				end
				local value = out.values.lift
				if typeof(value) == "number" then
					lift = math.clamp(value, 0, 1)
				end
				for key in out.fire do
					self:_fire(ctx.vehicle, "fire", key, FIRE_INTERVAL, Remotes.Fire)
				end
				for key in out.release do
					self:_fire(ctx.vehicle, "release", key, Config.Weapons.Cooldown, Remotes.Release)
				end
			end
		end

		table.insert(report.units, {
			title = if #parts > 1 then `Computer {index}` else "Computer",
			enabled = enabled,
			empty = unit.source == "",
			error = unit.compileError or unit.runtimeError,
			shows = unit.shows,
			order = unit.order,
			lines = unit.lines,
		})
	end
	-- only tell the server about changes, and not more than 5 times a second per switch
	for attribute, value in wanted do
		local now = os.clock()
		if ctx.vehicle:GetAttribute(attribute) ~= value and now - (self.fired[attribute] or 0) >= 0.2 then
			self.fired[attribute] = now
			Remotes.SetLight:FireServer(ctx.vehicle, attribute, value)
		end
	end
	self.report = report
	return lift
end

return Computer
