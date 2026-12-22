--[[
	CrewRelay
	The owner's client simulates the vehicle, so what a co-op seat's sitter presses has to reach it:
	sitter -> server (Remotes.CrewInput) -> owner (Remotes.CrewRelay).

	The server works out the seat from the sender's own character, so nobody can send input for a seat
	they aren't in, and only passes on the systems that seat controls (see shared/Crew).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Crew = require(Shared.Crew)
local Remotes = require(Shared.Remotes)

local CrewRelay = {}

local MAX_PER_SECOND = 40 -- the client sends about 10
local windows: { [Player]: { start: number, count: number } } = {}

local function tooFast(player: Player): boolean
	local now = os.clock()
	local window = windows[player]
	if not window or now - window.start >= 1 then
		windows[player] = { start = now, count = 1 }
		return false
	end
	window.count += 1
	return window.count > MAX_PER_SECOND
end

local function thrustersOf(value: any): { boolean }
	local list = {}
	if type(value) == "table" then
		for slot = 1, #Config.Thruster.Keys do
			list[slot] = value[slot] == true
		end
	end
	return list
end

local function hingeOf(value: any): { [number]: number }
	local list = {}
	if type(value) == "table" then
		for channel = 1, Config.Channels.Count do
			local amount = value[channel]
			if type(amount) == "number" and amount == amount then
				list[channel] = math.clamp(amount, -1, 1)
			end
		end
	end
	return list
end

local function onInput(player: Player, input: any)
	if type(input) ~= "table" or tooFast(player) then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if not seat or seat:GetAttribute("Kind") ~= "passenger" then
		return
	end
	local vehicle = seat.Parent
	if
		not vehicle
		or not CollectionService:HasTag(vehicle, Config.Tags.Vehicle)
		or vehicle:GetAttribute("Building")
	then
		return
	end
	local owner = Players:GetPlayerByUserId(vehicle:GetAttribute("OwnerId") or 0)
	local systems = Crew.systemsOf(seat)
	if not owner or not Crew.any(systems) then
		return
	end

	Remotes.CrewRelay:FireClient(owner, seat, {
		thrusters = if systems.thrusters then thrustersOf(input.thrusters) else nil,
		hinge = if systems.joints then hingeOf(input.hinge) else nil,
		hitch = systems.hitch and input.hitch == true, -- a press, not a held key
	})
end

function CrewRelay.init()
	Remotes.CrewInput.OnServerEvent:Connect(onInput)
	Players.PlayerRemoving:Connect(function(player)
		windows[player] = nil
	end)
end

return CrewRelay
