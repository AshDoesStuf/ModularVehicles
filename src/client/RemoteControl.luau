--[[
	RemoteControl
	Driving a vehicle you are not sitting in. It needs an RC Receiver module on the vehicle (the
	server checks, see shared/RemoteLink). The server decides who may (VehicleService.startRemote
	sets the vehicle's `RemoteBy` attribute to the player's UserId); this module asks for it, notices
	the attribute, and sets the player up while it lasts:
	  - the character's own controls are switched off, so W / A / S / D drive the vehicle and don't
	    walk the character around
	  - the camera follows the vehicle instead of the character
	DriveController does the actual driving: it asks `vehicle()` which vehicle (if any) is remote
	controlled, and feeds the keyboard to it exactly like it feeds a driver seat's input.

	Key (Config.Keys.Remote): start remote control of your active vehicle, or stop it. A vehicle can
	also have Camera modules to look through while you drive it (see CameraView).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local RemoteControl = {}

local player = Players.LocalPlayer
local attached = false
local controls: any = nil
local ignoreUntil = 0 -- after asking to stop, wait for the server to confirm before believing the attribute again

local function playerControls(): any
	local scripts = player:FindFirstChild("PlayerScripts")
	local module = scripts and scripts:FindFirstChild("PlayerModule")
	if not module then
		return nil
	end
	local success, result = pcall(function()
		return require(module):GetControls()
	end)
	return if success then result else nil
end

local function humanoid(): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

-- The vehicle the server says this player is driving by remote control right now
function RemoteControl.vehicle(): Model?
	if os.clock() < ignoreUntil then
		return nil
	end
	for _, model in CollectionService:GetTagged(Config.Tags.Vehicle) do
		if
			model:GetAttribute("OwnerId") == player.UserId
			and model:GetAttribute("RemoteBy") == player.UserId
			and model.PrimaryPart
		then
			return model
		end
	end
	return nil
end

-- Remote control has begun: stop the character walking about and look at the vehicle
function RemoteControl.attach(vehicle: Model)
	if attached then
		return
	end
	attached = true
	controls = playerControls()
	if controls then
		controls:Disable()
	end
	local camera = workspace.CurrentCamera
	if camera and vehicle.PrimaryPart then
		camera.CameraSubject = vehicle.PrimaryPart
	end
end

-- Remote control has ended: give the character and the camera back
function RemoteControl.detach()
	if not attached then
		return
	end
	attached = false
	if controls then
		controls:Enable()
		controls = nil
	end
	local camera = workspace.CurrentCamera
	local own = humanoid()
	if camera and own then
		camera.CameraSubject = own
	end
end

-- Asks the server to start remote control of a vehicle (the active one when no id is given)
function RemoteControl.request(id: number?)
	ignoreUntil = 0
	Remotes.StartRemote:FireServer(id)
end

function RemoteControl.stop()
	ignoreUntil = os.clock() + 0.75
	Remotes.StopRemote:FireServer()
end

function RemoteControl.toggle()
	if RemoteControl.vehicle() then
		RemoteControl.stop()
		return
	end
	local own = humanoid()
	if own and own.SeatPart then
		return -- sitting in a vehicle: that one is driven the ordinary way
	end
	RemoteControl.request(nil)
end

function RemoteControl.init()
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Config.Keys.Remote then
			RemoteControl.toggle()
		end
	end)
end

return RemoteControl
