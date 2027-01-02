--[[
	Details
	Small decorative parts added on top of a module's box, keyed by item id (the keys in
	Catalog.Items). Purely visual: they are massless, never collide, and are invisible to the
	placement / overlap / weld queries, so the box in Catalog still decides all of that.

	Each detail is a list entry:
	  Size      Vector3 size of the detail part
	  Offset    Vector3 from the module's centre, in the module's local axes
	  Rotation  Vector3 in degrees (optional)
	  Color     optional, defaults to the module's colour
	  Material  optional, defaults to the module's material
	  Shape     optional Enum.PartType (Block by default)

	Local axes: Axis = "Y" items point away from their mount surface along +Y (so +Y is "up" when
	mounted on top of something). Axis = "X" items point away along +X.

	Helpers below make the common shapes short to write. Cylinders in Roblox lie along X, so
	`ycyl` / `zcyl` rotate one to stand up / lie along Z.

	HideBox lists items whose own box is made invisible once placed, for when the details are the
	whole look (the build ghost still shows the box). The box keeps colliding and snapping as before.
	An item that has a mesh in Models.luau skips its details and is never hidden.
	Blocks and wheels have no details. Joint heads have their own list, `Heads`, keyed by the id of the
	joint they belong to, with offsets in the HEAD's local axes (a disc head's +X points up). Head
	details turn and slide with the head. Pistons' rods and tracks are drawn on the client (see
	client/PistonVisuals and TrackVisuals).
]]

local Items = {}

-- items whose own box is hidden once placed (the ghost still shows it), because the details are the look
local HideBox = { propeller = true }

local V3 = Vector3.new
local RGB = Color3.fromRGB

local DARK = RGB(40, 42, 50)
local STEEL = RGB(150, 154, 165)
local BLACK = RGB(20, 20, 24)
local METAL = Enum.Material.Metal

local function box(size, offset, color, material)
	return { Size = size, Offset = offset, Color = color, Material = material }
end

-- cylinder along the item's X axis
local function xcyl(length, diameter, offset, color, material)
	return {
		Size = V3(length, diameter, diameter),
		Offset = offset,
		Color = color,
		Material = material,
		Shape = Enum.PartType.Cylinder,
	}
end

-- cylinder standing along Y
local function ycyl(height, diameter, offset, color, material)
	local d = xcyl(height, diameter, offset, color, material)
	d.Rotation = V3(0, 0, 90)
	return d
end

-- cylinder lying along Z
local function zcyl(length, diameter, offset, color, material)
	local d = xcyl(length, diameter, offset, color, material)
	d.Rotation = V3(0, 90, 0)
	return d
end

local function ball(diameter, offset, color, material)
	return {
		Size = V3(diameter, diameter, diameter),
		Offset = offset,
		Color = color,
		Material = material,
		Shape = Enum.PartType.Ball,
	}
end

-- a stack of thin rings standing along Y, for springs
local function springRings(count, height, diameter, color)
	local rings = {}
	for i = 1, count do
		local y = -height / 2 + (i - 0.5) * (height / count)
		table.insert(rings, ycyl(0.12, diameter, V3(0, y, 0), color, METAL))
	end
	return rings
end

local function join(...)
	local out = {}
	for _, list in { ... } do
		for _, d in list do
			table.insert(out, d)
		end
	end
	return out
end

-- Engine (3 x 2.4 x 4): valve cover, four stacks on top, vent slats down both sides
Items.engine = {
	box(V3(2.2, 0.3, 3), V3(0, 1.35, 0), DARK, METAL),
	ycyl(0.5, 0.5, V3(-0.7, 1.75, -1), STEEL, METAL),
	ycyl(0.5, 0.5, V3(0.7, 1.75, -1), STEEL, METAL),
	ycyl(0.5, 0.5, V3(-0.7, 1.75, 1), STEEL, METAL),
	ycyl(0.5, 0.5, V3(0.7, 1.75, 1), STEEL, METAL),
	box(V3(0.12, 0.18, 2.6), V3(1.56, -0.5, 0), BLACK),
	box(V3(0.12, 0.18, 2.6), V3(1.56, 0, 0), BLACK),
	box(V3(0.12, 0.18, 2.6), V3(1.56, 0.5, 0), BLACK),
	box(V3(0.12, 0.18, 2.6), V3(-1.56, -0.5, 0), BLACK),
	box(V3(0.12, 0.18, 2.6), V3(-1.56, 0, 0), BLACK),
	box(V3(0.12, 0.18, 2.6), V3(-1.56, 0.5, 0), BLACK),
}

