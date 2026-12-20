--[[
	Models
	Optional cosmetic meshes for catalog items, keyed by item id (the keys in Catalog.Items).
	Purely visual: the item keeps its box from Catalog for collision, grid snapping, mounting
	and physics. Items with no entry here look exactly as before.

	Fields:
	  MeshId     "rbxassetid://123456" - the mesh (required)
	  TextureId  "rbxassetid://123456" - optional texture
	  Scale      Vector3 multiplier on the mesh's own size (default 1,1,1). Tune until it fits the box
	  Offset     Vector3 shift of the mesh from the box centre, in studs, in the item's local space
	             (default 0,0,0)

	The mesh turns and mirrors with the item. It is drawn in the item's local axes, so line the mesh
	up with the box: for items with Axis = "X" (wings, jets, propellers) local +X points away from
	the surface it is mounted on; for Axis = "Y" items local +Y does.
	Set the Catalog `Size` to roughly the mesh's footprint so snapping and overlap checks feel right.

	Not supported yet: wheels (the client-side WheelVisuals draws those) and joint heads.
	The build ghost stays a plain transparent box.
]]

local Models = {
	-- engine = {
	-- 	MeshId = "rbxassetid://0000000000",
	-- 	TextureId = "rbxassetid://0000000000",
	-- 	Scale = Vector3.new(1, 1, 1),
	-- 	Offset = Vector3.new(0, 0, 0),
	-- },
}

return Models