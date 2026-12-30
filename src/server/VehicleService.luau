--[[
	VehicleService
	Owns the lifecycle of each player's vehicles: spawn, select, destroy, build mode, entering,
	remote control and resetting.

	A player can have several vehicles (Config.Vehicles.MaxPerPlayer), but exactly one of them is the
	ACTIVE one: the one the build tools, the Drive key and the Destroy button talk to. `get(player)`
	returns it, so the rest of the server keeps working with "the player's vehicle" and never has to
	know there can be more. Each vehicle carries:
	  OwnerId     the owner's UserId
	  VehicleId   a number, unique among that player's vehicles
	  Active      true on the active one
	  RemoteBy    the UserId of the player driving it by remote control (nil when nobody is)
	  BodyId, HasSeat   what it was made from

	While in build mode the body is anchored so nothing drifts or falls.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Crew = require(Shared.Crew)
local Catalog = require(Shared.Catalog)
local Zones = require(Shared.Zones)
local MovePose = require(Shared.MovePose)

local Blueprint = require(script.Parent.Blueprint)
local BodyFactory = require(script.Parent.BodyFactory)
local Hinges = require(script.Parent.Hinges)
local RemoteLink = require(Shared.RemoteLink)
local Remotes = require(Shared.Remotes)
local Damage = require(script.Parent.Damage)
local Structure = require(script.Parent.Structure)

local VehicleService = {}

type Garage = { list: { Model }, active: Model?, nextId: number }

local garages: { [Player]: Garage } = {}
local changedCallbacks: { (Player) -> () } = {}
local buildingCallbacks: { (Model, boolean) -> () } = {}
local lastReset: { [Player]: number } = {}
local RESET_COOLDOWN = 3 -- seconds; must stay longer than the damage mute in reset

-- GarageService listens here, to tell the player's Garage panel about every change
function VehicleService.onChanged(callback: (Player) -> ())
	table.insert(changedCallbacks, callback)
end

local function notifyChanged(player: Player)
	for _, callback in changedCallbacks do
		task.spawn(callback, player)
	end
end

VehicleService.refresh = notifyChanged

-- Called just before a vehicle's build mode is set (the Building attribute still has the old value).
-- Callbacks must not yield.
function VehicleService.onBuilding(callback: (Model, boolean) -> ())
	table.insert(buildingCallbacks, callback)
end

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

local function garageOf(player: Player): Garage
	local garage = garages[player]
	if not garage then
		garage = { list = {}, active = nil, nextId = 1 }
		garages[player] = garage
	end
	return garage
end

local function setActive(garage: Garage, vehicle: Model?)
	garage.active = vehicle
	for _, other in garage.list do
		other:SetAttribute("Active", other == vehicle)
	end
end

-- Forgets vehicles that no longer exist, and makes sure the active one is still one of them
local function tidy(garage: Garage)
	local alive = {}
	for _, vehicle in garage.list do
		if vehicle.Parent and vehicle.PrimaryPart then
			table.insert(alive, vehicle)
		end
	end
	garage.list = alive
	if not garage.active or not table.find(alive, garage.active) then
		setActive(garage, alive[#alive])
	end
end

-- The player's active vehicle
function VehicleService.get(player: Player): Model?
	local garage = garages[player]
	if not garage then
		return nil
	end
	tidy(garage)
	return garage.active
end

-- All of the player's vehicles, oldest first
function VehicleService.list(player: Player): { Model }
	local garage = garages[player]
	if not garage then
		return {}
	end
	tidy(garage)
	return table.clone(garage.list)
end

-- One of the player's vehicles by its VehicleId (nil if they have no such vehicle)
function VehicleService.find(player: Player, id: any): Model?
	for _, vehicle in VehicleService.list(player) do
		if vehicle:GetAttribute("VehicleId") == id then
			return vehicle
		end
	end
	return nil
end

-- Ends remote control of a vehicle and hands its physics back to Roblox
local function endRemote(vehicle: Model)
	if vehicle:GetAttribute("RemoteBy") == nil then
		return
	end
	vehicle:SetAttribute("RemoteBy", nil)
	local body = vehicle.PrimaryPart
	if body and not body.Anchored then
		pcall(function()
			body:SetNetworkOwnershipAuto()
		end)
	end
end

local function remove(garage: Garage, vehicle: Model)
	local index = table.find(garage.list, vehicle)
	if index then
		table.remove(garage.list, index)
	end
	vehicle:Destroy()
	tidy(garage)
end

-- Destroys one of the player's vehicles: the one with that id, or the active one when no id is given
function VehicleService.destroy(player: Player, id: any?)
	local garage = garages[player]
	if not garage then
		return
	end
	tidy(garage)
	local target = if id ~= nil then VehicleService.find(player, id) else garage.active
	if target then
		remove(garage, target)
		notifyChanged(player)
	end
end

-- Destroys everything a player has (they left)
function VehicleService.destroyAll(player: Player)
	local garage = garages[player]
	garages[player] = nil
	if garage then
		for _, vehicle in garage.list do
			vehicle:Destroy()
		end
	end
end

-- Makes one of the player's vehicles the active one
function VehicleService.select(player: Player, id: any): boolean
	local vehicle = VehicleService.find(player, id)
	if not vehicle then
		return false
	end
	setActive(garageOf(player), vehicle)
	notifyChanged(player)
	return true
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
-- getting up must not change that, so while the owner is in the driver's seat (or in one of the
-- vehicle's co-op seats), hand the physics back.
local function claimPhysics(vehicle: Model, owner: Player)
	local body = vehicle.PrimaryPart
	local seat = vehicle:FindFirstChild("DriverSeat") :: VehicleSeat?
	local occupant = seat and seat.Occupant
	local driving = occupant ~= nil and occupant.Parent == owner.Character
	local humanoid = owner.Character and owner.Character:FindFirstChildOfClass("Humanoid")
	local sitting = humanoid and humanoid.SeatPart
	local crewing = sitting ~= nil and sitting.Parent == vehicle and Crew.any(Crew.systemsOf(sitting))
	if not body or body.Anchored or not (driving or crewing) then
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

	local origin = boxCFrame.Position + Vector3.new(0, boxSize.Y / 2 + 1, 0)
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

-- Puts a new model in the world as one of the player's, and keeps an eye on its seats
local function register(player: Player, vehicle: Model, id: number)
	local garage = garageOf(player)
	vehicle:SetAttribute("VehicleId", id)

	-- Seats come and go as the player builds. Only the owner may drive; anyone can sit on a passenger
	-- seat, but they don't get to drive and don't take the physics over.
	local watching: { [Instance]: RBXScriptConnection } = {} -- per seat, dropped when it leaves
	local function watchSeat(child: Instance)
		if child:IsA("VehicleSeat") then
			vehicle:SetAttribute("HasSeat", true)
			watching[child] = child:GetPropertyChangedSignal("Occupant"):Connect(function()
				local occupant = child.Occupant
				if occupant and occupant.Parent ~= player.Character then
					occupant.Sit = false
				end
			end)
		elseif child:GetAttribute("Kind") == "passenger" and child:IsA("Seat") then
			watching[child] = child:GetPropertyChangedSignal("Occupant"):Connect(function()
				claimPhysics(vehicle, player)
			end)
		end
	end
	for _, child in vehicle:GetChildren() do
		watchSeat(child)
	end
	vehicle.ChildAdded:Connect(watchSeat)
	vehicle.ChildRemoved:Connect(function(child)
		if watching[child] then
			watching[child]:Disconnect()
			watching[child] = nil
		end
		if child:IsA("VehicleSeat") then
			vehicle:SetAttribute("HasSeat", false)
		end
	end)

	vehicle.Parent = workspace
	table.insert(garage.list, vehicle)
end

-- An empty free build sharing `source`'s frame, for a piece that has come off it (see Builds.split)
function VehicleService.addBuild(player: Player, source: Model): Model
	local garage = garageOf(player)
	local id = garage.nextId
	garage.nextId += 1
	local origin = source.PrimaryPart :: BasePart
	local box = origin:GetAttribute("GridBox") or origin.Size
	local vehicle = BodyFactory.createVirtual(player, origin.CFrame, box, `{player.Name} Build {id}`)
	vehicle:SetAttribute("NextUid", source:GetAttribute("NextUid"))
	vehicle:SetAttribute("Drivetrain", source:GetAttribute("Drivetrain"))
	register(player, vehicle, id)
	notifyChanged(player)
	return vehicle
end

-- Takes a model off its owner's list and destroys it
function VehicleService.remove(vehicle: Model)
	local player = Players:GetPlayerByUserId(vehicle:GetAttribute("OwnerId") or 0)
	if player then
		remove(garageOf(player), vehicle)
		notifyChanged(player)
	end
end

-- Creates a vehicle for the player and makes it their active one.
--   options.seat       false: no driver seat (default true)
--   options.replace    true: the active vehicle is destroyed first, so the new one takes its place
--   options.blueprint  a saved blueprint (see Blueprint) to build the vehicle from
--   options.at         free building: { cframe, size } of the first block (see Placement.resolveStart)
--   options.material   free building: what that block is made of
-- Returns the vehicle, or nil and the reason. The third result is how many parts of a blueprint
-- could not be rebuilt.
function VehicleService.spawn(
	player: Player,
	bodyId: string,
	options: { seat: boolean?, replace: boolean?, blueprint: any?, at: any?, material: string? }?
): (Model?, string?, number?)
	options = options or {}
	local root = rootOf(player)
	if not root then
		return nil, "You have no character"
	end
	local garage = garageOf(player)
	tidy(garage)

	local zone = Zones.owned(player.UserId)
	if not zone and #Zones.list() > 0 then
		return nil, "You don't have a build zone"
	end
	local replaced = if options.replace then garage.active else nil
	if #garage.list - (if replaced then 1 else 0) >= Config.Vehicles.MaxPerPlayer then
		return nil, `You can only have {Config.Vehicles.MaxPerPlayer} vehicles: delete one in the Garage`
	end

	local def = Catalog.bodyDef(bodyId)
	local blueprint = options.blueprint
	local size = def.Size
	local material = options.material
	local paint = nil
	if options.at then
		size = options.at.size
	elseif blueprint and type(blueprint.bodySize) == "table" then
		local x, y, z = table.unpack(blueprint.bodySize)
		if type(x) == "number" and type(y) == "number" and type(z) == "number" then
			local low, high = Config.Build.MinBlockSize, Config.Build.MaxBlockSize
			size = Vector3.new(math.clamp(x, low, high), math.clamp(y, low, high), math.clamp(z, low, high))
		end
		material = blueprint.material
		paint = blueprint.paint
	end
	local forward = flatten(root.CFrame.LookVector) or Vector3.new(0, 0, -1)
	local right = forward:Cross(Vector3.yAxis)
	-- every vehicle the player already has pushes the next one a bit further to the side
	local sideways = math.min(#garage.list, 4) * 12
	local origin = root.Position + forward * (size.Z / 2 + 10) + right * sideways

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character }
	local groundY
	if zone then
		-- start inside the zone; nudgeInside below deals with anything hanging over an edge
		local centre = Zones.floorCentre(zone, { player.Character })
		if not Zones.fits(player.UserId, CFrame.new(root.Position), Vector3.zero) then
			origin = centre
		end
		groundY = centre.Y
	else
		local ground = workspace:Raycast(origin + Vector3.new(0, 50, 0), Vector3.new(0, -200, 0), params)
		groundY = ground and ground.Position.Y or (root.Position.Y - 3)
	end

	local id = garage.nextId
	garage.nextId += 1

	local position = Vector3.new(origin.X, groundY + 3, origin.Z)
	local cframe = if options.at then options.at.cframe else CFrame.lookAt(position, position + forward)
	local name = `{player.Name} {def.Name} {id}`
	local vehicle = if def.Virtual then BodyFactory.createVirtual(player, cframe, size, name) else BodyFactory.create(player, bodyId, cframe, {
		seat = options.seat ~= false,
		name = name,
		size = size,
		material = material,
		paint = paint,
	})
	if blueprint and table.find(Catalog.DrivetrainModes, blueprint.drivetrain) then
		vehicle:SetAttribute("Drivetrain", blueprint.drivetrain)
	end
	register(player, vehicle, id)
	setActive(garage, vehicle)

	local skipped
	if blueprint then
		-- the vehicle has to be in the workspace for the welding checks, so this comes after the parenting
		local _, left = Blueprint.restore(vehicle, blueprint)
		skipped = left
		if def.Virtual then
			-- set it down: its origin can be anywhere inside it
			local box, extent = vehicle:GetBoundingBox()
			vehicle:PivotTo(vehicle:GetPivot() + Vector3.new(0, groundY + 0.05 - (box.Position.Y - extent.Y / 2), 0))
		else
			alignForBuilding(vehicle)
		end
	end

	if not Zones.nudgeInside(vehicle) then
		remove(garage, vehicle)
		if replaced and replaced.Parent then
			setActive(garage, replaced)
		end
		return nil, "That doesn't fit inside your build zone"
	end
	if replaced then
		remove(garage, replaced)
		setActive(garage, vehicle)
	end

	notifyChanged(player)
	return vehicle, nil, skipped
end

-- A vehicle for a Loader (see Loader): built from a blueprint with its core at `cframe`, without becoming
-- the active one and without the build zone rules. It is returned still in build mode. Doesn't yield.
function VehicleService.spawnCargo(player: Player, blueprint: any, cframe: CFrame): (Model?, string?)
	local garage = garageOf(player)
	tidy(garage)
	if #garage.list >= Config.Vehicles.MaxPerPlayer then
		return nil, `You can only have {Config.Vehicles.MaxPerPlayer} vehicles: delete one in the Garage`
	end
	local def = Catalog.bodyDef(blueprint.body)
	if not def then
		return nil, "That blueprint can't be rebuilt"
	end

	local size = def.Size
	if type(blueprint.bodySize) == "table" then
		local x, y, z = table.unpack(blueprint.bodySize)
		if type(x) == "number" and type(y) == "number" and type(z) == "number" then
			local low, high = Config.Build.MinBlockSize, Config.Build.MaxBlockSize
			size = Vector3.new(math.clamp(x, low, high), math.clamp(y, low, high), math.clamp(z, low, high))
		end
	end
	local id = garage.nextId
	garage.nextId += 1
	local name = `{player.Name} {def.Name} {id}`
	local vehicle = if def.Virtual then BodyFactory.createVirtual(player, cframe, size, name) else BodyFactory.create(player, blueprint.body, cframe, {
		seat = blueprint.seat ~= false,
		name = name,
		size = size,
		material = blueprint.material,
		paint = blueprint.paint,
	})
	if table.find(Catalog.DrivetrainModes, blueprint.drivetrain) then
		vehicle:SetAttribute("Drivetrain", blueprint.drivetrain)
	end
	register(player, vehicle, id)
	Blueprint.restore(vehicle, blueprint)
	notifyChanged(player)
	return vehicle
end

-- `loose` lets go of a build that isn't a vehicle too (a trailer being towed)
function VehicleService.setBuilding(vehicle: Model, building: boolean, loose: boolean?)
	for _, callback in buildingCallbacks do
		callback(vehicle, building)
	end
	local body = vehicle.PrimaryPart :: BasePart
	vehicle:SetAttribute("Building", building)
	if building then
		endRemote(vehicle)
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
		Structure.face(vehicle)
		-- without a driver seat or RC receiver it is just something you built: it stays where it is
		body.Anchored = not (loose or Structure.isVehicle(vehicle))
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
	if vehicle:GetAttribute("Held") then
		return false, "Release it from the Loader first"
	end
	local seat = vehicle:FindFirstChild("DriverSeat") :: BasePart?
	if not seat then
		return false, "Add a Driver Seat first (or an RC Receiver to drive it by remote control)"
	end
	local body = vehicle.PrimaryPart :: BasePart
	if (root.Position - body.Position).Magnitude > Config.Build.ReachDistance then
		return false, "Too far from your vehicle"
	end
	VehicleService.setBuilding(vehicle, false)
	endRemote(vehicle) -- sitting in it ends any remote control
	local humanoid = (player.Character :: Model):FindFirstChildOfClass("Humanoid")
	local sitting = humanoid and humanoid.SeatPart
	if sitting == seat then
		-- already in it (sat down during build mode): moving the character would drag the welded
		-- vehicle along, so only hand the physics over
		claimPhysics(vehicle, player)
		notifyChanged(player)
		return true
	elseif sitting then
		-- break the old seat's weld first, or the pivot below would take that vehicle with it
		local weld = sitting:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
		(humanoid :: Humanoid).Sit = false
	end
	-- drop the character just above the seat; the seat catches and seats them
	player.Character:PivotTo(seat.CFrame * CFrame.new(0, 3, 0))
	notifyChanged(player)
	return true
end

-- Starts driving a vehicle of the player's without sitting in it: the player keeps their character
-- (standing wherever they are) and their client simulates the vehicle's physics, fed by the keyboard.
function VehicleService.startRemote(player: Player, vehicle: Model): (boolean, string?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = rootOf(player)
	if not humanoid or humanoid.Health <= 0 or not root then
		return false, "You have no character"
	end
	if vehicle:GetAttribute("Held") then
		return false, "Release it from the Loader first"
	end
	if humanoid.SeatPart then
		return false, "Get out of your seat first"
	end
	local body = vehicle.PrimaryPart
	if not body then
		return false, "That vehicle is gone"
	end
	local seat = vehicle:FindFirstChild("DriverSeat") :: VehicleSeat?
	if seat and seat.Occupant then
		return false, "Somebody is sitting in that vehicle"
	end
	-- remote control is a module: the vehicle needs an RC Receiver, which also sets how far away you can be
	local range = RemoteLink.range(vehicle)
	if range == nil then
		return false, "That vehicle has no RC Receiver module"
	end
	if not RemoteLink.inRange(range, (root.Position - body.Position).Magnitude) then
		return false, "Too far from that vehicle"
	end

	-- one remote link at a time
	for _, other in VehicleService.list(player) do
		if other ~= vehicle then
			endRemote(other)
		end
	end

	-- it becomes the active vehicle, so the build / flip / destroy controls talk to what you are driving
	setActive(garageOf(player), vehicle)
	if vehicle:GetAttribute("Building") then
		VehicleService.setBuilding(vehicle, false)
	end
	pcall(function()
		body:SetNetworkOwner(player)
	end)
	vehicle:SetAttribute("RemoteBy", player.UserId)
	notifyChanged(player)
	return true
end

-- Ends the player's remote control (of whichever vehicle it is)
function VehicleService.stopRemote(player: Player)
	for _, vehicle in VehicleService.list(player) do
		endRemote(vehicle)
	end
	notifyChanged(player)
end

-- Puts the vehicle upright where it is (for when it flips or gets stuck).
function VehicleService.reset(player: Player)
	local vehicle = VehicleService.get(player)
	if not vehicle or vehicle:GetAttribute("Building") or vehicle:GetAttribute("Held") then
		return -- build mode has its own move tools, which respect the zone
	end
	local now = os.clock()
	if now - (lastReset[player] or -math.huge) < RESET_COOLDOWN then
		return
	end
	lastReset[player] = now
	local body = vehicle.PrimaryPart :: BasePart
	local forward = flatten(body.CFrame.LookVector) or flatten(body.CFrame.UpVector) or Vector3.new(0, 0, -1)
	local position = body.Position + Vector3.new(0, 5, 0)
	local target = CFrame.lookAt(position, position + forward)
	Damage.mute(vehicle, 1)
	-- moving a vehicle from the server while a client simulates it stalls its controls for a while,
	-- so the simulating client does the move itself
	if not body.Anchored and body:GetNetworkOwner() == player then
		Remotes.FlipVehicle:FireClient(player, vehicle, target)
		return
	end
	vehicle:PivotTo(target)
	body.AssemblyLinearVelocity = Vector3.zero
	body.AssemblyAngularVelocity = Vector3.zero
end

-- Moves the anchored vehicle around while building.
--   "place"  value = { ground, forward, lift }; where a mouse drag let go of it (see shared/MovePose)
--   "rotate" value = degrees to turn left (negative = right)
--   "lift"   value = studs to raise (negative = lower), 0..Config.Move.MaxLift above the ground
function VehicleService.transform(player: Player, kind: string, value: any)
	local vehicle = VehicleService.get(player)
	if not vehicle or not vehicle:GetAttribute("Building") then
		return
	end
	local move = Config.Move
	local lift = vehicle:GetAttribute("Lift") or 0

	-- anything that would leave the zone is slid back in, or undone if it can't be
	local before = vehicle:GetPivot()
	local function keepInside(): boolean
		if Zones.nudgeInside(vehicle) then
			return true
		end
		vehicle:PivotTo(before)
		Remotes.Notify:FireClient(player, "That would leave your build zone")
		return false
	end

	if kind == "rotate" then
		local degrees = math.clamp(value, -180, 180)
		vehicle:PivotTo(vehicle:GetPivot() * CFrame.Angles(0, math.rad(degrees), 0))
		keepInside()
	elseif kind == "lift" then
		local newLift = math.clamp(lift + value, 0, move.MaxLift)
		vehicle:PivotTo(vehicle:GetPivot() + Vector3.new(0, newLift - lift, 0))
		if keepInside() then
			vehicle:SetAttribute("Lift", newLift)
		end
	elseif kind == "place" then
		local root = rootOf(player)
		local forward = flatten(value.forward)
		if not root or not forward or (root.Position - value.ground).Magnitude > move.MaxDistance then
			return
		end
		local newLift = math.clamp(value.lift, 0, move.MaxLift)
		if MovePose.apply(vehicle, value.ground, forward, newLift) then
			vehicle:SetAttribute("Lift", newLift)
		else
			vehicle:PivotTo(before)
			Remotes.Notify:FireClient(player, "That would leave your build zone")
		end
	end
end

function VehicleService.init()
	Players.PlayerRemoving:Connect(function(player)
		lastReset[player] = nil
		VehicleService.destroyAll(player)
	end)
end

return VehicleService
