--[[
	Server entry point. Everything real happens in the modules next to this script.
]]

local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)
local VehicleService = require(script.Parent.VehicleService)
local ShapeTemplates = require(script.Parent.ShapeTemplates)
local CrewRelay = require(script.Parent.CrewRelay)
local BuildService = require(script.Parent.BuildService)
local GarageService = require(script.Parent.GarageService)
local Hitches = require(script.Parent.Hitches)
local Loader = require(script.Parent.Loader)
local Rams = require(script.Parent.Rams)
local Ropes = require(script.Parent.Ropes)
local KeepRunning = require(script.Parent.KeepRunning)
local KeybindStore = require(script.Parent.KeybindStore)
local VehicleSettings = require(script.Parent.VehicleSettings)
local RiderMass = require(script.Parent.RiderMass)
local Damage = require(script.Parent.Damage)
local PvP = require(script.Parent.PvP)
local Weapons = require(script.Parent.Weapons)
local Respawn = require(script.Parent.Respawn)
local Destructibles = require(script.Parent.Destructibles)
local ZoneService = require(script.Parent.ZoneService)

-- parts on a swinging arm pass through the rest of the vehicle (and other arms) but hit the world
local collision = Config.Collision
for _, name in { collision.Body, collision.Arm, collision.Debris, collision.Cargo } do
	if not PhysicsService:IsCollisionGroupRegistered(name) then
		PhysicsService:RegisterCollisionGroup(name)
	end
end
PhysicsService:CollisionGroupSetCollidable(collision.Arm, collision.Body, false)
PhysicsService:CollisionGroupSetCollidable(collision.Arm, collision.Arm, false)

-- broken-off parts hit the world and vehicles, but not each other, so a pile of them stays cheap
PhysicsService:CollisionGroupSetCollidable(collision.Debris, collision.Debris, false)

task.spawn(ShapeTemplates.init) -- the union blocks take a moment to make
ZoneService.init()
VehicleService.init()
BuildService.init()
GarageService.init()
Hitches.init()
Loader.init()
Rams.init()
Ropes.init()
KeepRunning.init()
VehicleSettings.init()
KeybindStore.init()
CrewRelay.init()
RiderMass.init()
Damage.init()
PvP.init()
Weapons.init()
Respawn.init()
Destructibles.init()

require(ReplicatedStorage.Vehicles.Remotes).ToggleLights.OnServerEvent:Connect(function(player)
	local vehicle = VehicleService.get(player)
	if vehicle then
		vehicle:SetAttribute("BeaconOn", nil) -- the key takes the beacon back from a program
		vehicle:SetAttribute("LightsOn", vehicle:GetAttribute("LightsOn") ~= true)
	end
end)

require(ReplicatedStorage.Vehicles.Remotes).SetLight.OnServerEvent:Connect(function(player, vehicle, attribute, value)
	if typeof(vehicle) ~= "Instance" or not vehicle:IsA("Model") or vehicle:GetAttribute("OwnerId") ~= player.UserId then
		return
	end
	if (attribute == "LightsOn" or attribute == "BeaconOn") and typeof(value) == "boolean" then
		vehicle:SetAttribute(attribute, value)
	end
end)

require(ReplicatedStorage.Vehicles.Remotes).SetRadio.OnServerEvent:Connect(function(player, vehicle, id, state)
	if typeof(vehicle) ~= "Instance" or not vehicle:IsA("Model") or vehicle:GetAttribute("OwnerId") ~= player.UserId then
		return
	end
	if typeof(id) ~= "string" or #id > 20 or not id:match("^%d+$") then
		return
	end
	if state == "playing" or state == "paused" or state == "stopped" then
		vehicle:SetAttribute("RadioId", id)
		vehicle:SetAttribute("RadioState", state)
	end
end)
