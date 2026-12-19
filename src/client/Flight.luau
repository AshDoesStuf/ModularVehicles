--[[
	Flight
	Attitude control for vehicles that carry wings or propellers, applied through the body's
	FlightTorque constraint.

	  Z / X        pitch up / down
	  Q / E        yaw left / right
	  A / D        roll while airborne (steering wheels take over on the ground)

	Control authority scales with airspeed, so a stationary plane can't spin on the spot (on the
	wheels, pitch has no minimum at all: a plane can't rotate until it has airspeed). Pitch is
	always damped, and so is yaw (so a plane on its wheels can't spin out); while airborne roll
	is damped too, and there is a gentle roll self-levelling so the vehicle is flyable without
	perfect inputs.

	PitchTrim adds the torque that cancels the pitching moment of the wings and engines, so
	where they were bolted on doesn't decide whether the plane flips. AeroStability adds a
	weathervane pull that brings the nose back toward the direction of travel.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)
local PitchTrim = require(script.Parent.PitchTrim)
local AeroStability = require(script.Parent.AeroStability)

local Flight = {}

function Flight.step(ctx)
	local torque = ctx.torque
	if not torque then
		return
	end

	local modules = ctx.scan.modules
	if #modules.wing + #modules.propeller + #modules.jet == 0 then
		torque.Torque = Vector3.zero
		return
	end

	local flight = Config.Flight
	local airborne = ctx.groundedWheels == 0
	local airspeedFraction = math.clamp(ctx.speed / flight.FullAuthoritySpeed, 0, 1)
	local authority = math.max(airspeedFraction, flight.MinAuthority)
	local pitchAuthority = if airborne then authority else airspeedFraction
	local inertia = ctx.mass * flight.InertiaRadius ^ 2
	local roll = if airborne then ctx.steer else 0

	-- angular acceleration in the vehicle's own axes: X = pitch up, Y = yaw left, Z = roll left
	local accel = Vector3.new(
		ctx.pitch * flight.PitchAccel * pitchAuthority,
		-ctx.yaw * flight.YawAccel * authority,
		-roll * flight.RollAccel * authority
	)

	local angularVelocity = ctx.cf:VectorToObjectSpace(ctx.body.AssemblyAngularVelocity)
	-- pitch and yaw are always damped and stabilised; the pitch pull fades out while wheels are
	-- down so it doesn't fight the take-off run (the yaw pull is what keeps the roll straight)
	local inAir = if ctx.wheelCount == 0 then 1 else 1 - ctx.groundedWheels / ctx.wheelCount
	accel -= Vector3.new(angularVelocity.X * flight.PitchDamping, angularVelocity.Y * flight.YawDamping, 0)
	accel += Vector3.new(AeroStability.pitchAccel(ctx) * inAir, AeroStability.yawAccel(ctx), 0)

	if airborne then
		accel -= Vector3.new(0, 0, angularVelocity.Z) * flight.AngularDamping

		if roll == 0 and flight.LevelAssist > 0 then
			local tilt = ctx.cf:VectorToObjectSpace(ctx.up:Cross(Vector3.yAxis))
			accel += Vector3.new(0, 0, tilt.Z) * flight.LevelAssist * authority
		end
	end

	-- the wings and engines run before this, so their forces for this frame are already written
	torque.Torque = ctx.cf:VectorToWorldSpace(accel) * inertia + PitchTrim.torque(ctx)
end

return Flight
