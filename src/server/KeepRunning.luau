--[[
	KeepRunning
	The per-vehicle "keep running when I get out" switch. Off (the default), a vehicle stops being driven the
	moment you leave its seat (or end remote control): rotors spin down, the stabilizer lets go, a locked
	throttle is released. On, the client that was driving it keeps simulating it with neutral controls, so a
	copter stays hovering, a stabilizer keeps levelling, and a locked throttle keeps pushing (see
	client/DriveController).

	The switch is the vehicle's `KeepRunning` attribute. The client asks to flip it (Remotes.SetKeepRunning)
	and only the owner of a vehicle can. The server's part is physics ownership: the owner's client does the
	simulating, so while the switch is on it stays the network owner even after Roblox would have handed an
	empty vehicle to whoever is nearest. Entering build mode (which anchors the vehicle) switches it off.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local VehicleService = require(script.Parent.VehicleService)

local KeepRunning = {}

local players = game:GetService("Players")

local function owner(vehicle: Model): Player?
	return players:GetPlayerByUserId(vehicle:GetAttribute("OwnerId") or 0)
end

-- The owner's client simulates the vehicle while it is kept running
local function pin(vehicle: Model)
	local body = vehicle.PrimaryPart
	local player = owner(vehicle)
	if body and player and not body.Anchored then
		pcall(function()
			body:SetNetworkOwner(player)
		end)
	end
end

-- Back to Roblox's choice, unless something else (remote control, someone seated) needs the owner to have it
local function unpin(vehicle: Model)
	local body = vehicle.PrimaryPart
	local seat = vehicle:FindFirstChild("DriverSeat") :: VehicleSeat?
	if body and not body.Anchored and vehicle:GetAttribute("RemoteBy") == nil and not (seat and seat.Occupant) then
		pcall(function()
			body:SetNetworkOwnershipAuto()
		end)
	end
end

local function set(vehicle: Model, on: boolean)
	if (vehicle:GetAttribute("KeepRunning") == true) == on then
		return
	end
	vehicle:SetAttribute("KeepRunning", if on then true else nil)
	if on then
		pin(vehicle)
	else
		unpin(vehicle)
	end
end

local function onSet(player: Player, vehicleArg: any, onArg: any)
	if typeof(vehicleArg) ~= "Instance" or not vehicleArg:IsA("Model") or typeof(onArg) ~= "boolean" then
		return
	end
	if not table.find(VehicleService.list(player), vehicleArg) then
		return -- not one of this player's vehicles
	end
	if onArg and vehicleArg:GetAttribute("Building") then
		return
	end
	set(vehicleArg, onArg)
end

function KeepRunning.init()
	Remotes.SetKeepRunning.OnServerEvent:Connect(onSet)

	local function watch(vehicle: Instance)
		if not vehicle:IsA("Model") then
			return
		end
		vehicle:GetAttributeChangedSignal("Building"):Connect(function()
			if vehicle:GetAttribute("Building") then
				set(vehicle, false)
			end
		end)
		-- getting out of the seat may hand the physics to somebody else: take it back
		local watching: { [Instance]: RBXScriptConnection } = {}
		local function watchSeat(seat: Instance)
			if seat:IsA("VehicleSeat") then
				watching[seat] = seat:GetPropertyChangedSignal("Occupant"):Connect(function()
					if vehicle:GetAttribute("KeepRunning") then
						task.defer(pin, vehicle)
					end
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
		end)
	end
	for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
		task.spawn(watch, vehicle)
	end
	CollectionService:GetInstanceAddedSignal(Config.Tags.Vehicle):Connect(function(vehicle)
		task.spawn(watch, vehicle)
	end)
end

return KeepRunning
