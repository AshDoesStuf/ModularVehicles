--[[
	ShapeTemplates
	Roblox has no part for a beam with wedged ends, so each one is made once, when the server starts,
	by unioning a box and two wedges into a single solid. The results are kept in
	ReplicatedStorage.VehicleShapes, named after the Catalog item; ModuleFactory clones them (the
	client too, for its ghost previews).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Catalog = require(Shared.Catalog)

local ShapeTemplates = {}

local function piece(className: string, size: Vector3, cframe: CFrame): BasePart
	local part = Instance.new(className) :: BasePart
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = false
	part.Parent = workspace
	return part
end

-- A beam along Z whose top slopes down to the bottom edge at both ends. Each slope is as long as the
-- beam is tall.
local function wedgeBeam(size: Vector3): BasePart
	local run = size.Y
	local origin = CFrame.new(0, 500, 0) -- out of the way while it is being made
	local middle = piece("Part", Vector3.new(size.X, size.Y, size.Z - run * 2), origin)
	-- a WedgePart slopes down towards its -Z, so the +Z end is turned round
	local ends = {
		piece("WedgePart", Vector3.new(size.X, size.Y, run), origin * CFrame.new(0, 0, -(size.Z - run) / 2)),
		piece(
			"WedgePart",
			Vector3.new(size.X, size.Y, run),
			origin * CFrame.new(0, 0, (size.Z - run) / 2) * CFrame.Angles(0, math.pi, 0)
		),
	}
	local success, result = pcall(function()
		-- the shape is convex, so a hull collides exactly
		return middle:UnionAsync(ends, Enum.CollisionFidelity.Hull)
	end)
	middle:Destroy()
	for _, part in ends do
		part:Destroy()
	end
	if not success then
		error(result)
	end
	return result
end

function ShapeTemplates.init()
	local folder = Instance.new("Folder")
	folder.Name = "VehicleShapes"
	folder.Parent = ReplicatedStorage

	for id, def in Catalog.Items do
		if def.Union then
			local success, result = pcall(wedgeBeam, def.Size)
			if success then
				result.Name = id
				result.UsePartColor = true
				result.Anchored = false
				result.CanCollide = true
				result.Parent = folder
			else
				warn(`[ModularVehicles] could not make the shape {id}: {result}`)
			end
		end
	end
end

return ShapeTemplates
