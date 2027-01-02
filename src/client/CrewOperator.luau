--[[
	CrewOperator
	The sitter's side of co-op seats. While the local player sits in a Passenger Seat that controls
	something, their keys (their own thruster bindings, the joint keys, group mode, hitch) are sent to
	the vehicle's owner through the server. A seat with camera access lets them look through the
	vehicle's cameras, which happens entirely on their client, and a seat with release bolts fires them
	straight through the server. (Cannons are fired by client/Gunner from any seat.) The key hints show
	what they have.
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

local CameraView = require(script.Parent.CameraView)
local Groups = require(script.Parent.Groups)
local Hints = require(script.Parent.Hints)
local Keybinds = require(script.Parent.Keybinds)
local RemoteControl = require(script.Parent.RemoteControl)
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
		and (Crew.any(Crew.systemsOf(part)) or Crew.hasExtras(part))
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

-- The keys in this seat: its own where the owner gave it one, else the player's
local function keyFor(current: Seat, action: string): Enum.KeyCode
	return Crew.key(current, action, (Config.Keys :: any)[action])
end

local function thrusterKey(current: Seat, slot: number): Enum.KeyCode
	return Crew.key(current, `Thruster{slot}`, Config.Thruster.Keys[slot])
end

local function groupKeys(current: Seat, group: number): { Enum.KeyCode }
	local pair = Config.Keys.Hinge[group]
	return { Crew.key(current, `Group{group}Plus`, pair[1]), Crew.key(current, `Group{group}Minus`, pair[2]) }
end

local function fireKey(current: Seat, slot: number): Enum.KeyCode
	return Crew.key(current, `Fire{slot}`, Config.Keys.Fire[slot])
end

local function releaseKey(current: Seat, slot: number): Enum.KeyCode
	return Crew.key(current, `Release{slot}`, Config.Keys.Release[slot])
end

local function thrusterInput(current: Seat)
	local list = {}
	for slot in Config.Thruster.Keys do
		list[slot] = held(thrusterKey(current, slot))
	end
	return list
end

local function hingeInput(current: Seat)
	local list = {}
	for channel in Config.Keys.Hinge do
		local pair = groupKeys(current, channel)
		list[channel] = (if held(pair[1]) then 1 else 0) - (if held(pair[2]) then 1 else 0)
	end
	-- in group mode the selected group moves with the first group's keys
	return Groups.apply(list)
end

local function rescan(vehicle: Model)
	scan = VehicleScan.scan(vehicle)
	local used = {}
	for _, kind in { "hinge", "piston", "motor", "ram" } do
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

-- The key slots that some part of this kind is set to
local function slotsOf(kind: string, attribute: string): { [number]: boolean }
	local used = {}
	for _, part in scan.modules[kind] do
		used[part:GetAttribute(attribute) or 1] = true
	end
	return used
end

local function hints(current: Seat, vehicle: Model, systems: Crew.Systems)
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
		for slot in Config.Thruster.Keys do
			if bySlot[slot] then
				local key = thrusterKey(current, slot)
				local direction = Thruster.describe(vehicle.PrimaryPart.CFrame, bySlot[slot])
				add(key, if direction then `Thrust {direction}` else `Thrusters {slot}`)
			end
		end
	end
	if systems.joints and #groups > 0 then
		add(keyFor(current, "GroupMode"), if Groups.isOn() then "Group mode: on" else "Group mode: off")
		if Groups.isOn() then
			add({ keyFor(current, "GroupPrev"), keyFor(current, "GroupNext") }, "Select group")
			add(groupKeys(current, 1), `Move group {Groups.selected()}`)
		else
			for channel in keys.Hinge do
				if table.find(groups, channel) then
					add(groupKeys(current, channel), `Move group {channel}`)
				end
			end
		end
	end
	if systems.hitch and #scan.modules.hitch > 0 then
		add(keyFor(current, "Hitch"), "Couple / release hitch")
	end
	if current:GetAttribute(Crew.WEAPONS) == true then
		local cannons = slotsOf("cannon", "FireKey")
		for _, kind in { "saw", "flamethrower" } do
			for slot in slotsOf(kind, "FireKey") do
				cannons[slot] = true
			end
		end
		for slot in keys.Fire do
			if cannons[slot] then
				add(fireKey(current, slot), `Fire {slot}`)
			end
		end
	end
	if current:GetAttribute(Crew.BOLTS) == true then
		local bolts = slotsOf("bolt", "Control")
		for slot in keys.Release do
			if bolts[slot] then
				add(releaseKey(current, slot), `Release {slot}`)
			end
		end
	end
	local cameraLabel = CameraView.label()
	if cameraLabel then
		add(keyFor(current, "Camera"), cameraLabel)
	end
	Hints.set("crew", list)
end

local function send(current: Seat, hitch: boolean?)
	Remotes.CrewInput:FireServer({ thrusters = thrusterInput(current), hinge = hingeInput(current), hitch = hitch })
end

local function onStep(dt: number)
	local current = crewSeat()
	if current ~= seat then
		seat, scan = current, nil
		if not current then
			Hints.clear("crew")
			CameraView.reset("crew")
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
	local systems = Crew.systemsOf(current)
	sinceSend += dt
	if sinceSend >= SEND_EVERY and Crew.any(systems) then
		sinceSend = 0
		send(current)
	end
	-- remote driving from this seat: the driver's side has the cameras then
	if current:GetAttribute(Crew.CAMERAS) == true and not RemoteControl.vehicle() then
		CameraView.update("crew", vehicle, scan.modules.camera)
	else
		CameraView.reset("crew")
	end
	hints(current, vehicle, systems)
end

function CrewOperator.init()
	RunService.Heartbeat:Connect(onStep)
	-- not the `processed` flag: the character controls claim W / A / S / D and the arrows even while
	-- seated, and a seat may use those
	UserInputService.InputBegan:Connect(function(input)
		local current = seat
		if not current or Keybinds.capturing or UserInputService:GetFocusedTextBox() then
			return
		end
		local pressed = input.KeyCode
		local systems = Crew.systemsOf(current)
		-- not an elseif chain: the owner may have put two actions on one key
		if systems.joints then
			if pressed == keyFor(current, "GroupMode") then
				Groups.toggle()
			end
			if pressed == keyFor(current, "GroupPrev") then
				Groups.step(groups, -1)
			end
			if pressed == keyFor(current, "GroupNext") then
				Groups.step(groups, 1)
			end
		end
		if systems.hitch and pressed == keyFor(current, "Hitch") then
			send(current, true)
		end
		if pressed == keyFor(current, "Camera") and not RemoteControl.vehicle() then
			CameraView.cycle() -- does nothing unless this seat has given CameraView some cameras
		end
		if current:GetAttribute(Crew.BOLTS) == true then
			for slot in Config.Keys.Release do
				if pressed == releaseKey(current, slot) then
					Remotes.Release:FireServer(current.Parent, slot)
				end
			end
		end
	end)
end

return CrewOperator
