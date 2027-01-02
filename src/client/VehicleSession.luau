--[[
	VehicleSession
	Everything the client does for ONE vehicle while the local player is driving it:
	scan its modules, build a per-frame context, run each module Kind's behaviour, then flight control.

	The player's client simulates the vehicle (Roblox gives the seated player network ownership),
	so these forces are the real physics, with no server round trip.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Settings = require(Shared.Settings)
local VehicleScan = require(Shared.VehicleScan)

local Behaviors = require(script.Parent.Behaviors)
local Util = require(script.Parent.Behaviors.Util)
local Computer = require(script.Parent.Computer)
local Flight = require(script.Parent.Flight)
local Marine = require(script.Parent.Marine)

local VehicleSession = {}
VehicleSession.__index = VehicleSession

function VehicleSession.new(vehicle: Model, seat: VehicleSeat?, character: Model)
	local self = setmetatable({}, VehicleSession)
	self.vehicle = vehicle
	self.seat = seat
	self.body = vehicle.PrimaryPart :: BasePart
	self.scan = nil
	self.dirty = true
	self.character = character
	self.computer = Computer.new()

	self.rayParams = RaycastParams.new()
	self.rayParams.FilterType = Enum.RaycastFilterType.Exclude
	self.rayParams.FilterDescendantsInstances = { vehicle, character }
	self.rayParams.RespectCanCollide = true -- triggers and effect parts are not ground

	-- wheels and tracks don't drive on water (hover pads do float on it)
	self.groundParams = RaycastParams.new()
	self.groundParams.FilterType = Enum.RaycastFilterType.Exclude
	self.groundParams.FilterDescendantsInstances = { vehicle, character }
	self.groundParams.RespectCanCollide = true
	self.groundParams.IgnoreWater = true

	self.ctx = {
		body = self.body,
		vehicle = vehicle,
		rayParams = self.rayParams,
		groundParams = self.groundParams,
		torque = self.body:FindFirstChild("FlightTorque"),
		state = {}, -- per-part scratch, cleared on rescan
		gearState = {}, -- gearbox position, kept between frames
		boostState = {}, -- turbo tank, kept between frames
	}

	local function markDirty()
		self.dirty = true
	end
	self.connections = {
		vehicle.ChildAdded:Connect(markDirty),
		vehicle.ChildRemoved:Connect(markDirty),
	}
	return self
end

-- The character changes when the player respawns while a vehicle is kept running
function VehicleSession:setCharacter(character: Model?)
	if character == self.character then
		return
	end
	self.character = character
	self:_updateRayFilter()
end

-- Rays ignore the vehicle, its driver and whatever its Loader is holding (or a vehicle slung underneath
-- would be taken for ground, and the wheels would push against their own cargo)
function VehicleSession:_updateRayFilter()
	local ignore: { Instance } = { self.vehicle }
	if self.character then
		table.insert(ignore, self.character)
	end
	local marker = self.vehicle:FindFirstChild("HeldCargo")
	if marker and marker:IsA("ObjectValue") and marker.Value then
		table.insert(ignore, marker.Value)
	end
	self.rayParams.FilterDescendantsInstances = ignore
	self.groundParams.FilterDescendantsInstances = ignore
end

function VehicleSession:_releaseParts()
	if not self.scan then
		return
	end
	for _, parts in self.scan.modules do
		for _, part in parts do
			Util.release(part)
		end
	end
end

-- where each kind of joint keeps the position (or speed) the player left it at
local JOINT_STATE = { motor = "speed", hinge = "angle", piston = "length", ram = "extension" }

function VehicleSession:_rescan()
	-- Children come and go while driving (a part breaks off, the Loader takes or drops a vehicle).
	-- That must not put joints back to rest, so only parts that are really gone are released.
	local old, oldState = self.scan, self.ctx.state
	self.scan = VehicleScan.scan(self.vehicle)
	self.ctx.scan = self.scan
	self.ctx.state = {}

	local present = {}
	for kind, parts in self.scan.modules do
		for _, part in parts do
			present[part] = true
			local key = JOINT_STATE[kind]
			local state = oldState[part]
			if key and state then
				self.ctx.state[part] = { [key] = state[key] }
			end
		end
	end
	if old then
		for _, parts in old.modules do
			for _, part in parts do
				if not present[part] then
					Util.release(part)
				end
			end
		end
	end

	self:_updateRayFilter() -- loading and releasing add and remove the HeldCargo value, which lands here
	self.dirty = false
end

-- Defaults for everything the modifier behaviours (spring, servo, turbo, ...) may override.
-- Reset every frame so a removed module stops having an effect immediately.
local function resetModifiers(ctx)
	local drive = Config.Drive
	ctx.engineThrust, ctx.engineTopSpeed, ctx.gear = 0, 0, 1
	ctx.driveLoss, ctx.speedScale, ctx.gearIndex, ctx.gearCount = 1, 1, 0, 0
	ctx.driveForce, ctx.topSpeed = 0, 0
	ctx.wheelCount, ctx.groundedWheels, ctx.drivenGrounded = 0, 0, 0
	ctx.springTravel, ctx.dampingRatio = drive.SpringTravel, drive.DampingRatio
	ctx.steerAngleScale, ctx.steerResponseScale = 1, 1
	ctx.handbrake, ctx.handbrakeGrip = false, 1
	ctx.boost, ctx.boosting, ctx.boostEnergy = 1, false, nil
	ctx.stabilizerAccel = Vector3.zero
	ctx.maxTilt = nil
	ctx.groundNormal = Vector3.zero
end

-- input = { throttle, steer, pitch, yaw, boost, handbrake, hinge = { [channel] = -1..1 } }. Returns the frame context (for the HUD).
function VehicleSession:step(dt: number, input)
	if self.dirty then
		self:_rescan()
	end

	local body = self.body
	local ctx = self.ctx
	local cframe = body.CFrame
	local velocity = body.AssemblyLinearVelocity

	ctx.dt = dt
	ctx.cf = cframe
	ctx.up = cframe.UpVector
	ctx.forward = cframe.LookVector
	ctx.mass = body.AssemblyMass + self.scan.extraMass -- the arms are separate assemblies
	ctx.velocity = velocity
	ctx.speed = velocity.Magnitude
	ctx.forwardSpeed = velocity:Dot(ctx.forward)
	-- An anchored part anywhere in the assembly (leaving build mode can reach this client a moment
	-- before the unanchoring does) makes the mass infinite, and any force worked out from that is
	-- NaN, which breaks the vehicle for good. Sit these frames out.
	if body.Anchored or not (ctx.mass > 0 and ctx.mass < math.huge) then
		resetModifiers(ctx)
		ctx.speed, ctx.forwardSpeed, ctx.velocity = 0, 0, Vector3.zero
		ctx.throttle, ctx.steer, ctx.pitch, ctx.yaw = 0, 0, 0, 0
		ctx.thrustLevel = ctx.thrustLevel or 0
		return ctx
	end

	-- Computer modules go first: what their programs set replaces the player's input below
	local lift = self.computer:step(ctx, input, dt)
	ctx.throttle = input.throttle
	-- propellers and jets have a persistent throttle level: W raises it, S lowers it, and it stays
	-- where you leave it (so a rotor can hold a hover). It lives in ctx, so it starts at 0 each time
	-- you get in.
	ctx.thrustLevel = math.clamp((ctx.thrustLevel or 0) + (input.rawThrottle or 0) * Config.Air.ThrustRate * dt, 0, 1)
	if lift then
		ctx.thrustLevel = lift -- a program is setting the level itself
	end

	-- Hover trim: with no W / S held, a wing-less rotor craft nudges its throttle level until it
	-- stops climbing or sinking, so it settles into a hover by itself. A fixed throttle level can't
	-- do this (W / S change it in steps too coarse to hit the exact hover value, and the value moves
	-- whenever parts are added or removed). Hold W / S to climb or descend as usual.
	local trim = if Settings.get(self.vehicle, "HoverAssist") then Config.Flight.HoverTrim else 0
	if not lift and trim > 0 and (input.rawThrottle or 0) == 0 and ctx.thrustLevel > 0.05 and #self.scan.modules.wing == 0 then
		local lifting = false
		for _, kind in { "propeller", "jet" } do
			for _, part in self.scan.modules[kind] do
				local direction = Behaviors.propeller.direction(part, ctx.forward, ctx.up)
				if direction and math.abs(direction:Dot(ctx.up)) > math.abs(direction:Dot(ctx.forward)) then
					lifting = true
				end
			end
		end
		if lifting then
			ctx.thrustLevel = math.clamp(ctx.thrustLevel - velocity.Y * trim * dt, 0, 1)
		end
	end
	ctx.steer = input.steer
	ctx.pitch = input.pitch
	ctx.yaw = input.yaw
	ctx.boostInput = input.boost
	ctx.handbrakeInput = input.handbrake
	ctx.hingeInput = input.hinge or {}
	ctx.wantedGear, ctx.wantedPower, ctx.dt = input.gear, input.power, dt
	-- moves there gradually, so a program can't bounce the vehicle by jumping between heights
	local height = ctx.rideHeight or 0
	ctx.rideHeight = height + math.clamp((input.rideHeight or 0) - height, -1.5 * dt, 1.5 * dt)
	ctx.thrusterInput = input.thrusters or {}

	resetModifiers(ctx)

	local modules = self.scan.modules
	for _, kind in Behaviors.order do
		local behavior = Behaviors[kind]
		if behavior.prepare then
			behavior.prepare(ctx, modules[kind])
		end
	end
	for _, kind in Behaviors.order do
		local behavior = Behaviors[kind]
		if behavior.step then
			for _, part in modules[kind] do
				behavior.step(ctx, part, dt)
			end
		end
	end

	-- Body drag for a wing-less propeller / jet craft. Only wings make drag in this model, so a
	-- quad with nothing else would coast sideways forever once anything nudged it. This slows its
	-- horizontal speed (linear + squared) while it is in the air; the squared part also gives a
	-- top speed for a tilted rotor. Cars, planes and anything on its wheels are untouched.
	local drag, dragSquared = Config.Flight.RotorDrag, Config.Flight.RotorDragSquared
	if (drag > 0 or dragSquared > 0)
		and ctx.groundedWheels == 0
		and #modules.wing == 0
		and #modules.propeller + #modules.jet > 0
	then
		local horizontal = Vector3.new(velocity.X, 0, velocity.Z)
		local speed = horizontal.Magnitude
		if speed > 0.01 then
			local slowdown = math.min((drag + dragSquared * speed) * dt, 0.5)
			body:ApplyImpulse(-horizontal * slowdown * body.AssemblyMass)
		end
	end

	Flight.step(ctx)
	Marine.step(ctx)
	return ctx
end

-- A hitched vehicle that nobody is driving: suspension and tyre grip, rolling freely. With `joints`
-- (hinge input, from a Control Hitch) its hinges, motors and pistons run too.
function VehicleSession:stepPassive(dt: number, joints: { [number]: number }?)
	if self.dirty then
		self:_rescan()
	end

	local body = self.body
	local ctx = self.ctx
	local mass = body.AssemblyMass + self.scan.extraMass
	if body.Anchored or not (mass > 0 and mass < math.huge) then
		return
	end

	local cframe = body.CFrame
	local velocity = body.AssemblyLinearVelocity
	ctx.passive = true
	-- where it is being pulled from: its hitch that something else is towing
	ctx.pullPoint = nil
	for _, hitch in self.scan.modules.hitch do
		if hitch:FindFirstChild("TowedBy") then
			ctx.pullPoint = hitch.Position
		end
	end
	ctx.dt = dt
	ctx.cf = cframe
	ctx.up = cframe.UpVector
	ctx.forward = cframe.LookVector
	ctx.mass = mass
	ctx.velocity = velocity
	ctx.speed = velocity.Magnitude
	ctx.forwardSpeed = velocity:Dot(ctx.forward)
	ctx.throttle, ctx.steer = 0, 0

	resetModifiers(ctx)

	local modules = self.scan.modules
	ctx.hingeInput = joints or {}
	local kinds = { "spring", "wheel", "track", "hoverpad" }
	if joints then
		table.move({ "hinge", "motor", "piston", "ram" }, 1, 4, #kinds + 1, kinds)
	end
	for _, kind in kinds do
		local behavior = Behaviors[kind]
		if behavior.prepare then
			behavior.prepare(ctx, modules[kind])
		end
		if behavior.step then
			for _, part in modules[kind] do
				behavior.step(ctx, part, dt)
			end
		end
	end
end

function VehicleSession:destroy()
	self:_releaseParts()
	if self.ctx.torque then
		self.ctx.torque.Torque = Vector3.zero
	end
	for _, connection in self.connections do
		connection:Disconnect()
	end
end

return VehicleSession