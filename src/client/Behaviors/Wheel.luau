--[[
	Wheel behaviour
	Each wheel is a real colliding part plus a raycast spring and a tyre model.

	prepare (once per frame, all wheels together)
	  - raycast each wheel and work out its spring + damper load
	  - anti-roll bars: couple left/right wheels on the same axle, so the car leans less
	  - differential: split the engine's drive force by how loaded each driven wheel is
	  - wheelbase, for Ackermann steering

	step (per wheel)
	  - steering with Ackermann geometry (the inside wheel turns more)
	  - slip-angle tyre curve for sideways force, with grip that falls as load rises
	  - drive, rolling resistance, braking and handbrake along the rolling direction
	  - friction circle: drive/brake and cornering share the same grip, and a tyre that is
	    over its limit loses a little grip (so slides are progressive, not a cliff)

	The wheel's own collision is the bump stop, and the force is written to the VectorForce the
	server created on the wheel.

	Wheels on an arm (anything built onto a hinge, motor, piston ... head: Group ~= 0) work the same
	way, but nothing about them can be taken from the main body, because the arm moves:
	  - their position along the vehicle (weight share, axle, Ackermann) is measured every frame
	  - the ground speed under them is the wheel's own, not the body's
	  - the direction they roll in comes from their own axle (and the RollSign the server stored),
	    not from the body's heading, so an arm that turns the wheel turns where it rolls

	A wheel on a strut (a Strut module somewhere above it: the wheel's head, or the head of a joint
	built on it, belongs to a strut) has no raycast spring. The wheel rests on the ground itself and the
	strut's own spring carries it, so the ray only finds the ground under it (Config.Strut.GroundReach),
	and the "load" the tyre grips with is the force that spring is pushing with right now. The wheel's force
	is then only the sideways / drive / brake part. Anti-roll bars leave strut wheels alone.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Drivetrain = require(Shared.Drivetrain)
local LoadShare = require(Shared.LoadShare)
local Telemetry = require(script.Parent.Parent.Telemetry)
local Util = require(script.Parent.Util)

local Wheel = {}

local DEFAULT_RADIUS = 1.6
local CENTRE_BAND = 0.5 -- wheels this close to the centre line don't take part in anti-roll bars
local MIN_ROLL = 0.2 -- an arm wheel whose axle is this close to pointing at the ground has no rolling direction (it only carries load)
local MAX_JOINT_DEPTH = 8 -- how many joints up from a wheel to look for a strut

-- Is this ground part, or any model / folder it sits in, tagged as road?
local function onRoad(ground: Instance): boolean
	local instance: Instance? = ground
	while instance and instance ~= workspace do
		if CollectionService:HasTag(instance, Config.Tags.Road) then
			return true
		end
		instance = instance.Parent
	end
	return false
end

-- Is this wheel on an arm rather than on the main body?
local function onArm(wheel: BasePart): boolean
	return (wheel:GetAttribute("Group") or 0) ~= 0
end

-- The spring of the strut this wheel rides on, or nil if it rides on none. It starts at the head the wheel
-- is built on (its Group) and goes up through the joints above it until it reaches a strut, so a wheel on a
-- steering hinge that sits on a strut still counts. Only looked up once per wheel (the state is thrown
-- away when the vehicle is rescanned).
local function strutSpringOf(ctx, wheel: BasePart): SpringConstraint?
	local vehicle = ctx.body.Parent
	local group = wheel:GetAttribute("Group") or 0
	for _ = 1, MAX_JOINT_DEPTH do
		if group == 0 or not vehicle then
			return nil
		end
		local head
		for _, child in vehicle:GetChildren() do
			if child:GetAttribute("Kind") == "hingehead" and child:GetAttribute("Uid") == group then
				head = child
				break
			end
		end
		local link = head and head:FindFirstChild("Base")
		local base = link and link:IsA("ObjectValue") and link.Value
		if not base then
			return nil
		end
		if base:GetAttribute("Kind") == "strut" then
			local spring = base:FindFirstChild("Spring")
			return if spring and spring:IsA("SpringConstraint") then spring else nil
		end
		group = base:GetAttribute("Group") or 0
	end
	return nil
end

-- A towed vehicle with two axles can't follow a hitch with every wheel fixed: it drags the tow
-- vehicle round. So the wheels at the hitch end swivel (like a drawbar trailer's front axle).
local function markCasters(ctx, wheels)
	local positions, middle = {}, Vector3.zero
	for i, wheel in wheels do
		positions[i] = ctx.cf:PointToObjectSpace(wheel.Position) * Vector3.new(1, 0, 1)
		middle += positions[i] / #wheels
	end
	local toHitch = if ctx.pullPoint
		then (ctx.cf:PointToObjectSpace(ctx.pullPoint) - middle) * Vector3.new(1, 0, 1)
		else Vector3.zero
	local direction = if toHitch.Magnitude > 0.5 then toHitch.Unit else Vector3.zero
	local low, high = math.huge, -math.huge
	for _, position in positions do
		local along = (position - middle):Dot(direction)
		low, high = math.min(low, along), math.max(high, along)
	end
	for i, wheel in wheels do
		local along = (positions[i] - middle):Dot(direction)
		ctx.state[wheel].caster = high - low > 2 and along > (low + high) / 2 + 1
	end
end

-- front / mid / rear for a wheel that was measured this frame (the body's wheels are cached, see prepare)
local function axleOfOffset(offsetZ: number): string
	local deadzone = Config.Build.AxleDeadzone
	if offsetZ < -deadzone then
		return "front"
	elseif offsetZ > deadzone then
		return "rear"
	end
	return "mid"
end

local function ackermann(nominal: number, localX: number, wheelbase: number): number
	-- Turning left (positive) the left wheels (negative X) are on the inside and steer more.
	local tangent = math.tan(nominal)
	local denominator = math.max(1 + localX * tangent / wheelbase, 0.3)
	return math.atan(tangent / denominator)
end

local function meanCompression(states): number
	local total = 0
	for _, state in states do
		total += state.compression
	end
	return total / #states
end

function Wheel.prepare(ctx, wheels)
	local drive = Config.Drive
	local count = #wheels
	ctx.wheelCount = count
	ctx.groundedWheels = 0
	ctx.drivenGrounded = 0
	-- the engine pool after gearing and boost (engine / transmission / turbo already ran this frame)
	ctx.driveForce = ctx.engineThrust * ctx.gear * ctx.driveLoss * ctx.boost
	ctx.topSpeed = ctx.engineTopSpeed / ctx.gear * ctx.speedScale * (1 + (ctx.boost - 1) * 0.5)
	if count == 0 then
		return
	end

	-- pass 0: where each wheel sits, and how much of the weight it carries (see shared/LoadShare)
	local centre = ctx.cf:PointToObjectSpace(ctx.body.AssemblyCenterOfMass)
	ctx.centreX = centre.X
	local offsets, zMin, zMax = {}, math.huge, -math.huge
	for _, wheel in wheels do
		local state = Util.state(ctx, wheel)
		if state.arm == nil then
			state.arm = onArm(wheel)
		end
		if state.strut == nil then
			state.strut = if state.arm then strutSpringOf(ctx, wheel) or false else false
		end
		-- the body's wheels never move relative to it, so they are measured once; an arm's wheels move
		if state.arm or not state.localX then
			local localPosition = ctx.cf:PointToObjectSpace(wheel.Position)
			state.localX, state.localZ = localPosition.X, localPosition.Z
			if state.arm then
				state.axle = axleOfOffset(localPosition.Z - centre.Z)
			else
				state.axle = Drivetrain.axleOf(ctx.body, wheel)
			end
		end
		table.insert(offsets, { x = state.localX - centre.X, z = state.localZ - centre.Z })
		zMin, zMax = math.min(zMin, state.localZ), math.max(zMax, state.localZ)
	end
	local shares = LoadShare.solve(offsets)
	if ctx.passive then
		markCasters(ctx, wheels)
	end

	-- Suspension sized so each wheel's share of the weight compresses the spring by its full
	-- travel (the droop) at rest, with the wheel RideGap above the ground (the bump travel).
	local gravity = workspace.Gravity
	local restCompression = math.max(ctx.springTravel, 0.05)
	local stiffnessTotal, springWheels = 0, 0
	for i, wheel in wheels do
		local state = ctx.state[wheel]
		local sprungMass = ctx.mass * shares[i]
		state.sprungMass = sprungMass
		state.restLoad = sprungMass * gravity
		state.stiffness = state.restLoad / restCompression
		state.damping = 2 * ctx.dampingRatio * math.sqrt(state.stiffness * sprungMass)
		if not state.strut then -- a strut wheel has its own spring (below), which the anti-roll bars don't use
			stiffnessTotal += state.stiffness
			springWheels += 1
		end
	end
	local meanStiffness = if springWheels > 0 then stiffnessTotal / springWheels else 0

	-- pass 1: rays and spring forces
	local steerZ, steerCount, fixedZ, fixedCount = 0, 0, 0, 0
	for _, wheel in wheels do
		local state = ctx.state[wheel]
		if wheel:GetAttribute("Steers") then
			steerZ += state.localZ
			steerCount += 1
		else
			fixedZ += state.localZ
			fixedCount += 1
		end

		local radius = wheel:GetAttribute("Radius") or DEFAULT_RADIUS
		local strut = state.strut
		-- a strut wheel rests on the ground, so its ray only has to find the ground just under the tyre
		state.length = radius + (if strut then Config.Strut.GroundReach else ctx.springTravel + Config.Drive.RideGap + math.clamp((wheel:GetAttribute("RideHeight") or 0) + (ctx.rideHeight or 0), -0.4, 2.5))
		local lift = ctx.up * radius -- start higher so the sphere doesn't begin inside the ground
		local hit = workspace:Spherecast(wheel.Position + lift, radius, -ctx.up * state.length, ctx.groundParams)
		if hit and hit.Normal:Dot(ctx.up) < 0.2 then
			hit = nil -- a wall or very steep face is not ground
		end
		state.hit = hit
		state.spring = 0
		state.driveShare = 0

		local strutPush = 0
		if strut then
			-- how far the strut is squeezed and what its spring is pushing with (spring plus damper, like
			-- SpringConstraint does), tracked every frame so the damper has a speed even right after a landing
			local length = strut.CurrentLength
			local rate = if state.strutLength then (length - state.strutLength) / math.max(ctx.dt, 1 / 240) else 0
			state.strutLength = length
			state.compression = strut.FreeLength - length
			strutPush = math.max(strut.Stiffness * state.compression - strut.Damping * rate, 0)
		end

		if hit then
			ctx.groundNormal += hit.Normal
			ctx.groundedWheels += 1
			if wheel:GetAttribute("Driven") then
				ctx.drivenGrounded += 1
			end
			if strut then
				state.pointVelocity = wheel:GetVelocityAtPosition(hit.Position)
				state.spring = strutPush
			else
				state.compression = state.length - hit.Distance
				state.pointVelocity = (if state.arm then wheel else ctx.body):GetVelocityAtPosition(hit.Position)
				state.spring = math.max(
					state.stiffness * state.compression - state.damping * state.pointVelocity:Dot(hit.Normal),
					0
				)
			end
		end
	end

	-- steered wheels behind this line turn the opposite way, so rear-wheel steering turns the right way
	ctx.steerPivot = if fixedCount > 0 then fixedZ / fixedCount else centre.Z

	-- wheelbase: steered axle to fixed axle (or, failing that, how far apart the wheels are)
	ctx.wheelbase = math.max(zMax - zMin, 6)
	if steerCount > 0 and fixedCount > 0 then
		ctx.wheelbase = math.max(math.abs(steerZ / steerCount - fixedZ / fixedCount), 1)
	end

	-- pass 2: anti-roll bars. On each axle the more compressed side is pushed back out and the
	-- other side relaxed by the same amount, so total support is unchanged but roll is resisted.
	local axles = {}
	for _, wheel in wheels do
		local state = ctx.state[wheel]
		if state.hit and not state.strut and math.abs(state.localX - ctx.centreX) > CENTRE_BAND then
			local axle = axles[state.axle]
			if not axle then
				axle = { left = {}, right = {} }
				axles[state.axle] = axle
			end
			local side = if state.localX < ctx.centreX then axle.left else axle.right
			table.insert(side, state)
		end
	end
	local barStiffness = meanStiffness * Config.Tyre.AntiRoll
	for _, axle in axles do
		if #axle.left > 0 and #axle.right > 0 then
			local transfer = barStiffness * (meanCompression(axle.left) - meanCompression(axle.right))
			for _, state in axle.left do
				state.spring = math.max(state.spring + transfer / #axle.left, 0)
			end
			for _, state in axle.right do
				state.spring = math.max(state.spring - transfer / #axle.right, 0)
			end
		end
	end

	-- pass 3: differential. Blend an even split with a split by load, so a wheel that is
	-- unloaded in a corner (or barely touching) gets less of the drive force.
	local drivenLoad = 0
	for _, wheel in wheels do
		local state = ctx.state[wheel]
		if state.hit and wheel:GetAttribute("Driven") then
			drivenLoad += state.spring
		end
	end
	for _, wheel in wheels do
		local state = ctx.state[wheel]
		if state.hit and wheel:GetAttribute("Driven") then
			local even = 1 / ctx.drivenGrounded
			local byLoad = if drivenLoad > 0 then state.spring / drivenLoad else even
			state.driveShare = (1 - drive.DiffBias) * even + drive.DiffBias * byLoad
		end
	end
end

function Wheel.step(ctx, wheel: BasePart, dt: number)
	local force = Util.force(ctx, wheel)
	if not force then
		return
	end
	local state = Util.state(ctx, wheel)
	local drive = Config.Drive
	local tyre = Config.Tyre
	state.skid = 0 -- how hard the tyre slides, 0..1, for the smoke and skid sound (VehicleEffects)

	-- steering: smoothed toward the input, then Ackermann-corrected for this wheel's position.
	-- Kept up to date even in the air so the visuals follow it.
	local steerAngle = 0
	if wheel:GetAttribute("Steers") then
		local speedFraction = math.clamp(ctx.speed / drive.SteerFadeSpeed, 0, 1)
		local maxAngle = drive.MaxSteerAngle + (drive.MinSteerAngle - drive.MaxSteerAngle) * speedFraction
		maxAngle = math.min(maxAngle * ctx.steerAngleScale, math.rad(60))
		local current = state.angle or 0
		local target = -ctx.steer * maxAngle
		local response = drive.SteerResponse * ctx.steerResponseScale
		state.angle = current + (target - current) * math.min(1, dt * response)
		steerAngle = ackermann(state.angle, state.localX - ctx.centreX, ctx.wheelbase)
		if state.localZ > ctx.steerPivot then
			steerAngle = -steerAngle
		end
	end
	Telemetry.recordSteer(wheel, steerAngle)

	local hit = state.hit
	if not hit then
		force.Force = Vector3.zero
		return
	end

	local normal = hit.Normal
	local load = state.spring
	local sprungMass = state.sprungMass
	local pointVelocity = state.pointVelocity
	-- the push up out of the ground: the raycast spring's, or nothing for a strut wheel (the ground itself holds it up)
	local support = if state.strut then Vector3.zero else normal * load

	-- the direction this wheel rolls in: body forward flattened onto the ground, then steered. A wheel
	-- on an arm rolls along its own axle instead (axle x ground normal), the way round RollSign says.
	local forward
	-- a towed wheel goes by its own axle too: the trailer's core may face any way relative to the tow
	if state.arm or ctx.passive then
		local roll = wheel.CFrame.RightVector:Cross(normal) * (wheel:GetAttribute("RollSign") or 1)
		if roll.Magnitude < MIN_ROLL then
			force.Force = support -- axle pointing at the ground: no rolling direction, just support
			return
		end
		forward = roll.Unit
	else
		forward = ctx.forward - normal * ctx.forward:Dot(normal)
		forward = if forward.Magnitude > 1e-3 then forward.Unit else ctx.forward
	end
	if steerAngle ~= 0 then
		forward = CFrame.fromAxisAngle(normal, steerAngle):VectorToWorldSpace(forward)
	end
	local right = forward:Cross(normal)

	local rolling = pointVelocity:Dot(forward)
	local sliding = pointVelocity:Dot(right)
	local throttle = ctx.throttle

	local skidding = Config.Effects.Skid
	state.skid = math.clamp(
		(math.abs(sliding) - skidding.MinSideSpeed) / math.max(skidding.FullSideSpeed - skidding.MinSideSpeed, 0.1),
		0,
		1
	)

	-- engine drive, shared out by the differential
	local longitudinal = 0
	if throttle ~= 0 and wheel:GetAttribute("Driven") then
		local cap = math.max(ctx.topSpeed * (if throttle > 0 then 1 else drive.ReverseSpeedFraction), 1)
		local approachingCap = if rolling * throttle > 0 then math.abs(rolling) / cap else 0
		longitudinal = throttle * ctx.driveForce * state.driveShare * (1 - math.clamp(approachingCap, 0, 1))
	end

	-- rolling resistance, coasting drag and braking (every wheel, driven or not)
	local drag = drive.RollingResistance
	if math.abs(throttle) < 0.05 and not ctx.passive then -- a trailer rolls freely
		drag += drive.CoastBrake
	end
	longitudinal -= rolling * drag * sprungMass

	local maxBrake = drive.BrakeAccel * sprungMass
	local stopForce = rolling * sprungMass / math.max(dt, 1 / 240)
	if throttle * rolling < -0.5 then
		longitudinal -= math.clamp(stopForce, -maxBrake, maxBrake) * math.abs(throttle)
	end

	-- handbrake: the wheels that don't steer lock up and lose most of their grip
	local gripScale = 1
	if ctx.handbrake and state.axle ~= "front" then
		gripScale = ctx.handbrakeGrip
		longitudinal -= math.clamp(stopForce, -maxBrake, maxBrake)
	end

	-- grip available: friction coefficient falls a little as the wheel gets heavier
	local loadRatio = math.clamp((state.restLoad / math.max(load, 1)) ^ tyre.LoadSensitivity, 0.7, 1.4)
	local surfaceGrip = if onRoad(hit.Instance) then tyre.RoadGrip else 1
	local limit = drive.Friction * (wheel:GetAttribute("Grip") or 1) * surfaceGrip * loadRatio * load * gripScale
	if limit < 1e-3 then
		force.Force = support
		return
	end

	-- sideways force from the slip angle. The cap stops it ever cancelling more than a fraction
	-- of the sideways speed in one physics step, which keeps the stiff curve numerically stable.
	local slip = math.atan2(sliding, math.abs(rolling) + tyre.SlipSoftening)
	local curve = -limit * (wheel:GetAttribute("SideGrip") or 1) * math.sin(tyre.ShapeC * math.atan(tyre.StiffnessB * slip))
	local cap = sprungMass * math.abs(sliding) * math.min(tyre.MaxLateralRate, 0.5 / math.max(dt, 1 / 240))
	local lateral = math.clamp(curve, -cap, cap)
	if ctx.passive then
		-- full grip on a towed wheel levers the tow vehicle round whenever the trailer is at an angle
		lateral *= if state.caster then 0 else Config.Hitch.TowedGrip
		if state.caster then
			state.skid = 0
		end
	end

	-- friction circle: drive/brake and cornering share the same grip
	local horizontal = forward * longitudinal + right * lateral
	local demand = horizontal.Magnitude
	if demand > limit then
		local sliding01 = math.clamp((demand / limit - 1) / 0.35, 0, 1)
		state.skid = math.max(state.skid, sliding01) -- locked brakes and hard launches smoke too
		horizontal *= (limit / demand) * (1 - tyre.SlideLoss * sliding01)
	end

	force.Force = support + horizontal
end

return Wheel