-- Transmission (2 x 1.4 x 2.6): end flanges and ribs on top
Items.transmission = {
	box(V3(2.2, 1.6, 0.15), V3(0, 0, 1.375), DARK, METAL),
	box(V3(2.2, 1.6, 0.15), V3(0, 0, -1.375), DARK, METAL),
	box(V3(1.8, 0.12, 0.2), V3(0, 0.76, -0.8), STEEL, METAL),
	box(V3(1.8, 0.12, 0.2), V3(0, 0.76, 0), STEEL, METAL),
	box(V3(1.8, 0.12, 0.2), V3(0, 0.76, 0.8), STEEL, METAL),
	ycyl(0.2, 0.4, V3(0.5, -0.8, 0), BLACK, METAL),
}

-- Wing (10 x 0.35 x 4, root at -X): spar stripe, panel lines, wingtip light, root fairing
Items.wing = {
	{ Size = Vector3.new(0.5, 0.3, 2.4), Offset = Vector3.new(-4.8, -0.15, 0.009), Rotation = Vector3.new(-3.5, 0, -0), Color = Color3.fromRGB(170, 255, 255), Material = Enum.Material.SmoothPlastic },
}

-- Propeller (0.4 x 5 x 5 disc, along X): the disc itself is hidden once placed (see HideBox), so
-- these two pitched blades and the hub are what you see
Items.propeller = {
	{ Size = V3(0.1, 0.5, 4.8), Offset = V3(0, 0, 0), Rotation = V3(0, 0, 25), Color = DARK, Material = METAL },
	{ Size = V3(0.1, 4.8, 0.5), Offset = V3(0, 0, 0), Rotation = V3(0, 25, 0), Color = DARK, Material = METAL },
	ball(0.9, V3(0, 0, 0), STEEL, METAL),
}

-- Jet engine (5 x 2.6 x 2.6, along X): rings along the body, lip and dark opening at both ends
Items.jet = {
	xcyl(0.25, 2.8, V3(-1.5, 0, 0), DARK, METAL),
	xcyl(0.25, 2.8, V3(0, 0, 0), DARK, METAL),
	xcyl(0.25, 2.8, V3(1.5, 0, 0), DARK, METAL),
	xcyl(0.3, 2.9, V3(2.35, 0, 0), STEEL, METAL),
	xcyl(0.3, 2.9, V3(-2.35, 0, 0), STEEL, METAL),
	xcyl(0.06, 2, V3(2.53, 0, 0), BLACK),
	xcyl(0.06, 2, V3(-2.53, 0, 0), BLACK),
}

-- Spoiler (5 x 0.4 x 1.8): end plates and a centre stripe
Items.spoiler = {
	box(V3(0.12, 0.8, 1.8), V3(2.56, 0.2, 0), DARK),
	box(V3(0.12, 0.8, 1.8), V3(-2.56, 0.2, 0), DARK),
	box(V3(1, 0.04, 1.4), V3(0, 0.22, 0), RGB(200, 50, 50)),
}

-- Turbo (1.6 x 1.6 x 2.4): intake and exhaust rings, blow-off valve on top
Items.turbo = {
	zcyl(0.3, 1.1, V3(0, 0, 1.35), STEEL, METAL),
	zcyl(0.3, 1.1, V3(0, 0, -1.35), DARK, METAL),
	ycyl(0.5, 0.35, V3(0, 1.05, 0.3), RGB(200, 50, 50), METAL),
}

-- Handbrake (1 x 1.4 x 1): lever with a grip
Items.handbrake = {
	box(V3(0.15, 0.9, 0.15), V3(0, 1.15, 0), STEEL, METAL),
	ball(0.35, V3(0, 1.7, 0), BLACK),
}

-- Springs: stacked coil rings
Items.spring_soft = springRings(5, 1.8, 1.4, RGB(255, 225, 120))
Items.spring_sport = springRings(5, 1.2, 1.4, RGB(255, 140, 100))

-- Steering servo (1.4 cube): output horn on top
Items.servo = {
	ycyl(0.2, 0.7, V3(0, 0.8, 0), STEEL, METAL),
	box(V3(1, 0.08, 0.22), V3(0, 0.94, 0), RGB(240, 240, 245)),
}

-- Stabilizer (1.4 x 1.2 x 1.4): flywheel disc and hub on top, green status light on the front
Items.stabilizer = {
	ycyl(0.25, 1.2, V3(0, 0.72, 0), STEEL, METAL),
	ycyl(0.1, 0.5, V3(0, 0.9, 0), DARK, METAL),
	ball(0.2, V3(0.5, 0.15, -0.71), RGB(120, 230, 160), Enum.Material.Neon),
}

