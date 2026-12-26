--[[
	Engine behaviour
	Engines don't move anything themselves. They add to a shared power pool (total thrust and top
	speed) that the wheels then draw from. Two engines = double the thrust.
]]

local Engine = {}

local HEAT_RATE = 12 -- degrees per second at power 2
local COOL_RATE = 8 -- degrees per second without overdrive
local RECOVER_AT = 50 -- an overheated engine gets its full output back below this
local OVERHEATED_OUTPUT = 0.6

-- Overdrive (a program's `power`, 1 to 2) heats the engines; at 100 they cut back until cooled
local function overdrive(ctx): number
	local power = ctx.wantedPower or 1
	local heating = if power > 1 and not ctx.overheated then (power - 1) * HEAT_RATE else -COOL_RATE
	ctx.heat = math.clamp((ctx.heat or 0) + heating * ctx.dt, 0, 100)
	if ctx.heat >= 100 then
		ctx.overheated = true
	elseif ctx.heat <= RECOVER_AT then
		ctx.overheated = false
	end
	return if ctx.overheated then OVERHEATED_OUTPUT else power
end

function Engine.prepare(ctx, engines)
	local thrust = 0
	local topSpeed = 0
	for _, engine in engines do
		thrust += engine:GetAttribute("Thrust") or 0
		topSpeed = math.max(topSpeed, engine:GetAttribute("TopSpeed") or 0)
	end
	ctx.engineThrust = thrust * overdrive(ctx)
	ctx.engineTopSpeed = topSpeed
end

return Engine
