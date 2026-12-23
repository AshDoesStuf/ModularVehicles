--[[
	LoadShare
	How much of a vehicle's weight each support (wheel or strut) carries. The loads are the smallest
	spread that adds up to the whole weight AND balances about the centre of mass, so the vehicle
	sits level wherever the centre of mass is.
]]

local LoadShare = {}

local RIDGE = 0.5 -- studs^2: keeps supports that are all in one line (a bike) solvable
local MIN_SHARE = 0.2 -- of an even share: every support keeps some spring

-- offsets: each support's position from the centre of mass, { x = , z = }. Returns shares that add to 1.
function LoadShare.solve(offsets: { { x: number, z: number } }): { number }
	local n = #offsets
	local sx, sz, sxx, szz, sxz = 0, 0, RIDGE, RIDGE, 0
	for _, o in offsets do
		sx += o.x
		sz += o.z
		sxx += o.x * o.x
		szz += o.z * o.z
		sxz += o.x * o.z
	end
	-- share = a + b * x + c * z, with sum(share) = 1 and both moments 0 (first column of the inverse)
	local ca = sxx * szz - sxz * sxz
	local cb = sxz * sz - sx * szz
	local cc = sx * sxz - sxx * sz
	local det = n * ca + sx * cb + sz * cc

	local shares, total = {}, 0
	for i, o in offsets do
		local share = if det > 1e-6 then (ca + cb * o.x + cc * o.z) / det else 1 / n
		shares[i] = math.max(share, MIN_SHARE / n)
		total += shares[i]
	end
	for i in shares do
		shares[i] /= total
	end
	return shares
end

return LoadShare
