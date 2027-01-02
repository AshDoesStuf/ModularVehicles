--[[
	Config
	Every tunable number lives here. It is pure data, so server and client can both require it.
	Units are Roblox studs / seconds / mass units unless noted.
]] local Config = {}

Config.Tags = {
    Vehicle = "Vehicle",
    Module = "VehicleModule", -- every placed part, blocks included
    Zone = "BuildZone", -- put this tag on a Part in Studio to make it a build zone (see shared/Zones)
    Road = "road" -- put this tag on a part or model and tyres grip harder on it (Config.Tyre.RoadGrip)
}
Config.Tags.Destructible = "Destructible" -- put this tag on a part or model and it can be smashed

Config.Zones = {
    FloorSlack = 0.5, -- studs a part may dip below the bottom of its zone's box
    SpawnPlayers = true, -- players respawn inside their own zone
    ShowOutline = true, -- outline your own zone while you build
    MenuMargin = 2 -- studs outside your zone you can step before the build menu closes (stops flicker on the edge)
}

-- Several vehicles per player, and saved blueprints (see server/VehicleService, server/Blueprint)
Config.Vehicles = {
    MaxPerPlayer = 30, -- vehicles one player can have in the world at once (the Garage lists them)
    MaxBlueprints = 12, -- saved blueprints per player
    DefaultSeat = true -- the Garage's "Driver seat" switch starts on (true) or off (false)
}

Config.Keys = {
    Build = Enum.KeyCode.B,
    Radio = Enum.KeyCode.Equals, -- switch your active vehicle's radio on / off
    Lights = Enum.KeyCode.Minus, -- switch your active vehicle's lights on / off
    Parts = Enum.KeyCode.N, -- build mode: open / close the part picker window
    Enter = Enum.KeyCode.F,
    Reset = Enum.KeyCode.Y, -- flip the vehicle upright where it stands
    Computer = Enum.KeyCode.Period, -- driving: pause / resume the programs on Computer modules
    Garage = Enum.KeyCode.U, -- open / close the Garage: your vehicles, new vehicles and blueprints
    Settings = Enum.KeyCode.Comma, -- open / close the Settings menu (next to the Garage button): per-vehicle and personal switches, see Settings
    Remote = Enum.KeyCode.P, -- start / stop driving the active vehicle by remote control (it needs an RC Receiver module)
    GridSize = Enum.KeyCode.H, -- build mode: next grid size (hold Shift to switch where the grid is anchored: core / part)
    FreePlace = Enum.KeyCode.LeftAlt, -- build mode: hold to place and move with no grid at all
    Camera = Enum.KeyCode.Home, -- driving: cycle through the vehicle's Camera modules and the normal view
    Boost = Enum.KeyCode.LeftShift, -- needs a Turbo module
    Handbrake = Enum.KeyCode.LeftControl, -- needs a Handbrake module
    Fire = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three }, -- driving or gunning: hold to fire Cannons
    Release = { Enum.KeyCode.J, Enum.KeyCode.L, Enum.KeyCode.Quote }, -- driving: fire Release Bolts (each bolt picks one in Properties)
    Loader = Enum.KeyCode.Zero, -- driving: load the vehicle picked on the Loader module / release it
    Hitch = Enum.KeyCode.K, -- driving: couple to / release a trailer (needs a Tow Hitch module; K also nudges parts in build mode, which can't clash)
    SwitchControl = Enum.KeyCode.LeftAlt, -- driving with a Control Hitch coupled: joint and weapon keys go to your vehicle / the towed one
    KeepRunning = Enum.KeyCode.Semicolon, -- driving: keep the vehicle running (thrust, stabilizer, locked throttle) after you leave it, on / off
    ThrottleLock = Enum.KeyCode.C, -- driving: keep the current throttle without holding W (S or this key again releases it)
    -- build mode: move the (anchored) vehicle around
    RotateLeft = Enum.KeyCode.Q,
    RotateRight = Enum.KeyCode.E,
    Raise = Enum.KeyCode.R,
    Lower = Enum.KeyCode.T,
    Remove = Enum.KeyCode.X, -- build mode: the Remove tool; press again to go back to the part you were placing
    Pick = Enum.KeyCode.V, -- build mode: take the part under the cursor (and its material) as the one to place
    TurnPart = Enum.KeyCode.G, -- build mode: turn the part you are about to place a quarter turn
    Mirror = Enum.KeyCode.M, -- build mode: mirror on / off (hold Shift to switch plane: left / right, front / back, up / down, 4-way)
    ScaleUp = Enum.KeyCode.RightBracket, -- build mode, Edit tool: double the selected block
    ScaleDown = Enum.KeyCode.LeftBracket, -- ... or halve it
    -- build mode, Edit state: move the selected part (relative to the camera; Raise / Lower move it up / down)
    NudgeLeft = Enum.KeyCode.J,
    NudgeRight = Enum.KeyCode.L,
    NudgeAway = Enum.KeyCode.I,
    NudgeToward = Enum.KeyCode.K,
    EditMode = Enum.KeyCode.C, -- build mode, Edit state: switch the block handles between resize and rotate (the panel buttons do the same)
    -- build mode: switch between the palette pages
    States = {
        build = Enum.KeyCode.One,
        edit = Enum.KeyCode.Two,
        wheels = Enum.KeyCode.Three,
        move = Enum.KeyCode.Four,
        groups = Enum.KeyCode.Five,
        props = Enum.KeyCode.Six
    },

    -- driving: one pair of keys per hinge channel (swing one way / the other). A hinge's `Channel`
    -- attribute says which pair moves it.
    Hinge = {
        {Enum.KeyCode.R, Enum.KeyCode.T},
        {Enum.KeyCode.G, Enum.KeyCode.H},
        {Enum.KeyCode.V, Enum.KeyCode.N}
    },

    -- driving, group mode (see client/Groups): one group at a time. The first Hinge pair (R / T)
    -- moves the selected group; these keys switch the mode on / off and step through the groups.
    GroupMode = Enum.KeyCode.M,
    GroupPrev = Enum.KeyCode.LeftBracket,
    GroupNext = Enum.KeyCode.RightBracket,

    -- flight: W/S = throttle, A/D = roll while airborne (steer on the ground)
    NoseUp = Enum.KeyCode.Z,
    NoseDown = Enum.KeyCode.X,
    YawLeft = Enum.KeyCode.Q,
    YawRight = Enum.KeyCode.E
}

