--[[
	Marine
	Everything that happens to the driven vehicle in terrain water:

	  Boat Motor   pushes along the nose while its propeller is under water (W / S), and steers it
	  Rudder       turns the boat, more the faster it moves
	  water drag   slows the hull, stops it sliding sideways and calms bobbing and spinning

	Floating itself is Roblox's own buoyancy: parts lighter than water float, so a Float is just a very
	light part and needs no script.

	Forces are applied as impulses at the height of the centre of mass, so a motor bolted low on the
	stern doesn't lift the bow or roll the boat over.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)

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

	-- motors
	for _, motor in motors do
		local top = math.max(motor:GetAttribute("MaxSpeed") or 90, 1)
		local fade = if ahead * ctx.throttle > 0 then math.clamp(1 - math.abs(ahead) / top, 0, 1) else 1
		local reverse = if ctx.throttle < 0 then tune.Reverse else 1
		-- capped, so one motor on a tiny boat isn't a rocket
		local thrust = math.min(motor:GetAttribute("Thrust") or 0, mass * tune.MaxAccel)
		local push = forward * (ctx.throttle * reverse * thrust * fade * ctx.boost)
		local at = Vector3.new(motor.Position.X, centreOfMass.Y, motor.Position.Z)
		-- its own place fore-aft and sideways, so a pair of motors balances and a lone off-centre one pulls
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
