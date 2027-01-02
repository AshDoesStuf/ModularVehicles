--[[
	Loader
	The server side of the Loader module: bring one of the player's saved blueprints out onto a vehicle,
	hold it there, and let it go. Press Config.Keys.Loader while driving: the first press loads the
	blueprint picked in the Loader's Properties, the next one releases it. With a Control Hitch coupled and
	the controls switched to the trailer (Config.Keys.SwitchControl), the key works the trailer's Loader.

	The rules:
	  - Which blueprint is picked can only be changed in build mode, and what gets loaded is the copy
	    read when the carrier LEFT build mode: saving over it while out changes nothing.
	  - Only blueprints with a Load Point can be picked (see Docking.measure).
	  - One Loader per vehicle, and one loaded vehicle per player at a time, held or released. The next
	    one can be loaded once that one is gone (deleted in the Garage, or otherwise destroyed).
	  - Going into build mode with a vehicle still held stows it (it is removed; load it again later).

	Holding is one WeldConstraint from the Loader to the Load Point, so the two move as one assembly and
	the carrier feels the weight. The carrier also gets an ObjectValue "HeldCargo", so the driver's client
	can keep its ground raycasts off what it is carrying. Bookkeeping attributes:
	  LoadedCargo   on a vehicle that came out of a Loader (this is what "one at a time" counts)
	  Held          on that vehicle while it is still on the Loader
	  Holding       on the carrier meanwhile (the client's hint reads it)
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Docking = require(Shared.Docking)
local Remotes = require(Shared.Remotes)
local Towline = require(Shared.Towline)

local BlueprintStore = require(script.Parent.BlueprintStore)
local Damage = require(script.Parent.Damage)
local VehicleService = require(script.Parent.VehicleService)

local Loader = {}

type Held = { cargo: Model, loader: BasePart, point: BasePart, weld: WeldConstraint }

local held: { [Model]: Held } = {} -- by carrier
local carrierOf: { [Model]: Model } = {} -- by held cargo
local payloads: { [Model]: { name: string, data: any } } = {} -- by carrier, read when it left build mode
local lastPress: { [Player]: number } = {}

local function notify(player: Player, text: string)
	Remotes.Notify:FireClient(player, text)
end

local function ownerOf(vehicle: Model): Player?
	return Players:GetPlayerByUserId(vehicle:GetAttribute("OwnerId") or 0)
end

local function partOfKind(vehicle: Model, kind: string): BasePart?
	for _, child in vehicle:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("Kind") == kind then
			return child
		end
	end
	return nil
end

local function setSeats(vehicle: Model, usable: boolean)
	for _, child in vehicle:GetChildren() do
		if child:IsA("Seat") or child:IsA("VehicleSeat") then
			child.Disabled = not usable
		end
	end
end

-- May this player put `name` into a Loader's Properties? Returns false and the reason if not.
function Loader.check(player: Player, name: any): (boolean, string?)
	if name == "" then
		return true -- clearing it
	end
	if typeof(name) ~= "string" then
		return false, "That isn't a blueprint"
	end
	local data = BlueprintStore.get(player, name)
	if not data then
		return false, "That blueprint can't be found"
	end
	if not Docking.measure(data) then
		return false, "That blueprint needs a Load Point (and no Loader) to be loaded"
	end
	return true
end

-- Arm parts pass through anything in the Body group, which would let a released vehicle fall through
-- the carrier's truck bed or crane. So a released vehicle gets its own group, which arms do hit.
-- Its own arms still have to pass through it, hence the NoCollisionConstraints.
local NO_COLLIDE = "CargoNoCollide"

local function setCargoCollision(cargo: Model, on: boolean)
	local groups = Config.Collision
	local bodies, arms = {}, {}
	for _, part in cargo:GetDescendants() do
		if part:IsA("NoCollisionConstraint") and part.Name == NO_COLLIDE then
			part:Destroy()
		elseif part:IsA("BasePart") then
			if part.CollisionGroup == groups.Body or part.CollisionGroup == groups.Cargo then
				part.CollisionGroup = if on then groups.Cargo else groups.Body
				if part.CanCollide then
					table.insert(bodies, part)
				end
			elseif part.CollisionGroup == groups.Arm and part.CanCollide then
				table.insert(arms, part)
			end
		end
	end
	if not on then
		return
	end
	for _, arm in arms do
		for _, body in bodies do
			local constraint = Instance.new("NoCollisionConstraint")
			constraint.Name = NO_COLLIDE
			constraint.Part0 = arm
			constraint.Part1 = body
			constraint.Parent = arm
		end
	end
end

-- Lets go of whatever `carrier` is holding. Returns the vehicle that was let go, if any.
function Loader.release(carrier: Model): Model?
	local entry = held[carrier]
	if not entry then
		return nil
	end
	held[carrier] = nil
	carrierOf[entry.cargo] = nil
	entry.weld:Destroy()
	carrier:SetAttribute("Holding", nil)
	local marker = carrier:FindFirstChild("HeldCargo")
	if marker then
		marker:Destroy()
	end
	Damage.mute(carrier, 1)

	local cargo = entry.cargo
	if cargo.Parent then
		cargo:SetAttribute("Held", nil)
		setCargoCollision(cargo, true)
		Damage.mute(cargo, 1)
		if not cargo:GetAttribute("Building") then
			setSeats(cargo, true)
		end
		local body = cargo.PrimaryPart
		local owner = ownerOf(cargo)
		if body and owner and not body.Anchored then
			pcall(function()
				body:SetNetworkOwner(owner)
			end)
		end
	end
	return cargo
end

-- The player's vehicle that came out of a Loader and still exists, if any
local function loadedVehicle(player: Player): Model?
	for _, vehicle in VehicleService.list(player) do
		if vehicle:GetAttribute("LoadedCargo") then
			return vehicle
		end
	end
	return nil
end

-- Is there room for the box? The ground and other builds count; the carrier and its owner don't.
local function roomFor(player: Player, carrier: Model, cframe: CFrame, size: Vector3): boolean
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { carrier, player.Character :: Instance }
	params.RespectCanCollide = true
	local shrunk = (size - Vector3.one * 0.4):Max(Vector3.one * 0.1)
	return #workspace:GetPartBoundsInBox(cframe, shrunk, params) == 0
end

-- Nothing in here may yield: the vehicle is built, moved and welded before physics takes a step
local function load(player: Player, carrier: Model, loader: BasePart)
	local payload = payloads[carrier]
	local name = loader:GetAttribute("Payload")
	if not payload or payload.name ~= name then
		notify(player, "Pick a vehicle for the Loader in build mode (Properties tab)")
		return
	end
	if loadedVehicle(player) then
		notify(player, "You already have a loaded vehicle out: delete it in the Garage first")
		return
	end
	local dock = Docking.measure(payload.data)
	local body = carrier.PrimaryPart
	if not dock or not body then
		notify(player, "That blueprint can't be loaded")
		return
	end
	local pose = Docking.pose(loader.CFrame, loader.Size, body.CFrame, dock, loader:GetAttribute("Turn") or 0)
	if not roomFor(player, carrier, Docking.box(pose, dock)) then
		notify(player, `Not enough room to load "{name}" here`)
		return
	end

	local cargo, reason = VehicleService.spawnCargo(player, payload.data, pose)
	if not cargo then
		notify(player, reason or "Couldn't load that")
		return
	end
	local point = partOfKind(cargo, "loadpoint")
	if not point then
		VehicleService.remove(cargo)
		notify(player, "The Load Point of that blueprint couldn't be rebuilt")
		return
	end
	cargo:SetAttribute("LoadedCargo", true)
	cargo:SetAttribute("Held", true)
	VehicleService.setBuilding(cargo, false, true) -- unanchored, joints let go
	setSeats(cargo, false) -- nobody boards it while it is held

	Damage.mute(carrier, 1)
	Damage.mute(cargo, 1)
	local weld = Instance.new("WeldConstraint")
	weld.Name = "LoadWeld"
	weld.Part0 = loader
	weld.Part1 = point
	weld.Parent = loader

	held[carrier] = { cargo = cargo, loader = loader, point = point, weld = weld }
	carrierOf[cargo] = carrier
	carrier:SetAttribute("Holding", true)
	local marker = Instance.new("ObjectValue")
	marker.Name = "HeldCargo"
	marker.Value = cargo
	marker.Parent = carrier
	if not body.Anchored then
		pcall(function()
			body:SetNetworkOwner(player)
		end)
	end

	cargo.Destroying:Connect(function()
		if carrierOf[cargo] == carrier then
			Loader.release(carrier)
		end
	end)
	notify(player, `Loaded "{name}"`)
end

-- `towed`: the key is meant for what the vehicle controls through Control Hitches, not the vehicle itself
local function onToggle(player: Player, vehicle: any, towed: any)
	if typeof(vehicle) ~= "Instance" or not vehicle:IsA("Model") then
		return
	end
	local now = os.clock()
	if now - (lastPress[player] or 0) < Config.Loader.Cooldown then
		return
	end
	lastPress[player] = now

	if not table.find(VehicleService.list(player), vehicle) or vehicle:GetAttribute("Building") then
		return
	end
	-- only the vehicle they are driving, from its seat or by remote
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local seat = vehicle:FindFirstChild("DriverSeat")
	local seated = seat ~= nil and humanoid ~= nil and humanoid.SeatPart == seat
	if not seated and vehicle:GetAttribute("RemoteBy") ~= player.UserId then
		return
	end
	local targets = { vehicle }
	if towed == true then
		local owned = VehicleService.list(player)
		targets = {}
		for _, other in Towline.controlled(vehicle) do
			if table.find(owned, other) and not other:GetAttribute("Building") then
				table.insert(targets, other)
			end
		end
	end

	-- something held anywhere in reach is let go first; otherwise the first Loader found loads
	for _, carrier in targets do
		if held[carrier] then
			Loader.release(carrier)
			notify(player, "Released")
			return
		end
	end
	for _, carrier in targets do
		local loader = partOfKind(carrier, "loader")
		if loader then
			load(player, carrier, loader)
			return
		end
	end
end

-- Called by VehicleService just before a vehicle's build mode changes
local function onBuilding(vehicle: Model, building: boolean)
	if building then
		local carrier = carrierOf[vehicle]
		if carrier then
			Loader.release(carrier) -- it is about to be anchored and moved on its own
		end
		if vehicle:GetAttribute("LoadedCargo") then
			setCargoCollision(vehicle, false) -- build mode sorts its parts into groups as usual
		end
		local cargo = Loader.release(vehicle)
		if cargo then
			local owner = ownerOf(vehicle)
			VehicleService.remove(cargo)
			if owner then
				notify(owner, "The held vehicle was stowed")
			end
		end
		payloads[vehicle] = nil
	elseif vehicle:GetAttribute("Building") then
		-- leaving build mode (not just getting back in): read the picked blueprint now
		payloads[vehicle] = nil
		if vehicle:GetAttribute("LoadedCargo") then
			-- after build mode has finished changing, when any new joint heads exist
			task.defer(function()
				if vehicle.Parent and not vehicle:GetAttribute("Held") and not vehicle:GetAttribute("Building") then
					setCargoCollision(vehicle, true)
				end
			end)
		end
		local loader = partOfKind(vehicle, "loader")
		local owner = ownerOf(vehicle)
		local name = loader and loader:GetAttribute("Payload")
		if owner and type(name) == "string" and name ~= "" then
			local data = BlueprintStore.get(owner, name)
			if data then
				payloads[vehicle] = { name = name, data = data }
			end
		end
	end
end

local function watch(vehicle: Instance)
	if not vehicle:IsA("Model") then
		return
	end
	-- a carrier that is deleted takes what it was still holding with it
	vehicle.Destroying:Connect(function()
		payloads[vehicle] = nil
		local cargo = Loader.release(vehicle)
		if cargo then
			task.defer(function()
				local owner = ownerOf(cargo)
				cargo:Destroy()
				if owner then
					VehicleService.refresh(owner)
				end
			end)
		end
	end)
end

-- A hold ends by itself when the Loader or the Load Point is shot or knocked off
local function check()
	for carrier, entry in held do
		if carrier.Parent == nil then
			continue -- deleted: its Destroying handler deals with what it was holding
		end
		if entry.loader.Parent ~= carrier or entry.point.Parent ~= entry.cargo or entry.weld.Parent == nil then
			Loader.release(carrier)
		end
	end
end

function Loader.init()
	Remotes.ToggleLoader.OnServerEvent:Connect(onToggle)
	VehicleService.onBuilding(onBuilding)
	for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
		watch(vehicle)
	end
	CollectionService:GetInstanceAddedSignal(Config.Tags.Vehicle):Connect(watch)
	RunService.Heartbeat:Connect(check)
	Players.PlayerRemoving:Connect(function(player)
		lastPress[player] = nil
	end)
end

return Loader
