--[[
	Small helpers shared by the behaviours.
	Per-part scratch data lives in ctx.state[part] and is thrown away whenever the vehicle is
	rescanned, so behaviours never hold stale references.
]]

local Util = {}

function Util.state(ctx, part: BasePart)
	local state = ctx.state[part]
	if not state then
		state = {}
		ctx.state[part] = state
	end
	return state
end

-- The VectorForce the server created for this part (cached)
function Util.force(ctx, part: BasePart): VectorForce?
	local state = Util.state(ctx, part)
	local force = state.force
	if not force or force.Parent ~= part then
		force = part:FindFirstChild("Force")
		state.force = force
	end
	return force
end

-- Stop pushing (used when the driver leaves or the part is no longer counted). Joints go back to
-- rest: motors stop and hinges / pistons return to 0, which is also what the server's copy says.
function Util.release(part: BasePart)
	local force = part:FindFirstChild("Force")
	if force and force:IsA("VectorForce") then
		force.Force = Vector3.zero
	end
	local torque = part:FindFirstChild("TrackTorque")
	if torque and torque:IsA("Torque") then
		torque.Torque = Vector3.zero
	end
	local ram = part:FindFirstChild("Ram")
	if ram and ram:IsA("RodConstraint") then
		ram.Length = ram:GetAttribute("Rest")
	end
	local joint = part:FindFirstChild("Joint")
	if joint and joint:IsA("HingeConstraint") then
		if joint.ActuatorType == Enum.ActuatorType.Motor then
			joint.AngularVelocity = 0
		elseif joint.ActuatorType == Enum.ActuatorType.Servo then
			joint.TargetAngle = 0
		end
	elseif joint and joint:IsA("PrismaticConstraint") and joint.ActuatorType == Enum.ActuatorType.Servo then
		joint.TargetPosition = 0
	elseif joint and joint:IsA("CylindricalConstraint") then
		joint.TargetPosition = 0
		joint.AngularVelocity = 0
	end
end

return Util
