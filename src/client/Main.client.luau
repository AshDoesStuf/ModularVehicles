--[[
	Client entry point. Everything real happens in the modules next to this script.
]]

local BuildController = require(script.Parent.BuildController)
local DriveController = require(script.Parent.DriveController)
local Sprint = require(script.Parent.Sprint)
local StandingLoad = require(script.Parent.StandingLoad)
local WheelVisuals = require(script.Parent.WheelVisuals)
local PropellerVisuals = require(script.Parent.PropellerVisuals)

BuildController.init()
DriveController.init()
Sprint.init()
StandingLoad.init()
WheelVisuals.init()
PropellerVisuals.init()