-- Cannon: the barrel points out of its front (-Z)
Items.cannon = {
	{ Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 0.6, 0.6), Offset = Vector3.new(0, 0.1, -2.4), Rotation = Vector3.new(0, 90, 0), Color = Color3.fromRGB(40, 42, 50) },
}

-- Ram spikes (2 x 0.5 x 2): four stepped points
Items.spike = {
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.372, 0.76, -0.119), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.372, 0.76, -0.374), Rotation = Vector3.new(-180, -89.005, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.118, 0.76, -0.369), Rotation = Vector3.new(-180, 0, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.118, 0.76, -0.114), Rotation = Vector3.new(-0, 88.502, -0), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.372, 0.76, 0.38), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.372, 0.76, 0.125), Rotation = Vector3.new(-180, -89.005, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.118, 0.76, 0.13), Rotation = Vector3.new(-180, 0, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.118, 0.76, 0.385), Rotation = Vector3.new(-0, 88.502, -0), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.142, 0.76, -0.119), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.143, 0.76, -0.374), Rotation = Vector3.new(-180, -89.005, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.397, 0.76, -0.369), Rotation = Vector3.new(-180, 0, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.397, 0.76, -0.114), Rotation = Vector3.new(-0, 88.502, -0), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.142, 0.76, 0.393), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.143, 0.76, 0.138), Rotation = Vector3.new(-180, -89.008, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.397, 0.76, 0.143), Rotation = Vector3.new(-180, 0, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.397, 0.76, 0.397), Rotation = Vector3.new(-0, 88.504, -0), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.134, 0.76, 0.873), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.134, 0.76, 0.619), Rotation = Vector3.new(-180, -89.005, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.389, 0.76, 0.623), Rotation = Vector3.new(-180, 0, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.389, 0.76, 0.878), Rotation = Vector3.new(-0, 88.502, -0), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.372, 0.76, 0.873), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.372, 0.76, 0.619), Rotation = Vector3.new(-180, -89.005, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.118, 0.76, 0.623), Rotation = Vector3.new(-180, 0, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.118, 0.76, 0.878), Rotation = Vector3.new(-0, 88.502, -0), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.622, 0.76, 0.403), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.622, 0.76, 0.148), Rotation = Vector3.new(-180, -89.004, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.877, 0.76, 0.153), Rotation = Vector3.new(-180, 0, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.877, 0.76, 0.408), Rotation = Vector3.new(-0, 88.501, -0), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.628, 0.76, -0.127), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.628, 0.76, -0.381), Rotation = Vector3.new(-180, -89.005, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.882, 0.76, -0.377), Rotation = Vector3.new(-180, 0, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.882, 0.76, -0.122), Rotation = Vector3.new(-0, 88.502, -0), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.142, 0.76, -0.607), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.143, 0.76, -0.862), Rotation = Vector3.new(-180, -89.005, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.397, 0.76, -0.857), Rotation = Vector3.new(-180, 0, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.397, 0.76, -0.603), Rotation = Vector3.new(-0, 88.502, -0), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.372, 0.76, -0.607), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.372, 0.76, -0.862), Rotation = Vector3.new(-180, -89.005, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.118, 0.76, -0.857), Rotation = Vector3.new(-180, 0, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.118, 0.76, -0.603), Rotation = Vector3.new(-0, 88.502, -0), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.858, 0.76, -0.131), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.857, 0.76, -0.385), Rotation = Vector3.new(-180, -89.005, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.603, 0.76, -0.381), Rotation = Vector3.new(-180, 0, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.603, 0.76, -0.126), Rotation = Vector3.new(-0, 88.502, -0), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.858, 0.76, 0.393), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.857, 0.76, 0.138), Rotation = Vector3.new(-180, -89.005, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.603, 0.76, 0.143), Rotation = Vector3.new(-180, 0, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.603, 0.76, 0.397), Rotation = Vector3.new(-0, 88.502, -0), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.628, 0.76, 0.873), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.628, 0.76, 0.619), Rotation = Vector3.new(-180, -89.005, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.882, 0.76, 0.623), Rotation = Vector3.new(-180, 0, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.882, 0.76, 0.878), Rotation = Vector3.new(-0, 88.502, -0), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.858, 0.76, 0.873), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.857, 0.76, 0.619), Rotation = Vector3.new(-180, -89.005, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.603, 0.76, 0.623), Rotation = Vector3.new(-180, 0, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.603, 0.76, 0.878), Rotation = Vector3.new(-0, 88.502, -0), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.858, 0.76, -0.607), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.857, 0.76, -0.862), Rotation = Vector3.new(-180, -89.005, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.603, 0.76, -0.857), Rotation = Vector3.new(-180, 0, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(-0.603, 0.76, -0.603), Rotation = Vector3.new(-0, 88.502, -0), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.628, 0.76, -0.607), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.628, 0.76, -0.862), Rotation = Vector3.new(-180, -89.003, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.882, 0.76, -0.858), Rotation = Vector3.new(-180, 0, -180), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
	{ Size = Vector3.new(0.255, 1.019, 0.255), Offset = Vector3.new(0.882, 0.76, -0.603), Rotation = Vector3.new(-0, 88.501, -0), Color = Color3.fromRGB(163, 162, 165), Material = Enum.Material.Plastic, Shape = Enum.PartType.CornerWedge },
}

