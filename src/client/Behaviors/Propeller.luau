--[[
	Propeller behaviour
	Pushes along its own axle, whichever way that points relative to the vehicle's nose, so a
	propeller on the front (tractor) or back (pusher) both drive the vehicle forward.
	Thrust follows W and fades out toward Config.Air.PropMaxSpeed.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)
local Util = require(script.Parent.Util)

local Propeller = {}

function Propeller.step(ctx, propeller: BasePart, dt: number)
	local force = Util.force(ctx, propeller)
	if not force then
		return
	end

	local axis = propeller.CFrame.RightVector
	local alignment = axis:Dot(ctx.forward)
	local direction = if alignment >= 0 then axis else -axis

	-- jets reuse this behaviour with a higher MaxSpeed attribute
	local maxSpeed = propeller:GetAttribute("MaxSpeed") or Config.Air.PropMaxSpeed
	local speedFade = math.clamp(1 - math.max(ctx.forwardSpeed, 0) / maxSpeed, 0, 1)
	local thrust = (propeller:GetAttribute("Thrust") or 0)
		* math.max(ctx.throttle, 0)
		* math.abs(alignment)
		* speedFade
		* ctx.boost
	force.Force = direction * thrust
end

return Propeller
