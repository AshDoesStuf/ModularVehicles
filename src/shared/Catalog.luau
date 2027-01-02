--[[
	Catalog
	Data-only definitions of everything the player can build with.

	Bodies   - the core a vehicle starts from: a small anchored-while-building block with the
	           driver seat on top. Everything else is built outwards from it.
	Blocks   - plain structural pieces. Whole-stud sizes, so they snap flush on the build grid.
	Modules  - parts that do something. `Module` becomes the part's `Kind` attribute and decides
	           which behaviour drives it; `Attributes` are copied onto the part, so tuning a
	           module is just editing numbers here.

	Every item attaches to any flat face of any part already on the vehicle.

	Axis: which local axis of the item points away from the surface it is mounted on.
	      "X" -> wheels, wings, propellers, jets (axle / span / thrust axis)
	      "Y" -> blocky things that simply sit on a face (the default)

	Mirrorable: placing it also places a copy on the other side of the vehicle when Mirror is on.

	To add a module: add an entry to `modules` and to `moduleOrder`, add its Kind to
	VehicleScan.KINDS and write a behaviour (see README). To add a block, just add it to
	`blocks` and `blockOrder`.
]]

local Catalog = {}

-- Sizes are whole studs so the grid lines up with them
Catalog.Bodies = {
	core = { Name = "Core", Size = Vector3.new(2, 1, 2), Color = Color3.fromRGB(96, 130, 182) },
	chassis = { Name = "Chassis", Size = Vector3.new(4, 1, 6), Color = Color3.fromRGB(182, 120, 96) },
	deck = { Name = "Deck", Size = Vector3.new(6, 1, 10), Color = Color3.fromRGB(120, 168, 110) },
}

