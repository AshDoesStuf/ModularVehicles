--[[
	PistonVisuals
	Cosmetic and client-side: draws a two-stage cylinder between each nearby piston's base and its
	head, growing and shrinking with it. Nothing here touches physics.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)

local PistonVisuals = {}

local DRAW_DISTANCE = 250 -- further than this no cylinder is drawn
local SLEEVE_DIAMETER = 1.4
local ROD_DIAMETER = 0.9
local SLEEVE_SHARE = 0.5 -- the sleeve follows the head up to this fraction of MaxTravel, then only the rod goes on
local MIN_LENGTH = 0.05 -- shorter than this (retracted) and nothing is shown

local entries = {}
local folder: Folder?

local function cylinder(color: Color3): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	part.Color = color
	part.Material = Enum.Material.Metal
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = folder
	return part
end

local function build(base: BasePart)
	if not folder then
		local new = Instance.new("Folder")
		new.Name = "VehiclePistonVisuals"
		new.Parent = workspace
		folder = new
	end
	local entry = {
		sleeve = cylinder(base.Color),
		rod = cylinder(Color3.fromRGB(200, 204, 210)),
	}
	entries[base] = entry
	return entry
end

local function remove(base: BasePart)
	local entry = entries[base]
	if entry then
		entry.sleeve:Destroy()
		entry.rod:Destroy()
		entries[base] = nil
	end
end

-- The head this piston is still joined to (nil once it has broken off)
local function headOf(vehicle: Instance, base: BasePart): BasePart?
	local joint = base:FindFirstChild("Joint")
	if not joint or not joint:IsA("Constraint") then
		return nil
	end
	local attachment = joint.Attachment1
	local head = attachment and attachment.Parent
	if head and head:IsA("BasePart") and head.Parent == vehicle then
		return head
	end
	return nil
end

-- One cylinder running `length` studs out of the base's top face
local function place(part: Part, base: BasePart, length: number, diameter: number, parts, frames)
	if length < MIN_LENGTH then
		part.Transparency = 1
		return
	end
	part.Transparency = 0
	part.Size = Vector3.new(length, diameter, diameter)
	local cf = base.CFrame
	local centre = cf.Position + cf.UpVector * (base.Size.Y / 2 + length / 2)
	-- a Roblox cylinder runs along its X axis
	table.insert(parts, part)
	table.insert(frames, CFrame.fromMatrix(centre, cf.UpVector, cf.RightVector))
end

local function update(base: BasePart, head: BasePart, entry, parts, frames)
	local height = base.CFrame:PointToObjectSpace(head.Position).Y
	local gap = height - (base.Size.Y + head.Size.Y) / 2
	local sleeve = math.min(gap, (base:GetAttribute("MaxTravel") or 6) * SLEEVE_SHARE)
	place(entry.sleeve, base, sleeve, SLEEVE_DIAMETER, parts, frames)
	place(entry.rod, base, gap, ROD_DIAMETER, parts, frames)
end

local function onRender()
	local camera = workspace.CurrentCamera
	local seen = {}
	local parts, frames = {}, {}
	for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
		local body = vehicle.PrimaryPart
		if not body or (body.Position - camera.CFrame.Position).Magnitude > DRAW_DISTANCE then
			continue
		end
		for _, child in vehicle:GetChildren() do
			if child:GetAttribute("Kind") == "piston" and child:IsA("BasePart") then
				local head = headOf(vehicle, child)
				if head then
					seen[child] = true
					update(child, head, entries[child] or build(child), parts, frames)
				end
			end
		end
	end
	for base in entries do
		if not seen[base] then
			remove(base)
		end
	end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

function PistonVisuals.init()
	RunService.RenderStepped:Connect(onRender)
end

return PistonVisuals
