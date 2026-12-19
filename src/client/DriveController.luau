--[[
	DriveController
	Notices when the local player sits in a vehicle's driver seat, starts a VehicleSession for it,
	feeds it input every physics step, and tears it down when they get out.
	Throttle and steering come from the VehicleSeat, so keyboard, gamepad and mobile all work.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)

local HUD = require(script.Parent.HUD)
local VehicleSession = require(script.Parent.VehicleSession)

local DriveController = {}

local player = Players.LocalPlayer
local session = nil

local function drivenSeat(): VehicleSeat?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if seat and seat:IsA("VehicleSeat") and seat.Parent and CollectionService:HasTag(seat.Parent, Config.Tags.Vehicle) then
		return seat
	end
	return nil
end

local function held(key: Enum.KeyCode): boolean
	return not UserInputService:GetFocusedTextBox() and UserInputService:IsKeyDown(key)
end

local function axis(positive: Enum.KeyCode, negative: Enum.KeyCode): number
	return (if held(positive) then 1 else 0) - (if held(negative) then 1 else 0)
end

local function stopSession()
	if session then
		session:destroy()
		session = nil
	end
	HUD.hide()
end

local function onStep(dt: number)
	local seat = drivenSeat()
	if not seat then
		stopSession()
		return
	end
	if not session or session.seat ~= seat then
		stopSession()
		session = VehicleSession.new(seat.Parent, seat, player.Character)
	end

	local keys = Config.Keys
	local ctx = session:step(dt, {
		throttle = seat.ThrottleFloat,
		steer = seat.SteerFloat,
		pitch = axis(keys.NoseUp, keys.NoseDown),
		yaw = axis(keys.YawRight, keys.YawLeft),
		boost = held(keys.Boost),
		handbrake = held(keys.Handbrake),
	})
	HUD.update(ctx)
end

function DriveController.init()
	RunService.Heartbeat:Connect(onStep)
end

return DriveController
