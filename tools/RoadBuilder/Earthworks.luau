-- Earthworks: cuts and fills smooth terrain to fit the road, keeping a copy of what was there.

local Path = require(script.Parent.Path)

local Earthworks = {}

local Cell = 4 -- terrain voxel size
local Tile = 16 -- voxels per side of a work tile
local Margin = 4 -- flat ground kept beyond each edge (one voxel)
local Slope = 0.7 -- rise per stud of the banks outside that
local MaxReach = 40 -- how far the banks may run
local MinRoof = 12 -- a tunnel needs this much hill over it, or it is opened up

export type Settings = {
	clearance: number,
	-- surface of another road at this column, so it is not buried
	otherAt: ((x: number, z: number) -> number?)?,
}
export type Segment = { a: Path.Sample, b: Path.Sample }

-- Nearest road to a column: distance from the centre line, surface height there, width and bridge flag.
function Earthworks.nearest(segments: { Segment }, x: number, z: number): (number, number, number, boolean)
	local best, height, width, bridge = math.huge, 0, 0, false
	for _, segment in segments do
		local a, b = segment.a, segment.b
		local ax, az = a.position.X, a.position.Z
		local dx, dz = b.position.X - ax, b.position.Z - az
		local lengthSquared = dx * dx + dz * dz
		local u = if lengthSquared > 0 then math.clamp(((x - ax) * dx + (z - az) * dz) / lengthSquared, 0, 1) else 0
		local px, pz = ax + dx * u, az + dz * u
		local distance = math.sqrt((x - px) ^ 2 + (z - pz) ^ 2)
		if distance < best then
			best = distance
			width = a.width + (b.width - a.width) * u
			local side = a.side:Lerp(b.side, u)
			local lateral = math.clamp((x - px) * side.X + (z - pz) * side.Z, -width / 2, width / 2)
			local bank = a.bank + (b.bank - a.bank) * u
			height = a.position.Y + (b.position.Y - a.position.Y) * u + lateral * math.tan(bank)
			bridge = a.bridge or b.bridge
		end
	end
	return best, height, width, bridge
end

-- New occupancy of one voxel, given the height the ground should be in its column and how far out it is.
function Earthworks.voxel(occupancy: number, bottom: number, target: number, out: number, clearance: number, fill: boolean): number
	-- cut: only up to the clearance, so a road deep inside a hill leaves a tunnel
	if bottom < target + clearance then
		occupancy = math.min(occupancy, math.clamp((target + out * Slope - bottom) / Cell, 0, 1))
	end
	if fill then
		occupancy = math.max(occupancy, math.clamp((target - out * Slope - bottom) / Cell, 0, 1))
	end
	return occupancy
end

