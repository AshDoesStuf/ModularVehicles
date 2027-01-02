local EncodingService = game:GetService("EncodingService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage:WaitForChild("Vehicles").Catalog)

local Pack = {}
local ZSTD = Enum.CompressionAlgorithm.Zstd

local function round(n: number, scale: number): number
	return math.round(n * scale) / scale
end

function Pack.pack(data: any): any
	if data.z then return data end -- already packed

	local ids, indexOf, parts = {}, {}, {}
	for _, p in data.parts do
		if not indexOf[p.id] then
			table.insert(ids, p.id)
			indexOf[p.id] = #ids
		end
		local cf = CFrame.new(table.unpack(p.cf))
		local rx, ry, rz = cf:ToEulerAnglesXYZ()
		local def = Catalog.Items[p.id]
		-- only blocks and braces have a size of their own to keep
		local sized = def ~= nil and (def.Module == "block" or (def.TwoPoint ~= nil and def.TwoPoint.Span == true))
		table.insert(parts, {
			indexOf[p.id], p.uid, p.group, p.head or 0,
			round(cf.X, 1000), round(cf.Y, 1000), round(cf.Z, 1000),
			round(rx, 100000), round(ry, 100000), round(rz, 100000),
			if sized then { round(p.size[1], 1000), round(p.size[2], 1000), round(p.size[3], 1000) } else false,
			if p.attrs and next(p.attrs) then p.attrs else false,
		})
	end

	local packed = table.clone(data)
	packed.v, packed.ids, packed.parts = 2, ids, parts
	local raw = buffer.fromstring(HttpService:JSONEncode(packed))

	return {
		body = data.body,
		seat = data.seat,
		n = #parts,
		z = EncodingService:CompressBuffer(raw, ZSTD, 9),
	}
end

function Pack.unpack(stored: any): any
	if not stored.z then return stored end -- old, uncompressed save

	local raw = EncodingService:DecompressBuffer(stored.z, ZSTD)
	local data = HttpService:JSONDecode(buffer.tostring(raw))
	local parts = {}
	for _, p in data.parts do
		local cf = CFrame.new(p[5], p[6], p[7]) * CFrame.fromEulerAnglesXYZ(p[8], p[9], p[10])
		table.insert(parts, {
			id = data.ids[p[1]],
			uid = p[2],
			group = p[3],
			head = if p[4] ~= 0 then p[4] else nil,
			cf = { cf:GetComponents() },
			size = p[11] or nil,
			attrs = p[12] or {},
		})
	end
	data.v, data.ids, data.parts = 1, nil, parts
	return data
end

return Pack