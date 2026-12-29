--[[
	Track behaviour (tanks, diggers)
	Each track is a long box resting on several raycast springs spread along its length.
	Engines drive it like a driven wheel. A / D turn the vehicle, even on the spot.
	Made for vehicles that run on tracks only: mixing tracks and wheels double-counts weight and thrust.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)

local Track = {}

local POINTS = 5 -- contact points along each track
local TRAVEL = 1 -- studs of suspension
local RIDE_GAP = 0.08
local DAMPING = 0.7
local GRIP = 1.4
local SIDE_GRIP = 0.7
local TURN_SIDE_GRIP = 0.2 -- fraction of side grip left while turning, so the tracks can scrub round
local TURN_RATE = 1.6 -- rad/s at full steer
local TURN_RESPONSE = 12

-- half the size of a part measured along a world direction, however the part is rotated
local function halfAlong(part: BasePart, direction: Vector3): number
	local d, s = part.CFrame:VectorToObjectSpace(direction), part.Size
	return (math.abs(d.X) * s.X + math.abs(d.Y) * s.Y + math.abs(d.Z) * s.Z) / 2
end

-- Constant forces (not once-a-frame impulses), so gravity is cancelled on every physics step
local function movers(track: BasePart): (VectorForce, Torque)
	local force = track:FindFirstChild("Force") :: VectorForce?
	if not force then
		local attachment = Instance.new("Attachment")
		attachment.Parent = track
		local newForce = Instance.new("VectorForce")
		newForce.Name = "Force"
		newForce.Attachment0 = attachment
		newForce.RelativeTo = Enum.ActuatorRelativeTo.World
		newForce.ApplyAtCenterOfMass = true -- the leverage is added through the torque below
		newForce.Parent = track
		local newTorque = Instance.new("Torque")
		newTorque.Name = "TrackTorque"
		newTorque.Attachment0 = attachment
		newTorque.RelativeTo = Enum.ActuatorRelativeTo.World
		newTorque.Parent = track
		force = newForce
	end
	return force :: VectorForce, track:FindFirstChild("TrackTorque") :: Torque
end

function Track.prepare(ctx, tracks)
	if #tracks == 0 then
		return
	end
	local body, up = ctx.body, ctx.up
	local dt = math.clamp(ctx.dt, 1 / 240, 1 / 30)
	local sprung = ctx.mass / (#tracks * POINTS)
	local restCompression = TRAVEL - RIDE_GAP
	local stiffness = sprung * workspace.Gravity / restCompression
	local damping = 2 * DAMPING * math.sqrt(stiffness * sprung)
	local sideGrip = SIDE_GRIP * (1 - (1 - TURN_SIDE_GRIP) * math.abs(ctx.steer))
	local grounded, length, width = 0, 0, 0

	for _, track in tracks do
		local half = halfAlong(track, ctx.forward)
		local height = halfAlong(track, up)
		length = math.max(length, half * 2)
		width = math.max(width, math.abs(ctx.cf:PointToObjectSpace(track.Position).X) * 2)

		local totalForce, totalTorque = Vector3.zero, Vector3.zero
		local centre = body.AssemblyCenterOfMass

		for i = 1, POINTS do
			local origin = track.Position + ctx.forward * (half * 0.9 * (2 * (i - 1) / (POINTS - 1) - 1))
			local hit = workspace:Raycast(origin, -up * (height + TRAVEL), ctx.groundParams)
			if not hit or hit.Normal:Dot(up) < 0.2 then
				continue
			end
			grounded += 1
			ctx.groundNormal += hit.Normal
			local normal = hit.Normal
			local velocity = body:GetVelocityAtPosition(hit.Position)
			local compression = height + TRAVEL - hit.Distance
			local load = math.max(stiffness * compression - damping * velocity:Dot(normal), 0)

			local forward = (ctx.forward - normal * ctx.forward:Dot(normal)).Unit
			local right = forward:Cross(normal)
			local rolling, sliding = velocity:Dot(forward), velocity:Dot(right)

			local drive = 0
			if math.abs(ctx.throttle) > 0.05 then
				local cap = math.max(ctx.topSpeed, 1)
				local fade = if rolling * ctx.throttle > 0 then math.clamp(1 - math.abs(rolling) / cap, 0, 1) else 1
				drive = ctx.throttle * ctx.driveForce * fade / (#tracks * POINTS)
			elseif ctx.passive then
				drive = -rolling * sprung * Config.Drive.RollingResistance -- a towed track rolls freely
			else
				drive = -rolling * sprung * 4 -- no throttle: the tracks brake
			end
			local side = -math.sign(sliding) * math.min(load * GRIP * sideGrip, sprung * math.abs(sliding) * math.min(20, 0.5 / dt))

			local horizontal = forward * drive + right * side
			local limit = load * GRIP
			if horizontal.Magnitude > limit and limit > 0 then
				horizontal = horizontal.Unit * limit
			end
			local push = normal * load + horizontal
			totalForce += push
			totalTorque += (origin - centre):Cross(push)
		end

		local force, torque = movers(track)
		force.Force = totalForce
		torque.Torque = totalTorque
	end

	ctx.wheelCount += #tracks * POINTS
	ctx.groundedWheels += grounded

	-- skid steering, simplified: turn the body toward the wanted yaw rate while the tracks touch ground
	local contact = if ctx.passive then 0 else grounded / (#tracks * POINTS) -- a towed track never steers
	local inertia = ctx.mass * (length * length + width * width) / 12
	local error = -ctx.steer * TURN_RATE - body.AssemblyAngularVelocity:Dot(up)
	local yaw = up * error * inertia * TURN_RESPONSE * contact
	for _, track in tracks do
		local _, torque = movers(track)
		torque.Torque += yaw / #tracks
	end
end

return Track
