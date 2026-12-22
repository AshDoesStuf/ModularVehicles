--[[
	Zones
	Build zones. In Studio, make a Part covering the space a player may build in and give it the tag
	Config.Tags.Zone ("BuildZone"). The part's box IS the zone, height included; the game hides it and
	turns its collision off, so use a separate part for the floor. The server gives each player one
	zone and writes their UserId on it (see server/ZoneService).

	With no tagged parts in the place at all, building is allowed everywhere (handy for testing).

	Shared, so the ghost preview and the server agree on what is allowed.
]]

local CollectionService = game:GetService("CollectionService")

local Config = require(script.Parent.Config)

local Zones = {}

local EDGE = 0.05 -- float slack on the sides and top

function Zones.list(): { BasePart }
	local list = {}
	for _, instance in CollectionService:GetTagged(Config.Tags.Zone) do
		if instance:IsA("BasePart") and instance:IsDescendantOf(workspace) then
			table.insert(list, instance)
		end
	end
	return list
end

-- The zone this player was given, if any
function Zones.owned(userId: number): BasePart?
	for _, zone in Zones.list() do
		if zone:GetAttribute("OwnerId") == userId then
			return zone
		end
	end
	return nil
end

-- The corners of a box in the zone's own space, as their lowest and highest coordinates
local function extents(zone: BasePart, cframe: CFrame, size: Vector3): (Vector3, Vector3)
	local relative = zone.CFrame:ToObjectSpace(cframe)
	local half = size / 2
	local reach = Vector3.new(
		math.abs(relative.RightVector.X) * half.X + math.abs(relative.UpVector.X) * half.Y + math.abs(relative.LookVector.X) * half.Z,
		math.abs(relative.RightVector.Y) * half.X + math.abs(relative.UpVector.Y) * half.Y + math.abs(relative.LookVector.Y) * half.Z,
		math.abs(relative.RightVector.Z) * half.X + math.abs(relative.UpVector.Z) * half.Y + math.abs(relative.LookVector.Z) * half.Z
	)
	return relative.Position - reach, relative.Position + reach
end

local function inside(zone: BasePart, low: Vector3, high: Vector3): boolean
	local half = zone.Size / 2
	return low.X >= -half.X - EDGE
		and high.X <= half.X + EDGE
		and low.Z >= -half.Z - EDGE
		and high.Z <= half.Z + EDGE
		and low.Y >= -half.Y - Config.Zones.FloorSlack
		and high.Y <= half.Y + EDGE
end

-- May this player have a part with this box here?
function Zones.fits(userId: number, cframe: CFrame, size: Vector3): boolean
	if #Zones.list() == 0 then
		return true
	end
	local zone = Zones.owned(userId)
	return zone ~= nil and inside(zone, extents(zone, cframe, size))
end

-- The whole vehicle's lowest and highest coordinates in the zone's space
local function vehicleExtents(zone: BasePart, vehicle: Model): (Vector3, Vector3)
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, child in vehicle:GetChildren() do
		-- a free build's origin is only a frame, not a part of it
		if child:IsA("BasePart") and not (vehicle:GetAttribute("Virtual") and child == vehicle.PrimaryPart) then
			local a, b = extents(zone, child.CFrame, child.Size)
			low, high = low:Min(a), high:Max(b)
		end
	end
	return low, high
end

-- Is every part of the vehicle inside its owner's zone?
function Zones.holds(vehicle: Model): boolean
	if #Zones.list() == 0 then
		return true
	end
	local zone = Zones.owned(vehicle:GetAttribute("OwnerId") or 0)
	return zone ~= nil and inside(zone, vehicleExtents(zone, vehicle))
end

-- Slides the vehicle sideways into its owner's zone. False when it can't fit (too big, too high or
-- low, or the owner has no zone).
function Zones.nudgeInside(vehicle: Model): boolean
	if Zones.holds(vehicle) then
		return true
	end
	local zone = Zones.owned(vehicle:GetAttribute("OwnerId") or 0)
	if not zone then
		return false
	end
	local low, high = vehicleExtents(zone, vehicle)
	local half = zone.Size / 2
	local function push(a: number, b: number, limit: number): number
		if a < -limit then
			return -limit - a
		elseif b > limit then
			return limit - b
		end
		return 0
	end
	local offset = Vector3.new(push(low.X, high.X, half.X), 0, push(low.Z, high.Z, half.Z))
	vehicle:PivotTo(vehicle:GetPivot() + zone.CFrame:VectorToWorldSpace(offset))
	return Zones.holds(vehicle)
end

-- The point on the floor in the middle of a zone
function Zones.floorCentre(zone: BasePart, ignore: { Instance }?): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore or {}
	params.RespectCanCollide = true
	-- cast from just inside the top, so a roof above the zone doesn't count as the floor
	local top = zone.CFrame:PointToWorldSpace(Vector3.new(0, zone.Size.Y / 2 - 0.1, 0))
	local hit = workspace:Raycast(top, Vector3.new(0, -(zone.Size.Y + 10), 0), params)
	return if hit then hit.Position else zone.CFrame:PointToWorldSpace(Vector3.new(0, -zone.Size.Y / 2, 0))
end

return Zones
