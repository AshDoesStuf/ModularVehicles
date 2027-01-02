--[[
	ModuleFactory
	Builds the physical Part for a block or module, and answers "where is its mount frame?".
	Used by the server (real parts) and by the client (transparent ghost previews).

	The mount frame is the face of the item that touches whatever it is attached to. Its Y axis
	points away from the surface; its X and Z axes lie flat on it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(script.Parent.Config)
local Catalog = require(script.Parent.Catalog)
local Models = require(script.Parent.Models)
local Details = require(script.Parent.Details)
local Materials = require(script.Parent.Materials)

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

-- Cosmetic only: a SpecialMesh on the part replaces how the box is drawn. Collision, size, welds
-- and physics still use the box, so nothing else in the system needs to know about it.
local function applyModel(part: BasePart, itemId: string): boolean
	local model = Models[itemId]
	if not model or not model.MeshId then
		return false
	end
	local mesh = Instance.new("SpecialMesh")
	mesh.Name = "Model"
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = model.MeshId
	mesh.TextureId = model.TextureId or ""
	mesh.Scale = model.Scale or Vector3.one
	mesh.Offset = model.Offset or Vector3.zero
	mesh.Parent = part
	return true
end

-- Cosmetic only: small decorative parts (see Details.luau) held on by a plain Weld. They are
-- children of the module, massless, non-colliding and invisible to spatial queries, and they use a
-- Weld rather than a WeldConstraint so Assembly's connectivity search never sees them.
local function applyDetails(part: BasePart, list)
	if not list then
		return
	end
	for _, spec in list do
		local detail = Instance.new("Part")
		detail.Name = "Detail"
		detail:SetAttribute("Role", spec.Role) -- which ones move, see client/MarineVisuals
		detail.TopSurface = Enum.SurfaceType.Smooth
		detail.BottomSurface = Enum.SurfaceType.Smooth
		if spec.Shape then
			detail.Shape = spec.Shape
		end
		detail.Size = spec.Size
		detail.Color = spec.Color or part.Color
		detail.Material = spec.Material or part.Material
		detail.Anchored = false
		detail.Massless = true
		detail.CanCollide = false
		detail.CanQuery = false
		detail.CanTouch = false

		local rotation = spec.Rotation or Vector3.zero
		local weld = Instance.new("Weld")
		weld.Part0 = part
		weld.Part1 = detail
		weld.C0 = CFrame.new(spec.Offset)
			* CFrame.Angles(math.rad(rotation.X), math.rad(rotation.Y), math.rad(rotation.Z))
		weld.Parent = detail
		detail.Parent = part
	end
end

-- A joint's head is made by server/Hinges, not by create, so it gets its details through this
function ModuleFactory.decorateHead(head: BasePart, itemId: string)
	applyDetails(head, Details.Heads[itemId])
end

function ModuleFactory.create(itemId: string, asGhost: boolean, materialId: string?, paint: string?): BasePart
	local def = Catalog.Items[itemId]
	-- `Class` lets an item be a different kind of part (a Seat, a wedge); a seat's ghost is a plain Part.
	-- A `Union` item is cloned from the solid the server made (see ShapeTemplates).
	local folder = def.Union and ReplicatedStorage:FindFirstChild("VehicleShapes")
	local template = folder and folder:FindFirstChild(itemId)
	local seatGhost = asGhost and (def.Class == "Seat" or def.Class == "VehicleSeat")
	local className = if def.Class and not seatGhost then def.Class else "Part"
	local part = (if template then template:Clone() else Instance.new(className)) :: Part
	part.Name = (def.Name:gsub(" ", ""))
	if not template then
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
	end

	if def.Shape then
		part.Shape = def.Shape
	end
	if not template then
		part.Size = def.Size
	end
	part.Color = def.Color
	part.Material = def.Material or Enum.Material.SmoothPlastic

	local structural = def.Module == "block" or def.Module == "shape"
	if structural then
		part:SetAttribute("Paint", Materials.sanitizePaint(paint)) -- before Materials.apply reads it
	end

	if asGhost then
		if structural then
			Materials.apply(part, def, materialId)
		end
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
	if def.Module == "wheel" or def.Module == "track" or def.Module == "hoverpad" then
		-- wheels really collide (kerbs, walls, bump stop) but are frictionless on purpose:
		-- all grip comes from the tyre model in Behaviors/Wheel
		part.CustomPhysicalProperties = PhysicalProperties.new(Config.Build.Density, 0, 0, 100, 1)
	end
	if def.FloatDensity then
		part.CustomPhysicalProperties = PhysicalProperties.new(def.FloatDensity, 0.3, 0.2)
	end
	if structural then
		Materials.apply(part, def, materialId)
	end
	if part:IsA("VehicleSeat") then
		-- we drive the vehicle ourselves; the seat is only an input source
		part.HeadsUpDisplay = false
		part.MaxSpeed = 0
		part.Torque = 0
		part.TurnSpeed = 0
	end
	part:SetAttribute("Kind", def.Module)
	for key, value in def.Attributes or {} do
		part:SetAttribute(key, value)
	end
	part:SetAttribute("ItemId", itemId)
	-- a mesh replaces the box's look, so details (which are shaped around the box) are skipped for it
	if not applyModel(part, itemId) then
		applyDetails(part, Details.Items[itemId])
		if Details.HideBox[itemId] then
			part.Transparency = 1 -- the ghost is built earlier and keeps showing the box
		end
	end
	return part
end

return ModuleFactory