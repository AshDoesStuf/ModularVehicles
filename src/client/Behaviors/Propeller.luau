--[[
	Propeller behaviour
	Pushes along its own axle, wherever that points: a propeller facing forward drives the vehicle
	forward (tractor or pusher), and one facing up lifts it (helicopter rotor, drone).

	The axle has two directions, so one is picked: whichever of "toward the nose" and "up" the
	axle lines up with most, then the way along it that points that direction. An axle that points
	mostly sideways makes no thrust. `Propeller.direction` is that choice, shared with the build
	mode arrow in Markers so what you see is what the propeller will do.
	Thrust follows the persistent throttle level (W raises it, S lowers it, it holds when you let go;
	see VehicleSession) and fades as the vehicle moves along the axle faster, toward
	Config.Air.PropMaxSpeed (a propeller or rotor makes less thrust the faster the air already
	flows through it). That is the airspeed along the axle, not just forward speed, so a rotor
	loses thrust as you climb.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)
local Util = require(script.Parent.Util)

local Propeller = {}

-- below this alignment with forward / up the axle counts as pointing sideways
local MIN_ALIGNMENT = 0.35

-- The way this propeller (or jet) pushes the vehicle, or nil if its axle points sideways.
function Propeller.direction(propeller: BasePart, forward: Vector3, up: Vector3): Vector3?
	local axis = propeller.CFrame.RightVector
	local forwardness = axis:Dot(forward)
	local upness = axis:Dot(up)

	if math.max(math.abs(forwardness), math.abs(upness)) < MIN_ALIGNMENT then
		return nil
	elseif math.abs(forwardness) >= math.abs(upness) then
		return if forwardness >= 0 then axis else -axis
	end
	return if upness >= 0 then axis else -axis
end

function Propeller.step(ctx, propeller: BasePart, dt: number)
	local force = Util.force(ctx, propeller)
	if not force then
		return
	end

	local direction = Propeller.direction(propeller, ctx.forward, ctx.up)
	if not direction then
		force.Force = Vector3.zero
		return
	end

	-- jets reuse this behaviour with a higher MaxSpeed attribute
	local maxSpeed = propeller:GetAttribute("MaxSpeed") or Config.Air.PropMaxSpeed
	local axialSpeed = math.max(ctx.velocity:Dot(direction), 0)
	local speedFade = math.clamp(1 - axialSpeed / maxSpeed, 0, 1)
	local thrust = (propeller:GetAttribute("Thrust") or 0)
		* ctx.thrustLevel
		* speedFade
		* ctx.boost
	force.Force = direction * thrust
end

return Propeller