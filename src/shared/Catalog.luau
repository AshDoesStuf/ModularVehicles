--[[
	Catalog
	Data-only definitions of everything the player can build with.

	Bodies   - the base hull a vehicle starts from.
	Modules  - things that snap into a socket. `Module` becomes the part's `Kind` attribute and
	           decides which behaviour drives it; `Attributes` are copied onto the part, so tuning a
	           module is just editing numbers here.
	Sockets  - generated automatically, one per distinct SocketType, so adding a module never
	           needs a hand-written socket entry.

	Axis: which local axis of the module points away from the surface it is mounted on.
	      "X" -> wheels, wings, propellers, jets (axle / span / thrust axis)
	      "Y" -> blocky things that simply sit on top of a socket

	Mirrorable: placing it also places a copy on the other side of the vehicle when Mirror is on.

	To add a module: add an entry to `modules` and to `order`, add its Kind to VehicleScan.KINDS
	and write a behaviour (see README).
]]

local Catalog = {}

Catalog.Bodies = {
	small = { Name = "Small", Size = Vector3.new(6, 1.2, 10), Color = Color3.fromRGB(96, 130, 182) },
	medium = { Name = "Medium", Size = Vector3.new(8, 1.4, 14), Color = Color3.fromRGB(182, 120, 96) },
	large = { Name = "Large", Size = Vector3.new(10, 1.6, 20), Color = Color3.fromRGB(120, 168, 110) },
}

