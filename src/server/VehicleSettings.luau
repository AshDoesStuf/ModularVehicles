--[[
	VehicleSettings
	The server side of the per-vehicle switches in the Settings menu (see shared/Settings).

	A switch is an attribute on the vehicle, named after the setting's key, and only present while it
	differs from the default. The client asks to flip one (Remotes.SetVehicleSetting) and only the
	owner of a vehicle can. The client code that obeys a switch (stabilizer, hover assist, ...) simply
	reads the attribute through Settings.get.

	"Keep running when out" is the one switch with more to it (it moves the physics ownership around),
	so it keeps its own remote and lives in KeepRunning.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Remotes = require(Shared.Remotes)
local Settings = require(Shared.Settings)

local VehicleService = require(script.Parent.VehicleService)

local VehicleSettings = {}

local COOLDOWN = 0.1 -- seconds between changes from one player
local lastChange: { [Player]: number } = {}

local function onSet(player: Player, vehicleArg: any, keyArg: any, valueArg: any)
	if typeof(vehicleArg) ~= "Instance" or not vehicleArg:IsA("Model") or typeof(valueArg) ~= "boolean" then
		return
	end
	local setting = Settings.vehicleSetting(keyArg)
	if not setting or setting.custom then
		return -- not a switch, or one that has its own remote
	end
	if not table.find(VehicleService.list(player), vehicleArg) then
		return -- not one of this player's vehicles
	end

	local now = os.clock()
	if now - (lastChange[player] or 0) < COOLDOWN then
		return
	end
	lastChange[player] = now

	vehicleArg:SetAttribute(setting.key, if valueArg == setting.default then nil else valueArg)
end

function VehicleSettings.init()
	Remotes.SetVehicleSetting.OnServerEvent:Connect(onSet)
	Players.PlayerRemoving:Connect(function(player)
		lastChange[player] = nil
	end)
end

return VehicleSettings
