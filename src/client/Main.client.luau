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

BuildController.init()
PvPToggle.init()
DriveController.init()
CrewOperator.init()
Sprint.init()
StandingLoad.init()
WheelVisuals.init()
PropellerVisuals.init()
DamageVisuals.init()
TrackVisuals.init()
require(script.Parent.Gunner).init()
