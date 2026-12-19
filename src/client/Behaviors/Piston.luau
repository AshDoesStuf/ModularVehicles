--[[
	Piston behaviour
	Moves the servo's target length while the channel's keys are held, and leaves it where it is when
	they are released (the servo then holds the head there).

	Attributes on the base part (see the Catalog entry):
	  Channel               which key pair moves it (Config.Keys.Hinge[Channel])
	  MinTravel / MaxTravel limits in studs, measured out of the face it is mounted on
	  Speed                 studs per second the target moves while a key is held
	  SpinPerStud           (screw pistons, which have a CylindricalConstraint) degrees the head turns
	                        per stud it moves: it turns while the target moves, the other way on the
	                        way back, and stops with it. 0 or missing = no spin.
]]

local Util = require(script.Parent.Util)

local Piston = {}

function Piston.step(ctx, part: BasePart, dt: number)
	local state = Util.state(ctx, part)
	local constraint = state.constraint
	if not constraint or constraint.Parent ~= part then
		constraint = part:FindFirstChild("Joint")
		state.constraint = constraint
	end
	local cylindrical = constraint ~= nil and constraint:IsA("CylindricalConstraint")
	if not constraint or not (cylindrical or constraint:IsA("PrismaticConstraint")) then
		return
	end

	-- start from where the head really is, so it never jumps when you get in
	if not state.length then
		state.length = constraint.CurrentPosition
	end

	local channel = part:GetAttribute("Channel") or 1
	local input = ctx.hingeInput[channel] or 0
	local min = part:GetAttribute("MinTravel") or 0
	local max = part:GetAttribute("MaxTravel") or 6
	local speed = part:GetAttribute("Speed") or 6

	local length = math.clamp(state.length + input * speed * dt, min, max)
	local moved = length - state.length -- studs the target moved this frame (0 at the ends of its travel)
	state.length = length
	constraint.TargetPosition = length

	if cylindrical then
		local spin = math.rad(part:GetAttribute("SpinPerStud") or 0)
		constraint.AngularVelocity = spin * moved / math.max(dt, 1e-3)
	end
end

return Piston
