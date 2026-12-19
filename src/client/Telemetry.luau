--[[
	Telemetry
	A tiny one-way mailbox from the physics code to the visuals. The driver's Wheel behaviour
	records the exact steering angle each wheel is using, so WheelVisuals can show precisely what
	the physics is doing for the local driver. Everyone else's wheels fall back to an estimate.
	Weak tables, so destroyed wheels clean themselves up.
]]

local Telemetry = {}

local angles: { [BasePart]: number } = setmetatable({}, { __mode = "k" })
local times: { [BasePart]: number } = setmetatable({}, { __mode = "k" })

function Telemetry.recordSteer(wheel: BasePart, angle: number)
	angles[wheel] = angle
	times[wheel] = os.clock()
end

-- The recorded steering angle, or nil if the physics hasn't updated it within maxAge seconds
function Telemetry.steer(wheel: BasePart, maxAge: number): number?
	local time = times[wheel]
	if time and os.clock() - time <= maxAge then
		return angles[wheel]
	end
	return nil
end

return Telemetry
