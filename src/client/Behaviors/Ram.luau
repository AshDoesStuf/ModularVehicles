-- Lengthens / shortens a ram's rod (see server/Rams) while its group's keys are held
local Util = require(script.Parent.Util)

local Ram = {}

function Ram.step(ctx, part: BasePart, dt: number)
	local rod = part:FindFirstChild("Ram")
	if not rod or not rod:IsA("RodConstraint") then
		return
	end
	local state = Util.state(ctx, part)
	local rest = rod:GetAttribute("Rest")
	state.extension = state.extension or rod.Length - rest
	local input = ctx.hingeInput[part:GetAttribute("Channel") or 1] or 0
	state.extension = math.clamp(
		state.extension + input * (part:GetAttribute("Speed") or 3) * dt,
		part:GetAttribute("MinTravel") or 0,
		part:GetAttribute("MaxTravel") or 6
	)
	rod.Length = math.max(rest + state.extension, 0.5)
end

return Ram
