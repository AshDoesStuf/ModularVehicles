--[[
	Spring behaviour (suspension upgrade)
	Spring modules adjust the whole suspension: TravelBonus lengthens (softer) or shortens
	(stiffer) the spring range, DampingBonus changes how quickly it settles. Bonuses from several
	springs add up. The wheels read the result from ctx, so there is no per-wheel wiring.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)

local Spring = {}

function Spring.prepare(ctx, springs)
	local travel = Config.Drive.SpringTravel
	local damping = Config.Drive.DampingRatio
	for _, spring in springs do
		travel += spring:GetAttribute("TravelBonus") or 0
		damping += spring:GetAttribute("DampingBonus") or 0
	end
	ctx.springTravel = math.clamp(travel, Config.Drive.MinTravel, Config.Drive.MaxTravel)
	ctx.dampingRatio = math.clamp(damping, 0.2, 1.5)
end

return Spring
