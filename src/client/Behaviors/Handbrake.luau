--[[
	Handbrake behaviour
	With at least one Handbrake fitted, holding the handbrake key (Config.Keys.Handbrake) locks the
	wheels that don't steer and drops their grip to the module's Grip fraction, which is what lets
	the rear slide for drifts. The wheels read ctx.handbrake / ctx.handbrakeGrip.
]]

local Handbrake = {}

function Handbrake.prepare(ctx, handbrakes)
	if #handbrakes == 0 then
		return
	end
	local grip = 1
	for _, handbrake in handbrakes do
		grip = math.min(grip, handbrake:GetAttribute("Grip") or 0.3)
	end
	ctx.handbrake = ctx.handbrakeInput == true
	ctx.handbrakeGrip = grip
end

return Handbrake
