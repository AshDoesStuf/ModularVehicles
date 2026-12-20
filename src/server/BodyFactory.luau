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
function BodyFactory.create(owner: Player, bodyId: string, cframe: CFrame, options: { seat: boolean?, name: string? }?): Model
	local def = Catalog.Bodies[bodyId]
	local withSeat = options == nil or options.seat ~= false

	local model = Instance.new("Model")
	model.Name = if options and options.name then options.name else `{owner.Name} Vehicle`

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = def.Size
	body.Color = def.Color
	body.Material = Enum.Material.SmoothPlastic
	body.TopSurface = Enum.SurfaceType.Smooth
	body.BottomSurface = Enum.SurfaceType.Smooth
	body.CustomPhysicalProperties = physics()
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
		createSeat(model, body, def.Size)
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

return BodyFactory