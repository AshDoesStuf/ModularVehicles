--[[
	RiderMass
	The server side of the "Players add weight" vehicle switch (shared/Settings, key "RiderMass").

	A player sitting in a seat is welded to the vehicle, so Roblox counts the whole character in the
	vehicle's AssemblyMass: it changes the weight the suspension, wings and HUD work with, and moves
	the centre of mass. Players standing or walking on top are separate physics assemblies and never
	counted in the mass; the push their weight makes is cancelled on the client (client/StandingLoad).

	With the switch OFF, every part of a seated character is made Massless for as long as it sits
	(driver and passengers alike), so the vehicle weighs the same with or without riders. They still
	sit, still collide, and anyone can still stand and walk on top. Getting out puts every part back
	exactly as it was (the old value is kept in a RiderMassless attribute on the part meanwhile).
	With the switch ON (the default) nothing here touches anything.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Settings = require(Shared.Settings)

local RiderMass = {}

local KEY = "RiderMass"
local ORIGINAL = "RiderMassless" -- on a character part: its Massless before this module changed it

local function lighten(part: BasePart)
	if part:GetAttribute(ORIGINAL) == nil then
		part:SetAttribute(ORIGINAL, part.Massless)
	end
	part.Massless = true
end

local function restore(character: Instance)
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			local original = descendant:GetAttribute(ORIGINAL)
			if typeof(original) == "boolean" then
				descendant.Massless = original
			end
			descendant:SetAttribute(ORIGINAL, nil)
		end
	end
end

local function lightenAll(character: Instance)
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			lighten(descendant)
		end
	end
end

-- Keeps one seat's rider in line with the vehicle's switch. Returns a function that re-checks it, and one
-- that stops watching the seat.
local function watchSeat(vehicle: Model, seat: BasePart): (() -> (), () -> ())
	local current: Model? = nil -- the character this module is currently looking after
	local added: RBXScriptConnection? = nil -- catches tools and accessories that arrive while seated

	local function stopWatching()
		if added then
			added:Disconnect()
			added = nil
		end
	end

	local function refresh()
		local occupant = (seat :: any).Occupant :: Humanoid?
		local character = occupant and occupant.Parent
		if character and not character:IsA("Model") then
			character = nil
		end

		if current and current ~= character then
			stopWatching()
			restore(current)
			current = nil
		end
		if not character then
			return
		end

		if Settings.get(vehicle, KEY) then
			-- riders count again
			stopWatching()
			restore(character)
			current = nil
		else
			current = character :: Model
			lightenAll(character)
			if not added then
				added = character.DescendantAdded:Connect(function(descendant)
					if descendant:IsA("BasePart") and not Settings.get(vehicle, KEY) then
						lighten(descendant)
					end
				end)
			end
		end
	end

	local function release()
		stopWatching()
		if current then
			restore(current)
			current = nil
		end
	end

	local occupied = seat:GetPropertyChangedSignal("Occupant"):Connect(refresh)
	local destroying = seat.Destroying:Connect(release)
	refresh()
	return refresh, function()
		occupied:Disconnect()
		destroying:Disconnect()
		release()
	end
end

local function watchVehicle(vehicle: Instance)
	if not vehicle:IsA("Model") then
		return
	end

	local refreshers: { [Instance]: () -> () } = {}
	local disposers: { [Instance]: () -> () } = {}

	local function consider(child: Instance)
		if refreshers[child] or not (child:IsA("Seat") or child:IsA("VehicleSeat")) then
			return
		end
		refreshers[child], disposers[child] = watchSeat(vehicle, child :: BasePart)
	end

	-- the driver's seat is there from the start, passenger seats are added by the builder
	for _, child in vehicle:GetChildren() do
		consider(child)
	end
	vehicle.ChildAdded:Connect(consider)
	-- destroyed, or moved to another build (which watches it for itself)
	vehicle.ChildRemoved:Connect(function(child)
		if disposers[child] then
			disposers[child]()
			disposers[child] = nil
			refreshers[child] = nil
		end
	end)

	vehicle:GetAttributeChangedSignal(KEY):Connect(function()
		for _, refresh in refreshers do
			refresh()
		end
	end)
end

function RiderMass.init()
	for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
		task.spawn(watchVehicle, vehicle)
	end
	CollectionService:GetInstanceAddedSignal(Config.Tags.Vehicle):Connect(function(vehicle)
		task.spawn(watchVehicle, vehicle)
	end)
end

return RiderMass
