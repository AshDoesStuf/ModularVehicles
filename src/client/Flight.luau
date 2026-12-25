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

	A Stabilizer module (Behaviors/Stabilizer) adds its own levelling and damping torque on top of all
	this, and it works on vehicles with no wings or propellers too.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Settings = require(Shared.Settings)
local PitchTrim = require(script.Parent.PitchTrim)
local AeroStability = require(script.Parent.AeroStability)
local Propeller = require(script.Parent.Behaviors.Propeller)
local Stabilizer = require(script.Parent.Behaviors.Stabilizer)
local Limiter = require(script.Parent.Behaviors.Limiter)

local Flight = {}

-- true if any propeller / jet pushes mostly UP (a helicopter rotor or drone prop)
local function hasLiftingRotor(ctx, modules): boolean
	for _, kind in { "propeller", "jet" } do
		for _, part in modules[kind] do
			local direction = Propeller.direction(part, ctx.forward, ctx.up)
			if direction and math.abs(direction:Dot(ctx.up)) > math.abs(direction:Dot(ctx.forward)) then
				return true
			end
		end
	end
	return false
end

function Flight.step(ctx)
	local torque = ctx.torque
	if not torque then
		return
	end

	local modules = ctx.scan.modules
	if #modules.wing + #modules.propeller + #modules.jet == 0 then
		-- nothing to fly, but a Stabilizer still levels a car (zero when there is none)
		torque.Torque = Stabilizer.torque(ctx)
		return
	end

	local flight = Config.Flight
	local airborne = ctx.groundedWheels == 0
	local airspeedFraction = math.clamp(ctx.speed / flight.FullAuthoritySpeed, 0, 1)
	local authority = math.max(airspeedFraction, flight.MinAuthority)
	local pitchAuthority = if airborne then authority else airspeedFraction
	local inertia = ctx.mass * flight.InertiaRadius ^ 2
	local roll = if airborne then ctx.steer else 0

	-- A plane yaws with its rudder, which needs airspeed. A rotor craft yaws by torque / differential
	-- thrust, which works while hovering, so with a lifting rotor running the yaw does not wait for
	-- airspeed (and uses its own, higher, rate).
	local yawAccel = flight.YawAccel * authority
	if ctx.thrustLevel > 0 and hasLiftingRotor(ctx, modules) then
		local rotorAuthority = math.clamp(ctx.thrustLevel / 0.25, 0, 1)
		yawAccel = math.max(yawAccel, flight.RotorYawAccel * rotorAuthority)
	end

	-- angular acceleration in the vehicle's own axes: X = pitch up, Y = yaw left, Z = roll left
	local accel = Vector3.new(
		ctx.pitch * flight.PitchAccel * pitchAuthority,
		-ctx.yaw * yawAccel,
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

		-- A wing-less rotor craft levels itself in pitch as well as roll, at full strength even
		-- while hovering (a plane's self-levelling scales with airspeed, which is zero in a hover).
		-- Without it nothing ever brings the nose back level, and any tilt turns into sideways thrust.
		-- Holding a pitch / roll key hands that axis back to you.
		local levelling = Settings.get(ctx.vehicle, "LevelAssist") -- the Settings menu can switch both kinds off
		local rotorCraft = levelling
			and flight.RotorLevelAssist > 0
			and ctx.thrustLevel > 0
			and #modules.wing == 0
			and #modules.propeller + #modules.jet > 0
		if rotorCraft then
			local tilt = ctx.cf:VectorToObjectSpace(ctx.up:Cross(Vector3.yAxis))
			accel += Vector3.new(
				if ctx.pitch == 0 then tilt.X else 0,
				0,
				if roll == 0 then tilt.Z else 0
			) * flight.RotorLevelAssist
		elseif levelling and roll == 0 and flight.LevelAssist > 0 then
			local tilt = ctx.cf:VectorToObjectSpace(ctx.up:Cross(Vector3.yAxis))
			accel += Vector3.new(0, 0, tilt.Z) * flight.LevelAssist * authority
		end
	end

	-- a Tilt Limiter takes over pitch and roll in the air, from the keys, self-levelling and Stabilizer
	if airborne and ctx.maxTilt then
		local pitchAccel, rollAccel = Limiter.accel(ctx, roll, angularVelocity)
		accel = Vector3.new(pitchAccel, accel.Y, rollAccel)
		ctx.stabilizerAccel = Vector3.new(0, ctx.stabilizerAccel.Y, 0)
	end

	-- the wings and engines run before this, so their forces for this frame are already written
	torque.Torque = ctx.cf:VectorToWorldSpace(accel) * inertia + PitchTrim.torque(ctx) + Stabilizer.torque(ctx)
end

return Flight