local blocks = {
	block = {
		Module = "block",
		Name = "Block",
		Mirrorable = true,
		Size = Vector3.new(2, 2, 2),
		Color = Color3.fromRGB(150, 156, 168),
	},
	slab = {
		Module = "block",
		Name = "Slab",
		Mirrorable = true,
		Size = Vector3.new(2, 1, 2),
		Color = Color3.fromRGB(128, 136, 150),
	},
	panel = {
		Module = "block",
		Name = "Panel",
		Mirrorable = true,
		Size = Vector3.new(4, 1, 4),
		Color = Color3.fromRGB(170, 120, 100),
	},
	beam = {
		Module = "block",
		Name = "Beam",
		Mirrorable = true,
		Size = Vector3.new(1, 1, 4),
		Color = Color3.fromRGB(110, 150, 120),
	},
	long_beam = {
		Module = "block",
		Name = "Long Beam",
		Mirrorable = true,
		Size = Vector3.new(1, 1, 8),
		Color = Color3.fromRGB(100, 135, 175),
	},
	small_cube = {
		Module = "block",
		Name = "Small Cube",
		Mirrorable = true,
		Size = Vector3.new(1, 1, 1),
		Color = Color3.fromRGB(150, 156, 168),
	},
	plate = {
		Module = "block",
		Name = "Plate",
		Mirrorable = true,
		Size = Vector3.new(2, 0.5, 2),
		Color = Color3.fromRGB(128, 136, 150),
	},
	big_plate = {
		Module = "block",
		Name = "Big Plate",
		Mirrorable = true,
		Size = Vector3.new(4, 0.5, 4),
		Color = Color3.fromRGB(128, 136, 150),
	},
	rod = {
		Module = "block",
		Name = "Rod",
		Mirrorable = true,
		Size = Vector3.new(0.5, 0.5, 4),
		Color = Color3.fromRGB(110, 150, 120),
	},
	post = {
		Module = "block",
		Name = "Post",
		Mirrorable = true,
		Size = Vector3.new(1, 4, 1),
		Color = Color3.fromRGB(110, 150, 120),
	},
	girder = {
		Module = "block",
		Name = "Girder",
		Mirrorable = true,
		Size = Vector3.new(2, 2, 8),
		Color = Color3.fromRGB(100, 135, 175),
	},
	plank = {
		Module = "block",
		Name = "Plank",
		Mirrorable = true,
		Size = Vector3.new(2, 1, 8),
		Color = Color3.fromRGB(170, 120, 100),
	},
	wall = {
		Module = "block",
		Name = "Wall",
		Mirrorable = true,
		Size = Vector3.new(4, 4, 1),
		Color = Color3.fromRGB(170, 120, 100),
	},
	big_panel = {
		Module = "block",
		Name = "Big Panel",
		Mirrorable = true,
		Size = Vector3.new(8, 1, 8),
		Color = Color3.fromRGB(170, 120, 100),
	},
	-- an open lattice: much lighter than a solid block of the same size, but weaker. A "shape" with no
	-- slopes (a TrussPart is always 2 x 2 across, so only its length can change)
	truss = {
		Module = "shape",
		Name = "Truss",
		Mirrorable = true,
		Class = "TrussPart",
		NoBrace = true,
		Size = Vector3.new(2, 2, 8),
		Slopes = {},
		-- the Edit tool can change its length only, in Step studs
		Stretch = { Min = 4, Max = 32, Step = 2 },
		Density = 0.35, -- times the material's
		Toughness = 0.7,
		Color = Color3.fromRGB(150, 156, 168),
	},
	-- sloped pieces (see Shapes). They come in fixed sizes: G turns them, the Edit tool only moves them
	wedge = {
		Module = "shape",
		Name = "Wedge",
		Mirrorable = true,
		Class = "WedgePart",
		Size = Vector3.new(2, 2, 2),
		Slopes = { Vector3.new(0, 1, -1) },
		Color = Color3.fromRGB(150, 156, 168),
	},
	long_wedge = {
		Module = "shape",
		Name = "Long Wedge",
		Mirrorable = true,
		Class = "WedgePart",
		Size = Vector3.new(2, 2, 4),
		Slopes = { Vector3.new(0, 2, -1) },
		Color = Color3.fromRGB(150, 156, 168),
	},
	low_wedge = {
		Module = "shape",
		Name = "Low Wedge",
		Mirrorable = true,
		Class = "WedgePart",
		Size = Vector3.new(2, 1, 4),
		Slopes = { Vector3.new(0, 4, -1) },
		Color = Color3.fromRGB(150, 156, 168),
	},
	corner_wedge = {
		Module = "shape",
		Name = "Corner Wedge",
		Mirrorable = true,
		Class = "CornerWedgePart",
		Size = Vector3.new(2, 2, 2),
		Slopes = { Vector3.new(-1, 1, 0), Vector3.new(0, 1, 1) },
		Color = Color3.fromRGB(150, 156, 168),
	},
	wedge_beam = {
		Module = "shape",
		Name = "Wedge Beam",
		Mirrorable = true,
		Union = "beam",
		Size = Vector3.new(1, 1, 4),
		Slopes = { Vector3.new(0, 1, -1), Vector3.new(0, 1, 1) },
		Color = Color3.fromRGB(150, 156, 168),
	},
	small_wedge = {
		Module = "shape",
		Name = "Small Wedge",
		Mirrorable = true,
		Class = "WedgePart",
		Size = Vector3.new(1, 1, 1),
		Slopes = { Vector3.new(0, 1, -1) },
		Color = Color3.fromRGB(150, 156, 168),
	},
	big_wedge = {
		Module = "shape",
		Name = "Big Wedge",
		Mirrorable = true,
		Class = "WedgePart",
		Size = Vector3.new(4, 2, 4),
		Slopes = { Vector3.new(0, 2, -1) },
		Color = Color3.fromRGB(150, 156, 168),
	},
	steep_wedge = {
		Module = "shape",
		Name = "Steep Wedge",
		Mirrorable = true,
		Class = "WedgePart",
		Size = Vector3.new(2, 4, 2),
		Slopes = { Vector3.new(0, 1, -2) },
		Color = Color3.fromRGB(150, 156, 168),
	},
	small_corner = {
		Module = "shape",
		Name = "Small Corner",
		Mirrorable = true,
		Class = "CornerWedgePart",
		Size = Vector3.new(1, 1, 1),
		Slopes = { Vector3.new(-1, 1, 0), Vector3.new(0, 1, 1) },
		Color = Color3.fromRGB(150, 156, 168),
	},
	long_corner = {
		Module = "shape",
		Name = "Long Corner",
		Mirrorable = true,
		Class = "CornerWedgePart",
		Size = Vector3.new(2, 2, 4),
		Slopes = { Vector3.new(-1, 1, 0), Vector3.new(0, 2, 1) },
		Color = Color3.fromRGB(150, 156, 168),
	},
	inner_corner = {
		Module = "shape",
		Name = "Inner Corner",
		Mirrorable = true,
		Union = "inner",
		NoBrace = true, -- no flat slanted face to lie on
		Size = Vector3.new(2, 2, 2),
		Slopes = { Vector3.new(-1, 1, 0), Vector3.new(0, 1, -1) },
		Color = Color3.fromRGB(150, 156, 168),
	},
	quarter_round = {
		Module = "shape",
		Name = "Quarter Round",
		Mirrorable = true,
		Union = "quarter",
		NoBrace = true, -- no flat slanted face to lie on
		Size = Vector3.new(2, 2, 2),
		Slopes = { Vector3.new(0, 1, -1) },
		Color = Color3.fromRGB(150, 156, 168),
	},
	half_round = {
		Module = "shape",
		Name = "Half Round",
		Mirrorable = true,
		Union = "half",
		NoBrace = true, -- no flat slanted face to lie on
		Size = Vector3.new(2, 1, 2),
		Slopes = { Vector3.new(0, 1, 0) },
		Color = Color3.fromRGB(150, 156, 168),
	},
	long_wedge_beam = {
		Module = "shape",
		Name = "Long Wedge Beam",
		Mirrorable = true,
		Union = "beam",
		Size = Vector3.new(1, 1, 8),
		Slopes = { Vector3.new(0, 1, -1), Vector3.new(0, 1, 1) },
		Color = Color3.fromRGB(150, 156, 168),
	},
}

-- The moving half of a joint (see server/Hinges). `Offset` is where the head sits relative to its
-- base at rest, and the head's own turn; the joint pivots through the head's centre.
local ROUND_HEAD = {
	Shape = Enum.PartType.Cylinder,
	Size = Vector3.new(2, 1, 1), -- a drum lying along the base's X axis
	Offset = CFrame.new(0, 1, 0),
	Color = Color3.fromRGB(70, 74, 86),
}
local BLOCK_HEAD = {
	Size = Vector3.new(2, 1, 2),
	Offset = CFrame.new(0, 1, 0),
	Color = Color3.fromRGB(70, 74, 86),
}
local DISC_HEAD = {
	Shape = Enum.PartType.Cylinder,
	Size = Vector3.new(1, 2, 2), -- a disc: its length (X) is turned to point up out of the base
	Offset = CFrame.new(0, 1, 0) * CFrame.Angles(0, 0, math.pi / 2),
	Color = Color3.fromRGB(70, 74, 86),
}