-- Saw (1.4 x 0.8 x 1.4): an arm holding a toothed disc; "blade" parts spin (client/SawVisuals).
-- The disc's centre matches Config.Melee.Saw.Reach
Items.saw = { box(V3(0.4, 1.4, 0.3), V3(0.3, 1.1, 0), DARK, METAL) }
do
	local disc = xcyl(0.15, 2.5, V3(0, 1.8, 0), STEEL, METAL)
	disc.Role = "blade"
	table.insert(Items.saw, disc)
	for tooth = 0, 7 do
		local angle = tooth * math.pi / 4
		local spec = box(V3(0.14, 0.4, 0.4), V3(0, 1.8 + math.cos(angle) * 1.25, math.sin(angle) * 1.25), STEEL, METAL)
		spec.Rotation = V3(tooth * 45 + 20, 0, 0)
		spec.Role = "blade"
		table.insert(Items.saw, spec)
	end
end

-- Flamethrower (1.2 x 2 x 1.2): nozzle on the far face, fuel tank on the side
Items.flamethrower = {
	ycyl(0.6, 0.6, V3(0, 1.25, 0), DARK, METAL),
	ycyl(1.6, 0.6, V3(0.8, 0, 0), RGB(200, 50, 50), METAL),
}

-- Tow hitch (1.2 cube): a neck and a ball on the +Y face. The ball's centre (y = 1.05) is where the drawbar
-- plugs in, so it matches Config.Hitch.TipOffset
Items.hitch = {
	ycyl(0.4, 0.45, V3(0, 0.8, 0), STEEL, METAL),
	ball(0.7, V3(0, 1.05, 0), STEEL, METAL),
}

Items.ball_hitch = Items.hitch
Items.control_hitch = {
	ycyl(0.4, 0.45, V3(0, 0.8, 0), STEEL, METAL),
	ball(0.7, V3(0, 1.05, 0), RGB(230, 160, 60), METAL),
}

-- RC receiver (1 x 0.6 x 1.2): antenna with a red tip
Items.rc_receiver = {
	box(V3(0.08, 1.4, 0.08), V3(0.35, 1.0, 0.3), STEEL, METAL),
	ball(0.25, V3(0.35, 1.75, 0.3), RGB(200, 50, 50)),
}

-- Camera (1.2 x 1.2 x 1.4): the lens sticks out of the face it is mounted on (+Y)
Items.camera = {
	ycyl(0.3, 0.8, V3(0, 0.75, 0), BLACK, METAL),
	ycyl(0.05, 0.55, V3(0, 0.92, 0), RGB(60, 110, 190)),
}

-- Passenger seat (2 x 1 x 2, faces -Z): backrest, headrest, armrests
Items.passenger_seat = join({
	box(V3(2, 1.4, 0.2), V3(0, 1.2, 0.9)),
	box(V3(1, 0.5, 0.25), V3(0, 2.05, 0.9)),
	box(V3(0.2, 0.35, 1.2), V3(0.9, 0.675, 0)),
	box(V3(0.2, 0.35, 1.2), V3(-0.9, 0.675, 0)),
})

