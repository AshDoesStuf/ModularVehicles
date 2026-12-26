-- Road: a road saved in the place. Its settings are attributes on the model and its waypoints are parts.

local CollectionService = game:GetService("CollectionService")

local Earthworks = require(script.Parent.Earthworks)
local Ground = require(script.Parent.Ground)
local Mesh = require(script.Parent.Mesh)
local Path = require(script.Parent.Path)

local Road = {}

local RoadTag = "road" -- Config.Tags.Road
local Marker = Color3.fromRGB(255, 170, 40)
local FixedMarker = Color3.fromRGB(70, 180, 255)

Road.Styles = {
	Asphalt = { material = Enum.Material.Asphalt, color = Color3.fromRGB(62, 62, 66), grip = true, lines = true, curbs = false },
	Race = { material = Enum.Material.Asphalt, color = Color3.fromRGB(48, 48, 52), grip = true, lines = false, curbs = true },
	Cobble = { material = Enum.Material.Cobblestone, color = Color3.fromRGB(125, 118, 108), grip = true, lines = false, curbs = false },
	Dirt = { material = Enum.Material.Ground, color = Color3.fromRGB(122, 92, 62), grip = false, lines = false, curbs = false },
}
Road.StyleNames = { "Asphalt", "Race", "Cobble", "Dirt" }

-- attribute name -> default, allowed range
Road.Numbers = {
	{ name = "Width", label = "Width", default = 24, min = 6, max = 80 },
	{ name = "Smoothing", label = "Smoothing (studs)", default = 32, min = 0, max = 200 },
	{ name = "MaxSlope", label = "Max slope % (0 = any)", default = 20, min = 0, max = 100 },
	{ name = "Banking", label = "Corner banking (degrees)", default = 6, min = 0, max = 30 },
	{ name = "BridgeHeight", label = "Bridge above gap of", default = 10, min = 4, max = 100 },
}
local Flags = { Loop = false, Sculpt = true, Rails = true }
local Fixed = { Spacing = 6, Lift = 0.5, Thickness = 2, Clearance = 16 }

function Road.folder(create: boolean): Folder?
	local folder = workspace:FindFirstChild("Roads")
	if not folder and create then
		folder = Instance.new("Folder")
		folder.Name = "Roads"
		folder.Parent = workspace
	end
	return folder :: Folder?
end

function Road.new(): Model
	local folder = Road.folder(true) :: Folder
	local i = 1
	while folder:FindFirstChild(`Road{i}`) do
		i += 1
	end
	local road = Instance.new("Model")
	road.Name = `Road{i}`
	road:SetAttribute("Style", "Asphalt")
	for _, number in Road.Numbers do
		road:SetAttribute(number.name, number.default)
	end
	for name, value in Flags do
		road:SetAttribute(name, value)
	end
	local points = Instance.new("Folder")
	points.Name = "Waypoints"
	points.Parent = road
	road.Parent = folder
	return road
end

-- the road an instance belongs to, if any
function Road.of(instance: Instance?): Model?
	local folder = Road.folder(false)
	while instance and folder do
		if instance.Parent == folder and instance:IsA("Model") then
			return instance
		end
		instance = instance.Parent
	end
	return nil
end

function Road.waypoints(road: Model): { BasePart }
	local out = {}
	local folder = road:FindFirstChild("Waypoints")
	if folder then
		for _, child in folder:GetChildren() do
			if child:IsA("BasePart") then
				table.insert(out, child)
			end
		end
	end
	table.sort(out, function(a, b)
		return (a:GetAttribute("Order") or 0) < (b:GetAttribute("Order") or 0)
	end)
	return out
end

function Road.color(marker: BasePart)
	marker.Color = if marker:GetAttribute("Fixed") then FixedMarker else Marker
end

function Road.addWaypoint(road: Model, position: Vector3, order: number?): BasePart
	local existing = Road.waypoints(road)
	local last = existing[#existing]
	local marker = Instance.new("Part")
	marker.Name = "Waypoint"
	marker.Shape = Enum.PartType.Ball
	marker.Size = Vector3.one * 4
	marker.Anchored = true
	marker.CanCollide = false
	marker.CanTouch = false
	marker.CastShadow = false
	marker.Material = Enum.Material.Neon
	marker.Position = position
	marker:SetAttribute("Order", order or (if last then last:GetAttribute("Order") + 1 else 1))
	Road.color(marker)
	marker.Parent = road:FindFirstChild("Waypoints")
	return marker
end

-- markers are only there while the panel is open
function Road.showMarkers(shown: boolean)
	local folder = Road.folder(false)
	if not folder then
		return
	end
	for _, road in folder:GetChildren() do
		if road:IsA("Model") then
			for _, marker in Road.waypoints(road) do
				marker.Transparency = if shown then 0 else 1
				marker.CanQuery = shown
			end
		end
	end
end

local function get(road: Model, name: string)
	local value = road:GetAttribute(name)
	if value ~= nil then
		return value
	end
	return Flags[name]
end

local function number(road: Model, name: string): number
	for _, info in Road.Numbers do
		if info.name == name then
			return math.clamp(road:GetAttribute(name) or info.default, info.min, info.max)
		end
	end
	error(`no setting {name}`)
end

function Road.path(road: Model): ({ Path.Sample }, boolean, number)
	local points = {}
	for _, marker in Road.waypoints(road) do
		local width = marker:GetAttribute("Width")
		table.insert(points, {
			position = marker.Position,
			fixed = marker:GetAttribute("Fixed") == true,
			width = if width and width > 0 then width else nil,
		})
	end
	local surface = Ground.lookups(Road.folder(false))
	return Path.build(points, {
		width = number(road, "Width"),
		spacing = Fixed.Spacing,
		loop = get(road, "Loop"),
		lift = Fixed.Lift,
		smoothing = number(road, "Smoothing"),
		maxSlope = number(road, "MaxSlope"),
		banking = number(road, "Banking"),
		bridgeHeight = number(road, "BridgeHeight"),
		sculpt = get(road, "Sculpt"),
	}, surface)
end

local function clear(road: Model)
	for _, name in { "Surface", "Markings", "Rails", "Pillars" } do
		local old = road:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	CollectionService:RemoveTag(road, RoadTag)
end

-- put the terrain back and take the parts away; the waypoints stay
function Road.unbuild(road: Model)
	clear(road)
	Earthworks.restore(road)
end

-- returns a message for the panel
function Road.build(road: Model): string
	Road.unbuild(road) -- so the path is worked out on the ground as it was
	local samples, loop, tight = Road.path(road)
	if #samples < 2 then
		return "Place at least two waypoints."
	end
	local surface, bed = Ground.lookups(Road.folder(false))
	if get(road, "Sculpt") then
		Earthworks.shape(road, samples, loop, { thickness = Fixed.Thickness, clearance = Fixed.Clearance })
	end
	local style = Road.Styles[road:GetAttribute("Style")] or Road.Styles.Asphalt
	-- rails look at the ground as sculpted, pillars at the bed under any water
	Mesh.build(road, samples, loop, style, {
		thickness = Fixed.Thickness,
		rails = get(road, "Rails"),
		bridgeHeight = number(road, "BridgeHeight"),
	}, surface, bed)
	if style.grip then
		CollectionService:AddTag(road, RoadTag)
	end
	local length = samples[#samples].distance
	local message = `Built {road.Name}: {math.round(length)} studs.`
	if tight > 0 then
		message ..= " Some corners are tighter than the road is wide: spread those waypoints out."
	end
	return message
end

return Road
