--[[
	DroneLink
	The link between a launched vehicle and the one that launched it. Both are simulated on the owner's
	client, so nothing goes through the server: the carrier's program sets `command`, and its drones'
	programs read it as `orders`, along with where the carrier is (home_*).
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)

local DroneLink = {}

local commands = setmetatable({}, { __mode = "k" }) -- per carrier: the last `command` it sent

function DroneLink.send(vehicle: Model, command: number)
	commands[vehicle] = command
end

local function home(drone: Model): Model?
	local id = drone:GetAttribute("HomeId")
	if id == nil then
		return nil
	end
	for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
		if vehicle:GetAttribute("OwnerId") == drone:GetAttribute("OwnerId") and vehicle:GetAttribute("VehicleId") == id then
			return vehicle
		end
	end
	return nil
end

-- cf is the drone's own frame. With no carrier (never launched, or it is gone): distance -1, the rest 0
function DroneLink.read(drone: Model, cf: CFrame, name: string): number
	local carrier = home(drone)
	local body = carrier and carrier.PrimaryPart
	if name == "orders" then
		return if carrier then commands[carrier] or 0 else 0
	elseif not body then
		return if name == "home_distance" then -1 else 0
	end
	local offset = body.Position - cf.Position
	if name == "home_distance" then
		return offset.Magnitude
	elseif name == "home_rise" then
		return offset.Y
	elseif name == "home_speed" then
		return body.AssemblyLinearVelocity.Magnitude
	end
	local to = cf:VectorToObjectSpace(offset)
	return math.deg(math.atan2(to.X, -to.Z)) -- home_bearing: 0 ahead, positive right
end

return DroneLink
