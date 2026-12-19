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

local FORCE_KINDS = { wheel = true, wing = true, propeller = true, jet = true, spoiler = true }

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

function ModuleSetup.setup(vehicle: Model, part: BasePart)
	local kind = part:GetAttribute("Kind")
	if FORCE_KINDS[kind] then
		addForce(part)
	end
	if kind == "wheel" then
		Drivetrain.setupWheel(vehicle, part)
		Drivetrain.setupRollSign(vehicle, part)
	end
end

return ModuleSetup