-- Sensors and the computer
Items.altimeter = {
	ycyl(0.1, 0.8, V3(0, 0.35, 0), STEEL, METAL),
	box(V3(0.08, 0.04, 0.55), V3(0, 0.42, 0), BLACK),
}
Items.speed_sensor = {
	xcyl(0.9, 0.3, V3(0, 0.4, 0), STEEL, METAL),
	xcyl(0.1, 0.4, V3(0.45, 0.4, 0), BLACK),
}
Items.gyro_sensor = {
	ycyl(0.1, 0.9, V3(0, 0.45, 0), DARK, METAL),
	{ Size = V3(0.6, 0.6, 0.6), Offset = V3(0, 0.6, 0), Color = STEEL, Material = METAL, Shape = Enum.PartType.Ball },
}
Items.gps = {
	ycyl(0.15, 0.9, V3(0, 0.375, 0), RGB(235, 235, 240)),
	ycyl(0.1, 0.3, V3(0, 0.5, 0), RGB(60, 110, 190)),
}
Items.range_finder = {
	ycyl(0.3, 0.7, V3(0, 0.55, 0), DARK, METAL),
	ycyl(0.05, 0.4, V3(0, 0.72, 0), RGB(230, 60, 60), Enum.Material.Neon),
}
Items.radar = {
	ycyl(0.4, 0.3, V3(0, 0.6, 0), DARK, METAL),
	box(V3(1.5, 0.5, 0.15), V3(0, 1, 0), STEEL, METAL),
}
Items.computer = {
	box(V3(1.6, 0.06, 1.2), V3(0, 0.53, -0.2), BLACK),
	box(V3(1.3, 0.02, 0.9), V3(0, 0.57, -0.2), RGB(60, 200, 130), Enum.Material.Neon),
	box(V3(1.4, 0.08, 0.3), V3(0, 0.54, 0.7), DARK),
}

-- Radio (2 x 1 x 1, face at +Z): two speakers, a screen, tuning knobs, handle and antenna
local CHROME = RGB(190, 194, 202)
local function speaker(x)
	return {
		zcyl(0.08, 0.66, V3(x, -0.05, 0.53), CHROME, METAL),
		zcyl(0.06, 0.54, V3(x, -0.05, 0.56), BLACK),
		zcyl(0.06, 0.2, V3(x, -0.05, 0.58), DARK, METAL),
	}
end
Items.radio = join(speaker(-0.63), speaker(0.63), {
	box(V3(0.5, 0.3, 0.05), V3(0, 0.17, 0.52), BLACK),
	box(V3(0.42, 0.22, 0.02), V3(0, 0.17, 0.555), RGB(60, 200, 130), Enum.Material.Neon),
	zcyl(0.1, 0.17, V3(-0.14, -0.2, 0.54), CHROME, METAL),
	zcyl(0.1, 0.17, V3(0.14, -0.2, 0.54), CHROME, METAL),
	box(V3(0.1, 0.2, 0.1), V3(-0.65, 0.6, 0), DARK, METAL),
	box(V3(0.1, 0.2, 0.1), V3(0.65, 0.6, 0), DARK, METAL),
	box(V3(1.4, 0.1, 0.14), V3(0, 0.72, 0), DARK, METAL),
	ycyl(1.1, 0.06, V3(0.85, 1.05, -0.3), CHROME, METAL),
})

-- `Role` marks the details client/MarineVisuals moves: "swivel" turns with the steering, "cowl"
-- turns and also shakes with the engine, "prop" / "blade" as below. No Role = bolted to the hull.
local function role(name, spec)
	spec.Role = name
	return spec
end

local function pitched(spec, rotation)
	spec.Rotation = rotation
	return spec
end

Items.boat_motor = {
	role("cowl", box(V3(1.2, 0.9, 1.1), V3(0.1, 0.85, 0), RGB(40, 90, 150), METAL)),
	role("cowl", box(V3(1.22, 0.1, 1.12), V3(0.1, 0.65, 0), STEEL, METAL)), -- trim stripe
	box(V3(0.6, 0.4, 0.7), V3(-0.5, 0.45, 0), DARK, METAL), -- bracket
	role("swivel", box(V3(0.35, 1.5, 0.3), V3(0.2, -0.35, 0), STEEL, METAL)), -- leg
	role("swivel", box(V3(0.8, 0.3, 0.3), V3(0.3, -1.05, 0), DARK, METAL)), -- gearcase
	role("prop", pitched(box(V3(0.08, 0.9, 0.22), V3(0.78, -1.05, 0), BLACK), V3(0, 25, 0))),
	role("prop", pitched(box(V3(0.08, 0.22, 0.9), V3(0.78, -1.05, 0), BLACK), V3(0, 0, 25))),
	role("prop", xcyl(0.24, 0.28, V3(0.8, -1.05, 0), STEEL, METAL)), -- hub
}
HideBox.boat_motor = true

