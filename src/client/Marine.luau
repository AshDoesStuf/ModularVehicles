--[[
	Marine
	Everything that happens to the driven vehicle in terrain water:

	  Boat Motor   pushes along the nose while its propeller is under water (W / S), and steers it
	  Rudder       turns the boat, more the faster it moves
	  trim         holds the hull level
	  water drag   slows the hull, stops it sliding sideways and calms bobbing and spinning

	Floating itself is Roblox's own buoyancy: parts lighter than water float, so a Float is just a very
	light part and needs no script.

	Forces are applied as impulses at the height of the centre of mass, so a motor bolted low on the
	stern doesn't lift the bow or roll the boat over.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)

local Telemetry = require(script.Parent.Telemetry)

local Marine = {}

local Cell = 4 -- terrain voxel size
local Column = 8 -- voxels read upward when looking for the surface

-- Height of the water surface above a submerged point, or nil if the point is dry
function Marine.surface(point: Vector3): number?
	local x = math.floor(point.X / Cell) * Cell
	local z = math.floor(point.Z / Cell) * Cell
	local bottom = (math.floor(point.Y / Cell) - 1) * Cell
	local region = Region3.new(Vector3.new(x, bottom, z), Vector3.new(x + Cell, bottom + Column * Cell, z + Cell))
	local materials, occupancy = workspace.Terrain:ReadVoxels(region, Cell)
	local surface = nil
	for i = 1, Column do
		if materials[1][i][1] == Enum.Material.Water then
			local fill = occupancy[1][i][1]
			surface = bottom + (i - 1) * Cell + Cell * (if fill > 0 then fill else 1)
		elseif surface or i > 2 then
			break -- past the top of the water, or the point's own voxel is dry
		end
	end
	return if surface and point.Y < surface then surface else nil
end

-- how much of the hull's underside is in the water, 0..1
local function wetness(centre: CFrame, size: Vector3): number
	local half = size / 2
	local wet = 0
	for _, corner in { Vector3.new(0, -1, 0), Vector3.new(-1, -1, -1), Vector3.new(1, -1, -1), Vector3.new(-1, -1, 1), Vector3.new(1, -1, 1) } do
		if Marine.surface(centre:PointToWorldSpace(corner * half)) then
			wet += 1
		end
	end
	return wet / 5
end

local function flat(v: Vector3): Vector3?
	local out = Vector3.new(v.X, 0, v.Z)
	return if out.Magnitude > 0.01 then out.Unit else nil
end

function Marine.step(ctx)
	local tune = Config.Water
	local dt = math.min(ctx.dt, 1 / 30) -- a lag spike must not fire the boat off
	local body = ctx.body
	local modules = ctx.scan.modules

	-- recorded before the dry-land return below, so they still move out of the water
	for _, kind in { "boatmotor", "rudder" } do
		for _, part in modules[kind] do
			Telemetry.recordMarine(part, ctx.throttle, ctx.steer)
		end
	end

	local centre, size = ctx.vehicle:GetBoundingBox()
	local wet = wetness(centre, size)
	local motors = {}
	for _, motor in modules.boatmotor do
		if Marine.surface(motor.Position - ctx.up * (motor.Size.Y * 0.45)) then
			table.insert(motors, motor)
		end
	end
	local forward = flat(ctx.forward)
	if not forward or (wet == 0 and #motors == 0) then
		return
	end
	local right = forward:Cross(Vector3.new(0, 1, 0))
	local velocity = ctx.velocity
	local ahead, sideways = velocity:Dot(forward), velocity:Dot(right)
	local mass = ctx.mass
	local centreOfMass = body.AssemblyCenterOfMass

	-- motors. Roblox's water drags hard, by an amount that depends on the hull, so a fixed thrust can
	-- leave a boat crawling. While it is short of its top speed the power winds up instead.
	local top = 0
	for _, motor in motors do
		top = math.max(top, motor:GetAttribute("MaxSpeed") or 60)
	end
	top *= if ctx.throttle < 0 then tune.Reverse else math.abs(ctx.throttle)
	top = math.max(top * ctx.boost, 1)
	-- speed in the direction of the throttle (negative while still going the other way)
	local along = ahead * math.sign(ctx.throttle)
	local power = ctx.boatPower or 1
	if ctx.throttle ~= 0 and #motors > 0 then
		power = math.clamp(power + math.clamp((top - along) / top, -1, 1) * tune.WindUp * dt, 1, tune.MaxPower)
	else
		power = 1
	end
	ctx.boatPower = power
	-- eases off over the last tenth of the top speed
	local ease = math.clamp((top - along) / (top * 0.1), 0, 1)
	for _, motor in motors do
		-- capped, so a big motor on a tiny boat isn't a rocket
		local thrust = math.min((motor:GetAttribute("Thrust") or 0) * power, mass * tune.MaxAccel)
		local push = forward * (math.sign(ctx.throttle) * thrust * ease)
		-- its own place fore-aft and sideways, so a pair of motors balances and a lone off-centre one pulls
		local at = Vector3.new(motor.Position.X, centreOfMass.Y, motor.Position.Z)
		motor:ApplyImpulseAtPosition(push * dt, at)
	end

	if wet == 0 then
		return
	end

	-- drag: easy to go forward, hard to go sideways
	local function damp(rate: number): number
		return math.min(rate * wet * dt, 0.5)
	end
	body:ApplyImpulse(-(
		forward * (ahead * damp(tune.Drag))
		+ right * (sideways * damp(tune.SideDrag))
		+ Vector3.new(0, velocity.Y * damp(tune.BobDamping), 0)
	) * mass)

	-- trim: hold the hull level, or drag under the boat noses it down at speed
	if ctx.up.Y > 0.3 then -- a capsized boat is left alone (Y flips it)
		local spin = body.AssemblyAngularVelocity
		local tilt = ctx.up:Cross(Vector3.new(0, 1, 0)) -- axis that turns it upright, length = sine of the lean
		local correction = tilt * tune.Level - Vector3.new(spin.X, 0, spin.Z) * tune.LevelDamping
		local spread = (size.X * size.X + size.Z * size.Z) / 12
		body:ApplyAngularImpulse(correction * (mass * spread * wet * dt))
	end

	-- steering: work out the turn rate wanted and push towards it, which also stops spinning
	local turn = 0
	if #motors > 0 and ctx.throttle ~= 0 then
		turn += tune.MotorTurn * math.sign(ctx.throttle)
	end
	for _, rudder in modules.rudder do
		if Marine.surface(rudder.Position - ctx.up * (rudder.Size.Y * 0.45)) then
			turn += (rudder:GetAttribute("Turning") or 1) * tune.RudderTurn * math.clamp(ahead / tune.RudderSpeed, -1, 1)
		end
	end
	local wanted = -ctx.steer * math.clamp(turn, -tune.MaxTurn, tune.MaxTurn)
	local inertia = mass * (size.X * size.X + size.Z * size.Z) / 12
	local change = wanted - body.AssemblyAngularVelocity.Y
	body:ApplyAngularImpulse(Vector3.new(0, change * inertia * damp(tune.TurnResponse), 0))
end

return Marine
