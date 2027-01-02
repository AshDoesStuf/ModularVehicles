--[[
	VehicleWatch
	For constraints that only exist outside build mode (rams, ropes): calls `clear` on entering build
	mode and `build` on leaving it, for every vehicle.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)

local VehicleWatch = {}

function VehicleWatch.run(build: (Model) -> (), clear: (Model) -> ())
	local function watch(vehicle: Instance)
		if not vehicle:IsA("Model") then
			return
		end
		local function update()
			if not vehicle:GetAttribute("Building") then
				build(vehicle)
			end
		end
		vehicle:GetAttributeChangedSignal("Building"):Connect(function()
			if vehicle:GetAttribute("Building") then
				clear(vehicle)
			else
				task.defer(update) -- after the joints have been let go
			end
		end)
		task.defer(update)
	end
	for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
		watch(vehicle)
	end
	CollectionService:GetInstanceAddedSignal(Config.Tags.Vehicle):Connect(watch)
end

return VehicleWatch
