--[[
	GridOverlay
	Draws the build grid on the face you are aiming at, so you can see where parts will snap. A window
	of lines around the cursor, clipped to the face, laid out exactly as Placement will snap (same
	origin, same cell size). Nothing is drawn while the grid is free.

	The lines are thin neon parts with queries off, so they never get in the way of the build raycast.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Grid = require(Shared.Grid)

local GridOverlay = {}

local HALF_WINDOW = 6 -- cells either side of the cursor that get lines
local THICKNESS = 0.04
local LIFT = 0.03 -- how far the lines float above the face, so they don't flicker against it
local LINE_COLOR = Color3.fromRGB(120, 200, 255)
local AXES = { "X", "Y", "Z" }

local folder: Folder?
local pool: { Part } = {}
local used = 0

local function getFolder(): Folder
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "VehicleGrid"
		folder.Parent = workspace
	end
	return folder
end

local function takeLine(): Part
	used += 1
	local line = pool[used]
	if not line then
		line = Instance.new("Part")
		line.Name = "GridLine"
		line.Anchored = true
		line.CanCollide = false
		line.CanQuery = false
		line.CanTouch = false
		line.CastShadow = false
		line.Material = Enum.Material.Neon
		line.Color = LINE_COLOR
		line.Transparency = 0.55
		pool[used] = line
	end
	line.Parent = getFolder()
	return line
end

local function releaseFrom(index: number)
	for i = index, #pool do
		if pool[i].Parent then
			pool[i].Parent = nil
		end
	end
end

function GridOverlay.hide()
	used = 0
	releaseFrom(1)
end

-- Draws the grid on the face of `host` that was hit at `hitPos` (with surface normal `hitNormal`)
function GridOverlay.show(vehicle: Model, host: BasePart, hitPos: Vector3, hitNormal: Vector3, snap: Grid.Snap)
	local body = vehicle.PrimaryPart
	if not body or snap.cell <= 0 then
		GridOverlay.hide()
		return
	end

	local core = body.CFrame
	local normalAxis, normal = Grid.dominant(core:VectorToObjectSpace(hitNormal))
	local relative = core:ToObjectSpace(host.CFrame)
	local faceCoordinate = relative.Position[normalAxis]
		+ normal[normalAxis] * Grid.reach(relative, host.Size, normalAxis)
		+ normal[normalAxis] * LIFT

	local origin = Grid.origin(core, body, host, snap)
	local centre, size = Grid.measure(core, host)
	local contact = core:PointToObjectSpace(hitPos)
	local cell = snap.cell
	local window = HALF_WINDOW * cell

	local across = {}
	for _, axis in AXES do
		if axis ~= normalAxis then
			table.insert(across, axis)
		end
	end

	used = 0
	for pair = 1, 2 do
		local u, v = across[pair], across[3 - pair]
		-- lines of constant u, running along v; both clipped to the face and to the window around the cursor
		local low = math.max(centre[u] - size[u] / 2, contact[u] - window)
		local high = math.min(centre[u] + size[u] / 2, contact[u] + window)
		local vLow = math.max(centre[v] - size[v] / 2, contact[v] - window)
		local vHigh = math.min(centre[v] + size[v] / 2, contact[v] + window)
		if vHigh > vLow then
			local first = math.ceil((low - origin[u]) / cell - 1e-3)
			local last = math.floor((high - origin[u]) / cell + 1e-3)
			for k = first, last do
				local position = Grid.with(Vector3.zero, normalAxis, faceCoordinate)
				position = Grid.with(position, u, origin[u] + k * cell)
				position = Grid.with(position, v, (vLow + vHigh) / 2)
				local lineSize = Grid.with(Grid.with(Vector3.one * THICKNESS, v, vHigh - vLow), u, THICKNESS)
				local line = takeLine()
				line.Size = lineSize
				line.CFrame = core * CFrame.new(position)
			end
		end
	end
	releaseFrom(used + 1)
end

return GridOverlay