local modules = {
	wheel = {
		Module = "wheel",
		Name = "Wheel",
		Mirrorable = true,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.2, 3.2, 3.2),
		Axis = "X",
		Color = Color3.fromRGB(35, 35, 40),
		Attributes = { Radius = 1.6, Driven = false, Steers = false },
	},
	small_wheel = {
		Module = "wheel",
		Name = "Small Wheel",
		Mirrorable = true,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.8, 2.2, 2.2),
		Axis = "X",
		Color = Color3.fromRGB(35, 35, 40),
		Attributes = { Radius = 1.1, Driven = false, Steers = false },
	},
	offroad_wheel = {
		Module = "wheel",
		Name = "Off-road Wheel",
		Mirrorable = true,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(2, 4.8, 4.8),
		Axis = "X",
		Color = Color3.fromRGB(55, 45, 35),
		Attributes = { Radius = 2.4, Driven = false, Steers = false, Grip = 1.15 },
	},
	slick_wheel = {
		Module = "wheel",
		Name = "Slick Wheel",
		Mirrorable = true,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(2, 3.2, 3.2),
		Axis = "X",
		Color = Color3.fromRGB(20, 20, 24),
		Attributes = { Radius = 1.6, Driven = false, Steers = false, Grip = 1.4 },
	},
	drift_wheel = {
		Module = "wheel",
		Name = "Drift Wheel",
		Mirrorable = true,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.2, 3.2, 3.2),
		Axis = "X",
		Color = Color3.fromRGB(120, 40, 40),
		Attributes = { Radius = 1.6, Driven = false, Steers = false, SideGrip = 0.55 },
	},
	engine = {
		Module = "engine",
		Name = "Engine",
		Size = Vector3.new(3, 2.4, 4),
		Axis = "Y",
		Color = Color3.fromRGB(150, 60, 55),
		Material = Enum.Material.Metal,
		-- Thrust is a plain force, split between the driven wheels. It does not scale with the
		-- vehicle's weight, so a heavier build wants more engines (they add up).
		Attributes = { Thrust = 6000, TopSpeed = 110 },
	},
	transmission = {
		Module = "transmission",
		Name = "Transmission",
		Size = Vector3.new(2, 1.4, 2.6),
		Axis = "Y",
		Color = Color3.fromRGB(170, 140, 60),
		Material = Enum.Material.Metal,
		-- Automatic gearbox: `Gears` ratios spread from LowRatio (launch) to HighRatio (cruise).
		-- Low ratio = more pull, lower top speed; high ratio = the opposite. Without one the
		-- engine drives the wheels directly at reduced force and top speed (Config.Drive.DirectDrive).
		Attributes = { Gears = 4, LowRatio = 1.6, HighRatio = 0.85 },
	},
	track = {
		Module = "track",
		Name = "Track",
		Mirrorable = true,
		KeepUp = true,
		Size = Vector3.new(1.6, 2.4, 10),
		Axis = "X",
		Color = Color3.fromRGB(45, 45, 48),
		Material = Enum.Material.DiamondPlate,
	},
	hoverpad = {
		Module = "hoverpad",
		Name = "Hover Pad",
		Mirrorable = true,
		KeepUp = true,
		Size = Vector3.new(3, 0.8, 3),
		Axis = "X",
		Color = Color3.fromRGB(70, 150, 190),
		Material = Enum.Material.Metal,
		Attributes = { HoverHeight = 5 },
	},
	wing = {
		Module = "wing",
		Name = "Wing",
		Mirrorable = true,
		KeepUp = true, -- top face up on both sides of the vehicle, so mirrored wings match (see Placement)
		Size = Vector3.new(10, 0.35, 4),
		Axis = "X",
		Color = Color3.fromRGB(210, 215, 225),
		Attributes = { Area = 36 },
	},
	propeller = {
		Module = "propeller",
		Name = "Propeller",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, 5, 5),
		Axis = "X",
		Color = Color3.fromRGB(120, 90, 160),
		Attributes = { Thrust = 7000 },
	},
	jet = {
		Module = "jet",
		Name = "Jet Engine",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(5, 2.6, 2.6),
		Axis = "X",
		Color = Color3.fromRGB(90, 96, 110),
		Material = Enum.Material.Metal,
		-- more thrust than a propeller and it keeps pushing at far higher speeds
		Attributes = { Thrust = 6500, MaxSpeed = 420 },
	},
	thruster = {
		Module = "thruster",
		Name = "Thruster",
		Mirrorable = true,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.4, 1, 1),
		Axis = "X", -- local +X is the nozzle: it pushes the vehicle toward -X, into the face it is mounted on
		Color = Color3.fromRGB(80, 86, 100),
		Material = Enum.Material.Metal,
		-- fires while its key is held (Control = a slot in Config.Thruster.Keys; thrusters on the same slot fire together)
		Attributes = { Thrust = 3000, Control = 1 },
	},
	boat_motor = {
		Module = "boatmotor",
		Name = "Boat Motor",
		Mirrorable = true,
		KeepUp = true,
		Size = Vector3.new(1.6, 2.6, 1.2),
		Axis = "X",
		Color = Color3.fromRGB(40, 90, 150),
		Material = Enum.Material.Metal,
		Attributes = { Thrust = 5000, MaxSpeed = 60 },
	},
	rudder = {
		Module = "rudder",
		Name = "Rudder",
		Mirrorable = true,
		KeepUp = true,
		Size = Vector3.new(1.6, 2.4, 0.3),
		Axis = "X",
		Color = Color3.fromRGB(190, 70, 50),
		Material = Enum.Material.Metal,
		Attributes = { Turning = 1 },
	},
	float = {
		Module = "float",
		Name = "Float",
		Mirrorable = true,
		KeepUp = true,
		Size = Vector3.new(3, 3, 8),
		Axis = "X",
		Color = Color3.fromRGB(235, 140, 40),
		-- far lighter than water (1), so Roblox's buoyancy holds a lot of weight up with it
		FloatDensity = 0.08,
	},
	spoiler = {
		Module = "spoiler",
		Name = "Spoiler",
		Size = Vector3.new(5, 0.4, 1.8),
		Axis = "Y",
		Color = Color3.fromRGB(30, 30, 36),
		-- pushes the car into the ground in proportion to speed squared: more grip, a bit more drag
		Attributes = { Area = 10, CL = 0.9 },
	},
	turbo = {
		Module = "turbo",
		Name = "Turbo",
		Size = Vector3.new(1.6, 1.6, 2.4),
		Axis = "Y",
		Color = Color3.fromRGB(70, 160, 220),
		Material = Enum.Material.Metal,
		-- hold the boost key: +Power thrust for Duration seconds, then Recharge seconds to refill.
		-- several turbos add their power and duration together.
		Attributes = { Power = 0.6, Duration = 3, Recharge = 7 },
	},
	handbrake = {
		Module = "handbrake",
		Name = "Handbrake",
		Size = Vector3.new(1, 1.4, 1),
		Axis = "Y",
		Color = Color3.fromRGB(200, 50, 50),
		-- while held, non-steering wheels keep only this fraction of their grip (so the rear slides)
		Attributes = { Grip = 0.3 },
	},
	spring_soft = {
		Module = "spring",
		Name = "Off-road Spring",
		Size = Vector3.new(1.2, 2, 1.2),
		Axis = "Y",
		Color = Color3.fromRGB(230, 190, 60),
		-- longer, softer suspension: smooths bumps and landings
		Attributes = { TravelBonus = 1.2, DampingBonus = 0 },
	},
	spring_sport = {
		Module = "spring",
		Name = "Sport Spring",
		Size = Vector3.new(1.2, 1.4, 1.2),
		Axis = "Y",
		Color = Color3.fromRGB(220, 90, 60),
		-- shorter, stiffer and better damped: flatter in corners, harsher over bumps
		Attributes = { TravelBonus = -0.5, DampingBonus = 0.15 },
	},
	hinge = {
		Module = "hinge",
		Name = "Hinge",
		Mirrorable = true,
		Size = Vector3.new(2, 1, 2),
		Axis = "Y",
		Color = Color3.fromRGB(120, 126, 140),
		Material = Enum.Material.Metal,
		-- A fixed base with a round head on top that swings about the base's X axis (G spins it on the
		-- face, so it can swing the other way). Build onto the head and that part swings with it.
		-- Channel picks the key pair (Config.Keys.Hinge); Speed is degrees per second.
		Attributes = { Channel = 1, MinAngle = -90, MaxAngle = 90, Speed = 60 },
		Head = ROUND_HEAD,
		Joint = { Type = "Hinge", Actuator = "Servo", Axis = "X" },
	},
	-- a hinge with its axis turned upright: swings left / right and holds where you leave it
	turntable = {
		Module = "hinge",
		Name = "Turntable",
		Mirrorable = true,
		Size = Vector3.new(2, 1, 2),
		Axis = "Y",
		Color = Color3.fromRGB(100, 110, 150),
		Material = Enum.Material.Metal,
		Attributes = { Channel = 1, MinAngle = -180, MaxAngle = 180, Speed = 60 },
		Head = DISC_HEAD,
		Joint = { Type = "Hinge", Actuator = "Servo", Axis = "Y" },
	},
	cannon = {
		Module = "cannon",
		Name = "Cannon",
		Mirrorable = true,
		Size = Vector3.new(1.4, 1.4, 3),
		Axis = "Y",
		Color = Color3.fromRGB(80, 86, 98),
		Material = Enum.Material.Metal,
		Attributes = { FireKey = 1 },
	},
	spike = {
		Module = "spike",
		Name = "Ram Spikes",
		Mirrorable = true,
		Size = Vector3.new(2, 0.5, 2),
		Axis = "Y",
		Color = Color3.fromRGB(80, 86, 98),
		Material = Enum.Material.Metal,
	},
	saw = {
		Module = "saw",
		Name = "Saw Blade",
		Mirrorable = true,
		Size = Vector3.new(1.4, 0.8, 1.4),
		Axis = "Y",
		Color = Color3.fromRGB(200, 120, 60),
		Material = Enum.Material.Metal,
		Attributes = { Activation = 1, FireKey = 1 },
	},
	flamethrower = {
		Module = "flamethrower",
		Name = "Flamethrower",
		Mirrorable = true,
		Size = Vector3.new(1.2, 2, 1.2),
		Axis = "Y",
		Color = Color3.fromRGB(180, 70, 50),
		Material = Enum.Material.Metal,
		Attributes = { Activation = 1, FireKey = 1 },
	},
	motor = {
		Module = "motor",
		Name = "Motor",
		Mirrorable = true,
		Size = Vector3.new(2, 1, 2),
		Axis = "Y",
		Color = Color3.fromRGB(200, 120, 60),
		Material = Enum.Material.Metal,
		-- Spins its head about the axis pointing out of the face it is mounted on (rotors, turrets,
		-- drive shafts). Hold its keys to speed up (one key) or slow down and reverse (the other); it
		-- keeps spinning when you let go. Speed is the top speed in degrees per second, Accel how
		-- quickly the keys change it (degrees per second per second).
		Attributes = { Channel = 1, Speed = 360, Accel = 180 },
		Head = DISC_HEAD,
		Joint = { Type = "Hinge", Actuator = "Motor", Axis = "Y" },
	},
	pivot = {
		Module = "pivot",
		Name = "Pivot",
		Mirrorable = true,
		Size = Vector3.new(2, 1, 2),
		Axis = "Y",
		Color = Color3.fromRGB(140, 150, 120),
		Material = Enum.Material.Metal,
		-- A free hinge: nothing drives it, so it swings under gravity and whatever pushes on it
		-- (trailers, tails, swinging doors). Friction is how hard it resists swinging; the limits are
		-- degrees either side of straight.
		Attributes = { MinAngle = -60, MaxAngle = 60, Friction = 4000 },
		Head = ROUND_HEAD,
		Joint = { Type = "Hinge", Actuator = "Brake", Axis = "X" },
	},
	piston = {
		Module = "piston",
		Name = "Piston",
		Mirrorable = true,
		Size = Vector3.new(2, 1, 2),
		Axis = "Y",
		Color = Color3.fromRGB(190, 170, 70),
		Material = Enum.Material.Metal,
		-- Pushes its head straight out of the face it is mounted on, up to MaxTravel studs. Hold its
		-- keys to extend / retract; it holds its length when you let go. Speed is studs per second.
		Attributes = { Channel = 1, MinTravel = 0, MaxTravel = 6, Speed = 6 },
		Head = BLOCK_HEAD,
		Joint = { Type = "Prismatic", Actuator = "Servo", Axis = "Y" },
	},
	screw_piston = {
		Module = "piston", -- a piston as far as everything else is concerned: same groups, keys and limits
		Name = "Screw Piston",
		Mirrorable = true,
		Size = Vector3.new(2, 1, 2),
		Axis = "Y",
		Color = Color3.fromRGB(205, 140, 70),
		Material = Enum.Material.Metal,
		-- A piston whose head also turns about its own axis while it extends or retracts (augers,
		-- drills, screw jacks). SpinPerStud is how many degrees the head turns per stud it moves, so
		-- it turns the other way on the way back and stops when the piston does; 0 makes it a plain piston.
		Attributes = { Channel = 1, MinTravel = 0, MaxTravel = 6, Speed = 6, SpinPerStud = 180 },
		Head = BLOCK_HEAD,
		Joint = { Type = "Cylindrical", Actuator = "Servo", Axis = "Y" },
	},
	slider = {
		Module = "slider",
		Name = "Slider",
		Mirrorable = true,
		Size = Vector3.new(2, 1, 2),
		Axis = "Y",
		Color = Color3.fromRGB(110, 150, 160),
		Material = Enum.Material.Metal,
		-- A free slide: nothing drives it, so its head runs along the base's X axis (G turns it on
		-- the face) between -MinTravel..MaxTravel studs and goes wherever gravity and pushes send it.
		-- Friction is how hard it resists sliding.
		Attributes = { MinTravel = -3, MaxTravel = 3, Friction = 800 },
		Head = BLOCK_HEAD,
		Joint = { Type = "Prismatic", Actuator = "Brake", Axis = "X" },
	},
	strut = {
		Module = "strut",
		Name = "Strut",
		Mirrorable = true,
		Size = Vector3.new(2, 1, 2),
		Axis = "Y",
		Color = Color3.fromRGB(70, 150, 190),
		Material = Enum.Material.Metal,
		-- A sprung slide: its head runs out of the face it is mounted on and is pushed back out by a spring.
		-- Build a wheel (or anything) onto the head and it rides on the spring. Travel is how far the head can
		-- compress; the spring is sized so the weight it carries squeezes it by Sag of that (0.5 = half way),
		-- so a lower Sag is a stiffer, higher ride. DampingRatio: 1 = no bounce at all, 0.2 = very bouncy.
		-- A wheel on a strut rests on the ground and is carried by the strut, not by its own raycast spring.
		Attributes = { Stroke = 2, Sag = 0.5, DampingRatio = 0.65 },
		Head = BLOCK_HEAD,
		Joint = { Type = "Prismatic", Actuator = "Spring", Axis = "Y" },
	},
	-- Doors: the panel is the joint's head. Players open it with a prompt (see server/Doors).
	door = {
		Module = "door",
		Name = "Swing Door",
		Size = Vector3.new(1, 0.5, 1),
		Axis = "Y",
		Color = Color3.fromRGB(70, 74, 86),
		Material = Enum.Material.Metal,
		Attributes = { OpenAngle = 100, OwnerOnly = false },
		-- the panel stands on the base and turns about its edge (Pivot), not its middle
		Head = {
			Size = Vector3.new(4, 6, 0.5),
			Offset = CFrame.new(1.5, 3.25, 0),
			Pivot = Vector3.new(-0.5, 3.25, 0),
			Color = Color3.fromRGB(150, 110, 75),
		},
		Joint = { Type = "Hinge", Actuator = "Servo", Axis = "Y" },
	},
	sliding_door = {
		Module = "door",
		Name = "Sliding Door",
		Size = Vector3.new(1, 0.5, 1),
		Axis = "Y",
		Color = Color3.fromRGB(70, 74, 86),
		Material = Enum.Material.Metal,
		Attributes = { OpenTravel = 4, OwnerOnly = false },
		Head = {
			Size = Vector3.new(4, 6, 0.5),
			Offset = CFrame.new(0, 3.25, 0),
			Color = Color3.fromRGB(150, 156, 168),
		},
		Joint = { Type = "Prismatic", Actuator = "Servo", Axis = "X" },
	},
	driver_seat = {
		Module = "seat",
		Name = "Driver Seat", -- the part is named "DriverSeat", which is what the rest of the game looks for
		Class = "VehicleSeat",
		Size = Vector3.new(2, 0.8, 2),
		Axis = "Y",
		Color = Color3.fromRGB(40, 40, 46),
		Material = Enum.Material.Fabric,
		-- only the owner can drive from it; one per vehicle
	},
	passenger_seat = {
		Module = "passenger",
		Name = "Passenger Seat",
		Class = "Seat", -- a real Seat, so any player can sit on it (the driver's seat stays the owner's)
		Size = Vector3.new(2, 1, 2),
		Axis = "Y",
		Color = Color3.fromRGB(70, 74, 90),
		Material = Enum.Material.Fabric,
		-- The seat faces the way the part does: turn it with G while placing. Only works outside build
		-- mode (VehicleService turns it off while the owner is building).
	},
	rc_receiver = {
		Module = "rc",
		Name = "RC Receiver",
		Size = Vector3.new(1, 0.6, 1.2),
		Axis = "Y",
		Color = Color3.fromRGB(60, 64, 78),
		-- Lets you drive the vehicle without sitting in it (key Config.Keys.Remote, or the Garage's RC
		-- button). A vehicle with no receiver can't be remote controlled. It works with or without a
		-- driver seat. `Range` is how far (studs) your character can be from the vehicle before the
		-- link drops; 0 = no limit. With several receivers the longest range counts.
		Attributes = { Range = 500, Weightless = true },
	},
	camera = {
		Module = "camera",
		Name = "Camera",
		Size = Vector3.new(1.2, 1.2, 1.4),
		Axis = "Y",
		Color = Color3.fromRGB(46, 50, 62),
		Material = Enum.Material.Metal,
		-- Looks out of the face it is mounted on (a camera on the front face looks forward, on the back
		-- a rear view). While driving, Config.Keys.Camera cycles through the vehicle's cameras and the
		-- normal view. Works from a driver seat, by remote control, and from a Passenger Seat with
		-- "Use cameras" on.
		Attributes = { FieldOfView = 70, Weightless = true },
	},
	bolt = {
		Module = "bolt",
		Name = "Release Bolt",
		Mirrorable = true,
		Size = Vector3.new(2, 1, 2),
		Axis = "Y",
		Color = Color3.fromRGB(230, 190, 60),
		Material = Enum.Material.Metal,
		Attributes = { Control = 1 },
	},
	booster = {
		Module = "booster",
		Name = "Booster",
		Mirrorable = true,
		Size = Vector3.new(1.4, 1.4, 1.4),
		Axis = "Y",
		Color = Color3.fromRGB(235, 120, 60),
		Material = Enum.Material.Metal,
	},
	seeker = {
		Module = "seeker",
		Name = "Seeker",
		Mirrorable = true,
		Size = Vector3.new(1.2, 1.2, 1.2),
		Axis = "Y",
		Color = Color3.fromRGB(225, 228, 235),
		Material = Enum.Material.Metal,
	},
	warhead = {
		Module = "warhead",
		Name = "Warhead",
		Mirrorable = true,
		Size = Vector3.new(1.6, 1.6, 1.6),
		Axis = "Y",
		Color = Color3.fromRGB(200, 60, 60),
		Material = Enum.Material.Metal,
	},
	respawner = {
		Module = "respawner",
		Name = "Respawner",
		Mirrorable = true,
		Size = Vector3.new(2, 1, 2),
		Axis = "Y",
		Color = Color3.fromRGB(80, 200, 190),
		Material = Enum.Material.Metal,
	},
	hitch = {
		Module = "hitch",
		Name = "Tow Hitch",
		Size = Vector3.new(1.2, 1.2, 1.2),
		Axis = "Y",
		Color = Color3.fromRGB(95, 100, 112),
		Material = Enum.Material.Metal,
		-- A towing ball on a short neck, pointing out of the face it is mounted on (put one on the back of
		-- a car and one on the front of a trailer). While driving, Config.Keys.Hitch couples this vehicle to
		-- the nearest free hitch of your other vehicles and lets go again. See server/Hitches.
		-- Rope (default): a slack rope that only pulls when tight, reaching Config.Hitch.RopeRange, so a
		-- copter can hover with a car dangling from it. Untick it for a rigid bar (Config.Hitch.Range).
		Attributes = { Rope = true, Slack = 2 },
	},
	-- A hydraulic ram and the point it pushes on (see server/Rams)
	ram = {
		Module = "ram",
		Name = "Hydraulic Ram",
		Size = Vector3.new(1.2, 1, 1.2),
		Axis = "Y",
		Color = Color3.fromRGB(230, 180, 60),
		Material = Enum.Material.Metal,
		Attributes = { Channel = 1, Link = 1, MinTravel = 0, MaxTravel = 6, Speed = 3 },
	},
	ram_mount = {
		Module = "rammount",
		Name = "Ram Mount",
		Size = Vector3.new(1, 0.6, 1),
		Axis = "Y",
		Color = Color3.fromRGB(230, 180, 60),
		Material = Enum.Material.Metal,
		Attributes = { Link = 1 },
	},
	-- Two-click items (see shared/Links). ram_link is never a part itself: it places a ram and its mount
	ram_link = {
		Module = "ramlink",
		Name = "Ram (2-click)",
		Size = Vector3.new(1.2, 1, 1.2),
		Axis = "Y",
		Color = Color3.fromRGB(230, 180, 60),
		Material = Enum.Material.Metal,
		TwoPoint = { First = "ram", Second = "ram_mount", MinLength = 1.5, MaxLength = 32 },
	},
	rope = {
		Module = "ropeend",
		Name = "Rope",
		Size = Vector3.new(0.6, 0.6, 0.6),
		Axis = "Y",
		Color = Color3.fromRGB(150, 120, 90),
		Material = Enum.Material.Metal,
		Attributes = { Slack = 1 },
		TwoPoint = { First = "rope", Second = "rope", MinLength = 1, MaxLength = 60 },
	},
	brace = {
		Module = "brace",
		Name = "Brace",
		Size = Vector3.new(0.6, 0.6, 4),
		Axis = "Y",
		Color = Color3.fromRGB(110, 150, 120),
		Material = Enum.Material.Metal,
		-- MaxLength must stay within Config.Build.MaxBlockSize, which blueprints clamp sizes to
		TwoPoint = { Span = true, Thickness = 0.6, MinLength = 1, MaxLength = 32 },
	},
	-- No rope or bar: the trailer is moved so the two balls meet, and swivels on them
	ball_hitch = {
		Module = "hitch",
		Name = "Ball Hitch",
		Size = Vector3.new(1.2, 1.2, 1.2),
		Axis = "Y",
		Color = Color3.fromRGB(95, 100, 112),
		Material = Enum.Material.Metal,
		Attributes = { Ball = true },
	},
	-- A Ball Hitch that also gives the driver the towed vehicle's joints, weapons and Loader (Config.Keys.SwitchControl)
	control_hitch = {
		Module = "hitch",
		Name = "Control Hitch",
		Size = Vector3.new(1.2, 1.2, 1.2),
		Axis = "Y",
		Color = Color3.fromRGB(200, 140, 70),
		Material = Enum.Material.Metal,
		Attributes = { Ball = true, Control = true },
	},
	-- Brings one saved blueprint out onto itself and holds it until released (see server/Loader)
	loader = {
		Module = "loader",
		Name = "Loader",
		Size = Vector3.new(3, 0.6, 3),
		Axis = "Y",
		Color = Color3.fromRGB(230, 130, 40),
		Material = Enum.Material.DiamondPlate,
		-- the blueprint is the Payload attribute, picked in Properties. Turn (degrees) spins it on the Loader.
		Attributes = { Turn = 0 },
	},
	-- A vehicle needs one of these to be loadable; the face pointing away from its mount meets the Loader
	load_point = {
		Module = "loadpoint",
		Name = "Load Point",
		Size = Vector3.new(1.4, 0.4, 1.4),
		Axis = "Y",
		Color = Color3.fromRGB(230, 130, 40),
		Material = Enum.Material.Metal,
		Attributes = { Weightless = true },
	},
	servo = {
		Module = "servo",
		Name = "Steering Servo",
		Size = Vector3.new(1.4, 1.4, 1.4),
		Axis = "Y",
		Color = Color3.fromRGB(110, 200, 140),
		-- more steering angle (also at speed) and quicker response
		Attributes = { AngleBonus = 0.3, ResponseBonus = 0.8 },
	},
	altimeter = {
		Module = "altimeter",
		Name = "Altimeter",
		Size = Vector3.new(1, 0.6, 1),
		Axis = "Y",
		Color = Color3.fromRGB(90, 130, 170),
		Material = Enum.Material.Metal,
		-- readings: altitude, vspeed, height (above whatever is below it)
		Attributes = { Weightless = true },
	},
	speed_sensor = {
		Module = "speedometer",
		Name = "Speed Sensor",
		Size = Vector3.new(1, 0.6, 1),
		Axis = "Y",
		Color = Color3.fromRGB(170, 110, 90),
		Material = Enum.Material.Metal,
		-- readings: speed, forward_speed, side_speed
		Attributes = { Weightless = true },
	},
	gyro_sensor = {
		Module = "gyro",
		Name = "Gyro Sensor",
		Size = Vector3.new(1, 0.8, 1),
		Axis = "Y",
		Color = Color3.fromRGB(110, 150, 110),
		Material = Enum.Material.Metal,
		-- readings: pitch, roll, pitch_rate, roll_rate, yaw_rate (of the vehicle, however it is mounted)
		Attributes = { Weightless = true },
	},
	gps = {
		Module = "gps",
		Name = "GPS",
		Size = Vector3.new(1, 0.6, 1),
		Axis = "Y",
		Color = Color3.fromRGB(190, 190, 200),
		Material = Enum.Material.Metal,
		-- readings: x, z, heading
		Attributes = { Weightless = true },
	},
	range_finder = {
		Module = "rangefinder",
		Name = "Range Finder",
		Size = Vector3.new(1, 0.8, 1),
		Axis = "Y",
		Color = Color3.fromRGB(150, 80, 80),
		Material = Enum.Material.Metal,
		-- range(port): distance to whatever is straight out of the face it is mounted on
		Attributes = { Port = 1, MaxRange = 200, Weightless = true },
	},
	radar = {
		Module = "radar",
		Name = "Radar",
		Size = Vector3.new(1.6, 0.8, 1.6),
		Axis = "Y",
		Color = Color3.fromRGB(120, 130, 90),
		Material = Enum.Material.Metal,
		-- readings: target (distance to the nearest other vehicle, -1 = none), bearing, rise
		Attributes = { Range = 500, Weightless = true },
	},
	computer = {
		Module = "computer",
		Name = "Computer",
		Size = Vector3.new(2, 1, 2),
		Axis = "Y",
		Color = Color3.fromRGB(55, 70, 85),
		Material = Enum.Material.Metal,
		-- runs a program (its Code attribute, written in the Properties tab) while the vehicle is driven
		Attributes = { Enabled = true, Weightless = true },
	},
	tilt_limiter = {
		Module = "limiter",
		Name = "Tilt Limiter",
		Size = Vector3.new(1, 1, 1),
		Axis = "Y",
		Color = Color3.fromRGB(80, 180, 170),
		Material = Enum.Material.Metal,
		-- "Angle mode" for flying: in the air, pitch and roll keys ask for a tilt of at most MaxTilt
		-- degrees, and letting go levels out. See client/Behaviors/Limiter.
		Attributes = { MaxTilt = 25, Weightless = true },
	},
	headlight = {
		Module = "light",
		Name = "Headlight",
		Size = Vector3.new(1, 0.5, 1),
		Axis = "Y",
		Color = Color3.fromRGB(255, 245, 220),
		Material = Enum.Material.Glass,
		Mirrorable = true,
		Attributes = { Range = 60, Brightness = 4, Weightless = true },
	},
	tail_light = {
		Module = "light",
		Name = "Tail Light",
		Size = Vector3.new(1, 0.4, 0.6),
		Axis = "Y",
		Color = Color3.fromRGB(255, 40, 40),
		Material = Enum.Material.Glass,
		Mirrorable = true,
		Attributes = { Range = 12, Brightness = 2, Weightless = true },
	},
	underglow = {
		Module = "light",
		Name = "Underglow",
		Size = Vector3.new(2, 0.4, 0.4),
		Axis = "Y",
		Color = Color3.fromRGB(60, 200, 255),
		Material = Enum.Material.Glass,
		Mirrorable = true,
		Attributes = { Range = 14, Brightness = 2, Weightless = true },
	},
	beacon = {
		Module = "light",
		Name = "Beacon",
		Size = Vector3.new(0.8, 0.8, 0.8),
		Axis = "Y",
		Color = Color3.fromRGB(255, 170, 20),
		Material = Enum.Material.Glass,
		Mirrorable = true,
		Attributes = { Range = 24, Brightness = 4, Weightless = true },
	},
	radio = {
		Module = "radio",
		Name = "Radio",
		Size = Vector3.new(2, 1, 1),
		Axis = "Y",
		Color = Color3.fromRGB(70, 70, 80),
		Material = Enum.Material.Metal,
		Attributes = { Volume = 0.5, Weightless = true },
	},
	stabilizer = {
		Module = "stabilizer",
		Name = "Stabilizer",
		Size = Vector3.new(1.4, 1.2, 1.4),
		Axis = "Y",
		Color = Color3.fromRGB(150, 110, 210),
		Material = Enum.Material.Metal,
		-- A gyro: pulls the vehicle level (toward the horizon in the air, toward the ground under its wheels
		-- when driving) and damps its spin. Keys you hold take their axis back. Strength is rad/s^2 of
		-- correction per radian of tilt, Damping is 1/s. Several add up, capped (Config.Stabilizer).
		-- Weightless, so bolting one on doesn't change the vehicle's mass or handling.
		Attributes = { Strength = 6, Damping = 4, Weightless = true },
	},
}

