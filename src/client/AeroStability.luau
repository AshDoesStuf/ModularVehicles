--[[
	AeroStability
	A built-in tail. With PitchTrim the wings and engines no longer tip the plane over, but nothing
	brings the nose back either: tap Z and it stays pitched up, stalled, until you tap X.

	This adds a pitching acceleration that swings the nose toward the direction the vehicle is
	actually travelling (a weathervane). It follows the angle of attack, and it grows with airspeed
	squared like real aerodynamic forces do, up to Config.Flight.MaxStabilityScale times its value
	at FullAuthoritySpeed. Holding the pitch key then settles at a steady angle of attack instead of
	rotating forever, and that angle shrinks as the plane gets faster.

	  angle of attack   positive when the nose is above the airflow
	  returned value    pitch acceleration in rad/s^2, positive = nose up (so negative for a raised nose)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)

local AeroStability = {}

local MIN_FORWARD_SPEED = 1 -- below this, or going backwards, there is no airflow worth correcting for

function AeroStability.pitchAccel(ctx): number
	local flight = Config.Flight
	if flight.PitchStability <= 0 or ctx.forwardSpeed < MIN_FORWARD_SPEED then
		return 0
	end

	-- in the vehicle's own axes forward is -Z and up is +Y
	local velocity = ctx.cf:VectorToObjectSpace(ctx.velocity)
	local angle = math.atan2(-velocity.Y, -velocity.Z)
	angle = math.clamp(angle, -flight.MaxStabilityAngle, flight.MaxStabilityAngle)

	local pressure = math.min((ctx.speed / flight.FullAuthoritySpeed) ^ 2, flight.MaxStabilityScale)
	return -angle * flight.PitchStability * pressure
end

return AeroStability
