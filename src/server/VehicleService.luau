--[[
	VehicleService
	Owns the lifecycle of each player's vehicle: spawn, destroy, build mode, entering, resetting.
	One vehicle per player. While in build mode the body is anchored so nothing drifts or falls.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Catalog = require(Shared.Catalog)

local BodyFactory = require(script.Parent.BodyFactory)
local Hinges = require(script.Parent.Hinges)

local VehicleService = {}

local vehicles: { [Player]: Model } = {}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function flatten(vector: Vector3): Vector3?
	local flat = Vector3.new(vector.X, 0, vector.Z)
	if flat.Magnitude < 0.05 then
		return nil
	end
	return flat.Unit
end

function VehicleService.get(player: Player): Model?
	local vehicle = vehicles[player]
	if vehicle and vehicle.Parent and vehicle.PrimaryPart then
		return vehicle
	end
	vehicles[player] = nil
	return nil
end

function VehicleService.destroy(player: Player)
	local vehicle = vehicles[player]
	vehicles[player] = nil
	if vehicle then
		vehicle:Destroy()
	end
end

function VehicleService.spawn(player: Player, bodyId: string): Model?
	local root = rootOf(player)
	if not root then
		return nil
	end
	VehicleService.destroy(player)

	local def = Catalog.Bodies[bodyId]
	local forward = flatten(root.CFrame.LookVector) or Vector3.new(0, 0, -1)
	local origin = root.Position + forward * (def.Size.Z / 2 + 10)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character }
	local ground = workspace:Raycast(origin + Vector3.new(0, 50, 0), Vector3.new(0, -200, 0), params)
	local groundY = ground and ground.Position.Y or (root.Position.Y - 3)

	local position = Vector3.new(origin.X, groundY + 3, origin.Z)
	local vehicle = BodyFactory.create(player, bodyId, CFrame.lookAt(position, position + forward))
	vehicle.Parent = workspace
	vehicles[player] = vehicle

	-- only the owner may drive their vehicle
	local seat = vehicle:FindFirstChild("DriverSeat") :: VehicleSeat
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local occupant = seat.Occupant
		if occupant and occupant.Parent ~= player.Character then
			occupant.Sit = false
		end
	end)

	-- anyone can sit on a passenger seat; they don't get to drive, and don't take the physics over
	vehicle.ChildAdded:Connect(function(child)
		if child:GetAttribute("Kind") == "passenger" and child:IsA("Seat") then
			child:GetPropertyChangedSignal("Occupant"):Connect(function()
				claimPhysics(vehicle, player)
			end)
		end
	end)
	return vehicle
end

-- Passenger seats only work while the vehicle is out of build mode; building puts everyone on them off
local function setPassengerSeats(vehicle: Model, building: boolean)
	for _, child in vehicle:GetChildren() do
		if child:GetAttribute("Kind") == "passenger" and child:IsA("Seat") then
			child.Disabled = building
			local occupant = child.Occupant
			if building and occupant then
				occupant.Sit = false
			end
		end
	end
end

-- The owner's client simulates the vehicle (see client/VehicleSession). A passenger sitting down or
-- getting up must not change that, so while the owner is in the driver's seat, hand the physics back.
local function claimPhysics(vehicle: Model, owner: Player)
	local body = vehicle.PrimaryPart
	local seat = vehicle:FindFirstChild("DriverSeat") :: VehicleSeat?
	local occupant = seat and seat.Occupant
	if not body or body.Anchored or not occupant or occupant.Parent ~= owner.Character then
		return
	end
	pcall(function()
		body:SetNetworkOwner(owner)
	end)
end

-- Stands the vehicle upright (keeps its heading), then lifts it if any part is below the ground.
local function alignForBuilding(vehicle: Model)
	local body = vehicle.PrimaryPart :: BasePart
	local forward = flatten(body.CFrame.LookVector) or flatten(body.CFrame.UpVector) or Vector3.new(0, 0, -1)
	vehicle:PivotTo(CFrame.lookAt(body.Position, body.Position + forward))

	local boxCFrame, boxSize = vehicle:GetBoundingBox()
	local owner = Players:GetPlayerByUserId(vehicle:GetAttribute("OwnerId") or 0)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { vehicle, owner and owner.Character }

	local origin = boxCFrame.Position + Vector3.new(0, boxSize.Y + 10, 0)
	local ground = workspace:Raycast(origin, Vector3.new(0, -(boxSize.Y + 510), 0), params)
	if ground then
		local bottom = boxCFrame.Position.Y - boxSize.Y / 2
		local raise = ground.Position.Y + 0.05 - bottom
		if raise > 0 then -- only ever lift, never drop it out of the air
			vehicle:PivotTo(vehicle:GetPivot() + Vector3.new(0, raise, 0))
		end
	end
