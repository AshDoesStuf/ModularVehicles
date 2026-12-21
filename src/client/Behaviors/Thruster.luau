--[[
	Thruster behaviour
	A small directional rocket for strafing and attitude control. It pushes the vehicle away from its
	nozzle: the nozzle is the end that points away from the face the thruster is mounted on (the item's
	local +X, see Catalog), so the push runs into that face. A thruster on the left side pushes the
	vehicle right; one on the bottom pushes it up; one on the tail pushes it forward. In build mode
	Markers draws an arrow for the way it pushes.

	Which key fires it is its `Control` attribute: a slot in Config.Thruster.Keys. Every thruster on
	the same slot fires together, so two thrusters for one direction are just two thrusters on the same
	key. While the key is held the thrust ramps up to the part's `Thrust` attribute and, when released,
	ramps back down (Config.Thruster.Response).

	The force is applied at the thruster's own position, not at the centre of mass, so a thruster that
	is off to one side also turns the vehicle, like a real RCS. For a clean strafe, put thrusters in
	pairs either side of the centre of mass and give them the same key.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)
local Util = require(script.Parent.Util)

local Thruster = {}

-- The way this thruster pushes the vehicle (world space)
function Thruster.direction(thruster: BasePart): Vector3
	return -thruster.CFrame.RightVector
end

-- What a set of thrusters does in the vehicle's own terms ("Right", "Up", ...), for the key hints.
-- nil when they push every which way and cancel out.
function Thruster.describe(cframe: CFrame, thrusters: { BasePart }): string?
	local sum = Vector3.zero
	for _, thruster in thrusters do
		sum += cframe:VectorToObjectSpace(Thruster.direction(thruster))
	end
	local ax, ay, az = math.abs(sum.X), math.abs(sum.Y), math.abs(sum.Z)
	local biggest = math.max(ax, ay, az)
	if biggest < 0.01 then
		return nil
	end
	if biggest == ax then
		return if sum.X > 0 then "Right" else "Left"
	elseif biggest == ay then
		return if sum.Y > 0 then "Up" else "Down"
	end
	-- the core's -Z is the nose, the same direction the drive code treats as forward
	return if sum.Z < 0 then "Forward" else "Back"
end

function Thruster.step(ctx, thruster: BasePart, dt: number)
	local force = Util.force(ctx, thruster)
	if not force then
		return
	end

	local control = thruster:GetAttribute("Control") or 1
	local state = Util.state(ctx, thruster)
	local level = state.level or 0
	local target = if ctx.thrusterInput and ctx.thrusterInput[control] then 1 else 0
	local change = Config.Thruster.Response * dt
	level += math.clamp(target - level, -change, change)
	state.level = level

	force.Force = Thruster.direction(thruster) * (thruster:GetAttribute("Thrust") or 0) * level
end

return Thruster
