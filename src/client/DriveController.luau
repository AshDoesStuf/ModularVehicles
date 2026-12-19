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
local Hints = require(script.Parent.Hints)
local VehicleSession = require(script.Parent.VehicleSession)
local ThrottleLock = require(script.Parent.ThrottleLock)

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

-- One -1..1 value per hinge channel, from that channel's key pair
local function hingeInput()
	local list = {}
	for channel, pair in Config.Keys.Hinge do
		list[channel] = axis(pair[1], pair[2])
	end
	return list
end

local function driveHints(ctx)
	local keys = Config.Keys
	local modules = ctx.scan.modules
	local flies = #modules.wing + #modules.propeller + #modules.jet > 0
	local list = {}
	local function add(key: any, text: string)
		table.insert(list, { key = key, text = text })
	end

	add({ Enum.KeyCode.W, Enum.KeyCode.S }, "Throttle")
	add(keys.ThrottleLock, if ThrottleLock.isLocked() then "Unlock throttle" else "Lock throttle")
	add({ Enum.KeyCode.A, Enum.KeyCode.D }, if flies and ctx.groundedWheels == 0 then "Roll" else "Steer")
	if flies then
		add({ keys.NoseUp, keys.NoseDown }, "Pitch")
		add({ keys.YawLeft, keys.YawRight }, "Yaw")
	end
	if #modules.turbo > 0 then
		add(keys.Boost, "Boost")
	end
	if #modules.handbrake > 0 then
		add(keys.Handbrake, "Handbrake")
	end
	-- one hint per key pair that something on the vehicle listens to, named after what it moves
	local channels = {}
	for _, kind in { "hinge", "piston", "motor" } do
		for _, part in modules[kind] do
			local channel = part:GetAttribute("Channel") or 1
			channels[channel] = channels[channel] or {}
			channels[channel][kind] = true
		end
	end
	for channel, pair in keys.Hinge do
		local used = channels[channel]
		if used then
			local names = {}
			for _, kind in { "hinge", "piston", "motor" } do
				if used[kind] then
					table.insert(names, (kind:gsub("^%l", string.upper)))
				end
			end
			local label = table.concat(names, " / ")
			add(pair, if channel == 1 then label else `{label} {channel}`)
		end
	end
	add(keys.Reset, "Flip upright")
	add(keys.Build, "Build mode")
	return list
end

local function stopSession()
	if session then
		session:destroy()
		session = nil
	end
	ThrottleLock.reset()
	HUD.hide()
	Hints.clear("drive")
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
		throttle = ThrottleLock.apply(seat.ThrottleFloat),
		steer = seat.SteerFloat,
		pitch = axis(keys.NoseUp, keys.NoseDown),
		yaw = axis(keys.YawRight, keys.YawLeft),
		boost = held(keys.Boost),
		handbrake = held(keys.Handbrake),
		hinge = hingeInput(),
	})
	HUD.update(ctx)
	Hints.set("drive", driveHints(ctx))
end

function DriveController.init()
	RunService.Heartbeat:Connect(onStep)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and session and input.KeyCode == Config.Keys.ThrottleLock then
			ThrottleLock.toggle(session.seat.ThrottleFloat)
		end
	end)
end

return DriveController
