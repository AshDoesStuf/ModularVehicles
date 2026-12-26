--[[
	BuildUI
	The build palette. Pure view: it builds the buttons and reports clicks through the handlers
	table, and BuildController decides what they mean.

	handlers = {
	  onTool(toolKey), onState(stateId), onEditMode("resize"|"rotate"), onMirror(enabled),
	  onMirrorPlane(),  -- step to the next mirror plane
	  onDrivetrain(mode), onTurn(), onDrive(), onDestroy(), onTransform(kind, sign),
	  onEdit(kind, value),  -- ("rotate", "X"|"Y"|"Z"), ("scale", 2|0.5) or ("nudge", "left"|"right"|"away"|"toward"|"up"|"down")
	}
	Tool keys: "item:<catalogId>", "remove", "edit", "move", "flag:Driven", "flag:Steers", "channel:<n>".
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local Materials = require(Shared.Materials)
local Mirror = require(Shared.Mirror)

local PartInfo = require(script.Parent.PartInfo)
local PartPicker = require(script.Parent.PartPicker)
local Keybinds = require(script.Parent.Keybinds)

local BuildUI = {}
BuildUI.__index = BuildUI

local NORMAL = Color3.fromRGB(48, 52, 64)
local SELECTED = Color3.fromRGB(70, 130, 220)
local ACTION = Color3.fromRGB(60, 150, 100)
local DANGER = Color3.fromRGB(170, 60, 60)

local STATES = {
	{ id = "build", label = "1  Build" },
	{ id = "edit", label = "2  Edit part" },
	{ id = "wheels", label = "3  Wheels" },
	{ id = "move", label = "4  Move vehicle" },
	{ id = "groups", label = "5  Groups" },
	{ id = "props", label = "6  Properties" },
}
local HINT = Color3.fromRGB(140, 148, 165)

function BuildUI.new(handlers)
	local self = setmetatable({}, BuildUI)
	self.toolButtons = {}
	self.driveButtons = {}
	self.stateButtons = {}
	self.mirrorButtons = {}
	self.planeButtons = {}
	self.gridButtons = {}
	self.anchorButtons = {}
	self.editModeButtons = {}
	self.sections = {} -- state name -> the gui objects shown only in that state
	self.section = nil -- state the objects being created belong to (nil = always visible)
	self.order = 0

	local gui = Instance.new("ScreenGui")
	gui.Name = "VehicleBuilder"
	gui.ResetOnSpawn = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	self.gui = gui

	local panel = Instance.new("ScrollingFrame")
	panel.Size = UDim2.new(0, 240, 0.92, 0)
	panel.Position = UDim2.new(0, 12, 0.04, 0)
	panel.BackgroundColor3 = Color3.fromRGB(24, 26, 33)
	panel.BackgroundTransparency = 0.1
	panel.BorderSizePixel = 0
	panel.ScrollBarThickness = 4
	panel.CanvasSize = UDim2.new()
	panel.AutomaticCanvasSize = Enum.AutomaticSize.Y
	panel.Parent = gui
	Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 10)
	local padding = Instance.new("UIPadding", panel)
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	local list = Instance.new("UIListLayout", panel)
	list.Padding = UDim.new(0, 4)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	self.panel = panel

	-- A pair of buttons: mirroring on / off, and which plane it mirrors across. BuildController owns
	-- the state and calls setMirror, so the keys and the buttons can't disagree.
	local function mirrorButtons(parent: Instance)
		local button = self:_button(parent, "Mirror: ON [M]", SELECTED, function()
			handlers.onMirror(not self.mirror)
		end)
		table.insert(self.mirrorButtons, button)
		local plane = self:_button(parent, "Plane: L/R", NORMAL, handlers.onMirrorPlane)
		table.insert(self.planeButtons, plane)
	end
	self.mirror = true

	-- Grid size and where the grid starts. BuildController owns the state (GridState) and calls
	-- setGrid, so the keys and the buttons can't disagree.
	local function gridButtons(parent: Instance)
		table.insert(self.gridButtons, self:_button(parent, "Grid: 1 [H]", NORMAL, handlers.onGridSize))
		table.insert(self.anchorButtons, self:_button(parent, "Anchor: Part", NORMAL, handlers.onGridAnchor))
	end

	-- always visible
	self:_header("VEHICLE BUILDER   [B]")
	self.status = self:_label("Pick a part and click the floor", Color3.fromRGB(200, 205, 215))
	local tabs = self:_grid(2)
	for _, state in STATES do
		self.stateButtons[state.id] = self:_button(tabs, state.label, NORMAL, function()
			handlers.onState(state.id)
		end)
	end

	-- 1: BUILD
	self:_begin("build")
	self:_header("1. START ANYWHERE IN YOUR ZONE")
	self:_label("Put any part on the floor. Touching parts join up. Add a Driver Seat or RC Receiver to make a vehicle.", HINT)
	self:_header("2. PARTS")
	local parts = self:_grid(1)
	local allParts = self:_button(parts, "All parts", ACTION, function()
		self:togglePicker()
	end)
	Keybinds.onChanged(function()
		allParts.Text = `All parts  [{Keybinds.actionName("Keys.Parts")}]`
	end)
	self:_materialPicker(parts, handlers.onMaterial)
	self:_toolButton(parts, "paint", "Paint placed blocks", handlers.onTool)
	self:_header("RECENT")
	self.recentFrame = self:_grid(2)
	self.recent = {}
	self.recentButtons = {}
	self.onPart = handlers.onPart
	self.picker = PartPicker.new(gui, handlers.onPart)
	self:_header("TOOLS")
	local tools = self:_grid(2)
	self:_toolButton(tools, "remove", "Remove  [X]", handlers.onTool)
	mirrorButtons(tools)
	gridButtons(tools)
	self:_button(tools, "Turn part  [G]", NORMAL, handlers.onTurn)
	self:_label("Click any face of any part to attach to it. Parts can overlap. Remove [X]: click a part, or drag a box over several. [V] picks the part you point at.", HINT)
	self:_label(
		"Grid [H] sets the snap size, [Shift+H] switches between snapping to the part you aim at and to the core. Hold Alt to place with no grid.",
		HINT
	)

	-- 2: EDIT
	self:_begin("edit")
	self:_header("EDIT PART")
	self:_label(
		"Click a part, then drag it to move it (grab a side face to move it up or down). Pick what the handles do (resizing is for square blocks):",
		HINT
	)
	local editModes = self:_grid(2)
	for _, item in { { "resize", "Resize (cubes)" }, { "rotate", "Rotate (rings)" } } do
		self.editModeButtons[item[1]] = self:_button(editModes, item[2], NORMAL, function()
			handlers.onEditMode(item[1])
		end)
	end
	local edit = self:_grid(2)
	self.angleButton = self:_button(edit, `Snap: {Config.Build.AngleDefault}°`, NORMAL, handlers.onAngleStep)
	for _, axis in { "X", "Y", "Z" } do
		local hint = if axis == "X" then "across" elseif axis == "Y" then "up" else "along"
		self:_button(edit, `Rotate {axis} ({hint})`, NORMAL, function()
			handlers.onEdit("rotate", axis)
		end)
	end
	self:_button(edit, "Scale x2", NORMAL, function()
		handlers.onEdit("scale", 2)
	end)
	self:_button(edit, "Scale x1/2", NORMAL, function()
		handlers.onEdit("scale", 0.5)
	end)
	mirrorButtons(edit)
	gridButtons(edit)

	-- 3: WHEELS
	self:_begin("wheels")
	self:_header("DRIVETRAIN")
	local drivetrain = self:_grid(3)
	for _, mode in Catalog.DrivetrainModes do
		self.driveButtons[mode] = self:_button(drivetrain, mode, NORMAL, function()
			handlers.onDrivetrain(mode)
		end)
	end
	self:_header("PER-WHEEL OVERRIDE")
	local flags = self:_grid(2)
	self:_toolButton(flags, "flag:Driven", "Toggle Driven", handlers.onTool)
	self:_toolButton(flags, "flag:Steers", "Toggle Steers", handlers.onTool)
	self:_label("Click a wheel to override it. Wheels you override are left alone by the drivetrain buttons.", HINT)

	-- 5: GROUPS
	self:_begin("groups")
	self:_header("JOINT GROUPS")
	self:_label(
		"Pick a group, then click hinges, motors and pistons to put them in it. Each group is moved on its own while driving.",
		HINT
	)
	local groups = self:_grid(4)
	for channel = 1, Config.Channels.Count do
		local key = "channel:" .. channel
		self:_toolButton(groups, key, tostring(channel), handlers.onTool)
		self.toolButtons[key].TextColor3 = Config.Channels.Colors[channel]
	end
	local groupOptions = self:_grid(2)
	mirrorButtons(groupOptions)

	-- 4: MOVE
	self:_begin("move")
	self:_header("MOVE VEHICLE")
	self:_label(
		"Hold the left button on the vehicle and drag it across the ground; the scroll wheel raises / lowers it while you hold it.",
		HINT
	)
	local move = self:_grid(2)
	self:_button(move, "Raise  [R]", NORMAL, function()
		handlers.onTransform("lift", 1)
	end)
	self:_button(move, "Lower  [T]", NORMAL, function()
		handlers.onTransform("lift", -1)
	end)
	self:_button(move, "Rotate L  [Q]", NORMAL, function()
		handlers.onTransform("rotate", 1)
	end)
	self:_button(move, "Rotate R  [E]", NORMAL, function()
		handlers.onTransform("rotate", -1)
	end)

	-- 6: PROPERTIES (the settings themselves are in PropertiesPanel, on the right)
	self:_begin("props")
	self:_header("PROPERTIES")
	self:_label(
		"Click a module to select it, then change its settings in the panel on the right: engine power, joint limits, speeds, wing area and more.",
		HINT
	)
	local propertyOptions = self:_grid(2)
	mirrorButtons(propertyOptions)

	-- always visible
	self:_begin(nil)
	self:_header("VEHICLE")
	local actions = self:_grid(1)
	self:_button(actions, "Get in and drive  [F]", ACTION, handlers.onDrive)
	self:_button(actions, "Destroy vehicle", DANGER, handlers.onDestroy)
	for key, button in self.toolButtons do
		local itemId = key:match("^item:(.+)$")
		if itemId then
			PartInfo.bind(button, itemId)
		end
	end
	return self
end

function BuildUI:togglePicker()
	self.picker:setOpen(not self.picker:isOpen())
end

-- Keeps the last few parts used. A part already there stays put, so buttons don't jump around
function BuildUI:_remember(id: string)
	if table.find(self.recent, id) then
		return
	end
	table.insert(self.recent, 1, id)
	local dropped = self.recent[7]
	if dropped then
		self.recent[7] = nil
		self.recentButtons[dropped]:Destroy()
		self.recentButtons[dropped] = nil
		PartInfo.hideTooltip()
	end
	local button = self:_button(self.recentFrame, Catalog.Items[id].Name, NORMAL, function()
		self.onPart(id)
	end)
	PartInfo.bind(button, id)
	self.recentButtons[id] = button
	for index, other in self.recent do
		self.recentButtons[other].LayoutOrder = index
	end
end

function BuildUI:setAngleStep(degrees: number)
	self.angleButton.Text = `Snap: {degrees}°`
end

-- A button in the panel that opens a window of materials. The window is a TextButton so clicks on it
-- never fall through and place a part behind it.
function BuildUI:_materialPicker(parent: Instance, onPick: (string) -> ())
	local window = Instance.new("TextButton")
	window.Text = ""
	window.AutoButtonColor = false
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.fromOffset(360, 300)
	window.BackgroundColor3 = Color3.fromRGB(24, 26, 33)
	window.BorderSizePixel = 0
	window.ZIndex = 10
	window.Visible = false
	window.Parent = self.gui
	Instance.new("UICorner", window).CornerRadius = UDim.new(0, 10)
	local padding = Instance.new("UIPadding", window)
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 10), UDim.new(0, 10)
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	local grid = Instance.new("UIGridLayout", window)
	grid.CellSize = UDim2.new(0.5, -4, 0, 62)
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	self.materialWindow = window

	for order, id in Materials.Order do
		local material = Materials.Items[id]
		local color = material.Color or Color3.fromRGB(150, 156, 168)
		local button = self:_button(window, "", color, function()
			window.Visible = false
			onPick(id)
		end)
		button.LayoutOrder = order
		button.ZIndex = 11
		button.TextWrapped = true
		button.Text = `{material.Name}\nweight x{material.Density}  strength x{material.Toughness}\nfriction {material.Friction}`
		local light = color.R * 0.3 + color.G * 0.6 + color.B * 0.1 > 0.6
		button.TextColor3 = if light then Color3.new(0, 0, 0) else Color3.new(1, 1, 1)
	end

	self.materialButton = self:_button(parent, "Material: Standard", ACTION, function()
		window.Visible = not window.Visible
	end)
