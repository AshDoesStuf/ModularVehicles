--[[
	PitchTrim
	Cancels the pitching moment that wing lift and engine thrust make about the centre of mass,
	so a plane flies the same wherever its wings and engines were bolted on.

	Why it is needed: nothing in the model gives a plane pitch stability of its own. A heavy jet in
	the tail drags the centre of mass backwards, which puts the wings ahead of it. Then any rise in
	angle of attack adds lift ahead of the centre of mass, which raises the nose further, and the
	plane flips over backwards within a second or so. Engine thrust that doesn't pass through the
	centre of mass (a jet mounted high or low) pushes the nose the same way.

	The moment is read from the VectorForces the behaviours wrote earlier this frame, so it is exact
	and needs no tuning. How much of it is cancelled is set by Config.Flight.WingTrim / ThrustTrim
	(1 = the wings and engines act as if they were bolted on at the centre of mass, 0 = off).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)
local Util = require(script.Parent.Behaviors.Util)

local PitchTrim = {}

-- Moment, about `centre` and the vehicle's right axis, of the forces the given parts are pushing with
local function pitchMoment(ctx, parts, centre: Vector3, right: Vector3): number
	local total = 0
	for _, part in parts do
		local force = Util.force(ctx, part)
		if force and force.Attachment0 then
			local arm = force.Attachment0.WorldPosition - centre
			total += arm:Cross(force.Force):Dot(right)
		end
	end
	return total
end

-- World-space torque that cancels the pitching moment of the wings and engines
function PitchTrim.torque(ctx): Vector3
	local flight = Config.Flight
	if flight.WingTrim == 0 and flight.ThrustTrim == 0 then
		return Vector3.zero
	end

	local modules = ctx.scan.modules
	local centre = ctx.body.AssemblyCenterOfMass
	local right = ctx.cf.RightVector

	local wings = pitchMoment(ctx, modules.wing, centre, right)
	local thrust = pitchMoment(ctx, modules.propeller, centre, right) + pitchMoment(ctx, modules.jet, centre, right)
	return -right * (wings * flight.WingTrim + thrust * flight.ThrustTrim)
end

return PitchTrim
