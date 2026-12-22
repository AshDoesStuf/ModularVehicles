--[[
	Hinge behaviour
	Moves the servo's target angle while the hinge's key pair is held, and leaves it where it is
	when the keys are released (the servo then holds the arm there).

	The driver's client simulates the vehicle (see VehicleSession), so writing TargetAngle here is
	the real thing, the same way the other behaviours write their VectorForce. The server's copy of
	the constraint stays at angle 0, so a parked vehicle's arms swing back to rest after you get out.

	Per-hinge numbers are attributes on the base part (see the Catalog entry):
	  Channel   which key pair moves it (Config.Keys.Hinge[Channel])
	  MinAngle / MaxAngle   limits in degrees
	  Speed     degrees per second the target moves while a key is held
]]

local Util = require(script.Parent.Util)

local Hinge = {}

function Hinge.step(ctx, part: BasePart, dt: number)
	local state = Util.state(ctx, part)
	local constraint = state.constraint
	if not constraint or constraint.Parent ~= part then
		constraint = part:FindFirstChild("Joint")
		state.constraint = constraint
	end
	if not constraint or not constraint:IsA("HingeConstraint") then
		return
	end

	-- start from where the arm really is, so it never jumps when you get in
	if not state.angle then
		state.angle = constraint.CurrentAngle
	end

	local channel = part:GetAttribute("Channel") or 1
	local input = ctx.hingeInput[channel] or 0
	local min = part:GetAttribute("MinAngle") or -90
	local max = part:GetAttribute("MaxAngle") or 90
	local speed = part:GetAttribute("Speed") or 60

	if max - min >= 360 then
		state.angle = (state.angle + input * speed * dt + 180) % 360 - 180 -- goes round and round
	else
		state.angle = math.clamp(state.angle + input * speed * dt, min, max)
	end
	constraint.TargetAngle = state.angle
end

return Hinge
