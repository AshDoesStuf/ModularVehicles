--[[
	Spoiler behaviour
	Downforce proportional to airspeed squared, applied at the spoiler's own position (so a rear
	spoiler also presses the tail down). More load on the tyres means more grip at speed, which is
	the whole point; a little extra drag comes with it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)
local Util = require(script.Parent.Util)

local Spoiler = {}

local MIN_SPEED = 5

function Spoiler.step(ctx, spoiler: BasePart, dt: number)
	local force = Util.force(ctx, spoiler)
	if not force then
		return
	end
	-- only air flowing front to back counts: falling or sliding sideways makes no downforce
	local airspeed = math.abs(ctx.forwardSpeed)
	if airspeed < MIN_SPEED then
		force.Force = Vector3.zero
		return
	end

	local air = Config.Air
	local area = spoiler:GetAttribute("Area") or 10
	local coefficient = spoiler:GetAttribute("CL") or 0.9
	local dynamicPressure = 0.5 * air.Density * airspeed * airspeed

	local downforce = -ctx.up * (dynamicPressure * area * coefficient)
	local drag = -ctx.velocity.Unit * (dynamicPressure * area * air.BaseDrag * 3)

	local total = downforce + drag
	local limit = ctx.mass * workspace.Gravity * 3
	if total.Magnitude > limit then
		total = total.Unit * limit
	end
	force.Force = total
end

return Spoiler
