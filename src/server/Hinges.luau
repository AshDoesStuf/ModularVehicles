--[[
	Hinges
	The server side of every joint module: hinge, motor, pivot, piston, slider and strut.

	A joint is two parts: the BASE (Kind = the module, the thing the player places) and a HEAD
	(Kind "hingehead") that the server creates next to it, joined by a constraint named "Joint". The
	head is its own physics assembly, so everything welded to it moves with it.

	The Catalog entry says what to build:
	  Head   { Shape?, Size, Offset, Color }  the head, and where it sits relative to the base at rest
	  Joint  { Type, Actuator, Axis }
	           Type      "Hinge" (turns) | "Prismatic" (slides)
	                     | "Cylindrical" (slides and turns about the same axis)
	           Actuator  "Servo"  holds a target set from the keys (hinge, piston)
	                     "Motor"  spins at a speed set from the keys (motor)
	                     "Brake"  nothing drives it; `Friction` on the base is how hard it resists
	                     "Spring" nothing drives it; a SpringConstraint ("Spring" on the base) pushes the
	                              head back out and it compresses by up to `Stroke` studs (strut). The spring
	                              is sized for the weight it carries every time building ends (tuneStruts).
	           Axis      "X" | "Y": which axis of the base it turns / slides along

	Parts are sorted into GROUPS by the `Group` attribute: 0 is the main body, and every head starts
	a group of its own (its Group is its Uid). A new part joins the group of the part it was built
	on, and is only ever welded to parts of that group (see Assembly.weldToTouching), which is what
	keeps the two halves of a joint from being welded solid.

	While building, the whole vehicle is anchored and every head sits at its rest pose, so the build
	grid and the placement maths never see a moved arm.

	Head attributes:  Kind = "hingehead", Group = Uid, Rest = CFrame relative to the base.
	Head children:    "Base" ObjectValue -> the base part.
	Base children:    the "Joint" constraint (Attachment1 is on the head).
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local LoadShare = require(Shared.LoadShare)
local ModuleFactory = require(Shared.ModuleFactory)

local Doors = require(script.Parent.Doors)

local Hinges = {}

-- Does this catalog item come with a moving head?
function Hinges.isJoint(itemId: string): boolean
	local def = Catalog.Items[itemId]
	return def ~= nil and def.Joint ~= nil
end

-- The head that belongs to a base (nil if it has none)
function Hinges.headOf(base: BasePart): BasePart?
	local constraint = base:FindFirstChild("Joint")
	local attachment = constraint
		and (
			constraint:IsA("HingeConstraint")
			or constraint:IsA("PrismaticConstraint")
			or constraint:IsA("CylindricalConstraint")
		)
		and constraint.Attachment1
	local head = attachment and attachment.Parent
	if head and head:IsA("BasePart") then
		return head
	end
	return nil
end

-- The base a head belongs to (nil if it can't be found)
function Hinges.baseOf(head: BasePart): BasePart?
	local link = head:FindFirstChild("Base")
	local base = link and link:IsA("ObjectValue") and link.Value
	if base and base:IsA("BasePart") then
		return base
	end
	return nil
end

-- Limits come from the base's MinAngle / MaxAngle attributes (degrees). They always straddle 0 (see
-- Properties), so setting the lower one and then the upper one can never put them the wrong way round.
local function applyAngleLimits(constraint: HingeConstraint, base: BasePart)
	local min, max = base:GetAttribute("MinAngle"), base:GetAttribute("MaxAngle")
	if min and max then
		-- a full circle has no end stops: the servo then takes the short way across +-180
		constraint.LimitsEnabled = max - min < 360
		constraint.LowerAngle = min
		constraint.UpperAngle = max
	end
end

-- Same for the sliding joints: MinTravel / MaxTravel, in studs
local function applyTravelLimits(constraint: PrismaticConstraint | CylindricalConstraint, base: BasePart)
	local min, max = base:GetAttribute("MinTravel"), base:GetAttribute("MaxTravel")
	if min and max then
		constraint.LimitsEnabled = true
		constraint.LowerLimit = min
		constraint.UpperLimit = max
	end
end

-- A strut's head rests fully extended (0) and compresses by up to the base's Stroke studs
local function applyStrutLimits(constraint: PrismaticConstraint, base: BasePart)
	local stroke = base:GetAttribute("Stroke") or 2
	constraint.LimitsEnabled = true
	constraint.LowerLimit = -stroke
	constraint.UpperLimit = 0
end

-- Sets up a HingeConstraint the way its Actuator says
local function configureHinge(constraint: HingeConstraint, joint, base: BasePart)
	local tuning = Config.Joints
	if joint.Actuator == "Servo" then
		constraint.ActuatorType = Enum.ActuatorType.Servo
		constraint.ServoMaxTorque = tuning.HingeTorque
		constraint.AngularSpeed = math.rad(tuning.HingeSpeed)
		constraint.TargetAngle = 0
	else
		-- a motor and a brake are both a motor: one turns, the other holds still with a weak grip
		constraint.ActuatorType = Enum.ActuatorType.Motor
		constraint.MotorMaxTorque = if joint.Actuator == "Brake" then base:GetAttribute("Friction") or 4000 else tuning.MotorTorque
		constraint.MotorMaxAcceleration = tuning.MotorAccel
		constraint.AngularVelocity = 0
	end
	applyAngleLimits(constraint, base)
end

-- Sets up a PrismaticConstraint the way its Actuator says
local function configurePrismatic(constraint: PrismaticConstraint, joint, base: BasePart)
	local tuning = Config.Joints
	if joint.Actuator == "Spring" then
		-- free to slide: the spring (see addSpring) is what pushes the head back out
		constraint.ActuatorType = Enum.ActuatorType.None
		applyStrutLimits(constraint, base)
		return
	elseif joint.Actuator == "Servo" then
		constraint.ActuatorType = Enum.ActuatorType.Servo
		constraint.ServoMaxForce = tuning.PistonForce
		constraint.Speed = tuning.PistonSpeed
		constraint.TargetPosition = 0
	else
		constraint.ActuatorType = Enum.ActuatorType.Motor
		constraint.MotorMaxForce = if joint.Actuator == "Brake" then base:GetAttribute("Friction") or 800 else tuning.PistonForce
		constraint.MotorMaxAcceleration = tuning.MotorAccel
		constraint.Velocity = 0
	end
	applyTravelLimits(constraint, base)
end

-- Sets up a CylindricalConstraint: it slides like a Prismatic one (a servo, so it holds its length) and
-- its head is also free to turn about the sliding axis, driven by a motor that Behaviors/Piston sets
-- to match how fast the piston is moving. It starts at rest.
local function configureCylindrical(constraint: CylindricalConstraint, joint, base: BasePart)
	local tuning = Config.Joints
	constraint.ActuatorType = Enum.ActuatorType.Servo
	constraint.ServoMaxForce = tuning.PistonForce
	constraint.Speed = tuning.PistonSpeed
	constraint.TargetPosition = 0
	constraint.AngularActuatorType = Enum.ActuatorType.Motor
	constraint.MotorMaxTorque = tuning.PistonSpinTorque
	constraint.MotorMaxAngularAcceleration = tuning.PistonSpinAccel
	constraint.AngularVelocity = 0
	applyTravelLimits(constraint, base)
end

-- The spring of a strut: a SpringConstraint along the sliding axis. Its base end sits `SpringLength` studs
-- back from the head along the axis and its head end at the head's centre, so it is relaxed with the head
-- fully extended and pushes the head out as it compresses. Both ends are on the sliding line, so it never
-- twists anything. Its stiffness is set when building ends (tuneStruts).
local function addSpring(base: BasePart, head: BasePart, spec, axisFrame: CFrame)
	local length = Config.Strut.SpringLength
	local direction = axisFrame.RightVector -- the sliding axis, in the base's space

	local baseEnd = Instance.new("Attachment")
	baseEnd.Name = "SpringBase"
	baseEnd.CFrame = CFrame.new(spec.Offset.Position - direction * length)
	baseEnd.Parent = base

	local headEnd = Instance.new("Attachment")
	headEnd.Name = "SpringHead"
	headEnd.CFrame = spec.Offset:Inverse() * CFrame.new(spec.Offset.Position)
	headEnd.Parent = head

	local spring = Instance.new("SpringConstraint")
	spring.Name = "Spring"
	spring.Attachment0 = baseEnd
	spring.Attachment1 = headEnd
	spring.FreeLength = length
	spring.Stiffness = Config.Strut.DefaultStiffness
	spring.Damping = Config.Strut.DefaultDamping
	spring.LimitsEnabled = false
	spring.Visible = false
	spring.Parent = base
end

-- Creates the head for a freshly placed base and joins them. `uid` is the head's vehicle Uid.
function Hinges.create(vehicle: Model, base: BasePart, uid: number): BasePart
	local def = Catalog.Items[base:GetAttribute("ItemId")]
	local spec, joint = def.Head, def.Joint

	local head = Instance.new("Part")
	head.Name = "JointHead"
	if spec.Shape then
		head.Shape = spec.Shape
	end
	head.Size = spec.Size
	head.Color = spec.Color
	head.Material = Enum.Material.Metal
	head.TopSurface = Enum.SurfaceType.Smooth
	head.BottomSurface = Enum.SurfaceType.Smooth
	head.CustomPhysicalProperties = PhysicalProperties.new(Config.Build.Density, 0.3, 0.2)
	head.CollisionGroup = Config.Collision.Arm
	head.CFrame = base.CFrame * spec.Offset
	head.Anchored = true -- parts are only ever placed while building, and then everything is anchored

	head:SetAttribute("Kind", "hingehead")
	head:SetAttribute("Uid", uid)
	head:SetAttribute("Group", uid)
	head:SetAttribute("Rest", spec.Offset)
	ModuleFactory.decorateHead(head, base:GetAttribute("ItemId"))

	local link = Instance.new("ObjectValue")
	link.Name = "Base"
	link.Value = base
	link.Parent = head

	-- Both attachments sit at the pivot (the head's centre) with the same orientation, so the joint
	-- starts at rest. Constraints turn / slide along their attachments' X axis; for an "Y" joint
	-- that axis is tipped to point out of the base.
	local axisFrame = if joint.Axis == "Y" then CFrame.Angles(0, 0, math.pi / 2) else CFrame.new()
	local pivot = CFrame.new(spec.Pivot or spec.Offset.Position) * axisFrame

	local baseAttachment = Instance.new("Attachment")
	baseAttachment.Name = "JointBase"
	baseAttachment.CFrame = pivot
	baseAttachment.Parent = base

	local headAttachment = Instance.new("Attachment")
	headAttachment.Name = "JointHead"
	headAttachment.CFrame = spec.Offset:Inverse() * pivot
	headAttachment.Parent = head

	local constraint
	if joint.Type == "Prismatic" then
		constraint = Instance.new("PrismaticConstraint")
		configurePrismatic(constraint, joint, base)
	elseif joint.Type == "Cylindrical" then
		constraint = Instance.new("CylindricalConstraint")
		configureCylindrical(constraint, joint, base)
	else
		constraint = Instance.new("HingeConstraint")
		configureHinge(constraint, joint, base)
	end
	constraint.Name = "Joint"
	constraint.Attachment0 = baseAttachment
	constraint.Attachment1 = headAttachment
	constraint.Restitution = 0
	constraint.Visible = false
	constraint.Parent = base

	if joint.Actuator == "Spring" then
		addSpring(base, head, spec, axisFrame)
	end

	if def.Module == "door" then
		Doors.attach(vehicle, base, head)
	end

	head.Parent = vehicle
	CollectionService:AddTag(head, Config.Tags.Module)
	return head
end

-- Re-reads the numbers on a joint's base that its constraint was built from (limits, and the friction of a
-- free joint), so a change made after it was placed takes effect. Nothing else about the joint is touched.
function Hinges.refresh(base: BasePart)
	local def = Catalog.Items[base:GetAttribute("ItemId")]
	local constraint = base:FindFirstChild("Joint")
	if not def or not def.Joint or not constraint then
		return
	end
	local brake = def.Joint.Actuator == "Brake"
	if constraint:IsA("HingeConstraint") then
		if brake then
			constraint.MotorMaxTorque = base:GetAttribute("Friction") or 4000
		end
		applyAngleLimits(constraint, base)
	elseif constraint:IsA("PrismaticConstraint") then
		if def.Joint.Actuator == "Spring" then
			applyStrutLimits(constraint, base) -- the spring itself is re-sized when building ends
			return
		end
		if brake then
			constraint.MotorMaxForce = base:GetAttribute("Friction") or 800
		end
		applyTravelLimits(constraint, base)
	elseif constraint:IsA("CylindricalConstraint") then
		applyTravelLimits(constraint, base)
	end
	if def.Module == "door" then
		Doors.apply(base)
	end
end

-- Every head of the vehicle, parents before the heads built on them
local function heads(vehicle: Model): { BasePart }
	local list = {}
	for _, child in vehicle:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("Kind") == "hingehead" then
			table.insert(list, child)
		end
	end
	table.sort(list, function(a, b)
		return a:GetAttribute("Uid") < b:GetAttribute("Uid")
	end)
	return list
end

-- Building starts: every arm goes back to angle 0 and is anchored (the body already is)
function Hinges.freeze(vehicle: Model)
	for _, head in heads(vehicle) do
		local base = Hinges.baseOf(head)
		if base then
			-- setting the head's CFrame carries everything welded to it
			head.CFrame = base.CFrame * head:GetAttribute("Rest")
		end
		head.Anchored = true
		if base and base:GetAttribute("Kind") == "door" then
			Doors.setUsable(base, false)
		end
	end
end

-- Sizes every strut's spring for the weight it carries. A strut shares the vehicle's weight with the other
-- struts and the wheels fixed to the body by the lever rule (the one closer to the centre of mass carries
-- more), the same rule Behaviors/Wheel uses for its raycast springs. Its spring is then made so that share
-- squeezes it by `Sag` of its travel. Wheels on other arms are not counted, and the whole vehicle counts
-- as sprung weight. Runs while the arms are at rest, i.e. when building ends.
local function tuneStruts(vehicle: Model)
	local body = vehicle.PrimaryPart
	if not body then
		return
	end

	local struts, supports = {}, {}
	local total, moment = 0, Vector3.zero
	for _, part in vehicle:GetDescendants() do
		if part:IsA("BasePart") then
			if not part.Massless then
				local mass = part:GetMass()
				total += mass
				moment += part.Position * mass
			end
			local kind = part:GetAttribute("Kind")
			if kind == "strut" then
				local spring = part:FindFirstChild("Spring")
				if spring and spring:IsA("SpringConstraint") then
					table.insert(struts, { part = part, spring = spring })
					table.insert(supports, part)
				end
			elseif kind == "wheel" and (part:GetAttribute("Group") or 0) == 0 then
				table.insert(supports, part)
			end
		end
	end
	if #struts == 0 or total <= 0 then
		return
	end

	local cf = body.CFrame
	local centre = cf:PointToObjectSpace(moment / total)
	local offsets = {}
	for _, support in supports do
		local offset = cf:PointToObjectSpace(support.Position) - centre
		table.insert(offsets, { x = offset.X, z = offset.Z })
	end
	local shares = {}
	for i, share in LoadShare.solve(offsets) do
		shares[supports[i]] = share
	end

	local gravity = workspace.Gravity
	for _, entry in struts do
		local base, spring = entry.part, entry.spring
		local stroke = base:GetAttribute("Stroke") or 2
		local sag = base:GetAttribute("Sag") or 0.5
		local ratio = base:GetAttribute("DampingRatio") or Config.Drive.DampingRatio
		local mass = total * shares[base]
		local stiffness = mass * gravity / math.max(stroke * sag, 0.05)
		spring.FreeLength = Config.Strut.SpringLength
		spring.Stiffness = stiffness
		spring.Damping = 2 * ratio * math.sqrt(stiffness * mass)
	end
end

-- Building ends: size the struts, then let the arms go, so the servos take over
function Hinges.release(vehicle: Model)
	tuneStruts(vehicle)
	for _, head in heads(vehicle) do
		head.Anchored = false
		local base = Hinges.baseOf(head)
		if base and base:GetAttribute("Kind") == "door" then
			Doors.setUsable(base, true)
		end
	end
end

return Hinges
