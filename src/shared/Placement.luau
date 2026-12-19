--[[
	Placement
	Pure geometry: "if the player aims here with this item, where does it go and is it legal?"
	The client uses it for the ghost preview, the server uses the same code to validate and build,
	so what you see is what you get.

	resolve() returns a table:
	  valid        boolean
	  reason       string (when invalid)
	  cframe       where the item goes
	  host         the part it gets welded to
	  socketItemId / socketCFrame   present when a socket must be auto-created first
]]

local Config = require(script.Parent.Config)
local Catalog = require(script.Parent.Catalog)
local ModuleFactory = require(script.Parent.ModuleFactory)

local Placement = {}

local function invalid(reason: string)
	return { valid = false, reason = reason }
end

-- A frame sitting on the surface: Y = surface normal, Z = "back" of the vehicle projected onto it.
local function surfaceFrame(body: BasePart, position: Vector3, normal: Vector3): CFrame
	local up = normal.Unit
	local forward = body.CFrame.LookVector
	forward = forward - up * forward:Dot(up)
	if forward.Magnitude < 0.05 then
		-- surface faces the nose or tail, so use the body's up direction instead
		forward = body.CFrame.UpVector
		forward = forward - up * forward:Dot(up)
	end
	forward = forward.Unit
	return CFrame.fromMatrix(position, forward:Cross(up), up)
end

function Placement.resolve(vehicle: Model, itemId: string, hitPart: BasePart?, hitPos: Vector3, hitNormal: Vector3)
	local def = Catalog.Items[itemId]
	if not def then
		return invalid("Unknown item")
	end
	local body = vehicle.PrimaryPart
	if not body or not hitPart or not hitPart:IsDescendantOf(vehicle) then
		return invalid("Aim at your vehicle")
	end

	local hitKind = hitPart:GetAttribute("Kind")
	local mountInverse = ModuleFactory.mountCFrame(itemId):Inverse()

	-- Sockets go anywhere on the vehicle surface (except on other sockets)
	if def.Kind == "socket" then
		if hitKind == "socket" then
			return invalid("Can't put a socket on a socket")
		end
		local frame = surfaceFrame(body, hitPos, hitNormal)
		return { valid = true, cframe = frame * mountInverse, host = hitPart }
	end

	-- Modules snap into a matching, free socket
	if hitKind == "socket" then
		local socketType = hitPart:GetAttribute("SocketType")
		if socketType ~= def.SocketType then
			return invalid(`That is a {socketType} socket, {def.Name} needs a {def.SocketType} socket`)
		end
		if hitPart:GetAttribute("Occupied") then
			return invalid("Socket already in use")
		end
		local frame = hitPart.CFrame * ModuleFactory.socketPointCFrame()
		return { valid = true, cframe = frame * mountInverse, host = hitPart }
	end

	-- ...or onto a bare surface, which creates the socket for you
	if not Config.Build.AutoSocket then
		return invalid(`Aim at a {def.SocketType} socket`)
	end
	local socketItemId = "socket_" .. def.SocketType
	local frame = surfaceFrame(body, hitPos, hitNormal)
	local socketCFrame = frame * ModuleFactory.mountCFrame(socketItemId):Inverse()
	local moduleFrame = socketCFrame * ModuleFactory.socketPointCFrame()
	return {
		valid = true,
		cframe = moduleFrame * mountInverse,
		host = hitPart,
		socketItemId = socketItemId,
		socketCFrame = socketCFrame,
	}
end

-- Mirror a hit across the vehicle's centre plane (left <-> right) and find what is under it.
-- Returns hitPart, position, normal or nil when the hit is on the centre line or misses.
function Placement.mirrorHit(vehicle: Model, hitPos: Vector3, hitNormal: Vector3)
	local body = vehicle.PrimaryPart
	if not body then
		return nil
	end
	local cf = body.CFrame
	local localPos = cf:PointToObjectSpace(hitPos)
	if math.abs(localPos.X) < 0.75 then
		return nil
	end
	local localNormal = cf:VectorToObjectSpace(hitNormal)
	local mirroredPos = cf:PointToWorldSpace(Vector3.new(-localPos.X, localPos.Y, localPos.Z))
	local mirroredNormal = cf:VectorToWorldSpace(Vector3.new(-localNormal.X, localNormal.Y, localNormal.Z))

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { vehicle }
	local result = workspace:Raycast(mirroredPos + mirroredNormal * 2, -mirroredNormal * 4, params)
	if not result then
		return nil
	end
	return result.Instance, result.Position, result.Normal
end

-- Cheap sanity check used by the server: is the claimed hit point actually on the part?
function Placement.hitIsPlausible(part: BasePart, position: Vector3): boolean
	local localPos = part.CFrame:PointToObjectSpace(position)
	local half = part.Size / 2 + Vector3.new(0.75, 0.75, 0.75)
	return math.abs(localPos.X) <= half.X and math.abs(localPos.Y) <= half.Y and math.abs(localPos.Z) <= half.Z
end

return Placement
