--[[
	Turbo behaviour
	Hold the boost key (Config.Keys.Boost) for extra thrust. A boost "tank" drains while boosting
	and refills when you let go. If it runs dry it stays locked until it has refilled a little, so
	you can't feather it at zero. Several turbos add power and tank size together.

	Writes ctx.boost (1 = none) which the wheels and propellers/jets multiply into their thrust,
	and ctx.boostEnergy (0..1) for the HUD. The tank level lives in ctx.boostState so it survives
	between frames.
]]

local Turbo = {}

local RELOCK_LEVEL = 0.3

function Turbo.prepare(ctx, turbos)
	local count = #turbos
	if count == 0 then
		return
	end

	local power, duration, recharge = 0, 0, 0
	for _, turbo in turbos do
		power += turbo:GetAttribute("Power") or 0.5
		duration += turbo:GetAttribute("Duration") or 3
		recharge += turbo:GetAttribute("Recharge") or 7
	end
	recharge /= count

	local state = ctx.boostState
	state.energy = state.energy or 1
	if state.locked and state.energy >= RELOCK_LEVEL then
		state.locked = false
	end

	local active = ctx.boostInput == true and not state.locked and state.energy > 0
	if active then
		state.energy = math.max(0, state.energy - ctx.dt / math.max(duration, 0.1))
		if state.energy == 0 then
			state.locked = true
		end
	else
		state.energy = math.min(1, state.energy + ctx.dt / math.max(recharge, 0.1))
	end

	ctx.boosting = active
	ctx.boost = 1 + (if active then power else 0)
	ctx.boostEnergy = state.energy
end

return Turbo
