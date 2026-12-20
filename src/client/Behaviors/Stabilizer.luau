--[[
	Stabilizer behaviour
	A gyro for any vehicle: it pulls the vehicle level and damps its spin, so a plane holds the horizon
	hands-off, a rotor craft settles, and a car that gets airborne lands on its wheels instead of tumbling.

	  level     "up" is pulled toward a target up: the world's while airborne, leaned toward the ground
	            under the wheels (the average of their ray normals) while driving, so it never fights a slope
	  damping   spin is slowed on every axis

	Keys you hold take their axis back: pitch (Z / X) frees pitch, roll (A / D while airborne) frees roll,
	yaw (Q / E, or steering on the ground) frees yaw. With every wheel down it keeps only
	Config.Stabilizer.GroundFactor of its strength, because the suspension already does most of the work.
	Several stabilizers add up, up to the caps in Config.Stabilizer.

	It writes ctx.stabilizerAccel, an angular acceleration in the vehicle's own axes (X = pitch up,
	Y = yaw left, Z = roll left, the same as Flight). Flight turns it into torque with Stabilizer.torque,
	whether or not the vehicle has wings. It has no per-part step: there is nothing to push, and it
	must run after the wheels, because it reads where they touch the ground.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Settings = require(Shared.Settings)

local Stabilizer = {}

-- The way "up" should point: the world's, leaned toward the ground under the wheels in proportion to
-- how many of them are touching it
local function targetUp(ctx, grounded: number): Vector3
	if grounded <= 0 then
		return Vector3.yAxis
	end
	local total = Vector3.zero
	for _, wheel in ctx.scan.modules.wheel do
		local state = ctx.state[wheel]
		if state and state.hit then
			total += state.hit.Normal
		end
	end
	if total.Magnitude < 1e-3 then
		return Vector3.yAxis
	end
	local blended = Vector3.yAxis:Lerp(total.Unit, grounded)
	return if blended.Magnitude > 0.1 then blended.Unit else Vector3.yAxis
end

function Stabilizer.prepare(ctx, stabilizers)
	if #stabilizers == 0 or not Settings.get(ctx.vehicle, "Stabilizer") then
		return -- none fitted, or switched off in the Settings menu (ctx.stabilizerAccel stays zero)
	end
	local settings = Config.Stabilizer

	local strength, damping = 0, 0
	for _, part in stabilizers do
		strength += part:GetAttribute("Strength") or settings.DefaultStrength
		damping += part:GetAttribute("Damping") or settings.DefaultDamping
	end
	strength = math.min(strength, settings.MaxStrength)
	-- never ask for more damping than would stop the spin dead within one frame
	damping = math.min(damping, settings.MaxDamping, 0.8 / math.max(ctx.dt, 1 / 240))

	-- 0 in the air, 1 with every wheel down: it eases off as the wheels take over
	local grounded = if ctx.wheelCount == 0 then 0 else ctx.groundedWheels / ctx.wheelCount
	local scale = 1 - grounded * (1 - settings.GroundFactor)

	-- how far, and about which axis, "up" has to turn to reach the target
	local up = ctx.up
	local target = targetUp(ctx, grounded)
	local cross = up:Cross(target)
	local angle = math.atan2(cross.Magnitude, up:Dot(target))
	local axis = Vector3.zero
	if cross.Magnitude > 1e-4 then
		axis = cross.Unit
	elseif up:Dot(target) < 0 then
		axis = ctx.forward -- exactly upside down: roll back over, any axis would do
	end
	-- its Y part is always 0 (the axis is square to "up"), so levelling never yaws the vehicle
	local level = ctx.cf:VectorToObjectSpace(axis * math.min(angle, settings.MaxAngle)) * strength * scale

	-- an axis the driver is working is theirs: no levelling and no damping on it
	local deadzone = settings.InputDeadzone
	local airborne = ctx.groundedWheels == 0
	local steering = math.abs(ctx.steer) > deadzone
	local pitchHeld = math.abs(ctx.pitch) > deadzone
	local rollHeld = airborne and steering
	local yawHeld = math.abs(ctx.yaw) > deadzone or (not airborne and steering)

	local spin = ctx.cf:VectorToObjectSpace(ctx.body.AssemblyAngularVelocity)
	local rate = damping * scale
	local accel = Vector3.new(
		if pitchHeld then 0 else level.X - spin.X * rate,
		if yawHeld then 0 else -spin.Y * rate,
		if rollHeld then 0 else level.Z - spin.Z * rate
	)
	if accel.Magnitude > settings.MaxAccel then
		accel = accel.Unit * settings.MaxAccel
	end
	ctx.stabilizerAccel = accel
end

-- World-space torque for this frame's acceleration, using the same crude inertia as Flight
function Stabilizer.torque(ctx): Vector3
	local accel = ctx.stabilizerAccel
	if not accel then
		return Vector3.zero
	end
	local inertia = ctx.mass * Config.Flight.InertiaRadius ^ 2
	return ctx.cf:VectorToWorldSpace(accel) * inertia
end

return Stabilizer