--[[
	CrewOperator
	The sitter's side of co-op seats. While the local player sits in a Passenger Seat that controls
	something, their keys (their own thruster bindings, the joint keys, group mode, hitch) are sent to
	the vehicle's owner through the server, and the key hints show what they have.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Crew = require(Shared.Crew)
local Remotes = require(Shared.Remotes)
local VehicleScan = require(Shared.VehicleScan)

local Groups = require(script.Parent.Groups)
local Hints = require(script.Parent.Hints)
local Keybinds = require(script.Parent.Keybinds)
local Thruster = require(script.Parent.Behaviors.Thruster)

local CrewOperator = {}

local SEND_EVERY = 0.1 -- seconds
local SCAN_EVERY = 0.5

local player = Players.LocalPlayer
local seat: Seat? = nil
local scan = nil
local groups: { number } = {} -- joint groups on the vehicle, ascending
local sinceSend, sinceScan = 0, 0

local function crewSeat(): Seat?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local part = humanoid and humanoid.SeatPart
	if
		part
		and part:IsA("Seat")
		and part:GetAttribute("Kind") == "passenger"
		and part.Parent
		and CollectionService:HasTag(part.Parent, Config.Tags.Vehicle)
		and Crew.any(Crew.systemsOf(part))
	then
		return part
	end
	return nil
end

local function held(key: Enum.KeyCode): boolean
	return not Keybinds.capturing
		and not UserInputService:GetFocusedTextBox()
		and UserInputService:IsKeyDown(key)
end

local function thrusterInput()
	local list = {}
	for slot, key in Config.Thruster.Keys do
		list[slot] = held(key)
	end
	return list
end

local function hingeInput()
	local list = {}
	for channel, pair in Config.Keys.Hinge do
		list[channel] = (if held(pair[1]) then 1 else 0) - (if held(pair[2]) then 1 else 0)
	end
	return Groups.apply(list)
end

local function rescan(vehicle: Model)
	scan = VehicleScan.scan(vehicle)
	local used = {}
	for _, kind in { "hinge", "piston", "motor" } do
		for _, part in scan.modules[kind] do
			used[part:GetAttribute("Channel") or 1] = true
		end
	end
	groups = {}
	for channel in used do
		table.insert(groups, channel)
	end
	table.sort(groups)
	Groups.clamp(groups)
end

local function hints(vehicle: Model, systems: Crew.Systems)
	local keys = Config.Keys
	local list = {}
	local function add(key: any, text: string)
		table.insert(list, { key = key, text = text })
	end

	if systems.thrusters and vehicle.PrimaryPart then
		local bySlot = {}
		for _, thruster in scan.modules.thruster do
			local slot = thruster:GetAttribute("Control") or 1
			bySlot[slot] = bySlot[slot] or {}
			table.insert(bySlot[slot], thruster)
		end
		for slot, key in Config.Thruster.Keys do
			if bySlot[slot] then
				local direction = Thruster.describe(vehicle.PrimaryPart.CFrame, bySlot[slot])
				add(key, if direction then `Thrust {direction}` else `Thrusters {slot}`)
			end
		end
	end
	if systems.joints and #groups > 0 then
		add(keys.GroupMode, if Groups.isOn() then "Group mode: on" else "Group mode: off")
		if Groups.isOn() then
			add({ keys.GroupPrev, keys.GroupNext }, "Select group")
			add(keys.Hinge[1], `Move group {Groups.selected()}`)
		else
			for channel, pair in keys.Hinge do
				if table.find(groups, channel) then
					add(pair, `Move group {channel}`)
				end
			end
		end
	end
	if systems.hitch and #scan.modules.hitch > 0 then
		add(keys.Hitch, "Couple / release hitch")
	end
	Hints.set("crew", list)
end

local function send(hitch: boolean?)
	Remotes.CrewInput:FireServer({ thrusters = thrusterInput(), hinge = hingeInput(), hitch = hitch })
end

local function onStep(dt: number)
	local current = crewSeat()
	if current ~= seat then
		seat, scan = current, nil
		if not current then
			Hints.clear("crew")
		end
	end
	if not current then
		return
	end

	local vehicle = current.Parent :: Model
	sinceScan += dt
	if not scan or sinceScan >= SCAN_EVERY then
		sinceScan = 0
		rescan(vehicle)
	end
	sinceSend += dt
	if sinceSend >= SEND_EVERY then
		sinceSend = 0
		send()
	end
	hints(vehicle, Crew.systemsOf(current))
end

function CrewOperator.init()
	RunService.Heartbeat:Connect(onStep)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not seat then
			return
		end
		local keys = Config.Keys
		local systems = Crew.systemsOf(seat)
		if input.KeyCode == keys.GroupMode and systems.joints then
			Groups.toggle()
		elseif input.KeyCode == keys.GroupPrev and systems.joints then
			Groups.step(groups, -1)
		elseif input.KeyCode == keys.GroupNext and systems.joints then
			Groups.step(groups, 1)
		elseif input.KeyCode == keys.Hitch and systems.hitch then
			send(true)
		end
	end)
end

return CrewOperator