Items.rudder = {
	box(V3(0.3, 0.3, 0.3), V3(-0.65, 0.55, 0), DARK, METAL), -- upper mount
	box(V3(0.3, 0.2, 0.3), V3(-0.65, -0.45, 0), DARK, METAL), -- lower mount
	role("blade", ycyl(2.1, 0.18, V3(-0.45, 0.1, 0), STEEL, METAL)), -- stock
	role("blade", box(V3(1.15, 1.5, 0.16), V3(0.15, -0.4, 0))), -- blade, in the part's colour
	role("blade", box(V3(0.12, 1.3, 0.1), V3(0.74, -0.4, 0), DARK, METAL)), -- trailing edge
	role("blade", box(V3(0.7, 0.14, 0.16), V3(-0.1, 1.08, 0), DARK, METAL)), -- tiller arm
}
HideBox.rudder = true

Items.thruster = {
	xcyl(0.5, 1.15, V3(-0.45, 0, 0), STEEL, METAL),
	xcyl(0.35, 1.3, V3(0.5, 0, 0), DARK, METAL),
	xcyl(0.06, 0.8, V3(0.69, 0, 0), BLACK),
}

---------------------------------------------------------------------------------------------------
-- Joints. The base's details stay put, the head's (Heads, below) move with it.

local BRASS = RGB(205, 165, 80)
local RED = RGB(200, 50, 50)
local YELLOW = RGB(240, 195, 60)
local GLASS = RGB(140, 190, 220)
local NEON = Enum.Material.Neon

-- four copies of a bolt head, at (+-x, y, +-z)
local function bolts(x, y, z, color)
	local out = {}
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			table.insert(out, ycyl(0.12, 0.22, V3(sx * x, y, sz * z), color or STEEL, METAL))
		end
	end
	return out
end

-- two cheek plates holding a pin through the drum of a hinge head (the axle is X, at y = 1)
local function yoke(plate, pin, thickness)
	local out = {}
	for _, side in { -1, 1 } do
		local x = side * (1 + thickness / 2)
		table.insert(out, box(V3(thickness, 1.2, 0.8), V3(x, 0.4, 0), plate, METAL))
		table.insert(out, xcyl(thickness, 0.8, V3(x, 1, 0), plate, METAL)) -- rounded top
		table.insert(out, xcyl(0.1, 0.4, V3(side * (1.05 + thickness), 1, 0), pin, METAL))
	end
	return out
end

Items.hinge = join(yoke(DARK, STEEL, 0.18), bolts(0.72, 0.55, 0.76))
Items.pivot = join(yoke(STEEL, BRASS, 0.12), bolts(0.72, 0.55, 0.76, BRASS))

Items.turntable = join(bolts(0.84, 0.55, 0.84), {
	box(V3(2.1, 0.18, 2.1), V3(0, -0.3, 0), DARK, METAL),
	ball(0.18, V3(0, 0, -1), YELLOW, NEON), -- marks the front
})

-- cooling fins and a terminal box
Items.motor = join(bolts(0.84, 0.55, 0.84), {
	box(V3(2.14, 0.1, 2.14), V3(0, -0.25, 0), DARK, METAL),
	box(V3(2.14, 0.1, 2.14), V3(0, 0, 0), DARK, METAL),
	box(V3(2.14, 0.1, 2.14), V3(0, 0.25, 0), DARK, METAL),
	box(V3(0.25, 0.5, 0.7), V3(1.15, 0, 0), BLACK),
})

-- a gland collar round the rod (seen once the piston extends)
local function pistonBase(trim)
	return join(bolts(0.8, 0.55, 0.8), {
		ycyl(0.12, 1.7, V3(0, 0.55, 0), STEEL, METAL),
		box(V3(2.1, 0.16, 2.1), V3(0, -0.28, 0), trim, METAL),
		zcyl(0.2, 0.4, V3(0.55, 0, 1.08), BRASS, METAL), -- hose ports
		zcyl(0.2, 0.4, V3(-0.55, 0, 1.08), BRASS, METAL),
	})
end
Items.piston = pistonBase(DARK)
Items.screw_piston = pistonBase(RED)

-- two guide rails with end stops, along the sliding axis
Items.slider = {
	box(V3(2, 0.14, 0.22), V3(0, 0.53, 0.65), STEEL, METAL),
	box(V3(2, 0.14, 0.22), V3(0, 0.53, -0.65), STEEL, METAL),
	box(V3(0.18, 0.4, 1.8), V3(1.09, 0.4, 0), DARK, METAL),
	box(V3(0.18, 0.4, 1.8), V3(-1.09, 0.4, 0), DARK, METAL),
}

-- guide posts at the corners of the sprung head
Items.strut = {}
for _, x in { -1.14, 1.14 } do
	for _, z in { -0.75, 0.75 } do
		table.insert(Items.strut, ycyl(1.3, 0.22, V3(x, 0.3, z), STEEL, METAL))
		table.insert(Items.strut, ycyl(0.16, 0.34, V3(x, 0.98, z), DARK, METAL))
		table.insert(Items.strut, box(V3(0.3, 0.3, 0.34), V3(x * 0.95, -0.3, z), DARK, METAL))
	end
