--[[
	Client entry point. Everything real happens in the modules next to this script.
]]

local BuildController = require(script.Parent.BuildController)
local DriveController = require(script.Parent.DriveController)
local WheelVisuals = require(script.Parent.WheelVisuals)

BuildController.init()
DriveController.init()
WheelVisuals.init()
