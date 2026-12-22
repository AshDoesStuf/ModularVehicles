--[[
	TrackVisuals
	Cosmetic and client-side: hides each nearby track's box and draws road wheels and moving
	tread links in its place. Nothing here touches physics.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)

local TrackVisuals = {}

local DRAW_DISTANCE = 250 -- further than this the plain box is shown instead
local LINK_SPACING = 0.8
local THICKNESS = 0.3
local ROAD_WHEELS = 4

local entries = {}
local folder: Folder?

local function decoration(model: Model, size: Vector3, color: Color3, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Shape = shape or Enum.PartType.Block
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.Metal
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = model
	return part
end

local function build(track: BasePart)
	if not folder then
		local new = Instance.new("Folder")
		new.Name = "VehicleTrackVisuals"
		new.Parent = workspace
		folder = new
	end
	local model = Instance.new("Model")
	model.Parent = folder

	local size = track.Size
	local radius = (size.Y - THICKNESS) / 2 -- of the path the links follow
	local straight = math.max(size.Z - size.Y, 0)
	local length = 2 * straight + 2 * math.pi * radius
	local count = math.max(math.floor(length / LINK_SPACING), 8)

	local entry = { model = model, radius = radius, straight = straight, length = length, phase = 0, spin = 0, links = {}, wheels = {}, spokes = {} }
	for i = 1, count do
		entry.links[i] = decoration(model, Vector3.new(size.X, THICKNESS, length / count * 0.8), Color3.fromRGB(40, 40, 44))
	end
	local diameter = (radius - THICKNESS / 2) * 2
	for i = 1, ROAD_WHEELS do
		entry.wheels[i] = decoration(model, Vector3.new(size.X * 0.7, diameter, diameter), Color3.fromRGB(100, 106, 96), Enum.PartType.Cylinder)
		entry.spokes[i] = decoration(model, Vector3.new(size.X * 0.8, diameter * 0.75, 0.25), Color3.fromRGB(55, 58, 54))
	end
	entries[track] = entry
	return entry
end

local function remove(track: BasePart)
	local entry = entries[track]
	if entry then
		entry.model:Destroy()
		entries[track] = nil
		track.LocalTransparencyModifier = 0
	end
end

-- distance s round the loop -> position (along, height) and direction of travel
local function onLoop(s: number, straight: number, radius: number)
	local arc = math.pi * radius
	if s < straight then -- bottom run, front to rear
		return straight / 2 - s, -radius, -1, 0
	elseif s < straight + arc then -- round the rear
		local a = (s - straight) / radius
		return -straight / 2 - radius * math.sin(a), -radius * math.cos(a), -math.cos(a), math.sin(a)
	elseif s < 2 * straight + arc then -- top run, rear to front
		return -straight / 2 + (s - straight - arc), radius, 1, 0
	end
	local a = (s - 2 * straight - arc) / radius -- round the front
	return straight / 2 + radius * math.sin(a), radius * math.cos(a), math.cos(a), -math.sin(a)
end

local function update(body: BasePart, track: BasePart, entry, dt: number, parts, frames)
	track.LocalTransparencyModifier = 1
	local cf = track.CFrame
	local forward = cf.LookVector * (if cf.LookVector:Dot(body.CFrame.LookVector) < 0 then -1 else 1)
	local up = cf.UpVector * (if cf.UpVector:Dot(body.CFrame.UpVector) < 0 then -1 else 1)
	local right = forward:Cross(up)

	local speed = track:GetVelocityAtPosition(track.Position):Dot(forward)
	local radius = entry.radius
	entry.phase = (entry.phase + speed * dt) % entry.length
	entry.spin = (entry.spin + speed * dt / (radius - THICKNESS / 2)) % (2 * math.pi)

	for i, link in entry.links do
		local s = (entry.phase + (i - 1) * entry.length / #entry.links) % entry.length
		local along, height, dirAlong, dirUp = onLoop(s, entry.straight, radius)
		local direction = forward * dirAlong + up * dirUp
		table.insert(parts, link)
		table.insert(frames, CFrame.fromMatrix(cf.Position + forward * along + up * height, right, direction:Cross(right)))
	end

	for i, wheel in entry.wheels do
		local along = entry.straight * ((i - 1) / (ROAD_WHEELS - 1) - 0.5)
		local frame = CFrame.fromMatrix(cf.Position + forward * along, right, up) * CFrame.Angles(-entry.spin, 0, 0)
		table.insert(parts, wheel)
		table.insert(frames, frame)
		table.insert(parts, entry.spokes[i])
		table.insert(frames, frame)
	end
end

local function onRender(dt: number)
	local camera = workspace.CurrentCamera
	local seen = {}
	local parts, frames = {}, {}
	for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
		local body = vehicle.PrimaryPart
		if not body or (body.Position - camera.CFrame.Position).Magnitude > DRAW_DISTANCE then
			continue
		end
		for _, child in vehicle:GetChildren() do
			if child:GetAttribute("Kind") == "track" and child:IsA("BasePart") then
				seen[child] = true
				update(body, child, entries[child] or build(child), dt, parts, frames)
			end
		end
	end
	for track in entries do
		if not seen[track] then
			remove(track)
		end
	end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

function TrackVisuals.init()
	RunService.RenderStepped:Connect(onRender)
end

return TrackVisuals
