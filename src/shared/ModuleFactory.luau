--[[
	ModuleFactory
	Builds the physical Part for a block or module, and answers "where is its mount frame?".
	Used by the server (real parts) and by the client (transparent ghost previews).

	The mount frame is the face of the item that touches whatever it is attached to. Its Y axis
	points away from the surface; its X and Z axes lie flat on it.
]]

local Config = require(script.Parent.Config)
local Catalog = require(script.Parent.Catalog)

local ModuleFactory = {}

function ModuleFactory.mountCFrame(itemId: string): CFrame
	local def = Catalog.Items[itemId]
	if def.Axis == "X" then
		-- inner face of the part; local +X points away from the surface
		return CFrame.new(-def.Size.X / 2, 0, 0) * CFrame.Angles(0, 0, -math.pi / 2)
	end
	return CFrame.new(0, -def.Size.Y / 2, 0)
end

-- How big the item is on the face it is mounted on: (width along the mount frame's X, depth along
-- its Z, and how far it sticks out of the surface). The grid snaps using the first two.
function ModuleFactory.footprint(itemId: string): (number, number, number)
	local def = Catalog.Items[itemId]
	local size = def.Size
	if def.Axis == "X" then
		return size.Y, size.Z, size.X
	end
	return size.X, size.Z, size.Y
end

function ModuleFactory.create(itemId: string, asGhost: boolean): BasePart
	local def = Catalog.Items[itemId]
	-- `Class` lets an item be a different kind of part (a Seat); ghosts are always plain Parts
	local part = Instance.new(if def.Class and not asGhost then def.Class else "Part") :: Part
	part.Name = (def.Name:gsub(" ", ""))
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth

	if def.Shape then
		part.Shape = def.Shape
	end
	part.Size = def.Size
	part.Color = def.Color
	part.Material = def.Material or Enum.Material.SmoothPlastic

	if asGhost then
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 0.45
		return part
	end

	part.Anchored = false
	part.CanCollide = true
	part.CustomPhysicalProperties = PhysicalProperties.new(Config.Build.Density, 0.3, 0.2)
	if def.Module == "wheel" then
		-- wheels really collide (kerbs, walls, bump stop) but are frictionless on purpose:
		-- all grip comes from the tyre model in Behaviors/Wheel
		part.CustomPhysicalProperties = PhysicalProperties.new(Config.Build.Density, 0, 0, 100, 1)
	end
	part:SetAttribute("Kind", def.Module)
	for key, value in def.Attributes or {} do
		part:SetAttribute(key, value)
	end
	part:SetAttribute("ItemId", itemId)
	return part
end

return ModuleFactory