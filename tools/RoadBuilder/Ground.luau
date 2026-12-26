-- Ground: what is under a point. Skips roads, markers, build zones and anything see-through or walk-through.

local CollectionService = game:GetService("CollectionService")

local Ground = {}

local Top = 4000

local function ignored(part: Instance): boolean
	return part:IsA("BasePart")
		and not part:IsA("Terrain")
		and (not part.CanCollide or part.Transparency > 0.9 or CollectionService:HasTag(part, "BuildZone"))
end

function Ground.cast(roads: Instance?, x: number, z: number, ignoreWater: boolean): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if roads then { roads } else {}
	params.IgnoreWater = ignoreWater
	for _ = 1, 32 do
		local hit = workspace:Raycast(Vector3.new(x, Top, z), Vector3.new(0, -Top * 2, 0), params)
		if not hit or not ignored(hit.Instance) then
			return hit
		end
		params:AddToFilter(hit.Instance)
	end
	return nil
end

-- the two callbacks the path and the mesh use
function Ground.lookups(roads: Instance?)
	local function surface(x: number, z: number): (number?, boolean, boolean)
		local hit = Ground.cast(roads, x, z, false)
		if hit then
			return hit.Position.Y, hit.Material == Enum.Material.Water, not hit.Instance:IsA("Terrain")
		end
		return nil, false, false
	end
	local function bed(x: number, z: number): number?
		local hit = Ground.cast(roads, x, z, true)
		return if hit then hit.Position.Y else nil
	end
	return surface, bed
end

return Ground
