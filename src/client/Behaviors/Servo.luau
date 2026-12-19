--[[
	Servo behaviour (steering servo)
	Widens the steering angle (including at speed, where it normally fades) and speeds up how fast
	the wheels reach it. Bonuses stack. The wheels read the result from ctx.
]]

local Servo = {}

function Servo.prepare(ctx, servos)
	local angle = 1
	local response = 1
	for _, servo in servos do
		angle += servo:GetAttribute("AngleBonus") or 0
		response += servo:GetAttribute("ResponseBonus") or 0
	end
	ctx.steerAngleScale = math.min(angle, 2)
	ctx.steerResponseScale = response
end

return Servo
