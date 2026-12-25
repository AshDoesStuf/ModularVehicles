--[[
	Limiter behaviour (Tilt Limiter module)
	"Angle mode": in the air, the pitch and roll keys ask for a tilt instead of a spin. Holding a key
	leans the vehicle up to MaxTilt and keeps it there; letting go levels it. With several limiters
	the smallest MaxTilt wins. Flight applies it (Limiter.accel).
]]

local Limiter = {}

local STIFFNESS = 12 -- rad/s^2 per radian away from the wanted tilt
local DAMPING = 7 -- 1/s
local MAX_ACCEL = 12 -- rad/s^2

function Limiter.prepare(ctx, limiters)
	for _, part in limiters do
		local tilt = math.rad(part:GetAttribute("MaxTilt") or 25)
		ctx.maxTilt = math.min(ctx.maxTilt or tilt, tilt)
	end
end

-- Pitch (nose up) and roll (left) accelerations. roll is the steer input, positive = right.
-- spin is the angular velocity in the vehicle's own axes.
function Limiter.accel(ctx, roll: number, spin: Vector3): (number, number)
	local pitchAngle = math.asin(math.clamp(ctx.forward.Y, -1, 1))
	-- atan2 with up.Y, so an upside-down vehicle reads as fully rolled over and rights itself
	local rollAngle = math.atan2(ctx.cf.RightVector.Y, ctx.up.Y)
	local pitch = STIFFNESS * (ctx.pitch * ctx.maxTilt - pitchAngle) - DAMPING * spin.X
	local left = STIFFNESS * (-roll * ctx.maxTilt - rollAngle) - DAMPING * spin.Z
	return math.clamp(pitch, -MAX_ACCEL, MAX_ACCEL), math.clamp(left, -MAX_ACCEL, MAX_ACCEL)
end

return Limiter