end

-- Rams
Items.ram = {
	ycyl(0.5, 0.95, V3(0, 0.7, 0), DARK, METAL),
	ycyl(0.12, 1.05, V3(0, 0.95, 0), STEEL, METAL),
	zcyl(0.2, 0.3, V3(0, 0, 0.68), BRASS, METAL),
}
-- the ram's rod ends at the mount's centre, so the pin goes through there
Items.ram_mount = {
	xcyl(1.16, 0.34, V3(0, 0, 0), STEEL, METAL),
	box(V3(1.08, 0.1, 1.08), V3(0, -0.24, 0), DARK, METAL),
}

---------------------------------------------------------------------------------------------------
-- Other modules that were a bare box

-- Release bolt: the big bolt head with a hazard plate
Items.bolt = join(bolts(0.72, 0.55, 0.72, DARK), {
	box(V3(2.08, 0.16, 2.08), V3(0, 0.2, 0), BLACK),
	ycyl(0.25, 1, V3(0, 0.6, 0), STEEL, METAL),
	ycyl(0.2, 0.55, V3(0, 0.8, 0), RED, METAL),
})

-- Booster: nozzle on top, fuel bands round the body
Items.booster = {
	box(V3(1.48, 0.14, 1.48), V3(0, -0.35, 0), DARK, METAL),
	box(V3(1.48, 0.14, 1.48), V3(0, 0.25, 0), DARK, METAL),
	ycyl(0.3, 0.9, V3(0, 0.82, 0), STEEL, METAL),
	ycyl(0.25, 1.15, V3(0, 1.05, 0), DARK, METAL),
	ycyl(0.05, 0.8, V3(0, 1.19, 0), RGB(255, 140, 40), NEON),
}

-- Seeker: a glass eye pointing out of the face it is mounted on
Items.seeker = {
	ycyl(0.15, 1.1, V3(0, 0.65, 0), DARK, METAL),
	ball(0.75, V3(0, 0.75, 0), RGB(90, 180, 255), Enum.Material.Glass),
	ball(0.25, V3(0, 1.05, 0), RED, NEON),
}

-- Warhead: hazard bands and a fuse
Items.warhead = {
	box(V3(1.68, 0.22, 1.68), V3(0, -0.2, 0), YELLOW),
	box(V3(1.68, 0.22, 1.68), V3(0, 0.25, 0), BLACK),
	ycyl(0.3, 0.8, V3(0, 0.92, 0), DARK, METAL),
	ball(0.45, V3(0, 1.15, 0), RED, NEON),
}

Items.respawner = join(bolts(0.76, 0.55, 0.76), {
	ycyl(0.1, 1.5, V3(0, 0.54, 0), DARK, METAL),
	ycyl(0.06, 1.2, V3(0, 0.6, 0), RGB(120, 255, 230), NEON),
	ycyl(0.08, 0.8, V3(0, 0.62, 0), DARK, METAL),
})

-- Loader: a raised rim with a target plate
Items.loader = {
	box(V3(3.1, 0.14, 0.2), V3(0, 0.35, 1.45), BLACK),
	box(V3(3.1, 0.14, 0.2), V3(0, 0.35, -1.45), BLACK),
	box(V3(0.2, 0.14, 2.7), V3(1.45, 0.35, 0), YELLOW),
	box(V3(0.2, 0.14, 2.7), V3(-1.45, 0.35, 0), YELLOW),
	ycyl(0.08, 1.4, V3(0, 0.32, 0), DARK, METAL),
	ycyl(0.04, 0.6, V3(0, 0.37, 0), YELLOW, NEON),
}
Items.load_point = {
	ycyl(0.1, 0.9, V3(0, 0.24, 0), DARK, METAL),
	ycyl(0.12, 0.35, V3(0, 0.3, 0), YELLOW, NEON),
}

