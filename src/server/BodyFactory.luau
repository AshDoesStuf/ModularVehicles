--[[
	BodyFactory
	Creates the empty vehicle: a Model holding the body, a driver seat (optional) and the constraints
	the client uses to fly it. Everything else gets welded on later by BuildService.

	The body is the vehicle's core: the one part everything else is built outwards from, and the
	origin of the build grid.

	Bookkeeping attributes (read by the shared modules):
	  Uid   unique id of a part inside its vehicle (body = 0, seat = 1)
	  Kind  what the part is ("body", "seat", "block", "wheel", ...)
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Catalog = require(Shared.Catalog)
local Materials = require(Shared.Materials)

local BodyFactory = {}

local function physics()
	return PhysicalProperties.new(Config.Build.Density, 0.3, 0.2)
end

local function createSeat(model: Model, body: BasePart, bodySize: Vector3)
	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriverSeat"
	seat.Size = Vector3.new(2, 0.8, 2)
	seat.CFrame = body.CFrame * CFrame.new(0, bodySize.Y / 2 + 0.4, 0)
	seat.Color = Color3.fromRGB(40, 40, 46)
	seat.Material = Enum.Material.Fabric
	seat.CustomPhysicalProperties = physics()
	seat.HeadsUpDisplay = false
	-- we drive the vehicle ourselves; the seat is only an input source
	seat.MaxSpeed = 0
	seat.Torque = 0
	seat.TurnSpeed = 0
	seat.CollisionGroup = Config.Collision.Body
	seat:SetAttribute("Kind", "seat")
	seat:SetAttribute("Uid", 1)
	seat.Parent = model

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = seat
	weld.Part1 = body
	weld.Parent = seat
	return seat
end

-- options.seat      false builds the vehicle without a driver seat (it is driven by remote control)
-- options.name      the Model's name
-- options.size      free building: the block's size along the vehicle's axes (default: the item's)
-- options.material  free building: what the block is made of (see Materials)
function BodyFactory.create(
	owner: Player,
	bodyId: string,
	cframe: CFrame,
	options: { seat: boolean?, name: string?, size: Vector3?, material: string?, paint: string? }?
): Model
	local def = Catalog.bodyDef(bodyId)
	local size = options and options.size or def.Size
	local withSeat = options == nil or options.seat ~= false

	local model = Instance.new("Model")
	model.Name = if options and options.name then options.name else `{owner.Name} Vehicle`

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = size
	body.Color = def.Color
	body.Material = Enum.Material.SmoothPlastic
	body.TopSurface = Enum.SurfaceType.Smooth
	body.BottomSurface = Enum.SurfaceType.Smooth
	body.CustomPhysicalProperties = physics()
	if def.Module == "block" then
		body:SetAttribute("Paint", Materials.sanitizePaint(options and options.paint))
		Materials.apply(body, def, options and options.material)
	end
	body.CFrame = cframe
	body.CollisionGroup = Config.Collision.Body
	body.Anchored = true -- stays put while the player builds
	body:SetAttribute("Kind", "body")
	body:SetAttribute("Uid", 0)
	body.Parent = model
	model.PrimaryPart = body

	local rootAttachment = Instance.new("Attachment")
	rootAttachment.Name = "RootAttachment"
	rootAttachment.Parent = body

	-- the client sets this every frame to steer a plane (pitch / yaw / roll)
	local torque = Instance.new("Torque")
	torque.Name = "FlightTorque"
	torque.Attachment0 = rootAttachment
	torque.RelativeTo = Enum.ActuatorRelativeTo.World
	torque.Torque = Vector3.zero
	torque.Parent = body

	if withSeat then
		createSeat(model, body, size)
	end

	model:SetAttribute("OwnerId", owner.UserId)
	model:SetAttribute("BodyId", bodyId)
	model:SetAttribute("HasSeat", withSeat)
	model:SetAttribute("Drivetrain", Config.Build.DefaultDrivetrain)
	model:SetAttribute("Building", true)
	model:SetAttribute("NextUid", 2)
	CollectionService:AddTag(model, Config.Tags.Vehicle)
	return model
end

-- A free build: an empty model whose PrimaryPart is only the grid's frame (see Structure).
-- `box` is the size of the first part, which is what the grid lines up with.
function BodyFactory.createVirtual(owner: Player, cframe: CFrame, box: Vector3, name: string): Model
	local model = Instance.new("Model")
	model.Name = name

	local origin = Instance.new("Part")
	origin.Name = "Origin"
	origin.Size = Vector3.one * 0.05
	origin.CFrame = cframe
	origin.Transparency = 1
	origin.CanCollide = false
	origin.CanQuery = false
	origin.CanTouch = false
	origin.CastShadow = false
	origin.Massless = true
	origin.Anchored = true
	origin.CollisionGroup = Config.Collision.Body
	origin:SetAttribute("Kind", "body")
	origin:SetAttribute("Uid", 0)
	origin:SetAttribute("GridBox", box)
	origin.Parent = model
	model.PrimaryPart = origin

	local attachment = Instance.new("Attachment")
	attachment.Name = "RootAttachment"
	attachment.Parent = origin

	local torque = Instance.new("Torque")
	torque.Name = "FlightTorque"
	torque.Attachment0 = attachment
	torque.RelativeTo = Enum.ActuatorRelativeTo.World
	torque.Torque = Vector3.zero
	torque.Parent = origin

	model:SetAttribute("Virtual", true)
	model:SetAttribute("OwnerId", owner.UserId)
	model:SetAttribute("BodyId", "free")
	model:SetAttribute("HasSeat", false)
	model:SetAttribute("Drivetrain", Config.Build.DefaultDrivetrain)
	model:SetAttribute("Building", true)
	model:SetAttribute("NextUid", 2)
	CollectionService:AddTag(model, Config.Tags.Vehicle)
	return model
end

return BodyFactory