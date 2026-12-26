-- Deck: the surface of a built road, saved with it so that other roads can join and cross it.

local Path = require(script.Parent.Path)

local Deck = {}

local Level = 8 -- roads further apart in height than this pass over each other

function Deck.encode(samples: { Path.Sample }, loop: boolean): string
	local out = { if loop then "1" else "0" }
	for _, s in samples do
		local p = s.position
		table.insert(out, string.format("%.3f,%.3f,%.3f,%.3f,%.5f,%.4f,%.4f,%d,%.3f",
			p.X, p.Y, p.Z, s.width, s.bank, s.side.X, s.side.Z, if s.bridge then 1 else 0, s.distance))
	end
	return table.concat(out, ";")
end

function Deck.decode(text: string): ({ Path.Sample }, boolean)
	local records = string.split(text, ";")
	local samples: { Path.Sample } = {}
	for i = 2, #records do
		local v = {}
		for k, field in string.split(records[i], ",") do
			v[k] = tonumber(field) :: number
		end
		local position, side = Vector3.new(v[1], v[2], v[3]), Vector3.new(v[6], 0, v[7])
		local half, bank = v[4] / 2, v[5]
		local across = side * (half * math.cos(bank)) + Vector3.new(0, half * math.sin(bank), 0)
		table.insert(samples, {
			position = position,
			left = position - across,
			right = position + across,
			side = side,
			width = v[4],
			bank = bank,
			distance = v[9],
			ground = nil,
			water = false,
			bridge = v[8] == 1,
		})
	end
	return samples, records[1] == "1"
end

export type Hit = { centre: Vector3, height: number, distance: number, width: number }

-- The road under or beside a column: within `margin` of its edge. `near` picks the level when roads are stacked.
function Deck.at(decks: { { samples: { Path.Sample }, loop: boolean } }, x: number, z: number, margin: number, near: number?): Hit?
	local best: Hit? = nil
	for _, deck in decks do
		local samples = deck.samples
		for i = 1, if deck.loop then #samples else #samples - 1 do
			local a, b = samples[i], samples[i % #samples + 1]
			local ax, az = a.position.X, a.position.Z
			local dx, dz = b.position.X - ax, b.position.Z - az
			local lengthSquared = dx * dx + dz * dz
			local u = if lengthSquared > 0 then math.clamp(((x - ax) * dx + (z - az) * dz) / lengthSquared, 0, 1) else 0
			local px, pz = ax + dx * u, az + dz * u
			local distance = math.sqrt((x - px) ^ 2 + (z - pz) ^ 2)
			local width = a.width + (b.width - a.width) * u
			if distance > width / 2 + margin or (best and distance >= best.distance) then
				continue
			end
			local side = a.side:Lerp(b.side, u)
			local lateral = math.clamp((x - px) * side.X + (z - pz) * side.Z, -width / 2, width / 2)
			local y = a.position.Y + (b.position.Y - a.position.Y) * u
			local height = y + lateral * math.tan(a.bank + (b.bank - a.bank) * u)
			if near and math.abs(height - near) > Level then
				continue
			end
			best = { centre = Vector3.new(px, y, pz), height = height, distance = distance, width = width }
		end
	end
	return best
end

return Deck
