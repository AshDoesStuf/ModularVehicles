--[[
	Drivetrain
	FWD / RWD / AWD is nothing more than a per-wheel `Driven` attribute.
	A wheel's axle is decided by where it sits along the vehicle, measured from its centre of mass:
	  front  - ahead of the middle band
	  mid    - inside the middle band (counts as rear for RWD)
	  rear   - behind the middle band
	Because the vehicle can be any shape, the defaults are worked out again whenever a part is
	added or removed (refresh). A wheel the player has set by hand (Toggle Driven / Toggle
	Steers marks it `Manual`) keeps its flags.
]]

local Config = require(script.Parent.Config)

local Drivetrain = {}

-- Centre of mass of everything on the vehicle, in world space
function Drivetrain.centreOfMass(vehicle: Model): Vector3
	local total = 0
	local weighted = Vector3.zero
	for _, child in vehicle:GetChildren() do
		if child:IsA("BasePart") and not child.Massless then
			total += child.Mass
			weighted += child.Position * child.Mass
		end
	end
	if total <= 0 then
		return vehicle.PrimaryPart and vehicle.PrimaryPart.Position or Vector3.zero
	end
	return weighted / total
end

-- Which axle a wheel is on. `centre` (the vehicle's centre of mass) is looked up if not given.
function Drivetrain.axleOf(body: BasePart, wheel: BasePart, centre: Vector3?): string
	local middle = centre
	if not middle then
		local vehicle = body.Parent
		if vehicle and vehicle:IsA("Model") then
			middle = Drivetrain.centreOfMass(vehicle)
		else
			middle = body.Position
		end
	end
	local wheelZ = body.CFrame:PointToObjectSpace(wheel.Position).Z
	local middleZ = body.CFrame:PointToObjectSpace(middle).Z
	local deadzone = Config.Build.AxleDeadzone
	if wheelZ < middleZ - deadzone then
		return "front"
	elseif wheelZ > middleZ + deadzone then
		return "rear"
	end
	return "mid"
end

function Drivetrain.isDriven(mode: string, axle: string): boolean
	if mode == "FWD" then
		return axle == "front"
	elseif mode == "RWD" then
		return axle ~= "front"
	end
	return true -- AWD
end

-- Sets sensible defaults on a freshly placed wheel: drive per the current mode, steer if at the front.
function Drivetrain.setupWheel(vehicle: Model, wheel: BasePart)
	local body = vehicle.PrimaryPart
	if not body then
		return
	end
	local axle = Drivetrain.axleOf(body, wheel)
	wheel:SetAttribute("Driven", Drivetrain.isDriven(vehicle:GetAttribute("Drivetrain"), axle))
	wheel:SetAttribute("Steers", axle == "front")
end

-- Which way round a wheel rolls, for wheels on an arm (see Behaviors/Wheel). A wheel's axle only says
-- which line it rolls along, not which way is "forward", and an arm can turn the wheel any way round.
-- So this is worked out once, while the vehicle is still (anchored, arms at rest), in the core's own
-- space: forward is the way the wheel would roll towards the nose, or towards +X if it rolls sideways.
-- Wheels on the main body ignore it.
function Drivetrain.setupRollSign(vehicle: Model, wheel: BasePart)
	local body = vehicle.PrimaryPart
	if not body then
		return
	end
	local axle = body.CFrame:VectorToObjectSpace(wheel.CFrame.RightVector)
	local roll = axle:Cross(Vector3.yAxis) -- the direction axle x up points in; rolling is along it, one way or the other
	local key = if math.abs(roll.Z) > 0.1 then -roll.Z else roll.X
	wheel:SetAttribute("RollSign", if key >= 0 then 1 else -1)
end

-- Re-derives Driven / Steers for every wheel the player hasn't set by hand. Call after the
-- shape of the vehicle changes, since moving the centre of mass can move wheels between axles.
function Drivetrain.refresh(vehicle: Model)
	local body = vehicle.PrimaryPart
	if not body then
		return
	end
	local centre = Drivetrain.centreOfMass(vehicle)
	local mode = vehicle:GetAttribute("Drivetrain")
	for _, child in vehicle:GetChildren() do
		if child:GetAttribute("Kind") == "wheel" and not child:GetAttribute("Manual") then
			local axle = Drivetrain.axleOf(body, child, centre)
			child:SetAttribute("Driven", Drivetrain.isDriven(mode, axle))
			child:SetAttribute("Steers", axle == "front")
		end
	end
end

-- Switches the whole vehicle to a drivetrain mode (rewrites every wheel's Driven flag).
function Drivetrain.setMode(vehicle: Model, mode: string)
	local body = vehicle.PrimaryPart
	vehicle:SetAttribute("Drivetrain", mode)
	if not body then
		return
	end
	local centre = Drivetrain.centreOfMass(vehicle)
	for _, child in vehicle:GetChildren() do
		if child:GetAttribute("Kind") == "wheel" then
			local axle = Drivetrain.axleOf(body, child, centre)
			child:SetAttribute("Driven", Drivetrain.isDriven(mode, axle))
		end
	end
end

return Drivetrain