-- Float: hoops and a walkway strip (in the part's colour and black)
Items.float = {
	box(V3(3.08, 3.08, 0.25), V3(0, 0, -2.6), DARK),
	box(V3(3.08, 3.08, 0.25), V3(0, 0, 2.6), DARK),
	box(V3(1.4, 0.1, 6), V3(0, 1.54, 0), BLACK, Enum.Material.DiamondPlate),
}

-- Driver seat (faces -Z): backrest and headrest, like the passenger seat
Items.driver_seat = {
	box(V3(2, 1.4, 0.2), V3(0, 1.1, 0.9)),
	box(V3(1, 0.5, 0.25), V3(0, 1.95, 0.9)),
	box(V3(0.25, 1.3, 0.04), V3(0, 1.1, 0.78), RED),
}

---------------------------------------------------------------------------------------------------
-- Joint heads, in the head's own axes

local Heads = {}

-- a drum along X: knuckle bands and a flange where parts bolt on
local function drum(trim)
	return {
		box(V3(1.5, 0.16, 0.76), V3(0, 0.42, 0), STEEL, METAL),
		xcyl(0.14, 1.08, V3(-0.62, 0, 0), trim, METAL),
		xcyl(0.14, 1.08, V3(0.62, 0, 0), trim, METAL),
		xcyl(0.5, 1.06, V3(0, 0, 0), DARK, METAL),
	}
end
Heads.hinge = drum(BLACK)
Heads.pivot = drum(BRASS)

-- a disc (up is +X): toothed rim and stripes, so you can see it turn
local function disc(teeth, stripe)
	local out = {
		xcyl(0.06, 1.7, V3(0.49, 0, 0), DARK, METAL),
		box(V3(0.06, 0.24, 1.5), V3(0.51, 0, 0), STEEL, METAL),
		box(V3(0.06, 0.6, 0.24), V3(0.515, 0.45, 0), stripe),
	}
	for i = 0, teeth - 1 do
		local angle = i * 2 * math.pi / teeth
		local spec = box(V3(0.4, 0.16, 0.24), V3(-0.2, math.cos(angle), math.sin(angle)), STEEL, METAL)
		spec.Rotation = V3(math.deg(angle), 0, 0)
		table.insert(out, spec)
	end
	return out
end
Heads.turntable = disc(16, YELLOW)
Heads.motor = disc(8, RED)

Heads.piston = join(bolts(0.76, 0.54, 0.76), {
	box(V3(2.08, 0.16, 2.08), V3(0, -0.3, 0), DARK, METAL),
	box(V3(1.1, 0.08, 1.1), V3(0, 0.5, 0), STEEL, METAL),
})
-- one red flute among steel ones shows the spin
Heads.screw_piston = join(bolts(0.76, 0.54, 0.76), {
	box(V3(0.24, 0.9, 0.08), V3(0, 0, -1.04), RED, METAL),
	box(V3(0.24, 0.9, 0.08), V3(0, 0, 1.04), STEEL, METAL),
	box(V3(0.08, 0.9, 0.24), V3(-1.04, 0, 0), STEEL, METAL),
	box(V3(0.08, 0.9, 0.24), V3(1.04, 0, 0), STEEL, METAL),
})
Heads.slider = join(bolts(0.76, 0.54, 0.76), {
	box(V3(2.08, 0.2, 0.34), V3(0, -0.34, 0.65), DARK, METAL), -- shoes on the rails
	box(V3(2.08, 0.2, 0.34), V3(0, -0.34, -0.65), DARK, METAL),
})
Heads.strut = join(bolts(0.76, 0.54, 0.76), {
	box(V3(2.08, 0.16, 2.08), V3(0, 0.3, 0), DARK, METAL),
})

-- Swing door (4 x 6 x 0.5, hinged on its -X edge)
Heads.door = {
	box(V3(2.8, 1.9, 0.08), V3(0, 1.5, 0.27), GLASS, Enum.Material.Glass),
	box(V3(2.8, 1.9, 0.08), V3(0, 1.5, -0.27), GLASS, Enum.Material.Glass),
	box(V3(3, 2.4, 0.58), V3(0, -1.4, 0), RGB(125, 90, 60)),
	box(V3(0.2, 0.7, 0.9), V3(1.5, -0.1, 0), STEEL, METAL), -- handle
	ycyl(0.8, 0.34, V3(-2, 2, 0), DARK, METAL), -- knuckles
	ycyl(0.8, 0.34, V3(-2, -2, 0), DARK, METAL),
}
Heads.sliding_door = {
	box(V3(2.8, 1.9, 0.6), V3(0, 1.4, 0), GLASS, Enum.Material.Glass),
	box(V3(3.6, 0.15, 0.6), V3(0, -0.5, 0), DARK, METAL),
	box(V3(3.6, 0.15, 0.6), V3(0, -1.7, 0), DARK, METAL),
	box(V3(0.18, 0.9, 0.8), V3(1.65, 0.1, 0), STEEL, METAL), -- handle
	box(V3(4.04, 0.2, 0.62), V3(0, 2.9, 0), DARK, METAL), -- top runner
}

return { Items = Items, Heads = Heads, HideBox = HideBox }