local modules = {
	wheel = {
		Module = "wheel",
		SocketType = "wheel",
		Name = "Wheel",
		Mirrorable = true,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.2, 3.2, 3.2),
		Axis = "X",
		Color = Color3.fromRGB(35, 35, 40),
		SocketColor = Color3.fromRGB(80, 200, 120),
		Attributes = { Radius = 1.6, Driven = false, Steers = false },
	},
	engine = {
		Module = "engine",
		SocketType = "engine",
		Name = "Engine",
		Size = Vector3.new(3, 2.4, 4),
		Axis = "Y",
		Color = Color3.fromRGB(150, 60, 55),
		Material = Enum.Material.Metal,
		SocketColor = Color3.fromRGB(235, 100, 80),
		-- Thrust is total drive force, split between the driven wheels
		Attributes = { Thrust = 2400, TopSpeed = 110 },
	},
	transmission = {
		Module = "transmission",
		SocketType = "transmission",
		Name = "Transmission",
		Size = Vector3.new(2, 1.4, 2.6),
		Axis = "Y",
		Color = Color3.fromRGB(170, 140, 60),
		Material = Enum.Material.Metal,
		SocketColor = Color3.fromRGB(240, 190, 70),
		-- Automatic gearbox: `Gears` ratios spread from LowRatio (launch) to HighRatio (cruise).
		-- Low ratio = more pull, lower top speed; high ratio = the opposite. Without one the
		-- engine drives the wheels directly at reduced force and top speed (Config.Drive.DirectDrive).
		Attributes = { Gears = 4, LowRatio = 1.6, HighRatio = 0.85 },
	},
	wing = {
		Module = "wing",
		SocketType = "wing",
		Name = "Wing",
		Mirrorable = true,
		Size = Vector3.new(10, 0.35, 4),
		Axis = "X",
		Color = Color3.fromRGB(210, 215, 225),
		SocketColor = Color3.fromRGB(90, 170, 240),
		Attributes = { Area = 36 },
	},
	propeller = {
		Module = "propeller",
		SocketType = "propeller",
		Name = "Propeller",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, 5, 5),
		Axis = "X",
		Color = Color3.fromRGB(120, 90, 160),
		SocketColor = Color3.fromRGB(190, 120, 240),
		Attributes = { Thrust = 3500 },
	},
	jet = {
		Module = "jet",
		SocketType = "jet",
		Name = "Jet Engine",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(5, 2.6, 2.6),
		Axis = "X",
		Color = Color3.fromRGB(90, 96, 110),
		Material = Enum.Material.Metal,
		SocketColor = Color3.fromRGB(255, 150, 60),
		-- more thrust than a propeller and it keeps pushing at far higher speeds
		Attributes = { Thrust = 6500, MaxSpeed = 420 },
	},
	spoiler = {
		Module = "spoiler",
		SocketType = "spoiler",
		Name = "Spoiler",
		Size = Vector3.new(5, 0.4, 1.8),
		Axis = "Y",
		Color = Color3.fromRGB(30, 30, 36),
		SocketColor = Color3.fromRGB(120, 120, 240),
		-- pushes the car into the ground in proportion to speed squared: more grip, a bit more drag
		Attributes = { Area = 10, CL = 0.9 },
	},
	turbo = {
		Module = "turbo",
		SocketType = "turbo",
		Name = "Turbo",
		Size = Vector3.new(1.6, 1.6, 2.4),
		Axis = "Y",
		Color = Color3.fromRGB(70, 160, 220),
		Material = Enum.Material.Metal,
		SocketColor = Color3.fromRGB(80, 230, 255),
		-- hold the boost key: +Power thrust for Duration seconds, then Recharge seconds to refill.
		-- several turbos add their power and duration together.
		Attributes = { Power = 0.6, Duration = 3, Recharge = 7 },
	},
	handbrake = {
		Module = "handbrake",
		SocketType = "handbrake",
		Name = "Handbrake",
		Size = Vector3.new(1, 1.4, 1),
		Axis = "Y",
		Color = Color3.fromRGB(200, 50, 50),
		SocketColor = Color3.fromRGB(255, 90, 90),
		-- while held, non-steering wheels keep only this fraction of their grip (so the rear slides)
		Attributes = { Grip = 0.3 },
	},
	spring_soft = {
		Module = "spring",
		SocketType = "spring",
		Name = "Off-road Spring",
		Size = Vector3.new(1.2, 2, 1.2),
		Axis = "Y",
		Color = Color3.fromRGB(230, 190, 60),
		SocketColor = Color3.fromRGB(240, 220, 100),
		-- longer, softer suspension: smooths bumps and landings
		Attributes = { TravelBonus = 1.2, DampingBonus = 0 },
	},
	spring_sport = {
		Module = "spring",
		SocketType = "spring",
		Name = "Sport Spring",
		Size = Vector3.new(1.2, 1.4, 1.2),
		Axis = "Y",
		Color = Color3.fromRGB(220, 90, 60),
		SocketColor = Color3.fromRGB(240, 220, 100),
		-- shorter, stiffer and better damped: flatter in corners, harsher over bumps
		Attributes = { TravelBonus = -0.5, DampingBonus = 0.15 },
	},
	servo = {
		Module = "servo",
		SocketType = "servo",
		Name = "Steering Servo",
		Size = Vector3.new(1.4, 1.4, 1.4),
		Axis = "Y",
		Color = Color3.fromRGB(110, 200, 140),
		SocketColor = Color3.fromRGB(140, 255, 180),
		-- more steering angle (also at speed) and quicker response
		Attributes = { AngleBonus = 0.3, ResponseBonus = 0.8 },
	},
}

-- Order shown in the build palette
local order = {
	"wheel", "engine", "transmission",
	"wing", "propeller", "jet",
	"spoiler", "turbo", "handbrake",
	"spring_soft", "spring_sport", "servo",
}

Catalog.Items = {}
Catalog.SocketColors = {}
Catalog.Palette = { Sockets = {}, Modules = order }

local seenSockets = {}
for _, id in order do
	local def = modules[id]
	def.Kind = "module"
	def.Material = def.Material or Enum.Material.SmoothPlastic
	Catalog.Items[id] = def

	if not seenSockets[def.SocketType] then
		seenSockets[def.SocketType] = true
		local socketId = "socket_" .. def.SocketType
		Catalog.Items[socketId] = {
			Kind = "socket",
			SocketType = def.SocketType,
			Mirrorable = def.Mirrorable,
			Name = def.SocketType:sub(1, 1):upper() .. def.SocketType:sub(2) .. " Socket",
		}
		Catalog.SocketColors[def.SocketType] = def.SocketColor
		table.insert(Catalog.Palette.Sockets, socketId)
	end
end

Catalog.DrivetrainModes = { "FWD", "RWD", "AWD" }

return Catalog
