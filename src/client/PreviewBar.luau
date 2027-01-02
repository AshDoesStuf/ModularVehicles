-- A client-only see-through bar between two points, invisible to raycasts
local PreviewBar = {}
PreviewBar.__index = PreviewBar

function PreviewBar.new()
	local part = Instance.new("Part")
	part.Name = "PreviewBar"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Transparency = 0.4
	return setmetatable({ part = part }, PreviewBar)
end

function PreviewBar:place(cframe: CFrame, size: Vector3, color: Color3)
	self.part.CFrame = cframe
	self.part.Size = size
	self.part.Color = color
	self.part.Parent = workspace
end

function PreviewBar:between(a: Vector3, b: Vector3, thickness: number, color: Color3)
	local length = (b - a).Magnitude
	if length < 0.05 then
		self:hide()
		return
	end
	self:place(CFrame.lookAt((a + b) / 2, b), Vector3.new(thickness, thickness, length), color)
end

function PreviewBar:hide()
	self.part.Parent = nil
end

return PreviewBar
