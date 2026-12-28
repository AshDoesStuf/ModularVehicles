--[[
	Ghost
	Translucent previews of what is about to be placed. Ghost parts are client-only (kept in a
	folder outside the vehicle, with queries off) so they never affect the build raycast.
	Index 1 is the item under the cursor, the indexes after it are its mirror copies (up to three).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ModuleFactory = require(ReplicatedStorage:WaitForChild("Vehicles").ModuleFactory)

local JointPreview = require(script.Parent.JointPreview)

local Ghost = {}

local VALID_COLOR = Color3.fromRGB(90, 220, 130)
local INVALID_COLOR = Color3.fromRGB(235, 90, 90)

local folder: Folder?
local pool: { [number]: { part: BasePart, highlight: Highlight, itemId: string, materialId: string?, paint: string? } } = {}

local function getFolder(): Folder
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "VehicleGhosts"
		folder.Parent = workspace
	end
	return folder
end

function Ghost.show(index: number, itemId: string, cframe: CFrame, valid: boolean, materialId: string?, paint: string?)
	local entry = pool[index]
	if entry and (entry.itemId ~= itemId or entry.materialId ~= materialId or entry.paint ~= paint) then
		entry.part:Destroy()
		entry = nil
	end
	if not entry then
		local part = ModuleFactory.create(itemId, true, materialId, paint)
		local highlight = Instance.new("Highlight")
		highlight.FillTransparency = 0.55
		highlight.OutlineTransparency = 0
		highlight.Adornee = part
		highlight.Parent = part
		JointPreview.draw(part, itemId, part, true)
		entry = { part = part, highlight = highlight, itemId = itemId, materialId = materialId, paint = paint }
		pool[index] = entry
	end

	entry.part.CFrame = cframe
	entry.part.Parent = getFolder()
	local color = if valid then VALID_COLOR else INVALID_COLOR
	entry.highlight.FillColor = color
	entry.highlight.OutlineColor = color
end

-- Hides every ghost from this index up (hideFrom(1) hides them all)
function Ghost.hideFrom(index: number)
	for i, entry in pool do
		if i >= index then
			entry.part.Parent = nil
		end
	end
end

return Ghost