end

function BuildUI:setMaterial(id: string)
	self.materialButton.Text = `Material: {Materials.Items[id].Name}`
end

function BuildUI:_begin(state: string?)
	self.section = state
end

function BuildUI:_register(object: GuiObject)
	local state = self.section
	if state then
		self.sections[state] = self.sections[state] or {}
		table.insert(self.sections[state], object)
	end
end

function BuildUI:setState(state: string)
	self.materialWindow.Visible = false
	if state ~= "build" then
		self.picker:setOpen(false)
	end
	for name, objects in self.sections do
		for _, object in objects do
			object.Visible = name == state
		end
	end
	for name, button in self.stateButtons do
		button.BackgroundColor3 = if name == state then SELECTED else NORMAL
	end
	self.panel.CanvasPosition = Vector2.zero
end

function BuildUI:setEditMode(mode: string)
	for name, button in self.editModeButtons do
		button.BackgroundColor3 = if name == mode then SELECTED else NORMAL
	end
end

function BuildUI:_nextOrder(): number
	self.order += 1
	return self.order
end

function BuildUI:_header(text: string)
	local label = Instance.new("TextLabel")
	label.LayoutOrder = self:_nextOrder()
	label.Size = UDim2.new(1, 0, 0, 22)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 12
	label.TextColor3 = Color3.fromRGB(130, 170, 240)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = text
	self:_register(label)
	label.Parent = self.panel
