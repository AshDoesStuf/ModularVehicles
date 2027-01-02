--[[
	Telemetry
	A tiny one-way mailbox from the physics code to the visuals. The driver's Wheel behaviour
	records the exact steering angle each wheel is using (and the Propeller behaviour how hard each
	propeller is pushing), so the visuals can show precisely what the physics is doing for the
	local driver. Everyone else's wheels fall back to an estimate.
	Weak tables, so destroyed wheels clean themselves up.
]]

local Telemetry = {}

local angles: { [BasePart]: number } = setmetatable({}, { __mode = "k" })
local times: { [BasePart]: number } = setmetatable({}, { __mode = "k" })

function Telemetry.recordSteer(wheel: BasePart, angle: number)
	angles[wheel] = angle
	times[wheel] = os.clock()
end

local thrusts: { [BasePart]: number } = setmetatable({}, { __mode = "k" })
local thrustTimes: { [BasePart]: number } = setmetatable({}, { __mode = "k" })

-- The propeller's behaviour records how hard it is pushing (0 to 1), so PropellerVisuals can spin
-- the blades to match for the local driver
function Telemetry.recordThrust(propeller: BasePart, level: number)
	thrusts[propeller] = level
	thrustTimes[propeller] = os.clock()
end

-- The recorded thrust level (0 to 1), or nil if the physics hasn't updated it within maxAge seconds
function Telemetry.thrust(propeller: BasePart, maxAge: number): number?
	local time = thrustTimes[propeller]
	if time and os.clock() - time <= maxAge then
		return thrusts[propeller]
	end
	return nil
end

local marine: { [BasePart]: { throttle: number, steer: number, time: number } } = setmetatable({}, { __mode = "k" })

-- What Marine is feeding a boat motor or rudder, so MarineVisuals can match it for the local driver
function Telemetry.recordMarine(part: BasePart, throttle: number, steer: number)
	marine[part] = { throttle = throttle, steer = steer, time = os.clock() }
end

-- Throttle and steer (-1 to 1), or nil if the physics hasn't updated them within maxAge seconds
function Telemetry.marine(part: BasePart, maxAge: number): (number?, number?)
	local record = marine[part]
	if record and os.clock() - record.time <= maxAge then
		return record.throttle, record.steer
	end
	return nil, nil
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
