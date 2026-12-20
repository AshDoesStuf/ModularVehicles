--[[
	ThrottleLock
	Cruise control for the throttle, so you don't have to hold W.

	Press the lock key (Config.Keys.ThrottleLock) to latch the current throttle: the throttle you
	are holding, or full throttle if you are not holding any. Pressing it again, or pressing S
	(which also brakes / reverses as normal), lets go. W still raises the throttle above the
	locked value. Getting out of the vehicle releases the lock, unless the vehicle is set to keep running (see
	DriveController): then it stays locked until that ends.
]]

local ThrottleLock = {}

local lockedAt: number? = nil

function ThrottleLock.toggle(current: number)
	if lockedAt then
		lockedAt = nil
	else
		lockedAt = if current > 0.05 then current else 1
	end
end

function ThrottleLock.isLocked(): boolean
	return lockedAt ~= nil
end

-- `input` is what the seat reports (-1 to 1); returns the throttle to drive with
function ThrottleLock.apply(input: number): number
	if not lockedAt then
		return input
	end
	if input < -0.05 then
		lockedAt = nil
		return input
	end
	return math.max(lockedAt, input)
end

function ThrottleLock.reset()
	lockedAt = nil
end

return ThrottleLock
