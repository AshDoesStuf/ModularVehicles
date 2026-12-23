--[[
	Doors
	Door modules are joints (see Hinges) that the server opens and closes from a ProximityPrompt on
	the moving panel. The server owns the target, so a door stays as it was left after the driver gets
	out. Building closes every door.

	Base attributes: Open (state), OpenAngle (swing door, degrees), OpenTravel (sliding door, studs),
	OwnerOnly.
]]

local Doors = {}

local function parts(base: BasePart): (Constraint?, BasePart?)
	local joint = base:FindFirstChild("Joint") :: any
	local attachment = joint and joint.Attachment1
	return joint, attachment and attachment.Parent
end

-- Puts the constraint and the prompt in line with the base's attributes
function Doors.apply(base: BasePart)
	local joint, head = parts(base)
	if not joint or not head then
		return
	end
	local open = base:GetAttribute("Open") == true
	if joint:IsA("HingeConstraint") then
		joint.TargetAngle = if open then base:GetAttribute("OpenAngle") or 100 else 0
	elseif joint:IsA("PrismaticConstraint") then
		joint.TargetPosition = if open then base:GetAttribute("OpenTravel") or 4 else 0
	end
	local prompt = head:FindFirstChild("DoorPrompt")
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.ActionText = if open then "Close" else "Open"
		prompt.ObjectText = if base:GetAttribute("OwnerOnly") then "Door (owner only)" else "Door"
	end
end

function Doors.attach(vehicle: Model, base: BasePart, head: BasePart)
	base:SetAttribute("Open", false)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DoorPrompt"
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Enabled = not vehicle:GetAttribute("Building") -- off while building
	prompt.Parent = head

	prompt.Triggered:Connect(function(player)
		-- looked up each time: a split build moves parts into another model
		local vehicle = head.Parent
		if not vehicle or vehicle:GetAttribute("Building") then
			return
		end
		if base:GetAttribute("OwnerOnly") and vehicle:GetAttribute("OwnerId") ~= player.UserId then
			return
		end
		base:SetAttribute("Open", not base:GetAttribute("Open"))
		Doors.apply(base)
	end)
	Doors.apply(base)
end

-- Building starts (false) or ends (true)
function Doors.setUsable(base: BasePart, usable: boolean)
	local _, head = parts(base)
	local prompt = head and head:FindFirstChild("DoorPrompt")
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Enabled = usable
	end
	if not usable then
		base:SetAttribute("Open", false)
		Doors.apply(base)
	end
end

return Doors
