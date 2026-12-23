--[[
	Hover pad behaviour
	Each pad floats on a raycast spring well above the ground (or terrain water). Engines push
	the craft and A / D turn it. There is almost no grip, so it drifts. Don't mix with wheels or tracks.
]]

local Hoverpad = {}

local DAMPING = 0.8
local DRAG = 0.3 -- forward drag per second
local SIDE_DRAG = 0.8 -- sideways drag per second: lower drifts more
local TURN_RATE = 1.4 -- rad/s at full steer
local TURN_RESPONSE = 4

-- Force and Torque on a pad; Util.release zeroes both by these names
local function movers(pad: BasePart): (VectorForce, Torque)
	if not pad:FindFirstChild("Force") then
		local attachment = Instance.new("Attachment")
		attachment.Parent = pad
		local force = Instance.new("VectorForce")
		force.Name = "Force"
		force.Attachment0 = attachment
		force.RelativeTo = Enum.ActuatorRelativeTo.World
		force.ApplyAtCenterOfMass = true
		force.Parent = pad
		local torque = Instance.new("Torque")
		torque.Name = "TrackTorque"
		torque.Attachment0 = attachment
		torque.RelativeTo = Enum.ActuatorRelativeTo.World
		torque.Parent = pad
	end
	return (pad :: any).Force, (pad :: any).TrackTorque
end

function Hoverpad.prepare(ctx, pads)
	if #pads == 0 then
		return
	end
	local body, up = ctx.body, ctx.up
	local centre = body.AssemblyCenterOfMass
	local sprung = ctx.mass / #pads
	local grounded, spread = 0, 6

	for _, pad in pads do
		local force, torque = movers(pad)
		local reach = pad:GetAttribute("HoverHeight") or 5
		local offset = pad.Position - centre
		spread = math.max(spread, offset.Magnitude * 2)

		local hit = workspace:Raycast(pad.Position, -up * reach, ctx.rayParams)
		if not hit or hit.Normal:Dot(up) < 0.2 then
			force.Force, torque.Torque = Vector3.zero, Vector3.zero
			continue
		end
		grounded += 1
		ctx.groundNormal += hit.Normal

		-- rests with the spring half compressed, so it rides at about half of HoverHeight
		local stiffness = sprung * workspace.Gravity / (reach / 2)
		local damping = 2 * DAMPING * math.sqrt(stiffness * sprung)
		local velocity = body:GetVelocityAtPosition(pad.Position)
		local normal = hit.Normal
		local lift = normal * math.max(stiffness * (reach - hit.Distance) - damping * velocity:Dot(normal), 0)

		local forward = (ctx.forward - normal * ctx.forward:Dot(normal)).Unit
		local right = forward:Cross(normal)
		local rolling, sliding = velocity:Dot(forward), velocity:Dot(right)
		local cap = math.max(ctx.topSpeed, 1)
		local fade = if rolling * ctx.throttle > 0 then math.clamp(1 - math.abs(rolling) / cap, 0, 1) else 1
		local push = forward * (ctx.throttle * ctx.driveForce * fade / #pads - rolling * DRAG * sprung)
			- right * sliding * SIDE_DRAG * sprung

		force.Force = lift + push
		torque.Torque = offset:Cross(lift) -- only the lift gets leverage, so driving doesn't pitch the craft
	end

	ctx.wheelCount += #pads
	ctx.groundedWheels += grounded

	if grounded > 0 then
		local inertia = ctx.mass * spread * spread / 12
		local error = -ctx.steer * TURN_RATE - body.AssemblyAngularVelocity:Dot(up)
		local yaw = up * error * inertia * TURN_RESPONSE * (grounded / #pads)
		for _, pad in pads do
			local _, torque = movers(pad)
			torque.Torque += yaw / #pads
		end
	end
end

return Hoverpad
