--[[
	MovePose
	Where the Move tool puts a vehicle. Shared, so the client's live preview and the server's final
	placement run the same code and agree.

	  MovePose.apply(vehicle, ground, forward, lift) -> boolean

	Stands the vehicle upright over `ground` (a point on the floor, under its pivot), facing `forward`
	(flat), `lift` studs up, then slides it into its owner's build zone. False when it can't fit there:
	the vehicle has then been moved anyway, so the caller puts it back.
]]

local Zones = require(script.Parent.Zones)

local CLEARANCE = 0.05

local MovePose = {}

function MovePose.apply(vehicle: Model, ground: Vector3, forward: Vector3, lift: number): boolean
	local body = vehicle.PrimaryPart :: BasePart
	-- stand it upright first, so the bounding box's height is the real height
	vehicle:PivotTo(CFrame.lookAt(body.Position, body.Position + forward))
	local boxCFrame, boxSize = vehicle:GetBoundingBox()
	local bottomOffset = body.Position.Y - (boxCFrame.Position.Y - boxSize.Y / 2)
	local position = Vector3.new(ground.X, ground.Y + bottomOffset + lift + CLEARANCE, ground.Z)
	vehicle:PivotTo(CFrame.lookAt(position, position + forward))
	return Zones.nudgeInside(vehicle)
end

return MovePose
