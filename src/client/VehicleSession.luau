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
local VehicleScan = require(Shared.VehicleScan)

local Behaviors = require(script.Parent.Behaviors)
local Util = require(script.Parent.Behaviors.Util)
local Flight = require(script.Parent.Flight)

local VehicleSession = {}
VehicleSession.__index = VehicleSession

function VehicleSession.new(vehicle: Model, seat: VehicleSeat, character: Model)
	local self = setmetatable({}, VehicleSession)
	self.vehicle = vehicle
	self.seat = seat
	self.body = vehicle.PrimaryPart :: BasePart
	self.scan = nil
	self.dirty = true

	self.rayParams = RaycastParams.new()
	self.rayParams.FilterType = Enum.RaycastFilterType.Exclude
	self.rayParams.FilterDescendantsInstances = { vehicle, character }

	self.ctx = {
		body = self.body,
		vehicle = vehicle,
		rayParams = self.rayParams,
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

function VehicleSession:_rescan()
	self:_releaseParts()
	self.scan = VehicleScan.scan(self.vehicle)
	self.ctx.scan = self.scan
	self.ctx.state = {}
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
	ctx.throttle = input.throttle
	-- propellers and jets have a persistent throttle level: W raises it, S lowers it, and it stays
	-- where you leave it (so a rotor can hold a hover). It lives in ctx, so it starts at 0 each time
	-- you get in.
	ctx.thrustLevel = math.clamp((ctx.thrustLevel or 0) + (input.rawThrottle or 0) * Config.Air.ThrustRate * dt, 0, 1)
	ctx.steer = input.steer
	ctx.pitch = input.pitch
	ctx.yaw = input.yaw
	ctx.boostInput = input.boost
	ctx.handbrakeInput = input.handbrake
	ctx.hingeInput = input.hinge or {}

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

	Flight.step(ctx)
	return ctx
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