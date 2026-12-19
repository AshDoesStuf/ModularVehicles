--[[
	ModuleFactory
	Builds the physical Part for a socket or module, and answers "where is its mount frame?".
	Used by the server (real parts) and by the client (transparent ghost previews).

	Two frames matter:
	  mountCFrame      - the face of the item that touches whatever it is attached to
	  socketPointCFrame - the face of a socket that modules plug into
]]

local Config = require(script.Parent.Config)
local Catalog = require(script.Parent.Catalog)

local ModuleFactory = {}

function ModuleFactory.mountCFrame(itemId: string): CFrame
	local def = Catalog.Items[itemId]
	if def.Kind == "socket" then
		-- sockets sit on a surface with their bottom face
		return CFrame.new(0, -Config.Build.SocketSize.Y / 2, 0)
	end
	if def.Axis == "X" then
		-- inner face of the part; local +X points away from the surface
		return CFrame.new(-def.Size.X / 2, 0, 0) * CFrame.Angles(0, 0, -math.pi / 2)
	end
	return CFrame.new(0, -def.Size.Y / 2, 0)
end

function ModuleFactory.socketPointCFrame(): CFrame
	return CFrame.new(0, Config.Build.SocketSize.Y / 2, 0)
end

function ModuleFactory.create(itemId: string, asGhost: boolean): Part
	local def = Catalog.Items[itemId]
	local part = Instance.new("Part")
	part.Name = (def.Name:gsub(" ", ""))
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth

	if def.Kind == "socket" then
		part.Size = Config.Build.SocketSize
		part.Color = Catalog.SocketColors[def.SocketType]
		part.Material = Enum.Material.Neon
		part.Transparency = 0.25
	else
		if def.Shape then
			part.Shape = def.Shape
		end
		part.Size = def.Size
		part.Color = def.Color
		part.Material = def.Material or Enum.Material.SmoothPlastic
	end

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
	part.CustomPhysicalProperties = PhysicalProperties.new(Config.Build.Density, 0.3, 0.2)
	if def.Kind == "socket" then
		part.CanCollide = false
		part.Massless = true
		part:SetAttribute("Kind", "socket")
		part:SetAttribute("Occupied", false)
	else
		part.CanCollide = true
		if def.Module == "wheel" then
			-- wheels really collide (kerbs, walls, bump stop) but are frictionless on purpose:
			-- all grip comes from the tyre model in Behaviors/Wheel
			part.CustomPhysicalProperties = PhysicalProperties.new(Config.Build.Density, 0, 0, 100, 1)
		end
		part:SetAttribute("Kind", def.Module)
		for key, value in def.Attributes or {} do
			part:SetAttribute(key, value)
		end
	end
	part:SetAttribute("SocketType", def.SocketType)
	part:SetAttribute("ItemId", itemId)
	return part
end

return ModuleFactory