-- Joint groups. Every hinge, motor and piston belongs to one group (its `Channel` attribute, set in
-- build mode with the Groups tab). Colours are the tag colours shown over each joint.
Config.Channels = {
    Count = 8,
    Colors = {
        Color3.fromRGB(240, 110, 100),
        Color3.fromRGB(240, 170, 80),
        Color3.fromRGB(235, 220, 90),
        Color3.fromRGB(110, 215, 125),
        Color3.fromRGB(90, 205, 220),
        Color3.fromRGB(110, 150, 245),
        Color3.fromRGB(180, 125, 240),
        Color3.fromRGB(240, 130, 200)
    }
}

-- Computer modules (see shared/Program and client/Computer)
Config.Computer = {
    MaxSource = 2000, -- characters in a program
    Budget = 2000, -- statements and loop turns a program may run per frame
    MaxText = 200, -- longest text a program can build or print
    MaxHeight = 2000, -- studs: the most `height` reads when there is nothing below
    Ports = 8 -- Range Finder ports
}

-- Sprinting on foot (see client/Sprint). Hold the key while walking around outside a vehicle.
Config.Sprint = {
    Key = Enum.KeyCode.LeftShift, -- the same key is Boost while driving; they can't clash because you are seated then
    Multiplier = 1.75 -- walk speed while the key is held, as a multiple of the normal walk speed (16 -> 28)
}

