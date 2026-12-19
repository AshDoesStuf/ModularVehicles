--[[
	Small helpers shared by the behaviours.
	Per-part scratch data lives in ctx.state[part] and is thrown away whenever the vehicle is
	rescanned, so behaviours never hold stale references.
]]

local Util = {}

function Util.state(ctx, part: BasePart)
	local state = ctx.state[part]
	if not state then
		state = {}
		ctx.state[part] = state
	end
	return state
end

-- The VectorForce the server created for this part (cached)
function Util.force(ctx, part: BasePart): VectorForce?
	local state = Util.state(ctx, part)
	local force = state.force
	if not force or force.Parent ~= part then
		force = part:FindFirstChild("Force")
		state.force = force
	end
	return force
end

-- Stop pushing (used when the driver leaves or the part is no longer counted)
function Util.release(part: BasePart)
	local force = part:FindFirstChild("Force")
	if force and force:IsA("VectorForce") then
		force.Force = Vector3.zero
	end
end

return Util
