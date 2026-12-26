-- Path: turns waypoints into evenly spaced road samples. Pure maths: the ground is asked for through a callback.

local Path = {}

export type Point = { position: Vector3, fixed: boolean, width: number? }
export type Options = {
	width: number,
	spacing: number, -- studs between samples
	loop: boolean,
	lift: number, -- road surface height above the ground
	smoothing: number, -- studs of ground averaged into each sample
	maxSlope: number, -- percent, 0 = no limit
	banking: number, -- degrees on corners of BankRadius or tighter
	bridgeHeight: number, -- a gap this big under the road becomes a bridge
	cut: boolean, -- the road may dig into terrain; otherwise it must stay on top of it
	hostAt: ((x: number, z: number, near: number) -> number?)?, -- surface of a road to join at this spot
}
export type Sample = {
	position: Vector3, -- middle of the top surface
	left: Vector3,
	right: Vector3,
	side: Vector3, -- flat unit vector to the right of travel
	width: number,
	bank: number, -- radians, positive raises the right edge
	distance: number,
	ground: number?,
	water: boolean,
	bridge: boolean,
}
-- height, whether it is water, and whether it is a part (which can't be cut away)
export type GroundAt = (x: number, z: number) -> (number?, boolean, boolean?)

local BankRadius = 40
local WaterClearance = 4
local JoinBlend = 24 -- studs over which a road eases to the height of one it joins

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- centripetal Catmull-Rom from p1 to p2: passes through every waypoint without loops or cusps
local function catmullRom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, u: number): Vector3
	local t0 = 0
	local t1 = t0 + math.max(math.sqrt((p1 - p0).Magnitude), 1e-3)
	local t2 = t1 + math.max(math.sqrt((p2 - p1).Magnitude), 1e-3)
	local t3 = t2 + math.max(math.sqrt((p3 - p2).Magnitude), 1e-3)
	local t = t1 + (t2 - t1) * u
	local a1 = p0:Lerp(p1, (t - t0) / (t1 - t0))
	local a2 = p1:Lerp(p2, (t - t1) / (t2 - t1))
	local a3 = p2:Lerp(p3, (t - t2) / (t3 - t2))
	local b1 = a1:Lerp(a2, (t - t0) / (t2 - t0))
	local b2 = a2:Lerp(a3, (t - t1) / (t3 - t1))
	return b1:Lerp(b2, (t - t1) / (t2 - t1))
end

-- drops waypoints stacked on the one before (they have no direction)
local function distinct(points: { Point }, loop: boolean): { Point }
	local out: { Point } = {}
	for _, point in points do
		if #out == 0 or flat(point.position - out[#out].position).Magnitude > 0.5 then
			table.insert(out, point)
		end
	end
	if loop and #out > 1 and flat(out[1].position - out[#out].position).Magnitude <= 0.5 then
		table.remove(out)
	end
	return out
end

