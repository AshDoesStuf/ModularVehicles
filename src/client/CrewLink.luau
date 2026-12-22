--[[
	CrewLink
	The owner's side of co-op seats: keeps the latest input from each seat and puts it in place of the
	owner's own for whatever that seat controls. A system is handed over only while somebody sits in a
	seat that controls it; with the seat empty the driver has it as usual. Several seats on the same
	system add up.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Crew = require(Shared.Crew)
local Remotes = require(Shared.Remotes)

local CrewLink = {}

local STALE = 0.5 -- seconds: an input older than this counts as nothing held

local received: { [Instance]: { input: any, at: number } } = {}

-- The local player's own vehicle, when they sit in one of its co-op seats. Their client has to keep
-- simulating it then, or the seat's controls would have nothing to act on.
function CrewLink.ownVehicle(): Model?
	local player = Players.LocalPlayer
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	local vehicle = seat and seat.Parent
	if
		seat
		and seat:GetAttribute("Kind") == "passenger"
		and Crew.any(Crew.systemsOf(seat))
		and vehicle
		and vehicle:IsA("Model")
		and CollectionService:HasTag(vehicle, Config.Tags.Vehicle)
		and vehicle:GetAttribute("OwnerId") == player.UserId
		and not vehicle:GetAttribute("Building")
	then
		return vehicle
	end
	return nil
end

-- The scan's seats that have somebody in them and control something
local function crewedSeats(scan): { any }
	local list = {}
	if scan then
		for _, seat in scan.modules.passenger do
			if (seat :: any).Occupant and Crew.any(Crew.systemsOf(seat)) then
				table.insert(list, seat)
			end
		end
	end
	return list
end

-- Which systems somebody else has right now
function CrewLink.delegated(scan): Crew.Systems
	local result = { thrusters = false, joints = false, hitch = false }
	for _, seat in crewedSeats(scan) do
		for system, on in Crew.systemsOf(seat) do
			result[system] = result[system] or on
		end
	end
	return result
end

-- Changes a VehicleSession input table in place
function CrewLink.apply(scan, input)
	local delegated = CrewLink.delegated(scan)
	local thrusters, hinge = {}, {}
	for _, seat in crewedSeats(scan) do
		local latest = received[seat]
		if not latest or os.clock() - latest.at > STALE then
			continue
		end
		for slot, held in latest.input.thrusters or {} do
			thrusters[slot] = thrusters[slot] or held
		end
		for channel, amount in latest.input.hinge or {} do
			hinge[channel] = math.clamp((hinge[channel] or 0) + amount, -1, 1)
		end
	end
	if delegated.thrusters then
		input.thrusters = thrusters
	end
	if delegated.joints then
		input.hinge = hinge
	end
end

function CrewLink.init()
	Remotes.CrewRelay.OnClientEvent:Connect(function(seat, input)
		-- nil when the seat hasn't reached this client (streaming) or is already gone
		if not seat then
			return
		end
		received[seat] = { input = input, at = os.clock() }
		local vehicle = seat.Parent
		if input.hitch and vehicle and vehicle:GetAttribute("OwnerId") == Players.LocalPlayer.UserId then
			Remotes.ToggleHitch:FireServer(vehicle)
		end
	end)
	Players.LocalPlayer.CharacterAdded:Connect(function()
		table.clear(received)
	end)
end

return CrewLink
