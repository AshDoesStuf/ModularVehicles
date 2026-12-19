--[[
	Server entry point. Everything real happens in the modules next to this script.
]]

local VehicleService = require(script.Parent.VehicleService)
local BuildService = require(script.Parent.BuildService)

VehicleService.init()
BuildService.init()