-- dense polyline along the spline, with the width and "fixed height" weight carried along
local function densify(points: { Point }, options: Options, loop: boolean)
	local count = #points
	local function at(i: number): Vector3
		if loop then
			return points[(i - 1) % count + 1].position
		elseif i < 1 then
			return points[1].position * 2 - points[2].position
		elseif i > count then
			return points[count].position * 2 - points[count - 1].position
		end
		return points[i].position
	end
	local dense = {}
	local length = 0
	local segments = if loop then count else count - 1
	for s = 1, segments do
		local a, b = points[s], points[s % count + 1]
		local steps = math.max(4, math.ceil((b.position - a.position).Magnitude / options.spacing * 4))
		for k = if s == 1 then 0 else 1, steps do
			local u = k / steps
			local position = catmullRom(at(s - 1), at(s), at(s + 1), at(s + 2), u)
			if #dense > 0 then
				length += flat(position - dense[#dense].position).Magnitude
			end
			local wa, wb = a.width or options.width, b.width or options.width
			local fa, fb = if a.fixed then 1 else 0, if b.fixed then 1 else 0
			table.insert(dense, {
				position = position,
				distance = length,
				width = wa + (wb - wa) * u,
				fixed = fa + (fb - fa) * u,
			})
		end
	end
	return dense, length
end

local function resample(dense, length: number, spacing: number, loop: boolean)
	local steps = math.max(if loop then 3 else 1, math.ceil(length / spacing))
	local out = {}
	local j = 1
	-- on a loop the last sample would repeat the first, so it is left out
	for i = 0, if loop then steps - 1 else steps do
		local distance = length * i / steps
		while j < #dense - 1 and dense[j + 1].distance < distance do
			j += 1
		end
		local a, b = dense[j], dense[j + 1]
		local span = b.distance - a.distance
		local u = if span > 0 then math.clamp((distance - a.distance) / span, 0, 1) else 0
		table.insert(out, {
			position = a.position:Lerp(b.position, u),
			distance = distance,
			width = a.width + (b.width - a.width) * u,
			fixed = a.fixed + (b.fixed - a.fixed) * u,
		})
	end
	return out, length / steps
end

-- moving average; an open road's window shrinks towards the ends so they stay put
function Path.smooth(values: { number }, radius: number, loop: boolean): { number }
	local n = #values
	local out = table.create(n, 0)
	for i = 1, n do
		local r = if loop then radius else math.min(radius, i - 1, n - i)
		local sum = 0
		for k = -r, r do
			sum += values[(i + k - 1) % n + 1]
		end
		out[i] = sum / (2 * r + 1)
	end
	return out
end

-- Limits the change between neighbours to `step`. The "above" answer never goes below the input;
-- otherwise it is half way between above and below, which balances cutting against filling.
function Path.limitSlope(values: { number }, step: number, loop: boolean, onlyAbove: boolean): { number }
	local n = #values
	local above, below = table.clone(values), table.clone(values)
	local function relax(i: number, from: number)
		above[i] = math.max(above[i], above[from] - step)
		below[i] = math.min(below[i], below[from] + step)
	end
	for _ = 1, if loop then 2 else 1 do
		for i = if loop then 1 else 2, n do
			relax(i, (i - 2) % n + 1)
		end
		for i = if loop then n else n - 1, 1, -1 do
			relax(i, i % n + 1)
		end
	end
	if onlyAbove then
		return above
	end
	local out = table.create(n, 0)
	for i = 1, n do
		out[i] = (above[i] + below[i]) / 2
	end
	return out
end

local function place(sample: Sample, y: number, bank: number)
	sample.position = Vector3.new(sample.position.X, y, sample.position.Z)
	sample.bank = bank
	local across = sample.side * (sample.width / 2 * math.cos(bank)) + Vector3.new(0, sample.width / 2 * math.sin(bank), 0)
	sample.left, sample.right = sample.position - across, sample.position + across
end

-- where the road runs over another, lie level with it, and ease in on either side
function Path.join(samples: { Sample }, loop: boolean, spacing: number, hostAt: (number, number, number) -> number?)
	local n = #samples
	local offsets = {}
	for i, sample in samples do
		local height = hostAt(sample.position.X, sample.position.Z, sample.position.Y)
		if height then
			offsets[i] = height - 0.02 - sample.position.Y -- a hair under, so the two don't flicker
		end
	end
	local reach = math.ceil(JoinBlend / spacing)
	for i, sample in samples do
		local offset, weight = offsets[i], 1
		if not offset then
			for k = 1, reach do
				local before, after = i - k, i + k
				if loop then
					before, after = (before - 1) % n + 1, (after - 1) % n + 1
				end
				local found = offsets[before] or offsets[after]
				if found then
					offset, weight = found, math.max(0, 1 - k * spacing / JoinBlend)
					break
				end
			end
		end
		if offset then
			place(sample, sample.position.Y + offset * weight, sample.bank * (1 - weight))
		end
	end
end

-- returns the samples, whether it is a loop, and how many corners are too tight for the width
function Path.build(waypoints: { Point }, options: Options, groundAt: GroundAt): ({ Sample }, boolean, number)
	local loop = options.loop
	local points = distinct(waypoints, loop)
	if #points < 3 then
		loop = false
	end
	if #points < 2 then
		return {}, loop, 0
	end
	local dense, length = densify(points, options, loop)
	local raw, spacing = resample(dense, length, options.spacing, loop)
	local n = #raw
	local function index(i: number): number
		return if loop then (i - 1) % n + 1 else math.clamp(i, 1, n)
	end

	-- flat direction and signed curvature (positive = turning left)
	local forwards, curvature = {}, {}
	for i = 1, n do
		local before, after = raw[index(i - 1)].position, raw[index(i + 1)].position
		local along = flat(after - before)
		forwards[i] = if along.Magnitude > 1e-4 then along.Unit else Vector3.new(0, 0, -1)
		local a, b = flat(raw[i].position - before), flat(after - raw[i].position)
		if a.Magnitude > 1e-4 and b.Magnitude > 1e-4 then
			curvature[i] = math.atan2(a.Unit:Cross(b.Unit).Y, a.Unit:Dot(b.Unit)) / spacing
		else
			curvature[i] = 0
		end
	end
	curvature = Path.smooth(curvature, math.ceil(12 / spacing), loop)

	-- height profile
	local target = table.create(n, 0)
	local grounds, waters = {}, {}
	local floors = table.create(n, -math.huge) -- lowest the road may go at each sample
	for i, sample in raw do
		local ground, water, solid = groundAt(sample.position.X, sample.position.Z)
		grounds[i], waters[i] = ground, water
		-- the highest ground anywhere across the road, so no edge is buried on a side slope
		local highest = ground
		local side = forwards[i]:Cross(Vector3.new(0, 1, 0)).Unit
		for _, across in { -0.5, -0.25, 0.25, 0.5 } do
			local beside = sample.position + side * (sample.width * across)
			local height, _, besideSolid = groundAt(beside.X, beside.Z)
			if height and (not highest or height > highest) then
				highest, solid = height, besideSolid
			end
		end
		if highest then
			target[i] = highest + if water then math.max(options.lift, WaterClearance) else options.lift
			if not options.cut or solid then
				floors[i] = target[i]
			end
		else
			target[i] = sample.position.Y
		end
	end
	local smoothed = Path.smooth(target, math.floor(options.smoothing / spacing / 2), loop)
	for i = 1, n do
		smoothed[i] = math.max(smoothed[i], floors[i])
	end
	if options.maxSlope > 0 then
		local step = spacing * options.maxSlope / 100
		smoothed = Path.limitSlope(smoothed, step, loop, not options.cut)
		if options.cut then
			for i = 1, n do
				smoothed[i] = math.max(smoothed[i], floors[i])
			end
		end
	end

	local samples: { Sample } = {}
	local tight = 0
	for i, sample in raw do
		local y = smoothed[i] + (sample.position.Y - smoothed[i]) * sample.fixed
		local bank = math.rad(options.banking) * math.clamp(curvature[i] * BankRadius, -1, 1)
		if not loop then
			-- ease the banking out at the ends so the road meets flat ground
			bank *= math.min(1, math.min(i - 1, n - i) * spacing / 16)
		end
		local half = sample.width / 2
		if not options.cut then
			y += half * math.abs(math.sin(bank)) * (1 - sample.fixed) -- keep the low edge out of the ground
		end
		if math.abs(curvature[i]) * half > 1 then
			tight += 1
		end
		local position = Vector3.new(sample.position.X, y, sample.position.Z)
		local side = forwards[i]:Cross(Vector3.new(0, 1, 0)).Unit
		local across = side * (half * math.cos(bank)) + Vector3.new(0, half * math.sin(bank), 0)
		local ground = grounds[i]
		table.insert(samples, {
			position = position,
			left = position - across,
			right = position + across,
			side = side,
			width = sample.width,
			bank = bank,
			distance = sample.distance,
			ground = ground,
			water = waters[i],
			bridge = ground ~= nil and y - ground > options.bridgeHeight,
		})
	end
	if options.hostAt then
		Path.join(samples, loop, spacing, options.hostAt)
	end
	-- water is always bridged, never filled in
	for _, sample in samples do
		if sample.water then
			sample.bridge = true
		end
	end
	return samples, loop, tight
end

return Path