-- work tiles the corridor touches, each with the segments near it and its height range
local function tiles(samples: { Path.Sample }, loop: boolean, clearance: number)
	local out = {}
	local size = Tile * Cell
	for i = 1, if loop then #samples else #samples - 1 do
		local a, b = samples[i], samples[i % #samples + 1]
		local reach = math.max(a.width, b.width) / 2 + Margin + MaxReach
		local low = math.min(a.position.Y, b.position.Y, a.ground or math.huge, b.ground or math.huge) - MaxReach
		local high = math.max(a.position.Y, b.position.Y, a.ground or -math.huge, b.ground or -math.huge) + clearance + MinRoof + a.width
		for tx = math.floor((math.min(a.position.X, b.position.X) - reach) / size), math.floor((math.max(a.position.X, b.position.X) + reach) / size) do
			for tz = math.floor((math.min(a.position.Z, b.position.Z) - reach) / size), math.floor((math.max(a.position.Z, b.position.Z) + reach) / size) do
				local key = `{tx},{tz}`
				local tile = out[key]
				if not tile then
					tile = { x = tx * Tile, z = tz * Tile, segments = {}, low = low, high = high }
					out[key] = tile
				end
				tile.low, tile.high = math.min(tile.low, low), math.max(tile.high, high)
				table.insert(tile.segments, { a = a, b = b })
			end
		end
	end
	return out
end

-- paste back the terrain saved by the last shape()
function Earthworks.restore(road: Instance)
	local backup = road:FindFirstChild("TerrainBackup")
	if not backup then
		return
	end
	for _, region in backup:GetChildren() do
		if region:IsA("TerrainRegion") then
			local c = region:GetAttribute("Corner")
			workspace.Terrain:PasteRegion(region, Vector3int16.new(c.X, c.Y, c.Z), true)
		end
	end
	backup:Destroy()
end

-- height of the highest solid voxel in a column
local function top(materials, occupancy, x: number, z: number, y0: number): number
	for y = #materials[x], 1, -1 do
		local material = materials[x][y][z]
		if material ~= Enum.Material.Air and material ~= Enum.Material.Water then
			return (y0 + y - 1 + occupancy[x][y][z]) * Cell
		end
	end
	return -math.huge
end

local function groundMaterial(materials, x: number, z: number): Enum.Material
	for y = #materials[x], 1, -1 do
		local material = materials[x][y][z]
		if material ~= Enum.Material.Air and material ~= Enum.Material.Water then
			return material
		end
	end
	return Enum.Material.Ground
end

function Earthworks.shape(road: Instance, samples: { Path.Sample }, loop: boolean, settings: Settings)
	local terrain = workspace.Terrain
	local backup = Instance.new("Folder")
	backup.Name = "TerrainBackup"
	backup.Parent = road
	local sink = 1.5 -- terrain sits this far under the road top

	for _, tile in tiles(samples, loop, settings.clearance) do
		local y0, y1 = math.floor(tile.low / Cell), math.ceil(tile.high / Cell)
		local corner = Vector3.new(tile.x, y0, tile.z)
		local last = corner + Vector3.new(Tile - 1, y1 - y0 - 1, Tile - 1)
		local saved = terrain:CopyRegion(Region3int16.new(
			Vector3int16.new(corner.X, corner.Y, corner.Z),
			Vector3int16.new(last.X, last.Y, last.Z)
		))
		saved:SetAttribute("Corner", corner)
		saved.Parent = backup

		local region = Region3.new(corner * Cell, (last + Vector3.one) * Cell)
		local materials, occupancy = terrain:ReadVoxels(region, Cell)
		local changed = false
		for x = 1, Tile do
			for z = 1, Tile do
				local wx, wz = (tile.x + x - 0.5) * Cell, (tile.z + z - 0.5) * Cell
				local distance, height, width, bridge = Earthworks.nearest(tile.segments, wx, wz)
				local out = math.max(0, distance - width / 2 - Margin)
				if out > MaxReach then
					continue
				end
				local target = height - sink
				local fillWith = groundMaterial(materials, x, z)
				local clearance = settings.clearance
				if top(materials, occupancy, x, z, y0) < target + clearance + MinRoof then
					clearance = math.huge -- too little hill to roof it: don't leave a skin over the road
				end
				local other = settings.otherAt and settings.otherAt(wx, wz)
				for y = 1, y1 - y0 do
					local material = materials[x][y][z]
					if material == Enum.Material.Water then
						continue
					end
					local old = if material == Enum.Material.Air then 0 else occupancy[x][y][z]
					local bottom = (y0 + y - 1) * Cell
					local new = Earthworks.voxel(old, bottom, target, out, clearance, not bridge)
					if other and bottom < other + settings.clearance then
						new = math.min(new, math.clamp((other - sink - bottom) / Cell, 0, 1))
					end
					if new ~= old then
						changed = true
						occupancy[x][y][z] = new
						if new <= 0 then
							materials[x][y][z] = Enum.Material.Air
						elseif material == Enum.Material.Air then
							materials[x][y][z] = fillWith
						end
					end
				end
			end
		end
		if changed then
			terrain:WriteVoxels(region, Cell, materials, occupancy)
		end
		task.wait() -- keep Studio responsive on long roads
	end
end

return Earthworks
