--[[
	Client entry point. Everything real happens in the modules next to this script.
]]

local BuildController = require(script.Parent.BuildController)
local PvPToggle = require(script.Parent.PvPToggle)
local CrewOperator = require(script.Parent.CrewOperator)
local DriveController = require(script.Parent.DriveController)
local Sprint = require(script.Parent.Sprint)
local StandingLoad = require(script.Parent.StandingLoad)
local WheelVisuals = require(script.Parent.WheelVisuals)
local PropellerVisuals = require(script.Parent.PropellerVisuals)
local DamageVisuals = require(script.Parent.DamageVisuals)
local TrackVisuals = require(script.Parent.TrackVisuals)
local PistonVisuals = require(script.Parent.PistonVisuals)

-- Every init below may put UI on screen, so hold them until the player's character is in the world.
-- Once is enough: the ScreenGuis have ResetOnSpawn off, so they stay through later respawns.
local player = game:GetService("Players").LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()
while not character:IsDescendantOf(workspace) do
	character.AncestryChanged:Wait()
end
character:WaitForChild("HumanoidRootPart")

require(script.Parent.Skin).start() -- first, so it sees each screen as it is made

BuildController.init()
PvPToggle.init()
DriveController.init()
CrewOperator.init()
Sprint.init()
StandingLoad.init()
WheelVisuals.init()
PropellerVisuals.init()
require(script.Parent.MarineVisuals).init()
DamageVisuals.init()
TrackVisuals.init()
PistonVisuals.init()
require(script.Parent.SawVisuals).init()
require(script.Parent.AccessoryVisuals).init()
require(script.Parent.RadioPlayer).init()
require(script.Parent.DroneController).init()
require(script.Parent.Gunner).init()
require(script.Parent.Feedback).init()