-- Order shown in the build palette
local blockOrder = {
	"block", "small_cube", "slab", "plate", "big_plate", "panel", "big_panel", "wall",
	"rod", "beam", "long_beam", "post", "plank", "girder", "truss",
	"wedge", "small_wedge", "big_wedge", "long_wedge", "low_wedge", "steep_wedge",
	"corner_wedge", "small_corner", "long_corner", "inner_corner",
	"wedge_beam", "long_wedge_beam", "quarter_round", "half_round",
}
local moduleOrder = {
	"wheel", "small_wheel", "offroad_wheel", "slick_wheel", "drift_wheel", "engine", "transmission",
	"wing", "propeller", "jet", "thruster",
	"boat_motor", "rudder", "float",
	"spoiler", "turbo", "handbrake",
	"spring_soft", "spring_sport", "strut", "servo", "stabilizer", "tilt_limiter",
	"hinge", "motor", "pivot", "piston", "screw_piston", "slider", "ram_link", "ram", "ram_mount", "rope", "brace",
	"loader", "load_point", "driver_seat", "passenger_seat", "rc_receiver", "camera", "hitch", "ball_hitch", "control_hitch", "track", "hoverpad",
	"bolt", "booster", "warhead", "seeker", "respawner", "turntable", "cannon", "spike", "saw", "flamethrower",
	"door", "sliding_door",
	"headlight", "tail_light", "underglow", "beacon", "radio",
	"computer", "altimeter", "speed_sensor", "gyro_sensor", "gps", "range_finder", "radar",
}

