--[[
	Server entry point. Everything real happens in the modules next to this script.
]]

local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)
local VehicleService = require(script.Parent.VehicleService)
local BuildService = require(script.Parent.BuildService)
local GarageService = require(script.Parent.GarageService)
local Hitches = require(script.Parent.Hitches)
local KeepRunning = require(script.Parent.KeepRunning)
local VehicleSettings = require(script.Parent.VehicleSettings)
local RiderMass = require(script.Parent.RiderMass)
local Damage = require(script.Parent.Damage)

-- parts on a swinging arm pass through the rest of the vehicle (and other arms) but hit the world
local collision = Config.Collision
for _, name in { collision.Body, collision.Arm, collision.Debris } do
	if not PhysicsService:IsCollisionGroupRegistered(name) then
		PhysicsService:RegisterCollisionGroup(name)
	end
end
PhysicsService:CollisionGroupSetCollidable(collision.Arm, collision.Body, false)
PhysicsService:CollisionGroupSetCollidable(collision.Arm, collision.Arm, false)

-- broken-off parts hit the world and vehicles, but not each other, so a pile of them stays cheap
PhysicsService:CollisionGroupSetCollidable(collision.Debris, collision.Debris, false)

VehicleService.init()
BuildService.init()
GarageService.init()
Hitches.init()
KeepRunning.init()
VehicleSettings.init()
RiderMass.init()
Damage.init()
