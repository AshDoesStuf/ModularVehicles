--[[
	DroneController
	Runs the player's launched vehicles (a Release Bolt with "Release as vehicle" whose load has a
	Computer). Each one is simulated here alongside whatever the player is driving, with neutral
	controls, so only its own program flies it.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)
local VehicleSession = require(script.Parent.VehicleSession)
local ComputerPanel = require(script.Parent.ComputerPanel)

local DroneController = {}

local player = Players.LocalPlayer
local sessions: { [Model]: any } = {}

local function runs(vehicle: Model): boolean
	local seat = vehicle:FindFirstChild("DriverSeat") :: VehicleSeat?
	return vehicle:GetAttribute("Drone") == true
		and vehicle:GetAttribute("OwnerId") == player.UserId
		and vehicle.PrimaryPart ~= nil
		and not vehicle:GetAttribute("Building")
		and not vehicle:GetAttribute("RemoteBy")
		and not (seat and seat.Occupant) -- sitting in it takes over
end

local function neutral()
	return {
		throttle = 0,
		rawThrottle = 0,
		steer = 0,
		pitch = 0,
		yaw = 0,
		boost = false,
		handbrake = false,
		hinge = {},
		thrusters = {},
	}
end

function DroneController.init()
	RunService.Heartbeat:Connect(function(dt)
		local character = player.Character
		if not character then
			return
		end
		for vehicle, session in sessions do
			if vehicle.Parent == nil or not runs(vehicle) then
				session:destroy()
				sessions[vehicle] = nil
			end
		end
		for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
			if runs(vehicle) then
				local session = sessions[vehicle]
				if not session then
					session = VehicleSession.new(vehicle, nil, character)
					sessions[vehicle] = session
				end
				session:setCharacter(character)
				session:step(dt, neutral())
			end
		end

		local list = {}
		for vehicle, session in sessions do
			if session.computer.report then
				table.insert(list, { id = vehicle:GetAttribute("VehicleId") or 0, report = session.computer.report })
			end
		end
		table.sort(list, function(a, b)
			return a.id < b.id
		end)
		for index, entry in list do
			list[index] = entry.report
		end
		ComputerPanel.setDrones(list)
	end)
	-- the "pause programs" key stops drones too
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Config.Keys.Computer then
			for _, session in sessions do
				session.computer:toggle()
			end
		end
	end)
end

return DroneController
