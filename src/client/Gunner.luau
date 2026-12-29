--[[
	Gunner
	While a fire key is held, asks the server to fire. Works from any seat on a vehicle and by remote
	control; the server decides who is allowed (see server/Weapons).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Crew = require(Shared.Crew)
local Remotes = require(Shared.Remotes)

local Keybinds = require(script.Parent.Keybinds)
local RemoteControl = require(script.Parent.RemoteControl)
local TrailerControl = require(script.Parent.TrailerControl)

local Gunner = {}

-- The vehicle, and the seat when it is a gunner's Passenger Seat (which may have its own fire keys)
local function vehicle(): (Instance?, Instance?)
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if seat and seat.Parent and CollectionService:HasTag(seat.Parent, Config.Tags.Vehicle) then
		local gunnerSeat = seat:GetAttribute("Kind") == "passenger" and seat:GetAttribute(Crew.WEAPONS) == true
		return seat.Parent, if gunnerSeat then seat else nil
	end
	return RemoteControl.vehicle()
end

function Gunner.init()
	task.spawn(function()
		while true do
			task.wait(0.15)
			local target, gunnerSeat = vehicle()
			if not target or Keybinds.capturing or UserInputService:GetFocusedTextBox() then
				continue
			end
			for slot, key in Config.Keys.Fire do
				local bound = if gunnerSeat then Crew.key(gunnerSeat, `Fire{slot}`, key) else key
				if UserInputService:IsKeyDown(bound) then
					Remotes.Fire:FireServer(target, slot, TrailerControl.active and not gunnerSeat)
				end
			end
		end
	end)
end

return Gunner
