-- Mesh: builds the road's parts from its samples.

local Path = require(script.Parent.Path)

local Mesh = {}

export type Style = {
	material: Enum.Material,
	color: Color3,
	grip: boolean, -- tagged as road, so tyres grip harder
	lines: boolean,
	curbs: boolean,
}

local Up = Vector3.new(0, 1, 0)
local Concrete = Color3.fromRGB(150, 150, 145)
local White = Color3.fromRGB(235, 235, 225)
local Yellow = Color3.fromRGB(235, 190, 60)
local Red = Color3.fromRGB(190, 45, 40)

local function part(class: string, parent: Instance, size: Vector3, cframe: CFrame, material: Enum.Material, color: Color3): BasePart
	local p = Instance.new(class) :: BasePart
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = cframe
	p.Material = material
	p.Color = color
	p.Parent = parent
	return p
end

-- One triangle as two wedges, its top face on the triangle and the thickness hanging below.
function Mesh.wedges(a: Vector3, b: Vector3, c: Vector3, thickness: number): { { size: Vector3, cframe: CFrame } }
	-- make bc the longest edge, so the split from a lands inside it
	local ab, ac, bc = (b - a).Magnitude, (c - a).Magnitude, (c - b).Magnitude
	if ab > ac and ab > bc then
		a, b, c = c, a, b
	elseif ac > bc and ac > ab then
		a, b, c = b, c, a
	end
	local cross = (c - a):Cross(b - a)
	if cross.Magnitude < 1e-4 then
		return {}
	end
	local right = cross.Unit
	local back = (c - b).Unit
	local up = back:Cross(right).Unit
	local height = math.abs((b - a):Dot(up))
	local normal = if right.Y < 0 then -right else right
	local drop = normal * (thickness / 2)
	local out = {}
	local first = math.abs((b - a):Dot(back))
	if first > 0.001 then
		table.insert(out, {
			size = Vector3.new(thickness, height, first),
			cframe = CFrame.fromMatrix((a + b) / 2 - drop, right, up, back),
		})
	end
	local second = math.abs((c - a):Dot(back))
	if second > 0.001 then
		table.insert(out, {
			size = Vector3.new(thickness, height, second),
			cframe = CFrame.fromMatrix((a + c) / 2 - drop, -right, up, -back),
		})
	end
	return out
end

-- a flat four-cornered strip: one block if it is a rectangle, wedges if it curves or twists
local function quad(parent: Instance, l1: Vector3, r1: Vector3, r2: Vector3, l2: Vector3, thickness: number, style: Style)
	local across, along = r1 - l1, l2 - l1
	if ((l1 + r2) - (r1 + l2)).Magnitude < 0.01 and math.abs(across.Unit:Dot(along.Unit)) < 0.001 then
		local right, back = across.Unit, -along.Unit
		local up = back:Cross(right)
		local centre = (l1 + r2) / 2 - up * (thickness / 2)
		part("Part", parent, Vector3.new(across.Magnitude, thickness, along.Magnitude), CFrame.fromMatrix(centre, right, up, back), style.material, style.color)
		return
	end
	for _, triangle in { { l1, r1, r2 }, { l1, r2, l2 } } do
		for _, wedge in Mesh.wedges(triangle[1], triangle[2], triangle[3], thickness) do
			part("WedgePart", parent, wedge.size, wedge.cframe, style.material, style.color)
		end
	end
end

local function beam(parent: Instance, from: Vector3, to: Vector3, width: number, height: number, material: Enum.Material, color: Color3): BasePart?
	local length = (to - from).Magnitude
	if length < 0.01 then
		return nil
	end
	return part("Part", parent, Vector3.new(width, height, length), CFrame.lookAt((from + to) / 2, to), material, color)
end

-- painted on: tyres and raycasts go straight through
local function paint(parent: Instance, from: Vector3, to: Vector3, width: number, color: Color3)
	local p = beam(parent, from + Up * 0.03, to + Up * 0.03, width, 0.05, Enum.Material.SmoothPlastic, color)
	if p then
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
	end
end

local function folder(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

export type Settings = { thickness: number, rails: boolean, bridgeHeight: number }
export type GroundBelow = (x: number, z: number) -> number?
-- is this point of the road also part of another road?
export type Covered = (point: Vector3) -> boolean

-- the solid parts: surface and bridge pillars
function Mesh.deck(parent: Instance, samples: { Path.Sample }, loop: boolean, style: Style, settings: Settings, bedAt: GroundBelow, covered: Covered)
	local surface, pillars = folder(parent, "Surface"), folder(parent, "Pillars")
	local n = #samples
	local sincePillar = 0
	for i = 1, if loop then n else n - 1 do
		local a, b = samples[i], samples[i % n + 1]
		quad(surface, a.left, a.right, b.right, b.left, settings.thickness, style)

		sincePillar += (b.position - a.position).Magnitude
		if a.bridge and sincePillar >= 32 then
			local bed = bedAt(a.position.X, a.position.Z)
			local top = a.position.Y - settings.thickness
			-- no pillar through a road passing underneath
			if bed and top - bed > 1 and not covered(a.position) then
				sincePillar = 0
				local height = top - bed + 2 -- sunk a little into the ground
				local centre = Vector3.new(a.position.X, top - height / 2, a.position.Z)
				part("Part", pillars, Vector3.new(math.max(3, a.width * 0.25), height, 3),
					CFrame.lookAt(centre, centre + a.side:Cross(Up)), Enum.Material.Concrete, Concrete)
			end
		end
	end
end

-- markings and rails, left off wherever they would run across another road
function Mesh.dress(parent: Instance, samples: { Path.Sample }, loop: boolean, style: Style, settings: Settings, groundAt: Path.GroundAt, covered: Covered)
	local markings, rails = folder(parent, "Markings"), folder(parent, "Rails")
	local n = #samples
	for i = 1, if loop then n else n - 1 do
		local a, b = samples[i], samples[i % n + 1]
		local function line(across: number, width: number, color: Color3)
			local from, to = a.left:Lerp(a.right, across), b.left:Lerp(b.right, across)
			if not covered((from + to) / 2) then
				paint(markings, from, to, width, color)
			end
		end
		if style.lines then
			if math.floor(a.distance / 8) % 2 == 0 then
				line(0.5, 0.4, Yellow)
			end
			line(0.6 / a.width, 0.3, White)
			line(1 - 0.6 / a.width, 0.3, White)
		end
		if style.curbs then
			local color = if math.floor(a.distance / 4) % 2 == 0 then Red else White
			line(0.8 / a.width, 1.6, color)
			line(1 - 0.8 / a.width, 1.6, color)
		end

		if settings.rails then
			for _, edge in { { a.left, b.left, -1 }, { a.right, b.right, 1 } } do
				local from, to = edge[1], edge[2]
				local beyond = from + a.side * (edge[3] * 6)
				local ground = groundAt(beyond.X, beyond.Z)
				local drop = a.bridge or (ground ~= nil and from.Y - ground > settings.bridgeHeight)
				if drop and not covered((from + to) / 2) and not covered(from) and not covered(to) then
					local rise = Up * 2.5
					beam(rails, from + rise, to + rise, 0.6, 0.8, Enum.Material.Metal, Concrete)
					beam(rails, from, from + rise + Up * 0.001, 0.5, 0.5, Enum.Material.Metal, Concrete)
				end
			end
		end
	end
end

return Mesh
