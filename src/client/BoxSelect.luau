--[[
	BoxSelect
	Click or drag-a-box picking for the Paint and Properties tools, with outlines (the mouse side works
	like RemoveTool). A box takes every part whose centre is inside it, right through the vehicle.

	  local picker = BoxSelect.new(gui, color, filter)   filter(vehicle, part) -> the part to take, or nil
	  picker:begin(vehicle, hitPart?)                    left button down
	  picker:update(vehicle, aim, mirror, held?)         every frame; `mirror` (false or a plane) also outlines
	                                                     twins, `held` parts stay outlined
	  picker:finish() -> parts?, boxed                   left button up (nil if the button wasn't down here)
	  picker:count() / :cancel()
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Mirror = require(Shared.Mirror)

local BoxSelect = {}
BoxSelect.__index = BoxSelect

local DRAG_START = 6 -- pixels the mouse has to move before a press counts as a drag

function BoxSelect.new(gui: ScreenGui, color: Color3, filter: (Model, BasePart) -> BasePart?)
	local folder = Instance.new("Folder")
	folder.Name = "SelectOutlines"
	folder.Parent = gui

	local screen = Instance.new("ScreenGui")
	screen.Name = "VehicleSelectBox"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local box = Instance.new("Frame")
	box.BackgroundColor3 = color
	box.BackgroundTransparency = 0.85
	box.BorderSizePixel = 0
	box.Visible = false
	box.Parent = screen
	Instance.new("UIStroke", box).Color = color

	return setmetatable({
		color = color,
		filter = filter,
		folder = folder,
		box = box,
		outlines = {},
		vehicle = nil, -- set while the button is held
		pressed = nil,
		start = Vector2.zero,
		boxed = false,
		selected = {},
	}, BoxSelect)
end

function BoxSelect:_show(parts: { BasePart })
	for index, part in parts do
		local item = self.outlines[index]
		if not item then
			item = Instance.new("SelectionBox")
			item.Color3 = self.color
			item.SurfaceColor3 = self.color
			item.SurfaceTransparency = 0.8
			item.LineThickness = 0.06
			item.Parent = self.folder
			self.outlines[index] = item
		end
		item.Adornee = part
	end
	for index = #parts + 1, #self.outlines do
		self.outlines[index].Adornee = nil
	end
end

function BoxSelect:_inBox(vehicle: Model, a: Vector2, b: Vector2): { BasePart }
	local camera = workspace.CurrentCamera
	local low, high = a:Min(b), a:Max(b)
	local list, seen = {}, {}
	for _, child in vehicle:GetChildren() do
		if not child:IsA("BasePart") then
			continue
		end
		local part = self.filter(vehicle, child)
		if part and not seen[part] then
			local point, inFront = camera:WorldToViewportPoint(child.Position)
			if inFront and point.X >= low.X and point.X <= high.X and point.Y >= low.Y and point.Y <= high.Y then
				seen[part] = true
				table.insert(list, part)
			end
		end
	end
	return list
end

function BoxSelect:begin(vehicle: Model, hitPart: BasePart?)
	self.vehicle = vehicle
	self.pressed = if hitPart then self.filter(vehicle, hitPart) else nil
	self.start = UserInputService:GetMouseLocation()
	self.boxed = false
	self.selected = {}
end

function BoxSelect:update(vehicle: Model, aim: (Model) -> RaycastResult?, mirror: any, held: { BasePart }?)
	if self.vehicle and self.vehicle ~= vehicle then
		self:cancel()
	end

	local current: { BasePart } = {}
	if self.vehicle then
		local mouse = UserInputService:GetMouseLocation()
		self.boxed = self.boxed or (mouse - self.start).Magnitude >= DRAG_START
		if self.boxed then
			local low, high = self.start:Min(mouse), self.start:Max(mouse)
			self.box.Position = UDim2.fromOffset(low.X, low.Y)
			self.box.Size = UDim2.fromOffset(high.X - low.X, high.Y - low.Y)
			self.box.Visible = true
			self.selected = self:_inBox(vehicle, self.start, mouse)
			current = self.selected
		end
	end
	if not self.boxed then
		local hit = aim(vehicle)
		local part = hit and self.filter(vehicle, hit.Instance :: BasePart)
		current = if part then { part } else {}
	end

	local shown, done = {}, {}
	local function add(part: BasePart)
		if not done[part] then
			done[part] = true
			table.insert(shown, part)
		end
	end
	for _, part in held or {} do
		add(part)
	end
	for _, part in current do
		add(part)
		if mirror then
			for _, twin in Mirror.twins(vehicle, part, mirror, true) do
				if self.filter(vehicle, twin.part) then
					add(twin.part)
				end
			end
		end
	end
	self:_show(shown)
end

function BoxSelect:count(): number?
	return if self.vehicle and self.boxed then #self.selected else nil
end

function BoxSelect:cancel()
	self.vehicle = nil
	self.pressed = nil
	self.boxed = false
	self.selected = {}
	self.box.Visible = false
	self:_show({})
end

function BoxSelect:finish(): ({ BasePart }?, boolean)
	if not self.vehicle then
		return nil, false
	end
	local wasBox = self.boxed
	local parts = if wasBox then self.selected elseif self.pressed then { self.pressed } else {}
	self:cancel()
	return parts, wasBox
end

return BoxSelect
