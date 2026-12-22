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
local KeepRunning = require(script.Parent.KeepRunning)
local KeybindStore = require(script.Parent.KeybindStore)
local VehicleSettings = require(script.Parent.VehicleSettings)
local RiderMass = require(script.Parent.RiderMass)
local Damage = require(script.Parent.Damage)
local PvP = require(script.Parent.PvP)
local Weapons = require(script.Parent.Weapons)
local Respawn = require(script.Parent.Respawn)
local ZoneService = require(script.Parent.ZoneService)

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

task.spawn(ShapeTemplates.init) -- the union blocks take a moment to make
ZoneService.init()
VehicleService.init()
BuildService.init()
GarageService.init()
Hitches.init()
KeepRunning.init()
VehicleSettings.init()
KeybindStore.init()
CrewRelay.init()
RiderMass.init()
Damage.init()
PvP.init()
Weapons.init()
Respawn.init()
