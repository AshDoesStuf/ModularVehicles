--[[
	Drivetrain
	FWD / RWD / AWD is nothing more than a per-wheel `Driven` attribute.
	A wheel's axle is decided by where it sits along the body's length:
	  front  - ahead of the middle band
	  mid    - inside the middle band (counts as rear for RWD)
	  rear   - behind the middle band
	Players can still override any single wheel afterwards with the Toggle Driven tool.
]]

local Config = require(script.Parent.Config)

local Drivetrain = {}

function Drivetrain.axleOf(body: BasePart, wheel: BasePart): string
	local localPos = body.CFrame:PointToObjectSpace(wheel.Position)
	local deadzone = body.Size.Z * Config.Build.AxleDeadzone
	if localPos.Z < -deadzone then
		return "front"
	elseif localPos.Z > deadzone then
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

-- Switches the whole vehicle to a drivetrain mode (rewrites every wheel's Driven flag).
function Drivetrain.setMode(vehicle: Model, mode: string)
	local body = vehicle.PrimaryPart
	vehicle:SetAttribute("Drivetrain", mode)
	if not body then
		return
	end
	for _, child in vehicle:GetChildren() do
		if child:GetAttribute("Kind") == "wheel" then
			local axle = Drivetrain.axleOf(body, child)
			child:SetAttribute("Driven", Drivetrain.isDriven(mode, axle))
		end
	end
end

return Drivetrain
