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

function Mesh.build(parent: Instance, samples: { Path.Sample }, loop: boolean, style: Style, settings: Settings, groundAt: Path.GroundAt, bedAt: GroundBelow)
	local surface, markings = folder(parent, "Surface"), folder(parent, "Markings")
	local rails, pillars = folder(parent, "Rails"), folder(parent, "Pillars")
	local n = #samples
	local sincePillar = 0
	for i = 1, if loop then n else n - 1 do
		local a, b = samples[i], samples[i % n + 1]
		quad(surface, a.left, a.right, b.right, b.left, settings.thickness, style)

		local dash = math.floor(a.distance / 8) % 2 == 0
		if style.lines then
			if dash then
				paint(markings, a.position, b.position, 0.4, Yellow)
			end
			paint(markings, a.left:Lerp(a.right, 0.6 / a.width), b.left:Lerp(b.right, 0.6 / b.width), 0.3, White)
			paint(markings, a.right:Lerp(a.left, 0.6 / a.width), b.right:Lerp(b.left, 0.6 / b.width), 0.3, White)
		end
		if style.curbs then
			local color = if math.floor(a.distance / 4) % 2 == 0 then Red else White
			paint(markings, a.left:Lerp(a.right, 0.8 / a.width), b.left:Lerp(b.right, 0.8 / b.width), 1.6, color)
			paint(markings, a.right:Lerp(a.left, 0.8 / a.width), b.right:Lerp(b.left, 0.8 / b.width), 1.6, color)
		end

		if settings.rails then
			for _, edge in { { a.left, b.left, -1 }, { a.right, b.right, 1 } } do
				local from, to = edge[1], edge[2]
				local beyond = from + a.side * (edge[3] * 6)
				local ground = groundAt(beyond.X, beyond.Z)
				if a.bridge or (ground and from.Y - ground > settings.bridgeHeight) then
					local rise = Up * 2.5
					beam(rails, from + rise, to + rise, 0.6, 0.8, Enum.Material.Metal, Concrete)
					beam(rails, from, from + rise + Up * 0.001, 0.5, 0.5, Enum.Material.Metal, Concrete)
				end
			end
		end

		sincePillar += (b.position - a.position).Magnitude
		if a.bridge and sincePillar >= 32 then
			local bed = bedAt(a.position.X, a.position.Z)
			local top = a.position.Y - settings.thickness
			if bed and top - bed > 1 then
				sincePillar = 0
				local height = top - bed + 2 -- sunk a little into the ground
				part("Part", pillars, Vector3.new(math.max(3, a.width * 0.25), height, 3),
					CFrame.lookAt(Vector3.new(a.position.X, top - height / 2, a.position.Z), Vector3.new(a.position.X, top - height / 2, a.position.Z) + a.side:Cross(Up)),
					Enum.Material.Concrete, Concrete)
			end
		end
	end
end

return Mesh
