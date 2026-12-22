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
local Remotes = require(Shared.Remotes)

local Keybinds = require(script.Parent.Keybinds)
local RemoteControl = require(script.Parent.RemoteControl)

local Gunner = {}

local function vehicle(): Instance?
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if seat and seat.Parent and CollectionService:HasTag(seat.Parent, Config.Tags.Vehicle) then
		return seat.Parent
	end
	return RemoteControl.vehicle()
end

function Gunner.init()
	task.spawn(function()
		while true do
			task.wait(0.15)
			local target = vehicle()
			if not target or Keybinds.capturing or UserInputService:GetFocusedTextBox() then
				continue
			end
			for slot, key in Config.Keys.Fire do
				if UserInputService:IsKeyDown(key) then
					Remotes.Fire:FireServer(target, slot)
				end
			end
		end
	end)
end

return Gunner
