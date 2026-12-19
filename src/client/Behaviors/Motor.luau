--[[
	Motor behaviour
	Hold the channel's keys to speed the motor up (positive key) or slow it down and reverse (negative
	key). It keeps spinning at the speed you left it at, so rotors and turrets don't need a held key.

	Attributes on the base part (see the Catalog entry):
	  Channel   which key pair drives it (Config.Keys.Hinge[Channel])
	  Speed     top speed, degrees per second, either way
	  Accel     degrees per second per second the keys change the speed by

	The speed starts at 0 every time you get in, and is zeroed again when you get out (Util.release).
]]

local Util = require(script.Parent.Util)

local Motor = {}

function Motor.step(ctx, part: BasePart, dt: number)
	local state = Util.state(ctx, part)
	local constraint = state.constraint
	if not constraint or constraint.Parent ~= part then
		constraint = part:FindFirstChild("Joint")
		state.constraint = constraint
	end
	if not constraint or not constraint:IsA("HingeConstraint") then
		return
	end

	local channel = part:GetAttribute("Channel") or 1
	local input = ctx.hingeInput[channel] or 0
	local top = part:GetAttribute("Speed") or 360
	local accel = part:GetAttribute("Accel") or 180

	state.speed = math.clamp((state.speed or 0) + input * accel * dt, -top, top)
	constraint.AngularVelocity = math.rad(state.speed)
end

return Motor