end

function BuildUI:_label(text: string, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.LayoutOrder = self:_nextOrder()
	label.Size = UDim2.new(1, 0, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Gotham
	label.TextSize = 13
	label.TextWrapped = true
	label.TextColor3 = color
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.Text = text
	self:_register(label)
	label.Parent = self.panel
	return label
end

function BuildUI:_grid(columns: number): Frame
	local frame = Instance.new("Frame")
	frame.LayoutOrder = self:_nextOrder()
	frame.Size = UDim2.new(1, 0, 0, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.BackgroundTransparency = 1
	self:_register(frame)
	frame.Parent = self.panel
	local grid = Instance.new("UIGridLayout", frame)
	grid.CellSize = UDim2.new(1 / columns, -4, 0, 28)
	grid.CellPadding = UDim2.fromOffset(4, 4)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	return frame
end

function BuildUI:_button(parent: Instance, text: string, color: Color3, onClick: () -> ()): TextButton
	local button = Instance.new("TextButton")
	button.BackgroundColor3 = color
	button.BorderSizePixel = 0
	button.AutoButtonColor = true
	button.Font = Enum.Font.GothamMedium
	button.TextSize = 13
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Text = text
	button.Parent = parent
	Instance.new("UICorner", button).CornerRadius = UDim.new(0, 6)
	button.Activated:Connect(onClick)
	return button
end

function BuildUI:_toolButton(parent: Instance, key: string, text: string, onTool: (string) -> ())
	self.toolButtons[key] = self:_button(parent, text, NORMAL, function()
		onTool(key)
	end)
end

function BuildUI:setVisible(visible: boolean)
	self.gui.Enabled = visible
	if not visible then
		self.picker:setOpen(false)
	end
end

function BuildUI:setStatus(text: string, isError: boolean?)
	self.status.Text = text
	self.status.TextColor3 = if isError then Color3.fromRGB(240, 120, 110) else Color3.fromRGB(200, 205, 215)
end

function BuildUI:setSelected(toolKey: string?)
	local id = toolKey and toolKey:match("^item:(.+)$")
	if id then
		self:_remember(id)
	end
	self.picker:setSelected(id)
	for other, button in self.recentButtons do
		button.BackgroundColor3 = if other == id then SELECTED else NORMAL
	end
	for key, button in self.toolButtons do
		button.BackgroundColor3 = if key == toolKey then SELECTED else NORMAL
	end
end

function BuildUI:setMirror(enabled: boolean, plane: string)
	self.mirror = enabled
	for _, button in self.mirrorButtons do
		button.Text = if enabled then "Mirror: ON [M]" else "Mirror: OFF [M]"
		button.BackgroundColor3 = if enabled then SELECTED else NORMAL
	end
	for _, button in self.planeButtons do
		button.Text = `Plane: {Mirror.SHORT[plane]}`
	end
end

-- cell: the grid size in studs; anchor: "part" or "core"
function BuildUI:setGrid(cell: number, anchor: string)
	for _, button in self.gridButtons do
		button.Text = `Grid: {cell} [H]`
	end
	for _, button in self.anchorButtons do
		button.Text = if anchor == "part" then "Anchor: Part" else "Anchor: Core"
		button.BackgroundColor3 = if anchor == "part" then SELECTED else NORMAL
	end
end

function BuildUI:setDrivetrain(mode: string?)
	for name, button in self.driveButtons do
		button.BackgroundColor3 = if name == mode then SELECTED else NORMAL
	end
end

return BuildUI