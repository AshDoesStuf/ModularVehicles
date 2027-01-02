--[[
	LinkPlacer
	Builds what a two-click item describes (see shared/Links). BuildService has already checked who is
	asking, that both parts are theirs and that both points are in reach.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Grid = require(Shared.Grid)
local Links = require(Shared.Links)

local Assembly = require(script.Parent.Assembly)

local LinkPlacer = {}

function LinkPlacer.place(
	vehicle: Model,
	itemId: string,
	first: Links.Click,
	second: Links.Click,
	snap: Grid.Snap
): (boolean, string?)
	local plan = Links.plan(vehicle, itemId, first, second, snap)
	if not plan.valid then
		return false, plan.reason
	end
	local spec = Links.spec(itemId)
	if Assembly.countParts(vehicle) + (if spec.Span then 1 else 2) > Config.Build.MaxPartsPerVehicle then
		return false, "Part limit reached"
	end

	if spec.Span then
		Assembly.span(vehicle, itemId, plan.cframe, plan.size, first.part, second.part)
	else
		local pair = math.random(1, 2 ^ 30)
		Assembly.paired(vehicle, spec.First, plan.first, pair)
		Assembly.paired(vehicle, spec.Second, plan.second, pair)
	end
	return true
end

return LinkPlacer
