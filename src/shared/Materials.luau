--[[
	Materials
	What a block or shape can be made of. "standard" is the look and physics blocks always had.

	  Density    times Config.Build.Density (weight)
	  Toughness  times a part's health and weld strength
	  Friction, Elasticity  Roblox physical properties (where the block itself touches things; wheels
	             grip through their own tyre model)
	  Color      nil = keep the item's own colour
]]

local Config = require(script.Parent.Config)

local Materials = {}

local function def(name, material, color, density, toughness, friction, elasticity, transparency)
	return {
		Name = name,
		Material = material,
		Color = color,
		Density = density,
		Toughness = toughness,
		Friction = friction,
		Elasticity = elasticity,
		Transparency = transparency or 0,
	}
end

Materials.Order = { "standard", "wood", "aluminium", "steel", "armour", "glass", "rubber", "ice", "wool" }
Materials.Items = {
	standard = def("Standard", Enum.Material.SmoothPlastic, nil, 1, 1, 0.3, 0.2),
	wood = def("Wood", Enum.Material.WoodPlanks, Color3.fromRGB(160, 115, 70), 0.7, 0.8, 0.5, 0.2),
	aluminium = def("Aluminium", Enum.Material.Metal, Color3.fromRGB(190, 196, 205), 0.6, 1.1, 0.35, 0.2),
	steel = def("Steel", Enum.Material.Metal, Color3.fromRGB(105, 110, 120), 2, 2, 0.4, 0.15),
	armour = def("Armour", Enum.Material.DiamondPlate, Color3.fromRGB(85, 92, 80), 3, 3.5, 0.5, 0.05),
	glass = def("Glass", Enum.Material.Glass, Color3.fromRGB(170, 215, 235), 0.9, 0.35, 0.2, 0.15, 0.5),
	rubber = def("Rubber", Enum.Material.Fabric, Color3.fromRGB(45, 45, 48), 1.1, 1.3, 1.6, 0.8),
	ice = def("Ice", Enum.Material.Ice, Color3.fromRGB(190, 230, 250), 0.9, 0.5, 0.02, 0.1, 0.2),
	wool = def("Wool", Enum.Material.Fabric, Color3.fromRGB(2, 79, 10), 0.3, 0.5, 0.8, 0.1),
}

-- Anything unknown (nil, an old save, a bad remote argument) is standard
function Materials.sanitize(id: any): string
	return if type(id) == "string" and Materials.Items[id] then id else "standard"
end

-- A block can be given a colour of its own, over its material's: the "Paint" attribute, kept as six
-- hex digits so that blueprints can save it. Anything else (nil, a bad remote argument) is no paint.
function Materials.sanitizePaint(value: any): string?
	if type(value) ~= "string" or #value ~= 6 or string.find(value, "%X") then
		return nil
	end
	return string.upper(value)
end

-- Dresses a freshly made block or shape. `itemDef` is its Catalog entry.
function Materials.apply(part: BasePart, itemDef: any, id: any)
	local key = Materials.sanitize(id)
	local material = Materials.Items[key]
	part.Material = material.Material
	local paint = Materials.sanitizePaint(part:GetAttribute("Paint"))
	part.Color = if paint then Color3.fromHex(paint) else material.Color or itemDef.Color
	part.Transparency = material.Transparency
	-- a heavier friction / elasticity weight so ice and rubber feel like themselves on any ground
	local weight = if key == "standard" then 1 else 2
	part.CustomPhysicalProperties = PhysicalProperties.new(
		Config.Build.Density * material.Density * (itemDef.Density or 1),
		material.Friction,
		material.Elasticity,
		weight,
		weight
	)
	part:SetAttribute("MaterialId", key)
end

return Materials
