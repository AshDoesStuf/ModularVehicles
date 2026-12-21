--[[
	ModuleSetup
	Runs once for every part that gets attached to a vehicle.

	Wheels, wings and propellers all push the vehicle with a VectorForce, so the server creates
	that force (plus its attachment) up front. The driver's client later just writes the Force
	value each frame; the server never has to simulate anything.

	To give a new module type its own setup, add a case below.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Drivetrain = require(Shared.Drivetrain)

local ModuleSetup = {}

local FORCE_KINDS = { wheel = true, wing = true, propeller = true, jet = true, thruster = true, spoiler = true }
local function addForce(part: BasePart)
	local attachment = Instance.new("Attachment")
	attachment.Name = "ForceAttachment"
	attachment.Parent = part

	local force = Instance.new("VectorForce")
	force.Name = "Force"
	force.Attachment0 = attachment
	force.RelativeTo = Enum.ActuatorRelativeTo.World
	force.ApplyAtCenterOfMass = false
	force.Force = Vector3.zero
	force.Visible = false
	force.Parent = part
end

-- A part with Weightless set adds no mass to the vehicle: it still collides and is still welded, but
-- the physics engine counts it as massless. (Roblox ignores Massless on the part that is the root of
-- its assembly, so on a joint's head or a part that is attached to nothing it has no effect.)
function ModuleSetup.applyMass(part: BasePart)
	part.Massless = part:GetAttribute("Weightless") == true
end

function ModuleSetup.setup(vehicle: Model, part: BasePart)
	local kind = part:GetAttribute("Kind")
	ModuleSetup.applyMass(part) -- placed from the Catalog or restored from a blueprint, the attribute is in place by now
	if FORCE_KINDS[kind] then
		addForce(part)
	end
	if kind == "wheel" then
		Drivetrain.setupWheel(vehicle, part)
		Drivetrain.setupRollSign(vehicle, part)
	end
end

return ModuleSetup
