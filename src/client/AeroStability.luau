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

	yawAccel is the same idea sideways (a tail fin): it pulls the nose toward the direction of
	travel. It also works on the ground, where a plane with its wheels all ahead of the centre of
	mass and an engine pushing from behind would otherwise swing its tail round and spin out (a
	"ground loop"). It grows linearly with speed, so it is already useful at taxiing speed.
	  returned value    yaw acceleration in rad/s^2, positive = nose left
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

function AeroStability.yawAccel(ctx): number
	local flight = Config.Flight
	if flight.YawStability <= 0 or ctx.forwardSpeed < MIN_FORWARD_SPEED then
		return 0
	end

	-- in the vehicle's own axes right is +X; sideslip is positive when travelling to the right of the nose
	local velocity = ctx.cf:VectorToObjectSpace(ctx.velocity)
	local sideslip = math.atan2(velocity.X, -velocity.Z)
	sideslip = math.clamp(sideslip, -flight.MaxStabilityAngle, flight.MaxStabilityAngle)

	-- yawing right is negative Y, so a positive sideslip gives a negative acceleration
	local scale = math.min(ctx.speed / flight.FullAuthoritySpeed, flight.MaxStabilityScale)
	return -sideslip * flight.YawStability * scale
end

return AeroStability
