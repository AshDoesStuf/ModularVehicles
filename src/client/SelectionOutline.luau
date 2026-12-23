--[[
	SelectionOutline
	The Move tool's highlight around the vehicle under the cursor or in your grip.
]]

local SelectionOutline = {}

local HOVER_COLOR = Color3.fromRGB(235, 240, 250)
local GRAB_COLOR = Color3.fromRGB(70, 130, 220)

local highlight: Highlight?

local function getHighlight(): Highlight
	if not highlight or not highlight.Parent then
		local folder = workspace:FindFirstChild("VehicleSelection")
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = "VehicleSelection"
			folder.Parent = workspace
		end
		highlight = Instance.new("Highlight")
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		highlight.OutlineTransparency = 0
		highlight.FillColor = GRAB_COLOR
		highlight.Parent = folder
	end
	return highlight :: Highlight
end

function SelectionOutline.show(vehicle: Model, grabbing: boolean)
	local outline = getHighlight()
	outline.Adornee = vehicle
	outline.Enabled = true
	outline.OutlineColor = if grabbing then GRAB_COLOR else HOVER_COLOR
	outline.FillTransparency = if grabbing then 0.75 else 1
end

function SelectionOutline.hide()
	if highlight then
		highlight.Enabled = false
		highlight.Adornee = nil
	end
end

return SelectionOutline
