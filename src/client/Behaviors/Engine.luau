--[[
	Engine behaviour
	Engines don't move anything themselves. They add to a shared power pool (total thrust and top
	speed) that the wheels then draw from. Two engines = double the thrust.
]]

local Engine = {}

function Engine.prepare(ctx, engines)
	local thrust = 0
	local topSpeed = 0
	for _, engine in engines do
		thrust += engine:GetAttribute("Thrust") or 0
		topSpeed = math.max(topSpeed, engine:GetAttribute("TopSpeed") or 0)
	end
	ctx.engineThrust = thrust
	ctx.engineTopSpeed = topSpeed
end

return Engine
