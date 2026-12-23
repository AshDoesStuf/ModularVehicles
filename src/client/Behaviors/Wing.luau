--[[
	Wing behaviour
	A simple lift/drag model. The force is applied at the wing's own position (so lift ahead of or
	behind the centre of mass makes a pitching moment, which PitchTrim cancels), but the airflow is
	the vehicle's own velocity, not the velocity at the wing. Reading it at the wing made every
	spin of the plane change the force on both wings, which at speed acts like a very stiff damper
	and shakes the plane when the forces are only updated once per frame.

	  angle of attack  between the wing's chord line and the airflow
	  lift             slope * angle, capped, and fading after the stall angle
	  drag             base + induced (grows with lift squared)

	A wing is a thin box; its local Z axis is the chord and its local Y axis the "up" face. Both are
	flipped as needed so a wing mounted on the left or right side works the same way.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)
local Util = require(script.Parent.Util)

local Wing = {}

local MIN_AIRSPEED = 2

function Wing.step(ctx, wing: BasePart, dt: number)
	local force = Util.force(ctx, wing)
	if not force then
		return
	end

	local air = Config.Air
	local area = wing:GetAttribute("Area") or 10
	local velocity = ctx.velocity
	local speed = velocity.Magnitude
	if speed < MIN_AIRSPEED then
		force.Force = Vector3.zero
		return
	end
	local flow = velocity / speed
	local dynamicPressure = 0.5 * air.Density * speed * speed

	local cframe = wing.CFrame
	local chord = cframe.LookVector
	if chord:Dot(ctx.forward) < 0 then
		chord = -chord
	end
	local liftAxis = cframe.UpVector
	if liftAxis:Dot(ctx.up) < 0 then
		liftAxis = -liftAxis
	end

	local alongChord = velocity:Dot(chord)
	local lift = Vector3.zero
	local liftCoefficient = 0
	if alongChord > 0 then
		-- incidence only applies to a level wing: a vertical fin must not push sideways by itself
		local incidence = air.Incidence * math.max(liftAxis:Dot(ctx.up), 0)
		local angle = math.atan2(-velocity:Dot(liftAxis), alongChord) + incidence
		liftCoefficient = math.clamp(air.LiftSlope * angle, -air.MaxCL, air.MaxCL)
		local pastStall = math.abs(angle) - air.StallAngle
		if pastStall > 0 then
			liftCoefficient *= 1 - 0.45 * math.clamp(pastStall / air.StallRange, 0, 1)
		end
		-- lift is perpendicular to the airflow, on the wing's up side
		local liftDirection = liftAxis - flow * liftAxis:Dot(flow)
		if liftDirection.Magnitude > 1e-3 then
			lift = liftDirection.Unit * (dynamicPressure * area * liftCoefficient)
		end
	end

	local dragCoefficient = air.BaseDrag + air.InducedDrag * liftCoefficient * liftCoefficient
	if alongChord <= 0 then
		dragCoefficient = 0.5 -- flying backwards: just a flat plate
	end
	local drag = -flow * (dynamicPressure * area * dragCoefficient)

	-- safety net so a numerical spike can never launch the vehicle
	local total = lift + drag
	local limit = ctx.mass * workspace.Gravity * 6
	if total.Magnitude > limit then
		total = total.Unit * limit
	end
	force.Force = total
end

return Wing