end

-- Zero the motion of every part (the assembly root alone isn't always enough)
local function stop(vehicle: Model)
	for _, part in vehicle:GetDescendants() do
		if part:IsA("BasePart") then
			part.AssemblyLinearVelocity = Vector3.zero
			part.AssemblyAngularVelocity = Vector3.zero
		end
	end
end

function VehicleService.setBuilding(vehicle: Model, building: boolean)
	local body = vehicle.PrimaryPart :: BasePart
	vehicle:SetAttribute("Building", building)
	if building then
		local seat = vehicle:FindFirstChild("DriverSeat") :: VehicleSeat?
		local occupant = seat and seat.Occupant
		if occupant then
			occupant.Sit = false
		end
		setPassengerSeats(vehicle, true)
		stop(vehicle)
		alignForBuilding(vehicle)
		body.Anchored = true
		Hinges.freeze(vehicle) -- arms back to angle 0, anchored
		stop(vehicle) -- after anchoring: the server owns it now, so the driver's client can't put the speed back
	else
		setPassengerSeats(vehicle, false)
		body.Anchored = false
		Hinges.release(vehicle)
		stop(vehicle) -- after unanchoring, so it starts from rest
	end
end

function VehicleService.enter(player: Player): (boolean, string?)
	local vehicle = VehicleService.get(player)
	local root = rootOf(player)
	if not vehicle or not root then
		return false, "Spawn a vehicle first"
	end
	local body = vehicle.PrimaryPart :: BasePart
	if (root.Position - body.Position).Magnitude > Config.Build.ReachDistance then
		return false, "Too far from your vehicle"
	end
	VehicleService.setBuilding(vehicle, false)
	local seat = vehicle:FindFirstChild("DriverSeat") :: BasePart
	-- drop the character just above the seat; the seat catches and seats them
	player.Character:PivotTo(seat.CFrame * CFrame.new(0, 3, 0))
	return true
end

-- Puts the vehicle upright where it is (for when it flips or gets stuck).
function VehicleService.reset(player: Player)
	local vehicle = VehicleService.get(player)
	if not vehicle then
		return
	end
	local body = vehicle.PrimaryPart :: BasePart
	local forward = flatten(body.CFrame.LookVector) or flatten(body.CFrame.UpVector) or Vector3.new(0, 0, -1)
	local position = body.Position + Vector3.new(0, 5, 0)
	vehicle:PivotTo(CFrame.lookAt(position, position + forward))
	body.AssemblyLinearVelocity = Vector3.zero
	body.AssemblyAngularVelocity = Vector3.zero
end

-- Moves the anchored vehicle around while building.
--   "to"     value = ground point; sets the vehicle down there, upright, keeping its heading
--   "rotate" value = degrees to turn left (negative = right)
--   "lift"   value = studs to raise (negative = lower), 0..Config.Move.MaxLift above the ground
function VehicleService.transform(player: Player, kind: string, value: any)
	local vehicle = VehicleService.get(player)
	if not vehicle or not vehicle:GetAttribute("Building") then
		return
	end
	local move = Config.Move
	local lift = vehicle:GetAttribute("Lift") or 0

	if kind == "rotate" then
		local degrees = math.clamp(value, -180, 180)
		vehicle:PivotTo(vehicle:GetPivot() * CFrame.Angles(0, math.rad(degrees), 0))
	elseif kind == "lift" then
		local newLift = math.clamp(lift + value, 0, move.MaxLift)
		vehicle:PivotTo(vehicle:GetPivot() + Vector3.new(0, newLift - lift, 0))
		vehicle:SetAttribute("Lift", newLift)
	elseif kind == "to" then
		local root = rootOf(player)
		if not root or (root.Position - value).Magnitude > move.MaxDistance then
			return
		end
		local body = vehicle.PrimaryPart :: BasePart
		local forward = flatten(body.CFrame.LookVector) or Vector3.new(0, 0, -1)
		-- stand it upright first, so the bounding box's height is the real height
		vehicle:PivotTo(CFrame.lookAt(body.Position, body.Position + forward))
		local boxCFrame, boxSize = vehicle:GetBoundingBox()
		local bottomOffset = body.Position.Y - (boxCFrame.Position.Y - boxSize.Y / 2)
		local position = Vector3.new(value.X, value.Y + bottomOffset + lift + 0.05, value.Z)
		vehicle:PivotTo(CFrame.lookAt(position, position + forward))
	end
end

function VehicleService.init()
	Players.PlayerRemoving:Connect(VehicleService.destroy)
end

return VehicleService
