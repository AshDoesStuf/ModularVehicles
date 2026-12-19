--[[
	Flight
	Attitude control for vehicles that carry wings or propellers, applied through the body's
	FlightTorque constraint.

	  Z / X        pitch up / down
	  Q / E        yaw left / right
	  A / D        roll while airborne (steering wheels take over on the ground)

	Control authority scales with airspeed, so a stationary plane can't spin on the spot. While
	airborne the vehicle also gets angular damping and a gentle roll self-levelling so it is
	flyable without perfect inputs.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)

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
	local authority = math.clamp(ctx.speed / flight.FullAuthoritySpeed, flight.MinAuthority, 1)
	local inertia = ctx.mass * flight.InertiaRadius ^ 2
	local roll = if airborne then ctx.steer else 0

	-- angular acceleration in the vehicle's own axes: X = pitch up, Y = yaw left, Z = roll left
	local accel = Vector3.new(ctx.pitch * flight.PitchAccel, -ctx.yaw * flight.YawAccel, -roll * flight.RollAccel)
		* authority

	if airborne then
		local angularVelocity = ctx.cf:VectorToObjectSpace(ctx.body.AssemblyAngularVelocity)
		accel -= angularVelocity * flight.AngularDamping

		if roll == 0 and flight.LevelAssist > 0 then
			local tilt = ctx.cf:VectorToObjectSpace(ctx.up:Cross(Vector3.yAxis))
			accel += Vector3.new(0, 0, tilt.Z) * flight.LevelAssist * authority
		end
	end

	torque.Torque = ctx.cf:VectorToWorldSpace(accel) * inertia
end

return Flight
