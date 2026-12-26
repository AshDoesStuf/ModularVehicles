--[[
	DriverKeys
	The Driver Seat's own movement keys (Properties: "Ground: ..." and "Air: ..." on the seat).
	"Air" applies while a vehicle with wings, propellers or jets has no wheel on the ground, so one key
	can do different things in the two states. An unset control keeps its usual keys, minus any key the
	seat has given to another control in the same state.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Crew = require(Shared.Crew)

local DriverKeys = {}

local K = Enum.KeyCode

-- control -> the seat setting that rebinds it in each state (none = not rebindable there)
local CONTROLS = {
	forward = { ground = "DriveForward", air = "AirThrottleUp", default = function() return { K.W, K.Up } end },
	back = { ground = "DriveBack", air = "AirThrottleDown", default = function() return { K.S, K.Down } end },
	left = { ground = "SteerLeft", air = "RollLeft", default = function() return { K.A, K.Left } end },
	right = { ground = "SteerRight", air = "RollRight", default = function() return { K.D, K.Right } end },
	noseUp = { air = "PitchUp", default = function() return { Config.Keys.NoseUp } end },
	noseDown = { air = "PitchDown", default = function() return { Config.Keys.NoseDown } end },
	yawLeft = { air = "YawLeft", default = function() return { Config.Keys.YawLeft } end },
	yawRight = { air = "YawRight", default = function() return { Config.Keys.YawRight } end },
}

-- The keys of every control for this vehicle right now, and whether the seat changes any
function DriverKeys.read(vehicle: Instance, airborne: boolean): ({ [string]: { Enum.KeyCode } }, boolean)
	local seat = vehicle:FindFirstChild("DriverSeat")
	local state = if airborne then "air" else "ground"
	local own, claimed = {}, {}
	for control, info in CONTROLS do
		local setting = info[state]
		local key = setting and seat and Crew.keyNamed(seat:GetAttribute(Crew.keyAttribute(setting)))
		if key then
			own[control] = key
			claimed[key] = true
		end
	end
	local result = {}
	for control, info in CONTROLS do
		local list = {}
		if own[control] then
			list = { own[control] }
		else
			for _, key in info.default() do
				if not claimed[key] then
					table.insert(list, key)
				end
			end
		end
		result[control] = list
	end
	return result, next(claimed) ~= nil
end

function DriverKeys.axis(positive: { Enum.KeyCode }, negative: { Enum.KeyCode }): number
	if UserInputService:GetFocusedTextBox() then
		return 0
	end
	local function down(list)
		for _, key in list do
			if UserInputService:IsKeyDown(key) then
				return 1
			end
		end
		return 0
	end
	return down(positive) - down(negative)
end

-- Is one of the keys Roblox's seat drives with held? If not, the seat's values are gamepad / touch.
function DriverKeys.seatKeysHeld(): boolean
	for _, key in { K.W, K.A, K.S, K.D, K.Up, K.Down, K.Left, K.Right } do
		if UserInputService:IsKeyDown(key) then
			return true
		end
	end
	return false
end

return DriverKeys