Catalog.Items = {}
Catalog.Palette = { Blocks = blockOrder, Modules = moduleOrder }

-- Tabs in the part picker (client/PartPicker). Every block goes under Blocks. A module that isn't
-- listed here shows up under Other, so a new one can't go missing.
Catalog.Categories = {
	{ name = "Blocks", ids = blockOrder },
	{ name = "Wheels", ids = { "wheel", "small_wheel", "offroad_wheel", "slick_wheel", "drift_wheel", "track", "spring_soft", "spring_sport", "strut", "servo", "handbrake" } },
	{ name = "Power", ids = { "engine", "transmission", "turbo", "thruster", "hoverpad" } },
	{ name = "Flight", ids = { "wing", "propeller", "jet", "spoiler", "stabilizer", "tilt_limiter" } },
	{ name = "Water", ids = { "boat_motor", "rudder", "float" } },
	{ name = "Joints", ids = { "hinge", "motor", "pivot", "piston", "screw_piston", "slider", "turntable", "door", "sliding_door", "ram_link", "ram", "ram_mount", "rope", "brace", "hitch", "ball_hitch", "control_hitch", "loader", "load_point" } },
	{ name = "Electronics", ids = { "computer", "altimeter", "speed_sensor", "gyro_sensor", "gps", "range_finder", "radar", "camera", "rc_receiver" } },
	{ name = "Weapons", ids = { "cannon", "spike", "saw", "flamethrower", "bolt", "booster", "warhead", "seeker" } },
	{ name = "Accessories", ids = { "headlight", "tail_light", "underglow", "beacon", "radio" } },
	{ name = "Seats", ids = { "driver_seat", "passenger_seat", "respawner" } },
}
do
	local listed, other = {}, {}
	for _, category in Catalog.Categories do
		for _, id in category.ids do
			listed[id] = true
		end
	end
	for _, id in moduleOrder do
		if not listed[id] then
			table.insert(other, id)
		end
	end
	if #other > 0 then
		table.insert(Catalog.Categories, { name = "Other", ids = other })
	end
end

for _, group in { { blocks, blockOrder }, { modules, moduleOrder } } do
	local defs, order = group[1], group[2]
	for _, id in order do
		local def = defs[id]
		def.Material = def.Material or Enum.Material.SmoothPlastic
		Catalog.Items[id] = def
	end
end

-- What a vehicle's first part was made from: one of the Bodies, or (free building) any square block
function Catalog.bodyDef(id: any): any
	if type(id) ~= "string" then
		return nil
	end
	if id == "free" then
		return { Name = "Build", Size = Vector3.one, Virtual = true }
	end
	local item = Catalog.Items[id]
	return Catalog.Bodies[id] or (if item and item.Module == "block" then item else nil)
end

Catalog.DrivetrainModes = { "FWD", "RWD", "AWD" }

return Catalog