Config.Build = {
    ReachDistance = 120, -- max distance from the player's character to a placement (server-checked)
    MaxPartsPerVehicle = 1000, -- blocks + modules (the core and seat don't count)
    Density = 0.7, -- every part uses this density so vehicle mass is predictable
    AngleSteps = {5, 15, 30, 45, 90}, -- degrees the Edit tool's rotate snapping cycles through (the server only accepts multiples of the first)
    AngleDefault = 15,
    Grid = 1, -- studs: the grid size build mode starts on (one of GridSizes). Parts snap to the grid, see Grid.origin
    GridSizes = {0.25, 0.5, 1, 2}, -- the sizes the grid key cycles through (the server only accepts these, or 0 = free)
    Anchor = "part", -- where the grid starts: "core" = the core's low corner, "part" = the low corner of the part you aim at
    AllowOverlap = true, -- parts may clip into each other (like Build a Boat). false = the old "Something is in the way" check
    OverlapShrink = 0.2, -- a part is checked for overlaps at this much smaller than it really is
    TouchMargin = 0.1, -- parts closer than this count as touching, and get welded together
    MinBlockSize = 0.25, -- smallest a block can be resized to along any axis, in studs (keep it at or below the smallest grid size)
    MaxBlockSize = 32, -- largest
    EditCooldown = 0.03, -- seconds between block edits (resizing sends a stream of them)
    PlaceCooldown = 0.08,
    AxleDeadzone = 1.5, -- studs either side of the centre of mass that count as the "mid" axle
    DefaultDrivetrain = "AWD" -- "FWD" | "RWD" | "AWD"
}

-- The Loader module (see server/Loader)
Config.Loader = {
    Cooldown = 1 -- seconds between load / release presses
}

-- Mirroring while building (see Mirror). Planes run through the core's centre.
Config.Mirror = {
    DefaultPlane = "X", -- the plane build mode starts on, and what the old on / off flag means: "X" left / right | "Z" front / back | "Y" up / down | "XZ" all four
    PlaneTolerance = 0.05, -- studs: a part this close to a mirror plane is its own twin, and two copies this close are the same spot
    MatchTolerance = 0.1 -- studs: how closely a part has to line up with a reflection to count as its twin
}

-- Moving the vehicle around while building
Config.Move = {
    RotateStep = 15, -- degrees per key press / button click
    LiftStep = 2, -- studs
    MaxLift = 30, -- how high above the ground you can hold it to look underneath
    MaxDistance = 250, -- how far from your character you can drop it
    WheelStep = 1, -- studs per scroll notch while dragging the vehicle with the mouse
    DragCooldown = 0.04, -- seconds between final placements the server accepts
    Smoothing = 25, -- how quickly the dragged vehicle catches up with the cursor (higher = snappier)
    DragDeadzone = 4, -- pixels the mouse must travel before a click becomes a drag
    StepUp = 6 -- studs of ledge the dragged vehicle climbs onto; higher things (roofs) are ignored
}

-- Ground handling (raycast suspension + simple tyre model)
Config.Drive = {
    -- The wheel itself is a real, colliding part. At rest the spring holds it RideGap above the ground,
    -- so that is how far the body can compress before the wheel (the bump stop) hits.
    SpringTravel = 1.0, -- studs of droop: compression at rest (more = softer); springs modules add to this
    RideGap = 0.5, -- studs of bump travel
    MinTravel = 0.4,
    MaxTravel = 4,
    -- no transmission: the engine drives the wheels directly, with these fractions of its output
    DirectDrive = {
        Thrust = 0.75,
        TopSpeed = 0.8
    },
    DampingRatio = 0.65, -- 1 = critically damped
    Friction = 1.4, -- tyre grip coefficient (traction limit = Friction * suspension load)
    DiffBias = 0.6, -- 0 = drive force split evenly between driven wheels, 1 = split by how loaded each is
    RollingResistance = 0.03, -- always-on drag (1/s)
    CoastBrake = 0.1, -- extra drag when no throttle (1/s)
    BrakeAccel = 45, -- braking deceleration (studs/s^2) when throttle opposes motion
    MaxSteerAngle = math.rad(32),
    MinSteerAngle = math.rad(7), -- steering angle at SteerFadeSpeed and above
    SteerFadeSpeed = 90,
    SteerResponse = 10,
    ReverseSpeedFraction = 0.4
}

-- Tyre model (see Behaviors/Wheel). Sideways force follows a slip-angle curve: it grows with
-- slip angle, peaks, then falls a little once the tyre is properly sliding.
Config.Tyre = {
    StiffnessB = 7, -- how quickly grip builds with slip angle (higher = sharper, twitchier)
    ShapeC = 1.4, -- shape of the curve; 1.4 gives a gentle drop after the peak
    SlipSoftening = 3, -- studs/s added to rolling speed when computing slip angle (calms low speeds)
    MaxLateralRate = 20, -- 1/s: stability cap on how hard sideways velocity can be cancelled per step
    LoadSensitivity = 0.15, -- grip per unit load falls as a wheel gets heavier (0 = off)
    SlideLoss = 0.1, -- fraction of grip lost once a tyre is fully sliding
    AntiRoll = 0.5, -- anti-roll bar stiffness as a fraction of the spring stiffness (0 = off)
    RoadGrip = 1.3 -- grip multiplier on anything tagged Config.Tags.Road (1 = no bonus)
}

-- Joints (see server/Hinges): hinge, motor, pivot, piston, slider. Each is a fixed base plus a moving
-- "head"; everything built onto thke head moves with it. What the head looks like, which way it moves
-- and how it is driven is in the Catalog entry (`Head`, `Joint`); the per-joint numbers (Channel,
-- limits, Speed, ...) are attributes there too. These are the strengths shared by all of them.
-- Angles are degrees, like HingeConstraint's; lengths are studs.
Config.Joints = {
    HingeTorque = 1e6, -- how hard a hinge servo can push; raise it if a heavy arm sags
    HingeSpeed = 120, -- deg/s a hinge servo itself can turn at (a joint's Speed is how fast its target moves)
    MotorTorque = 5e5, -- motor: how hard it can turn
    MotorAccel = 1e4, -- motor and brakes: rad/s^2 they may change speed by
    PistonForce = 1e6, -- piston: how hard it can push
    PistonSpeed = 20, -- studs/s a piston itself can move at
    PistonSpinTorque = 5e5, -- screw piston: how hard it can turn its head
    PistonSpinAccel = 1e4 -- screw piston: rad/s^2 its head may change speed by
}

-- Struts (see server/Hinges, Behaviors/Wheel): a sprung slide whose head carries whatever is built onto it,
-- usually a wheel. The server sizes each strut's spring for the weight it carries when building ends.
Config.Strut = {
    SpringLength = 10, -- studs between the spring's two ends at full extension (more than any Travel, so it never reaches 0)
    GroundReach = 0.3, -- studs below its tyre that a wheel on a strut looks for ground (the wheel rests on the ground itself)
    MinLeverArm = 0.5, -- like Behaviors/Wheel: keeps a strut right under the centre of mass from taking all the weight
    DefaultStiffness = 30000, -- the spring until the first time building ends and it is sized properly
    DefaultDamping = 1500
}

-- Collision groups: parts on a swinging arm never collide with the rest of the vehicle (so an arm
-- can fold through its own body), but still hit the world.
Config.Collision = {
    Body = "VehicleBody",
    Arm = "VehicleArm",
    Cargo = "VehicleCargo", -- released from a Loader: unlike Body, arms collide with it
    Debris = "VehicleDebris" -- parts that broke off a vehicle (see server/Damage): they never collide with each other
}

-- Things tagged "Destructible" (see server/Destructibles)
Config.Destructibles = {
	Debug = false, -- print what each blast hit to the Output window
	Health = 30, -- blast damage needed; a direct cannon hit does up to Weapons.ShellDamage
	RamSpeed = 25, -- studs/s needed to smash it by driving into it
	MinRamSpeed = 10, -- slower vehicles are not checked at all, whatever an object's RamSpeed says
	RespawnTime = 20, -- seconds; 0 or less = stays broken
	RetryDelay = 2, -- seconds between tries while a vehicle is parked where it respawns
	LookAhead = 0.1, -- seconds of travel checked ahead of a vehicle, plus the owner's ping
	MaxLookAhead = 0.4,
	RamCarry = 0.8, -- how much of the vehicle's velocity the pieces get
	BlastPush = 45, -- studs/s pieces are thrown by a blast
	Scatter = 12, -- random extra speed per piece
	PieceSize = 2, -- studs, roughly
	MaxCuts = 4, -- per axis of one part
	PiecesPerPart = 24,
	MaxPieces = 300, -- in the whole world at once
	PieceDensity = 0.1, -- light, so pieces don't shove vehicles around
	PieceLifetime = 6,
}

-- Crash damage and snapping welds (see server/Damage). Every number here is a starting point: set Debug
-- to true, crash, and the Output window shows how big the impact was and how many parts took it.
Config.Damage = {
    Enabled = true,
    Debug = false,
    SampleInterval = 0.05, -- seconds between speed checks (a client's physics reaches the server about 20 times a second)
    Trigger = 30, -- studs/s: a speed change this big in one check starts an impact. Hard braking and sliding stay below it
    Noise = 10, -- studs/s: while an impact is going on, checks above this keep adding to it
    MaxEventTime = 0.4, -- seconds: one impact is never counted for longer than this
    StartGrace = 1, -- seconds after leaving build mode (or a reset) in which nothing counts
    ContactLead = 0.3, -- seconds: a part counts as hit if it touched something this long before the impact began
    AlignMin = 0.3, -- 0..1: how squarely the thing it touched must be on the side the push came from
    Scale = 1, -- damage = (all speed changes added up - Trigger) * Scale, shared out between the parts hit
    HealthPerVolume = 40, -- a part's health is its volume in studs^3 times this, clamped to Min / MaxHealth
    MinHealth = 30,
    MaxHealth = 400,
    WeldStrength = 35, -- a hit bigger than this snaps the welds of the part that took it
    Toughness = { -- multiplies both health and weld strength; kinds not listed here count as 1
        wheel = 2,
        wing = 0.6,
        propeller = 0.4,
        spoiler = 0.5,
        jet = 1.2,
        engine = 1.2
    },
    DebrisLimit = 200, -- parts of broken-off debris in the world; past this the oldest are removed
    RepairInBuild = true, -- going back into build mode (the workshop) restores every damaged part to full health. Parts that were destroyed or broke off are gone and have to be placed again
    Visuals = { -- how damage looks (client/DamageVisuals)
        Enabled = true, -- false: no tint, no smoke, no Integrity bar
        DarkenMax = 0.7, -- how far a part's colour goes toward Char at 0 health (0 = not at all, 1 = all the way)
        Char = Color3.fromRGB(28, 24, 22),
        SmokeBelow = 0.35, -- a part below this share of its health smokes
        SmokeMaxRate = 14, -- smoke particles per second at 0 health (it starts at 0 at the threshold)
        ShowIntegrity = true -- the Integrity bar above the speed readout, shown while the vehicle is damaged
    }
}
-- Wings and propellers
Config.Air = {
    Density = 0.15,
    LiftSlope = 5.5, -- lift coefficient per radian of angle of attack
    Incidence = math.rad(3), -- wings are mounted nose-up by this much, so a plane sitting level on its wheels still makes some lift (0 = off)
    MaxCL = 1.3,
    StallAngle = math.rad(16),
    StallRange = math.rad(8), -- lift fades to ~55% over this many radians past the stall angle
    BaseDrag = 0.03,
    InducedDrag = 0.09,
    PropMaxSpeed = 220, -- propeller thrust fades out toward this airspeed
    RotorMaxSpeed = 80, -- same for a propeller / jet that points UP: thrust fades out toward this climb rate (and rises while sinking). Lower = a firmer hover but a slower top climb (top climb is about this x (1 - 1/lift))
    ThrustRate = 0.5 -- propeller / jet throttle level change per second while W / S is held (0.5 = two seconds from 0 to full)
}

-- Control torques while airborne (angular accelerations, rad/s^2)
Config.Flight = {
    InertiaRadius = 5, -- crude: inertia = mass * radius^2
    PitchAccel = 2.2,
    RollAccel = 3.0,
    YawAccel = 1.4,
    RotorYawAccel = 3.0, -- yaw acceleration with a lifting propeller / jet running, needs no airspeed (settles at about this / YawDamping rad/s: 3.0 / 2.2 = ~78 deg/s)
    AngularDamping = 2.2, -- roll damping, only while airborne
    PitchDamping = 2.2, -- pitch damping, always on (also while the wheels are down, so the nose can't whip over)
    YawDamping = 2.2, -- yaw damping, always on (so a plane on its wheels can't spin out)
    YawStability = 2.5, -- yaw pull toward the direction of travel in rad/s^2 per radian of sideslip, at FullAuthoritySpeed (0 = off)
    WingTrim = 1.0, -- share of the wings' pitching moment about the centre of mass that is cancelled (0 = off, 1 = wings act through the centre of mass)
    ThrustTrim = 1.0, -- same for propeller / jet thrust that doesn't point through the centre of mass
    PitchStability = 3.0, -- nose-down pull in rad/s^2 per radian of angle of attack, at FullAuthoritySpeed (0 = off)
    RotorLevelAssist = 3.0, -- wing-less propeller / jet craft: pitch and roll self-levelling in rad/s^2 per radian of tilt, full strength even in a hover (0 = off)
    RotorDrag = 0.5, -- same craft, in the air: horizontal drag, fraction of speed lost per second (0 = off)
    RotorDragSquared = 0.01, -- and extra drag that grows with speed (sets a top speed when tilted; 0 = off)
    MaxStabilityAngle = math.rad(30), -- angle of attack beyond which that pull stops growing
    MaxStabilityScale = 3, -- the pull grows with airspeed squared, up to this multiple of its FullAuthoritySpeed value
    LevelAssist = 1.0, -- gentle roll self-levelling while airborne with no roll input (0 = off)
    HoverTrim = 0.01, -- rotor craft without wings: with no W / S held, throttle level change per second per stud/s of vertical speed, so it settles into a hover (0 = off)
    FullAuthoritySpeed = 60,
    MinAuthority = 0.25
}

-- Stabilizer module (see Behaviors/Stabilizer): levels the vehicle and damps its spin, for cars, planes and
-- rotor craft alike. Angular accelerations, rad/s^2, using the same crude inertia as Flight.
Config.Stabilizer = {
    DefaultStrength = 6, -- level pull in rad/s^2 per radian of tilt, for a module with no Strength attribute
    DefaultDamping = 4, -- spin damping in 1/s, same for Damping
    MaxStrength = 20, -- several modules add up to this
    MaxDamping = 10,
    MaxAngle = math.rad(60), -- the level pull stops growing past this tilt, so a flipped vehicle rolls back gently
    MaxAccel = 12, -- cap on the total angular acceleration it ever asks for
    GroundFactor = 0.5, -- share of its strength it keeps with every wheel on the ground (the suspension helps already)
    InputDeadzone = 0.05 -- a pitch / roll / yaw / steer input above this takes that axis back from it
}

-- Tow Hitch module (see server/Hitches): a drawbar and a ball joint between two of a player's vehicles
Config.Hitch = {
    Range = 8, -- studs: how close two hitch balls must be to couple with a rigid bar (they must line up)
    RopeRange = 30, -- studs: how far a rope reaches when coupling, so nothing needs lining up
    RopeSlack = 2, -- studs of slack a rope gets by default (the Slack property changes it per hitch)
    RopeThickness = 0.15, -- studs: how thick the rope looks
    TipOffset = 1.05, -- studs from a hitch's centre along its Y axis to the middle of its ball (keep it in step with Details.hitch)
    SwingAngle = 80, -- (bar only) degrees the towed vehicle may swing away from the drawbar before the joint stops it (a jackknife limit)
    TwistLimit = 30, -- (bar only) degrees it may roll about the drawbar, either way
    Friction = 0, -- (bar only) joint friction torque: raise it to damp trailer sway (0 = swings freely)
    BarThickness = 0.35, -- studs: (bar only) how thick the drawbar looks
    Cooldown = 0.5, -- seconds between couple / release presses
    SnapRange = 30, -- studs: how far a Ball / Control Hitch reaches to pull a trailer onto its ball
    TowedGrip = 0.35, -- share of normal sideways grip on towed wheels: lower pulls the tow vehicle less, but slides more
    SnapMaxSpeed = 5 -- studs/s: the tow vehicle must be slower than this to snap
}

-- Release Bolt, Booster, Warhead and Respawner (see server/Weapons)
Config.Weapons = {
    KeyNames = { "J", "L", "'" }, -- what the properties panel shows, in the order of Config.Keys.Release
    Cooldown = 0.2, -- seconds between release presses
    EjectSpeed = 15, -- studs/s the released chunk is pushed out of the bolt at
    BoostAccel = 250, -- studs/s^2 one Booster gives the released chunk (several add up)
    BoostTime = 1.5, -- seconds a Booster burns
    ArmDelay = 0.25, -- seconds after release before a Warhead can go off
    BlastRadius = 8, -- studs
    BlastDamage = 80, -- at the centre; half of it at the edge
    FiredLifetime = 15, -- seconds before a released chunk is removed (crash wreckage stays, see Damage.DebrisLimit)
    FireKeyNames = { "1", "2", "3" }, -- same order as Config.Keys.Fire
    Reload = 1.2, -- seconds between shots, per cannon
    ShellSpeed = 250, -- studs/s, on top of the vehicle's own speed
    ShellGravity = 0.25, -- share of normal gravity: how much shells arc
    ShellLifetime = 6, -- seconds before a shell that hits nothing is removed
    ShellRadius = 5, -- studs: blast of a shell
    ShellDamage = 45, -- at the centre; half of it at the edge
    RespawnDelay = 8 -- seconds after something on a Respawner is lost
}

-- Seeker (see server/Missiles)
Config.Missiles = {
	LockRange = 500, -- studs
	LockAngle = 45, -- degrees either side of the nose that a target can be picked in
	LockOwn = false, -- true lets it chase your own other vehicles, handy for testing alone
	TurnRate = 90, -- degrees per second: lower is easier to dodge
	Accel = 120, -- studs/s^2 per Booster
	MaxSpeed = 180, -- studs/s
	FuelTime = 6, -- seconds of powered, guided flight
}

-- Ram Spikes, Saw Blade and Flamethrower (see server/Melee)
Config.Melee = {
	Tick = 0.15, -- seconds between damage checks
	HoldGrace = 0.35, -- seconds without a key message before it counts as let go
	Spike = {
		Reach = 1.2, -- studs from the part's centre to the middle of the spikes
		Box = Vector3.new(2, 1.6, 2),
		LookAhead = 0.08, -- seconds
		MinSpeed = 12, -- studs/s of closing speed before they hurt
		DamagePerSpeed = 1.2,
		Cooldown = 0.6, -- seconds before the same vehicle can be stabbed again
	},
	Saw = {
		Reach = 1.8, -- studs from the part's centre to the blade's
		Box = Vector3.new(0.8, 3, 3),
		Damage = 10, -- per tick
	},
	Flame = {
		Range = 10, -- studs
		Radius = 2.2, -- at the far end
		Damage = 5, -- per tick
	},
}

-- Boats (client/Marine). Drags and responses are fractions per second; turn rates are radians per second.
Config.Water = {
    Drag = 0.3, -- slows the hull going forward
    SideDrag = 2.5, -- resists sliding sideways
    BobDamping = 1.5, -- calms bouncing on the surface
    TurnResponse = 3, -- how quickly the boat reaches its turn rate, or stops turning
    MotorTurn = 0.6, -- turn rate from the motors' swivel, while under throttle
    RudderTurn = 0.8, -- turn rate each rudder adds at RudderSpeed
    RudderSpeed = 30,
    MaxTurn = 2,
    MaxAccel = 500, -- most one motor can push, as studs/s^2 of the boat's mass (before the water's drag)
    MaxPower = 8, -- how many times its Thrust a motor can wind up to while short of its top speed
    WindUp = 3, -- how fast it winds up, per second
    Reverse = 0.5, -- share of the top speed going backwards
    Level = 12, -- how hard a hull is held level, rad/s^2 per radian of lean (0 = off)
    LevelDamping = 4 -- calms rocking
}

Config.Thruster = {
    Keys = {
        Enum.KeyCode.KeypadEight,
        Enum.KeyCode.KeypadTwo,
        Enum.KeyCode.KeypadFour,
        Enum.KeyCode.KeypadSix,
        Enum.KeyCode.KeypadSeven,
        Enum.KeyCode.KeypadNine,
        Enum.KeyCode.KeypadOne,
        Enum.KeyCode.KeypadThree
    },
    KeyNames = {"Num 8", "Num 2", "Num 4", "Num 6", "Num 7", "Num 9", "Num 1", "Num 3"}, -- what the properties panel shows (same order; at most Config.Channels.Count keys, they borrow its colours)
    Response = 10 -- how fast a thruster reaches full thrust or lets go, in fractions of full per second (10 = a tenth of a second)
}

-- Sound and particle effects while driving (see client/VehicleEffects). They are made on the driver's
-- client only, so other players neither see nor hear them.
-- Sounds are Roblox asset ids, e.g. "rbxassetid://1234567". An empty string leaves that sound out; none are
-- set by default because an id can't be checked from here. Find loops in the Creator Store (Audio) and paste
-- the ids in. Engine, Rotor and Thruster should be seamless loops: their pitch changes with revs / throttle.
Config.Effects = {
    Enabled = true, -- false turns the whole system off for everyone, whatever the Settings menu switch says
    MasterVolume = 1, -- multiplies every volume below
    RollOffMaxDistance = 150, -- studs: how far away the sounds can be heard
    Sounds = {
        Engine = "rbxassetid://80317022777602", -- cars: a loop pitched by revs
        Rotor = "rbxassetid://112802001887054", -- propellers and jets: a loop pitched by the throttle level
        Thruster = "rbxassetid://77246158727159", -- thrusters: a loop that gets louder the harder they fire
        Skid = "rbxassetid://88741859649592", -- tyres sliding: a loop that gets louder the more they slide
        Place = "rbxasset://sounds/woodplastic.mp3",
        -- Remove = "rbxasset://sounds/snap.mp3",
        Paint = "rbxasset://sounds/splat.mp3",
        Cannon = "rbxasset://sounds/collide.mp3",
        Explosion = "rbxasset://sounds/collide.mp3",
        Crash = "rbxasset://sounds/metal.mp3",
        HitMarker = "rbxasset://sounds/electronicpingshort.mp3"
    },
    -- Range is how far (studs) a sound carries, when it isn't RollOffMaxDistance below
    OneShots = {
        Place = { Volume = 0.6, Pitch = 1 },
        -- Remove = { Volume = 0.6, Pitch = 1 },
        Paint = { Volume = 0.5, Pitch = 1 },
        Cannon = { Volume = 0.8, Pitch = 0.7, Range = 400 },
        Explosion = { Volume = 1, Pitch = 0.45, Range = 600 },
        Crash = { Volume = 1, Pitch = 0.8, Range = 250 },
        HitMarker = { Volume = 0.6, Pitch = 1 }
    },
    Engine = {
        IdleVolume = 0.3, -- volume with no throttle
        MaxVolume = 0.8,
        IdlePitch = 0.7, -- PlaybackSpeed at rest, rising to MaxPitch at the top speed of the current gear
        MaxPitch = 1.9,
        BoostPitch = 0.15, -- added while a Turbo is boosting
        ThrottleRev = 0.35, -- revs the engine reaches under full throttle even when standing still
        Response = 6 -- how fast the revs follow (per second)
    },
    Rotor = {
        MinVolume = 0.3,
        MaxVolume = 0.9,
        IdlePitch = 0.6,
        MaxPitch = 1.5,
        BoostPitch = 0.1,
        Response = 4
    },
    Thruster = {
        Volume = 0.7, -- at full thrust
        Pitch = 1
    },
    Exhaust = { -- flames out of thrusters and jets
        MaxRate = 60, -- particles per second at full thrust
        Lifetime = NumberRange.new(0.15, 0.3),
        Speed = NumberRange.new(18, 26), -- studs/s
        Spread = 4 -- degrees
    },
    Skid = { -- tyre smoke and the skid sound
        MinSpeed = 6, -- studs/s: no smoke below this (a vehicle turning on the spot doesn't smoke)
        MaxRate = 30, -- smoke particles per second per tyre at full skid
        Volume = 0.6,
        Response = 8,
        Color = Color3.fromRGB(205, 205, 210),
        MinSideSpeed = 5, -- studs/s of sideways slide before a tyre counts as skidding at all
        FullSideSpeed = 16 -- ... and as skidding fully (see Behaviors/Wheel)
    }
}

-- Screen feedback (see client/Feedback)
Config.Feedback = {
    FullImpact = 150, -- damage in one hit that gives the strongest shake and flash
    MinShake = 0.3, -- 0..1: the least a hit of any size shakes
    ShakeAngle = 3, -- degrees at the strongest
    ShakeSpeed = 25, -- how fast it rattles
    ShakeTime = 0.6, -- seconds for the strongest shake to die away
    FlashStrength = 0, -- 0..1: how solid the red flash gets (0 = no flash)
    MarkerTime = 0.25, -- seconds the hit marker stays up
    MuzzleTime = 0.08 -- seconds a cannon's muzzle flash lasts
}

return Config